import AppIntents
import CoreLocation
import StoreKit
import SwiftUI
import WidgetKit

// MARK: مشترك

extension Font {
    static func hafs(_ s: CGFloat) -> Font { .custom("KFGQPCHAFSUthmanicScript-Regula", size: s) }
    static func amiri(_ s: CGFloat) -> Font { .custom("Amiri-Regular", size: s) }
}
extension Image {
    /// حجر كصورة جاهزة من نفس مشهد التطبيق. الشاشة الملوّنة (iOS 18+) تخلّيه بلونه
    @ViewBuilder func gem(_ s: CGFloat) -> some View {
        if #available(iOS 18, *) { resizable().widgetAccentedRenderingMode(.fullColor).frame(width: s, height: s) } else { resizable().frame(width: s, height: s) }
    }
}
struct Gem: View {
    let stone: Stone; var lit = true; var size: CGFloat
    var body: some View { Image("\(stone.rawValue)-\(lit ? "lit" : "off")").gem(lit ? size * 1.5 : size).frame(width: size, height: size).accessibilityHidden(true) }
}
/// ليل الحجر، ونوره من جهة الحجر نفسه
struct Night: View {
    let stone: Stone; var at = UnitPoint(x: 0.12, y: 0.1)
    var body: some View { ZStack { Color.ink; RadialGradient(colors: [stone.tint.opacity(0.34), stone.night, stone.night.opacity(0.35)], center: at, startRadius: 0, endRadius: 330) } }
}
extension View {
    @ViewBuilder func night(_ s: Stone, at: UnitPoint = UnitPoint(x: 0.12, y: 0.1)) -> some View {
        let v = environment(\.layoutDirection, .rightToLeft).environment(\.colorScheme, .dark)
        if #available(iOS 17, *) { v.containerBackground(for: .widget) { Night(stone: s, at: at).environment(\.layoutDirection, .leftToRight) } }
        else { v.padding().frame(maxWidth: .infinity, maxHeight: .infinity).background(Night(stone: s, at: at)) }
    }
}
/// التصميم له أصغر مقاس مريح، وعلى الجوالات الأصغر ينكمش كله بنفس النسبة، فما ينقص وقت ولا يلزق سطر بالحافة
struct Fit<C: View>: View {
    let w: CGFloat, h: CGFloat
    @ViewBuilder let content: C
    var body: some View {
        GeometryReader { g in
            let k = max(0.5, min(1, g.size.width / w, g.size.height / h))
            content.frame(width: g.size.width / k, height: g.size.height / k).scaleEffect(k).frame(width: g.size.width, height: g.size.height)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}
/// خيط يمر ورا الأحجار
struct Cord: View { let stone: Stone; var body: some View { Capsule().fill(LinearGradient(colors: [.clear, stone.tint.opacity(0.75), stone.tint.opacity(0.75), .clear], startPoint: .leading, endPoint: .trailing)).frame(height: 1.4) } }

/// الودجت يحدد موقعه بنفسه (إذا سمحت للتطبيق بالموقع)، عشان يشتغل مع أي طريقة توقيع بدون App Group.
/// كذا ودجت يطلبون الموقع بنفس اللحظة، فالكل ينتظر نفس الجواب
final class Locator: NSObject, CLLocationManagerDelegate {
    static let shared = Locator()
    /// ينولد على الخيط الرئيسي (داخل place)، لأن جواب الموقع يرجع على نفس الخيط اللي انولد فيه
    private lazy var m = CLLocationManager()
    private var waiting: [(Place) -> Void] = []
    static var saved: Place { UserDefaults.standard.data(forKey: "place").flatMap { try? JSONDecoder().decode(Place.self, from: $0) } ?? .riyadh }
    func place(_ f: @escaping (Place) -> Void) {
        DispatchQueue.main.async { [self] in
            guard m.isAuthorizedForWidgetUpdates else { return f(Self.saved) }
            waiting.append(f); guard waiting.count == 1 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [self] in if !waiting.isEmpty { finish(Self.saved) } }   // إذا ما رد الموقع، ما يعلّق أحد
            if let l = m.location { return name(l) }
            m.delegate = self; m.desiredAccuracy = kCLLocationAccuracyKilometer; m.requestLocation()
        }
    }
    private func finish(_ p: Place) { let w = waiting; waiting = []; w.forEach { $0(p) } }
    private func name(_ l: CLLocation) {
        let old = Self.saved
        if UserDefaults.standard.data(forKey: "place") != nil, l.distance(from: CLLocation(latitude: old.lat, longitude: old.lon)) < 3000 { return finish(old) }
        CLGeocoder().reverseGeocodeLocation(l, preferredLocale: Locale(identifier: "ar")) { marks, _ in
            let k = marks?.first
            let p = Place(name: k?.locality ?? k?.administrativeArea ?? "موقعي", lat: l.coordinate.latitude, lon: l.coordinate.longitude,
                          tz: k?.timeZone?.identifier ?? TimeZone.current.identifier, country: k?.isoCountryCode ?? old.country)
            if k != nil, let d = try? JSONEncoder().encode(p) { UserDefaults.standard.set(d, forKey: "place") }
            DispatchQueue.main.async { self.finish(p) }
        }
    }
    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) { if let x = l.last { name(x) } else { finish(Self.saved) } }
    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) { finish(Self.saved) }
}

