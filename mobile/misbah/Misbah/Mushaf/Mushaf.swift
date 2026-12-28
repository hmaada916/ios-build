import UIKit
import CoreText

struct SurahInfo: Decodable {
    let n: String, d: String, e: String, m: Bool, f: Int, c: Int
    /// اسمها بلغة الواجهة
    var name: String { Lang.en ? e : n }
}

/// سطر بصفحة المصحف كما هو بالطبعة: كلمات (كل كلمة حرف واحد بخط الصفحة)، أو إطار سورة، أو بسملة
struct GlyphLine {
    enum Kind { case text, header(Int), basmala }
    var kind: Kind
    var chars: [UniChar]
    var types: [UInt8]      // w كلمة، e رقم آية، q علامة ربع
    var words: [Int]        // رقم كل كلمة بالمصحف كامل
}
struct GlyphPage { let font: Int; let lines: [GlyphLine] }

/// المصحف كامل على الجهاز: 77432 كلمة، 6236 آية، 604 صفحات.
/// الفهرس (الصفحات والسور) خفيف وينقرا فورًا، والنص وحروف الصفحات تنقرا أول ما تحتاجها شاشة
final class Mushaf: @unchecked Sendable {
    static let shared = Mushaf()
    static let pageCount = 604
    static let wordCount = 77432
    let pages: [Int], ayahs: [Int], juz: [Int], rub: [Int], sajda: Set<Int>
    let surahs: [SurahInfo]
    private let firsts: [Int]

    private struct Index: Decodable { let pages: [Int], ayahs: [Int], juz: [Int], rub: [Int], sajda: [Int]; let surahs: [SurahInfo] }
    private init() {
        guard let u = Bundle.main.url(forResource: "mushaf-index", withExtension: "json"), let d = try? Data(contentsOf: u), let f = try? JSONDecoder().decode(Index.self, from: d) else { fatalError("mushaf-index.json") }
        pages = f.pages; ayahs = f.ayahs + [Self.wordCount]; juz = f.juz; rub = f.rub; sajda = Set(f.sajda); surahs = f.surahs; firsts = f.surahs.map(\.f)
    }

