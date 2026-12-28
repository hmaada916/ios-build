import SwiftUI

/// رمضان القادم أو الحالي بتقويم أم القرى، مع فرق الرؤية
struct RamadanDays {
    let year: Int, count: Int, first: Date        // ظهر أول يوم
    let today: Int?, until: Int
    init(_ now: Date, tz: TimeZone, shift: Int) {
        var h = Calendar(identifier: .islamicUmmAlQura); h.timeZone = tz
        let noon = h.startOfDay(for: now).addingTimeInterval(43200 + 86400 * Double(shift)), c = h.dateComponents([.year, .month, .day], from: noon), y = c.year! + (c.month! > 9 ? 1 : 0)
        let one = h.date(from: DateComponents(year: y, month: 9, day: 1))!.addingTimeInterval(43200)
        year = y; count = h.range(of: .day, in: .month, for: one)?.count ?? 30; first = one.addingTimeInterval(-86400 * Double(shift)); today = c.month == 9 ? c.day : nil
        until = max(0, Int((one.timeIntervalSince(noon) / 86400).rounded()))
    }
    func date(_ d: Int) -> Date { first.addingTimeInterval(86400 * Double(d - 1)) }
}

/// ليلة وحدة من المغرب للفجر: نصها وثلثها الأخير
struct Night {
    let begin: Date, end: Date
    var half: Date { begin.addingTimeInterval(end.timeIntervalSince(begin) / 2) }
    var last: Date { begin.addingTimeInterval(end.timeIntervalSince(begin) * 2 / 3) }
    /// الليلة الحالية، أو الجاية إذا كنا بالنهار
    init?(_ now: Date, _ p: Prefs) {
        func t(_ d: Double) -> DayTimes? { DayTimes(now.addingTimeInterval(86400 * d), place: p.place, method: p.method, hanafi: p.hanafi) }
        guard let a = t(0) else { return nil }
        if now < a[.fajr] { guard let y = t(-1) else { return nil }; begin = y[.maghrib]; end = a[.fajr] } else { guard let z = t(1) else { return nil }; begin = a[.maghrib]; end = z[.fajr] }
    }
    func progress(_ now: Date) -> Double { min(1, max(0, now.timeIntervalSince(begin) / end.timeIntervalSince(begin))) }
}

@MainActor
final class SeasonStore: ObservableObject {
    struct Data: Codable, Equatable { var nights: [String: Int] = [:]; var zakat = Zakat(); var paid: Date?  }
    static let shared = SeasonStore()
    @Published var data: Data { didSet { if data != oldValue { Saver.later(data, "season") } } }
    private init() { data = Tolerant.load("season", or: Data()) }
    func demo() {
        guard RootView.shot != nil else { return }
        let m = AppModel.shared
        for i in 0..<30 where i % 4 != 2 { data.nights[m.key(m.now.addingTimeInterval(-86400 * Double(i)))] = [11, 8, 3, 5][i % 4] }
        data.zakat.goldPrice = 512; data.zakat.cash = 86000; data.zakat.gold21 = 120; data.zakat.people = 6
    }
}

