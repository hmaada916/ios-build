import Foundation

/// اللي يرسله الجوال للساعة: مكانك وحسابك، ويومك، ووردك من الختمة
struct WatchCard: Codable, Equatable {
    struct Line: Codable, Equatable, Identifiable { var text: String, target: Int; var id: String { text } }
    var place = Place.riyadh, method = Method.auto, hanafi = false, hijriShift = 0
    var stone: Stone?, haptics = true, lang: String?
    var phrases: [Line] = [], day = WatchDay()
    var from = 0, to = 0, page = 0                 // ورد الختمة اليوم، وآخر صفحة وصلها
    var seen: [String: Int] = [:]
    static func key(_ d: Date, _ tz: TimeZone) -> String {
        var c = Calendar(identifier: .gregorian); c.timeZone = tz; let x = c.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", x.year ?? 0, x.month ?? 0, x.day ?? 0)
    }
}
