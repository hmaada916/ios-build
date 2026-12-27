import AppIntents
import SwiftUI
import WidgetKit

// ودجت شاشة القفل: 22 شكل برسم واحد (LockFaces) وجدول واحد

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
                if family == .accessoryInline { Text(verbatim: face == .date ? "\(LockText.days[d.weekday]) \(d.dayNumber) \(d.month) \(d.year)" : "\(d.next.name) \(d.full(d.next))") }
                else { LockView(face: face, d: d, round: family == .accessoryCircular) }
            } else { Text("افتح نَظْم") }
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
private struct NoBack: ViewModifier { func body(content: Content) -> some View { if #available(iOS 17, *) { content.containerBackground(for: .widget) { Color.clear } } else { content } } }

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

// MARK: هجري أو ميلادي (iOS 17 وفوق: اضغط الودجت وأنت تعدّل شاشة القفل)

@available(iOS 17, *) enum DateKind: String, AppEnum {
    case hijri, greg
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "التقويم"
    static var caseDisplayRepresentations: [DateKind: DisplayRepresentation] = [.hijri: "هجري", .greg: "ميلادي"]
}
@available(iOS 17, *) struct DateChoice: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "التاريخ"
    static var description = IntentDescription("هجري أو ميلادي")
    @Parameter(title: "التاريخ", default: .hijri) var kind: DateKind
}
@available(iOS 17, *) struct ChoiceProvider: AppIntentTimelineProvider {
    func placeholder(in c: Context) -> LockEntry { LockTimeline.now() }
    func snapshot(for i: DateChoice, in c: Context) async -> LockEntry { LockTimeline.now(hijri: i.kind == .hijri) }
    func timeline(for i: DateChoice, in c: Context) async -> Timeline<LockEntry> {
        let p = await withCheckedContinuation { k in Locator.shared.place { k.resume(returning: $0) } }
        return LockTimeline.make(p, hijri: i.kind == .hijri)
    }
}
@available(iOS 17, *) struct LockChoice<T: LockTag>: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "lock.\(T.face.rawValue)", intent: DateChoice.self, provider: ChoiceProvider()) { LockBody(face: T.face, e: $0) }
            .configurationDisplayName(T.face.title).description(T.face.about).supportedFamilies(T.face.families).contentMarginsDisabled()
    }
}

// MARK: القوائم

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

struct LockDates: WidgetBundle { var body: some Widget { Lock<IsDateNext>(); Lock<IsDate>(); Lock<IsDay>(); Lock<IsNumber>(); Lock<IsTwoDate>() } }
@available(iOS 17, *) struct LockDatesChoice: WidgetBundle { var body: some Widget { LockChoice<IsDateNext>(); LockChoice<IsDate>(); LockChoice<IsDay>(); LockChoice<IsNumber>(); LockChoice<IsTwoDate>() } }
struct LockTimes: WidgetBundle { var body: some Widget { Lock<IsNext>(); Lock<IsPrev>(); Lock<IsThree>(); Lock<IsCount>(); Lock<IsIcon>(); Lock<IsShort>(); Lock<IsMorning>(); Lock<IsEvening>(); Lock<IsTimes1>(); Lock<IsTimes2>() } }
struct LockMore: WidgetBundle { var body: some Widget { Lock<IsAll>(); Lock<IsToday>(); Lock<IsMoon>(); Lock<IsRamadan>(); Lock<IsAthkar>(); Lock<IsDhikr>(); Lock<IsAyah>() } }
