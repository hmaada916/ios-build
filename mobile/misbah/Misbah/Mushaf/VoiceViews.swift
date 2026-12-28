import SwiftUI

/// خرزة الصوت: ضغطة تبدأ، ومطوّلة تطلع الأوضاع تسحب عليها وتختار. وتنبض مع كل كلمة يسمعها المصحف منك
struct GemMic: View {
    let mode: Hifz.Mode, active: Bool, beat: Int, ink: Color
    var alarm = false                     // واقف عند غلط: الخرزة عقيق
    let tap: () -> Void
    var pick: ((Hifz.Mode) -> Void)?      // بدونه الخرزة لها وضع واحد
    @State private var open = RootView.shot == "modes"
    @State private var hover: Hifz.Mode?
    @State private var held = false
    @State private var kick = false
    private let slot: CGFloat = 86, size: CGFloat = 70

    var body: some View {
        ZStack {
            if active { Circle().fill(stone.tint.opacity(0.5)).blur(radius: 24).frame(width: size, height: size); RingPulse(tint: stone.tint).frame(width: size * 0.8, height: size * 0.8).id(beat) }
            GemIcon(stone: stone, lit: active || held, size: active || held ? size * 1.32 : size)
            Image(systemName: active ? "stop.fill" : mode.symbol).font(.system(size: 23, weight: .bold)).foregroundStyle(.white).shadow(color: .black.opacity(0.55), radius: 3, y: 1.5)
        }
        .frame(width: size, height: size)
        .scaleEffect(held ? 0.94 : (kick ? 1.06 : 1))
        .contentShape(Circle())
        .onTapGesture { if open { close() } else { UIImpactFeedbackGenerator(style: .medium).impactOccurred(); tap() } }
        .gesture(LongPressGesture(minimumDuration: 0.26).sequenced(before: DragGesture(minimumDistance: 0))
            .onChanged { v in
                guard pick != nil, case .second(true, let d) = v else { return }
                if !open { UIImpactFeedbackGenerator(style: .rigid).impactOccurred(); withAnimation(.spring(response: 0.36, dampingFraction: 0.72)) { open = true; held = true } }
                let h = d.flatMap { at($0.location) }
                if h != hover { hover = h; if h != nil { UISelectionFeedbackGenerator().selectionChanged() } }
            }
            .onEnded { _ in withAnimation(.spring(response: 0.3)) { held = false }; if let h = hover { choose(h) } })
        .accessibilityElement(children: .ignore).accessibilityLabel(active ? tr("أوقف \(mode.name)") : mode.name).accessibilityAddTraits(.isButton).accessibilityIdentifier("gem-mic")
        .accessibilityHint(pick == nil ? "" : tr("اضغط مطوّلًا لتغيير الوضع")).accessibilityAction { tap() }.accessibilityAction(named: tr("غيّر الوضع")) { if pick != nil { open.toggle() } }
        .overlay(alignment: .bottom) { if open { picker.offset(y: -size - 14).transition(.scale(scale: 0.3, anchor: .bottom).combined(with: .opacity)) } }
        .animation(.easeOut(duration: 0.12), value: kick)
        .onChange(of: beat) { _ in kick = true; DispatchQueue.main.asyncAfter(deadline: .now() + 0.13) { kick = false } }
    }
    private var stone: Stone { alarm ? .agate : mode.stone }
    private var picker: some View {
        HStack(spacing: 0) {
            ForEach(Hifz.Mode.allCases) { m in
                let on = (hover ?? mode) == m
                Button { choose(m) } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            GemIcon(stone: m.stone, lit: on, size: on ? 66 : 46)
                            Image(systemName: m.symbol).font(.system(size: 17, weight: .bold)).foregroundStyle(.white).shadow(color: .black.opacity(0.55), radius: 2, y: 1)
                        }
                        .frame(width: 54, height: 54)
                        Text(m.name).font(.footnote.weight(on ? .bold : .medium)).foregroundStyle(ink.opacity(on ? 1 : 0.7))
                    }
                    .frame(width: slot, height: 88).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(tr("وضع \(m.name)")).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .glassPanel(30).fixedSize()
    }
    /// مكان الأصبع من الخرزة: اليمين أول وضع
    private func at(_ p: CGPoint) -> Hifz.Mode? {
        guard p.y < -10 else { return nil }
        let all = Hifz.Mode.allCases, i = Int(((CGFloat(all.count) * slot / 2 - (p.x - size / 2)) / slot).rounded(.down))
        return all.indices.contains(i) ? all[i] : nil
    }
    private func choose(_ m: Hifz.Mode) { UIImpactFeedbackGenerator(style: .soft).impactOccurred(); pick?(m); close() }
    private func close() { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { open = false; hover = nil } }
}