// MARK: رمضان
struct RamadanView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var quran = QuranStore.shared
    @State private var full = false
    private var tz: TimeZone { model.prefs.place.timeZone }
    var body: some View {
        let x = RamadanDays(model.now, tz: tz, shift: model.prefs.hijriShift)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if let d = x.today { RamadanClock(day: d, year: x.year).padding(.bottom, 4) } else {
                    VStack(spacing: 6) {
                        GemIcon(stone: .lapis, lit: true, size: 170).frame(height: 160)
                        Text(verbatim: "\(x.until)").font(.system(size: 72, weight: .semibold, design: .rounded)).monospacedDigit()
                        Text(tr("يوم على رمضان \(String(x.year))")).font(.title3).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
                HStack(spacing: 10) {
                    tile(tr("الختمة"), quran.portion.map { tr("ورد اليوم \(Fmt.pages($0.count))") } ?? tr("اختم في رمضان"), .turquoise, "book.closed.fill") { khatma(x) }
                    link(tr("قيام الليل"), tr("الثلث الأخير وركعاتك"), .moon, "moon.zzz.fill") { QiyamView() }
                    link(tr("الزكاة"), tr("حاسبة المال والفطر"), .amber, "scalemass.fill") { ZakatView() }
                }
                times(x)
                fasting(x)
                alerts
                if let g = Library.shared.guides.first(where: { $0.id == "ramadan" }) { GuideBody(guide: g, stone: .lapis) }
            }
            .padding(20)
        }
        .background(Backdrop(stone: .lapis, center: .top, strength: 1.3))
    }
    /// يفتح ورد الختمة، أو يبدأ وحدة على باقي رمضان
    private func khatma(_ x: RamadanDays) {
        if quran.portion == nil {
            let d = x.today ?? 1; quran.data.khatma = .init(start: x.today == nil ? x.first : Date(), days: max(3, x.count - d + 1))
        }
        if let r = quran.portion { model.go(MushafStart(page: r.lowerBound, ayah: nil)) }
    }
    private func face(_ t: String, _ s: Text, _ st: Stone, _ i: String) -> some View {
        VStack(spacing: 6) {
            ZStack { GemIcon(stone: st, lit: true, size: 66); Image(systemName: i).font(.system(size: 19, weight: .semibold)).foregroundStyle(.white).shadow(color: .black.opacity(0.6), radius: 2) }.frame(height: 56)
            Text(t).font(.subheadline.weight(.semibold)).foregroundStyle(.white); s.font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(2, reservesSpace: true)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 14).padding(.horizontal, 6).panel(22)
    }
    private func tile(_ t: String, _ s: String, _ st: Stone, _ i: String, _ f: @escaping () -> Void) -> some View { Button(action: f) { face(t, Text(s), st, i) }.buttonStyle(Press()) }
    private func link<V: View>(_ t: String, _ s: String, _ st: Stone, _ i: String, @ViewBuilder _ v: @escaping () -> V) -> some View { NavigationLink { v().navigationTitle(t).navigationBarTitleDisplayMode(.inline) } label: { face(t, Text(s), st, i) }.buttonStyle(Press()) }

    /// الإمساكية: اليوم والأسبوع الجاي، والشهر كامل بضغطة
    private func times(_ x: RamadanDays) -> some View {
        let start = full ? 1 : max(1, min(x.count - 6, x.today ?? 1)), days = full ? Array(1...x.count) : Array(start...min(x.count, start + 6))
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) { Text(tr("الإمساكية")).font(.title3.bold()); Spacer(); Text(model.prefs.place.title).font(.footnote).foregroundStyle(.secondary) }
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow { Text(tr("اليوم")); Text(tr("الإمساك")); Text(tr("الشروق")); Text(tr("الإفطار")); Text(tr("العشاء")) }.font(.caption.weight(.semibold)).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.bottom, 6)
                ForEach(days, id: \.self) { d in
                    if let t = DayTimes(x.date(d), place: model.prefs.place, method: model.prefs.method, hanafi: model.prefs.hanafi) {
                        GridRow {
                            VStack(spacing: 0) { Text(verbatim: "\(d)").font(.system(.body, design: .rounded).weight(.bold)); Text(Fmt.weekday(x.date(d), tz)).font(.system(size: 9.5)).foregroundStyle(.secondary) }
                            cell(t[.fajr], true); cell(t.sunrise, false); cell(t[.maghrib], true); cell(t[.isha], false)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 7)
                        .background(d == x.today ? Stone.lapis.tint.opacity(0.24) : (d % 2 == 0 ? .white.opacity(0.04) : .clear), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            Button { withAnimation(.easeInOut(duration: 0.25)) { full.toggle() } } label: { Text(full ? tr("اختصرها") : tr("الشهر كامل")).font(.subheadline.weight(.medium)).frame(maxWidth: .infinity) }.padding(.top, 2)
            Text(tr("الإمساك مع أذان الفجر.")).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(16).panel()
    }
    private func cell(_ d: Date, _ big: Bool) -> some View { Text(Fmt.time(d, tz)).font(.system(.subheadline, design: .rounded).weight(big ? .semibold : .regular)).foregroundStyle(big ? .primary : .secondary).monospacedDigit() }

    private func fasting(_ x: RamadanDays) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Text(tr("صيامك")).font(.title3.bold()); Spacer(); Text(tr("\(model.prefs.fasted.filter { $0.hasPrefix("\(x.year)-") }.count) من \(x.count)")).monospacedDigit().foregroundStyle(.secondary) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 6), spacing: 6) {
                ForEach(1...x.count, id: \.self) { d in
                    let k = "\(x.year)-\(d)", on = model.prefs.fasted.contains(k)
                    Button { if on { model.prefs.fasted.remove(k) } else { model.prefs.fasted.insert(k); Feel.shared.bead(model.prefs) } } label: {
                        ZStack { GemIcon(stone: .lapis, lit: on, size: on ? 60 : 44); Text(verbatim: "\(d)").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.white).shadow(color: .black.opacity(0.7), radius: 2) }.frame(height: 50).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(Press()).accessibilityLabel(tr("يوم \(d)")).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            Text(tr("اضغط يومك إذا صمته، والأيام اللي ما نوّرت تعرف إن عليك قضاءها.")).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(18).panel()
    }
    private var alerts: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(tr("تنبيه السحور")).font(.headline); Spacer()
                Picker("", selection: Binding(get: { model.prefs.suhoor }, set: { v in if v == 0 { model.prefs.suhoor = 0 } else { Task { if await Notifier.ask() { model.prefs.suhoor = v } } } })) { Text(tr("بدون")).tag(0); ForEach([20, 30, 45, 60, 90], id: \.self) { Text(tr("قبل الفجر بـ\(Fmt.minutes($0))")).tag($0) } }.labelsHidden()
            }
            Text(tr("يجيك بأيام رمضان بس.")).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(18).panel()
    }
}

