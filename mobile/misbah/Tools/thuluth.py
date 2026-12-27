#!/usr/bin/env python3
"""يخط أسماء الأيام والأشهر الهجرية ويكتبها Swift: Shared/ThuluthArt.swift"""
import io, math, sys
from pathlib import Path
import numpy as np, uharfbuzz as hb
from PIL import Image, ImageDraw
from scipy.ndimage import binary_dilation, distance_transform_edt as edt
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.ttLib import TTFont

f = TTFont(sys.argv[1]); f.flavor = None; b = io.BytesIO(); f.save(b); face = hb.Face(b.getvalue())
glyphs, order = f.getGlyphSet(), f.getGlyphOrder()
F, D, K, S, O = "\u064e", "\u064f", "\u0650", "\u0651", "\u0652"      # فتحة، ضمة، كسرة، شدة، سكون
DAYS = ["الأحَد", "الإثنَين", "الثُلاثَاء", "الأربعَاء", "الخَمِيس", "الجُمعَة", "السَبْت"]
MONTHS = ["مُحَرَّم", "صَفَر", "رَبيع الأوَّل", "رَبيع الآخِر", "جُمادَى الأولى", "جُمادَى الآخِرة", "رَجَب", "شَعبَان", "رَمَضَان", "شَوَّال", "ذو القَعدة", "ذو الحِجَّة"]
CM = f.getBestCmap(); FANCY = False
Q = 0.25                                                                  # دقة الفحص: ربع بكسل لكل وحدة

def contours(name):
    pen = DecomposingRecordingPen(glyphs); glyphs[name].draw(pen); out, cur = [], []; e = EM
    for op, a in pen.value:
        a = [q and (q[0] * e, q[1] * e) for q in a]
        if op == "moveTo": cur = [("M", a)]
        elif op == "lineTo": cur.append(("L", a))
        elif op == "curveTo": cur.append(("C", a))
        elif op == "qCurveTo":
            if a[-1] is None: a = a[:-1]; s = tuple((u + v) / 2 for u, v in zip(a[-1], a[0])); cur, a = [("M", [s])], a + [s]
            for k in range(len(a) - 1): cur.append(("Q", [a[k], a[k + 1] if k == len(a) - 2 else tuple((u + v) / 2 for u, v in zip(a[k], a[k + 1]))]))
        elif op in ("closePath", "endPath"): out.append(cur)
    return out
EM = 1.0
def move(c, s=1.0, r=0.0, x=0.0, y=0.0):
    ca, sa = math.cos(r) * s, math.sin(r) * s
    return [[(o, [(p[0] * ca - p[1] * sa + x, p[0] * sa + p[1] * ca + y) for p in a]) for o, a in k] for k in c]
def flat(k):
    pts, at = [], None
    for o, a in k:
        if o in "ML": pts.append(a[0])
        else:
            for i in range(1, 11):
                t = i / 10; u = 1 - t
                pts.append(tuple(u * u * at[j] + 2 * u * t * a[0][j] + t * t * a[1][j] for j in (0, 1)) if o == "Q" else tuple(u ** 3 * at[j] + 3 * u * u * t * a[0][j] + 3 * u * t * t * a[1][j] + t ** 3 * a[2][j] for j in (0, 1)))
        at = a[-1]
    return pts
def box(c): p = [q for k in c for q in flat(k)]; return min(q[0] for q in p), min(q[1] for q in p), max(q[0] for q in p), max(q[1] for q in p)
_b = box(contours(CM[0x627])); EM = 720 / (_b[3] - _b[1])                  # كل خط بنفس طول الألف
def centred(c): x0, y0, x1, y1 = box(c); return move(c, 1, 0, -(x0 + x1) / 2, -(y0 + y1) / 2)
def sized(ch, h=None, w=None, r=0.0):
    c = move(contours(CM[ord(ch)]), 1, 0 if FANCY else r); x0, y0, x1, y1 = box(c); return centred(move(c, h / (y1 - y0) if h else w / (x1 - x0)))

MARK = {F: sized(F, w=205, r=0.16), K: sized(K, w=190, r=0.12), D: sized(D, h=112), S: sized(S, h=74), O: sized(O, h=74)}
HA, SEVEN, NAIL = sized("ح", h=138), sized("٧", h=122), sized("،", h=124)
ORDER = [SEVEN, NAIL, HA, SEVEN, NAIL, SEVEN, NAIL, HA, SEVEN, NAIL]

