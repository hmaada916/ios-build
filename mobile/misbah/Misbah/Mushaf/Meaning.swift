import Foundation

/// بحث بالمعنى، كله على الجهاز: مواضيع بآياتها المعروفة، ثم الآيات اللي تفسيرها أقرب لكلامك حتى لو ما فيها الكلمة نفسها
final class Meaning: @unchecked Sendable {
    struct Topic: Decodable, Identifiable { let n: String, k: [String], a: [Int]; var id: String { n } }
    struct Result { var topics: [Topic] = [], close: [Int] = [] }
    static let shared = Meaning()
    private let topics: [(Topic, Set<String>)], index: [String: [Int32]], roots: [String: [Int32]], weight: [Float], sure: Set<String>, skip: Set<String>
    private static let common = "ايه ايات عن في من الي علي على ما هل وش ايش كيف مع او ان لا يا الله الذي التي هذا هذه كل قال سوره اللي تتكلم يتكلم فيها قصه النهي حكم فضل صفات اهل معني عليه السلام اداب"

    private init() {
        let m = Mushaf.shared
        // كل كلمة تتحلل مرة وحدة، مهما تكررت
        let docs = (0..<6236).map { Self.split(Tafsir.shared.text($0) + " " + m.plain[m.words(ofAyah: $0)].joined(separator: " ")) }
        let all = Set(docs.joined()), sure = Set(all.compactMap { $0.contains("والد") ? nil : Self.article($0) })
        let stems = Dictionary(uniqueKeysWithValues: all.map { ($0, Self.stem($0, sure)) })
        var ix: [String: [Int32]] = [:], rx: [String: [Int32]] = [:], z: [Float] = []
        let mean = Float(docs.reduce(0) { $0 + $1.count }) / 6236
        for (a, d) in docs.enumerated() {
            let s = Set(d.map { stems[$0]! }); z.append(1 / (0.6 + 0.4 * Float(d.count) / mean))
            for w in s { ix[w, default: []].append(Int32(a)) }
            for r in Set(s.map(Self.root)) where r.count > 2 { rx[r, default: []].append(Int32(a)) }
        }
        let list = Bundle.main.url(forResource: "topics", withExtension: "json").flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([Topic].self, from: $0) } ?? []
        let skip = Set(Self.split(Self.common).map { Self.stem($0, sure) })
        topics = list.map { t in (t, Set((t.k + Self.split(t.n)).map { Self.stem(Self.fold($0), sure) }).subtracting(skip)) }
        index = ix; roots = rx; weight = z; self.sure = sure; self.skip = skip
    }

    // MARK: الكلمات
    static func fold(_ s: String) -> String { Library.plain(s).replacingOccurrences(of: "ؤ", with: "و").replacingOccurrences(of: "ئ", with: "ي") }
    static func split(_ s: String) -> [String] { fold(s).split { !$0.isLetter }.map(String.init).filter { $0.count > 1 } }
    private static let heads = ["وبال", "وال", "بال", "فال", "كال", "ولل", "لل", "ال"], tails = ["هما", "كما", "هم", "هن", "كم", "ها", "نا", "ون", "ين", "ان", "ات", "وا", "يه", "ه", "ي"]
    private static func cut(_ s: String) -> String { for e in tails where s.hasSuffix(e) && s.count - e.count >= 3 { return String(s.dropLast(e.count)) }; return s }
    /// الكلمة المعرّفة بـ«الـ» نعرف أولها أكيد. منها نتعلم إن «وفاء» واوها منها، مو حرف عطف
    private static func article(_ w: String) -> String? { for p in heads where w.hasPrefix(p) && w.count - p.count >= 3 { return cut(String(w.dropFirst(p.count))) }; return nil }
    static func stem(_ w: String, _ sure: Set<String>) -> String {
        if w.contains("والد") { return "والد" }
        if let a = article(w) { return a }
        let s = cut(w)
        if w.count > 4, let c = w.first, "وفبلك".contains(c), !sure.contains(s) { return cut(String(w.dropFirst())) }
        return s
    }
    /// أصل الكلمة بالتقريب: «الصابرين» و«يصبرون» و«صبر» كلها صبر
    static func root(_ s: String) -> String {
        guard let f = s.first else { return s }
        var r = String(f) + s.dropFirst().filter { !"اوي".contains($0) }
        if r.count > 3, let c = r.first, "ميتنا".contains(c) { r.removeFirst() }
        if r.count > 3, r.first == "ت" { r.removeFirst() }
        return r
    }

    // MARK: البحث
    func search(_ q: String, except: Set<Int> = [], limit: Int = 25) -> Result {
        var t: [String] = []
        for w in Self.split(q).map({ Self.stem($0, sure) }) where !skip.contains(w) && !t.contains(w) { t.append(w) }
        guard !t.isEmpty else { return Result() }
        let hits = topics.map { ($0.0, $0.1.intersection(t).count) }, top = hits.map { $0.1 }.max() ?? 0
        let about = top == 0 ? [] : Array(hits.filter { $0.1 == top }.map { $0.0 }.prefix(2))
        // الموضوع غطّى الكلام كله: آياته تكفي، وما نخلط معها شي أبعد
        if !about.isEmpty, t.allSatisfy({ w in topics.contains { $0.0.n == about[0].n && $0.1.contains(w) } }) { return Result(topics: about) }
        var score: [Int32: Float] = [:], seen: [Int32: Int] = [:], n = 0
        for w in t where w.count > 2 {
            var g: [Int32: Float] = [:]
            for a in roots[Self.root(w)] ?? [] { g[a] = 0.45 }
            for a in index[w] ?? [] { g[a] = 1 }
            guard !g.isEmpty else { continue }
            n += 1; let idf = log(1 + 6236 / Float(g.count))
            for (a, v) in g { score[a, default: 0] += idf * v; seen[a, default: 0] += 1 }
        }
        let hide = except.union(about.flatMap { $0.a }); var l: [(a: Int, s: Float)] = []
        for (a, s) in score { l.append((Int(a), s * weight[Int(a)] * pow(Float(seen[a] ?? 0) / Float(max(1, n)), 1.5))) }
        l.sort { $0.s == $1.s ? $0.a < $1.a : $0.s > $1.s }
        let floor = (l.first?.s ?? 0) * 0.35
        return Result(topics: about, close: Array(l.filter { $0.s >= floor && !hide.contains($0.a) }.prefix(limit).map { $0.a }))
    }
}
