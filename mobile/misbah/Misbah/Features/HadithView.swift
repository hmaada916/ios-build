import SwiftUI
import AVFoundation
import Speech

/// الأحاديث: ثلاث كتب، وبحث يفهم كلامك
struct HadithView: View {
    @EnvironmentObject private var model: AppModel
    @State private var q = RootView.shot == "hadith-search" ? (Lang.en ? "I feel sad" : "ضايق صدري") : ""
    @State private var open: Reading?
    @State private var ear = false
    private let h = Hadith.shared
    struct Reading: Identifiable { let list: [Hadith.Ref], at: Int; var id: Int { list.isEmpty ? -1 : list[at].at } }
    private static let stones: [Stone] = [.amber, .moon, .turquoise]
    var body: some View {
        List {
            if !q.trimmingCharacters(in: .whitespaces).isEmpty { FoundHadith(q: q) { open = $0 } } else {
                if let r = today { Section { Button { open = Reading(list: h.chapter(r.book, r.chapter), at: r.item) } label: { VStack(alignment: .leading, spacing: 10) { Text(tr("حديث اليوم")).font(.subheadline.weight(.medium)).foregroundStyle(.tint); Text(h.text(r)).font(.dhikr(21)).lineSpacing(8).lineLimit(6).foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading).arabic(); Text(tr(data: h.books[r.book].n)).font(.footnote).foregroundStyle(Color.secondary) }.padding(.vertical, 6) } }.row() }
                Section {
                    ForEach(Array(h.books.enumerated()), id: \.element.id) { b, x in
                        NavigationLink { HadithBookView(book: b) { open = $0 } } label: {
                            HStack(spacing: 14) { GemIcon(stone: Self.stones[b % 3], size: 46).frame(width: 46, height: 46); VStack(alignment: .leading, spacing: 2) { Text(tr(data: x.n)).font(.headline); Text(Fmt.hadiths(x.ch.reduce(0) { $0 + $1.i.count })).font(.subheadline).foregroundStyle(.secondary) } }.padding(.vertical, 5)
                        }
                    }
                }
                .row()
                let saved = model.prefs.hadith.compactMap { h.ref($0) }
                if !saved.isEmpty { Section(tr("المحفوظ")) { ForEach(Array(saved.enumerated()), id: \.element) { i, r in HadithRow(r: r) { open = Reading(list: saved, at: i) } } }.row() }
            }
        }
        .scrollContentBackground(.hidden).background(Backdrop(stone: .agate, center: .top))
        .searchable(text: $q, placement: .navigationBarDrawer(displayMode: .always), prompt: tr("اكتب اللي بخاطرك، مثل: ضايق صدري"))
        .toolbar { ToolbarItem(placement: .primaryAction) { Button { ear = true } label: { Image(systemName: "mic.fill") }.accessibilityLabel(tr("ابحث بصوتك")) } }
        .sheet(isPresented: $ear) { VoiceSearch { q = $0 }.modifier(SheetLook(dark: true, tint: Stone.agate.tint)).presentationDetents([.medium]) }
        .sheet(item: $open) { HadithReader(list: $0.list, at: $0.at).modifier(SheetLook(dark: true, tint: Stone.agate.tint)) }
        .onAppear { if RootView.shot == "hadith-read" { open = Reading(list: h.chapter(0, 0), at: 12) } }
    }
    /// واحد من الأربعين كل يوم
    private var today: Hadith.Ref? { let n = h.books.prefix(2).reduce(0) { $0 + $1.ch.reduce(0) { $0 + $1.i.count } }; return n == 0 ? nil : h.all[Int(model.now.timeIntervalSince1970 / 86400) * 5 % n] }
}
struct HadithRow: View {
    let r: Hadith.Ref, go: () -> Void
    var body: some View {
        Button(action: go) {
            VStack(alignment: .leading, spacing: 6) { Text(Hadith.shared.text(r)).font(.dhikr(18)).lineSpacing(6).lineLimit(3).foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading).arabic(); Text(Hadith.shared.source(r)).font(.caption).foregroundStyle(Color.secondary) }.padding(.vertical, 4).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }
    }
}
struct HadithBookView: View {
    let book: Int, open: (HadithView.Reading) -> Void
    private var b: Hadith.Book { Hadith.shared.books[book] }
    var body: some View {
        List {
            if b.ch.count == 1 { rows(0) } else {
                ForEach(b.ch.indices, id: \.self) { c in NavigationLink { List { rows(c) }.scrollContentBackground(.hidden).background(Backdrop(stone: .agate, center: .top)).navigationTitle(tr(data: b.ch[c].n)) } label: { HStack { Text(tr(data: b.ch[c].n)); Spacer(); Text(verbatim: "\(b.ch[c].i.count)").foregroundStyle(.secondary).monospacedDigit() }.padding(.vertical, 4) } }.row()
            }
        }
        .scrollContentBackground(.hidden).background(Backdrop(stone: .agate, center: .top)).navigationTitle(tr(data: b.n)).navigationBarTitleDisplayMode(.inline)
    }
    private func rows(_ c: Int) -> some View { let l = Hadith.shared.chapter(book, c); return ForEach(Array(l.enumerated()), id: \.element) { i, r in HadithRow(r: r) { open(.init(list: l, at: i)) } }.row() }
}
/// نتائج الحديث: اللي فيه كلامك بالنص، ثم الأقرب لمعناه
struct FoundHadith: View {
    let q: String
    var few = false
    let open: (HadithView.Reading) -> Void
    @State private var exact: [Hadith.Ref] = []
    @State private var close: [Hadith.Ref] = []
    @State private var done = ""
    var body: some View {
        Group {
            if !exact.isEmpty { Section(tr("أحاديث فيها كلامك")) { rows(few ? Array(exact.prefix(4)) : exact, exact) }.row() }
            if !close.isEmpty { Section(tr("أحاديث قريبة من معناه")) { rows(few ? Array(close.prefix(5)) : close, close) }.row() }
            if exact.isEmpty, close.isEmpty, !few { Text(done == q ? tr("ما لقينا «\(q)». جرّب تكتبها بكلام ثاني.") : " ").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 40).listRowBackground(Color.clear) }
        }
        .task(id: q) {
            let t = q; try? await Task.sleep(nanoseconds: 220_000_000); guard !Task.isCancelled else { return }
            let r = await Task.detached(priority: .userInitiated) { () -> ([Hadith.Ref], [Hadith.Ref]) in let e = Hadith.shared.search(t); return (e, Sense.shared.hadith(t, except: Set(e.map(\.at)))) }.value
            if !Task.isCancelled { exact = r.0; close = r.1; done = t; if RootView.shot != nil { NSLog("MISBAH hadith \(r.0.count) \(r.1.count)") } }
        }
    }
    private func rows(_ l: [Hadith.Ref], _ all: [Hadith.Ref]) -> some View { ForEach(Array(l.enumerated()), id: \.element) { i, r in HadithRow(r: r) { open(.init(list: all, at: i)) } } }
}

