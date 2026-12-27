import Foundation

/// آية وذكر اليوم، للتطبيق والودجت
struct DailyText: Codable, Hashable { let t: String, s: String; let a: Int? }
struct Daily: Codable {
    let ayat: [DailyText], athkar: [DailyText]
    static let shared: Daily = {
        guard let u = Bundle.main.url(forResource: "daily", withExtension: "json"), let d = try? Data(contentsOf: u), let x = try? JSONDecoder().decode(Daily.self, from: d) else { return Daily(ayat: [], athkar: []) }
        return x
    }()
    private func pick(_ l: [DailyText], _ n: Int) -> DailyText { l.isEmpty ? DailyText(t: "", s: "", a: nil) : l[((n % l.count) + l.count) % l.count] }
    private func day(_ d: Date) -> Int { Int((d.timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT(for: d))) / 86400) }
    /// قفزات 17 عشان الأيام المتتالية ما تجي ورا بعض من نفس السورة
    func ayah(_ d: Date, step: Int = 0) -> DailyText { pick(ayat, (day(d) + step) * 17) }
    func dhikr(_ d: Date, step: Int = 0) -> DailyText { pick(athkar, (day(d) + step) * 8) }
}
