import SwiftUI

/// رفيق الحفظ: درس اليوم، والمراجعة القريبة والبعيدة، وأسبوعك. ثلاثين حجر للأجزاء تلفّها بيدك
struct PlanView: View {
    static var report = false                 // من التنبيه: يفتح التقرير على طول
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var store = PlanStore.shared
    @ObservedObject private var hifz = Hifz.shared
    @ObservedObject private var nafis = Nafis.shared
    @State private var ring = RingScene(30, [Stone.turquoise.material])
    @State private var held: Set<Int> = []
    @State private var end: Date?
    @State private var edit = false
    @State private var known = false
    @State private var report = false
    @State private var pay = false
    private var m: Mushaf { .shared }

    var body: some View {
        Group { if let p = store.plan { board(p) } else { PlanMaker { store.start($0) } } }
            .background(Backdrop(stone: .turquoise, center: .top))
            .sheet(isPresented: $edit) { NavigationStack { PlanMaker(old: store.plan) { store.change($0); edit = false } }.modifier(SheetLook(dark: true, tint: Stone.turquoise.tint)) }
            .sheet(isPresented: $known) { KnownSurahs().modifier(SheetLook(dark: true, tint: Stone.turquoise.tint)) }
            .sheet(isPresented: $report) { NavigationStack { WeekReport() }.modifier(SheetLook(dark: true, tint: Stone.turquoise.tint)) }
            .sheet(isPresented: $pay) { NafisView().modifier(SheetLook(dark: true, tint: model.stone.tint)) }
            .onAppear { store.prepare(); count(); if RootView.shot == "report" || (Self.report && nafis.active) { report = true; Self.report = false } }
            .onChange(of: store.data) { _ in count() }
            .onChange(of: hifz.data.pages.count) { _ in count() }
    }
    private func count() { held = store.held; end = store.end(held); ring.levels = store.juz(held).map { CGFloat($0) } }

    private func board(_ p: HifzPlan) -> some View {
        ScrollView {
            VStack(spacing: 22) {
                ZStack {
                    GemView(scene: ring).frame(height: 300).contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 4).onChanged { ring.drag($0.translation.width) }.onEnded { ring.release($0.predictedEndTranslation.width - $0.translation.width, back: false) })
                    VStack(spacing: 0) {
                        Text(verbatim: "\(held.count)").font(.system(size: 50, weight: .semibold, design: .rounded)).monospacedDigit().numberRoll(held.count)
                        Text(tr("آية محفوظة")).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .offset(y: -6).allowsHitTesting(false)
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(tr("محفوظك من المصحف")).accessibilityValue(Fmt.ayat(held.count))
                .padding(.bottom, -10)
                today(p)
                near(p)
                far
                week
                VStack(alignment: .leading, spacing: 14) {
                    if let end { HStack { Label(tr("تختم خطتك"), systemImage: "flag.checkered").foregroundStyle(.secondary); Spacer(); Text(Fmt.hijri(end, model.prefs.place.timeZone, "MMMM yyyy")).fontWeight(.semibold) }.font(.subheadline) }
                    HStack(spacing: 10) {
                        Button { edit = true } label: { Label(tr("عدّل الخطة"), systemImage: "slider.horizontal.3") }.quietButton()
                        Button { known = true } label: { Label(tr("محفوظي"), systemImage: "plus") }.quietButton()
                    }
                    .font(.subheadline.weight(.medium))
                }
                .padding(18).frame(maxWidth: .infinity, alignment: .leading).panel()
            }
            .padding(.horizontal, 20).padding(.bottom, 30)
        }
    }

