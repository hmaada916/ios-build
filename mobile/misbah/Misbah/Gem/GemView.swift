import SwiftUI
import MetalKit

struct GemInstance {
    var rect: SIMD4<Float>, axis: SIMD4<Float>, misc: SIMD4<Float>, deep: SIMD4<Float>, body: SIMD4<Float>, glow: SIMD4<Float>
}

/// يجمع عناصر المشهد بالترتيب: خيط، هالات، أحجار
struct GemCanvas {
    var cords: [GemInstance] = [], halos: [GemInstance] = [], gems: [GemInstance] = []

    mutating func cord(_ a: CGPoint, _ b: CGPoint, width: CGFloat, _ m: GemMaterial, alpha: CGFloat = 1) {
        let d = CGPoint(x: b.x - a.x, y: b.y - a.y), l = max(hypot(d.x, d.y), 0.01)
        cords.append(GemInstance(rect: SIMD4(Float((a.x + b.x) / 2), Float((a.y + b.y) / 2), Float(width), Float(l / 2 + 0.5)),
                                 axis: SIMD4(Float(d.x / l), Float(d.y / l), 0, 0), misc: SIMD4(Float(l * 1.3), 0, 0, 0),
                                 deep: SIMD4(0, 0, 0, Float(alpha)), body: SIMD4(0, 0, 0, 1), glow: SIMD4(m.glow, 0)))
    }
    mutating func gem(_ p: CGPoint, r: CGFloat, _ m: GemMaterial, lit: CGFloat = 0, spin: CGFloat = 0, seed: Int = 0,
                      axis: CGPoint = CGPoint(x: 1, y: 0), stretch: CGFloat = 1, alpha: CGFloat = 1, halo: CGFloat = 0.5, reach: CGFloat = 3) {
        guard r > 0.5 else { return }
        if lit > 0.02 && halo > 0 {
            halos.append(GemInstance(rect: SIMD4(Float(p.x), Float(p.y), Float(r), Float(r)), axis: SIMD4(1, 0, 0, 0), misc: SIMD4(Float(reach), 0, 0, 0),
                                     deep: .zero, body: .zero, glow: SIMD4(m.glow, Float(lit * halo * alpha))))
        }
        gems.append(GemInstance(rect: SIMD4(Float(p.x), Float(p.y), Float(r), Float(r * stretch)),
                                axis: SIMD4(Float(axis.x), Float(axis.y), Float(spin), Float(lit)),
                                misc: SIMD4(Float(abs(seed) % 97) * 0.37 + 0.2, m.pearl, m.fleck, m.cloud),
                                deep: SIMD4(m.deep, Float(alpha)), body: SIMD4(m.body, 2), glow: SIMD4(m.glow, 0)))
    }
    var all: [GemInstance] { cords + halos + gems }
}

/// مشهد أحجار: يحسب وضعه بكل إطار، ويوقف لما يهدأ (توفير بطارية)
@MainActor
class GemScene {
    weak var view: MTKView?
    /// يرجع true إذا لسى فيه حركة
    func step(_ dt: CGFloat) -> Bool { false }
    func draw(_ c: inout GemCanvas, size: CGSize) {}
    func wake() { view?.isPaused = false }
}

/// تجهيز المعالج الرسومي: ترجمة المظلّل أثقل شي بالفتح، فتبدأ بخيط جانبي من أول لحظة وما تنتظرها الشاشة إلا إذا سبقتها
struct GemKit: @unchecked Sendable {
    let device: MTLDevice?, queue: MTLCommandQueue?, pipeline: MTLRenderPipelineState?
    static let shared = GemKit()
    static func boot() { DispatchQueue.global(qos: .userInteractive).async { _ = shared } }

    private init() {
        let device = MTLCreateSystemDefaultDevice(); self.device = device
        queue = device?.makeCommandQueue()
        guard let device else { pipeline = nil; return }
        let lib: MTLLibrary
        do { lib = try device.makeLibrary(source: gemShaderSource, options: nil) }
        catch { NSLog("MISBAH shader: \(error)"); pipeline = nil; return }
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = lib.makeFunction(name: "gem_v"); d.fragmentFunction = lib.makeFunction(name: "gem_f")
        let a = d.colorAttachments[0]!
        a.pixelFormat = .bgra8Unorm; a.isBlendingEnabled = true
        a.sourceRGBBlendFactor = .one; a.sourceAlphaBlendFactor = .one
        a.destinationRGBBlendFactor = .oneMinusSourceAlpha; a.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        pipeline = try? device.makeRenderPipelineState(descriptor: d)
    }

