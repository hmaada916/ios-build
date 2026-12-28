import AppIntents

/// اختصارات سيري وتطبيق الاختصارات
struct OpenWird: AppIntent {
    static var title: LocalizedStringResource = "ورد الوقت"
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { let m = AppModel.shared; m.show { m.tab = 0; m.openCategory = m.suggested }; return .result() }
}
struct OpenMushaf: AppIntent {
    static var title: LocalizedStringResource = "تابع القراءة"
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { let m = AppModel.shared; m.show { m.openMushaf = MushafStart(page: QuranStore.shared.data.page, ayah: nil) }; return .result() }
}
struct NextPrayerIntent: AppIntent {
    static var title: LocalizedStringResource = "الصلاة القادمة"
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let m = AppModel.shared; m.refresh()
        guard let x = m.moment else { return .result(dialog: "افتح نَظْم وحدد مدينتك.") }
        return .result(dialog: "\(x.next.name) الساعة \(Fmt.full(x.nextTime, m.prefs.place.timeZone)) في \(m.prefs.place.title)")
    }
}
struct MisbahShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenWird(), phrases: ["افتح أذكاري في \(.applicationName)"], shortTitle: "ورد الوقت", systemImageName: "hands.and.sparkles")
        AppShortcut(intent: OpenMushaf(), phrases: ["تابع القراءة في \(.applicationName)", "افتح المصحف في \(.applicationName)"], shortTitle: "المصحف", systemImageName: "book")
        AppShortcut(intent: OpenTasbih(), phrases: ["افتح السبحة في \(.applicationName)"], shortTitle: "السبحة", systemImageName: "circle.hexagongrid")
        AppShortcut(intent: NextPrayerIntent(), phrases: ["متى الصلاة القادمة في \(.applicationName)"], shortTitle: "الصلاة القادمة", systemImageName: "clock")
    }
}
