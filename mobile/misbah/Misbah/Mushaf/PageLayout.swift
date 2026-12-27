import UIKit
import CoreText

/// توزيع صفحة: كلمات بمكانها. إما نفس أسطر الطبعة، أو نص مكبّر يلتف
final class PageLayout {
    enum Kind { case word, end, quarter }
    struct Tok { let kind: Kind; let ref: Int; let glyph: CGGlyph; let line: CTLine?; var x: CGFloat; let w: CGFloat; var row: Int }
    struct Row { enum Kind { case text, header(Int, UniChar), basmala(UniChar) }; let kind: Kind; let y: CGFloat; var toks: Range<Int> }

    let page: Int, size: CGSize, em: CGFloat, pitch: CGFloat, margin: CGFloat
    let glyphFont: Int?          // nil = خط حفص
    private(set) var rows: [Row] = [], toks: [Tok] = []
    private(set) var headY: CGFloat = 0, pillY: CGFloat = 0, height: CGFloat = 0
    let flow: Bool

    private struct Raw { let kind: Kind, ref: Int, glyph: CGGlyph, line: CTLine?, w: CGFloat }
    private struct RawLine { let kind: Row.Kind; let toks: [Raw]; var width: CGFloat { toks.reduce(0) { $0 + $1.w } } }

    /// حجم الخط بصفحة الطبعة حسب عرض الشاشة
    static func fixedEm(_ page: Int, _ width: CGFloat) -> CGFloat { (width - 20 * width / 393) / 16.3 }

    init(page: Int, size: CGSize, insets: UIEdgeInsets, flow scale: CGFloat?) {
        self.page = page; self.size = size
        // بالنص المكبّر الهامش يكبر مع الحرف: شرطة الكاف تطلع عن مكانها
        let side = 10 * size.width / 393, big = (size.width - side * 2) / 16.3 * (scale ?? 1)
        margin = scale == nil ? side : max(side, big * 0.5)
        let raw: [RawLine]
        if QuranFonts.available, let r = Self.glyphLines(page) { raw = r; glyphFont = Mushaf.shared.glyphs[page - 1].font } else { raw = Self.hafsLines(page); glyphFont = nil }
        let cw = size.width - margin * 2, widths = raw.filter { !$0.toks.isEmpty }.map(\.width), widest = widths.max() ?? 16
        let median = widths.sorted()[max(0, widths.count / 2)]
        let top = insets.top + 38, bottom = insets.bottom + 35
        headY = insets.top + 15
        if scale != nil {
            // نص مكبّر: نفس الكلمات بالترتيب، تلتف على العرض
            flow = true
            let em = big; self.em = em; pitch = em * 2.08
            var y = top + pitch / 2, line: [Raw] = [], used: CGFloat = 0
            let limit = cw / em
            func flush(_ last: Bool) {
                guard !line.isEmpty else { return }
                add(line, y: y, justify: !last && used > limit * 0.72); y += pitch; line = []; used = 0
            }
            for l in raw {
                switch l.kind {
                case .text:
                    for t in l.toks { if used + t.w > limit, !line.isEmpty { flush(false) }; line.append(t); used += t.w }
                default: flush(true); rows.append(Row(kind: l.kind, y: y, toks: 0..<0)); y += pitch
                }
            }
            flush(true)
            pillY = y + 8; height = max(size.height, y + bottom + 26)
        } else {
            flow = false; height = size.height
            em = cw / max(widest, 15.9)
            let room = size.height - bottom - top, n = CGFloat(raw.count)
            pitch = min(room / 15, em * 2.3)
            var y = top + (room - pitch * n) / 2 + pitch / 2
            for l in raw {
                if case .text = l.kind { add(l.toks, y: y, justify: raw.count > 8 && l.width >= 0.93 * median) } else { rows.append(Row(kind: l.kind, y: y, toks: 0..<0)) }
                y += pitch
            }
            pillY = size.height - insets.bottom - 16
        }
    }

    private func add(_ line: [Raw], y: CGFloat, justify: Bool) {
        let cw = size.width - margin * 2, total = line.reduce(0) { $0 + $1.w } * em
        let gap = justify && line.count > 1 ? (cw - total) / CGFloat(line.count - 1) : 0
        var x = justify ? size.width - margin : size.width / 2 + total / 2
        let start = toks.count
        for t in line { x -= t.w * em; toks.append(Tok(kind: t.kind, ref: t.ref, glyph: t.glyph, line: t.line, x: x, w: t.w * em, row: rows.count)); x -= gap }
        rows.append(Row(kind: .text, y: y, toks: start..<toks.count))
    }
    var baseline: CGFloat { em * (glyphFont == nil ? 0.30 : 0.36) }

