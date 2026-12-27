import ActivityKit
import AppIntents

/// عدّاد الصلاة القادمة على شاشة القفل والجزيرة
@available(iOS 16.2, *)
struct PrayerAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable { var name: String, stone: String, from: Date, to: Date }
    var place: String
}

/// زر مركز التحكم واختصار سيري: يفتح السبحة. ينشر بالتطبيق والودجت، والتنفيذ داخل التطبيق
struct OpenTasbih: AppIntent {
    static var title: LocalizedStringResource = "افتح السبحة"
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult {
        #if !WIDGET
        AppModel.shared.show { AppModel.shared.tab = 2 }
        #endif
        return .result()
    }
}
