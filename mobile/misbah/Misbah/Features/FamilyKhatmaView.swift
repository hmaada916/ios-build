import SwiftUI
import CoreImage.CIFilterBuiltins

@MainActor
final class FamilyStore: ObservableObject {
    struct Data: Codable, Equatable { var list: [Family] = [] }
    static let shared = FamilyStore()
    @Published var data: Data { didSet { if data != oldValue { Saver.later(data, "family") } } }
    @Published var incoming: Family?                       // ختمة وصلت برسالة وأنا مو فيها
    @Published var note: String?
    private init() { data = Tolerant.load("family", or: Data()) }
    static var now: Int { Int(Date().timeIntervalSince1970) }

    func edit(_ id: String, _ f: (inout Family) -> Void) { if let i = data.list.firstIndex(where: { $0.id == id }) { f(&data.list[i]) } }
    static func code(_ c: Family) -> String { Family.mark + Family.text(((try? (c.packed() as NSData).compressed(using: .zlib)) as Foundation.Data?) ?? Foundation.Data()) }
    static func read(_ s: String) -> Family? {
        guard let t = Family.find(s), let d = Family.data(t), d.count < 20_000, let raw = try? (d as NSData).decompressed(using: .zlib), raw.length < 200_000 else { return nil }
        return Family.unpack(raw as Foundation.Data)
    }
    /// رسالة أو رابط: إذا الختمة عندي تنضم التحديثات، وإلا نسأله هو مين
    func receive(_ s: String) {
        guard let c = Self.read(s) else { note = tr("ما لقينا ختمة بهذا النص. انسخ الرسالة كاملة وجرّب."); return }
        if let i = data.list.firstIndex(where: { $0.id == c.id }) {
            let was = data.list[i]; data.list[i].merge(c); let d = data.list[i].done - was.done
            note = data.list[i].round > was.round ? tr("بدأت ختمة جديدة") : (d > 0 ? tr("وصل التحديث، وزادوا \(Fmt.ajza(d))") : tr("وصل التحديث"))
        } else { note = nil; incoming = c }
    }
    func join(_ c: Family, as id: String?, name: String) {
        var x = c; let t = Self.now
        if let id { x.me = id } else { let m = Family.Member(id: Family.code(6), name: name, stone: x.members.count % 5, at: t); x.members.append(m); x.me = m.id }
        data.list.removeAll { $0.id == x.id }; data.list.insert(x, at: 0); incoming = nil
    }
    static func message(_ c: Family) -> String {
        let left = max(0, c.days - (now - c.start) / 86400), rank = c.ranking.filter { c.score($0.id) > 0 }.prefix(5).map { "\($0.name) \(c.score($0.id))" }.joined(separator: tr("، "))
        var l = ["\(c.name) · \(tr("الختمة \(c.round)"))", c.done >= 30 ? tr("ختمنا، تقبّل الله من الجميع") : tr("خلّصنا \(c.done) من 30، وباقي \(Fmt.days(left))")]
        if !rank.isEmpty { l.append(rank) }
        l += ["", tr("للانضمام أو التحديث: انسخ الرسالة كاملة، وافتح نَظْم على «ختمة العائلة»، واضغط لصق."), "", code(c)]
        return l.joined(separator: "\n")
    }
    func demo() {
        guard RootView.shot != nil else { return }
        let t = Self.now; var c = Family(id: "demo", name: tr("ختمة بيت الوالد"), start: t - 86400 * 9, days: 30, at: t)
        for (i, n) in [tr(data: "سعود"), tr(data: "أمي"), tr("نورة"), tr("أبوي"), tr("فهد")].enumerated() { c.members.append(.init(id: "m\(i)", name: n, stone: i, at: t + i)) }
        c.deal(now: t); c.me = "m0"; for j in [0, 1, 2, 6, 7, 8, 9, 12, 13, 18, 19, 20, 24] { c.mark(j, true, now: t) }; data.list = [c]
    }
}

