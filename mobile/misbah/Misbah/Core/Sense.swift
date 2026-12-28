import Foundation

/// الأحاديث: النووية والقدسية ورياض الصالحين، كما هي بالمصدر. كل حديث له رقم واحد بالتسلسل
final class Hadith: @unchecked Sendable {
    struct Chapter: Decodable { let n: String, i: [String] }
    struct Book: Decodable, Identifiable { let id: String, n: String, num: Bool, ch: [Chapter] }
    struct Ref: Identifiable, Hashable { let book: Int, chapter: Int, item: Int, at: Int; var id: Int { at } }
    static let shared = Hadith()
    let books: [Book], all: [Ref]
    private let start: [[Int]]      // أول رقم بكل باب، عشان الباب يطلع على طول بدل ما ندوّر بكل الأحاديث
    private init() {
        books = Bundle.main.url(forResource: "hadith", withExtension: "json").flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([Book].self, from: $0) } ?? []
        var o: [Ref] = [], s: [[Int]] = []; for (b, x) in books.enumerated() { s.append([]); for (c, y) in x.ch.enumerated() { s[b].append(o.count); for i in y.i.indices { o.append(Ref(book: b, chapter: c, item: i, at: o.count)) } } }; all = o; start = s
    }
    func text(_ r: Ref) -> String { books[r.book].ch[r.chapter].i[r.item] }
    func source(_ r: Ref) -> String { let b = books[r.book]; return b.num ? "\(tr(data: b.n)) · \(r.item + 1)" : "\(tr(data: b.n)) · \(tr(data: b.ch[r.chapter].n))" }
    func chapter(_ b: Int, _ c: Int) -> [Ref] { let s = start[b][c]; return Array(all[s..<s + books[b].ch[c].i.count]) }
    /// معرّف ثابت للمحفوظ، ما يتغيّر لو زدنا كتب
    func key(_ r: Ref) -> String { "\(books[r.book].id):\(r.chapter):\(r.item)" }
    func ref(_ k: String) -> Ref? { let p = k.split(separator: ":"); guard p.count == 3, let b = books.firstIndex(where: { $0.id == p[0] }), let c = Int(p[1]), let i = Int(p[2]) else { return nil }; return all.first { $0.book == b && $0.chapter == c && $0.item == i } }
    private lazy var plain: [String] = all.map { Library.plain(text($0)) }
    func search(_ q: String, limit: Int = 60) -> [Ref] {
        let p = Library.plain(q.trimmingCharacters(in: .whitespacesAndNewlines)); guard p.count > 1 else { return [] }
        return Array(plain.indices.lazy.filter { self.plain[$0].contains(p) }.prefix(limit).map { self.all[$0] })
    }
}

/// يفهم المعنى مو الكلمة بس: «ضايق صدري» يوصلك لأدعية الكرب. كلمات متعلّمة من كتب الحديث والتفسير (Tools/build_sense.py)، كله على الجهاز
final class Sense: @unchecked Sendable {
    static let shared = Sense()
    struct Place: Identifiable, Hashable { let cat: String, item: Int; var id: String { "\(cat)-\(item)" } }
    private var dim = 0, ids: [String: Int] = [:], sure: Set<String> = [], idf: [Float] = [], words: [Int8] = [], docs: [Int8] = []
    private var items = 0, count = 0, bags: [[UInt16]] = [], size: [Float] = [], syn: [String: [String]] = [:]
    private let places: [Place]