    // MARK: درس اليوم
    @ViewBuilder private func today(_ p: HifzPlan) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            switch store.today {
            case .lesson(let l):
                HStack(alignment: .firstTextBaseline) { Text(tr("درس اليوم")).font(.subheadline.weight(.medium)).foregroundStyle(.tint); Spacer(); Text(Fmt.words(PlanStore.words(l))).font(.footnote).foregroundStyle(.secondary) }
                Text(PlanStore.title(l)).font(.title2.bold())
                Text(wordsText(m.words(ofAyah: l.from)) { _ in Color.primary.opacity(0.9) }).font(.mushaf(23)).lineSpacing(10).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading).arabic()
                HStack(spacing: 0) { bead(tr("اسمعه"), l.heard, .lapis); bead(tr("اقرأه"), l.read, .amber); bead(tr("سمّعه"), false, .turquoise) }
                Button { model.go(MushafStart(page: m.page(ofAyah: l.from), ayah: l.from, lesson: l.id)) } label: { Text(l.heard || l.read ? tr("كمّل الدرس") : tr("ابدأ الدرس")).font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity) }.mainButton()
            case .done(let n):
                HStack(spacing: 16) {
                    GemIcon(stone: .turquoise, lit: true, size: 84).frame(width: 64, height: 64)
                    VStack(alignment: .leading, spacing: 4) { Text(tr("خلّصت درس اليوم")).font(.title3.bold()); Text(n == 1 ? tr("راجعه بصلاتك، وبكرة نختبرك فيه.") : tr("أخذت أكثر من درس اليوم. راجعها بصلاتك.")).font(.subheadline).foregroundStyle(.secondary) }
                }
                Button { store.prepare(extra: true) } label: { Label(tr("خذ درس زيادة"), systemImage: "plus") }.quietButton()
            case .rest:
                HStack(spacing: 16) { GemIcon(stone: .moon, size: 60).frame(width: 60, height: 60); VStack(alignment: .leading, spacing: 4) { Text(tr("اليوم راحة من الجديد")).font(.title3.bold()); Text(tr("راجع اللي حفظته، وترجع للجديد بيومه.")).font(.subheadline).foregroundStyle(.secondary) } }
                Button { store.prepare(extra: true) } label: { Label(tr("خذ درس اليوم"), systemImage: "plus") }.quietButton()
            case .complete, .none:
                HStack(spacing: 16) { GemIcon(stone: .amber, lit: true, size: 84).frame(width: 64, height: 64); VStack(alignment: .leading, spacing: 4) { Text(tr("ختمت خطتك")).font(.title3.bold()); Text(tr("ما شاء الله. خلّك على المراجعة، أو عدّل الخطة وكمّل.")).font(.subheadline).foregroundStyle(.secondary) } }
            }
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Stone.turquoise.tint.opacity(0.2), Stone.turquoise.tint.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
    private func bead(_ t: String, _ on: Bool, _ s: Stone) -> some View {
        VStack(spacing: 4) { GemIcon(stone: s, lit: on, size: on ? 58 : 40).frame(height: 50); Text(t).font(.footnote.weight(.medium)).foregroundStyle(on ? AnyShapeStyle(s.tint) : AnyShapeStyle(.secondary)) }.frame(maxWidth: .infinity).accessibilityElement(children: .combine).accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: المراجعة
    @ViewBuilder private func near(_ p: HifzPlan) -> some View {
        let l = p.near()
        if !l.isEmpty {
            card(tr("مراجعة قريبة"), tr("دروسك الجديدة قبل ما تنساها")) {
                ForEach(l.prefix(4)) { x in
                    row(PlanStore.title(x), Fmt.words(PlanStore.words(x)), .lapis) { model.go(MushafStart(page: m.page(ofAyah: x.from), ayah: x.from, lesson: x.id)) }
                }
            }
        }
    }
    @ViewBuilder private var far: some View {
        let due = hifz.due
        card(tr("مراجعة بعيدة"), hifz.data.pages.isEmpty ? tr("علّم السور اللي تحفظها من «محفوظي»، ونوزّعها على أيامك") : (due.isEmpty ? tr("ما عندك صفحات اليوم") : tr("صفحات حان وقتها"))) {
            ForEach(due.prefix(3), id: \.self) { p in row(tr("صفحة \(p)"), m.title(page: p), .turquoise) { model.go(MushafStart(page: p, ayah: nil, review: true)) } }
            if due.count > 3 { Text(tr("وغيرها \(Fmt.pages(due.count - 3))")).font(.footnote).foregroundStyle(.secondary) }
        }
    }
    private func card<C: View>(_ t: String, _ s: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) { Text(t).font(.headline); Text(s).font(.footnote).foregroundStyle(.secondary) }
            c()
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).panel()
    }
    private func row(_ t: String, _ s: String, _ st: Stone, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            HStack(spacing: 14) { GemIcon(stone: st, size: 34).frame(width: 34, height: 34); VStack(alignment: .leading, spacing: 1) { Text(t).font(.body.weight(.medium)).foregroundStyle(.white); Text(s).font(.footnote).foregroundStyle(.secondary) }; Spacer(); Image(systemName: "mic.fill").foregroundStyle(.tint) }.contentShape(Rectangle())
        }
        .buttonStyle(Press())
    }

    // MARK: الأسبوع
    private var week: some View {
        let w = store.week()
        return Button { if nafis.active { report = true } else { pay = true } } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack { Text(tr("تقرير الأسبوع")).font(.headline).foregroundStyle(.white); Spacer(); if nafis.active { Text(tr("افتحه وشاركه")).font(.subheadline).foregroundStyle(.tint) } else { Image(systemName: "lock.fill").foregroundStyle(.secondary) } }
                WeekBeads(days: w.days)
            }
            .padding(18).panel()
        }
        .buttonStyle(Press())
    }
}

