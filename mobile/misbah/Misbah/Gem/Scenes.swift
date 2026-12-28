import SwiftUI

/// المسبحة: اسحب الخرزة (أو اضغط) تنزل وتنوّر. تُستخدم بشاشة التسبيح (طولية) وبقراءة الأذكار (عرضية)
@MainActor
final class StrandScene: GemScene {
    enum Layout { case vertical, horizontal }
    let layout: Layout
    var material = Stone.amber.material { didSet { wake() } }
    var total: Int?                       // nil = بلا نهاية
    private(set) var count = 0
    var group = 33                        // شاهد كل كم خرزة
    var onCount: ((Int) -> Void)?
    private var pos = Spring()
    private var sway = Spring(k: 60, c: 6)
    private var flash = Spring(k: 40, c: 11)
    private var dragging = false
    private var anchor: CGFloat = 0
    private var table: [CGFloat] = []
    private var tableFor = CGSize.zero

    init(_ l: Layout) { layout = l }

    func set(count c: Int, total t: Int?, animated: Bool = false) {
        count = c; total = t; pos.target = CGFloat(c); dragging = false
        if !animated { pos.x = CGFloat(c); pos.v = 0 }
        wake()
    }
    func resize(total t: Int?) { total = t; wake() }
    var finished: Bool { total.map { count >= $0 } ?? false }

    private func commit() { count += 1; pos.target = CGFloat(count); flash.x = 1; onCount?(count) }
    func tap() { guard !finished else { return }; commit(); if layout == .vertical { sway.v += CGFloat.random(in: -70...70) }; wake() }

    func drag(_ t: CGSize) {
        let main = layout == .vertical ? t.height : t.width, side = layout == .vertical ? t.width : t.height
        if !dragging { dragging = true; anchor = 0 }
        let unit = max(table.count > 1 ? table[1] : 100, 40)
        var p = (main - anchor) / unit
        while p > 0.5, !finished { commit(); anchor += unit; p -= 1 }
        if finished { p = max(-0.2, min(p, 0.5)) * 0.25 }
        pos.x = CGFloat(count) + max(-0.35 - 0.15 * (count > 0 ? 1 : 0), min(p, 0.5)); pos.v = 0
        sway.x = max(-60, min(60, side * 0.35)); sway.v = 0
        wake()
    }
    func release() { dragging = false; pos.target = CGFloat(count); wake() }

    override func step(_ dt: CGFloat) -> Bool {
        var m = flash.step(dt)
        if dragging { return true }
        m = pos.step(dt) || m
        return sway.step(dt) || m
    }

    // MARK: الشكل
    private func half(_ s: CGSize) -> CGFloat { (layout == .vertical ? s.height : s.width) / 2 }
    private func radius(_ d: CGFloat, _ s: CGSize) -> CGFloat {
        let big: CGFloat = layout == .vertical ? min(54, s.width * 0.135) : 31, small: CGFloat = layout == .vertical ? big * 0.56 : 15
        return big - pow(min(abs(d) / half(s), 1.2), layout == .vertical ? 1.5 : 0.8) * (big - small)
    }
    private func build(_ s: CGSize) {
        guard tableFor != s else { return }
        tableFor = s; table = [0]
        let gap: CGFloat = layout == .vertical ? 30 : 20
        while table.count < 40, table.last! < half(s) + 120 {
            let d = table.last!, r = radius(d, s); var n = d + r * 2
            for _ in 0..<4 { n = d + r + radius(n, s) + (table.count == 1 ? gap : -1) }
            table.append(n)
        }
    }
    private func dist(_ u: CGFloat) -> CGFloat {
        let a = abs(u), i = min(Int(a), table.count - 2), f = min(a - CGFloat(i), 1)
        return (table[i] + (table[i + 1] - table[i]) * f) * (u < 0 ? -1 : 1)
    }
    private func point(_ d: CGFloat, _ s: CGSize) -> CGPoint {
        if layout == .vertical {
            let c = s.width * 0.33
            let x = c + sin(d / 300 + 0.35) * s.width * 0.085
            return CGPoint(x: (Lang.en ? s.width - x : x) + sway.x * exp(-pow(d / 250, 2)), y: s.height * 0.47 + d)
        }
        let k = d / half(s)
        return CGPoint(x: s.width / 2 + d, y: s.height * 0.62 - k * k * 34 + sway.x * 0.3 * exp(-k * k * 5))
    }

