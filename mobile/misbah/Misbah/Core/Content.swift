import AVFoundation

struct Dhikr: Decodable, Hashable {
    let c: Int
    let t: String?
    let q: [String]?
    let note: String?
    let f: String?
    let s: String?
}

struct DhikrCategory: Decodable, Identifiable, Hashable {
    let id: String, g: String, ar: String
    let ref: [String]?
    let i: [Dhikr]
    /// الاسم بلغة الواجهة
    var n: String { tr(data: ar) }
    private enum CodingKeys: String, CodingKey { case id, g, ar = "n", ref, i }
    init(id: String, g: String, n: String, ref: [String]?, i: [Dhikr]) { self.id = id; self.g = g; ar = n; self.ref = ref; self.i = i }
}

struct DhikrGroup: Decodable, Identifiable {
    let id: String, ar: String
    var n: String { tr(data: ar) }
    private enum CodingKeys: String, CodingKey { case id, ar = "n" }
    init(id: String, n: String) { self.id = id; ar = n }
}

/// اسم من أسماء الله الحسنى ودليله
struct DivineName: Decodable, Identifiable { let n: String; let r: String?; let h: String?; let s: String?; var id: String { n } }

/// دليل: سنن الجمعة، رمضان، العمرة...
struct Guide: Decodable, Identifiable {
    struct Item: Decodable, Hashable { let t: String; let b: String?; let h: String?; let s: String?; let cat: String? }
    struct Part: Decodable, Hashable { let t: String; let i: [Item] }
    let id: String, n: String, sec: [Part]
}

/// محتوى التطبيق كله داخل الجهاز، ما يحتاج إنترنت
final class Library {
    static let shared = Library()
    let groups: [DhikrGroup]
    let categories: [DhikrCategory]
    let names: [DivineName]
    let guides: [Guide]
    let quotes: [String: Guide.Item]
    private let byId: [String: DhikrCategory]

    private struct File: Decodable { let groups: [DhikrGroup]; let cats: [DhikrCategory] }
    private struct Extra: Decodable { let cats: [DhikrCategory]; let names: [DivineName]; let guides: [Guide]; let quotes: [String: Guide.Item] }
    private static func load<T: Decodable>(_ name: String) -> T? {
        guard let u = Bundle.main.url(forResource: name, withExtension: "json"), let d = try? Data(contentsOf: u) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }
    private init() {
        let f: File? = Self.load("athkar")
        let e: Extra? = Self.load("extra")
        groups = [DhikrGroup(id: "dua", n: "أدعية مختارة"), DhikrGroup(id: "ruqyah", n: "الرقية الشرعية")] + (f?.groups ?? [])
        categories = (f?.cats ?? []) + (e?.cats ?? []); names = e?.names ?? []; guides = e?.guides ?? []; quotes = e?.quotes ?? [:]
        byId = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
    }
    func category(_ id: String) -> DhikrCategory? { byId[id] }

    static func plain(_ s: String) -> String {
        var o = ""
        for u in s.unicodeScalars {
            switch u.value {
            case 0x64B...0x65F, 0x670, 0x640, 0x6D6...0x6ED, 0x8D3...0x8FF: continue
            case 0x623, 0x625, 0x622, 0x671: o.append("ا")
            case 0x649: o.append("ي")
            case 0x629: o.append("ه")
            default: o.unicodeScalars.append(u)
            }
        }
        return o
    }
    private lazy var index: [(DhikrCategory, String)] = categories.map { c in (c, Self.plain(c.ar + " " + Self.english(c.ar) + " " + c.i.compactMap(\.t).joined(separator: " "))) }
    /// الاسم الإنجليزي للبحث، سواء الواجهة عربي أو إنجليزي
    private static func english(_ s: String) -> String { Lang.english.localizedString(forKey: s, value: "", table: "Data").lowercased() }
    func search(_ q: String) -> [DhikrCategory] {
        let p = Self.plain(q.trimmingCharacters(in: .whitespaces)).lowercased()
        guard !p.isEmpty else { return [] }
        let hits = index.filter { $0.1.contains(p) }.map(\.0)
        return hits.filter { Self.plain($0.n).lowercased().contains(p) } + hits.filter { !Self.plain($0.n).lowercased().contains(p) }
    }

    struct QuranPart { let title: String; let basmala: Bool; let verses: [(Int, String)] }
    static let basmala = "بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ"
    /// "112" سورة كاملة، أو "2:255-257" آيات، أو "2:201:4-14" كلمات من آية
    func quranPart(_ ref: String) -> QuranPart? {
        let m = Mushaf.shared, p = ref.split(separator: ":")
        guard let s = Int(p[0]), (1...114).contains(s) else { return nil }
        let su = m.surahs[s - 1], title = tr("سورة \(su.n)")
        if p.count == 1 { return QuranPart(title: title, basmala: s != 1 && s != 9, verses: (0..<su.c).map { ($0 + 1, m.text(su.f + $0)) }) }
        let r = p[p.count - 1].split(separator: "-").compactMap { Int($0) }
        guard r.count == 2, r[0] >= 1, r[0] <= r[1] else { return nil }
        if p.count == 3, let a = Int(p[1]), a <= su.c {
            let w = m.words(ofAyah: su.f + a - 1); guard r[1] <= w.count else { return nil }
            return QuranPart(title: title, basmala: false, verses: [(a, m.words[(w.lowerBound + r[0] - 1)..<(w.lowerBound + r[1])].joined(separator: " "))])
        }
        guard r[1] <= su.c else { return nil }
        return QuranPart(title: title, basmala: false, verses: (r[0]...r[1]).map { ($0, m.text(su.f + $0 - 1)) })
    }
    /// علامة الآية بخط حفص
    static func ayahMark(_ n: Int) -> String { "\u{06DD}" + Mushaf.arabic(n) }
    func copyText(_ d: Dhikr) -> String {
        if let t = d.t { return t }
        return (d.q ?? []).compactMap { quranPart($0) }.map { p in p.verses.map { "\($0.1) ﴿\(Mushaf.arabic($0.0))﴾" }.joined(separator: " ") }.joined(separator: "\n\n")
    }
    /// التلاوة تسمع حتى والجوال صامت، وأصوات الخرز تتبع وضع الجوال
    static func audio(_ reciting: Bool) {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(reciting ? .playback : .ambient, options: reciting ? [] : .mixWithOthers); try? s.setActive(true)
    }
}
