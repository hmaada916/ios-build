import AppIntents
import SwiftUI
import WidgetKit

// ودجت شاشة القفل: 22 شكل برسم واحد (LockFaces) وجدول واحد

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

struct LockDates: WidgetBundle { var body: some Widget { Lock<IsDateNext>(); Lock<IsDate>(); Lock<IsDay>(); Lock<IsNumber>(); Lock<IsTwoDate>() } }
@available(iOS 17, *) struct LockDatesChoice: WidgetBundle { var body: some Widget { LockChoice<IsDateNext>(); LockChoice<IsDate>(); LockChoice<IsDay>(); LockChoice<IsNumber>(); LockChoice<IsTwoDate>() } }
struct LockTimes: WidgetBundle { var body: some Widget { Lock<IsNext>(); Lock<IsPrev>(); Lock<IsThree>(); Lock<IsCount>(); Lock<IsIcon>(); Lock<IsShort>(); Lock<IsMorning>(); Lock<IsEvening>(); Lock<IsTimes1>(); Lock<IsTimes2>() } }
struct LockMore: WidgetBundle { var body: some Widget { Lock<IsAll>(); Lock<IsToday>(); Lock<IsMoon>(); Lock<IsRamadan>(); Lock<IsAthkar>(); Lock<IsDhikr>(); Lock<IsAyah>() } }