/// حديث واحد، وتتنقل بالسحب
struct HadithReader: View {
    let list: [Hadith.Ref]
    @State var at: Int
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var pull: CGFloat = 0
    @State private var card: ShareCard.Content?
    @State private var share: String?
    private var r: Hadith.Ref { list[at] }
    private var key: String { Hadith.shared.key(r) }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    GemIcon(stone: .agate, lit: model.prefs.hadith.contains(key), size: 96).frame(height: 80).rotation3DEffect(.degrees(Double(pull) / 3), axis: (0, 1, 0))
                    Text(Hadith.shared.text(r)).font(.dhikr(model.prefs.fontSize * 0.9)).lineSpacing(model.prefs.fontSize * 0.42).frame(maxWidth: .infinity, alignment: .leading).arabic().textSelection(.enabled)
                    Text(Hadith.shared.source(r)).font(.subheadline).foregroundStyle(.tint).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(24).padding(.bottom, 40).offset(x: pull).id(at)
            }
            .simultaneousGesture(DragGesture(minimumDistance: 24)
                .onChanged { v in if abs(v.translation.width) > abs(v.translation.height) * 1.6 { pull = v.translation.width * 0.5 } }
                .onEnded { v in let w = v.predictedEndTranslation.width; if abs(pull) > 40 || (abs(w) > 160 && abs(pull) > 12) { step(w * Lang.flow > 0 ? 1 : -1) } else { withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { pull = 0 } } })
            .background(Backdrop(stone: .agate, center: .top))
            .navigationTitle(tr("\(at + 1) من \(list.count)")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(tr("إغلاق")) }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button { if let i = model.prefs.hadith.firstIndex(of: key) { model.prefs.hadith.remove(at: i) } else { model.prefs.hadith.insert(key, at: 0); Feel.shared.bead(model.prefs) } } label: { Image(systemName: model.prefs.hadith.contains(key) ? "bookmark.fill" : "bookmark") }.accessibilityLabel(tr("احفظ الحديث"))
                    Menu {
                        Button { share = Hadith.shared.text(r) + "\n\n" + Hadith.shared.source(r) } label: { Label(tr("مشاركة"), systemImage: "square.and.arrow.up") }
                        Button { UIPasteboard.general.string = Hadith.shared.text(r) } label: { Label(tr("نسخ"), systemImage: "doc.on.doc") }
                        Button { card = .text(Hadith.shared.text(r), Hadith.shared.source(r), false) } label: { Label(tr("بطاقة صورة"), systemImage: "photo") }
                    } label: { Image(systemName: "ellipsis") }.accessibilityLabel(tr("خيارات"))
                }
            }
        }
        .sheet(item: $card) { CardMaker(content: $0).modifier(SheetLook(dark: true, tint: Stone.agate.tint)) }
        .sheet(isPresented: Binding(get: { share != nil }, set: { if !$0 { share = nil } })) { ShareItem(text: share ?? "").presentationDetents([.medium, .large]) }
    }
    private func step(_ d: Int) {
        let n = at + d; guard list.indices.contains(n) else { withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { pull = 0 }; return }
        UISelectionFeedbackGenerator().selectionChanged(); let side: CGFloat = pull > 0 ? 1 : -1
        withAnimation(.easeIn(duration: 0.12)) { pull = side * 420 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { at = n; pull = -side * 300; withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) { pull = 0 } }
    }
}