    func encode(_ list: [GemInstance], size: CGSize, scale: CGFloat, pass: MTLRenderPassDescriptor, buffer: MTLCommandBuffer) {
        guard let device, let pipeline, let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        if !list.isEmpty, let b = device.makeBuffer(bytes: list, length: MemoryLayout<GemInstance>.stride * list.count, options: .storageModeShared) {
            var u = SIMD4<Float>(Float(size.width), Float(size.height), Float(scale), 0)
            e.setRenderPipelineState(pipeline)
            e.setVertexBuffer(b, offset: 0, index: 0); e.setFragmentBuffer(b, offset: 0, index: 0)
            e.setVertexBytes(&u, length: 16, index: 1); e.setFragmentBytes(&u, length: 16, index: 1)
            e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: list.count)
        }
        e.endEncoding()
    }

    fileprivate struct Key: Hashable { let stone: Stone, lit: Bool, size: Int }
    /// يرسم الأحجار صور ثابتة بأمر واحد. من أي خيط
    fileprivate func paint(_ keys: [Key]) -> [(Key, UIImage)] {
        guard let device, let queue, pipeline != nil, let cb = queue.makeCommandBuffer() else { return [] }
        var made: [(Key, MTLTexture, Int)] = [], out: [(Key, UIImage)] = []
        for k in keys {
            let size = CGFloat(k.size), side = k.lit ? size * 1.5 : size, px = Int(side * 3)
            let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: px, height: px, mipmapped: false)
            td.usage = [.renderTarget, .shaderRead]; td.storageMode = .shared
            guard let tex = device.makeTexture(descriptor: td) else { continue }
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = tex; pass.colorAttachments[0].loadAction = .clear; pass.colorAttachments[0].storeAction = .store
            pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            var c = GemCanvas(); let r = size * (k.lit ? 0.36 : 0.46)
            c.gem(CGPoint(x: side / 2, y: side / 2), r: r, k.stone.material, lit: k.lit ? 1 : 0, spin: 0.6, seed: k.stone.seed, halo: 0.5, reach: side / 2 / r)
            encode(c.all, size: CGSize(width: side, height: side), scale: 3, pass: pass, buffer: cb); made.append((k, tex, px))
        }
        cb.commit(); cb.waitUntilCompleted()
        let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        for (k, tex, px) in made {
            var bytes = [UInt8](repeating: 0, count: px * px * 4)
            tex.getBytes(&bytes, bytesPerRow: px * 4, from: MTLRegionMake2D(0, 0, px, px), mipmapLevel: 0)
            // الهالة مضافة بدون شفافية: نعطيها شفافية عشان تنحفظ صورة صحيحة
            if k.lit { bytes.withUnsafeMutableBufferPointer { b in for i in stride(from: 0, to: b.count, by: 4) { b[i + 3] = max(b[i + 3], b[i], b[i + 1], b[i + 2]) } } }
            guard let ctx = CGContext(data: &bytes, width: px, height: px, bitsPerComponent: 8, bytesPerRow: px * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info), let cg = ctx.makeImage() else { continue }
            out.append((k, UIImage(cgImage: cg, scale: 3, orientation: .up)))
        }
        return out
    }
}

@MainActor
final class GemGPU {
    static let shared = GemGPU()
    private let kit = GemKit.shared
    var device: MTLDevice? { kit.device }
    var queue: MTLCommandQueue? { kit.queue }
    /// الأجهزة القديمة ترسم بدقة أقل شوي عشان تبقى الحركة ناعمة
    lazy var maxScale: CGFloat = device?.supportsFamily(.apple7) == true ? 3 : 2
    func encode(_ list: [GemInstance], size: CGSize, scale: CGFloat, pass: MTLRenderPassDescriptor, buffer: MTLCommandBuffer) { kit.encode(list, size: size, scale: scale, pass: pass, buffer: buffer) }

