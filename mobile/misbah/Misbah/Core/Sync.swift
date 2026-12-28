import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// المزامنة: كل جهاز يكتب نسخته هو، ويقرأ نسخ الباقين ويدمجها. إما بمساحة iCloud الخاصة بالتطبيق، أو بمجلد تختاره من iCloud Drive
@MainActor
final class Sync: ObservableObject {
    enum Mode: String, CaseIterable, Identifiable { case off, folder, auto; var id: String { rawValue } }
    enum State: Equatable { case idle, busy, done(Date), failed(String) }
    struct Device: Identifiable, Equatable { let id: String, name: String, at: Date? }
    static let shared = Sync()
    nonisolated static let keys = Array(SyncShape.app.keys)
    @Published private(set) var mode = Mode(rawValue: UserDefaults.standard.string(forKey: "sync") ?? "") ?? .off
    @Published private(set) var state = State.idle
    @Published private(set) var others: [Device] = []
    @Published private(set) var folder = UserDefaults.standard.string(forKey: "syncName")
    private let work = SyncWork()
    private var timer: Task<Void, Never>?
    private var applying = false, again = false

    func start() {
        Saver.changed = { [weak self] k in guard let self, !self.applying, self.mode != .off, Self.keys.contains(k) else { return }; self.kick(4) }
        NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: NSUbiquitousKeyValueStore.default, queue: .main) { _ in Task { @MainActor in Sync.shared.kick(0.2) } }
        kick(1)
    }
    func set(_ m: Mode) {
        mode = m; UserDefaults.standard.set(m.rawValue, forKey: "sync"); state = .idle; others = []
        kick(0)
    }
    /// المجلد اللي اختاره: نحفظ إذن الدخول له
    func use(_ u: URL) {
        let ok = u.startAccessingSecurityScopedResource(); defer { if ok { u.stopAccessingSecurityScopedResource() } }
        guard let b = try? u.bookmarkData() else { state = .failed(tr("ما قدرنا نفتح هذا المجلد. جرّب مجلد ثاني.")); return }
        UserDefaults.standard.set(b, forKey: "syncFolder"); UserDefaults.standard.set(u.lastPathComponent, forKey: "syncName"); folder = u.lastPathComponent; set(.folder)
    }
    func kick(_ after: Double) {
        guard mode != .off, RootView.shot == nil else { return }
        timer?.cancel(); timer = Task { try? await Task.sleep(nanoseconds: UInt64(after * 1e9)); if !Task.isCancelled { run() } }
    }
    /// قبل ما يروح للخلفية: يكمّل لو فيه شي ما انرسل
    func leaving() {
        Saver.flush(wait: true); guard mode != .off else { return }
        var id = UIBackgroundTaskIdentifier.invalid
        id = UIApplication.shared.beginBackgroundTask { UIApplication.shared.endBackgroundTask(id); id = .invalid }
        run { if id != .invalid { UIApplication.shared.endBackgroundTask(id); id = .invalid } }
    }

    private func run(tries: Int = 3, _ then: (() -> Void)? = nil) {
        guard mode != .off else { then?(); return }
        if state == .busy, tries == 3 { again = true; then?(); return }
        if mode == .folder, UserDefaults.standard.data(forKey: "syncFolder") == nil { state = .failed(tr("اختر مجلد من iCloud Drive أول.")); then?(); return }
        state = .busy; Saver.flush(wait: true)
        let before = SyncWork.raw(), m = mode, w = work
        w.queue.async {
            let r = w.round(before, m)
            DispatchQueue.main.async { MainActor.assumeIsolated { self.finish(r, before, tries, then) } }
        }
    }
    private func finish(_ r: Result<SyncWork.Round, SyncWork.Trouble>, _ before: [String: Data], _ tries: Int, _ then: (() -> Void)?) {
        switch r {
        case .failure(let e): state = .failed(e.text)
        case .success(let x):
            Saver.flush(wait: true)
            // تغيّر شي هنا أثناء الشغل: نعيد على البيانات الجديدة بدل ما نكتب فوقها
            if SyncWork.raw() != before, tries > 1 { run(tries: tries - 1, then); return }
            if let d = x.docs { apply(d) }
            let w = work, s = x.state; w.queue.async { w.commit(s) }
            others = x.devices; state = .done(Date())
        }
        if again { again = false; kick(1) }
        then?()
    }
    /// يكتب البيانات ويخلي كل شاشة تقرأها من جديد
    func apply(_ docs: [String: Any]) {
        applying = true; defer { applying = false }
        for (k, v) in docs { if JSONSerialization.isValidJSONObject(v), let d = try? JSONSerialization.data(withJSONObject: v) { UserDefaults.standard.set(d, forKey: k) } }
        AppModel.shared.reload()
        QuranStore.shared.data = Tolerant.load("quran", or: QuranStore.Data()); Hifz.shared.data = Tolerant.load("hifz", or: Hifz.Data()); PlanStore.shared.data = Tolerant.load("plan", or: PlanStore.Data())
        FamilyStore.shared.data = Tolerant.load("family", or: FamilyStore.Data()); SeasonStore.shared.data = Tolerant.load("season", or: SeasonStore.Data())
        Saver.flush(wait: true)
    }
}