    // MARK: النص
    private struct Text { var words: [String] = [], plain: [String] = [], kinds: [[Character]] = [], lineWords: [Int] = [] }
    /// static let: ينقرا مرة وحدة بس، ومن أي خيط
    private static let text: Text = {
        guard let u = Bundle.main.url(forResource: "mushaf-text", withExtension: "txt"), let d = try? Data(contentsOf: u) else { fatalError("mushaf-text.txt") }
        let p = d.split(separator: 0, omittingEmptySubsequences: false)
        func lines(_ x: Data) -> [String] { x.split(separator: 10, omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF8.self) } }
        return Text(words: lines(p[0]), plain: lines(p[1]), kinds: lines(p[2]).map(Array.init), lineWords: lines(p[3]).compactMap { Int($0) })
    }()
    private static let shapes = loadGlyphs()
    var words: [String] { Self.text.words }
    var plain: [String] { Self.text.plain }
    var kinds: [[Character]] { Self.text.kinds }
    var lineWords: [Int] { Self.text.lineWords }
    var glyphs: [GlyphPage] { Self.shapes }
    private static func loadGlyphs() -> [GlyphPage] {
        guard let u = Bundle.main.url(forResource: "qcf4", withExtension: "json"), let d = try? Data(contentsOf: u),
              let a = (try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]] else { return [] }
        return a.map { p in
            let base = p["b"] as? Int ?? 0
            let lines: [GlyphLine] = (p["l"] as? [Any] ?? []).map { x in
                if let s = x as? String {
                    let u = Array(s.utf16)
                    if s.first == "h" { return GlyphLine(kind: .header(Int(s.dropFirst(2)) ?? 1), chars: [u[1]], types: [], words: []) }
                    return GlyphLine(kind: .basmala, chars: [u[1]], types: [], words: [])
                }
                let t = x as? [String] ?? ["", "", ""]
                return GlyphLine(kind: .text, chars: Array(t[0].utf16), types: Array(t[1].utf8), words: t[2].split(separator: " ").map { (Int($0) ?? 0) + base })
            }
            return GlyphPage(font: p["f"] as? Int ?? 1, lines: lines)
        }
    }

    // MARK: التنقل بين الكلمة والآية والسورة والصفحة
    private static func last(_ a: [Int], notAfter v: Int) -> Int {
        var lo = 0, hi = a.count - 1
        while lo < hi { let m = (lo + hi + 1) / 2; if a[m] <= v { lo = m } else { hi = m - 1 } }
        return lo
    }
    func ayah(ofWord w: Int) -> Int { min(6235, Self.last(ayahs, notAfter: w)) }
    func page(ofWord w: Int) -> Int { Self.last(pages, notAfter: w) + 1 }
    func page(ofAyah a: Int) -> Int { page(ofWord: ayahs[a]) }
    /// رقم السورة (1 إلى 114) ورقم الآية فيها
    func place(_ a: Int) -> (surah: Int, ayah: Int) { let s = Self.last(firsts, notAfter: a); return (s + 1, a - firsts[s] + 1) }
    func index(_ s: Int, _ a: Int) -> Int { surahs[s - 1].f + a - 1 }
    func juz(ofAyah a: Int) -> Int { Self.last(juz, notAfter: a) + 1 }
    func words(ofAyah a: Int) -> Range<Int> { ayahs[a]..<ayahs[a + 1] }
    func ayahs(onPage p: Int) -> ClosedRange<Int> {
        let end = p < Self.pageCount ? pages[p] : Self.wordCount
        return ayah(ofWord: pages[p - 1])...ayah(ofWord: end - 1)
    }
    func firstPage(ofSurah s: Int) -> Int { page(ofAyah: surahs[s - 1].f) }
    func text(_ a: Int) -> String { words[words(ofAyah: a)].joined(separator: " ") }
    func title(_ s: Int) -> String { surahs[s - 1].name }
    /// اسم سورة أول آية بالصفحة
    func title(page p: Int) -> String { title(place(ayahs(onPage: p).lowerBound).surah) }
    func name(_ a: Int) -> String { let p = place(a); return tr("سورة \(title(p.surah))، الآية \(p.ayah)") }
    /// للنسخ والمشاركة: عربي دايمًا
    func quote(_ a: Int) -> String { let p = place(a); return "\(text(a)) ﴿\(Self.arabic(p.ayah))﴾\nسورة \(surahs[p.surah - 1].n)" }
    static func arabic(_ n: Int) -> String { String(String(n).map { c in Character(UnicodeScalar(0x660 + UInt32(c.wholeNumberValue ?? 0))!) }) }

    // MARK: البحث
    private static let ayahPlain: [String] = { let m = Mushaf.shared; return (0..<6236).map { Library.plain(m.plain[m.words(ofAyah: $0)].joined(separator: " ")) } }()
    /// بعد ما تطلع أول شاشة: نجهّز المصحف بهدوء عشان ينفتح على طول
    static func warm() { _ = text; _ = shapes; _ = QuranFonts.available; _ = ayahPlain }
    func search(_ q: String, limit: Int = 200) -> [Int] {
        let p = Library.plain(q.trimmingCharacters(in: .whitespacesAndNewlines))
        guard p.count > 1 else { return [] }
        var r: [Int] = []
        let all = Self.ayahPlain
        for i in all.indices where all[i].contains(p) { r.append(i); if r.count >= limit { break } }
        return r
    }
}

/// التفسير الميسر ومعاني الكلمات
final class Tafsir: @unchecked Sendable {
    static let shared = Tafsir()
    private struct File: Decodable { let t: [String]; let g: [[[String]]] }
    private let f: File?
    private init() { f = Bundle.main.url(forResource: "tafsir", withExtension: "json").flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(File.self, from: $0) } }
    func text(_ a: Int) -> String { f?.t[a] ?? "" }
    func meanings(_ a: Int) -> [(String, String)] { (f?.g[a] ?? []).compactMap { $0.count == 2 ? ($0[0], $0[1]) : nil } }
}

/// خطوط المصحف: خط لكل مجموعة صفحات. إذا الخط مو موجود يرجع nil والمصحف يستخدم خط حفص
final class QuranFonts: @unchecked Sendable {
    static let shared = QuranFonts()
    private let cache = NSCache<NSNumber, CTFontDescriptor>()
    private let lock = NSLock()
    private init() { cache.countLimit = 8 }

