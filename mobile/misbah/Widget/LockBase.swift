import CoreLocation
import SwiftUI
import WidgetKit

// اللي يشترك فيه ودجت الجوال وودجت الساعة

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
            #if os(watchOS)
            let ok = m.authorizationStatus == .authorizedWhenInUse || m.authorizationStatus == .authorizedAlways
            #else
            let ok = m.isAuthorizedForWidgetUpdates
            #endif
            guard ok else { return f(Self.saved) }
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
            let p = Place(name: k?.locality ?? k?.administrativeArea ?? tr("موقعي"), lat: l.coordinate.latitude, lon: l.coordinate.longitude,
                          tz: k?.timeZone?.identifier ?? TimeZone.current.identifier, country: k?.isoCountryCode ?? old.country)
            if k != nil, let d = try? JSONEncoder().encode(p) { UserDefaults.standard.set(d, forKey: "place") }
            DispatchQueue.main.async { self.finish(p) }
        }
    }
    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) { if let x = l.last { name(x) } else { finish(Self.saved) } }
    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) { finish(Self.saved) }
}

struct LockEntry: TimelineEntry { let date: Date; let data: LockData? }

enum LockTimeline {
    static func now(_ p: Place = Locator.saved, hijri: Bool = true) -> LockEntry { LockEntry(date: Date(), data: LockData(Date(), place: p, hijri: hijri)) }
    /// كل لحظة يتغيّر فيها شي خلال يوم: ميقات، نص ساعة بعد الأذان، ونص الليل
    static func make(_ p: Place, hijri: Bool = true) -> Timeline<LockEntry> {
        let first = now(p, hijri: hijri)
        let rest = (first.data?.changes ?? []).map { $0.addingTimeInterval(1) }.map { LockEntry(date: $0, data: LockData($0, place: p, hijri: hijri)) }
        return Timeline(entries: [first] + rest, policy: rest.isEmpty ? .after(Date().addingTimeInterval(1800)) : .atEnd)
    }
}
struct LockProvider: TimelineProvider {
    func placeholder(in c: Context) -> LockEntry { LockTimeline.now() }
    func getSnapshot(in c: Context, completion: @escaping (LockEntry) -> Void) { completion(LockTimeline.now()) }
    func getTimeline(in c: Context, completion: @escaping (Timeline<LockEntry>) -> Void) { Locator.shared.place { completion(LockTimeline.make($0)) } }
}

struct LockBody: View {
    @Environment(\.widgetFamily) private var family
    let face: LockFace, e: LockEntry
    var body: some View {
        Group {
            if let d = e.data {
                if family == .accessoryInline { Text(verbatim: face == .date ? "\(LockText.day(d.weekday)) \(d.dayNumber) \(d.month) \(d.year)" : "\(d.next.name) \(d.full(d.next))") }
                else { LockView(face: face, d: d, round: family == .accessoryCircular) }
            } else { Text(tr("افتح نَظْم")) }
        }
        .modifier(Instant()).modifier(NoBack()).widgetURL(face.link(e.data))
    }
}
/// بدل المستطيلات الرمادية لحظة التحميل يبين الشكل نفسه. نسخة الاختبار تخليها، عشان نتأكد إن الودجت حمّل فعلًا
private struct Instant: ViewModifier {
    func body(content: Content) -> some View {
        #if DEBUG
        content
        #else
        content.unredacted()
        #endif
    }
}
/// شاشة القفل بدون خلفية، مثل ساعة النظام
struct NoBack: ViewModifier { func body(content: Content) -> some View { if #available(iOS 17, watchOS 10, *) { content.containerBackground(for: .widget) { Color.clear } } else { content } } }

protocol LockTag { static var face: LockFace { get } }
extension LockFace {
    var families: [WidgetFamily] { (wide ? [.accessoryRectangular] : []) + (round ? [.accessoryCircular] : []) + (self == .next || self == .date ? [.accessoryInline] : []) }
}
struct Lock<T: LockTag>: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "lock.\(T.face.rawValue)", provider: LockProvider()) { LockBody(face: T.face, e: $0) }
            .configurationDisplayName(T.face.title).description(T.face.about).supportedFamilies(T.face.families).contentMarginsDisabled()
    }
}


enum IsDateNext: LockTag { static let face = LockFace.dateNext }
enum IsDate: LockTag { static let face = LockFace.date }
enum IsDay: LockTag { static let face = LockFace.day }
enum IsNumber: LockTag { static let face = LockFace.number }
enum IsTwoDate: LockTag { static let face = LockFace.twoDate }
enum IsNext: LockTag { static let face = LockFace.next }
enum IsPrev: LockTag { static let face = LockFace.prev }
enum IsThree: LockTag { static let face = LockFace.three }
enum IsCount: LockTag { static let face = LockFace.count }
enum IsIcon: LockTag { static let face = LockFace.icon }
enum IsShort: LockTag { static let face = LockFace.short }
enum IsMorning: LockTag { static let face = LockFace.morning }
enum IsEvening: LockTag { static let face = LockFace.evening }
enum IsTimes1: LockTag { static let face = LockFace.times1 }
enum IsTimes2: LockTag { static let face = LockFace.times2 }
enum IsAll: LockTag { static let face = LockFace.all }
enum IsToday: LockTag { static let face = LockFace.today }
enum IsMoon: LockTag { static let face = LockFace.moon }
enum IsRamadan: LockTag { static let face = LockFace.ramadan }
enum IsAthkar: LockTag { static let face = LockFace.athkar }
enum IsDhikr: LockTag { static let face = LockFace.dhikr }
enum IsAyah: LockTag { static let face = LockFace.ayah }