/// الشغل الثقيل كله بخيط واحد بعيد عن الشاشة
final class SyncWork: @unchecked Sendable {
    struct Round { let docs: [String: Any]?, state: SyncState, devices: [Sync.Device] }
    struct Trouble: Error { let text: String }
    let queue = DispatchQueue(label: "app.kon.nazm.sync", qos: .utility)
    private var held: SyncState?
    private static let file: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]; try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); return d.appendingPathComponent("sync.nazm")
    }()
    static let device: String = {
        if let d = UserDefaults.standard.string(forKey: "device") { return d }
        let d = UUID().uuidString.prefix(8).lowercased(); UserDefaults.standard.set(d, forKey: "device"); return d
    }()
    static func zip(_ d: Data) -> Data { ((try? (d as NSData).compressed(using: .zlib)) as Data?) ?? Data() }
    static func unzip(_ d: Data) -> Data? { (try? (d as NSData).decompressed(using: .zlib)) as Data? }

    /// البيانات كما هي محفوظة على الجهاز
    static func raw() -> [String: Data] { Dictionary(uniqueKeysWithValues: Sync.keys.compactMap { k in UserDefaults.standard.data(forKey: k).map { (k, $0) } }) }
    static func docs(_ r: [String: Data]) -> [String: Any] { r.compactMapValues { try? JSONSerialization.jsonObject(with: $0) } }

    private var state: SyncState {
        if let held { return held }
        let s = (try? Data(contentsOf: Self.file)).flatMap(Self.unzip).flatMap(SyncState.init(packed:)) ?? SyncState(); held = s; return s
    }
    func commit(_ s: SyncState) { guard s != held else { return }; held = s; try? Self.zip(s.packed).write(to: Self.file, options: .atomic) }

    func round(_ raw: [String: Data], _ mode: Sync.Mode) -> Result<Round, Trouble> {
        var s = state; let docs = Self.docs(raw), now = Int(Date().timeIntervalSince1970)
        let mine = s.note(SyncState.flat(docs), at: now); s.prune(before: now - 120 * 86400)
        let place: Place
        switch mode { case .off: return .failure(Trouble(text: "")); case .auto: place = Cloud(); case .folder: place = Folder() }
        if let e = place.open() { return .failure(Trouble(text: e)) }
        defer { place.close() }
        var news = false; let list = place.read(except: Self.device)
        for b in list { if let d = Self.unzip(b.data), let o = SyncState(packed: d) { if s.merge(o) { news = true } } }
        if mine || news || !place.has(Self.device) { if let e = place.write(Self.device, Self.zip(s.packed)) { return .failure(Trouble(text: e)) } }
        return .success(Round(docs: news ? s.build(over: docs) : nil, state: s, devices: list.map { .init(id: $0.id, name: $0.name, at: $0.at) }))
    }

    // MARK: وين تنحفظ
    struct Blob { let id: String, name: String, at: Date?, data: Data }
    private class Place {
        func open() -> String? { nil }
        func close() {}
        func read(except: String) -> [Blob] { [] }
        func has(_ id: String) -> Bool { false }
        func write(_ id: String, _ d: Data) -> String? { nil }
    }
    /// مساحة iCloud الخاصة بالتطبيق (تحتاج توقيع بحساب مطوّر مدفوع)
    private final class Cloud: Place {
        private let c = NSUbiquitousKeyValueStore.default
        override func open() -> String? { c.synchronize() ? nil : tr("iCloud التلقائي مو متاح بهذي النسخة: يحتاج توقيع بحساب مطوّر مدفوع. استخدم مجلد iCloud Drive، يشتغل مع الكل.") }
        override func read(except me: String) -> [Blob] { c.dictionaryRepresentation.compactMap { k, v in k.hasPrefix("d-") && k != "d-\(me)" ? (v as? Data).map { Blob(id: k, name: tr("جهاز ثاني"), at: nil, data: $0) } : nil } }
        override func has(_ id: String) -> Bool { c.data(forKey: "d-\(id)") != nil }
        override func write(_ id: String, _ d: Data) -> String? {
            guard d.count < 900_000 else { return tr("بياناتك أكبر من مساحة iCloud التلقائية. استخدم مجلد iCloud Drive.") }
            c.set(d, forKey: "d-\(id)"); c.synchronize(); return nil
        }
    }
    /// مجلد من iCloud Drive: يشتغل بأي توقيع، وكل جهاز له ملف
    private final class Folder: Place {
        private var dir: URL?, scoped = false
        override func open() -> String? {
            var stale = false
            guard let b = UserDefaults.standard.data(forKey: "syncFolder"), let u = try? URL(resolvingBookmarkData: b, bookmarkDataIsStale: &stale) else { return tr("المجلد ما عاد موجود. اختره من جديد.") }
            scoped = u.startAccessingSecurityScopedResource(); dir = u
            if stale, let n = try? u.bookmarkData() { UserDefaults.standard.set(n, forKey: "syncFolder") }
            return nil
        }
        override func close() { if scoped { dir?.stopAccessingSecurityScopedResource() } }
        /// الملف اللي ما نزل من السحابة اسمه «.nazm-x.nazm.icloud»: نطلبه وننتظره
        private var files: [URL] {
            guard let dir, let l = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return [] }
            var o = Set<URL>()
            for u in l { var n = u.lastPathComponent; if n.hasPrefix("."), n.hasSuffix(".icloud") { n = String(n.dropFirst().dropLast(7)) }; if n.hasPrefix("nazm-"), n.hasSuffix(".nazm") { o.insert(dir.appendingPathComponent(n)) } }
            return Array(o)
        }
        private func file(_ id: String) -> URL { dir!.appendingPathComponent("nazm-\(id).nazm") }
        override func read(except me: String) -> [Blob] {
            files.compactMap { u in
                let id = String(u.lastPathComponent.dropFirst(5).dropLast(5)); guard id != me else { return nil }
                try? FileManager.default.startDownloadingUbiquitousItem(at: u)
                var d: Data?, at: Date?, e: NSError?
                NSFileCoordinator().coordinate(readingItemAt: u, options: .withoutChanges, error: &e) { d = try? Data(contentsOf: $0); at = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate }
                return d.map { Blob(id: id, name: tr("جهاز ثاني"), at: at, data: $0) }
            }
        }
        override func has(_ id: String) -> Bool { files.contains { $0.lastPathComponent == "nazm-\(id).nazm" } }
        override func write(_ id: String, _ d: Data) -> String? {
            var e: NSError?, bad: Error?
            NSFileCoordinator().coordinate(writingItemAt: file(id), options: .forReplacing, error: &e) { do { try d.write(to: $0, options: .atomic) } catch { bad = error } }
            return e == nil && bad == nil ? nil : tr("ما قدرنا نكتب بالمجلد. تأكد إنه موجود، أو اختره من جديد.")
        }
    }
}