// MARK: الصلاة القادمة

struct PrayerEntry: TimelineEntry { let date: Date; let place: Place; let moment: Moment? }
struct PrayerProvider: TimelineProvider {
    func placeholder(in c: Context) -> PrayerEntry { entry(Date(), .riyadh) }
    func getSnapshot(in c: Context, completion: @escaping (PrayerEntry) -> Void) { completion(entry(Date(), Locator.saved)) }
    func getTimeline(in c: Context, completion: @escaping (Timeline<PrayerEntry>) -> Void) { Locator.shared.place { completion(timeline($0)) } }
    private func entry(_ d: Date, _ p: Place) -> PrayerEntry { PrayerEntry(date: d, place: p, moment: Moment(d, place: p, method: .auto, hanafi: false)) }
    private func timeline(_ p: Place) -> Timeline<PrayerEntry> {
        var e = [entry(Date(), p)]
        for _ in 0..<8 { if let n = e.last?.moment?.nextTime { e.append(entry(n.addingTimeInterval(1), p)) } }
        return Timeline(entries: e, policy: .atEnd)
    }
}

struct PrayerBody: View {
    @Environment(\.widgetFamily) private var family
    let e: PrayerEntry
    private var tz: TimeZone { e.place.timeZone }
    var body: some View { if let m = e.moment { content(m) } else { Text("افتح نَظْم") } }

    @ViewBuilder private func content(_ m: Moment) -> some View {
        switch family {
        case .systemMedium: Fit(w: 300, h: 134) { medium(m) }
        case .systemLarge: Fit(w: 320, h: 276) { large(m) }
        default: Fit(w: 134, h: 148) { small(m) }
        }
    }
    private func left(_ m: Moment) -> some View { Text(m.nextTime, style: .timer).monospacedDigit().foregroundStyle(.white.opacity(0.66)).environment(\.locale, Locale(identifier: "en")) }