/// وقفة عند الغلط: الكلمة الصح، ويرجع يقراها، أو يسمعها من الشيخ، أو يكمّل
struct HaltCard: View {
    let spot: Halt.Spot, ink: Color
    @ObservedObject private var listener = Listener.shared
    @State private var shake: CGFloat = 0
    var body: some View {
        let m = Mushaf.shared, a = m.ayah(ofWord: spot.word), r = m.words(ofAyah: a), gap = spot.hit.kind == .skipped
        let lo = max(r.lowerBound, spot.word - 2), hi = min(r.upperBound, spot.word + (gap ? 4 : 2))
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Circle().fill(Stone.agate.tint).frame(width: 9, height: 9).shadow(color: Stone.agate.tint, radius: 6)
                Text(spot.times > 1 ? tr("لسى، \(spot.hit.kind.title)") : spot.hit.kind.title).font(.headline)
                Spacer(minLength: 8)
                Text(m.name(a)).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            Text(wordsText(lo..<hi) { w in w == spot.word || (gap && w > spot.word) ? Color(uiColor: PageLook.red) : ink.opacity(0.5) }).font(.mushaf(30)).arabic().lineLimit(1).minimumScaleFactor(0.55).frame(maxWidth: .infinity)
            Text(tr("ارجع لها واقرأها صح، ونكمّل معك.")).font(.subheadline).foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Button { listener.say() } label: { Label(tr("اسمعها"), systemImage: listener.saying ? "waveform" : "play.fill") }.disabled(listener.saying)
                Button(tr("قريتها صح")) { listener.pass(right: true) }
                Button(tr("كمّل")) { listener.pass(right: false) }
            }
            .font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8).quietButton()
        }
        .foregroundStyle(ink).padding(.horizontal, 18).padding(.vertical, 15).glassPanel(28)
        .overlay { RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(LinearGradient(colors: [Stone.agate.tint.opacity(0.85), Stone.agate.tint.opacity(0.15)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2).allowsHitTesting(false) }
        .shadow(color: Stone.agate.tint.opacity(0.35), radius: 26, y: 6)
        .tint(Stone.agate.tint).modifier(Shake(x: shake))
        .onChange(of: listener.nudge) { _ in withAnimation(.linear(duration: 0.4)) { shake += 1 } }
        .accessibilityElement(children: .contain).accessibilityIdentifier("halt")
    }
    private struct Shake: GeometryEffect { var x: CGFloat; var animatableData: CGFloat { get { x } set { x = newValue } }; func effectValue(size: CGSize) -> ProjectionTransform { .init(CGAffineTransform(translationX: 7 * sin(x * .pi * 5) * (1 - abs(x - x.rounded(.down) - 0.5)), y: 0)) } }
}
/// توهّج بحواف الصفحة: عقيق عند الغلط، وفيروز لحظة ما يصححه
struct EdgeGlow: View {
    let tint: Color?
    var body: some View {
        ZStack { if let tint { Rectangle().strokeBorder(tint.opacity(0.6), lineWidth: 12).blur(radius: 18).transition(.opacity).id(tint) } }
            .animation(.easeOut(duration: 0.35), value: tint).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// موجة تطلع من الخرزة مع الكلمة
struct RingPulse: View {
    let tint: Color
    @State private var out = false
    var body: some View {
        Circle().strokeBorder(tint.opacity(out ? 0 : 0.75), lineWidth: 2.5).scaleEffect(out ? 2 : 0.9)
            .onAppear { withAnimation(.easeOut(duration: 0.9)) { out = true } }.accessibilityHidden(true)
    }
}

// MARK: بطاقات التعريف
struct CoachCards: View {
    let done: () -> Void
    @State private var i = 0
    @State private var pull: CGFloat = 0
    private let cards: [(Stone, String, String, String)] = [
        (.turquoise, "mic.fill", tr("خرزة الصوت"), tr("اضغطها يبدأ الوضع اللي عليها، واضغطها مطوّلًا تتنقل بين استمع وسمّع واختبر.")),
        (.lapis, "waveform", tr("سمّع"), tr("اقرأ والمصحف يتابعك كلمة كلمة. إذا غلطت يوقفك عندها وينبّهك، وإذا صححتها يكمّل معك.")),
        (.amber, "questionmark", tr("اختبر"), tr("يعطيك آية وتكمّل بعدها من حفظك، ويصحح لك بصوتك أو بنفسك.")),
        (.agate, "checklist", tr("أخطائي"), tr("كل كلمة غلطت فيها تنحفظ لك، ونرجّع لك الصفحات بالوقت اللي قربت تنساها فيه.")),
    ]
    var body: some View {
        let c = cards[i]
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                ZStack { GemIcon(stone: c.0, lit: true, size: 76); Image(systemName: c.1).font(.system(size: 21, weight: .bold)).foregroundStyle(.white).shadow(color: .black.opacity(0.5), radius: 2, y: 1) }.frame(width: 56, height: 56)
                Text(c.2).font(.title2.bold())
                Spacer()
                Text(verbatim: "\(i + 1)/\(cards.count)").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
            }
            Text(c.3).font(.body).lineSpacing(4).foregroundStyle(.white.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
            HStack {
                if i > 0 { Button(tr("السابق")) { go(-1) }.foregroundStyle(.secondary) } else { Button(tr("تخطي"), action: done).foregroundStyle(.secondary) }
                Spacer()
                Button { i == cards.count - 1 ? done() : go(1) } label: { Text(i == cards.count - 1 ? tr("ابدأ") : tr("التالي")).font(.headline).foregroundStyle(.black).padding(.horizontal, 10) }.mainButton()
            }
            .padding(.top, 2)
        }
        .padding(20).background(LinearGradient(colors: [c.0.night, Color.ink], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(LinearGradient(colors: [c.0.tint.opacity(0.7), .white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1) }
        .shadow(color: c.0.tint.opacity(0.28), radius: 34, y: 10)
        .tint(c.0.tint).environment(\.colorScheme, .dark)
        .id(i).transition(.opacity.combined(with: .scale(scale: 0.95)))
        .offset(x: pull).rotationEffect(.degrees(Double(pull) / 30))
        .gesture(DragGesture(minimumDistance: 12).onChanged { pull = $0.translation.width }
            .onEnded { v in
                let w = v.predictedEndTranslation.width
                if w > 110, i < cards.count - 1 { go(1) } else if w < -110, i > 0 { go(-1) }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.7)) { pull = 0 }
            })
    }
    private func go(_ d: Int) { UISelectionFeedbackGenerator().selectionChanged(); withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) { i += d } }
}

// MARK: الخلاصة
/// خمس أحجار تنوّر بقدر الإتقان، تلفّها بيدك
struct ScoreRing: View {
    let score: Double
    @State private var ring = RingScene(5, Stone.allCases.map(\.material))
    static func beads(_ s: Double) -> Int { s >= 0.985 ? 5 : (s >= 0.95 ? 4 : (s >= 0.88 ? 3 : (s >= 0.75 ? 2 : (s > 0 ? 1 : 0)))) }
    var body: some View {
        GemView(scene: ring).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 4).onChanged { ring.drag($0.translation.width) }.onEnded { ring.release($0.predictedEndTranslation.width - $0.translation.width, back: false) })
            .onAppear { ring.idle = 0.18; ring.fill(0, animated: false); DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { ring.fill(Self.beads(score)) } }
            .accessibilityElement().accessibilityLabel(tr("الإتقان")).accessibilityValue(tr("\(Self.beads(score)) من 5"))
    }
}
struct RecitalStats: View {
    let r: Recital
    var body: some View {
        HStack(spacing: 10) {
            stat("\(r.words.count)", tr("كلمة")); stat("\(Int((r.score * 100).rounded(.down)))%", tr("إتقان")); stat(String(format: "%d:%02d", r.seconds / 60, r.seconds % 60), tr("الوقت"))
        }
    }
    private func stat(_ v: String, _ t: String) -> some View {
        VStack(spacing: 3) { Text(verbatim: v).font(.system(size: 27, weight: .semibold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6); Text(t).font(.footnote).foregroundStyle(.secondary) }
            .frame(maxWidth: .infinity).padding(.vertical, 14).panel(20).accessibilityElement(children: .combine)
    }
}
extension Hifz.Hit { var color: Color { Color(uiColor: kind == .tajweed ? PageLook.gold : PageLook.red) } }
/// كلمة تحتاج مراجعة، بخط المصحف داخل كلماتها اللي حولها
struct SlipRow: View {
    let word: Int, hit: Hifz.Hit
    var count = 1
    var body: some View {
        let m = Mushaf.shared, a = m.ayah(ofWord: word), r = m.words(ofAyah: a), lo = max(r.lowerBound, word - 2), hi = min(r.upperBound, word + 3)
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text(wordsText(lo..<hi) { $0 == word ? hit.color : Color.primary.opacity(0.55) }).font(.mushaf(23)).arabic().lineLimit(1).minimumScaleFactor(0.6)
                Text(verbatim: "\(hit.name)" + (count > 1 ? " · \(Fmt.times(count))" : "") + " · \(m.name(a))").font(.footnote).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            Button { Reciter.shared.play(from: a, range: a...a, times: 1) } label: { Image(systemName: "play.fill").font(.body).frame(width: 42, height: 42).background(.tint.opacity(0.16), in: Circle()) }.buttonStyle(.plain).foregroundStyle(.tint).accessibilityLabel(tr("اسمعها صح"))
        }
    }
}
/// كلمات القرآن ملوّنة كلمة كلمة، واللي لونها nil تنغطى
func wordsText(_ r: Range<Int>, ends: Bool = false, color: (Int) -> Color?) -> AttributedString {
    let m = Mushaf.shared; var o = AttributedString()
    for w in r {
        var s = AttributedString(m.words[w])
        if let c = color(w) { s.foregroundColor = c } else { s.foregroundColor = Color.clear; s.backgroundColor = Color.white.opacity(0.13) }
        o += s
        let a = m.ayah(ofWord: w)
        if ends, w + 1 == m.ayahs[a + 1] { var e = AttributedString(" \u{06DD}" + Mushaf.arabic(m.place(a).ayah)); e.foregroundColor = Color.secondary; o += e }
        o += AttributedString(" ")
    }
    return o
}

