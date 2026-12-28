import Foundation

/// يوم واحد زي ما تشوفه الساعة
struct WatchDay: Codable, Equatable { var day = "", prayers: Set<Int> = [], tasbih = 0, done: Set<String> = [], pages = 0 }

/// شي سويته على الساعة: ينرسل للجوال مرة وحدة، حتى لو كان بعيد
struct WatchEvent: Codable, Equatable {
    enum Kind: String, Codable { case prayer, unpray, tasbih, done, khatma }
    var n: Int, day: String, kind: Kind, v = 0, id = ""
    func apply(_ d: inout WatchDay) {
        guard d.day == day else { return }
        switch kind {
        case .prayer: d.prayers.insert(v)
        case .unpray: d.prayers.remove(v)
        case .tasbih: d.tasbih += v
        case .done: d.done.insert(id)
        case .khatma: d.pages += v
        }
    }
}
/// عند الساعة: كل حدث له رقم، ويبقى هنا لين يقول الجوال إنه وصله
struct WatchOutbox: Codable, Equatable {
    var run = UUID().uuidString, n = 0
    var waiting: [WatchEvent] = [], sent = 0
    mutating func add(_ k: WatchEvent.Kind, _ day: String, v: Int = 0, id: String = "") {
        // التسبيح ينجمع بحدث واحد ما دام ما انرسل
        if k == .tasbih, let i = waiting.indices.last, waiting[i].kind == .tasbih, waiting[i].day == day, waiting[i].n > sent { waiting[i].v += v; return }
        n += 1; waiting.append(WatchEvent(n: n, day: day, kind: k, v: v, id: id)); if waiting.count > 400 { waiting.removeFirst(waiting.count - 400) }
    }
    mutating func take() -> [WatchEvent] { let l = waiting.filter { $0.n > sent }; sent = n; return l }
    mutating func arrived(_ seen: Int) { waiting.removeAll { $0.n <= seen } }
    /// اللي عند الجوال، وفوقه اللي ما وصله بعد
    func now(_ base: WatchDay, _ day: String) -> WatchDay { var d = base.day == day ? base : WatchDay(day: day); for e in waiting { e.apply(&d) }; return d }
}
/// عند الجوال: آخر رقم وصل من كل ساعة، عشان نفس الحدث ما ينحسب مرتين
struct WatchInbox: Codable, Equatable {
    var seen: [String: Int] = [:]
    mutating func new(_ run: String, _ l: [WatchEvent]) -> [WatchEvent] { let k = seen[run] ?? 0, o = l.filter { $0.n > k }.sorted { $0.n < $1.n }; if let m = o.last { seen[run] = m.n }; return o }
}