    private var cache: [GemKit.Key: UIImage] = [:]
    /// مقاسات ثابتة نرسم عليها، والشاشة تصغّر منها. كذا كل مقاس ينرسم مرة وحدة بدل ما ننتظر المعالج مع كل حجر جديد
    private static let steps: [CGFloat] = [24, 36, 48, 64, 84, 112, 150, 200, 280, 420]
    private static func five(_ s: Int) -> [GemKit.Key] { Stone.allCases.flatMap { [.init(stone: $0, lit: true, size: s), .init(stone: $0, lit: false, size: s)] } }
    /// حجر واحد كصورة ثابتة (للقوائم)
    func image(_ stone: Stone, lit: Bool, size s: CGFloat) -> UIImage? {
        let size = Self.steps.first { $0 >= s } ?? 420, key = GemKit.Key(stone: stone, lit: lit, size: Int(size))
        if let i = cache[key] { return i }
        // المقاسات الصغيرة: الخمسة منوّرين ومطفيين بأمر واحد. والكبير واحد واحد، لأنه نادر وثقيل
        for (k, i) in kit.paint(size <= 84 ? Self.five(Int(size)).filter { cache[$0] == nil } : [key]) { cache[k] = i }
        return cache[key]
    }
    /// بعد أول شاشة: المقاسات الصغيرة كلها تنرسم بخيط جانبي، فأول فتح لأي قائمة ما ينتظر
    func warm() {
        let kit = kit
        for s in Self.steps where s <= 84 {
            let need = Self.five(Int(s)).filter { cache[$0] == nil }; guard !need.isEmpty else { continue }
            Task.detached(priority: .utility) { let made = kit.paint(need); await MainActor.run { for (k, i) in made where self.cache[k] == nil { self.cache[k] = i } } }
        }
    }
}

final class GemMTKView: MTKView {
    private var lastSize = CGSize.zero
    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != lastSize { lastSize = bounds.size; isPaused = false }
    }
    override func didMoveToWindow() { super.didMoveToWindow(); if window != nil { isPaused = false } }
}

struct GemView: UIViewRepresentable {
    let scene: GemScene

    func makeUIView(context: Context) -> MTKView {
        let v = GemMTKView(frame: .zero, device: GemGPU.shared.device)
        v.delegate = context.coordinator
        v.isOpaque = false; v.backgroundColor = .clear; v.layer.isOpaque = false
        v.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        v.colorPixelFormat = .bgra8Unorm
        v.preferredFramesPerSecond = RootView.shot == nil ? UIScreen.main.maximumFramesPerSecond : Int(ProcessInfo.processInfo.environment["MISBAH_FPS"] ?? "") ?? 12     // الاختبار على أجهزة بطيئة
        v.autoResizeDrawable = false
        v.isUserInteractionEnabled = false
        v.isAccessibilityElement = false
        scene.view = v
        return v
    }
    func updateUIView(_ v: MTKView, context: Context) { context.coordinator.scene = scene; scene.view = v; scene.wake() }
    func makeCoordinator() -> Coordinator { Coordinator(scene) }

    @MainActor final class Coordinator: NSObject, MTKViewDelegate {
        var scene: GemScene
        private var last = CACurrentMediaTime()
        init(_ s: GemScene) { scene = s }
        nonisolated func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
        nonisolated func draw(in view: MTKView) { MainActor.assumeIsolated { render(view) } }

        private func render(_ view: MTKView) {
            let size = view.bounds.size
            guard size.width > 1, size.height > 1 else { return }
            let scale = min(view.traitCollection.displayScale, GemGPU.shared.maxScale)
            let want = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
            if view.drawableSize != want { view.drawableSize = want }
            let now = CACurrentMediaTime(); let dt = min(now - last, RootView.shot == nil ? 1.0 / 30 : 0.09); last = now
            let moving = scene.step(CGFloat(dt))
            var c = GemCanvas(); scene.draw(&c, size: size)
            guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable, let cb = GemGPU.shared.queue?.makeCommandBuffer() else { return }
            GemGPU.shared.encode(c.all, size: size, scale: scale, pass: pass, buffer: cb)
            cb.present(drawable); cb.commit()
            if !moving { view.isPaused = true }
        }
    }
}

/// حجر صغير ثابت
struct GemIcon: View {
    let stone: Stone
    var lit = false
    var size: CGFloat = 34
    var says: String? = nil      // إذا الحجر هو الزر كله: اسمه لقارئ الشاشة
    var body: some View {
        Group {
            if let i = GemGPU.shared.image(stone, lit: lit, size: size) { Image(uiImage: i).resizable().interpolation(.high).frame(width: lit ? size * 1.5 : size, height: lit ? size * 1.5 : size) } else { Circle().fill(stone.tint).padding(4) }
        }
        .frame(width: size, height: size)
        .accessibilityElement().accessibilityLabel(says ?? "").accessibilityHidden(says == nil)
    }
}

/// نابض: يتحرك طبيعي ويوقف
struct Spring {
    var x: CGFloat = 0, v: CGFloat = 0, target: CGFloat = 0
    var k: CGFloat = 210, c: CGFloat = 24
    mutating func step(_ dt: CGFloat) -> Bool {
        let n = 4; let h = dt / CGFloat(n)
        for _ in 0..<n { v += (-(x - target) * k - v * c) * h; x += v * h }
        if abs(x - target) < 0.0008 && abs(v) < 0.004 { x = target; v = 0; return false }
        return true
    }
}