    /// 0 = خط أسماء السور
    func font(_ n: Int, _ size: CGFloat) -> CTFont? { descriptor(n).map { CTFontCreateWithFontDescriptor($0, size, nil) } }
    private func descriptor(_ n: Int) -> CTFontDescriptor? {
        lock.lock(); defer { lock.unlock() }
        if let d = cache.object(forKey: NSNumber(value: n)) { return d }
        let name = n == 0 ? "QCF4_QBSML" : String(format: "QCF4_Hafs_%02d_W", n)
        guard let u = Bundle.main.url(forResource: name, withExtension: "woff2") ?? Bundle.main.url(forResource: name, withExtension: "ttf"), let d = try? Data(contentsOf: u) else { return nil }
        guard let f = CTFontManagerCreateFontDescriptorFromData(d as CFData) else { NSLog("MISBAH font fail \(name)"); return nil }
        cache.setObject(f, forKey: NSNumber(value: n))
        return f
    }
    static let hafs = "KFGQPCHAFSUthmanicScript-Regula"
    static let available: Bool = {
        guard let f = shared.font(1, 20) else { return false }
        var c: [UniChar] = [0xF8D6], g: [CGGlyph] = [0]
        let ok = CTFontGetGlyphsForCharacters(f, &c, &g, 1)
        NSLog("MISBAH QCF4 \(ok) \(CTFontCopyPostScriptName(f))")
        return ok
    }()

    /// رقم الآية: دائرة وأرقام بحرف واحد، نفصلهم عشان كل واحد ياخذ لونه
    struct Medal { let ring: CGPath, outline: [CGPath], digits: CGPath, box: CGRect }
    private var medals: [String: Medal] = [:]
    func medal(_ f: CTFont, _ g: CGGlyph, page: Int) -> Medal? {
        let k = "\(page)-\(g)"
        lock.lock(); defer { lock.unlock() }
        if let m = medals[k] { return m }
        guard let p = CTFontCreatePathForGlyph(f, g, nil) else { return nil }
        let b = p.boundingBoxOfPath, ring = CGMutablePath(), dig = CGMutablePath(); var out: [CGPath] = []
        for s in p.pieces {
            let q = s.boundingBoxOfPath
            if abs((q.midY - b.minY) / b.height - 0.464) < 0.134 && q.width < 0.46 * b.width { dig.addPath(s) } else { ring.addPath(s); out.append(s) }
        }
        let m = Medal(ring: ring, outline: out, digits: dig, box: b)
        if medals.count > 900 { medals.removeAll() }
        medals[k] = m
        return m
    }
}

extension CGPath {
    /// يقسم المسار لأجزائه المقفلة
    var pieces: [CGPath] {
        var all: [CGPath] = [], cur = CGMutablePath()
        applyWithBlock { e in
            let p = e.pointee.points
            switch e.pointee.type {
            case .moveToPoint: if !cur.isEmpty { all.append(cur) }; cur = CGMutablePath(); cur.move(to: p[0])
            case .addLineToPoint: cur.addLine(to: p[0])
            case .addQuadCurveToPoint: cur.addQuadCurve(to: p[1], control: p[0])
            case .addCurveToPoint: cur.addCurve(to: p[2], control1: p[0], control2: p[1])
            case .closeSubpath: cur.closeSubpath()
            @unknown default: break
            }
        }
        if !cur.isEmpty { all.append(cur) }
        return all
    }
}

