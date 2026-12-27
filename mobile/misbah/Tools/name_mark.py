#!/usr/bin/env python3
"""يرسم اسم التطبيق من خط ويكتبه Swift: Misbah/Views/NameArt.swift"""
import io, sys
from pathlib import Path
import uharfbuzz as hb
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.ttLib import TTFont

f = TTFont(sys.argv[1]); f.flavor = None; b = io.BytesIO(); f.save(b)
buf = hb.Buffer(); buf.add_str("نَظْم برو"); buf.guess_segment_properties(); hb.shape(hb.Font(hb.Face(b.getvalue())), buf, {})
glyphs, order = f.getGlyphSet(), f.getGlyphOrder()
assert f["head"].unitsPerEm == 1000
out, dots, x = {"word": [], "marks": [], "pro": []}, [], 0
for i, p in zip(buf.glyph_infos, buf.glyph_positions):
    name = order[i.codepoint]; pen = DecomposingRecordingPen(glyphs); glyphs[name].draw(pen)
    X = lambda q: round(q[0] + x + p.x_offset, 1); Y = lambda q: round(-(q[1] + p.y_offset), 1)
    ops, pts, shapes = [], [], []
    for op, a in pen.value:
        a = list(a)
        if op == "moveTo": ops, pts = [f"M {X(a[0]):g} {Y(a[0]):g}"], a
        elif op == "lineTo": ops.append(f"L {X(a[0]):g} {Y(a[0]):g}"); pts += a
        elif op == "curveTo": ops.append("C " + " ".join(f"{X(q):g} {Y(q):g}" for q in a)); pts += a
        elif op == "qCurveTo":
            if a[-1] is None:                # خط TrueType كله نقاط تحكم: ابدأ من منتصف أول وآخر نقطة
                a = a[:-1]; s = tuple((u + v) / 2 for u, v in zip(a[-1], a[0])); ops, a = [f"M {X(s):g} {Y(s):g}"], a + [s]
            for k in range(len(a) - 1):
                q = a[k]; e = a[k + 1] if k == len(a) - 2 else tuple((u + v) / 2 for u, v in zip(a[k], a[k + 1]))
                ops.append(f"Q {X(q):g} {Y(q):g} {X(e):g} {Y(e):g}")
            pts += a
        elif op == "closePath": shapes.append((ops + ["Z"], [X(q) for q in pts], [Y(q) for q in pts]))
    x += p.x_advance
    for o, xs, ys in shapes:
        w, h = max(xs) - min(xs), max(ys) - min(ys); mark = name in ("uni064E", "uni0652")
        if not mark and 100 < w < 160 and abs(w - h) < 6: dots.append(((max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2, i.cluster > 5)); R = w / 2
        else: out["marks" if mark else "pro" if i.cluster > 5 else "word"] += o
assert len(dots) == 3, dots
nums = lambda s: [float(t) for t in s.split() if t not in "MLCQZ"]
def box(*keys):
    n = nums(" ".join(" ".join(out[k]) for k in keys)); return min(n[::2]), min(n[1::2]), max(n[::2]), max(n[1::2])
rect = lambda r: f"CGRect(x: {r[0]:g}, y: {r[1]:g}, width: {r[2] - r[0]:g}, height: {r[3] - r[1]:g})"
body = "\n".join(f'    static let {k} = path("{" ".join(v)}")' for k, v in out.items())
gems = ", ".join(f"({a:g}, {c:g}, {str(pro).lower()})" for a, c, pro in dots)
Path(__file__).resolve().parents[1].joinpath("Misbah/Views/NameArt.swift").write_text(f"""import CoreGraphics

/// مولّد من Tools/name_mark.py، لا تعدّله بيدك. الوحدة 1000 = حجم الخط، والصفر على السطر
enum NameArt {{
{body}
    /// (x, y, تابع لكلمة برو)
    static let gems: [(CGFloat, CGFloat, Bool)] = [{gems}]
    static let gemRadius: CGFloat = {R * 1.36:.0f}   // أكبر من نقطة الخط شوي عشان يبان إنه حجر
    static let name = {rect(box("word", "marks"))}, full = {rect(box("word", "marks", "pro"))}

    private static func path(_ s: String) -> CGPath {{
        let p = CGMutablePath(); var n: [CGFloat] = [], op: Substring = ""
        func end() {{
            func q(_ i: Int) -> CGPoint {{ CGPoint(x: n[i], y: n[i + 1]) }}
            switch op {{
            case "M": p.move(to: q(0))
            case "L": p.addLine(to: q(0))
            case "Q": p.addQuadCurve(to: q(2), control: q(0))
            case "C": p.addCurve(to: q(4), control1: q(0), control2: q(2))
            case "Z": p.closeSubpath()
            default: break
            }}
            n = []
        }}
        for t in s.split(separator: " ") {{ if let v = Double(t) {{ n.append(v) }} else {{ end(); op = t }} }}
        end(); return p
    }}
}}
""", encoding="utf-8")
print(dots, box("word", "marks"), box("word", "marks", "pro"))