    private init() {
        places = Library.shared.categories.flatMap { c in c.i.indices.map { Place(cat: c.id, item: $0) } }
        guard let u = Bundle.main.url(forResource: "sense", withExtension: "bin"), let d = try? Data(contentsOf: u, options: .mappedIfSafe) else { return }
        d.withUnsafeBytes { (b: UnsafeRawBufferPointer) in
            func n(_ i: Int) -> Int { Int(b.loadUnaligned(fromByteOffset: i * 4, as: UInt32.self)) }
            dim = n(0); let v = n(1); items = n(2); count = items + n(3); var p = 16
            var z = p; while b[z] != 0 { z += 1 }
            let list = String(decoding: b[p..<z], as: UTF8.self).split(separator: "\n").map(String.init); p = z + 1
            guard list.count == v else { return }
            for (i, w) in list.enumerated() { ids[w] = i; if b[p + i] == 1 { sure.insert(w) } }; p += v
            idf = (0..<v).map { Float(b[p + $0]) / 20 }; p += v
            words = [Int8](b[p..<p + v * dim].bindMemory(to: Int8.self)); p += v * dim
            docs = [Int8](b[p..<p + count * dim].bindMemory(to: Int8.self)); p += count * dim
            for _ in 0..<count {
                size.append(Float(b.loadUnaligned(fromByteOffset: p, as: UInt16.self))); let k = Int(b.loadUnaligned(fromByteOffset: p + 2, as: UInt16.self)); p += 4
                bags.append((0..<k).map { b.loadUnaligned(fromByteOffset: p + $0 * 2, as: UInt16.self) }); p += k * 2
            }
        }
        // كلام الناس ← كلمات النصوص. اللي ما بعده شي ما له أثر بالبحث («كيف»، «عندي»)
        let t = Bundle.main.url(forResource: "synonyms", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        for l in t.split(separator: "\n") where !l.hasPrefix("#") {
            let p = l.split(separator: "=", omittingEmptySubsequences: false); guard p.count == 2 else { continue }
            let to = Meaning.split(String(p[1])).map { Meaning.stem($0, sure) }
            for w in Meaning.split(p[0].lowercased()) { syn[Meaning.stem(w, sure), default: []] += to }
        }
    }
    /// كلمات البحث بعد ما نترجمها لكلام النصوص
    func terms(_ q: String) -> [String] {
        var o: [String] = []
        for w in Meaning.split(q.lowercased()).map({ Meaning.stem($0, sure) }) { for x in syn[w] ?? [w] where !o.contains(x) { o.append(x) } }
        return o
    }
    static func latin(_ q: String) -> Bool { q.unicodeScalars.contains { $0.isASCII && $0.properties.isAlphabetic } }

    private func rank(_ q: String, _ r: Range<Int>, limit: Int, near: Float = 0.62) -> [Int] {
        let k = terms(q).compactMap { ids[$0] }; guard dim > 0, !k.isEmpty else { return [] }
        var v = [Float](repeating: 0, count: dim)
        for i in k { var n: Float = 0; for j in 0..<dim { let x = Float(words[i * dim + j]); n += x * x }; let s = idf[i] / max(1, n.squareRoot()); for j in 0..<dim { v[j] += Float(words[i * dim + j]) * s } }
        let vn = max(1e-6, v.reduce(0) { $0 + $1 * $1 }.squareRoot()), want = Dictionary(k.map { (UInt16($0), idf[$0]) }, uniquingKeysWith: max)
        var cos = [Float](repeating: 0, count: r.count), lex = cos
        docs.withUnsafeBufferPointer { d in
            for (o, i) in r.enumerated() {
                var s: Float = 0, n: Float = 0
                for j in 0..<dim { let x = Float(d[i * dim + j]); s += x * v[j]; n += x * x }
                cos[o] = n == 0 ? 0 : s / (n.squareRoot() * vn)
                var l: Float = 0; for w in bags[i] { if let x = want[w] { l += x } }; lex[o] = l / (1 + 0.02 * size[i])
            }
        }
        let top = max(1e-6, lex.max() ?? 0), score = r.indices.map { $0 - r.lowerBound }.map { 0.6 * cos[$0] + 0.4 * lex[$0] / top }
        let best = score.indices.sorted { score[$0] == score[$1] ? $0 < $1 : score[$0] > score[$1] }, floor = max(0.38, score[best[0]] * near)
        var out: [Int] = []
        for o in best.prefix(limit * 6) where score[o] >= floor && out.count < limit {
            let i = r.lowerBound + o
            if !out.contains(where: { same($0, i) }) { out.append(i) }        // نفس الحديث يتكرر بأكثر من باب
        }
        return out
    }
    private func same(_ a: Int, _ b: Int) -> Bool {
        var s: Float = 0, x: Float = 0, y: Float = 0
        for j in 0..<dim { let p = Float(docs[a * dim + j]), q = Float(docs[b * dim + j]); s += p * q; x += p * p; y += q * q }
        return s > 0.965 * (x * y).squareRoot()
    }
    /// أقرب الأذكار لكلامه، وما نجيب من الباب الواحد أكثر من اثنين
    func athkar(_ q: String, limit: Int = 8) -> [Place] {
        guard places.count == items else { return [] }
        var n: [String: Int] = [:]
        return Array(rank(q, 0..<items, limit: 24).map { places[$0] }.filter { n[$0.cat, default: 0] += 1; return n[$0.cat]! <= 2 }.prefix(limit))
    }
    func hadith(_ q: String, except: Set<Int> = [], limit: Int = 20) -> [Hadith.Ref] {
        let h = Hadith.shared.all; guard h.count == count - items else { return [] }
        return rank(q, items..<count, limit: limit + 4, near: 0.54).map { h[$0 - items] }.filter { !except.contains($0.at) }.prefix(limit).map { $0 }
    }
}