/// ساعة الصيام: قوس من الفجر للمغرب، والحجر عليه مكان الحين. اسحبه وشوف أي وقت كم يبقى
struct RamadanClock: View {
    let day: Int, year: Int
    @EnvironmentObject private var model: AppModel
    @State private var drag: Double?
    var body: some View {
        if let m = model.moment {
            let tz = model.prefs.place.timeZone, now = m.now, fajr = m.today[.fajr], iftar = m.today[.maghrib], fasting = now >= fajr && now < iftar
            let night = Night(now, model.prefs), a = fasting ? fajr : (night?.begin ?? iftar), z = fasting ? iftar : (night?.end ?? fajr), real = min(1, max(0, now.timeIntervalSince(a) / max(1, z.timeIntervalSince(a)))), k = drag ?? real, at = a.addingTimeInterval(z.timeIntervalSince(a) * k)
            VStack(spacing: 0) {
                GeometryReader { g in
                    let w = g.size.width, r = min(w * 0.42, 160), o = CGPoint(x: w / 2, y: r + 34)
                    let point = { (t: Double) -> CGPoint in let x = Lang.en ? Double.pi * (1 - t) : Double.pi * t; return CGPoint(x: o.x + cos(x) * r, y: o.y - sin(x) * r) }
                    ZStack {
                        ForEach(0..<25, id: \.self) { i in let t = Double(i) / 24; GemIcon(stone: fasting ? .amber : .lapis, lit: t <= k, size: t <= k ? 19 : 12).position(point(t)) }
                        GemIcon(stone: fasting ? .amber : .lapis, lit: true, size: 76).position(point(k))
                        VStack(spacing: 2) {
                            Text(drag == nil ? (fasting ? tr("باقي على الإفطار") : tr("باقي على الإمساك")) : tr("الساعة \(Fmt.full(at, tz))")).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                            if drag == nil, AppModel.fixedNow == nil { Text(z, style: .timer).font(.system(size: 46, weight: .semibold, design: .rounded)).monospacedDigit().multilineTextAlignment(.center).environment(\.locale, Locale(identifier: "en")) }
                            else { Text(verbatim: Fmt.span(max(0, z.timeIntervalSince(at)))).font(.system(size: 46, weight: .semibold, design: .rounded)).monospacedDigit() }
                            Text(tr("\(day) رمضان \(String(year))")).font(.headline).padding(.top, 2)
                        }
                        .spoken().position(x: o.x, y: o.y - r * 0.34)
                    }
                    .environment(\.layoutDirection, .leftToRight)      // النظام يقلب position بالعربي، والقوس محسوب بمكانه الحقيقي
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 6).onChanged { v in
                        let x = atan2(o.y - v.location.y, v.location.x - o.x), t = Lang.en ? 1 - x / .pi : x / .pi, n = min(1, max(0, v.location.y > o.y ? ((v.location.x < o.x) == Lang.en ? 0 : 1) : t))
                        if Int(n * 24) != Int((drag ?? real) * 24) { UISelectionFeedbackGenerator().selectionChanged() }; drag = n
                    }.onEnded { _ in withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) { drag = nil } })
                }
                .frame(height: 220)
                HStack { end(fasting ? tr("الإمساك") : tr("الإفطار"), a, tz); Spacer(); end(fasting ? tr("الإفطار") : tr("الإمساك"), z, tz) }.padding(.horizontal, 6)
            }
            .accessibilityElement(children: .combine)
        }
    }
    private func end(_ t: String, _ d: Date, _ tz: TimeZone) -> some View { VStack(spacing: 1) { Text(Fmt.full(d, tz)).font(.title3.weight(.semibold)).monospacedDigit(); Text(t).font(.footnote).foregroundStyle(.secondary) }.frame(width: 110) }
}

