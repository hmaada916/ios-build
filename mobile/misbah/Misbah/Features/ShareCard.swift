import SwiftUI

/// بطاقة صورة للمشاركة: ستة تصاميم، والنص كما هو
struct ShareCard: View {
    enum Content: Identifiable, Hashable {
        case ayah(Int), text(String, String, Bool), verse(DailyText)      // النص، المصدر، قرآن
        var id: Self { self }
        var text: String { switch self { case .ayah(let a): return Mushaf.shared.text(a).replacingOccurrences(of: "۞ ", with: ""); case .text(let t, _, _): return t; case .verse(let v): return v.t } }
        var source: String { switch self { case .ayah(let a): let p = Mushaf.shared.place(a); return "\(Mushaf.shared.surahs[p.surah - 1].n) · \(p.ayah)"; case .text(_, let s, _): return s; case .verse(let v): return v.s } }
        var quran: Bool { if case .text(_, _, let q) = self { return q }; return true }
    }
    enum Style: String, CaseIterable, Identifiable {
        case gem, strand, band, huge, page, night
        var id: String { rawValue }
        var name: String { [tr("حجر"), tr("خيط"), tr("إطار"), tr("غمرة"), tr("ورق"), tr("ليل")][Style.allCases.firstIndex(of: self)!] }
        var premium: Bool { self != .gem && self != .page }
    }
    let content: Content, style: Style, stone: Stone
    var story = false
    static let width: CGFloat = 360
    private var height: CGFloat { story ? 640 : 450 }
    private var paper: Bool { style == .page }
    private var ink: Color { paper ? Color(hex: 0x2A1F12) : .white }
    private var size: CGFloat {
        let n = content.text.unicodeScalars.filter { !(0x64B...0x65F ~= $0.value || 0x6D6...0x6ED ~= $0.value || $0.value == 0x670) }.count, k: CGFloat = story ? 1.18 : 1
        return (n < 40 ? 38 : n < 90 ? 30 : n < 160 ? 24.5 : n < 280 ? 19.5 : n < 480 ? 15.5 : 12) * k
    }

    var body: some View {
        ZStack {
            background
            VStack(spacing: 18) {
                if style == .gem { gem(story ? 150 : 104) }
                if style == .strand { strand }
                if style == .band || paper { band }
                Spacer(minLength: 0)
                Text(content.text).font(content.quran ? .mushaf(size) : .dhikr(size)).lineSpacing(size * (content.quran ? 0.52 : 0.36)).multilineTextAlignment(.center).foregroundStyle(ink).minimumScaleFactor(0.5)
                    .shadow(color: .black.opacity(style == .huge ? 0.7 : 0), radius: 6, y: 1)
                Text(content.source).font(.system(size: 13.5, weight: .medium)).foregroundStyle(paper ? Color(hex: 0x826E50) : stone.tint).multilineTextAlignment(.center)
                Spacer(minLength: 0)
                if style == .band || paper { band.scaleEffect(y: -1) }
                NameMark(size: 17, tint: paper ? Color(hex: 0x826E50) : stone.tint, ink: ink.opacity(0.72), glow: !paper)
            }
            .padding(.horizontal, 30).padding(.vertical, style == .band || paper ? 22 : 28)
        }
        .frame(width: Self.width, height: height).clipped().environment(\.layoutDirection, .rightToLeft).environment(\.colorScheme, paper ? .light : .dark)
    }
    @ViewBuilder private var background: some View {
        switch style {
        case .page: Color(hex: 0xF3E8D2)
        case .huge:
            ZStack { stone.night; if let i = GemGPU.shared.image(stone, lit: true, size: 420) { Image(uiImage: i).resizable().frame(width: 760, height: 760).offset(y: story ? 60 : 30) }; Color.black.opacity(0.34) }
        case .night:
            ZStack { LinearGradient(colors: [.ink, stone.night], startPoint: .top, endPoint: .bottom); ForEach(0..<46, id: \.self) { i in GemIcon(stone: stone, lit: i % 5 == 0, size: CGFloat(3 + (i * 7) % 9)).position(x: CGFloat((i * 97 + 31) % 360), y: CGFloat((i * i * 13 + i * 53) % Int(height))).opacity(0.7) } }
        default: ZStack { Color.ink; RadialGradient(colors: [stone.night, stone.night.opacity(0.4), .clear], center: UnitPoint(x: 0.5, y: 0.16), startRadius: 0, endRadius: 460) }
        }
    }
    private func gem(_ s: CGFloat) -> some View { ZStack { if let i = GemGPU.shared.image(stone, lit: true, size: 200) { Image(uiImage: i).resizable().frame(width: s * 1.5, height: s * 1.5) } }.frame(width: s, height: s) }
    private var strand: some View {
        ZStack {
            Capsule().fill(stone.tint.opacity(0.4)).frame(width: 420, height: 1.2)
            HStack(spacing: -2) { ForEach(0..<9, id: \.self) { i in let c = i == 4; GemIcon(stone: stone, lit: i <= 4, size: i <= 4 ? (c ? 100 : 60) : 42).frame(width: c ? 70 : 42, height: 76) } }
        }
        .frame(height: 76)
    }
    private var band: some View {
        Canvas { c, s in
            var t = paper ? MushafTheme.by("sukkari") : MushafTheme.by(stone.rawValue); if !paper, t.id == "night" { t = MushafTheme.by("moon") }
            c.withCGContext { Ornaments.shared.draw("band", in: CGRect(origin: .zero, size: s), t, $0) }
        }
        .frame(width: 326, height: 36)
    }
}

