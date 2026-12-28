import SwiftUI
import CoreLocation
import WidgetKit

struct DayLog: Codable, Equatable {
    var done: Set<String> = [], tasbih = 0, prayers: Set<Int> = [], extra: Set<String> = []
    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        done = try c.decodeIfPresent(Set<String>.self, forKey: .done) ?? []; tasbih = try c.decodeIfPresent(Int.self, forKey: .tasbih) ?? 0
        prayers = try c.decodeIfPresent(Set<Int>.self, forKey: .prayers) ?? []; extra = try c.decodeIfPresent(Set<String>.self, forKey: .extra) ?? []
    }
    /// قوة اليوم من 0 إلى 4 (لسجل السنة)
    var level: Int { min(4, done.count + (tasbih >= 100 ? 1 : 0) + (prayers.count >= 5 ? 1 : 0) + (extra.isEmpty ? 0 : 1)) }
}

/// ذكر يكتبه المستخدم
struct OwnDhikr: Codable, Identifiable, Hashable { var id = UUID(); var text = ""; var count = 1; var note = "" }
/// شخص تدعي له
struct Loved: Codable, Identifiable, Hashable { var id = UUID(); var name = ""; var her = false; var passed = false; var stone = Stone.moon; var days: Set<String> = [] }

struct Phrase: Codable, Identifiable, Hashable { var id = UUID(); var text: String; var target: Int }

struct Prefs: Codable, Equatable {
    var name = ""                       // اسمه بالتقارير وختمة العائلة
    var place = Place.riyadh
    var placeChosen = false
    var method = Method.auto
    var hanafi = false
    var hijriShift = 0
    var remindBefore = 0
    var fixedStone: Stone? = nil
    var fontSize: Double = 28
    var haptics = true
    var sound = true
    var notifyPrayers = false
    var notifyMorning = false
    var notifyEvening = false
    var notifySleep = false
    var notifyKahf = false
    var notifyDua = true                  // دعاء أو حديث مع كل تنبيه صلاة
    var notifyIqama = false
    var iqama = [25, 20, 20, 10, 20]      // كم دقيقة بين الأذان والإقامة، بترتيب الصلوات
    var iqamaBefore = 5                   // ننبه قبل الإقامة بكم دقيقة (0 = وقتها)
    var notifyQuran = false
    var suhoor = 0                        // تنبيه السحور قبل الفجر بكم دقيقة، بأيام رمضان (0 = بدون)
    var qiyam = false                     // تنبيه أول الثلث الأخير
    var morningAt = 6 * 60
    var eveningAt = 17 * 60
    var sleepAt = 22 * 60 + 30
    var favorites: [String] = []
    var lastSurah = 0
    var lastAyah = 1
    var own: [OwnDhikr] = []
    var loved: [Loved] = []
    var known: Set<String> = []          // أسماء الله اللي حفظها
    var hadith: [String] = []            // أحاديث حفظها
    var fasted: Set<String> = []         // أيام رمضان: سنة-يوم
    var home: [Feature] = Feature.start
    var hijriBadge = false
    var live = false                     // عدّاد الصلاة على شاشة القفل
    var phrases: [Phrase] = [
        .init(text: "سُبْحَانَ اللَّهِ", target: 33), .init(text: "الْحَمْدُ لِلَّهِ", target: 33), .init(text: "اللَّهُ أَكْبَرُ", target: 33),
        .init(text: "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ", target: 100), .init(text: "أَسْتَغْفِرُ اللَّهَ وَأَتُوبُ إِلَيْهِ", target: 100),
        .init(text: "لَا إِلَهَ إِلَّا اللَّهُ", target: 100), .init(text: "اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ", target: 100),
        .init(text: "لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ", target: 100)]
}

/// من وين ينفتح المصحف
struct MushafStart: Identifiable, Equatable { var page: Int; var ayah: Int?; var play = false; var review = false; var lesson: UUID? = nil; var id: String { "\(page)-\(ayah ?? -1)-\(lesson?.uuidString ?? "")" } }