    private func small(_ m: Moment) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) { Gem(stone: m.next.stone, size: 62).offset(x: 6, y: -6); Spacer(); Text(e.place.name).font(.caption2.weight(.medium)).foregroundStyle(.white.opacity(0.6)).lineLimit(1) }
            Spacer(minLength: 0)
            Text(m.next.name).font(.headline).foregroundStyle(m.next.stone.tint)
            HStack(alignment: .firstTextBaseline, spacing: 3) { Text(Fmt.time(m.nextTime, tz)).font(.system(size: 36, weight: .semibold, design: .rounded)).monospacedDigit().fixedSize().foregroundStyle(.white); Text(Fmt.ampm(m.nextTime, tz)).font(.footnote.weight(.medium)).foregroundStyle(.white.opacity(0.6)) }
            HStack(spacing: 4) { Text("بعد").foregroundStyle(.white.opacity(0.5)); left(m) }.font(.footnote.weight(.medium))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func beads(_ m: Moment, _ size: CGFloat) -> some View {
        ZStack(alignment: .top) {
            Cord(stone: m.next.stone).padding(.top, size * 0.66)
            HStack(alignment: .top, spacing: 0) {
                ForEach(Salah.allCases) { s in
                    let on = s == m.next
                    VStack(spacing: 5) {
                        Gem(stone: s.stone, lit: on || m.today[s] <= m.now && m.current != .isha, size: on ? size * 1.3 : size * 0.86).frame(height: size * 1.32)
                        Text(s.name).font(.caption.weight(on ? .bold : .medium)).foregroundStyle(on ? s.stone.tint : .white.opacity(0.66))
                        Text(Fmt.time(m.today[s], tz)).font(.system(.footnote, design: .rounded).weight(.semibold)).monospacedDigit().foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
    private func medium(_ m: Moment) -> some View {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(m.next.name).font(.title3.bold()).foregroundStyle(m.next.stone.tint)
                Text("بعد").font(.subheadline).foregroundStyle(.white.opacity(0.6))
                left(m).font(.subheadline.weight(.semibold))
                Spacer(minLength: 4)
                Text(e.place.name).font(.footnote).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
            }
            beads(m, 38)
        }
    }
    private func large(_ m: Moment) -> some View {
        VStack(spacing: 0) {
            HStack { Text(verbatim: "\(Fmt.weekday(e.date, tz))، \(Fmt.hijri(e.date, tz))"); Spacer(); Text(e.place.name) }.font(.footnote.weight(.medium)).foregroundStyle(.white.opacity(0.66))
            Spacer(minLength: 0)
            HStack(spacing: 20) {
                Gem(stone: m.next.stone, size: 118)
                VStack(alignment: .leading, spacing: 0) {
                    Text(m.next.name).font(.title2.bold()).foregroundStyle(m.next.stone.tint)
                    HStack(alignment: .firstTextBaseline, spacing: 4) { Text(Fmt.time(m.nextTime, tz)).font(.system(size: 50, weight: .semibold, design: .rounded)).monospacedDigit().fixedSize().foregroundStyle(.white); Text(Fmt.ampm(m.nextTime, tz)).font(.headline).foregroundStyle(.white.opacity(0.6)) }
                    HStack(spacing: 5) { Text("بعد").foregroundStyle(.white.opacity(0.5)); left(m) }.font(.headline.weight(.medium))
                }
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            beads(m, 40)
            Spacer(minLength: 0)
            if let o = Occasion.upcoming(e.date, tz).first {
                HStack { Text(o.name).foregroundStyle(.white); Spacer(); Text(o.days == 0 ? "اليوم" : "بعد \(Fmt.days(o.days))").foregroundStyle(m.next.stone.tint) }.font(.footnote.weight(.semibold))
                    .padding(.horizontal, 14).padding(.vertical, 10).background(.white.opacity(0.07), in: Capsule())
            }
        }
    }
}
struct NextPrayer: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "next", provider: PrayerProvider()) { e in PrayerBody(e: e).night(e.moment?.next.stone ?? .amber, at: UnitPoint(x: 0.84, y: 0.16)).widgetURL(URL(string: "misbah://prayer")) }
            .configurationDisplayName("الصلاة القادمة").description("حجر الصلاة القادمة، ووقتها، والباقي عليها.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: آية وذكر

struct TextEntry: TimelineEntry { let date: Date; let verse: DailyText; let dhikr: DailyText; let stone: Stone }
struct TextProvider: TimelineProvider {
    private func entry(_ d: Date) -> TextEntry {
        let q = Calendar.current.component(.hour, from: d) / 6
        return TextEntry(date: d, verse: Daily.shared.ayah(d, step: q * 11), dhikr: Daily.shared.dhikr(d, step: q * 5), stone: [.lapis, .moon, .amber, .turquoise][q])
    }
    func placeholder(in c: Context) -> TextEntry { entry(Date()) }
    func getSnapshot(in c: Context, completion: @escaping (TextEntry) -> Void) { completion(entry(Date())) }
    func getTimeline(in c: Context, completion: @escaping (Timeline<TextEntry>) -> Void) {
        let s = Calendar.current.startOfDay(for: Date()), now = Date()
        let l = (1...8).map { s.addingTimeInterval(21600 * Double($0)) }.filter { $0 > now }
        completion(Timeline(entries: [entry(now)] + l.map(entry), policy: .atEnd))
    }
}
struct VerseBody: View {
    @Environment(\.widgetFamily) private var family
    let e: TextEntry
    /// بدون التشكيل: كم حرف فعلًا
    private func size(_ t: String, _ big: CGFloat) -> CGFloat {
        let n = t.unicodeScalars.filter { !(0x64B...0x670 ~= $0.value || 0x6D6...0x6ED ~= $0.value) }.count
        return big * (n < 36 ? 1 : n < 70 ? 0.84 : n < 120 ? 0.7 : n < 190 ? 0.58 : 0.48)
    }
    var body: some View {
        switch family {
        case .systemSmall:
            VStack(spacing: 4) {
                Gem(stone: e.stone, size: 34)
                Spacer(minLength: 0)
                Text(e.dhikr.t).font(.amiri(size(e.dhikr.t, 25))).lineSpacing(3).multilineTextAlignment(.center).minimumScaleFactor(0.5).foregroundStyle(.white)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
        default:
            let large = family == .systemLarge
            VStack(spacing: large ? 14 : 4) {
                if large { ZStack { Cord(stone: e.stone); HStack(spacing: 4) { ForEach(0..<5, id: \.self) { i in Gem(stone: e.stone, lit: i == 2, size: i == 2 ? 58 : 26) } } }.frame(height: 66) }
                Spacer(minLength: 0)
                Text(e.verse.t).font(.hafs(size(e.verse.t, large ? 36 : 30))).lineSpacing(large ? 16 : 7).multilineTextAlignment(.center).minimumScaleFactor(0.45).foregroundStyle(.white)
                Spacer(minLength: 0)
                Text(e.verse.s).font(.footnote.weight(.medium)).foregroundStyle(e.stone.tint)
            }
            .frame(maxWidth: .infinity)
        }
    }
}
struct VerseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "verse", provider: TextProvider()) { e in
            VerseBody(e: e).night(e.stone, at: UnitPoint(x: 0.5, y: 0.05)).widgetURL(URL(string: e.verse.a.map { "misbah://ayah/\($0)" } ?? "misbah://home"))
        }
        .configurationDisplayName("آية وذكر").description("آية من المصحف، أو ذكر قصير بالمقاس الصغير. يتبدّل كل ست ساعات.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: الهجري

struct HijriEntry: TimelineEntry { let date: Date; let open: Bool }
struct HijriProvider: TimelineProvider {
    func placeholder(in c: Context) -> HijriEntry { HijriEntry(date: Date(), open: true) }
    func getSnapshot(in c: Context, completion: @escaping (HijriEntry) -> Void) { completion(HijriEntry(date: Date(), open: true)) }
    func getTimeline(in c: Context, completion: @escaping (Timeline<HijriEntry>) -> Void) {
        Task {
            var open = false
            #if PREVIEW
            open = true
            #endif
            for await x in Transaction.currentEntitlements { if case .verified(let t) = x, t.productID.hasPrefix("app.kon.misbah.nafis"), t.revocationDate == nil { open = true } }
            let s = Calendar.current.startOfDay(for: Date())
            completion(Timeline(entries: [HijriEntry(date: Date(), open: open)] + (1...3).map { HijriEntry(date: s.addingTimeInterval(86400 * Double($0) + 1), open: open) }, policy: .atEnd))
        }
    }
}
struct HijriBody: View {
    @Environment(\.widgetFamily) private var family
    let e: HijriEntry
    var body: some View {
        let m = HijriMonth(e.date, tz: .current)
        switch family {
        case .systemSmall:
            Fit(w: 130, h: 142) { VStack(spacing: 0) {
                ZStack { Gem(stone: .lapis, size: 104); Text("\(m.todayNumber)").font(.system(size: 44, weight: .bold, design: .rounded)).foregroundStyle(.white).shadow(color: .black.opacity(0.7), radius: 5, y: 2) }.frame(height: 98)
                Text(m.short).font(.headline).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                Text(Fmt.dayMonth(e.date)).font(.caption).foregroundStyle(.white.opacity(0.6))
            }
            .frame(maxWidth: .infinity) }
        default: if e.open { Fit(w: 280, h: family == .systemLarge ? 284 : 134) { month(m) } } else { Fit(w: 300, h: 110) { locked(m) } }
        }
    }
    private func locked(_ m: HijriMonth) -> some View {
        HStack(spacing: 16) { Gem(stone: .lapis, size: 84); VStack(alignment: .leading, spacing: 4) { Text(verbatim: "\(m.todayNumber) \(m.name)").font(.title3.bold()); Text("الشهر كامل مع نَظْم برو").font(.subheadline).foregroundStyle(.white.opacity(0.66)) }; Spacer(minLength: 0) }.foregroundStyle(.white)
    }
    private func month(_ m: HijriMonth) -> some View {
        let large = family == .systemLarge, cells: [HijriMonth.Day?] = Array(repeating: nil, count: m.lead) + m.days.map(Optional.some)
        let rows = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<min(cells.count, $0 + 7)]) }
        return VStack(spacing: large ? 6 : 2) {
            HStack { Text(m.name).font(large ? .title3.bold() : .subheadline.bold()).foregroundStyle(.white); Spacer(); Text(m.greg).font(.caption2.weight(.medium)).foregroundStyle(.white.opacity(0.6)) }
            if large { HStack(spacing: 0) { ForEach(["ح", "ن", "ث", "ر", "خ", "ج", "س"], id: \.self) { Text($0).font(.caption2).foregroundStyle(.white.opacity(0.5)).frame(maxWidth: .infinity) } } }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        ZStack {
                            if i < r.count, let d = r[i] {
                                if d.today { Gem(stone: .lapis, size: large ? 38 : 22) } else if let s = d.mark { Gem(stone: s, lit: false, size: large ? 30 : 17) }
                                Text("\(d.n)").font(.system(size: large ? 16 : 11.5, weight: d.today ? .bold : .medium, design: .rounded)).foregroundStyle(.white.opacity(d.n < m.todayNumber && d.mark == nil ? 0.5 : 1)).shadow(color: .black.opacity(0.7), radius: 1.5)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            if large, let o = Occasion.upcoming(e.date, .current).first { HStack { Text(o.name).foregroundStyle(.white); Spacer(); Text(o.days == 0 ? "اليوم" : "بعد \(Fmt.days(o.days))").foregroundStyle(Stone.lapis.tint) }.font(.footnote.weight(.semibold)).padding(.top, 4) }
        }
    }
}
struct HijriWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "hijri", provider: HijriProvider()) { e in HijriBody(e: e).night(.lapis, at: UnitPoint(x: 0.5, y: 0.2)).widgetURL(URL(string: "misbah://feature/calendar")) }
            .configurationDisplayName("التقويم الهجري").description("اليوم الهجري، والشهر كامل بالأيام البيض والمناسبات.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: السبحة (تسبّح من الشاشة نفسها، iOS 17 وفوق)

enum Bead {
    static let phrases = ["سُبْحَانَ اللَّهِ", "الْحَمْدُ لِلَّهِ", "اللَّهُ أَكْبَرُ"]
    static var n: Int { get { UserDefaults.standard.integer(forKey: "beads") } set { UserDefaults.standard.set(newValue, forKey: "beads") } }
}
@available(iOS 17, *) struct CountBead: AppIntent {
    static var title: LocalizedStringResource = "تسبيحة"
    static var isDiscoverable = false
    func perform() async throws -> some IntentResult { Bead.n += 1; return .result() }
}
@available(iOS 17, *) struct ResetBeads: AppIntent {
    static var title: LocalizedStringResource = "تصفير السبحة"
    static var isDiscoverable = false
    func perform() async throws -> some IntentResult { Bead.n = 0; return .result() }
}
struct BeadEntry: TimelineEntry { let date: Date; let n: Int }
struct BeadProvider: TimelineProvider {
    func placeholder(in c: Context) -> BeadEntry { BeadEntry(date: Date(), n: 12) }
    func getSnapshot(in c: Context, completion: @escaping (BeadEntry) -> Void) { completion(BeadEntry(date: Date(), n: c.isPreview ? 12 : Bead.n)) }
    func getTimeline(in c: Context, completion: @escaping (Timeline<BeadEntry>) -> Void) { completion(Timeline(entries: [BeadEntry(date: Date(), n: Bead.n)], policy: .never)) }
}
@available(iOS 17, *) struct BeadBody: View {
    @Environment(\.widgetFamily) private var family
    let e: BeadEntry
    private var part: Int { min(2, max(0, e.n - 1) % 99 / 33) }
    private var inPart: Int { e.n == 0 ? 0 : (e.n - 1) % 33 + 1 }
    private var stone: Stone { [.turquoise, .amber, .lapis][part] }
    var body: some View {
        let wide = family == .systemMedium
        Button(intent: CountBead()) {
            Fit(w: wide ? 290 : 130, h: wide ? 166 : 148) { VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Bead.phrases[part]).font(.amiri(wide ? 26 : 19)).foregroundStyle(.white).lineLimit(1)
                    if wide { Spacer(); Text("من 33").font(.subheadline).foregroundStyle(.white.opacity(0.6)) }
                }
                Text("\(inPart)").font(.system(size: wide ? 50 : 46, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(inPart == 33 ? stone.tint : .white).contentTransition(.numericText(value: Double(inPart)))
                Spacer(minLength: 0)
                // الخرز ينزلق على الخيط مع كل تسبيحة
                GeometryReader { g in
                    let gap: CGFloat = wide ? 46 : 40, mid = g.size.width / 2
                    ZStack {
                        Cord(stone: stone).position(x: mid, y: g.size.height / 2)
                        ForEach((e.n - 4)...(e.n + 4), id: \.self) { i in
                            let d = CGFloat(i - e.n), on = i <= e.n && i > 0
                            Gem(stone: stone, lit: on && i == e.n, size: i == e.n ? 50 : 34).opacity(i <= 0 ? 0.25 : 1)
                                .position(x: mid - d * gap - (d == 0 ? 0 : (d > 0 ? 7 : -7)), y: g.size.height / 2)
                        }
                    }
                }
                .environment(\.layoutDirection, .leftToRight).frame(height: 58).padding(.horizontal, -18).clipped()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity) }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel("\(Bead.phrases[part])، \(inPart) من 33")
        .overlay(alignment: wide ? .bottomTrailing : .topTrailing) { if e.n > 0 { Button(intent: ResetBeads()) { Image(systemName: "arrow.counterclockwise").font(.system(size: 11, weight: .bold)).foregroundStyle(.white.opacity(0.75)).padding(7).background(.black.opacity(0.4), in: Circle()) }.buttonStyle(.plain).accessibilityLabel("تصفير").offset(x: wide ? 6 : 8, y: wide ? 6 : -8) } }
    }
}
@available(iOS 17, *) struct BeadWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "beads", provider: BeadProvider()) { e in BeadBody(e: e).night([.turquoise, .amber, .lapis][min(2, max(0, e.n - 1) % 99 / 33)], at: UnitPoint(x: 0.5, y: 0.9)) }
            .configurationDisplayName("السبحة").description("سبّح من شاشتك: كل ضغطة خرزة، 33 لكل ذكر.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: عدّاد شاشة القفل والجزيرة

@available(iOS 16.2, *) struct PrayerLive: Widget {
    private func stone(_ s: PrayerAttributes.ContentState) -> Stone { Stone(rawValue: s.stone) ?? .amber }
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PrayerAttributes.self) { c in
            let s = stone(c.state)
            HStack(spacing: 16) {
                Gem(stone: s, size: 58)
                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .firstTextBaseline) { Text(c.isStale ? "حان وقت \(c.state.name)" : c.state.name).font(.title3.bold()).foregroundStyle(s.tint); Spacer(); Text(c.attributes.place).font(.footnote).foregroundStyle(.white.opacity(0.6)) }
                    if !c.isStale { ProgressView(timerInterval: c.state.from...c.state.to, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() }).tint(s.tint) }
                }
                if !c.isStale { Text(timerInterval: Date.now...max(Date.now, c.state.to), countsDown: true).font(.system(size: 26, weight: .semibold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(.white).multilineTextAlignment(.trailing).frame(width: 112) }
            }
            .padding(.horizontal, 20).padding(.vertical, 15).environment(\.layoutDirection, .rightToLeft).environment(\.locale, Fmt.locale)
            .activityBackgroundTint(s.night).activitySystemActionForegroundColor(.white).widgetURL(URL(string: "misbah://prayer"))
        } dynamicIsland: { c in
            let s = stone(c.state), clock = Text(timerInterval: Date.now...max(Date.now, c.state.to), countsDown: true)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Gem(stone: s, size: 44).padding(.leading, 6) }
                DynamicIslandExpandedRegion(.trailing) { clock.font(.system(size: 24, weight: .semibold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).multilineTextAlignment(.trailing).frame(width: 104).padding(.top, 6) }
                DynamicIslandExpandedRegion(.center) { VStack(spacing: 0) { Text(c.state.name).font(.headline).foregroundStyle(s.tint); Text(c.attributes.place).font(.caption).foregroundStyle(.secondary) } }
                DynamicIslandExpandedRegion(.bottom) { ProgressView(timerInterval: c.state.from...c.state.to, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() }).tint(s.tint).padding(.top, 4) }
            } compactLeading: { Gem(stone: s, size: 22) }
            compactTrailing: { clock.monospacedDigit().font(.footnote.weight(.semibold)).foregroundStyle(s.tint).lineLimit(1).minimumScaleFactor(0.7).multilineTextAlignment(.trailing).frame(maxWidth: 60) }
            minimal: { Gem(stone: s, size: 22) }
            .widgetURL(URL(string: "misbah://prayer")).keylineTint(s.tint)
        }
    }
}