/// نسخة احتياطية بملف واحد: كل بياناتك، مع إعداداتك
@MainActor
enum Backup {
    static let type = UTType(exportedAs: "app.kon.nazm.file", conformingTo: .data)
    static func make() -> URL? {
        Saver.flush(wait: true)
        guard let d = try? JSONSerialization.data(withJSONObject: ["nazm": 1, "at": Date().timeIntervalSince1970, "docs": SyncWork.docs(SyncWork.raw())] as [String: Any]) else { return nil }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("\(tr("نسخة نَظْم")) \(f.string(from: Date())).nazm")
        return (try? SyncWork.zip(d).write(to: u, options: .atomic)) == nil ? nil : u
    }
    struct Copy: Identifiable { let id = UUID(); let at: Date, docs: [String: Any] }
    static func read(_ u: URL) -> Copy? {
        let ok = u.startAccessingSecurityScopedResource(); defer { if ok { u.stopAccessingSecurityScopedResource() } }
        guard let z = try? Data(contentsOf: u), z.count < 50_000_000, let d = SyncWork.unzip(z), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], o["nazm"] as? Int == 1, let docs = o["docs"] as? [String: Any] else { return nil }
        return Copy(at: Date(timeIntervalSince1970: o["at"] as? Double ?? 0), docs: docs.filter { Sync.keys.contains($0.key) })
    }
    /// replace: ترجع مثل ما كانت بالضبط. وإلا تنضاف على اللي عندك، والأحدث يبقى
    static func restore(_ c: Copy, replace: Bool) {
        Saver.flush(wait: true)
        if replace { Sync.shared.apply(c.docs); return }
        let now = SyncWork.docs(SyncWork.raw()); var s = SyncState(), old = SyncState()
        _ = s.note(SyncState.flat(now), at: Int(Date().timeIntervalSince1970)); _ = old.note(SyncState.flat(c.docs), at: Int(c.at.timeIntervalSince1970)); _ = s.merge(old)
        Sync.shared.apply(s.build(over: now))
    }
}