@MainActor
final class AppModel: NSObject, ObservableObject {
    @Published var prefs: Prefs { didSet { if prefs != oldValue { Saver.later(prefs, "prefs"); refresh(force: true); if notifyKeysChanged(oldValue) { Notifier.reschedule(prefs) }; WatchBridge.shared.push() } } }
    @Published private(set) var log: [String: DayLog] { didSet { if log != oldValue { Saver.later(log, "log"); WatchBridge.shared.push() } } }
    @Published private(set) var moment: Moment?
    @Published var locating = false
    @Published var locationNote: String?
    @Published var heading: Double?
    @Published var headingWeak = false
    @Published var tab = 0
    @Published var openCategory: DhikrCategory?
    var openAt = 0                       // أي ذكر من الباب نبدأ فيه (من نتيجة بحث)
    @Published var openMushaf: MushafStart?
    @Published var openFeature: Feature?
    @Published var innerCategory: DhikrCategory?
    @Published var innerMushaf: MushafStart?
    @Published var paywall = false

    static let shared = AppModel()
    private let manager = CLLocationManager()
    private var timer: Timer?
    /// للّقطات: وقت ثابت بدل الساعة
    static let fixedNow: Date? = ProcessInfo.processInfo.environment["MISBAH_NOW"].flatMap { ISO8601DateFormatter().date(from: $0) }
    var now: Date { Self.fixedNow ?? Date() }

    override init() {
        func load<T: Decodable>(_ k: String) -> T? { UserDefaults.standard.data(forKey: k).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
        prefs = Tolerant.load("prefs", or: Prefs())
        log = load("log") ?? [:]
        super.init()
        manager.delegate = self
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in Task { @MainActor in self?.refresh() } }
    }

    private func notifyKeysChanged(_ o: Prefs) -> Bool {
        func k(_ p: Prefs) -> [AnyHashable] {
            [p.place, p.method, p.hanafi, p.remindBefore, p.notifyPrayers, p.notifyMorning, p.notifyEvening, p.notifySleep, p.notifyKahf, p.notifyDua, p.notifyIqama, p.iqama, p.iqamaBefore, p.notifyQuran, p.suhoor, p.qiyam, p.hijriBadge, p.hijriShift, p.morningAt, p.eveningAt, p.sleepAt]
        }
        return k(o) != k(prefs)
    }