// MARK: قيام الليل
struct QiyamView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var store = SeasonStore.shared
    @State private var drag: Double?
    private var tz: TimeZone { model.prefs.place.timeZone }
    /// ليلة اليوم تنحسب باسم يوم مغربها
    private var key: String { model.key((Night(model.now, model.prefs)?.begin ?? model.now)) }
    var body: some View {
        let n = store.data.nights[key] ?? 0
        ScrollView {
            VStack(spacing: 22) {
                if let g = Night(model.now, model.prefs) { strand(g) }
                VStack(spacing: 14) {
                    Text(verbatim: "\(n)").font(.system(size: 76, weight: .semibold, design: .rounded)).monospacedDigit().numberRoll(n)
                    Text(tr("ركعات الليلة")).font(.subheadline).foregroundStyle(.secondary).padding(.top, -14)
                    HStack(spacing: 12) {
                        Button { add(-1) } label: { Image(systemName: "minus").font(.headline).padding(6) }.quietButton().disabled(n == 0).accessibilityLabel(tr("نقّص ركعة"))
                        Button { add(2) } label: { Text(Fmt.rakaat(2)).font(.headline).foregroundStyle(.black).padding(.horizontal, 16) }.mainButton()
                        Button { add(1) } label: { Text(tr("وتر")).font(.headline).padding(.horizontal, 6) }.quietButton()
                    }
                }
                .padding(20).frame(maxWidth: .infinity).panel()
                nights
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(tr("صحّني بالثلث الأخير"), isOn: Binding(get: { model.prefs.qiyam }, set: { on in if !on { model.prefs.qiyam = false } else { Task { if await Notifier.ask() { model.prefs.qiyam = true } } } })).font(.headline)
                    Text(tr("تنبيه أول الثلث الأخير كل ليلة، حسب مدينتك.")).font(.footnote).foregroundStyle(.secondary)
                }
                .padding(18).panel()
                VStack(spacing: 10) {
                    open(tr("دعاء ليلة القدر"), "x-qadr"); open(tr("دعاء الاستفتاح"), "h16"); open(tr("دعاء القنوت بالوتر"), "h32"); open(tr("الذكر بعد السلام من الوتر"), "h33")
                }
            }
            .padding(20)
        }
        .background(Backdrop(stone: .moon, center: .top, strength: 1.3))
    }
    private func add(_ d: Int) { store.data.nights[key] = max(0, (store.data.nights[key] ?? 0) + d); if d > 0 { Feel.shared.bead(model.prefs) } }
    @ViewBuilder private func open(_ t: String, _ id: String) -> some View {
        if let c = Library.shared.category(id) { Button { model.go(c) } label: { HStack { Text(t).font(.body.weight(.medium)).foregroundStyle(.white); Spacer(); Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.secondary) }.padding(16).panel(20) }.buttonStyle(Press()) }
    }
    /// الليل خيط من المغرب للفجر، والثلث الأخير منوّر. حرّك أصبعك عليه وشوف الوقت
    private func strand(_ g: Night) -> some View {
        let now = g.progress(model.now), k = drag ?? now, at = g.begin.addingTimeInterval(g.end.timeIntervalSince(g.begin) * k)
        return VStack(spacing: 14) {
            VStack(spacing: 2) {
                Text(drag == nil ? tr("الثلث الأخير يبدأ") : "\(Fmt.full(at, tz))").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                Text(verbatim: drag == nil ? Fmt.full(g.last, tz) : (at < g.half ? tr("نص الليل الأول") : (at < g.last ? tr("بعد نص الليل") : tr("الثلث الأخير")))).font(.system(size: 34, weight: .semibold, design: .rounded)).monospacedDigit()
            }
            GeometryReader { b in
                let n = 24, slot = b.size.width / CGFloat(n)
                HStack(spacing: 0) {
                    ForEach(0..<n, id: \.self) { i in
                        let t = (Double(i) + 0.5) / Double(n), last = t >= 2.0 / 3, here = Int(k * Double(n - 1) + 0.5) == i
                        GemIcon(stone: last ? .moon : .lapis, lit: last || here, size: here ? slot * 3.4 : (last ? slot * 1.5 : slot * 1.05)).frame(width: slot).zIndex(here ? 1 : 0)
                    }
                }
                .frame(height: b.size.height).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in let x = Double(v.location.x / b.size.width), t = min(1, max(0, Lang.en ? x : 1 - x)); if Int(t * 24) != Int(k * 24) { UISelectionFeedbackGenerator().selectionChanged() }; drag = t }.onEnded { _ in withAnimation(.easeOut(duration: 0.2)) { drag = nil } })
            }
            .frame(height: 60).accessibilityHidden(true)
            HStack { stamp(tr("المغرب"), g.begin); Spacer(); stamp(tr("نص الليل"), g.half); Spacer(); stamp(tr("الفجر"), g.end) }
        }
        .padding(18).panel()
    }
    private func stamp(_ t: String, _ d: Date) -> some View { VStack(spacing: 1) { Text(Fmt.time(d, tz)).font(.headline).monospacedDigit(); Text(t).font(.caption).foregroundStyle(.secondary) } }
    /// في رمضان: ليالي الشهر، وليالي الوتر من العشر بحلقة. وغيره: آخر ثلاثين ليلة
    private var nights: some View {
        let x = RamadanDays(model.now, tz: tz, shift: model.prefs.hijriShift), ram = x.today != nil
        let l: [(Int, Date)] = ram ? (1...x.count).map { ($0, x.date($0).addingTimeInterval(-86400)) } : (0..<30).reversed().map { i in let d = model.now.addingTimeInterval(-86400 * Double(i)); var c = Calendar(identifier: .gregorian); c.timeZone = tz; return (c.component(.day, from: d), d) }
        return VStack(alignment: .leading, spacing: 14) {
            HStack { Text(ram ? tr("ليالي رمضان") : tr("آخر ثلاثين ليلة")).font(.headline); Spacer(); Text(Fmt.rakaat(l.reduce(0) { $0 + (store.data.nights[model.key($1.1)] ?? 0) })).font(.subheadline).foregroundStyle(.secondary) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 6), spacing: 6) {
                ForEach(Array(l.enumerated()), id: \.offset) { _, e in
                    let r = store.data.nights[model.key(e.1)] ?? 0, odd = ram && e.0 > 20 && e.0 % 2 == 1
                    ZStack {
                        if odd { Circle().strokeBorder(Stone.amber.tint.opacity(0.8), lineWidth: 1.5).frame(width: 48, height: 48) }
                        GemIcon(stone: .moon, lit: r > 0, size: r > 0 ? 44 + CGFloat(min(r, 11)) * 1.6 : 38); Text(verbatim: "\(e.0)").font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(.white).shadow(color: .black.opacity(0.7), radius: 2)
                    }
                    .frame(height: 50).frame(maxWidth: .infinity).accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: "\(e.0)، \(Fmt.rakaat(r))"))
                }
            }
            if ram { Text(tr("الحلقة الذهبية: ليالي الوتر من العشر الأواخر.")).font(.footnote).foregroundStyle(.secondary) }
        }
        .padding(18).panel()
    }
}