    override func draw(_ c: inout GemCanvas, size s: CGSize) {
        build(s)
        let h = half(s) + 70
        var d = -h
        while d < h { c.cord(point(d, s), point(d + 13, s), width: layout == .vertical ? 2.4 : 1.6, material); d += 12 }
        let base = Int(pos.x.rounded(.down)), n = table.count - 2
        for k in (base - n)...(base + n + 1) {
            if k < 0 && total != nil { continue }
            if let t = total, k >= t { continue }
            let u = pos.x - CGFloat(k), dd = dist(u)
            guard abs(dd) < h else { continue }
            let p = point(dd, s), q = point(dd + 1, s), l = hypot(q.x - p.x, q.y - p.y)
            var r = radius(dd, s), stretch: CGFloat = 1
            var m = material
            let marker = group > 0 && k > 0 && k % group == 0 && total == nil
            if marker { r *= 0.8; stretch = 1.3; m = Self.marker }
            // تنوّر وهي تعبر
            var lit = max(0, min(1, (u - 0.15) / 0.7))
            if k == count - 1 { lit += flash.x * 0.5 }
            if k < 0 { lit = 0 }
            let fade = layout == .horizontal ? max(0, min(1, (h - 40 - abs(dd)) / 60)) : 1
            c.gem(p, r: r, m, lit: lit * (marker ? 0.6 : 0.9), spin: dd / max(r, 8) + CGFloat(k) * 1.3, seed: k + 3,
                  axis: CGPoint(x: (q.x - p.x) / l, y: (q.y - p.y) / l), stretch: stretch, alpha: fade, halo: layout == .vertical ? 0.5 : 0.38)
        }
    }
    static let marker = GemMaterial(deep: SIMD3(0.10, 0.06, 0.03), body: SIMD3(0.86, 0.62, 0.30), glow: SIMD3(1, 0.78, 0.46), pearl: 0.85, fleck: 0, cloud: 0.3)
}

/// يومك على خيط: خمس أحجار للصلوات، واللي مضى منوّر. اسحبه وشوف كل صلاة
@MainActor
final class DayScene: GemScene {
    private var sel = Spring(k: 130, c: 20)
    private var phase: CGFloat = 0
    var progress: CGFloat = 0             // 0 فجر ... 4 عشاء، وبينها الوقت الماضي
    var current = 0
    var calm = false                      // تقليل الحركة
    var onSelect: ((Int) -> Void)?
    private(set) var selected = 0
    private var dragStart: CGFloat?
    private var width: CGFloat = 390

    func select(_ i: Int, animated: Bool = true) {
        selected = i; sel.target = CGFloat(i)
        if !animated { sel.x = CGFloat(i); sel.v = 0 }
        wake()
    }
    private var stepX: CGFloat { width * 0.40 }
    func drag(_ dx: CGFloat) {
        if dragStart == nil { dragStart = sel.x }
        var v = dragStart! + dx * CGFloat(Lang.flow) / stepX
        if v < 0 { v *= 0.35 }; if v > 4 { v = 4 + (v - 4) * 0.35 }
        sel.x = v; sel.target = v; sel.v = 0
        report(Int(max(0, min(4, v.rounded())))); wake()
    }
    func release(_ predicted: CGFloat) {
        // سحبة واضحة توقف على أقرب صلاة، والنفضة السريعة القصيرة تنقلك وحدة بس
        let start = dragStart ?? sel.x, moved = sel.x - start, flick = predicted * CGFloat(Lang.flow) / stepX
        var v = sel.x.rounded()
        if abs(moved) < 0.5, abs(flick) > 0.5 { v = start.rounded() + (flick > 0 ? 1 : -1) }
        v = max(0, min(4, v))
        dragStart = nil; report(Int(v)); sel.target = v; wake()
    }
    /// ضغطة: يمين = السابقة، يسار = اللي بعدها. وبالإنجليزي العكس
    func tap(_ p: CGFloat) {
        let x = Lang.en ? width - p : p
        let i = x > width * 0.68 ? selected - 1 : (x < width * 0.32 ? selected + 1 : selected)
        let v = max(0, min(4, i)); report(v); sel.target = CGFloat(v); wake()
    }
    private func report(_ i: Int) { if i != selected { selected = i; onSelect?(i) } }