struct MushafTheme: Identifiable, Equatable {
    let id: String, ar: String
    var name: String { tr(data: ar) }
    let bg, ink, mut, plate, line, deep, soft: UIColor
    var dark = true, premium = false
    private static func h(_ v: Int) -> UIColor { UIColor(red: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }
    private init(_ id: String, _ n: String, _ c: [Int], dark: Bool = true, premium: Bool = false) {
        self.id = id; ar = n; bg = Self.h(c[0]); ink = Self.h(c[1]); mut = Self.h(c[2]); plate = Self.h(c[3]); line = Self.h(c[4]); deep = Self.h(c[5]); soft = Self.h(c[6]); self.dark = dark; self.premium = premium
    }
    static let all: [MushafTheme] = [
        .init("night", "ليل", [0x1C1C1E, 0xFFFFFF, 0x8A8A90, 0x2B2C31, 0x717580, 0x18181A, 0x3A3B41]),
        .init("black", "أسود", [0x000000, 0xF2F2F4, 0x7C7C84, 0x15161A, 0x666A76, 0x000000, 0x24262C]),
        .init("madinah", "المدينة", [0xFBF7EC, 0x17150F, 0x6C6A5C, 0xDDEBDD, 0x3F7F63, 0xF4F3E3, 0xBFDCC8], dark: false),
        .init("sukkari", "سكّري", [0xF3E8D2, 0x2A1F12, 0x826E50, 0xE7D5B0, 0x9A7437, 0xF0E3C6, 0xD9C08D], dark: false),
        .init("amber", "كهرمان", [0x160E07, 0xFFF4E2, 0xA98A63, 0x2D1C0C, 0xC98636, 0x120B05, 0x4A2D10], premium: true),
        .init("turquoise", "فيروز", [0x06171A, 0xEAFBF8, 0x6E9C9A, 0x0C2B2E, 0x3BA99B, 0x041214, 0x12464A], premium: true),
        .init("agate", "عقيق", [0x1A0808, 0xFFEFEA, 0xAA7C74, 0x331010, 0xC8543C, 0x150606, 0x541A16], premium: true),
        .init("lapis", "لازورد", [0x080B22, 0xEEF1FF, 0x7F88B8, 0x121A47, 0x6377DD, 0x060819, 0x1F2C70], premium: true),
        .init("moon", "حجر القمر", [0x0F1522, 0xF3F7FF, 0x8794AB, 0x1C263A, 0x8AA3C8, 0x0B101B, 0x2B3A56], premium: true),
    ]
    static func by(_ id: String) -> MushafTheme { all.first { $0.id == id } ?? all[0] }
    func role(_ c: Character?) -> UIColor? {
        switch c { case "p": return plate; case "s": return soft; case "d": return deep; case "l": return line; default: return nil }
    }
}

/// زخارف مرسومة بالمتجهات: إطار السورة وحبة رقم الصفحة
final class Ornaments: @unchecked Sendable {
    static let shared = Ornaments()
    struct Layer { let path: CGPath, fill: Character?, stroke: Character?, width: CGFloat }
    struct Piece { let size: CGSize, layers: [Layer] }
    private var pieces: [String: Piece] = [:]
    private init() {
        guard let u = Bundle.main.url(forResource: "ornaments", withExtension: "json"), let d = try? Data(contentsOf: u), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: [String: Any]] else { return }
        for (k, v) in o {
            let ls = (v["l"] as? [[String: Any]] ?? []).map { l in
                Layer(path: Self.parse(l["d"] as? String ?? ""), fill: (l["f"] as? String)?.first, stroke: (l["s"] as? String)?.first, width: CGFloat((l["w"] as? NSNumber)?.doubleValue ?? 0))
            }
            pieces[k] = Piece(size: CGSize(width: (v["w"] as? NSNumber)?.doubleValue ?? 1, height: (v["h"] as? NSNumber)?.doubleValue ?? 1), layers: ls)
        }
    }
    static func parse(_ s: String) -> CGPath {
        let p = CGMutablePath(); var cmd: Character = "M", n: [CGFloat] = [], num = ""
        func pt(_ i: Int) -> CGPoint { CGPoint(x: n[i], y: n[i + 1]) }
        func flushNumber() { if !num.isEmpty { n.append(CGFloat(Double(num) ?? 0)); num = "" } }
        func run() {
            flushNumber()
            switch cmd {
            case "M": if n.count >= 2 { p.move(to: pt(0)) }
            case "L": if n.count >= 2 { p.addLine(to: pt(0)) }
            case "C": if n.count >= 6 { p.addCurve(to: pt(4), control1: pt(0), control2: pt(2)) }
            case "Z": if !p.isEmpty { p.closeSubpath() }
            default: break
            }
            n.removeAll(keepingCapacity: true)
        }
        var first = true
        for c in s {
            if c == "M" || c == "L" || c == "C" || c == "Z" { if !first { run() }; first = false; cmd = c }
            else if c == " " { flushNumber() } else { num.append(c) }
        }
        run()
        return p
    }
    func draw(_ name: String, in r: CGRect, _ t: MushafTheme, _ c: CGContext) {
        guard let p = pieces[name] else { return }
        c.saveGState(); c.translateBy(x: r.minX, y: r.minY); c.scaleBy(x: r.width / p.size.width, y: r.height / p.size.height)
        c.setLineJoin(.round); c.setLineCap(.round)
        for l in p.layers {
            if let f = t.role(l.fill) { c.addPath(l.path); c.setFillColor(f.cgColor); c.fillPath() }
            if let s = t.role(l.stroke) { c.addPath(l.path); c.setStrokeColor(s.cgColor); c.setLineWidth(l.width); c.strokePath() }
        }
        c.restoreGState()
    }
}
