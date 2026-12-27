import Foundation

/// بحث بالمعنى: كلماتك تندوّر في التفسير الميسر، والآية اللي تفسيرها أقرب لها تجي أول
final class Meaning: @unchecked Sendable {
    static let shared = Meaning()
    private let index: [String: [Int32]], size: [Float]
    private static let stop: Set<String> = Set("ايه ايات اية عن في من الي علي على ما هل وش ايش كيف مع او ان لا يا الله الذي التي هذا هذه كل قال سوره سورة اللي تتكلم يتكلم فيها".split(separator: " ").map { Meaning.stem(String($0)) })

    private init() {
        var ix: [String: [Int32]] = [:], z = [Float](repeating: 1, count: 6236)
        for a in 0..<6236 {
            let w = Self.words(Tafsir.shared.text(a)); z[a] = Float(max(6, w.count)).squareRoot()
            for t in Set(w) { ix[t, default: []].append(Int32(a)) }
        }
        index = ix; size = z
    }
    static func words(_ s: String) -> [String] { Library.plain(s).split { !$0.isLetter }.map { stem(String($0)) }.filter { $0.count > 1 } }
    /// جذع الكلمة بالتقريب: بدون «الـ» وحروف العطف والضمائر، عشان «الصابرين» تلقى «صابر»
    static func stem(_ w: String) -> String {
        var s = w.replacingOccurrences(of: "ة", with: "ه")
        for p in ["وال", "بال", "فال", "كال", "لل", "ال"] where s.hasPrefix(p) && s.count - p.count >= 3 { s.removeFirst(p.count); break }
        if s.count > 4, let c = s.first, "وفبلك".contains(c) { s.removeFirst() }
        for e in ["هما", "كما", "هم", "هن", "كم", "ها", "نا", "ون", "ين", "ان", "ات", "وا", "يه", "ه", "ي"] where s.hasSuffix(e) && s.count - e.count >= 3 { s.removeLast(e.count); break }
        return s
    }
    func search(_ q: String, skip: Set<Int> = [], limit: Int = 25) -> [Int] {
        let t = Array(Set(Self.words(q))).filter { !Self.stop.contains($0) && $0.count > 2 }
        guard !t.isEmpty else { return [] }
        var score: [Int32: Float] = [:], hits: [Int32: Int] = [:]
        for w in t { guard let l = index[w] else { continue }; let idf = log(6236 / Float(l.count)); for a in l { score[a, default: 0] += idf; hits[a, default: 0] += 1 } }
        let need = t.count <= 2 ? t.count : (t.count + 1) / 2
        var l: [(a: Int, s: Float)] = []
        for (a, s) in score where (hits[a] ?? 0) >= need && !skip.contains(Int(a)) { l.append((Int(a), s / size[Int(a)])) }
        l.sort { $0.s == $1.s ? $0.a < $1.a : $0.s > $1.s }
        return l.prefix(limit).map { $0.a }
    }
}
