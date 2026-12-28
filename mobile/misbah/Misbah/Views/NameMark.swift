import SwiftUI

/// اسم التطبيق مرسوم: حروفه، ونقاطها أحجار بلون الوقت. pro يضيف كلمة «برو» بلون الحجر
struct NameMark: View {
    var pro = false
    let size: CGFloat
    let tint: Color
    var ink = Color.white
    var glow = true
    var body: some View {
        let b = pro ? NameArt.full : NameArt.name, k = size / 1000, pad = size * 0.22, r = NameArt.gemRadius
        Canvas { c, _ in
            c.translateBy(x: pad - b.minX * k, y: pad - b.minY * k); c.scaleBy(x: k, y: k)
            func disc(_ x: CGFloat, _ y: CGFloat, _ s: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x - s, y: y - s, width: s * 2, height: s * 2)) }
            let gems = NameArt.gems.filter { pro || !$0.2 }
            // التوهّج ورا الحروف عشان تبقى بيضا صافية
            if glow { for (x, y, _) in gems { c.fill(disc(x, y, r * 2.6), with: .radialGradient(Gradient(colors: [tint.opacity(0.55), tint.opacity(0)]), center: CGPoint(x: x, y: y), startRadius: r * 0.5, endRadius: r * 2.6)) } }
            c.fill(Path(NameArt.word), with: .color(ink))
            c.fill(Path(NameArt.marks), with: .color(ink.opacity(0.55)))
            if pro { c.fill(Path(NameArt.pro), with: .color(tint)) }
            for (x, y, _) in gems {
                guard glow else { c.fill(disc(x, y, r * 0.8), with: .color(tint)); continue }
                c.fill(disc(x, y, r), with: .color(.black))
                c.fill(disc(x, y, r), with: .radialGradient(Gradient(stops: [.init(color: .white, location: 0), .init(color: tint, location: 0.42), .init(color: tint.opacity(0.6), location: 1)]), center: CGPoint(x: x, y: y + r * 0.3), startRadius: 0, endRadius: r * 1.35))
                c.fill(disc(x - r * 0.34, y - r * 0.44, r * 0.2), with: .color(.white.opacity(0.9)))
            }
        }
        .frame(width: b.width * k + pad * 2, height: b.height * k + pad * 2).padding(-pad)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement().accessibilityLabel(pro ? tr("نَظْم برو") : tr("نَظْم"))
    }

    /// للورق (PDF): بدون توهّج، والنقاط بلون ثاني. at: منتصف الاسم
    static func draw(_ g: CGContext, at p: CGPoint, size: CGFloat, ink: UIColor, dot: UIColor) {
        let b = NameArt.name, k = size / 1000, r = NameArt.gemRadius * 0.8
        g.saveGState(); defer { g.restoreGState() }
        g.translateBy(x: p.x - b.midX * k, y: p.y - b.midY * k); g.scaleBy(x: k, y: k)
        g.setFillColor(ink.cgColor); g.addPath(NameArt.word); g.addPath(NameArt.marks); g.fillPath()
        g.setFillColor(dot.cgColor); for (x, y, extra) in NameArt.gems where !extra { g.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
    }
}