/// ختمة العائلة: ثلاثين حجر بلون أصحابها، تلفّها بيدك. وكل واحد يرسل تحديثه برسالة
struct FamilyView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var store = FamilyStore.shared
    @State private var ring = RingScene(30, [Stone.amber.material])
    @State private var at = 0
    @State private var make = false
    @State private var people = false
    @State private var qr = false
    @State private var send: String?
    private var c: Family? { store.data.list.indices.contains(at) ? store.data.list[at] : store.data.list.first }

    var body: some View {
        ScrollView { if let c { board(c) } else { empty } }
            .background(Backdrop(stone: .amber, center: .top))
            .toolbar {
                if !store.data.list.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            ForEach(Array(store.data.list.enumerated()), id: \.element.id) { i, x in Button { at = i } label: { if i == at { Label(x.name, systemImage: "checkmark") } else { Text(x.name) } } }
                            Divider()
                            Button { make = true } label: { Label(tr("ختمة جديدة"), systemImage: "plus") }
                            if let c { Button(role: .destructive) { store.data.list.removeAll { $0.id == c.id }; at = 0 } label: { Label(tr("اطلع من \(c.name)"), systemImage: "trash") } }
                        } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel(tr("خيارات"))
                    }
                }
            }
            .sheet(isPresented: $make) { FamilyMaker { store.data.list.insert($0, at: 0); at = 0; make = false }.modifier(SheetLook(dark: true, tint: Stone.amber.tint)).presentationDetents([.medium, .large]) }
            .sheet(item: $store.incoming) { x in FamilyJoin(c: x).modifier(SheetLook(dark: true, tint: Stone.amber.tint)).presentationDetents([.medium, .large]) }
            .sheet(isPresented: $people) { if let c { FamilyPeople(id: c.id).modifier(SheetLook(dark: true, tint: Stone.amber.tint)).presentationDetents([.medium, .large]) } }
            .sheet(isPresented: $qr) { if let c { FamilyQR(c: c).modifier(SheetLook(dark: true, tint: Stone.amber.tint)).presentationDetents([.medium, .large]) } }
            .sheet(isPresented: Binding(get: { send != nil }, set: { if !$0 { send = nil } })) { ShareItem(text: send ?? "").presentationDetents([.medium, .large]) }
            .alert(store.note ?? "", isPresented: Binding(get: { store.note != nil }, set: { if !$0 { store.note = nil } })) { Button(tr("تمام")) {} }
            .onAppear { paint() }.onChange(of: store.data) { _ in paint() }.onChange(of: at) { _ in paint() }
    }
    private func paint() {
        guard let c else { return }
        ring.materials = c.parts.map { p in Stone.allCases[c.member(p.who)?.stone ?? 0].material }; ring.levels = c.parts.map { $0.done ? 1 : 0 }; ring.tilt = 0.5
    }

    private var empty: some View {
        VStack(spacing: 18) {
            HStack(spacing: -14) { ForEach(Array(Stone.allCases.enumerated()), id: \.offset) { i, s in GemIcon(stone: s, lit: true, size: i == 2 ? 110 : 78).frame(width: i == 2 ? 88 : 66, height: 110) } }.padding(.top, 20)
            Text(tr("اختموا سوا")).font(.title.bold())
            Text(tr("ثلاثين جزء تتوزع على أهلك أو ربعك. كل واحد ينوّر أجزاءه، ويرسل تحديثه بالواتساب. بدون حسابات ولا تسجيل.")).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button { make = true } label: { Text(tr("ابدأ ختمة")).font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity) }.mainButton().padding(.top, 6)
            paste(tr("وصلتك دعوة؟ انسخ الرسالة كاملة ثم الصقها هنا."))
        }
        .padding(24)
    }
    private func paste(_ t: String) -> some View {
        HStack(spacing: 14) {
            Text(t).font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            PasteButton(payloadType: String.self) { l in let s = l.joined(separator: "\n"); Task { @MainActor in store.receive(s) } }.buttonBorderShape(.capsule).labelStyle(.titleAndIcon)
        }
        .padding(16).panel(22)
    }

    private func board(_ c: Family) -> some View {
        let left = max(0, c.days - (FamilyStore.now - c.start) / 86400), me = c.me.map { c.parts(of: $0) } ?? []
        return VStack(spacing: 20) {
            ZStack {
                GemView(scene: ring).frame(height: 310).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 4).onChanged { ring.drag($0.translation.width) }.onEnded { ring.release($0.predictedEndTranslation.width - $0.translation.width, back: false) })
                VStack(spacing: 0) {
                    Text(verbatim: "\(c.done)").font(.system(size: 54, weight: .semibold, design: .rounded)).monospacedDigit().numberRoll(c.done)
                    Text(tr("من 30 جزء")).font(.subheadline).foregroundStyle(.secondary)
                }
                .offset(y: -6).allowsHitTesting(false)
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(tr("تقدم ختمة العائلة")).accessibilityValue(tr("\(c.done) من 30")).padding(.bottom, -14)
            VStack(spacing: 2) { Text(c.name).font(.title2.bold()); Text(verbatim: "\(tr("الختمة \(c.round)")) · \(c.done >= 30 ? tr("ختمتوا، تقبّل الله") : (left == 0 ? tr("انتهت المدة، كمّلوا") : tr("باقي \(Fmt.days(left))")))").font(.subheadline).foregroundStyle(.secondary) }
            if c.done >= 30 { Button { store.edit(c.id) { $0.again(now: FamilyStore.now) } } label: { Text(tr("ابدأوا ختمة ثانية")).font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity) }.mainButton() }
            if !me.isEmpty { mine(c, me) }
            HStack(spacing: 10) {
                Button { send = FamilyStore.message(c) } label: { Label(tr("أرسل التحديث"), systemImage: "paperplane.fill").font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity) }.mainButton()
                Button { qr = true } label: { Image(systemName: "qrcode").font(.title3).padding(.vertical, 5) }.quietButton().accessibilityLabel(tr("رمز للكاميرا"))
            }
            paste(tr("وصلك تحديث من واحد منهم؟"))
            race(c)
            all(c)
        }
        .padding(.horizontal, 20).padding(.bottom, 30)
    }

    private func mine(_ c: Family, _ l: [Int]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Text(tr("أجزائي")).font(.headline); Spacer(); Text(verbatim: "\(l.filter { c.parts[$0].done }.count) / \(l.count)").monospacedDigit().foregroundStyle(.secondary) }
            ForEach(l, id: \.self) { j in
                let on = c.parts[j].done, a = Mushaf.shared.juz[j]
                HStack(spacing: 14) {
                    Button { store.edit(c.id) { $0.mark(j, !on, now: FamilyStore.now) }; if !on { Feel.shared.milestone(model.prefs) } } label: { GemIcon(stone: Stone.allCases[c.member(c.me)?.stone ?? 0], lit: on, size: on ? 58 : 40).frame(width: 46, height: 46) }
                        .buttonStyle(Press()).accessibilityLabel(tr("خلّصت الجزء \(j + 1)")).accessibilityAddTraits(on ? .isSelected : [])
                    VStack(alignment: .leading, spacing: 1) { Text(tr("الجزء \(j + 1)")).font(.body.weight(.semibold)); Text(tr("يبدأ من سورة \(Mushaf.shared.title(Mushaf.shared.place(a).surah))")).font(.footnote).foregroundStyle(.secondary) }
                    Spacer(minLength: 0)
                    Button { model.go(MushafStart(page: Mushaf.shared.page(ofAyah: a), ayah: a)) } label: { Text(tr("اقرأ")).font(.subheadline.weight(.semibold)) }.quietButton()
                }
            }
            Text(tr("اضغط الحجر إذا خلّصت الجزء، وأرسل التحديث لهم.")).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(18).panel()
    }
    /// التحدي: من خلّص أكثر
    private func race(_ c: Family) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Text(tr("التحدي")).font(.headline); Spacer(); Button { people = true } label: { Label(tr("الأعضاء"), systemImage: "person.2.fill") }.font(.subheadline) }
            ForEach(c.ranking) { m in
                let n = c.parts(of: m.id).count, d = c.score(m.id)
                HStack(spacing: 12) {
                    GemIcon(stone: Stone.allCases[m.stone], lit: d > 0, size: 40).frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack { Text(verbatim: m.name + (m.id == c.me ? " (\(tr("أنا")))" : "")).font(.body.weight(.medium)); Spacer(); Text(verbatim: "\(d) / \(n)").font(.subheadline).monospacedDigit().foregroundStyle(.secondary) }
                        GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(.white.opacity(0.1)); Capsule().fill(Stone.allCases[m.stone].tint).frame(width: n == 0 ? 0 : g.size.width * CGFloat(d) / CGFloat(n)) } }.frame(height: 5)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(18).panel()
    }
    private func all(_ c: Family) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(tr("كل الأجزاء")).font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 5), spacing: 12) {
                ForEach(0..<30, id: \.self) { j in
                    let p = c.parts[j], who = c.member(p.who)
                    Menu {
                        if p.who != nil { Button { store.edit(c.id) { $0.mark(j, !p.done, now: FamilyStore.now) } } label: { Label(p.done ? tr("رجّعه ما خلص") : tr("خلص"), systemImage: p.done ? "arrow.uturn.backward" : "checkmark") } }
                        Section(tr("خلّه مع")) { ForEach(c.members) { m in Button(m.name) { store.edit(c.id) { $0.take(j, m.id, now: FamilyStore.now) } } } }
                    } label: {
                        VStack(spacing: 3) {
                            ZStack { GemIcon(stone: who.map { Stone.allCases[$0.stone] } ?? .moon, lit: p.done, size: p.done ? 58 : 42).opacity(who == nil ? 0.4 : 1); Text(verbatim: "\(j + 1)").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.white).shadow(color: .black.opacity(0.7), radius: 2) }.frame(height: 46)
                            Text(who?.name ?? tr("فاضي")).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity).contentShape(Rectangle())
                    }
                    .accessibilityLabel(Text(verbatim: "\(tr("الجزء \(j + 1)"))، \(who?.name ?? tr("فاضي"))"))
                }
            }
            if c.parts.contains(where: { $0.who == nil && !$0.done }) { Button { store.edit(c.id) { $0.deal(now: FamilyStore.now) } } label: { Label(tr("وزّع الباقي بالتساوي"), systemImage: "shuffle") }.quietButton() }
        }
        .padding(18).panel()
    }
}