// MARK: الزكاة
struct ZakatView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var store = SeasonStore.shared
    @FocusState private var focus: Bool
    @State private var spin = SoloScene()
    private var z: Zakat { store.data.zakat }
    private var money: String { Locale.current.region.flatMap { _ in Fmt.locale.localizedString(forCurrencyCode: Self.currency(model.prefs.place.country)) } ?? "" }
    static func currency(_ c: String) -> String { ["SA": "SAR", "AE": "AED", "KW": "KWD", "QA": "QAR", "BH": "BHD", "OM": "OMR", "EG": "EGP", "JO": "JOD", "IQ": "IQD", "MA": "MAD", "DZ": "DZD", "TN": "TND", "LB": "LBP", "YE": "YER", "SD": "SDG", "LY": "LYD", "TR": "TRY", "GB": "GBP", "US": "USD", "PK": "PKR", "IN": "INR", "MY": "MYR", "ID": "IDR"][c] ?? "SAR" }
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                result
                group(tr("سعر اليوم"), tr("افتح أي موقع ذهب واكتب سعر الجرام اليوم")) {
                    field(tr("جرام الذهب عيار 24"), \.goldPrice, money)
                    if z.silver > 0 || z.bySilver { field(tr("جرام الفضة"), \.silverPrice, money) }
                    Picker(tr("نصاب النقد"), selection: $store.data.zakat.bySilver) { Text(tr("بالذهب (85 جرام)")).tag(false); Text(tr("بالفضة (595 جرام)")).tag(true) }
                    Text(z.bySilver ? tr("نصاب الفضة أقل، وهو الأحوط والأنفع للفقير.") : tr("كثير من أهل العلم يقدّرون نصاب النقد بالفضة لأنه الأنفع للفقير. وتقدر تختاره من هنا.")).font(.footnote).foregroundStyle(.secondary)
                }
                group(tr("وش عندك؟"), tr("اللي دار عليه الحول")) {
                    field(tr("نقد وحسابات بنكية"), \.cash, money); field(tr("أسهم وصناديق للمتاجرة"), \.stocks, money); field(tr("بضاعة للبيع"), \.trade, money); field(tr("ديون لك ترجو سدادها"), \.owed, money)
                }
                group(tr("الذهب والفضة"), tr("المدّخر أو المعد للتجارة")) {
                    field(tr("ذهب عيار 24"), \.gold24, tr("جرام")); field(tr("ذهب عيار 22"), \.gold22, tr("جرام")); field(tr("ذهب عيار 21"), \.gold21, tr("جرام")); field(tr("ذهب عيار 18"), \.gold18, tr("جرام")); field(tr("فضة"), \.silver, tr("جرام"))
                    Text(tr("ذهب الزينة الملبوس فيه خلاف بين العلماء، والأحوط إخراج زكاته.")).font(.footnote).foregroundStyle(.secondary)
                }
                group(tr("ديون عليك"), nil) {
                    Toggle(tr("أخصم ديوني الحالّة"), isOn: $store.data.zakat.minusDebts); if z.minusDebts { field(tr("المبلغ الحالّ الحين"), \.debts, money) }
                    Text(tr("خصم الدين من مال الزكاة فيه خلاف. إذا ما تدري وش تاخذ فيه، اسأل من تثق بعلمه.")).font(.footnote).foregroundStyle(.secondary)
                }
                group(tr("زكاة الفطر"), tr("صاع من قوت البلد عن كل شخص، قبل صلاة العيد")) {
                    Stepper(value: $store.data.zakat.people, in: 1...60) { HStack { Text(tr("عدد الأشخاص")); Spacer(); Text(verbatim: "\(z.people)").font(.headline).monospacedDigit() } }
                    HStack { Text(tr("المقدار")); Spacer(); Text(tr("\(z.people) صاع، حوالي \(z.people * 3) كيلو")).fontWeight(.semibold).foregroundStyle(.tint) }
                    Text(tr("الصاع قرابة ثلاثة كيلو من الرز ونحوه، على ما قدّرته اللجنة الدائمة للإفتاء.")).font(.footnote).foregroundStyle(.secondary)
                }
                yearly
                Text(tr("الحاسبة تساعدك على الحساب بس، وما تغني عن سؤال أهل العلم في المسائل الخاصة.")).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Backdrop(stone: .amber, center: .top))
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button(tr("تم")) { focus = false } } }
        .onAppear { spin.glow = z.reached ? 1 : 0.25 }.onChange(of: z.reached) { spin.glow = $0 ? 1 : 0.25 }
    }
    private var result: some View {
        VStack(spacing: 4) {
            GemView(scene: spin).frame(height: 190).padding(.vertical, -18).contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 4).onChanged { spin.drag($0.translation.width) }.onEnded { _ in spin.release() })
            Text(!z.ready ? tr("اكتب سعر الجرام أول") : (z.reached ? tr("زكاتك") : tr("ما بلغ النصاب"))).font(.subheadline.weight(.medium)).foregroundStyle(.tint)
            HStack(alignment: .firstTextBaseline, spacing: 6) { Text(verbatim: Fmt.money(z.due)).font(.system(size: 52, weight: .semibold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5); Text(verbatim: money).font(.subheadline).foregroundStyle(.secondary) }
            if z.ready {
                VStack(spacing: 6) {
                    GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(.white.opacity(0.1)); Capsule().fill(Stone.amber.tint).frame(width: g.size.width * min(1, z.total / max(1, z.nisab))) } }.frame(height: 6)
                    HStack { Text(tr("مالك \(Fmt.money(z.total))")); Spacer(); Text(tr("النصاب \(Fmt.money(z.nisab))")) }.font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                }
                .padding(.top, 10)
            }
        }
        .padding(20).frame(maxWidth: .infinity).panel(30)
    }
    private func group<C: View>(_ t: String, _ s: String?, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 14) { VStack(alignment: .leading, spacing: 2) { Text(t).font(.headline); if let s { Text(s).font(.footnote).foregroundStyle(.secondary) } }; c() }.padding(18).frame(maxWidth: .infinity, alignment: .leading).panel()
    }
    private func field(_ t: String, _ k: WritableKeyPath<Zakat, Double>, _ unit: String) -> some View { HStack { Text(t); Spacer(minLength: 12); Amount(value: Binding(get: { store.data.zakat[keyPath: k] }, set: { store.data.zakat[keyPath: k] = $0 })).focused($focus); Text(verbatim: unit).font(.caption).foregroundStyle(.secondary).lineLimit(1).fixedSize() } }
    /// يوم إخراجها، ونذكّره بعد سنة هجرية
    private var yearly: some View {
        group(tr("موعدها كل سنة"), nil) {
            if let p = store.data.paid {
                HStack { Text(tr("أخرجتها")); Spacer(); Text(Fmt.hijri(p, model.prefs.place.timeZone)).foregroundStyle(.secondary) }
                HStack { Text(tr("الجاية")); Spacer(); Text(Fmt.hijri(Self.next(p), model.prefs.place.timeZone)).fontWeight(.semibold).foregroundStyle(.tint) }
            }
            Button { store.data.paid = Date(); Feel.shared.done(model.prefs); Task { _ = await Notifier.ask(); Notifier.reschedule(model.prefs) } } label: { Label(store.data.paid == nil ? tr("أخرجتها اليوم") : tr("أخرجتها اليوم مرة ثانية"), systemImage: "checkmark.circle") }.quietButton()
            Text(tr("نحفظ اليوم ونذكّرك بعد سنة هجرية.")).font(.footnote).foregroundStyle(.secondary)
        }
    }
    static func next(_ d: Date) -> Date { Calendar(identifier: .islamicUmmAlQura).date(byAdding: .year, value: 1, to: d) ?? d.addingTimeInterval(354 * 86400) }
}
/// رقم يقبل الأرقام العربية والفاصلة
struct Amount: View {
    @Binding var value: Double
    @State private var t = ""
    var body: some View {
        TextField("0", text: $t).keyboardType(.decimalPad).multilineTextAlignment(.trailing).font(.system(.body, design: .rounded).weight(.semibold)).monospacedDigit().frame(maxWidth: 130).environment(\.layoutDirection, .leftToRight)
            .onAppear { t = value == 0 ? "" : (value == value.rounded() ? String(Int(value)) : String(value)) }
            .onChange(of: t) { s in value = min(1e12, max(0, Double(Self.latin(s)) ?? 0)) }
    }
    static func latin(_ s: String) -> String { String(s.compactMap { c in if let n = c.wholeNumberValue { return Character("\(n)") }; return c == "." || c == "٫" ? "." : nil }) }
}

