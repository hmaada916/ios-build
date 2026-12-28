import SwiftUI

/// اختبرني: يعطيك آية وتكمّل بعدها. بصوتك يصحح لك المصحف، أو بنفسك تكشف كلمة كلمة
struct TestView: View {
    enum Scope: Hashable { case page(Int), surah(Int), juz(Int), slips }
    enum Stage { case setup, asking, result }
    struct Ask: Identifiable { let id = UUID(); let ayah: Int, cue: Range<Int>, answer: Range<Int>; var good: Bool?; var slips: [Int: Hifz.Hit] = [:] }

    @State private var scope: Scope
    @State private var count = 5
    @State private var voice = Nafis.shared.active
    @State private var stage = Stage.setup
    @State private var asks: [Ask] = []
    @State private var n = 0
    @State private var shown = 0            // كم كلمة انكشفت من الجواب
    @State private var replay = false
    @State private var beat = 0
    @State private var pay = false
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var listener = Listener.shared
    @ObservedObject private var reciter = Reciter.shared
    @ObservedObject private var hifz = Hifz.shared
    @ObservedObject private var nafis = Nafis.shared
    private let page: Int, open: ((Int) -> Void)?      // open: من داخل المصحف، تنفتح الآية بنفس الشاشة
    private var m: Mushaf { .shared }
    @MainActor init(page p: Int? = nil, scope: Scope? = nil, open: ((Int) -> Void)? = nil) { let page = p ?? QuranStore.shared.data.page; self.page = page; self.open = open; _scope = State(initialValue: scope ?? .surah(Mushaf.shared.place(Mushaf.shared.ayahs(onPage: page).lowerBound).surah)) }

    var body: some View {
        Group { switch stage { case .setup: setup; case .asking: asking; case .result: result } }
            .background(Backdrop(stone: .amber, center: .top, strength: 1.2))
            .tint(Stone.amber.tint)
            .sheet(isPresented: $pay) { NafisView().modifier(SheetLook(dark: true, tint: model.stone.tint)) }
            .onAppear { UIApplicationIdle.hold(true); shot() }
            .onDisappear { UIApplicationIdle.hold(false); if listener.mode == .test { listener.stop(save: false) }; reciter.stop() }
            .onChange(of: listener.word) { w in
                guard stage == .asking, voice, let w, asks.indices.contains(n), asks[n].answer.contains(w) else { return }
                beat += 1; let k = w - asks[n].answer.lowerBound + 1; if k > shown { withAnimation(.easeOut(duration: 0.2)) { shown = k } }
            }
            .onChange(of: listener.done) { r in
                guard stage == .asking, let r, r.mode == .test, asks.indices.contains(n), asks[n].good == nil else { return }
                let a = asks[n].answer, s = r.slips.filter { a.contains($0.key) }, reached = r.words.filter(a.contains).count
                settle(s.values.allSatisfy { $0.kind == .tajweed } && Double(reached) >= Double(a.count) * 0.8, s)
            }
            .onChange(of: reciter.ayah) { a in if a == nil, replay { replay = false; if voice, asks.indices.contains(n), asks[n].good == nil { listen() } } }
    }

