import SwiftUI

// MARK: الختمة
struct KhatmaView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var store = QuranStore.shared
    @State private var ring = RingScene(30, [Stone.turquoise.material])
    @State private var days = 30
    @State private var ask = false
    private var juz: Int { let p = store.data.khatma?.page ?? 0; return p >= 604 ? 30 : max(0, Mushaf.shared.juz(ofAyah: Mushaf.shared.ayahs(onPage: max(1, p)).upperBound) - 1) }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                ZStack {
                    GemView(scene: ring).frame(height: 330).contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 4).onChanged { ring.drag($0.translation.width) }.onEnded { ring.release($0.predictedEndTranslation.width - $0.translation.width, back: true) })
                    VStack(spacing: 0) {
                        Text(verbatim: "\(Int((Double(store.data.khatma?.page ?? 0) / 604 * 100).rounded()))%").font(.system(size: 46, weight: .semibold, design: .rounded)).monospacedDigit()
                        Text(juz == 0 ? tr("ثلاثون جزءًا") : tr("أنهيت \(juz) من 30")).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .offset(y: -8).allowsHitTesting(false)
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(tr("تقدم الختمة")).accessibilityValue(tr("\(juz) من 30 جزءًا"))
                if let k = store.data.khatma, let r = store.portion {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(tr("ورد اليوم")).font(.subheadline.weight(.medium)).foregroundStyle(.tint)
                        Text(verbatim: tr("من صفحة \(r.lowerBound) إلى \(r.upperBound)")).font(.title2.bold())
                        Text(tr("تبدأ من سورة \(Mushaf.shared.surahs[Mushaf.shared.place(Mushaf.shared.ayahs(onPage: r.lowerBound).lowerBound).surah - 1].name)، وتقدر تقسّمها \(per(r.count)) بعد كل صلاة.")).font(.subheadline).foregroundStyle(.secondary)
                        Button { model.go(MushafStart(page: r.lowerBound, ayah: nil)) } label: { Text(tr("اقرأ الورد")).font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity) }.mainButton()
                    }
                    .padding(20).frame(maxWidth: .infinity, alignment: .leading).panel()
                    HStack { stat(tr("بدأت"), Fmt.dayMonth(k.start)); stat(tr("المدة"), Fmt.days(k.days)); stat(tr("ختمات"), "\(k.done)") }
                    Button(tr("إلغاء الختمة"), role: .destructive) { ask = true }.font(.subheadline)
                } else {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(tr("بكم يوم تبي تختم؟")).font(.title3.bold())
                        HStack(spacing: 8) {
                            ForEach([7, 15, 30, 60], id: \.self) { d in
                                Button { days = d; UISelectionFeedbackGenerator().selectionChanged() } label: {
                                    VStack(spacing: 2) { Text("\(d)").font(.system(.title2, design: .rounded).weight(.semibold)); Text(Lang.en ? "days" : d <= 10 ? "أيام" : "يوم").font(.caption).foregroundStyle(.secondary) }
                                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                                        .background(days == d ? AnyShapeStyle(.tint.opacity(0.22)) : AnyShapeStyle(.white.opacity(0.06)), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(days == d ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 1.5) }
                                }
                                .buttonStyle(Press())
                            }
                        }
                        Text(tr("يعني \(pages(Int((604.0 / Double(days)).rounded(.up)))) كل يوم.")).font(.subheadline).foregroundStyle(.secondary)
                        Button { store.data.khatma = .init(start: Date(), days: days); ring.fill(0) } label: { Text(tr("ابدأ الختمة")).font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity) }.mainButton()
                    }
                    .padding(20).panel()
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack { Text(tr("قراءتك اليوم")).font(.headline); Spacer(); Text(verbatim: tr("\(store.readToday) من \(store.data.pageGoal)")).monospacedDigit().foregroundStyle(.secondary) }
                    ProgressView(value: min(1, Double(store.readToday) / Double(max(1, store.data.pageGoal))))
                    Stepper(tr("هدفك: \(pages(store.data.pageGoal))"), value: $store.data.pageGoal, in: 1...60)
                }
                .padding(20).panel()
            }
            .padding(.horizontal, 20).padding(.bottom, 30)
        }
        .background(Backdrop(stone: .turquoise, center: .top))
        .onAppear { ring.idle = 0; ring.tilt = 0.5; ring.fill(juz, animated: false) }
        .onChange(of: store.data.khatma?.page) { _ in ring.fill(juz) }
        .confirmationDialog(tr("تلغي ختمتك الحالية؟"), isPresented: $ask, titleVisibility: .visible) { Button(tr("إلغاء الختمة"), role: .destructive) { store.data.khatma = nil; ring.fill(0) } }
    }
    private func per(_ n: Int) -> String { pages(Int((Double(n) / 5).rounded(.up))) }
    private func pages(_ n: Int) -> String { Fmt.pages(n) }
    private func stat(_ t: String, _ v: String) -> some View { VStack(spacing: 3) { Text(v).font(.headline).monospacedDigit(); Text(t).font(.footnote).foregroundStyle(.secondary) }.frame(maxWidth: .infinity).padding(.vertical, 14).panel(20) }
}