struct SyncView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var sync = Sync.shared
    @State private var pick: Pick?
    @State private var out: Doc?
    @State private var copy: Backup.Copy?
    @State private var note: String?
    @State private var ring = RingScene(5, Stone.allCases.map(\.material))
    private enum Pick { case folder, file }
    var body: some View {
        List {
            Section {
                VStack(spacing: 6) {
                    GemView(scene: ring).frame(height: 210).padding(.vertical, -20).contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 4).onChanged { ring.drag($0.translation.width) }.onEnded { ring.release($0.predictedEndTranslation.width - $0.translation.width, back: false) })
                    Text(status.0).font(.title3.bold()); Text(status.1).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    if sync.mode != .off { Button { sync.kick(0) } label: { if sync.state == .busy { ProgressView() } else { Label(tr("زامن الحين"), systemImage: "arrow.triangle.2.circlepath") } }.quietButton().padding(.top, 6) }
                }
                .frame(maxWidth: .infinity).listRowBackground(Color.clear)
            }
            Section {
                way(.off, tr("بدون مزامنة"), tr("بياناتك على هذا الجهاز بس"))
                way(.folder, tr("مجلد في iCloud Drive"), sync.folder.map { "«\($0)»" } ?? tr("تختار المجلد مرة وحدة، ويشتغل مع أي توقيع"))
                way(.auto, tr("iCloud تلقائي"), tr("بدون اختيار مجلد. يحتاج توقيع بحساب مطوّر مدفوع"))
                if sync.mode == .folder { Button(tr("غيّر المجلد")) { pick = .folder } }
            } header: { Text(tr("المزامنة")) } footer: { Text(tr("ينتقل بين أجهزتك: سجلك وتسبيحك، حفظك وأخطاؤك، علاماتك وختمتك، أذكارك وأحبابك. المدينة والتنبيهات تبقى لكل جهاز، والتسجيلات الصوتية ما تنتقل.")) }
            .row()
            Section {
                Button { out = Backup.make().map(Doc.init) } label: { Label(tr("احفظ نسخة بملف"), systemImage: "square.and.arrow.up") }
                Button { pick = .file } label: { Label(tr("استرجع من ملف"), systemImage: "square.and.arrow.down") }
            } header: { Text(tr("نسخة احتياطية")) } footer: { Text(tr("ملف واحد فيه كل بياناتك. أرسله لجوالك الجديد وافتحه بنَظْم.")) }
            .row()
        }
        .scrollContentBackground(.hidden).background(Backdrop(stone: .lapis, center: .top))
        .fileImporter(isPresented: Binding(get: { pick != nil }, set: { if !$0 { pick = nil } }), allowedContentTypes: pick == .folder ? [.folder] : [Backup.type, .data]) { [pick] r in
            guard case .success(let u) = r else { return }
            if pick == .folder { sync.use(u) } else if let c = Backup.read(u) { copy = c } else { note = tr("هذا الملف مو نسخة من نَظْم.") }
        }
        .sheet(item: $out) { ShareItem($0.url).presentationDetents([.medium, .large]) }
        .modifier(RestoreAsk(copy: $copy))
        .alert(note ?? "", isPresented: Binding(get: { note != nil }, set: { if !$0 { note = nil } })) { Button(tr("تمام")) {} }
        .onAppear(perform: paint).onChange(of: sync.state) { _ in paint() }.onChange(of: sync.mode) { _ in paint() }
    }
    private func paint() { let on: Bool = { if case .done = sync.state { return true }; return false }(); ring.levels = (0..<5).map { sync.mode == .off ? 0 : (on ? 1 : ($0 < 2 ? 0.7 : 0)) } }
    private var status: (String, String) {
        if sync.mode == .off { return (tr("المزامنة مقفلة"), tr("شغّلها من تحت، أو احفظ نسخة بملف")) }
        switch sync.state {
        case .idle, .busy: return (tr("نزامن…"), tr("أول مرة تاخذ شوي"))
        case .done(let d): return (tr("كل شي محفوظ"), sync.others.isEmpty ? tr("آخر مزامنة \(Fmt.full(d, .current)). ما فيه جهاز ثاني لسى") : tr("آخر مزامنة \(Fmt.full(d, .current))، مع \(sync.others.count) جهاز"))
        case .failed(let t): return (tr("ما زامنّا"), t)
        }
    }
    private func way(_ m: Sync.Mode, _ t: String, _ s: String) -> some View {
        Button { if m == .folder, sync.folder == nil { pick = .folder } else { sync.set(m) } } label: {
            HStack(spacing: 14) {
                GemIcon(stone: m == .off ? .moon : (m == .folder ? .lapis : .turquoise), lit: sync.mode == m, size: sync.mode == m ? 46 : 30).frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 1) { Text(t).foregroundStyle(.white); Text(s).font(.footnote).foregroundStyle(Color.secondary) }; Spacer(minLength: 0)
                if sync.mode == m { Image(systemName: "checkmark").foregroundStyle(.tint) }
            }
        }
        .accessibilityAddTraits(sync.mode == m ? .isSelected : [])
    }
}
/// سؤال الاسترجاع: من شاشة المزامنة، أو لما ينفتح الملف من برا التطبيق
struct RestoreAsk: ViewModifier {
    @Binding var copy: Backup.Copy?
    func body(content: Content) -> some View {
        content.confirmationDialog(tr("نسخة محفوظة بتاريخ \(copy.map { Fmt.dayMonth($0.at) } ?? "")"), isPresented: Binding(get: { copy != nil }, set: { if !$0 { copy = nil } }), titleVisibility: .visible) {
            Button(tr("ضفها على اللي عندي")) { if let c = copy { Backup.restore(c, replace: false) }; copy = nil }
            Button(tr("استبدل كل شي عندي"), role: .destructive) { if let c = copy { Backup.restore(c, replace: true) }; copy = nil }
            Button(tr("إلغاء"), role: .cancel) { copy = nil }
        } message: { Text(tr("الإضافة تجمع الاثنين وتبقي الأحدث. الاستبدال يرجّع كل شي مثل ما كان وقتها.")) }
    }
}