    /// الشاشات كلها تنرسم من جديد مع كل تغيير هنا، فما نبلّغها إلا إذا تبدّلت الدقيقة أو الصلاة
    func refresh(force: Bool = false) {
        Fmt.hijriShift = prefs.hijriShift
        let t = now; if !force, let m = moment, t < m.nextTime, t >= m.now, Int(t.timeIntervalSince1970 / 60) == Int(m.now.timeIntervalSince1970 / 60) { return }
        moment = Moment(t, place: prefs.place, method: prefs.method, hanafi: prefs.hanafi); LiveCountdown.sync(moment, prefs)
    }
    /// يقفل اللي مفتوح أول، عشان الرابط أو الاختصار يفتح مكانه
    func show(_ f: @escaping () -> Void) {
        let busy = openMushaf != nil || openFeature != nil || openCategory != nil || paywall
        innerMushaf = nil; innerCategory = nil; openMushaf = nil; openFeature = nil; openCategory = nil; paywall = false
        if busy { DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: f) } else { f() }
    }
    /// بيانات للّقطات بس
    func demo() {
        guard ProcessInfo.processInfo.environment["MISBAH_SHOT"] != nil else { return }
        Hifz.shared.demo(); PlanStore.shared.demo(); FamilyStore.shared.demo(); SeasonStore.shared.demo()
        var l: [String: DayLog] = [:]
        for i in 0..<364 { var d = DayLog(); let r = (i * 37 + i * i * 11) % 13; if i < 12 || r > 2 { d.done = r > 7 ? ["morning", "evening"] : ["morning"] }; d.tasbih = r > 5 || i < 5 ? 100 + r * 9 : 0; if r > 8 { d.prayers = [0, 1, 2, 3, 4] }; l[key(day(i).0)] = d }
        l[key(now)]?.extra = ["f-khatma", "f-names", "f-calendar"]; log = l
        prefs.known = Set(Library.shared.names.prefix(40).enumerated().filter { $0.offset % 3 != 1 }.map(\.element.n))
        prefs.fasted = Set((1...19).filter { $0 != 7 }.map { "1448-\($0)" })
        prefs.own = [OwnDhikr(text: "اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَافِيَةَ", count: 7), OwnDhikr(text: "رَبِّ اغْفِرْ لِي وَلِوَالِدَيَّ", count: 3)]
        prefs.loved = [Loved(name: tr(data: "أمي"), her: true, stone: .amber, days: [key(now)]), Loved(name: tr(data: "جدي"), passed: true, stone: .moon), Loved(name: tr(data: "سعود"), stone: .turquoise)]
        QuranStore.shared.data.khatma = .init(start: now.addingTimeInterval(-86400 * 11), days: 30, page: 221, done: 2)
    }
    func becameActive() { refresh(); PlanStore.shared.prepare(); Notifier.reschedule(prefs); WidgetCenter.shared.reloadAllTimelines(); Sync.shared.kick(1) }
    /// بعد المزامنة أو استرجاع نسخة: يقرأ المحفوظ من جديد
    func reload() {
        prefs = Tolerant.load("prefs", or: Prefs())
        if let d = UserDefaults.standard.data(forKey: "log"), let l = try? JSONDecoder().decode([String: DayLog].self, from: d) { log = l }
    }

    var stone: Stone { prefs.fixedStone ?? moment?.current.stone ?? .amber }

    /// الورد المناسب للوقت
    var suggested: DhikrCategory? {
        guard let m = moment else { return Library.shared.category("morning") }
        let id: String
        switch m.current {
        case .fajr: id = "morning"
        case .dhuhr: id = "h25"
        case .asr, .maghrib: id = "evening"
        case .isha: id = "h28"
        }
        return Library.shared.category(id)
    }

    /// يفتح فوق اللي مفتوح الحين: الميزة إذا فيه ميزة مفتوحة، أو التطبيق نفسه
    func go(_ m: MushafStart) { if openFeature != nil { innerMushaf = m } else { openMushaf = m } }
    func go(_ c: DhikrCategory?) { if openFeature != nil { innerCategory = c } else { openCategory = c } }
    func read(ayah a: Int, play: Bool = false) { go(MushafStart(page: Mushaf.shared.page(ofAyah: a), ayah: a, play: play)) }

    // MARK: السجل
    func key(_ d: Date) -> String {
        var c = Calendar(identifier: .gregorian); c.timeZone = prefs.place.timeZone
        let x = c.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", x.year ?? 0, x.month ?? 0, x.day ?? 0)
    }
    var today: DayLog { log[key(now)] ?? DayLog() }
    func day(_ back: Int) -> (Date, DayLog) { let d = now.addingTimeInterval(-86400 * Double(back)); return (d, log[key(d)] ?? DayLog()) }
    private func edit(_ f: (inout DayLog) -> Void) { var d = today; f(&d); log[key(now)] = d }
    func finished(_ id: String) { edit { $0.done.insert(id) } }
    func addTasbih(_ n: Int = 1) { edit { $0.tasbih += n } }
    func togglePrayer(_ s: Salah) { edit { if !$0.prayers.insert(s.rawValue).inserted { $0.prayers.remove(s.rawValue) } } }
    /// من زر «صلّيت» على التنبيه: يوم التنبيه نفسه، حتى لو انضغط بعد نص الليل
    func prayed(_ s: Salah, _ day: String) { log[day, default: DayLog()].prayers.insert(s.rawValue) }
    /// شي سواه على ساعته، بيومه هو
    func fromWatch(_ e: WatchEvent) {
        switch e.kind {
        case .prayer: log[e.day, default: DayLog()].prayers.insert(e.v)
        case .unpray: log[e.day, default: DayLog()].prayers.remove(e.v)
        case .tasbih: log[e.day, default: DayLog()].tasbih += e.v
        case .done: log[e.day, default: DayLog()].done.insert(e.id)
        case .khatma: if let to = Int(e.id) { QuranStore.shared.readOnWatch(to: to, pages: e.v, day: e.day) }
        }
    }
    func has(_ id: String) -> Bool { today.extra.contains(id) }
    func toggle(_ id: String) { edit { if !$0.extra.insert(id).inserted { $0.extra.remove(id) } } }
    static func full(_ d: DayLog) -> Bool { d.done.contains("morning") || d.done.contains("evening") }
    var streak: Int {
        var n = 0, i = Self.full(today) ? 0 : 1
        while i < 3660, Self.full(day(i).1) { n += 1; i += 1 }
        return n
    }
    var totalTasbih: Int { log.values.reduce(0) { $0 + $1.tasbih } }

    func isFavorite(_ id: String) -> Bool { prefs.favorites.contains(id) }
    func toggleFavorite(_ id: String) {
        if let i = prefs.favorites.firstIndex(of: id) { prefs.favorites.remove(at: i) } else { prefs.favorites.append(id) }
    }

    // MARK: الموقع
    func locate() {
        locationNote = nil
        switch manager.authorizationStatus {
        case .notDetermined: locating = true; manager.requestWhenInUseAuthorization()
        case .denied, .restricted: locationNote = tr("الموقع مقفل للتطبيق. افتحه من الإعدادات، أو اختر مدينتك من القائمة.")
        default: locating = true; manager.desiredAccuracy = kCLLocationAccuracyKilometer; manager.requestLocation()
        }
    }
    func startCompass() { if CLLocationManager.headingAvailable() { manager.headingFilter = 1; manager.startUpdatingHeading() } }
    func stopCompass() { manager.stopUpdatingHeading() }
    var hasCompass: Bool { CLLocationManager.headingAvailable() }

    fileprivate func found(_ l: CLLocation) {
        Task {
            let marks = try? await CLGeocoder().reverseGeocodeLocation(l, preferredLocale: Lang.locale)
            let m = marks?.first
            prefs.place = Place(name: m?.locality ?? m?.administrativeArea ?? tr("موقعي"), lat: l.coordinate.latitude, lon: l.coordinate.longitude,
                                tz: m?.timeZone?.identifier ?? TimeZone.current.identifier, country: m?.isoCountryCode ?? Locale.current.region?.identifier ?? "SA")
            prefs.placeChosen = true
            locating = false
        }
    }
}

extension AppModel: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        Task { @MainActor in
            guard self.locating else { return }
            switch self.manager.authorizationStatus {
            case .authorizedAlways, .authorizedWhenInUse: self.locate()
            case .denied, .restricted: self.locating = false; self.locate()
            default: break
            }
        }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        guard let x = l.last else { return }
        Task { @MainActor in self.found(x) }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError e: Error) {
        Task { @MainActor in
            guard self.locating else { return }
            self.locating = false; self.locationNote = tr("ما قدرنا نحدد موقعك الحين. اختر مدينتك من القائمة.")
        }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didUpdateHeading h: CLHeading) {
        let v = h.trueHeading >= 0 ? h.trueHeading : h.magneticHeading, bad = h.headingAccuracy < 0 || h.headingAccuracy > 25
        Task { @MainActor in self.heading = v; self.headingWeak = bad }
    }
    nonisolated func locationManagerShouldDisplayHeadingCalibration(_ m: CLLocationManager) -> Bool { true }
}