/// حديث من ملف المحتوى بنصه وتخريجه
struct Quote: View {
    let id: String
    var body: some View {
        if let q = Library.shared.quotes[id] {
            VStack(spacing: 8) { Text(q.h ?? "").font(.dhikr(23)).arabic().lineSpacing(8).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true); Text(q.s ?? "").font(.footnote).foregroundStyle(.secondary) }.frame(maxWidth: .infinity)
        }
    }
}

// MARK: أسماء الله الحسنى
struct NamesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var open: DivineName?
    private let names = Library.shared.names
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Quote(id: "names")
                if !model.prefs.known.isEmpty { Text(tr("حفظت \(model.prefs.known.count) من 99")).font(.headline).foregroundStyle(.tint) }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: 12) {
                    ForEach(Array(names.enumerated()), id: \.element.id) { i, n in
                        let on = model.prefs.known.contains(n.n), st = Stone.allCases[(i / 3 + i % 3) % 5]
                        Button { open = n } label: {
                            ZStack {
                                GemIcon(stone: st, lit: on, size: on ? 132 : 108)
                                Text(n.n).font(.mark(23)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5).frame(width: 70).shadow(color: .black.opacity(0.75), radius: 3, y: 1)
                            }
                            .frame(height: 112).frame(maxWidth: .infinity).contentShape(Rectangle())
                        }
                        .buttonStyle(Press()).accessibilityLabel(n.n).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                Text(tr("الأسماء كما جمعها الشيخ ابن عثيمين رحمه الله في القواعد المثلى، من القرآن والسنة.")).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.top, 8)
            }
            .padding(.horizontal, 16).padding(.vertical, 18)
        }
        .background(Backdrop(stone: .amber, center: .top))
        .sheet(item: $open) { n in NameDetail(start: n).modifier(SheetLook(dark: true, tint: Stone.amber.tint)) }
    }
}

struct NameDetail: View {
    let start: DivineName
    @EnvironmentObject private var model: AppModel
    @State private var i = 0
    @State private var scene = SoloScene()
    private let names = Library.shared.names
    private var name: DivineName { names[i] }
    private var stone: Stone { Stone.allCases[(i / 3 + i % 3) % 5] }
    var body: some View {
        let on = model.prefs.known.contains(name.n)
        ScrollView {
            VStack(spacing: 14) {
                ZStack {
                    GemView(scene: scene).frame(height: 400).padding(.vertical, -40)
                    Text(name.n).font(.mark(46)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.4).frame(width: 108).shadow(color: .black.opacity(0.8), radius: 6, y: 2).id(i).transition(.opacity)
                }
                .contentShape(Rectangle())
                .gesture(turn(6))
                VStack(spacing: 12) {
                    if let r = name.r, let p = Library.shared.quranPart(r) {
                        Text(p.verses.map(\.1).joined(separator: " ")).font(.mushaf(25)).arabic().lineSpacing(13).multilineTextAlignment(.center)
                        Text(verbatim: tr("\(p.title)، الآية \(p.verses[0].0)")).font(.footnote).foregroundStyle(.secondary)
                    } else {
                        if let h = name.h { Text(h).font(.dhikr(26)).arabic().lineSpacing(10).multilineTextAlignment(.center) }
                        if let s = name.s { Text(s).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                    }
                }
                .padding(.horizontal, 24).padding(.vertical, 10).frame(maxWidth: .infinity).contentShape(Rectangle()).simultaneousGesture(turn(16))
                HStack(spacing: 12) {
                    Button { step(-1) } label: { Image(systemName: "chevron.backward") }.quietButton().accessibilityLabel(tr("السابق")).disabled(i == 0)
                    Button { if on { model.prefs.known.remove(name.n) } else { model.prefs.known.insert(name.n); Feel.shared.done(model.prefs) }; scene.glow = on ? 0.15 : 1.1 } label: { Label(on ? tr("حفظته") : tr("علّمه محفوظ"), systemImage: on ? "checkmark" : "bookmark").font(.headline).foregroundStyle(.black) }.mainButton()
                    Button { step(1) } label: { Image(systemName: "chevron.forward") }.quietButton().accessibilityLabel(tr("التالي")).disabled(i == names.count - 1)
                }
                .padding(.top, 14)
            }
            .padding(.bottom, 30)
        }
        .background(Backdrop(stone: stone, center: .top, strength: 1.2))
        .onAppear { i = names.firstIndex { $0.n == start.n } ?? 0; look() }
    }
    /// السحبة تلف الحجر وتجيب الاسم اللي بعده، من الحجر أو من النص تحته
    private func turn(_ min: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: min)
            .onChanged { v in if abs(v.translation.width) > abs(v.translation.height) { scene.drag(v.translation.width) } }
            .onEnded { v in
                scene.release()
                if abs(v.predictedEndTranslation.width) > 160, abs(v.translation.width) > abs(v.translation.height) { step(v.translation.width * Lang.flow > 0 ? 1 : -1) }
            }
    }
    private func step(_ d: Int) { let n = i + d; guard names.indices.contains(n) else { return }; withAnimation(.easeInOut(duration: 0.25)) { i = n }; UISelectionFeedbackGenerator().selectionChanged(); look() }
    private func look() { scene.material = stone.material; scene.seed = i + 2; scene.glow = model.prefs.known.contains(name.n) ? 1.1 : 0.15 }
}

