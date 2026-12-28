import UIKit
import CoreText

/// كيف تنرسم الصفحة الحين
struct PageLook: Equatable {
    var theme = MushafTheme.all[0]
    var tint = UIColor.white
    var marks: [Int: UIColor] = [:]          // آية ← لون علامتها
    var hide = QuranStore.Hide.none
    var shown: Set<Int> = []                 // كلمات انكشفت بالحفظ
    var wrong: Set<Int> = []                 // كلمات انقرت غلط
    var soft: Set<Int> = []                  // كلمات عليها ملاحظة نطق
    static let red = UIColor(red: 1, green: 0.42, blue: 0.36, alpha: 1), gold = UIColor(red: 0.93, green: 0.62, blue: 0.12, alpha: 1)
    var focus: Range<Int>?                   // كلمات الدرس، واللي حولها خافت
    var bare = false                         // الأدوات ظاهرة: بدون الترويسة ورقم الصفحة
}

/// يرسم الصفحة بالضبط: كلمات بخط الطبعة وزخارفنا
final class PageCanvas: UIView {
    var layout: PageLayout? { didSet { setNeedsDisplay(); a11y = nil } }
    var look = PageLook() { didSet { if look != oldValue { setNeedsDisplay() } } }
    private var a11y: [Any]?

    override init(frame: CGRect) { super.init(frame: frame); isOpaque = false; backgroundColor = .clear; contentMode = .redraw; isUserInteractionEnabled = false }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext(), let l = layout else { return }
        Self.render(l, look, c, dirty: rect)
    }

    func hidden(_ t: PageLayout.Tok) -> Bool { Self.hidden(t, look) }
    static func hidden(_ t: PageLayout.Tok, _ k: PageLook) -> Bool {
        guard k.hide != .none, t.kind == .word, !k.shown.contains(t.ref) else { return false }
        return k.hide == .all || Mushaf.shared.ayahs[Mushaf.shared.ayah(ofWord: t.ref)] != t.ref
    }

    static func render(_ l: PageLayout, _ k: PageLook, _ c: CGContext, dirty: CGRect? = nil) {
        let t = k.theme, W = l.size.width, m = Mushaf.shared
        let font: CTFont? = l.glyphFont.flatMap { QuranFonts.shared.font($0, l.em) }
        let unit: CTFont? = l.glyphFont.flatMap { QuranFonts.shared.font($0, 1000) }
        if !k.bare { header(l, t) }
        for r in l.rows {
            if let d = dirty, r.y + l.pitch < d.minY || r.y - l.pitch > d.maxY { continue }
            switch r.kind {
            case .header(let s, let ch):
                let bw = W - l.margin * 1.2, bh = bw * 0.1111
                Ornaments.shared.draw("band", in: CGRect(x: (W - bw) / 2, y: r.y - bh / 2, width: bw, height: bh), t, c)
                if ch != 0, let f = QuranFonts.shared.font(0, 1000), let p = path(f, ch) { fit(p, at: CGPoint(x: W / 2, y: r.y), max: CGSize(width: bw * 0.31, height: bh * 0.62), t.ink, c) }
                else { center("سُورَةُ \(m.surahs[s - 1].d)", UIFont(name: QuranFonts.hafs, size: bh * 0.52) ?? .systemFont(ofSize: 20), t.ink, CGPoint(x: W / 2, y: r.y)) }
            case .basmala(let ch):
                if ch != 0, let f = QuranFonts.shared.font(1, l.em), let p = path(f, ch) {
                    let w = min(l.em * 9.9, W * 0.7); fit(p, at: CGPoint(x: W / 2, y: r.y), max: CGSize(width: w, height: 200), t.ink, c)
                } else { center(m.words[0..<4].joined(separator: " "), UIFont(name: QuranFonts.hafs, size: l.em * 0.95) ?? .systemFont(ofSize: 20), t.ink, CGPoint(x: W / 2, y: r.y)) }
            case .text:
                let base = r.y + l.baseline
                for tok in l.toks[r.toks] {
                    let dim = k.focus.map { f in tok.kind == .word ? !f.contains(tok.ref) : !(tok.kind == .end && f.contains(m.ayahs[tok.ref])) } ?? false
                    if dim { c.saveGState(); c.setAlpha(0.26) }; defer { if dim { c.restoreGState() } }
                    if hidden(tok, k) {
                        let f = CGRect(x: tok.x + 2, y: r.y - l.em * 0.16, width: max(6, tok.w - 5), height: l.em * 0.42)
                        c.addPath(CGPath(roundedRect: f, cornerWidth: min(f.width, f.height) / 2, cornerHeight: f.height / 2, transform: nil)); c.setFillColor(t.soft.cgColor); c.fillPath(); continue
                    }
                    let color = tok.kind == .quarter ? t.line : (tok.kind != .word ? t.ink : (k.wrong.contains(tok.ref) ? PageLook.red : (k.soft.contains(tok.ref) ? PageLook.gold : t.ink)))
                    if let line = tok.line {
                        c.saveGState(); c.translateBy(x: tok.x + l.em * 0.08, y: base); c.scaleBy(x: l.em / 100, y: -l.em / 100); c.textMatrix = .identity; c.textPosition = .zero
                        c.setFillColor((tok.kind == .end ? (k.marks[tok.ref] ?? t.line) : color).cgColor); CTLineDraw(line, c); c.restoreGState(); continue
                    }
                    if tok.kind == .end, let u = unit, let g = QuranFonts.shared.medal(u, tok.glyph, page: l.glyphFont ?? 0) { medal(g, x: tok.x, base: base, em: l.em, k.marks[tok.ref], t, c); continue }
                    guard let font else { continue }
                    c.saveGState(); c.translateBy(x: tok.x, y: base); c.scaleBy(x: 1, y: -1); c.textMatrix = .identity
                    c.setFillColor(color.cgColor); var g = tok.glyph, p = CGPoint.zero
                    CTFontDrawGlyphs(font, &g, &p, 1, c); c.restoreGState()
                }
            }
        }
    }

    private static func medal(_ g: QuranFonts.Medal, x: CGFloat, base: CGFloat, em: CGFloat, _ mark: UIColor?, _ t: MushafTheme, _ c: CGContext) {
        c.saveGState(); c.translateBy(x: x, y: base); c.scaleBy(x: em / 1000, y: -em / 1000)
        let b = g.box, line = mark ?? t.line
        c.setFillColor((mark?.withAlphaComponent(0.35) ?? t.plate).cgColor)
        for p in g.outline { c.addPath(p); c.fillPath() }
        c.setFillColor((mark == nil ? t.deep : mark!.withAlphaComponent(0.30)).cgColor)
        c.fillEllipse(in: CGRect(x: b.midX - b.width * 0.462, y: b.minY + b.height * (0.4607 - 0.355), width: b.width * 0.924, height: b.height * 0.71))
        c.setFillColor(line.cgColor)
        c.fillEllipse(in: CGRect(x: b.midX - b.width * 0.062, y: b.minY + b.height * 0.803 - b.width * 0.062, width: b.width * 0.124, height: b.width * 0.124))
        c.addPath(g.ring); c.fillPath()
        c.setFillColor(t.ink.cgColor); c.addPath(g.digits); c.fillPath()
        c.restoreGState()
    }
    private static func path(_ f: CTFont, _ ch: UniChar) -> CGPath? {
        var u = ch, g: CGGlyph = 0
        guard CTFontGetGlyphsForCharacters(f, &u, &g, 1) else { return nil }
        return CTFontCreatePathForGlyph(f, g, nil)
    }
    private static func fit(_ p: CGPath, at o: CGPoint, max s: CGSize, _ color: UIColor, _ c: CGContext) {
        let b = p.boundingBoxOfPath; let k = min(s.width / b.width, s.height / b.height)
        c.saveGState(); c.translateBy(x: o.x, y: o.y); c.scaleBy(x: k, y: -k); c.translateBy(x: -b.midX, y: -b.midY)
        c.addPath(p); c.setFillColor(color.cgColor); c.fillPath(); c.restoreGState()
    }
    private static func center(_ s: String, _ f: UIFont, _ color: UIColor, _ o: CGPoint) {
        let a = NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: color]), z = a.size()
        a.draw(at: CGPoint(x: o.x - z.width / 2, y: o.y - z.height / 2))
    }
    private static func header(_ l: PageLayout, _ t: MushafTheme) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        let m = Mushaf.shared, a = m.ayahs(onPage: l.page), W = l.size.width, k = W / 393
        let f = UIFont.systemFont(ofSize: 12.5 * k, weight: .medium), at: [NSAttributedString.Key: Any] = [.font: f, .foregroundColor: t.mut]
        // السورة اللي تبدأ بالصفحة أو المستمرة فيها
        let name = m.surahs[m.place(a.lowerBound).surah - 1].n as NSString, juz = tr("الجزء \(Mushaf.arabic(m.juz(ofAyah: a.lowerBound)))") as NSString
        let h = f.lineHeight / 2, jw = juz.size(withAttributes: at).width
        name.draw(at: CGPoint(x: 13 * k, y: l.headY - h), withAttributes: at)
        juz.draw(at: CGPoint(x: W - 13 * k - jw, y: l.headY - h), withAttributes: at)
        let pw = 53 * k, ph = pw * 56 / 148, px = l.margin + 1
        Ornaments.shared.draw("pill", in: CGRect(x: px, y: l.pillY - ph / 2, width: pw, height: ph), t, c)
        center(Mushaf.arabic(l.page), .systemFont(ofSize: 12.5 * k, weight: .semibold), t.ink, CGPoint(x: px + pw / 2, y: l.pillY))
    }

    /// صورة صفحة (للبطاقات والواجهة)
    static func image(page: Int, size: CGSize, look: PageLook, scale: CGFloat = 2, insets: UIEdgeInsets = .zero) -> UIImage {
        let l = PageLayout(page: page, size: size, insets: insets, flow: nil), f = UIGraphicsImageRendererFormat(); f.scale = scale; f.opaque = true
        return UIGraphicsImageRenderer(size: size, format: f).image { r in look.theme.bg.setFill(); r.fill(CGRect(origin: .zero, size: size)); render(l, look, r.cgContext) }
    }

    // MARK: لقارئ الشاشة: كل آية عنصر
    var onActivate: ((Int) -> Void)?
    final class AyahElement: UIAccessibilityElement { var go: (() -> Void)?; override func accessibilityActivate() -> Bool { go?(); return go != nil } }
    override var accessibilityElements: [Any]? {
        get {
            if let a11y { return a11y }
            guard let l = layout else { return nil }
            let m = Mushaf.shared
            let e: [Any] = m.ayahs(onPage: l.page).compactMap { a in
                let fs = l.frames(ayah: a); guard let f = fs.first else { return nil }
                let p = m.place(a), x = AyahElement(accessibilityContainer: self)
                x.accessibilityLabel = m.plain[m.words(ofAyah: a)].joined(separator: " ") + tr("، الآية \(p.ayah)")
                x.accessibilityIdentifier = "ayah-\(p.surah)-\(p.ayah)"; x.accessibilityTraits = .staticText
                x.accessibilityFrameInContainerSpace = f; x.go = { [weak self] in self?.onActivate?(a) }
                return x
            }
            a11y = e; return e
        }
        set { a11y = newValue }
    }
}