class Grid:
    def __init__(s, bx, pad=420):
        s.x0, s.y1 = bx[0] - pad, bx[3] + pad; s.w, s.h = int((bx[2] - bx[0] + 2 * pad) * Q), int((bx[3] - bx[1] + 2 * pad) * Q)
    def draw(s, c, at=(0, 0)):
        o = np.zeros((s.h, s.w), bool)
        for k in c:                                                       # الفراغ داخل الحرف يبقى فراغ
            im = Image.new("1", (s.w, s.h)); ImageDraw.Draw(im).polygon([((x + at[0] - s.x0) * Q, (s.y1 - y - at[1]) * Q) for x, y in flat(k)], fill=1); o ^= np.array(im)
        return o
    def px(s, x, y): return int((x - s.x0) * Q), int((s.y1 - y) * Q)

def word(text):
    bare = "".join(c for c in text if c not in MARK); marks = []; n = 0
    for c in text:
        if c in MARK: marks.append((n - 1, c))
        else: n += 1
    buf = hb.Buffer(); buf.add_str(bare); buf.guess_segment_properties(); hb.shape(hb.Font(face), buf, {})
    art, spans, x, last = [], {}, 0.0, ""
    for i, p in zip(buf.glyph_infos, buf.glyph_positions):
        if FANCY and x and order[i.codepoint] in (CM[0x627], CM.get(0xFE8D)) and last not in (CM.get(0xFEF5), CM.get(0xFEFB)): x -= 62      # الألف ألصق باللام، مثل خط اليد
        last = order[i.codepoint]; c = move(contours(last), 1, 0, x + p.x_offset * EM, p.y_offset * EM); art += c
        if c: bx = box(c); spans[i.cluster] = (bx[0], bx[2])
        x += p.x_advance * EM - (0 if order[i.codepoint] != CM[32] else -45 if FANCY else 95)
    g = Grid(box(art)); ink = g.draw(art); near = lambda m, d: binary_dilation(m, iterations=max(1, int(d * Q)))
    starts = sorted(spans)
    for k, m in sorted(marks, key=lambda q: (q[0], q[1] != S)):              # الشدة أول، والحركة فوقها
        s = max(c for c in starts if c <= k); after = [c for c in starts if c > s]; size = (after[0] if after else len(bare)) - s
        a, b_ = spans[s]; cx = b_ - (b_ - a) * ((k - s) + 0.5) / size       # بالحرف المركّب (لخـ، لا): مكان الحرف نفسه داخله
        cs = MARK[m]; stacked = any(k2 == k and m2 == S for k2, m2 in marks) and m != S
        up = m != K; best = None
        for dx in range(-90, 100, 15):                                    # أقرب مكان للحرف بدون ما يلمس شي
            col = near(g.draw(cs, (cx + dx, 0)), 17); yy = range(80, 1200, 12) if up else range(60, -700, -12)
            r0 = np.argwhere(col); 
            for y in yy:
                q = r0 - [int(y * Q), 0]
                if q[:, 0].min() < 0 or q[:, 0].max() >= g.h: break
                over = ink[:, max(0, q[:, 1].min()):q[:, 1].max() + 1]; mid = int(q[:, 0].mean())
                seat = ink[:, g.px(cx, 0)[0]]; rows = np.flatnonzero(seat)
                if len(rows) and (mid > rows.min() if up else mid < rows.max()): continue
                if not ink[q[:, 0], q[:, 1]].any():
                    cost = abs(y) + abs(dx) * 1.6
                    if best is None or cost < best[0]: best = (cost, dx, y)
                    break
        c = move(cs, 1, 0, cx + best[1], best[2]); art += c; ink |= g.draw(c)
    # الزخارف: كل مرة أفضى مكان داخل حدود الكلمة
    bx = box(art); X0, Y0 = g.px(bx[0] + 25, bx[3] + 6); X1, Y1 = g.px(bx[2] - 25, bx[1] - 6)
    free = np.zeros_like(ink); free[Y0:Y1, X0:X1] = True; put = np.zeros_like(ink); most = round((bx[2] - bx[0]) / 165)
    hull = edt(~ink) < 135 * Q
    for o in range(0 if FANCY else min(most, 11)):
        c = ORDER[o % len(ORDER)]; m = near(g.draw(c, (g.x0 + g.w / Q / 2, g.y1 - g.h / Q / 2)), 20); r = np.argwhere(m) - [g.h // 2, g.w // 2]; r = r[::3]
        dist = edt(~(ink | put)) - 0.35 * np.clip(120 * Q - edt(~put), 0, None) if put.any() else edt(~ink)
        dist[~(free & hull)] = -1; done = False
        for flatk in np.argsort(-dist, axis=None)[:: 7][:900]:
            y, x_ = np.unravel_index(flatk, dist.shape)
            if dist[y, x_] < 10 * Q: break
            q = r + [y, x_]
            if q.min() < 0 or q[:, 0].max() >= g.h or q[:, 1].max() >= g.w: continue
            if q[:, 0].min() < Y0 - 8 or q[:, 0].max() > Y1 + 8 or q[:, 1].min() < X0 - 8 or q[:, 1].max() > X1 + 8: continue
            if not (ink | put)[q[:, 0], q[:, 1]].any():
                c = move(c, 1, 0, g.x0 + x_ / Q, g.y1 - y / Q); art += c; put |= g.draw(c); done = True; break
        if not done: continue
    x0, y0, x1, y1 = box(art); art = move(art, 1, 0, -x0, -y1)
    num = lambda v: f"{round(v):d}"
    d = " ".join(" ".join([o + " " + " ".join(f"{num(p[0])} {num(-p[1])}" for p in a) for o, a in k] + ["Z"]) for k in art)
    return round(x1 - x0), round(y1 - y0), d

days, months = [word(t) for t in DAYS], [word(t) for t in MONTHS]
rows = lambda l: ",\n".join(f'        ({w}, {h}, "{d}")' for w, h, d in l)
Path(__file__).resolve().parents[1].joinpath("Shared/ThuluthArt.swift").write_text(f"""import SwiftUI

/// مولّد من Tools/thuluth.py، لا تعدّله بيدك: أسماء الأيام والأشهر الهجرية مخطوطة بالثلث (العرض، الارتفاع، الرسم)
enum ThuluthArt {{
    static let days: [(CGFloat, CGFloat, String)] = [
{rows(days)}
    ]
    static let months: [(CGFloat, CGFloat, String)] = [
{rows(months)}
    ]
}}

/// كلمة مخطوطة تملأ المكان المتاح وتتوسّطه. الحد يثقّل القلم شوي، عشان تنقرا وهي صغيرة
struct Thuluth: View {{
    let art: (CGFloat, CGFloat, String)
    static func day(_ i: Int) -> Thuluth {{ Thuluth(art: ThuluthArt.days[i]) }}
    static func month(_ i: Int) -> Thuluth {{ Thuluth(art: ThuluthArt.months[i]) }}
    var body: some View {{
        Canvas {{ c, s in
            let k = min(s.width / (art.0 + 8), s.height / (art.1 + 8)), p = ThuluthShape(art: art).path(in: CGRect(origin: .zero, size: s).insetBy(dx: 4 * k, dy: 4 * k))
            c.fill(p, with: .foreground); c.stroke(p, with: .foreground, style: StrokeStyle(lineWidth: max(0.3, 8 * k), miterLimit: 3))
        }}
        .environment(\\.layoutDirection, .leftToRight)
    }}
}}
private struct ThuluthShape: Shape {{
    let art: (CGFloat, CGFloat, String)
    func path(in r: CGRect) -> Path {{
        let k = min(r.width / art.0, r.height / art.1), ox = r.midX - art.0 * k / 2, oy = r.midY - art.1 * k / 2
        var p = Path(), n: [CGFloat] = [], op: Substring = ""
        func at(_ i: Int) -> CGPoint {{ CGPoint(x: ox + n[i] * k, y: oy + n[i + 1] * k) }}
        func end() {{
            switch op {{
            case "M": p.move(to: at(0))
            case "L": p.addLine(to: at(0))
            case "Q": p.addQuadCurve(to: at(2), control: at(0))
            case "C": p.addCurve(to: at(4), control1: at(0), control2: at(2))
            default: break
            }}
            n = []
        }}
        for t in art.2.split(separator: " ") {{
            if let v = Double(t) {{ n.append(CGFloat(v)) }} else {{ end(); op = t; if t == "Z" {{ p.closeSubpath() }} }}
        }}
        return p
    }}
}}
""")
if len(sys.argv) > 2:
    cell = lambda a, w, h, bw, bh: f'<div style="width:{w}px;height:{h}px;border-radius:9px;background:#1c1b19;display:flex;align-items:center;justify-content:center"><svg viewBox="0 0 {a[0]} {a[1]}" style="width:{bw}px;height:{bh}px;overflow:visible"><path fill="#fff" stroke="#fff" stroke-width="8" stroke-miterlimit="3" d="{a[2]}"/></svg></div>'
    Path(sys.argv[2]).write_text('<meta charset=utf8><body style="background:#3b3936;margin:8px;display:flex;flex-wrap:wrap;gap:8px;direction:rtl">' + "".join(cell(a, 160, 72, 140, 39) + cell(a, 72, 72, 58, 18) for a in days) + "".join(cell(a, 160, 72, 84, 28) for a in months) + "<div style='width:100%'></div>" + "".join(cell(a, 330, 170, 300, 130) for a in days + months))
print([(w, h, len(d)) for w, h, d in days + months])