struct SessionSheet: View {
    let r: Recital
    let again: () -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let m = Mushaf.shared, w = r.words.sorted(), l = r.slips.sorted { $0.key < $1.key }
        ScrollView {
            VStack(spacing: 18) {
                ScoreRing(score: r.score).frame(height: 190).padding(.bottom, -14)
                VStack(spacing: 4) {
                    Text(r.bad == 0 ? tr("ما شاء الله، بدون أخطاء") : (r.bad == 1 ? tr("كلمة وحدة تحتاج مراجعة") : (r.bad == 2 ? tr("كلمتين تحتاج مراجعة") : tr("\(r.bad) \(r.bad <= 10 ? tr("كلمات") : tr("كلمة")) تحتاج مراجعة")))).font(.title2.bold()).multilineTextAlignment(.center)
                    if let a = w.first, let z = w.last { Text(verbatim: m.page(ofWord: a) == m.page(ofWord: z) ? tr("\(m.name(m.ayah(ofWord: a))) · صفحة \(m.page(ofWord: a))") : tr("من صفحة \(m.page(ofWord: a)) إلى \(m.page(ofWord: z))")).font(.subheadline).foregroundStyle(.secondary) }
                }
                RecitalStats(r: r)
                if let v = PlanStore.shared.verdict, v.id == r.began { VerdictCard(v: v.v) }
                if !l.isEmpty { VStack(spacing: 16) { ForEach(l, id: \.key) { SlipRow(word: $0.key, hit: $0.value) } }.padding(18).panel() }
                if l.contains(where: { $0.value.kind == .tajweed }) { Text(tr("ملاحظات النطق للتدريب، وما تغني عن القراءة على شيخ.")).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                if Nafis.shared.active { ShareReport(kind: .take(r)) }
                HStack(spacing: 12) {
                    Button { dismiss(); again() } label: { Label(tr("سمّع مرة ثانية"), systemImage: "arrow.counterclockwise").font(.headline) }.quietButton()
                    Button { dismiss() } label: { Text(tr("تم")).font(.headline).padding(.horizontal, 18) }.quietButton()
                }
                .padding(.top, 4)
            }
            .padding(20)
        }
        .background(Backdrop(stone: r.bad == 0 ? .turquoise : .amber, center: .top))
        .onDisappear { Reciter.shared.stop() }
    }
}