/// سبع خرزات، تنوّر بقدر تسميع اليوم
struct WeekBeads: View {
    let days: [Int]
    var size: CGFloat = 40
    static var names: [String] { [tr("أحد"), tr("اثنين"), tr("ثلاثاء"), tr("أربعاء"), tr("خميس"), tr("جمعة"), tr("سبت")] }
    var body: some View {
        let top = max(1, days.max() ?? 1), today = Calendar.current.component(.weekday, from: Date()) - 1
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                VStack(spacing: 4) {
                    GemIcon(stone: .turquoise, lit: days[i] > 0, size: days[i] > 0 ? size * (0.95 + 0.4 * CGFloat(days[i]) / CGFloat(top)) : size * 0.8).frame(height: size * 1.15).opacity(days[i] > 0 ? 1 : 0.5)
                    Text(Self.names[i]).font(.caption2).foregroundStyle(i == today ? .primary : .secondary).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity).accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: "\(Self.names[i])، \(Fmt.words(days[i]))"))
            }
        }
    }
}

// MARK: الخطة
/// أربع أسئلة، والباقي علينا
struct PlanMaker: View {
    var old: HifzPlan?
    let done: (HifzPlan) -> Void
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var p = HifzPlan()
    @State private var remind = false
    @State private var known = false
    @State private var drop = false
    private static var sizes: [(Int, String, String)] { [(3, tr("3 أسطر"), tr("خفيف")), (5, tr("5 أسطر"), tr("متوسط")), (8, tr("نص صفحة"), tr("جاد")), (15, Lang.en ? "1 page" : "صفحة", tr("قوي")), (30, Fmt.pages(2), tr("مكثّف"))] }
    private var end: Date? {
        let m = PlanStore.map, held = PlanStore.shared.held
        return p.finish(m, words: p.route.reduce(0) { n, s in n + m.ayahs(s).reduce(0) { held.contains($1) ? $0 : $0 + m.words[$1 + 1] - m.words[$1] } })
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if old == nil {
                    VStack(spacing: 8) {
                        GemIcon(stone: .turquoise, lit: true, size: 150).frame(height: 126)
                        Text(tr("نحفظ سوا، من الصفر")).font(.title.bold())
                        Text(tr("درس صغير كل يوم: تسمعه، تقراه، وتسمّعه غيب. ونرجّعه لك قبل ما تنساه.")).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity).padding(.top, 4)
                }
                block(tr("من وين نبدأ؟")) {
                    HStack(spacing: 10) {
                        choice(tr("من الناس"), tr("الأقصر أول"), p.order == .up && p.first == 114) { p.order = .up; p.first = 114 }
                        choice(tr("من البقرة"), tr("ترتيب المصحف"), p.order == .down && p.first == 2) { p.order = .down; p.first = 2 }
                    }
                    HStack {
                        Text(tr("أو سورة معيّنة")).foregroundStyle(.secondary); Spacer()
                        Picker("", selection: $p.first) { ForEach(1...114, id: \.self) { Text(Mushaf.shared.title($0)).tag($0) } }.labelsHidden()
                        Picker("", selection: $p.order) { Text(tr("وبعدها طالع للبقرة")).tag(HifzPlan.Order.up); Text(tr("وبعدها نازل للناس")).tag(HifzPlan.Order.down) }.labelsHidden()
                    }
                    .font(.subheadline)
                }
                block(tr("كم كل يوم؟")) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) { ForEach(Self.sizes, id: \.0) { n, t, s in choice(t, s, p.lines == n) { p.lines = n } } }
                }
                block(tr("أي أيام؟")) {
                    HStack(spacing: 0) {
                        ForEach(1...7, id: \.self) { d in
                            let on = p.days.contains(d)
                            Button { if on { if p.days.count > 1 { p.days.remove(d) } } else { p.days.insert(d) }; UISelectionFeedbackGenerator().selectionChanged() } label: {
                                VStack(spacing: 4) { GemIcon(stone: .turquoise, lit: on, size: on ? 50 : 34).frame(height: 44); Text(WeekBeads.names[d - 1]).font(.caption2).foregroundStyle(on ? .primary : .secondary).lineLimit(1).minimumScaleFactor(0.7) }.frame(maxWidth: .infinity).contentShape(Rectangle())
                            }
                            .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
                block(tr("نذكّرك؟")) {
                    Toggle(tr("تذكير بدرس اليوم"), isOn: Binding(get: { remind }, set: { on in if !on { remind = false; return }; Task { remind = await Notifier.ask() } }))
                    if remind { DatePicker(tr("الوقت"), selection: Binding(get: { Calendar.current.date(bySettingHour: (p.minute ?? 1200) / 60, minute: (p.minute ?? 1200) % 60, second: 0, of: Date()) ?? Date() }, set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); p.minute = (c.hour ?? 20) * 60 + (c.minute ?? 0) }), displayedComponents: .hourAndMinute) }
                }
                Button { known = true } label: { HStack { VStack(alignment: .leading, spacing: 2) { Text(tr("حافظ شي من قبل؟")).font(.headline).foregroundStyle(.white); Text(tr("علّم سورك، نتخطاها بالدروس وندخلها بالمراجعة.")).font(.footnote).foregroundStyle(.secondary) }; Spacer(); Image(systemName: "plus.circle.fill").font(.title2) }.padding(18).panel() }.buttonStyle(Press())
                VStack(spacing: 12) {
                    if let end { Text(tr("بهذا المعدل تختمها \(Fmt.hijri(end, model.prefs.place.timeZone, "MMMM yyyy")) بإذن الله")).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                    Button { p.minute = remind ? (p.minute ?? 1200) : nil; done(p); Notifier.reschedule(model.prefs) } label: { Text(old == nil ? tr("ابدأ الخطة") : tr("احفظ التعديل")).font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity) }.mainButton()
                    if old != nil { Button(tr("إلغاء الخطة"), role: .destructive) { drop = true }.font(.subheadline).padding(.top, 4) }
                }
            }
            .padding(20).padding(.bottom, 12)
        }
        .background(Backdrop(stone: .turquoise, center: .top))
        .navigationTitle(old == nil ? tr("رفيق الحفظ") : tr("خطة الحفظ")).navigationBarTitleDisplayMode(.inline)
        .toolbar { if old != nil { ToolbarItem(placement: .cancellationAction) { Button(tr("إلغاء")) { dismiss() } } } }
        .sheet(isPresented: $known) { KnownSurahs().modifier(SheetLook(dark: true, tint: Stone.turquoise.tint)) }
        .confirmationDialog(tr("تلغي خطتك؟ اللي حفظته يبقى بالمراجعة."), isPresented: $drop, titleVisibility: .visible) { Button(tr("إلغاء الخطة"), role: .destructive) { PlanStore.shared.drop(); dismiss() } }
        .onAppear { if let old { p = old }; remind = p.minute != nil }
    }
    private func block<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View { VStack(alignment: .leading, spacing: 14) { Text(t).font(.headline); c() }.padding(18).frame(maxWidth: .infinity, alignment: .leading).panel() }
    private func choice(_ t: String, _ s: String, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Button { f(); UISelectionFeedbackGenerator().selectionChanged() } label: {
            VStack(spacing: 2) { Text(t).font(.headline).foregroundStyle(.white); Text(s).font(.caption).foregroundStyle(.secondary) }.lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity).padding(.vertical, 13).padding(.horizontal, 4)
                .background(on ? AnyShapeStyle(.tint.opacity(0.22)) : AnyShapeStyle(.white.opacity(0.06)), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 1.5) }
        }
        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: داخل المصحف