    override func step(_ dt: CGFloat) -> Bool {
        phase += dt
        let m = sel.step(dt) || dragStart != nil
        view?.preferredFramesPerSecond = m ? UIScreen.main.maximumFramesPerSecond : 30
        return m || !calm
    }
    private func place(_ rel: CGFloat, _ s: CGSize) -> CGPoint {
        CGPoint(x: s.width / 2 - rel * stepX * CGFloat(Lang.flow), y: s.height * 0.5 + 8 - pow(abs(rel), 1.7) * 34)
    }
    private func radius(_ rel: CGFloat, _ s: CGSize) -> CGFloat {
        let k = min(abs(rel), 1.4), b = min(74, s.width * 0.19); let e = k < 1 ? k * k * (3 - 2 * k) : 1
        return b - (b * 0.58) * e
    }
    override func draw(_ c: inout GemCanvas, size s: CGSize) {
        width = s.width
        let now = CGFloat(progress)
        var u: CGFloat = -1.6
        while u < 5.6 { c.cord(place(u - sel.x, s), place(u + 0.045 - sel.x, s), width: 1.7, Stone.amber.material, alpha: 0.9); u += 0.04 }
        // الخرز الصغير بين الأحجار
        for i in -1..<5 {
            let a = CGFloat(i) - sel.x, b = a + 1
            let ra = radius(a, s) / stepX, rb = radius(b, s) / stepX, room = 1 - ra - rb, n = 3
            for j in 0..<n {
                let t = ra + room * (CGFloat(j) + 0.5) / CGFloat(n), v = CGFloat(i) + (CGFloat(j) + 1) / CGFloat(n + 1)
                let r = min(room * stepX / CGFloat(n) * 0.47, 12)
                let st = Stone.allCases[max(0, min(4, i))]
                c.gem(place(a + t, s), r: r, st.material, lit: v <= now ? 0.7 : 0, spin: sel.x * 5, seed: i * 3 + j + 9, halo: 0.35)
            }
        }
        for i in 0..<5 {
            let rel = CGFloat(i) - sel.x; guard abs(rel) < 2.2 else { continue }
            let on: CGFloat = i == current ? 0.86 + (calm ? 0.1 : 0.14 * sin(phase * 1.5)) : (CGFloat(i) <= now ? 0.42 : 0.04)
            c.gem(place(rel, s), r: radius(rel, s), Stone.allCases[i].material, lit: on, spin: rel * 2.2 + 0.5, seed: Stone.allCases[i].seed, halo: 0.6, reach: 2.7)
        }
    }
}

/// حجر واحد كبير يتنفّس، والسحب يلفّه
@MainActor
final class SoloScene: GemScene {
    var material = Stone.amber.material { didSet { wake() } }
    var glow: CGFloat = 1 { didSet { lit.target = glow; wake() } }
    var seed = 4
    private var lit = Spring(target: 1, k: 14, c: 5)
    private var phase: CGFloat = 0, spin: CGFloat = 0, push: CGFloat = 0, last: CGFloat = 0
    func drag(_ dx: CGFloat) { spin += (dx - last) / 70; push = (dx - last) * 0.6; last = dx; wake() }
    func release() { last = 0; wake() }
    override func step(_ dt: CGFloat) -> Bool {
        phase += dt; spin += push * dt; push *= exp(-dt * 1.6); let m = lit.step(dt)
        return !UIAccessibility.isReduceMotionEnabled || m || abs(push) > 0.02
    }
    override func draw(_ c: inout GemCanvas, size s: CGSize) {
        c.gem(CGPoint(x: s.width / 2, y: s.height / 2), r: min(s.width, s.height) * 0.19, material, lit: lit.x * (0.95 + 0.1 * sin(phase * 1.4)), spin: phase * 0.25 + spin, seed: seed, halo: 0.8, reach: 2.6)
    }
}

