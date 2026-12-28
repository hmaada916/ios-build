import Foundation

/// قلب المزامنة: كل معلومة صغيرة لها مسار ووقت آخر تغيير، والأحدث يغلب.
/// كذا لو سبّحت من جهاز وقرأت من جهاز ثاني ينجمعون، وما يمسح واحد شغل الثاني
indirect enum SyncShape {
    case value                                // معلومة وحدة، الأحدث يغلب
    case most                                 // عدّاد، الأكبر يغلب
    case set                                  // مجموعة نصوص أو أرقام
    case list(String, [String: SyncShape])        // قائمة عناصر لها معرّف، وفيها أجزاء تتزامن لحالها
    case dict(SyncShape)
    case object([String: SyncShape])

    /// اللي يتزامن من بيانات التطبيق: تقدمك وأخطاؤك وأذكارك. إعدادات الجهاز (المدينة، التنبيهات) تبقى له
    static let app: [String: SyncShape] = [
        "prefs": .object(["own": .list("id", [:]), "loved": .list("id", ["days": .set]), "phrases": .list("id", [:]), "favorites": .set, "known": .set, "fasted": .set, "hadith": .set]),
        "log": .dict(.object(["done": .set, "tasbih": .most, "prayers": .set, "extra": .set])),
        "quran": .object(["page": .value, "marks": .list("ayah", [:]), "khatma": .value, "read": .dict(.most), "pageGoal": .value]),
        "hifz": .object(["slips": .list("word", [:]), "takes": .list("id", [:]), "pages": .dict(.value), "hours": .value]),
        "plan": .object(["now": .object(["order": .value, "first": .value, "lines": .value, "days": .value, "started": .value, "minute": .value, "lessons": .list("id", [:])]), "at": .value]),
        "family": .object(["list": .list("id", [:])]),
        "season": .object(["nights": .dict(.value), "zakat": .value, "recited": .set]),
    ]
}

struct SyncState: Equatable {
    /// v: القيمة كنص JSON، أو nil إذا انحذفت. t: متى تغيّرت (ثواني)
    struct Cell: Equatable { var v: String?; var t: Int }
    var cells: [String: Cell] = [:]
    static let sep = "\t"

    // MARK: من البيانات للخلايا
    static func text(_ x: Any) -> String { (try? JSONSerialization.data(withJSONObject: x, options: [.fragmentsAllowed, .sortedKeys])).map { String(decoding: $0, as: UTF8.self) } ?? "null" }
    static func parse(_ s: String) -> Any? { try? JSONSerialization.jsonObject(with: Data(s.utf8), options: [.fragmentsAllowed]) }
    private static func id(_ x: Any?) -> String { x.map { $0 is String ? $0 as! String : text($0) } ?? "" }

    static func flat(_ x: Any?, _ s: SyncShape, _ path: String, into o: inout [String: String]) {
        guard let x, !(x is NSNull) else { return }
        switch s {
        case .value, .most: o[path] = text(x)
        case .set: for e in x as? [Any] ?? [] { o[path + sep + text(e)] = "1" }
        case .list(let k, let parts):
            for e in x as? [[String: Any]] ?? [] {
                let p = path + sep + id(e[k]); var rest = e
                for (n, q) in parts { flat(e[n], q, p + sep + n, into: &o); rest[n] = nil }
                o[p] = text(rest)
            }
        case .dict(let q): for (k, v) in x as? [String: Any] ?? [:] { flat(v, q, path + sep + k, into: &o) }
        case .object(let q): let d = x as? [String: Any] ?? [:]; for (k, v) in q { flat(d[k], v, path + sep + k, into: &o) }
        }
    }
    static func flat(_ docs: [String: Any]) -> [String: String] { var o: [String: String] = [:]; for (k, s) in SyncShape.app { flat(docs[k], s, k, into: &o) }; return o }

