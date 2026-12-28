import Foundation

/// ختمة العائلة: ثلاثين جزء تتوزع على الأهل والأصحاب. بدون سيرفر: كل واحد يرسل تحديثه برسالة، والتطبيق يدمجه
struct Family: Codable, Equatable, Identifiable {
    struct Member: Codable, Equatable, Identifiable { var id: String, name: String, stone: Int, at: Int }
    /// جزء واحد: مع مين، وهل خلص. at وقت آخر تغيير بالثواني، والأحدث يغلب
    struct Part: Codable, Equatable { var who: String? = nil; var done = false; var at = 0 }
    var id: String, name: String
    var round = 1                             // الختمة رقم كم
    var start: Int, days: Int
    var members: [Member] = []
    var parts: [Part] = Array(repeating: Part(), count: 30)
    var at: Int                               // آخر تغيير بالاسم والمدة
    var me: String?                           // أنا مين فيهم. ما تنرسل

    static func code(_ n: Int) -> String { let a = Array("abcdefghjkmnpqrstuvwxyz23456789"); return String((0..<n).map { _ in a.randomElement()! }) }

    var done: Int { parts.filter(\.done).count }
    func member(_ id: String?) -> Member? { id.flatMap { i in members.first { $0.id == i } } }
    func parts(of id: String) -> [Int] { parts.indices.filter { parts[$0].who == id } }
    func score(_ id: String) -> Int { parts.filter { $0.who == id && $0.done }.count }
    /// الأسبق للأعلى إنجازًا
    var ranking: [Member] { members.sorted { let a = (score($0.id), -$0.at), b = (score($1.id), -$1.at); return a > b } }

    mutating func take(_ juz: Int, _ who: String?, now: Int) { parts[juz] = Part(who: who, done: false, at: now) }
    mutating func mark(_ juz: Int, _ on: Bool, now: Int) { parts[juz].done = on; parts[juz].at = now }
    /// يوزّع الأجزاء الفاضية بالتساوي على الأعضاء، متتالية قدر الإمكان
    mutating func deal(now: Int) {
        guard !members.isEmpty else { return }
        let free = parts.indices.filter { parts[$0].who == nil && !parts[$0].done }; guard !free.isEmpty else { return }
        var load = Dictionary(uniqueKeysWithValues: members.map { ($0.id, parts(of: $0.id).count) }), need: [String] = []
        for _ in free { let m = members.min { load[$0.id]! < load[$1.id]! }!; load[m.id]! += 1; need.append(m.id) }
        let order = members.flatMap { m in need.filter { $0 == m.id } }
        for (j, w) in zip(free, order) { parts[j] = Part(who: w, done: false, at: now) }
    }
    mutating func again(now: Int) { round += 1; start = now; at = now; for i in parts.indices { parts[i] = Part(who: parts[i].who, done: false, at: now) } }
    mutating func remove(_ id: String, now: Int) { members.removeAll { $0.id == id }; for i in parts.indices where parts[i].who == id && !parts[i].done { parts[i] = Part(at: now) } }

    /// يدمج نسخة وصلت من واحد ثاني. الأحدث يغلب بكل جزء لحاله، والختمة الجديدة تغلب القديمة
    mutating func merge(_ o: Family) {
        guard o.id == id else { return }
        if o.at > at { name = o.name; days = o.days; at = o.at }
        for m in o.members { if let i = members.firstIndex(where: { $0.id == m.id }) { if m.at > members[i].at { members[i] = m } } else { members.append(m) } }
        if o.round > round { round = o.round; start = o.start; parts = o.parts }
        else if o.round == round { for i in 0..<30 where o.parts[i].at > parts[i].at || (o.parts[i].at == parts[i].at && o.parts[i].done && !parts[i].done) { parts[i] = o.parts[i] } }
        members.sort { ($0.at, $0.id) < ($1.at, $1.id) }
    }

    // MARK: الرمز
    /// صيغة مختصرة تنرسل برسالة: كل الأوقات فرق عن بداية الختمة
    func packed() -> Data {
        let ids = members.map(\.id)
        let m: [[Any]] = members.map { [$0.id, $0.name, $0.stone, $0.at - start] }
        let p: [[Any]] = parts.map { [$0.who.flatMap(ids.firstIndex) ?? -1, $0.done ? 1 : 0, $0.at == 0 ? 0 : $0.at - start + 1_000_000] }
        return (try? JSONSerialization.data(withJSONObject: [1, id, name, round, start, days, at - start, m, p] as [Any])) ?? Data()
    }
    static func unpack(_ d: Data) -> Family? {
        guard let a = (try? JSONSerialization.jsonObject(with: d)) as? [Any], a.count >= 9, let v = a[0] as? Int, v == 1, let id = a[1] as? String, let name = a[2] as? String,
              let round = a[3] as? Int, let start = a[4] as? Int, let days = a[5] as? Int, let at = a[6] as? Int, let m = a[7] as? [[Any]], let p = a[8] as? [[Any]], p.count == 30, m.count <= 60, (1...400).contains(days), id.count <= 20 else { return nil }
        var c = Family(id: id, name: String(name.prefix(40)), round: round, start: start, days: days, at: start + at)
        for x in m { guard x.count >= 4, let i = x[0] as? String, i.count <= 20, let n = x[1] as? String, let s = x[2] as? Int, let t = x[3] as? Int else { return nil }; c.members.append(Member(id: i, name: String(n.prefix(30)), stone: min(4, max(0, s)), at: start + t)) }
        for (j, x) in p.enumerated() { guard x.count >= 3, let w = x[0] as? Int, let d = x[1] as? Int, let t = x[2] as? Int else { return nil }; c.parts[j] = Part(who: c.members.indices.contains(w) ? c.members[w].id : nil, done: d == 1, at: t == 0 ? 0 : start + t - 1_000_000) }
        return c
    }
    /// base64 بدون رموز تخرب بالروابط
    static func text(_ d: Data) -> String { d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
    static func data(_ s: String) -> Data? { let t = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/"); return Data(base64Encoded: t + String(repeating: "=", count: (4 - t.count % 4) % 4)) }
    static let mark = "NAZM1."
    /// يلقى الرمز داخل أي رسالة
    static func find(_ s: String) -> String? {
        guard let r = s.range(of: mark) else { return nil }
        let ok = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"); let t = s[r.upperBound...].prefix { ok.contains($0) }
        return t.count > 20 ? String(t) : nil
    }
}