    // MARK: التجهيز
    private var surah: Int { if case .surah(let s) = scope { return s }; return m.place(m.ayahs(onPage: page).lowerBound).surah }
    private var juz: Int { if case .juz(let j) = scope { return j }; return m.juz(ofAyah: m.ayahs(onPage: page).lowerBound) }
    private var kind: Int { switch scope { case .page: return 0; case .surah: return 1; case .juz: return 2; case .slips: return 3 } }
    private var setup: some View {
        ScrollView {
            VStack(spacing: 24) {
                ZStack {
                    Circle().fill(Stone.amber.tint.opacity(0.3)).blur(radius: 46).frame(width: 170, height: 170)
                    GemIcon(stone: .amber, lit: true, size: 184); Image(systemName: "questionmark").font(.system(size: 44, weight: .bold)).foregroundStyle(.white).shadow(color: .black.opacity(0.5), radius: 4, y: 2)
                }
                .frame(height: 170)
                VStack(spacing: 6) { Text(tr("كم آية تكمّلها من حفظك؟")).font(.title2.bold()); Text(tr("نبدأ لك بآية، وتكمّل اللي بعدها.")).font(.subheadline).foregroundStyle(.secondary) }
                VStack(spacing: 18) {
                    Picker("", selection: Binding(get: { kind }, set: { k in scope = k == 0 ? .page(page) : (k == 1 ? .surah(surah) : (k == 2 ? .juz(juz) : .slips)) })) {
                        Text(tr("الصفحة")).tag(0); Text(tr("سورة")).tag(1); Text(tr("جزء")).tag(2); if !hifz.data.slips.isEmpty { Text(tr("أخطائي")).tag(3) }
                    }
                    .pickerStyle(.segmented)
                    switch scope {
                    case .page(let p): line(tr("صفحة \(p)"), m.surahs[m.place(m.ayahs(onPage: p).lowerBound).surah - 1].name)
                    case .surah(let s): Picker(selection: Binding(get: { s }, set: { scope = .surah($0) })) { ForEach(1...114, id: \.self) { Text(m.surahs[$0 - 1].name).tag($0) } } label: { Text(tr("السورة")) }.pickerStyle(.navigationLink)
                    case .juz(let j): Stepper(tr("الجزء \(j)"), value: Binding(get: { j }, set: { scope = .juz($0) }), in: 1...30)
                    case .slips: line(tr("الكلمات اللي غلطت فيها"), "\(hifz.data.slips.count)")
                    }
                    HStack { Text(tr("عدد الأسئلة")); Spacer(); Picker("", selection: $count) { ForEach([3, 5, 10], id: \.self) { Text(verbatim: "\($0)").tag($0) } }.pickerStyle(.segmented).frame(width: 160) }
                    Toggle(isOn: Binding(get: { voice }, set: { on in if on && !nafis.active { pay = true } else { voice = on } })) {
                        VStack(alignment: .leading, spacing: 2) { Text(tr("يصححني بصوتي")); Text(voice ? tr("تقرأ والكلمات تنكشف لك وتتصحح.") : (nafis.active ? tr("تكشف الكلمات بنفسك وتحكم على حفظك.") : tr("ضمن نَظْم برو. وبدونه تكشف الكلمات بنفسك."))).font(.footnote).foregroundStyle(.secondary) }
                    }
                }
                .padding(18).panel()
                Button { begin() } label: { Text(tr("ابدأ")).font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity) }.mainButton()
            }
            .padding(20)
        }
    }
    private func line(_ a: String, _ b: String) -> some View { HStack { Text(verbatim: a); Spacer(); Text(verbatim: b).foregroundStyle(.secondary) } }

    // MARK: السؤال
    private var asking: some View {
        let q = asks[n], over = q.good != nil
        return VStack(spacing: 0) {
            HStack(spacing: 2) { ForEach(asks.indices, id: \.self) { i in GemIcon(stone: asks[i].good == false ? .agate : .amber, lit: asks[i].good == true, size: i == n ? 46 : 32).frame(maxWidth: 40).opacity(asks[i].good == nil && i != n ? 0.5 : 1) } }
                .frame(height: 48).accessibilityElement().accessibilityLabel(tr("سؤال \(n + 1) من \(asks.count)"))
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 14) {
                        HStack { Text(tr("كمّل بعد")).font(.subheadline.weight(.medium)).foregroundStyle(.tint); Spacer(); Text(verbatim: m.surahs[m.place(q.ayah).surah - 1].name).font(.subheadline).foregroundStyle(.secondary) }
                        Text((q.cue.lowerBound > m.ayahs[q.ayah] ? AttributedString("… ") : AttributedString()) + wordsText(q.cue, ends: true) { _ in .white }).font(.mushaf(25)).arabic().lineSpacing(13).multilineTextAlignment(.center).frame(maxWidth: .infinity).fixedSize(horizontal: false, vertical: true)
                        Button { if reciter.ayah != nil { reciter.stop() } else { listener.stop(save: false); replay = true; reciter.play(from: q.ayah, range: q.ayah...q.ayah, times: 1) } } label: { Label(reciter.ayah != nil ? tr("أوقف") : tr("اسمعها"), systemImage: reciter.ayah != nil ? "stop.fill" : "speaker.wave.2.fill").font(.subheadline) }.quietButton()
                    }
                    .padding(18).panel(28)
                    Text(wordsText(q.answer, ends: true) { ink($0, q) })
                        .font(.mushaf(27)).arabic().lineSpacing(15).multilineTextAlignment(.center).frame(maxWidth: .infinity).fixedSize(horizontal: false, vertical: true)
                        .padding(18).contentShape(Rectangle()).onTapGesture { if !voice, !over { reveal(1) } }
                        .accessibilityElement(children: .ignore).accessibilityLabel(shown == 0 ? tr("الجواب مغطى") : m.plain[q.answer.lowerBound..<min(q.answer.upperBound, q.answer.lowerBound + (over ? q.answer.count : shown))].joined(separator: " ")).accessibilityIdentifier("answer").accessibilityAddTraits(.isButton)
                }
                .padding(20)
            }
            controls(q).padding(.horizontal, 20).padding(.bottom, 12)
        }
    }
    /// لون كلمة الجواب: nil يعني لسى مغطاة
    private func ink(_ w: Int, _ q: Ask) -> Color? {
        guard q.good != nil || w - q.answer.lowerBound < shown else { return nil }
        return (q.slips[w] ?? listener.slips[w])?.color ?? Color.white
    }
    @ViewBuilder private func controls(_ q: Ask) -> some View {
        VStack(spacing: 14) {
            if let g = q.good {
                let bad = q.slips.values.filter { $0.kind != .tajweed }.count
                Text(g ? tr("ما شاء الله، صح") : (bad == 0 ? tr("تحتاج مراجعة") : (bad == 1 ? tr("كلمة وحدة تحتاج مراجعة") : (bad == 2 ? tr("كلمتين تحتاج مراجعة") : tr("\(bad) كلمات تحتاج مراجعة"))))).font(.headline)
                Button { next() } label: { Text(n + 1 == asks.count ? tr("النتيجة") : tr("السؤال التالي")).font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity) }.mainButton()
            } else if voice {
                switch listener.state {
                case .loading(let f): HStack(spacing: 12) { ProgressView(value: f).frame(width: 90); Text(f > 0 && f < 1 ? tr("نجهّز السمع \(Int(f * 100))%") : tr("نجهّز السمع")).font(.subheadline) }.frame(height: 70)
                case .failed(let t): Text(t).font(.subheadline).multilineTextAlignment(.center); HStack(spacing: 14) { Button(tr("جرّب مرة ثانية")) { listener.retry() }.quietButton(); Button(tr("كمّل بدون صوت")) { listener.stop(save: false); voice = false }.quietButton() }
                default: GemMic(mode: .test, active: listener.active, beat: beat, ink: .white, tap: { listener.active ? listener.stop() : listen() })
                }
                Button(tr("ما أذكرها")) { listener.stop(save: false); settle(false, [:]) }.font(.subheadline).foregroundStyle(.secondary)
            } else if shown < q.answer.count {
                Text(tr("اقرأ من حفظك، ثم اضغط على الكلمات تتأكد.")).font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 12) { Button(tr("اكشف كلمة")) { reveal(1) }.quietButton(); Button(tr("اكشفها كلها")) { reveal(q.answer.count) }.quietButton() }.font(.headline)
            } else {
                HStack(spacing: 12) {
                    Button { settle(false, [:]) } label: { Text(tr("تلخبطت")).font(.headline).frame(maxWidth: .infinity) }.quietButton().controlSize(.large)
                    Button { settle(true, [:]) } label: { Text(tr("حافظها")).font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity) }.mainButton()
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: النتيجة
    private var result: some View {
        let good = asks.filter { $0.good == true }.count, l = asks.filter { $0.good == false }
        return ScrollView {
            VStack(spacing: 20) {
                ScoreRing(score: Double(good) / Double(max(1, asks.count))).frame(height: 200).padding(.bottom, -14)
                VStack(spacing: 4) { Text(verbatim: tr("\(good) من \(asks.count)")).font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit(); Text(good == asks.count ? tr("ما شاء الله، حفظ متقن") : tr("الباقي يبي له مراجعة خفيفة")).font(.headline).foregroundStyle(.secondary) }
                if !l.isEmpty {
                    VStack(spacing: 18) {
                        ForEach(l) { q in
                            let a = m.ayah(ofWord: q.answer.lowerBound)
                            if q.slips.isEmpty {
                                Button { if let open { open(a) } else { model.read(ayah: a) } } label: {
                                    HStack { VStack(alignment: .leading, spacing: 5) { Text(m.words[q.answer.prefix(6)].joined(separator: " ")).font(.mushaf(22)).arabic().foregroundStyle(.white).lineLimit(1); Text(m.name(a)).font(.footnote).foregroundStyle(.secondary) }; Spacer(minLength: 0); Image(systemName: "book.fill").foregroundStyle(.tint) }.contentShape(Rectangle())
                                }
                                .buttonStyle(Press()).accessibilityHint(tr("افتحها بالمصحف"))
                            } else { ForEach(q.slips.sorted { $0.key < $1.key }, id: \.key) { SlipRow(word: $0.key, hit: $0.value) } }
                        }
                    }
                    .padding(18).panel()
                }
                HStack(spacing: 12) {
                    Button { withAnimation { stage = .setup } } label: { Text(tr("غيّر الاختبار")).font(.headline).frame(maxWidth: .infinity) }.quietButton().controlSize(.large)
                    Button { begin() } label: { Text(tr("مرة ثانية")).font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity) }.mainButton()
                }
            }
            .padding(20)
        }
    }

    // MARK: المجريات
    private func begin() {
        asks = Self.make(scope, count, page: page); guard !asks.isEmpty else { return }
        n = 0; shown = 0; withAnimation { stage = .asking }; if voice { listen() }
    }
    private func listen() { let a = asks[n].answer; listener.start(.test, from: m.ayah(ofWord: a.lowerBound), to: m.ayah(ofWord: a.upperBound - 1), memory: true, file: sample) }
    private func reveal(_ k: Int) { UISelectionFeedbackGenerator().selectionChanged(); withAnimation(.easeOut(duration: 0.2)) { shown = min(asks[n].answer.count, shown + k) } }
    private func settle(_ ok: Bool, _ s: [Int: Hifz.Hit]) {
        withAnimation(.spring(response: 0.4)) { asks[n].good = ok; asks[n].slips = s }
        UINotificationFeedbackGenerator().notificationOccurred(ok ? .success : .warning)
    }
    private func next() {
        reciter.stop(); shown = 0
        if n + 1 == asks.count { withAnimation { stage = .result } } else { withAnimation { n += 1 }; if voice { listen() } }
    }

    /// يختار الأسئلة بذكاء: الآيات اللي غلطت فيها، والصفحات اللي حان وقتها، تجي أكثر من غيرها
    static func make(_ scope: Scope, _ count: Int, page: Int) -> [Ask] {
        let m = Mushaf.shared, h = Hifz.shared, r: [Int]
        switch scope {
        case .page(let p): r = Array(m.ayahs(onPage: p))
        case .surah(let s): r = Array(m.surahs[s - 1].f..<(m.surahs[s - 1].f + m.surahs[s - 1].c))
        case .juz(let j): r = Array(m.juz[j - 1]..<(j < 30 ? m.juz[j] : 6236))
        case .slips: r = Array(Set(h.data.slips.map { max(0, m.ayah(ofWord: $0.word) - 1) }))
        }
        let hot = Set(h.data.slips.map { m.ayah(ofWord: $0.word) }), due = Set(h.due)
        var pool: [(Int, Double)] = r.compactMap { a in
            guard a + 1 < 6236, m.place(a + 1).surah == m.place(a).surah else { return nil }
            return (a, 1 + (hot.contains(a + 1) ? 6 : 0) + (due.contains(m.page(ofAyah: a + 1)) ? 2 : 0))
        }
        var o: [Ask] = []
        while o.count < count, !pool.isEmpty {
            var x = Double.random(in: 0..<pool.reduce(0) { $0 + $1.1 }), i = 0
            while i < pool.count - 1, x >= pool[i].1 { x -= pool[i].1; i += 1 }
            let a = pool[i].0, s = m.place(a).surah, c = m.words(ofAyah: a); var z = a + 1
            while z - a < 3, z + 1 < 6236, m.ayahs[z + 1] - m.ayahs[a + 1] < 9, m.place(z + 1).surah == s { z += 1 }
            o.append(Ask(ayah: a, cue: max(c.lowerBound, c.upperBound - 14)..<c.upperBound, answer: m.ayahs[a + 1]..<m.ayahs[z + 1]))
            let gap = pool.count > count * 3 ? 2 : 0; pool.removeAll { abs($0.0 - a) <= gap }
        }
        return o
    }

    // MARK: لقطات الاختبار
    private var sample: [URL] {
        guard RootView.shot == "test-voice" else { return [] }
        let a = asks[n].answer, m = Mushaf.shared; return Listener.sample(m.place(asks[n].ayah).surah, (m.ayah(ofWord: a.lowerBound)...m.ayah(ofWord: a.upperBound - 1)).map { m.place($0).ayah })
    }
    private func shot() {
        switch RootView.shot {
        case "test-ask": voice = false; scope = .surah(67); begin(); asks[0] = Self.fixed; shown = 4
        case "test-voice": voice = false; begin(); voice = true; asks[0] = Self.fixed; listen()
        case "test-result": scope = .surah(67); asks = Self.make(.surah(67), 5, page: 562); for i in asks.indices { asks[i].good = i != 2 }; asks[2].slips = [asks[2].answer.lowerBound + 1: .init(kind: .wrong)]; stage = .result
        default: break
        }
    }
    private static var fixed: Ask { let m = Mushaf.shared, a = m.index(67, 1); return Ask(ayah: a, cue: m.words(ofAyah: a), answer: m.words(ofAyah: a + 1)) }
}