    // MARK: المصدر
    private static func glyphLines(_ p: Int) -> [RawLine]? {
        guard Mushaf.shared.glyphs.indices.contains(p - 1) else { return nil }
        let g = Mushaf.shared.glyphs[p - 1]
        guard let f = QuranFonts.shared.font(g.font, 100) else { return nil }
        let m = Mushaf.shared
        return g.lines.map { l in
            switch l.kind {
            case .header(let s): return RawLine(kind: .header(s, l.chars[0]), toks: [])
            case .basmala: return RawLine(kind: .basmala(l.chars[0]), toks: [])
            case .text:
                var gl = [CGGlyph](repeating: 0, count: l.chars.count), ad = [CGSize](repeating: .zero, count: l.chars.count)
                CTFontGetGlyphsForCharacters(f, l.chars, &gl, l.chars.count)
                CTFontGetAdvancesForGlyphs(f, .horizontal, gl, &ad, gl.count)
                var w = 0, prev = l.words.first.map { $0 - 1 } ?? 0
                let toks: [Raw] = l.chars.indices.map { i in
                    switch l.types[i] {
                    case 0x77: prev = l.words[w]; w += 1; return Raw(kind: .word, ref: prev, glyph: gl[i], line: nil, w: ad[i].width / 100)
                    case 0x65: return Raw(kind: .end, ref: m.ayah(ofWord: max(0, prev)), glyph: gl[i], line: nil, w: ad[i].width / 100)
                    default: return Raw(kind: .quarter, ref: m.ayah(ofWord: max(0, min(prev + 1, m.words.count - 1))), glyph: gl[i], line: nil, w: ad[i].width / 100)
                    }
                }
                return RawLine(kind: .text, toks: toks)
            }
        }
    }
    /// بديل بخط حفص (إذا خطوط الصفحات مو موجودة)
    private static func hafsLines(_ p: Int) -> [RawLine] {
        let m = Mushaf.shared, f = CTFontCreateWithName(QuranFonts.hafs as CFString, 100, nil)
        func line(_ s: String, _ k: CGFloat = 1) -> (CTLine, CGFloat) {
            let a = NSAttributedString(string: s, attributes: [.font: k == 1 ? f : CTFontCreateCopyWithAttributes(f, 100 * k, nil, nil), NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true])
            let l = CTLineCreateWithAttributedString(a); return (l, CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil)) / 100)
        }
        var li = 0
        for q in 0..<(p - 1) { li += m.kinds[q].filter { $0 == "t" }.count }
        var w = m.pages[p - 1], out: [RawLine] = []
        for k in m.kinds[p - 1] {
            if k != "t" {
                let s = m.place(m.ayah(ofWord: min(w, m.words.count - 1))).surah
                out.append(RawLine(kind: k == "h" ? .header(s, 0) : .basmala(0), toks: [])); continue
            }
            var toks: [Raw] = []
            for _ in 0..<m.lineWords[li] where w < m.words.count {
                let (l, wd) = line(m.words[w]); toks.append(Raw(kind: .word, ref: w, glyph: 0, line: l, w: wd + 0.16))
                let a = m.ayah(ofWord: w)
                if w + 1 == m.ayahs[a + 1] { let (e, ew) = line("\u{06DD}" + Mushaf.arabic(m.place(a).ayah)); toks.append(Raw(kind: .end, ref: a, glyph: 0, line: e, w: ew + 0.16)) }
                w += 1
            }
            li += 1; out.append(RawLine(kind: .text, toks: toks))
        }
        return out
    }

    // MARK: اللمس والتظليل
    func ayah(of t: Tok) -> Int { t.kind == .word ? Mushaf.shared.ayah(ofWord: t.ref) : t.ref }
    func hit(_ p: CGPoint) -> Tok? {
        guard let r = rows.first(where: { !$0.toks.isEmpty && abs($0.y - p.y) <= pitch / 2 }) else { return nil }
        return toks[r.toks].min { abs($0.x + $0.w / 2 - p.x) - $0.w / 2 < abs($1.x + $1.w / 2 - p.x) - $1.w / 2 }
    }
    func frame(_ t: Tok, pad: CGFloat = 2) -> CGRect { CGRect(x: t.x - pad, y: rows[t.row].y - min(pitch, em * 2.1) * 0.46, width: t.w + pad * 2, height: min(pitch, em * 2.1) * 0.92) }
    func frame(word w: Int) -> CGRect? { toks.first { $0.kind == .word && $0.ref == w }.map { frame($0) } }
    /// مستطيل لكل سطر تمر فيه الآية
    func frames(ayah a: Int) -> [CGRect] {
        var by: [Int: CGRect] = [:]
        for t in toks where t.kind != .quarter && ayah(of: t) == a { let f = frame(t, pad: 3); by[t.row] = by[t.row].map { $0.union(f) } ?? f }
        return by.sorted { $0.key < $1.key }.map(\.value)
    }
}
