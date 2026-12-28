import SwiftUI

@main
struct MisbahApp: App {
    @StateObject private var model = AppModel.shared
    @Environment(\.scenePhase) private var phase
    @AppStorage("lang") private var lang = ""
    @State private var copy: Backup.Copy?
    init() { GemKit.boot(); NotifyDelegate.shared.start() }      // قبل ما يخلص الإطلاق، عشان التنبيه اللي فتح التطبيق يوصل

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .id(lang)                       // اللغة تبدّلت: كل الشاشات تنرسم من جديد باتجاهها
                .spoken()
                .preferredColorScheme(.dark)
                .tint(model.stone.tint)
                .onChange(of: phase) { p in
                    if p == .active { model.becameActive() } else { Saver.flush(wait: true) }
                    if p == .background { Notifier.planRefresh(); if model.prefs.notifyQuran || PlanStore.shared.plan != nil { Notifier.reschedule(model.prefs) }; Sync.shared.leaving() }
                }
                .modifier(RestoreAsk(copy: $copy))
                .onOpenURL { u in
                    if u.isFileURL { copy = Backup.read(u); return }
                    let a = u.pathComponents.last.flatMap(Int.init)
                    model.show {
                        switch u.host {
                        case "tasbih": model.tab = 2
                        case "prayer": model.tab = 4
                        case "wird": model.tab = 0; model.openCategory = model.suggested
                        case "ayah": if let a, (0..<6236).contains(a) { model.read(ayah: a) }
                        case "mushaf": model.openMushaf = MushafStart(page: QuranStore.shared.data.page, ayah: nil)
                        case "join": if let c = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "c" })?.value { model.openFeature = .family; FamilyStore.shared.receive(c) }
                        case "feature": model.openFeature = Feature(rawValue: u.lastPathComponent)
                        default: model.tab = 0
                        }
                    }
                }
                .onAppear { Sync.shared.start(); WatchBridge.shared.start(); Task.detached(priority: .utility) { Mushaf.warm(); await GemGPU.shared.warm(); _ = Hadith.shared } }
        }
        .backgroundTask(.appRefresh(Notifier.refreshID)) { await MainActor.run { Notifier.reschedule(AppModel.shared.prefs); Notifier.planRefresh() } }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        TabView(selection: $model.tab) {
            TodayView().tabItem { Label(tr("اليوم"), systemImage: "sun.horizon.fill") }.tag(0)
            AthkarView().tabItem { Label(tr("الأذكار"), systemImage: "hands.and.sparkles.fill") }.tag(1)
            TasbihView().tabItem { Label(tr("السبحة"), systemImage: "circle.hexagongrid.fill") }.tag(2)
            QuranView().tabItem { Label(tr("المصحف"), systemImage: "book.fill") }.tag(3)
            PrayerView().tabItem { Label(tr("الصلاة"), systemImage: "location.north.fill") }.tag(4)
        }
        .fullScreenCover(item: $model.openCategory) { c in
            NavigationStack { ReaderView(category: c, modal: true) }
                .environmentObject(model).spoken()
                .preferredColorScheme(.dark).tint(model.stone.tint)
        }
        .fullScreenCover(item: $model.openMushaf) { MushafScreen(start: $0).environmentObject(model).spoken() }
        .fullScreenCover(item: $model.openFeature) { FeatureScreen(feature: $0).environmentObject(model) }
        .sheet(isPresented: $model.paywall) { NafisView().modifier(SheetLook(dark: true, tint: model.stone.tint)) }
        .onAppear(perform: route)
    }

    /// لقطات الاختبار فقط: يفتح شاشة محددة
    private func route() {
        let e = ProcessInfo.processInfo.environment
        guard let s = e["MISBAH_SHOT"] else { return }
        let i = e["MISBAH_INDEX"].flatMap(Int.init)
        DispatchQueue.main.async { DispatchQueue.main.async { NSLog("MISBAH ready \(s) %.2f", Self.age) } }     // التصوير ينتظر هذا السطر
        if e["MISBAH_FRESH"] != nil { PlanStore.shared.data = .init(); FamilyStore.shared.data = .init() }
        if e["MISBAH_DEMO"] != nil { model.demo() }
        if let t = e["MISBAH_THEME"] { QuranStore.shared.data.theme = t }
        switch s {
        case "athkar", "athkar-search", "voice-search": model.tab = 1
        case "hadith-search", "hadith-read": model.openFeature = .hadith
        case "tasbih": model.tab = 2
        case "quran": model.tab = 3
        case "page", "mark", "ayahsheet", "zoom", "hide", "recite", "listen", "looks", "slip", "fix", "summary", "modes", "coach": QuranStore.shared.data.zoom = 1; model.openMushaf = MushafStart(page: i ?? 592, ayah: nil)
        case "feature": model.openFeature = e["MISBAH_CAT"].flatMap(Feature.init(rawValue:))
        case "paywall": model.paywall = true
        case "live": model.prefs.live = true; model.refresh()
        case "prayer", "qibla", "alerts": model.tab = 4
        case "report": model.openFeature = .plan
        case "lesson": model.openMushaf = PlanStore.shared.plan?.open.map { MushafStart(page: Mushaf.shared.page(ofAyah: $0.from), ayah: $0.from, lesson: $0.id) }
        case "test-ask", "test-voice", "test-result": model.openFeature = .test
        case "splash": DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            guard let v = UIStoryboard(name: "LaunchScreen", bundle: nil).instantiateInitialViewController() else { return }
            v.modalPresentationStyle = .fullScreen
            (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.windows.first?.rootViewController?.present(v, animated: false)
        }
        case "reader", "ayah", "done": model.openCategory = Library.shared.category(e["MISBAH_CAT"] ?? "morning")
        default: break
        }
    }
    static let shot = ProcessInfo.processInfo.environment["MISBAH_SHOT"]
    /// كم ثانية من ما انفتح التطبيق
    private static var age: Double {
        var p = kinfo_proc(), n = MemoryLayout<kinfo_proc>.stride, q = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&q, 4, &p, &n, nil, 0) == 0 else { return -1 }
        let t = p.kp_proc.p_starttime; return Date().timeIntervalSince1970 - Double(t.tv_sec) - Double(t.tv_usec) / 1e6
    }
}