// MARK: مركز التحكم (iOS 18 وفوق)

@available(iOS 18, *) struct TasbihControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "tasbih") { ControlWidgetButton(action: OpenTasbih()) { Label("السبحة", systemImage: "circle.hexagongrid.fill") } }.displayName("السبحة").description("افتح السبحة من مركز التحكم أو زر الإجراءات.")
    }
}

// كل نظام ياخذ الودجت اللي يدعمها. القفل أول، عشان يطلع أول شي بمعرضه
struct Base: WidgetBundle { var body: some Widget { LockDates().body; LockTimes().body; LockMore().body; NextPrayer(); VerseWidget(); HijriWidget() } }
@available(iOS 16.2, *) struct With16: WidgetBundle { var body: some Widget { LockDates().body; LockTimes().body; LockMore().body; NextPrayer(); VerseWidget(); HijriWidget(); PrayerLive() } }
@available(iOS 17, *) struct With17: WidgetBundle { var body: some Widget { LockDatesChoice().body; LockTimes().body; LockMore().body; NextPrayer(); VerseWidget(); BeadWidget(); HijriWidget(); PrayerLive() } }
@available(iOS 18, *) struct With18: WidgetBundle { var body: some Widget { LockDatesChoice().body; LockTimes().body; LockMore().body; NextPrayer(); VerseWidget(); BeadWidget(); HijriWidget(); PrayerLive(); TasbihControl() } }
@main enum MisbahWidgets {
    static func main() {
        if #available(iOS 18, *) { With18.main() } else if #available(iOS 17, *) { With17.main() } else if #available(iOS 16.2, *) { With16.main() } else { Base.main() }
    }
}