// MARK: البحث بالصوت
@MainActor
final class Dictation: ObservableObject {
    @Published private(set) var text = ""
    @Published private(set) var level: CGFloat = 0
    @Published private(set) var on = false
    @Published var note: String?
    var done: ((String) -> Void)?
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?, task: SFSpeechRecognitionTask?, quiet: Task<Void, Never>?

    func start() async {
        let speech = await withCheckedContinuation { k in SFSpeechRecognizer.requestAuthorization { k.resume(returning: $0 == .authorized) } }
        let mic = await withCheckedContinuation { k in AVAudioSession.sharedInstance().requestRecordPermission { k.resume(returning: $0) } }
        guard speech, mic else { note = tr("اسمح للتطبيق بالمايك والتعرف على الكلام من إعدادات الآيفون."); return }
        guard let rec = SFSpeechRecognizer(locale: Locale(identifier: Lang.en ? "en-US" : "ar-SA")), rec.isAvailable else { note = tr("التعرف على الكلام غير متاح الحين. تأكد من الإنترنت."); return }
        do {
            let s = AVAudioSession.sharedInstance(); try s.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .duckOthers]); try s.setActive(true)
            let i = engine.inputNode, f = i.outputFormat(forBus: 0); guard f.sampleRate > 0 else { throw CocoaError(.featureUnsupported) }
            let r = SFSpeechAudioBufferRecognitionRequest(); r.shouldReportPartialResults = true; r.taskHint = .search; if rec.supportsOnDeviceRecognition { r.requiresOnDeviceRecognition = true }; request = r
            i.installTap(onBus: 0, bufferSize: 1024, format: f) { [weak self] b, _ in
                r.append(b); var e: Float = 0; if let c = b.floatChannelData?[0] { for k in stride(from: 0, to: Int(b.frameLength), by: 4) { e = max(e, abs(c[k])) } }
                let v = CGFloat(min(1, e * 6)); DispatchQueue.main.async { self?.level = (self?.level ?? 0) * 0.6 + v * 0.4 }
            }
            engine.prepare(); try engine.start(); on = true; note = nil
            task = rec.recognitionTask(with: r) { [weak self] x, e in
                let t = x?.bestTranscription.formattedString, end = e != nil || x?.isFinal == true
                Task { @MainActor in guard let self, self.on else { return }; if let t, !t.isEmpty { self.text = t; self.wait() }; if end { self.finish() } }
            }
            wait(6)
        } catch { note = tr("ما قدرنا نفتح المايك الحين."); stop() }
    }
    /// سكت ثانية ونص: نعتبره خلّص
    private func wait(_ s: Double = 1.5) { quiet?.cancel(); quiet = Task { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)); if !Task.isCancelled { finish() } } }
    func finish() { guard on else { return }; stop(); if !text.isEmpty { done?(text) } else { note = tr("ما سمعنا شي. اضغط الحجر وجرّب مرة ثانية.") } }
    func stop() {
        quiet?.cancel(); on = false; level = 0; if engine.isRunning { engine.stop() }; engine.inputNode.removeTap(onBus: 0)
        request?.endAudio(); task?.cancel(); request = nil; task = nil; Library.audio(false)
    }
}
/// ورقة تسمعك: الحجر ينبض مع صوتك، وأول ما تسكت يبحث
struct VoiceSearch: View {
    let found: (String) -> Void
    @StateObject private var ear = Dictation()
    @State private var scene = SoloScene()
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 14) {
            GemView(scene: scene).frame(height: 220).contentShape(Rectangle()).onTapGesture { if ear.on { ear.finish() } else { Task { await ear.start() } } }
                .scaleEffect(1 + ear.level * 0.22).animation(.easeOut(duration: 0.12), value: ear.level).accessibilityLabel(tr("ابحث بصوتك")).accessibilityAddTraits(.isButton)
            Text(verbatim: ear.text.isEmpty ? (ear.note ?? tr("قل اللي بخاطرك")) : ear.text).font(.title2.weight(.semibold)).multilineTextAlignment(.center).frame(minHeight: 60)
            if ear.text.isEmpty, ear.note == nil { Text(tr("مثل: «ما أقدر أنام» أو «علي ديون»")).font(.subheadline).foregroundStyle(.secondary) }
        }
        .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).background(Backdrop(stone: .agate, center: .center))
        .onAppear { ear.done = { found($0); dismiss() }; if RootView.shot == nil { Task { await ear.start() } } }
        .onChange(of: ear.level) { scene.glow = 0.3 + $0 }
        .onDisappear { ear.stop() }
    }
}