// MARK: وش هالآية؟
/// تقرأ أو تقرّب الجوال من قارئ، ويطلع لك مكان الآية
struct FindView: View {
    var open: ((Int) -> Void)?
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var listener = Listener.shared
    @State private var found: [Int] = []
    @State private var beat = 0
    private var on: Bool { listener.mode == .find }
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Button { on ? listener.stop(save: false) : begin() } label: {
                    ZStack {
                        Circle().fill(Stone.lapis.tint.opacity(on ? 0.42 : 0.2)).blur(radius: 50).frame(width: 210, height: 210)
                        if listener.state == .listening { RingPulse(tint: Stone.lapis.tint).frame(width: 150, height: 150).id(beat) }
                        GemIcon(stone: .lapis, lit: on, size: on ? 216 : 170)
                        Image(systemName: on ? "waveform" : "mic.fill").font(.system(size: 46, weight: .semibold)).foregroundStyle(.white).shadow(color: .black.opacity(0.5), radius: 5, y: 2).pulsing(on)
                    }
                    .frame(height: 230)
                }
                .buttonStyle(Press()).accessibilityLabel(on ? tr("أوقف") : tr("ابدأ")).accessibilityIdentifier("find-gem")
                VStack(spacing: 6) {
                    switch listener.state {
                    case .loading(let f) where on: Text(f > 0 && f < 1 ? tr("نجهّز السمع \(Int(f * 100))%") : tr("نجهّز السمع")).font(.title3.bold()); ProgressView(value: f).frame(width: 150)
                    case .failed(let t) where on: Text(t).font(.headline).multilineTextAlignment(.center); Button(tr("جرّب مرة ثانية")) { listener.retry() }.quietButton()
                    default:
                        Text(on ? (found.isEmpty ? tr("نسمعك، كمّل") : tr("لقيناها")) : tr("اقرأ أي آية، أو قرّب الجوال من القارئ")).font(.title3.bold()).multilineTextAlignment(.center)
                        Text(tr("السمع كله على جهازك، وصوتك ما يطلع منه.")).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                }
                ForEach(found, id: \.self) { a in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(Mushaf.shared.text(a)).font(.mushaf(24)).arabic().lineSpacing(12).lineLimit(5).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                        HStack {
                            Text(verbatim: tr("\(Mushaf.shared.name(a)) · صفحة \(Mushaf.shared.page(ofAyah: a))")).font(.subheadline).foregroundStyle(.secondary)
                            Spacer()
                            Button { listener.stop(save: false); if let open { open(a) } else { model.read(ayah: a) } } label: { Label(tr("افتحها"), systemImage: "book.fill").font(.subheadline.weight(.semibold)) }.quietButton()
                        }
                    }
                    .padding(18).panel().transition(.move(edge: .bottom).combined(with: .opacity)).accessibilityIdentifier("found")
                }
            }
            .padding(20).frame(maxWidth: .infinity)
        }
        .background(Backdrop(stone: .lapis, center: UnitPoint(x: 0.5, y: 0.26), strength: 1.3))
        .onAppear { if RootView.shot == "feature" && ProcessInfo.processInfo.environment["MISBAH_CAT"] == "find" { listener.start(.find, file: Listener.sample(55, [1, 2, 3, 4, 5, 6])) } }
        .onDisappear { if on { listener.stop(save: false) } }
        .onChange(of: listener.word) { w in if on, w != nil { beat += 1 } }
        .onChange(of: listener.ayah) { a in
            guard on, let a, found.first != a else { return }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { found.removeAll { $0 == a }; found.insert(a, at: 0); if found.count > 3 { found.removeLast() } }
        }
    }
    private func begin() { withAnimation { found = [] }; listener.start(.find) }
}