/// شريط الدرس: ثلاث أحجار، كل حجر خطوة
struct LessonBar: View {
    enum Step { case hear, read, recite }
    let lesson: Lesson, ink: Color, close: () -> Void
    let step: (Step) -> Void
    let judge: (Bool) -> Void                 // بدون مايك: يحكم على نفسه
    @ObservedObject private var reciter = Reciter.shared
    @ObservedObject private var listener = Listener.shared
    @ObservedObject private var store = QuranStore.shared
    @ObservedObject private var nafis = Nafis.shared
    var body: some View {
        let fresh = lesson.done == nil
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 1) { Text(fresh ? tr("درس اليوم") : tr("مراجعة قريبة")).font(.caption.weight(.medium)).foregroundStyle(.tint); Text(PlanStore.title(lesson)).font(.subheadline.weight(.semibold)).foregroundStyle(ink).lineLimit(1) }
                Spacer()
                if store.hide != .none, !listener.active, !nafis.active {
                    if !fresh { Button { judge(false) } label: { Text(tr("تلخبطت")) }.quietButton() }
                    Button { judge(true) } label: { Label(fresh ? tr("حفظته") : tr("ثابت"), systemImage: "checkmark") }.quietButton()
                }
                Button(action: close) { Image(systemName: "xmark").font(.footnote.weight(.bold)).foregroundStyle(ink.opacity(0.7)).frame(width: 34, height: 34).background(ink.opacity(0.1), in: Circle()).contentShape(Circle()) }.buttonStyle(Press()).accessibilityLabel(tr("إغلاق المصحف"))
            }
            .font(.subheadline.weight(.medium))
            HStack(spacing: 0) {
                gem(tr("اسمعه 3 مرات"), "speaker.wave.2.fill", .lapis, lesson.heard || !fresh, reciter.ayah != nil) { step(.hear) }
                gem(tr("اقرأه ناظر"), "book.fill", .amber, lesson.read || !fresh, listener.mode == .follow) { step(.read) }
                gem(tr("سمّعه غيب"), "mic.fill", .turquoise, false, listener.mode == .recite || (!nafis.active && store.hide != .none)) { step(.recite) }
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 13).glassPanel(26)
    }
    private func gem(_ t: String, _ i: String, _ s: Stone, _ done: Bool, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            VStack(spacing: 5) {
                ZStack { GemIcon(stone: s, lit: on || done, size: on ? 66 : (done ? 58 : 46)); Image(systemName: on ? "stop.fill" : (done ? "checkmark" : i)).font(.system(size: 16, weight: .bold)).foregroundStyle(.white).shadow(color: .black.opacity(0.6), radius: 2) }.frame(height: 48)
                Text(t).font(.caption.weight(.medium)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(Press()).animation(.spring(response: 0.35, dampingFraction: 0.7), value: on)
    }
}

/// حكم الدرس فوق خلاصة التسميع
struct VerdictCard: View {
    let v: PlanStore.Verdict
    var body: some View {
        let x: (Stone, Bool, String, String) = {
            switch v {
            case .learnt(let l): return (.turquoise, true, tr("انحفظ درس اليوم"), tr("\(PlanStore.title(l)). بكرة نرجع لها."))
            case .short(let l, let s): return (.amber, false, tr("باقي شوي ويثبت"), tr("إتقانك \(Int(s * 100))%. وصّلها 90% وينحسب لك \(PlanStore.title(l))."))
            case .kept(let l): return (.turquoise, true, tr("ثابت عندك"), tr("\(PlanStore.title(l)). نبعّد مراجعتها."))
            case .slipped(let l): return (.agate, false, tr("يحتاج إعادة"), tr("\(PlanStore.title(l)). ترجع لك بكرة."))
            }
        }()
        HStack(spacing: 14) {
            GemIcon(stone: x.0, lit: x.1, size: x.1 ? 64 : 46).frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 2) { Text(x.2).font(.headline); Text(x.3).font(.subheadline).foregroundStyle(.secondary) }
            Spacer(minLength: 0)
        }
        .padding(16).background(x.0.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

/// درس اليوم بالرئيسية والمصحف
struct LessonCard: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var store = PlanStore.shared
    var body: some View {
        let t: (String, String, Bool) = {
            switch store.today {
            case .none: return (tr("رفيق الحفظ"), tr("احفظ القرآن من الصفر، درس صغير كل يوم"), false)
            case .lesson(let l): return (tr("درس الحفظ"), PlanStore.title(l), false)
            case .done: return (tr("خلّصت درس اليوم"), tr("راجعه بصلاتك"), true)
            case .rest: return (tr("رفيق الحفظ"), tr("اليوم راحة من الجديد، راجع اللي حفظته"), false)
            case .complete: return (tr("ختمت خطتك"), tr("ما شاء الله، خلّك على المراجعة"), true)
            }
        }()
        Button { model.openFeature = .plan } label: {
            HStack(spacing: 14) {
                GemIcon(stone: .turquoise, lit: t.2, size: t.2 ? 52 : 36).frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 2) { Text(t.0).font(.headline).foregroundStyle(.white); Text(t.1).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading) }
                Spacer(minLength: 0)
                if case .lesson(let l) = store.today { HStack(spacing: -4) { GemIcon(stone: .lapis, lit: l.heard, size: l.heard ? 30 : 20).frame(width: 22); GemIcon(stone: .amber, lit: l.read, size: l.read ? 30 : 20).frame(width: 22); GemIcon(stone: .turquoise, size: 20).frame(width: 22) } }
            }
            .padding(14).panel(22)
        }
        .buttonStyle(Press()).accessibilityIdentifier("lesson-card")
    }
}