    // MARK: تغييرات هذا الجهاز
    /// يقارن بآخر حالة: اللي تغيّر ياخذ وقت الحين، واللي اختفى ينكتب محذوف. يرجع true إذا تغيّر شي
    mutating func note(_ now: [String: String], at t: Int) -> Bool {
        var changed = false
        for (k, v) in now where cells[k]?.v != v { cells[k] = Cell(v: v, t: max(t, (cells[k]?.t ?? 0) + 1)); changed = true }
        for (k, c) in cells where c.v != nil && now[k] == nil { cells[k] = Cell(v: nil, t: max(t, c.t + 1)); changed = true }
        return changed
    }
    /// يدمج حالة جهاز ثاني، ويرجع المسارات اللي تغيّرت هنا
    mutating func merge(_ o: SyncState) -> Bool {
        var changed = false
        for (k, c) in o.cells {
            guard let m = cells[k] else { cells[k] = c; if c.v != nil { changed = true }; continue }
            if Self.counter(k), let a = m.v.flatMap(Double.init), let b = c.v.flatMap(Double.init) { if b > a { cells[k] = c; changed = true }; continue }
            if c.t > m.t || (c.t == m.t && (c.v ?? "") > (m.v ?? "")) { if m.v != c.v { changed = true }; cells[k] = c }
        }
        return changed
    }
    static func counter(_ path: String) -> Bool { let p = path.components(separatedBy: sep); return (p[0] == "log" && p.last == "tasbih") || (p[0] == "quran" && p.count == 3 && p[1] == "read") }
    /// المحذوف القديم يروح بعد أربع شهور عشان ما تكبر النسخة
    mutating func prune(before t: Int) { cells = cells.filter { $0.value.v != nil || $0.value.t > t } }

    // MARK: من الخلايا للبيانات
    /// يرجّع بيانات كاملة: اللي يتزامن من الخلايا، والباقي من بيانات هذا الجهاز
    func build(over docs: [String: Any]) -> [String: Any] {
        let tree = Node()
        for (k, c) in cells { if let v = c.v { tree.put(k.components(separatedBy: Self.sep)[...], v) } }
        var o = docs
        for (k, s) in SyncShape.app { if let n = tree.kids[k] { o[k] = n.make(s, over: docs[k]) } else if docs[k] != nil { o[k] = Node().make(s, over: docs[k]) } }
        return o
    }
    private final class Node {
        var kids: [String: Node] = [:], v: String?
        func put(_ p: ArraySlice<String>, _ x: String) { guard let f = p.first else { v = x; return }; let n = kids[f] ?? Node(); kids[f] = n; n.put(p.dropFirst(), x) }
        func make(_ s: SyncShape, over old: Any?) -> Any? {
            switch s {
            case .value, .most: return v.flatMap(SyncState.parse)
            case .set:                        // الترتيب القديم يبقى، والجديد آخر شي
                var left = Set(kids.keys), out: [Any] = []
                for e in old as? [Any] ?? [] { let t = SyncState.text(e); if left.remove(t) != nil { out.append(e) } }
                return out + left.sorted().compactMap(SyncState.parse)
            case .list(let k, let parts):
                var left = kids, out: [[String: Any]] = []
                func item(_ n: Node, _ was: [String: Any]?) -> [String: Any]? {
                    guard var d = n.v.flatMap(SyncState.parse) as? [String: Any] else { return nil }
                    for (p, q) in parts { d[p] = (n.kids[p] ?? Node()).make(q, over: was?[p]) }
                    return d
                }
                for e in old as? [[String: Any]] ?? [] { if let n = left.removeValue(forKey: SyncState.id(e[k])), let d = item(n, e) { out.append(d) } }
                return out + left.sorted { $0.key < $1.key }.compactMap { item($0.value, nil) }
            case .dict(let q):
                let was = old as? [String: Any] ?? [:]; var d: [String: Any] = [:]
                for (n, c) in kids { d[n] = c.make(q, over: was[n]) }
                return d
            case .object(let q):
                guard !kids.isEmpty || old != nil else { return nil }
                var d = old as? [String: Any] ?? [:]
                for (n, s) in q { if let c = kids[n] { d[n] = c.make(s, over: d[n]) } else { switch s { case .value, .most: d[n] = nil; case .set, .list: d[n] = [Any](); case .dict: d[n] = [String: Any](); case .object: d[n] = nil } } }
                return d
            }
        }
    }

    // MARK: النقل
    var packed: Data { (try? JSONSerialization.data(withJSONObject: ["v": 1, "c": cells.mapValues { c -> [Any] in c.v.map { [c.t, $0] } ?? [c.t] }] as [String: Any])) ?? Data() }
    init() {}
    init?(packed d: Data) {
        guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let v = o["v"] as? Int, v == 1, let c = o["c"] as? [String: [Any]] else { return nil }
        for (k, a) in c { guard let t = a.first as? Int else { continue }; cells[k] = Cell(v: a.count > 1 ? a[1] as? String : nil, t: t) }
    }
}
