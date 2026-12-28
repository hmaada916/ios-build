import SwiftUI

/// موضعك، علاماتك، ختمتك، وإعدادات المصحف
@MainActor
final class QuranStore: ObservableObject {
    enum Hide: String, Codable, CaseIterable { case none, words, all }
    struct Mark: Codable, Equatable, Identifiable { var ayah: Int, stone: Stone, at = Date(); var id: Int { ayah } }
    struct Khatma: Codable, Equatable { var start = Date(); var days = 30; var page = 0; var done = 0 }
    struct Data: Codable, Equatable {
        var page = 1
        var marks: [Mark] = []
        var theme = "night"
        var vertical = false
        var zoom: Double = 1
        var reciter = "Alafasy_128kbps"
        var rate: Double = 1
        var repeatEach = 1
        var pointer = true
        var khatma: Khatma?
        var read: [String: Int] = [:]        // اليوم ← كم صفحة
        var pageGoal = 4
        var tafsirSize: Double = 18
    }
    static let shared = QuranStore()
    @Published var data: Data { didSet { if data != oldValue { Saver.later(data, "quran"); if data.khatma != oldValue.khatma || data.read != oldValue.read { WatchBridge.shared.push() } } } }
    @Published var hide = Hide.none { didSet { shown = [] } }
    @Published var shown: Set<Int> = []
    @Published var wrong: Set<Int> = []
    @Published var soft: Set<Int> = []        // ملاحظات النطق
    @Published var focus: Range<Int>?          // كلمات درس اليوم: الباقي يخفت

    private init() { data = Tolerant.load("quran", or: Data()) }

    var theme: MushafTheme { let t = MushafTheme.by(data.theme); return t.premium && !Nafis.shared.active ? MushafTheme.all[0] : t }
    func mark(_ a: Int) -> Mark? { data.marks.first { $0.ayah == a } }
    func setMark(_ a: Int, _ s: Stone?) { data.marks.removeAll { $0.ayah == a }; if let s { data.marks.insert(Mark(ayah: a, stone: s), at: 0) } }

    /// صفحة انعرضت: نحفظ الموضع ونتقدم بالختمة
    func visited(_ p: Int) {
        if data.page != p { data.page = p }
        if var k = data.khatma, p == k.page + 1 || p == k.page + 2 { k.page = p - 1; data.khatma = k }
    }
    func finished(_ p: Int) {
        let k = AppModel.shared.key(Date()); data.read[k, default: 0] += 1; Hifz.shared.seen()
        if var x = data.khatma, p == x.page + 1 { x.page = p; if p == Mushaf.pageCount { x.done += 1; x.page = 0; x.start = Date() }; data.khatma = x }
    }
    /// قال على الساعة إنه قرأ ورده لين صفحة كذا
    func readOnWatch(to p: Int, pages n: Int, day: String) {
        guard var x = data.khatma, p > x.page, p <= Mushaf.pageCount else { return }
        data.read[day, default: 0] += n; x.page = p; if p == Mushaf.pageCount { x.done += 1; x.page = 0; x.start = Date() }; data.khatma = x
    }
    var readToday: Int { data.read[AppModel.shared.key(Date())] ?? 0 }
    /// ورد اليوم من الختمة
    var portion: ClosedRange<Int>? {
        guard let k = data.khatma, k.page < Mushaf.pageCount else { return nil }
        let day = max(0, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: k.start), to: Calendar.current.startOfDay(for: Date())).day ?? 0)
        let left = max(1, k.days - day), n = Int((Double(Mushaf.pageCount - k.page) / Double(left)).rounded(.up))
        return (k.page + 1)...min(Mushaf.pageCount, k.page + n)
    }
}

/// يقرأ إعدادات محفوظة من إصدار أقدم: الحقول الجديدة تاخذ قيمتها الافتراضية
enum Tolerant {
    static func load<T: Codable>(_ key: String, or d: T) -> T {
        guard let s = UserDefaults.standard.data(forKey: key), let old = (try? JSONSerialization.jsonObject(with: s)) as? [String: Any] else { return d }
        return decode(old, or: d)
    }
    static func decode<T: Codable>(_ old: [String: Any], or d: T) -> T {
        guard let e = try? JSONEncoder().encode(d), var base = (try? JSONSerialization.jsonObject(with: e)) as? [String: Any] else { return d }
        base.merge(old) { $1 }
        guard let m = try? JSONSerialization.data(withJSONObject: base) else { return d }
        return (try? JSONDecoder().decode(T.self, from: m)) ?? d
    }
}