/// بطاقة رمضان بالرئيسية: كم باقي على الإفطار أو الإمساك، أو على الشهر نفسه
struct RamadanCard: View {
    let x: RamadanDays
    @EnvironmentObject private var model: AppModel
    var body: some View {
        Button { model.openFeature = .ramadan } label: {
            HStack(spacing: 16) {
                GemIcon(stone: .lapis, lit: true, size: 104).frame(width: 74, height: 80)
                VStack(alignment: .leading, spacing: 3) {
                    if let d = x.today, let m = model.moment {
                        let fasting = m.now >= m.today[.fajr] && m.now < m.today[.maghrib], to = fasting ? m.today[.maghrib] : (Night(m.now, model.prefs)?.end ?? m.nextTime)
                        Text(tr("\(d) رمضان")).font(.subheadline.weight(.medium)).foregroundStyle(Stone.lapis.tint)
                        if AppModel.fixedNow == nil { Text(to, style: .timer).font(.system(size: 34, weight: .semibold, design: .rounded)).monospacedDigit().environment(\.locale, Locale(identifier: "en")) } else { Text(verbatim: Fmt.span(to.timeIntervalSince(m.now))).font(.system(size: 34, weight: .semibold, design: .rounded)).monospacedDigit() }
                        Text(fasting ? tr("باقي على الإفطار") : tr("باقي على الإمساك")).font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        Text(tr("رمضان قرّب")).font(.title2.bold()); Text(x.until <= 1 ? tr("بكرة إن شاء الله. جهّز ختمتك وتنبيه السحور.") : tr("باقي \(Fmt.days(x.until)). جهّز ختمتك وتنبيه السحور.")).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white).padding(16)
            .background(LinearGradient(colors: [Stone.lapis.tint.opacity(0.24), Stone.lapis.tint.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(Press())
    }
}