struct CardMaker: View {
    let content: ShareCard.Content
    var inside = false
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var nafis = Nafis.shared
    @Environment(\.dismiss) private var dismiss
    @State private var style = ShareCard.Style.gem
    @State private var stone = Stone.amber
    @State private var story = false
    @State private var step = 0
    @State private var out: Out?
    @State private var pay = false
    @State private var tilt = CGSize.zero
    private struct Out: Identifiable { let id = UUID(); let image: UIImage }
    private var shown: ShareCard.Content { inside && step != 0 ? (step % 2 == 0 ? .verse(Daily.shared.ayah(model.now, step: step)) : { let d = Daily.shared.dhikr(model.now, step: step); return .text(d.t, d.s, false) }()) : content }

    var body: some View {
        if inside { core } else {
            NavigationStack { core.navigationTitle(tr("بطاقة")).navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(tr("إغلاق")) } } }
        }
    }
    private var core: some View {
        VStack(spacing: 18) {
            GeometryReader { g in
                let h: CGFloat = story ? 640 : 450, k = min(g.size.width * 0.86 / ShareCard.width, g.size.height / h)
                ShareCard(content: shown, style: style, stone: stone, story: story)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous)).shadow(color: stone.tint.opacity(0.28), radius: 40)
                    .scaleEffect(k).frame(width: g.size.width, height: g.size.height)
                    .rotation3DEffect(.degrees(Double(tilt.width) / 9), axis: (0, 1, 0), perspective: 0.5).rotation3DEffect(.degrees(Double(-tilt.height) / 12), axis: (1, 0, 0), perspective: 0.5)
                    .gesture(DragGesture().onChanged { v in withAnimation(.interactiveSpring()) { tilt = CGSize(width: max(-130, min(130, v.translation.width)), height: max(-130, min(130, v.translation.height))) } }.onEnded { _ in withAnimation(.spring(response: 0.55, dampingFraction: 0.55)) { tilt = .zero } })
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(ShareCard.Style.allCases) { s in
                        Button { withAnimation(.easeInOut(duration: 0.2)) { style = s } } label: {
                            HStack(spacing: 5) { if s.premium && !nafis.active { Image(systemName: "lock.fill").font(.caption2) }; Text(s.name).font(.subheadline.weight(.semibold)) }
                                .foregroundStyle(style == s ? .black : .white).padding(.horizontal, 15).padding(.vertical, 9).background(style == s ? AnyShapeStyle(stone.tint) : AnyShapeStyle(.white.opacity(0.09)), in: Capsule())
                        }
                        .buttonStyle(Press()).accessibilityAddTraits(style == s ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 20)
            }
            .frame(height: 40)
            HStack(spacing: 0) {
                ForEach(Stone.allCases) { s in Button { withAnimation(.easeInOut(duration: 0.2)) { stone = s } } label: { GemIcon(stone: s, lit: s == stone, size: s == stone ? 52 : 34, says: s.name).frame(height: 44).frame(maxWidth: .infinity) }.buttonStyle(.plain).accessibilityLabel(s.name) }
                Button { withAnimation(.easeInOut(duration: 0.25)) { story.toggle() } } label: { Image(systemName: story ? "rectangle.portrait.fill" : "rectangle.portrait").font(.title2) }.frame(maxWidth: .infinity).accessibilityLabel(story ? tr("مقاس عادي") : tr("مقاس ستوري"))
                if inside { Button { withAnimation { step += 1 } } label: { Image(systemName: "shuffle").font(.title2) }.frame(maxWidth: .infinity).accessibilityLabel(tr("نص ثاني")) }
            }
            .padding(.horizontal, 16)
            Button { make() } label: { Label(tr("مشاركة الصورة"), systemImage: "square.and.arrow.up").font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity) }.mainButton().padding(.horizontal, 24).padding(.bottom, 12)
        }
        .padding(.top, 12)
        .tint(stone.tint).background(Backdrop(stone: stone, center: .center))
        .onAppear { stone = model.stone; if let s = ProcessInfo.processInfo.environment["MISBAH_CAT"].flatMap(ShareCard.Style.init(rawValue:)) { style = s } }
        .sheet(item: $out) { ShareItem($0.image).presentationDetents([.medium, .large]) }
        .sheet(isPresented: $pay) { NafisView().modifier(SheetLook(dark: true, tint: model.stone.tint)) }
    }
    @MainActor private func make() {
        if style.premium && !nafis.active { pay = true; return }
        let r = ImageRenderer(content: ShareCard(content: shown, style: style, stone: stone, story: story)); r.scale = 3
        if let i = r.uiImage { out = Out(image: i) }
    }
}