struct FamilyMaker: View {
    let done: (Family) -> Void
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = tr("ختمة العائلة")
    @State private var others = ""
    @State private var days = 30
    var body: some View {
        NavigationStack {
            Form {
                Section { TextField(tr("اسم الختمة"), text: $name); TextField(tr("اسمك"), text: $model.prefs.name) }
                Section { TextField(tr("نورة، فهد، أمي"), text: $others, axis: .vertical).lineLimit(1...4) } header: { Text(tr("مين معك؟")) } footer: { Text(tr("اكتب أسماءهم وبينها فاصلة. وتقدر تزيدهم بعدين.")) }
                Section { Picker(tr("المدة"), selection: $days) { ForEach([7, 10, 15, 30, 60], id: \.self) { Text(Fmt.days($0)).tag($0) } } }
            }
            .navigationTitle(tr("ختمة جديدة")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("إلغاء")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(tr("ابدأ")) { create() }.disabled(model.prefs.name.trimmingCharacters(in: .whitespaces).isEmpty || name.trimmingCharacters(in: .whitespaces).isEmpty) }
            }
        }
    }
    private func create() {
        let t = FamilyStore.now, l = [model.prefs.name] + others.components(separatedBy: CharacterSet(charactersIn: "،,\n")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var c = Family(id: Family.code(8), name: name.trimmingCharacters(in: .whitespaces), start: t, days: days, at: t)
        for (i, n) in l.prefix(30).enumerated() { c.members.append(.init(id: Family.code(6), name: String(n.prefix(24)), stone: i % 5, at: t + i)) }
        c.me = c.members[0].id; c.deal(now: t); done(c)
    }
}
struct FamilyJoin: View {
    let c: Family
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section { ForEach(c.members) { m in Button { FamilyStore.shared.join(c, as: m.id, name: ""); if model.prefs.name.isEmpty { model.prefs.name = m.name }; dismiss() } label: { HStack(spacing: 14) { GemIcon(stone: Stone.allCases[m.stone], lit: true, size: 40).frame(width: 34, height: 34); Text(m.name).foregroundStyle(.white); Spacer(); Text(Fmt.ajza(c.parts(of: m.id).count)).font(.footnote).foregroundStyle(.secondary) } } } } header: { Text(tr("أنت مين فيهم؟")) }
                Section { TextField(tr("اسمك"), text: $model.prefs.name); Button(tr("انضم باسم جديد")) { FamilyStore.shared.join(c, as: nil, name: model.prefs.name.trimmingCharacters(in: .whitespaces)); dismiss() }.disabled(model.prefs.name.trimmingCharacters(in: .whitespaces).isEmpty) } footer: { Text(tr("بعد ما تنضم خذ أي جزء فاضي، وأرسل لهم التحديث.")) }
            }
            .navigationTitle(c.name).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("إلغاء")) { dismiss() } } }
        }
    }
}
struct FamilyPeople: View {
    let id: String
    @ObservedObject private var store = FamilyStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    var body: some View {
        NavigationStack {
            List {
                if let c = store.data.list.first(where: { $0.id == id }) {
                    Section {
                        ForEach(c.members) { m in
                            HStack(spacing: 14) {
                                Button { store.edit(id) { x in if let i = x.members.firstIndex(where: { $0.id == m.id }) { x.members[i].stone = (m.stone + 1) % 5; x.members[i].at = FamilyStore.now } } } label: { GemIcon(stone: Stone.allCases[m.stone], lit: true, size: 40).frame(width: 34, height: 34) }.buttonStyle(.plain).accessibilityLabel(tr("غيّر حجر \(m.name)"))
                                Text(m.name); Spacer(); Text(Fmt.ajza(c.parts(of: m.id).count)).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .onDelete { s in for m in s.map({ c.members[$0] }) where m.id != c.me { store.edit(id) { $0.remove(m.id, now: FamilyStore.now) } } }
                    } footer: { Text(tr("اضغط الحجر يتغيّر لونه، واسحب الاسم عشان تشيله وتفضى أجزاؤه.")) }
                    Section { TextField(tr("اسم جديد"), text: $name); Button(tr("أضفه")) { store.edit(id) { x in x.members.append(.init(id: Family.code(6), name: String(name.trimmingCharacters(in: .whitespaces).prefix(24)), stone: x.members.count % 5, at: FamilyStore.now)) }; name = "" }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty) }
                }
            }
            .navigationTitle(tr("الأعضاء")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("تم")) { dismiss() } } }
        }
    }
}
/// رمز للكاميرا: يفتح نَظْم على الختمة على طول
struct FamilyQR: View {
    let c: Family
    @State private var image: UIImage?
    var body: some View {
        VStack(spacing: 18) {
            Text(c.name).font(.title2.bold())
            Group { if let image { Image(uiImage: image).interpolation(.none).resizable().scaledToFit() } else { ProgressView() } }.frame(width: 260, height: 260).padding(16).background(.white, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            Text(tr("يفتح كاميرته على الرمز، ويطلع له نَظْم على ختمتكم.")).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(28).frame(maxWidth: .infinity, maxHeight: .infinity).background(Backdrop(stone: .amber, center: .top))
        .task {
            let f = CIFilter.qrCodeGenerator(); f.message = Data("nazm://join?c=\(FamilyStore.code(c))".utf8); f.correctionLevel = "L"
            if let o = f.outputImage, let g = CIContext().createCGImage(o, from: o.extent) { image = UIImage(cgImage: g) }
        }
    }
}