/// خاتم أحجار بالفراغ: أجزاء الختمة، أشواط الطواف والسعي، وواجهة نَظْم برو. يلف بيدك ويكمل باندفاعه
@MainActor
final class RingScene: GemScene {
    let n: Int
    var filled = 0
    var levels: [CGFloat]? { didSet { wake() } }     // نور كل حجر لحاله، بدل اللي قبله
    var materials: [GemMaterial] { didSet { wake() } }
    var idle: CGFloat = 0                  // دوران هادي لحاله
    var tilt: CGFloat = 0.36
    private var turn = Spring(k: 46, c: 12), flash = Spring(k: 30, c: 9)
    private var anchor: CGFloat?, drift: CGFloat = 0, radius: CGFloat = 150

    init(_ n: Int, _ m: [GemMaterial]) { self.n = n; materials = m; super.init() }
    private var slot: CGFloat { 2 * .pi / CGFloat(n) }
    /// اللي دوره يجي قدّام
    func fill(_ k: Int, animated: Bool = true) {
        if k > filled { flash.x = 1 }
        filled = k; turn.target = CGFloat(k) * slot; if !animated { turn.x = turn.target; turn.v = 0; flash.x = 0 }; wake()
    }
    func drag(_ dx: CGFloat) { if anchor == nil { anchor = turn.x }; drift = 0; turn.x = anchor! - dx / radius; turn.target = turn.x; turn.v = 0; wake() }
    func release(_ extra: CGFloat, back: Bool) {
        anchor = nil
        if back { let home = CGFloat(filled) * slot, lap = ((turn.x - extra / radius - home) / (2 * .pi)).rounded(); turn.target = home + lap * 2 * .pi } else { drift = -extra / radius * 2.2 }
        wake()
    }
    override func step(_ dt: CGFloat) -> Bool {
        let f = flash.step(dt); if anchor != nil { return true }
        let quiet = UIAccessibility.isReduceMotionEnabled
        let extra = drift + (quiet ? 0 : idle)
        if abs(extra) > 0.002 { turn.x += extra * dt; turn.target = turn.x; drift *= exp(-dt * 1.7); return true }
        return turn.step(dt) || f
    }
    override func draw(_ c: inout GemCanvas, size s: CGSize) {
        let big = min(s.width * 0.115, 48)
        radius = min(s.width * 0.5 - big - 6, (s.height * 0.5 - big - 6) / max(tilt, 0.2))
        let o = CGPoint(x: s.width / 2, y: s.height / 2), base = min(radius * slot * 0.47, big)
        func at(_ a: CGFloat) -> CGPoint { CGPoint(x: o.x + cos(a) * radius, y: o.y + sin(a) * radius * tilt) }
        for i in 0..<96 { let a = CGFloat(i) / 96 * 2 * .pi, k = (sin(a) + 1) / 2; c.cord(at(a), at(a + 0.07), width: 1 + k, materials[0], alpha: 0.35 + 0.65 * k) }
        let all = (0..<n).map { i -> (Int, CGFloat) in (i, CGFloat(i) * slot - turn.x + .pi / 2) }.sorted { sin($0.1) < sin($1.1) }
        for (i, a) in all {
            let k = (sin(a) + 1) / 2, on = i < filled, part = levels.map { $0[i % $0.count] }
            var lit: CGFloat = part.map { $0 <= 0 ? 0 : 0.18 + (0.37 + 0.4 * k) * $0 } ?? (on ? 0.55 + 0.4 * k : 0); if levels == nil, i == filled - 1 { lit += flash.x * 0.6 }
            c.gem(at(a), r: base * (0.55 + 0.45 * k), materials[i % materials.count], lit: lit, spin: a * 1.6 + CGFloat(i), seed: i + 3, alpha: 0.45 + 0.55 * k, halo: 0.45)
        }
    }
}