// MARK: الأدعية
struct DuaList: View {
    let ids: [String]
    let stone: Stone
    @EnvironmentObject private var model: AppModel
    @State private var part = 0
    @State private var share: String?
    @State private var card: ShareCard.Content?
    @State private var copied: Int?
    private var cats: [DhikrCategory] { ids.compactMap { Library.shared.category($0) } }
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                if cats.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(cats.enumerated()), id: \.offset) { i, c in
                                Button { withAnimation(.easeOut(duration: 0.18)) { part = i } } label: { Text(c.n).font(.subheadline.weight(.semibold)).foregroundStyle(i == part ? .black : .white).padding(.horizontal, 16).padding(.vertical, 9).background(i == part ? AnyShapeStyle(stone.tint) : AnyShapeStyle(.white.opacity(0.08)), in: Capsule()) }.buttonStyle(Press())
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .padding(.horizontal, -20)
                }
                ForEach(Array(cats[min(part, cats.count - 1)].i.enumerated()), id: \.offset) { i, d in item(i, d) }
            }
            .padding(20)
        }
        .background(Backdrop(stone: stone, center: .top))
        .sheet(isPresented: Binding(get: { share != nil }, set: { if !$0 { share = nil } })) { ShareItem(text: share ?? "").presentationDetents([.medium, .large]) }
        .sheet(item: $card) { CardMaker(content: $0).modifier(SheetLook(dark: true, tint: stone.tint)) }
    }
    private func item(_ i: Int, _ d: Dhikr) -> some View {
        let quran = d.q?.first.flatMap { Library.shared.quranPart($0) }, text = d.t ?? quran?.verses.map(\.1).joined(separator: " ") ?? ""
        let from = quran.map { p in tr("\(p.title)، الآية \(p.verses[0].0)") } ?? d.s ?? ""
        return VStack(spacing: 16) {
            Text(text).font(quran == nil ? .dhikr(model.prefs.fontSize * 0.92) : .mushaf(model.prefs.fontSize * 0.95)).lineSpacing(model.prefs.fontSize * 0.42).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 18) {
                Text(from).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button { UIPasteboard.general.string = Library.shared.copyText(d); copied = i } label: { Image(systemName: copied == i ? "checkmark" : "doc.on.doc") }.accessibilityLabel(tr("نسخ"))
                Button { share = Library.shared.copyText(d) } label: { Image(systemName: "square.and.arrow.up") }.accessibilityLabel(tr("مشاركة"))
                Button { card = .text(text, from, quran != nil) } label: { Image(systemName: "photo") }.accessibilityLabel(tr("بطاقة"))
            }
            .foregroundStyle(stone.tint)
        }
        .padding(20).frame(maxWidth: .infinity).panel()
    }
}

struct RuqyahView: View {
    @EnvironmentObject private var model: AppModel
    @State private var scene = SoloScene()
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                GemView(scene: scene).frame(height: 300).padding(.vertical, -20).contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 6).onChanged { scene.drag($0.translation.width) }.onEnded { _ in scene.release() }).accessibilityHidden(true)
                ForEach(["x-ruqq", "x-ruqs"].compactMap { Library.shared.category($0) }) { c in
                    Button { model.go(c) } label: {
                        HStack(spacing: 14) {
                            GemIcon(stone: c.id == "x-ruqq" ? .moon : .turquoise, lit: model.today.done.contains(c.id), size: 48)
                            VStack(alignment: .leading, spacing: 2) { Text(c.n).font(.title3.weight(.semibold)).foregroundStyle(.white); Text(c.id == "x-ruqq" ? tr("سور وآيات ثبتت الرقية بها") : tr("أدعية نبوية للرقية")).font(.subheadline).foregroundStyle(.secondary) }
                            Spacer(minLength: 0)
                        }
                        .padding(18).panel()
                    }
                    .buttonStyle(Press())
                }
                Quote(id: "ruqyah").padding(.top, 10)
            }
            .padding(.horizontal, 20).padding(.bottom, 30)
        }
        .background(Backdrop(stone: .moon, center: .top, strength: 1.3))
        .onAppear { scene.material = Stone.moon.material }
    }
}
