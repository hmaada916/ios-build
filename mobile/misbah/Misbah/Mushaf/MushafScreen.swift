import SwiftUI

/// شاشة القراءة: الصفحة كاملة، والأدوات تطلع بضغطة وتختفي بضغطة
struct MushafScreen: View {
    let start: MushafStart
    @StateObject private var control: MushafControl
    @ObservedObject private var store = QuranStore.shared
    @ObservedObject private var reciter = Reciter.shared
    @ObservedObject private var listener = Listener.shared
    @ObservedObject private var hifz = Hifz.shared
    @ObservedObject private var plan = PlanStore.shared
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var sheet: Sheet?
    @State private var test = false
    @State private var coach = false
    @State private var card: ShareCard.Content?
    @State private var pay = false
    enum Sheet: String, Identifiable { case look, index, memorize, voice, hifz; var id: String { rawValue } }

    init(start: MushafStart) { self.start = start; _control = StateObject(wrappedValue: MushafControl(page: start.page)) }

    private var theme: MushafTheme { store.theme }
    /// درس الحفظ اللي انفتح المصحف عشانه
    private var lesson: Lesson? { plan.lesson(start.lesson) }
    /// وين البطاقة: تحت، إلا إذا كانت بتغطي آيات الدرس، فتطلع فوق
    private var low: Bool {
        guard let l = lesson else { return false }
        let p = Mushaf.shared.words(onPage: control.page), w = PlanStore.map.words, a = max(w[l.from], p.lowerBound), z = min(w[l.range.upperBound + 1], p.upperBound)
        let n = Double(max(1, p.count)), end = Double(z - p.lowerBound) / n, top = Double(a - p.lowerBound) / n
        let under: Double = max(0, end - 0.72), over: Double = max(0, 0.28 - top)
        return z > a && under > over
    }
    private var accent: Color { theme.dark ? model.stone.tint : Color(uiColor: theme.line) }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Color(uiColor: theme.bg).ignoresSafeArea()
                MushafPager(control: control, tint: UIColor(accent)).environment(\.layoutDirection, .leftToRight).ignoresSafeArea()   // الترتيب من عندنا، بدون قلب ثاني من النظام
                EdgeGlow(tint: listener.stuck != nil ? Stone.agate.tint : (listener.cheer ? Stone.turquoise.tint : nil))
                if control.chrome || listener.stuck != nil { dock.padding(.horizontal, 14).padding(.vertical, 10).frame(maxHeight: .infinity, alignment: low ? .top : .bottom).transition(.move(edge: low ? .top : .bottom).combined(with: .opacity)) }
                if coach {
                    Color.black.opacity(0.5).ignoresSafeArea().transition(.opacity).onTapGesture {}
                    CoachCards { withAnimation(.easeOut(duration: 0.25)) { coach = false }; hifz.data.coach = true }.padding(.horizontal, 16).padding(.bottom, 24).transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { bars }
            .toolbar(control.chrome && !coach && lesson == nil ? .visible : .hidden, for: .navigationBar, .bottomBar)
            .solidBars(Color(uiColor: theme.bg))
        }
        .tint(accent)
        .preferredColorScheme(theme.dark ? .dark : .light)
        .sheet(item: $sheet) { s in Group { panel(s) }.modifier(SheetLook(dark: theme.dark, tint: accent)) }
        .sheet(isPresented: Binding(get: { control.selected != nil }, set: { if !$0 { control.selected = nil } })) {
            if let a = control.selected {
                AyahSheet(ayah: a, card: { c in control.selected = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { card = c } }, close: { control.selected = nil })
                    .id(a).modifier(SheetLook(dark: theme.dark, tint: accent)).presentationDetents([.fraction(0.46), .large]).passThrough()
            }
        }
        .sheet(item: $card) { c in CardMaker(content: c).environmentObject(model).modifier(SheetLook(dark: true, tint: model.stone.tint)) }
        .sheet(isPresented: $pay) { NafisView().modifier(SheetLook(dark: true, tint: model.stone.tint)) }
        .sheet(item: Binding(get: { listener.done?.mode == .recite && !test ? listener.done : nil }, set: { if $0 == nil { listener.done = nil } })) { r in
            SessionSheet(r: r, again: { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { voice() } }).modifier(SheetLook(dark: true, tint: Stone.turquoise.tint)).presentationDetents([.large])
        }
        .fullScreenCover(isPresented: $test) { TestCover(page: control.page, scope: .page(control.page), open: { control.go(ayah: $0) }).modifier(SheetLook(dark: true, tint: Stone.amber.tint)) }
        .onAppear {
            UIApplicationIdle.hold(true); listener.done = nil
            if start.review { store.hide = .words; hifz.data.mode = .recite }
            if let l = lesson { store.focus = PlanStore.map.words[l.from]..<PlanStore.map.words[l.range.upperBound + 1]; store.hide = .none; hifz.data.mode = .recite }
            if !hifz.data.coach, RootView.shot == nil || RootView.shot == "coach" { DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { coach = true } } }
            if let a = start.ayah { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { control.go(ayah: a) }; if start.play { reciter.play(from: a) } }
            shot()
        }
        .onDisappear { UIApplicationIdle.hold(false); listener.stop(); store.hide = .none; store.wrong = []; store.soft = []; store.focus = nil }
        .onChange(of: reciter.ayah) { a in if let l = lesson, let a, a == l.range.upperBound, !l.heard { plan.step(l.id, heard: true) } }
        .onChange(of: listener.word) { w in if let l = lesson, let w, !l.read, listener.mode == .follow, w >= PlanStore.map.words[l.range.upperBound + 1] - 2 { plan.step(l.id, read: true) } }
    }
    /// خطوات الدرس: تسمعه ثلاث مرات، تقراه ناظر، ثم تسمّعه غيب
    private func study(_ s: LessonBar.Step) {
        guard let l = lesson else { return }
        store.wrong = []; store.soft = []; control.go(ayah: l.from)
        switch s {
        case .hear: listener.stop(); store.hide = .none; if reciter.ayah != nil { reciter.stop() } else { reciter.play(from: l.from, range: l.range, times: 3) }
        case .read: reciter.stop(); store.hide = .none; if listener.active { listener.stop(); plan.step(l.id, read: true) } else { listener.start(.follow, from: l.from, to: l.range.upperBound) }
        case .recite:
            reciter.stop(); if !Nafis.shared.active, store.hide != .none { store.hide = .none; return }
            store.hide = .words
            if listener.active { listener.stop() } else if Nafis.shared.active { listener.start(.recite, from: l.from, to: l.range.upperBound, memory: true) }
        }
    }

    @ToolbarContentBuilder private var bars: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(tr("إغلاق المصحف")) }
        ToolbarItem(placement: .principal) {
            VStack(spacing: 1) {
                Text(title.0).font(.subheadline.weight(.semibold)).foregroundStyle(Color(uiColor: theme.ink))
                Text(verbatim: title.1).font(.caption2.weight(.medium)).monospacedDigit().foregroundStyle(Color(uiColor: theme.mut))
            }
            .accessibilityElement(children: .combine)
        }
        ToolbarItem(placement: .primaryAction) { Button { sheet = .index } label: { Image(systemName: "list.bullet") }.accessibilityLabel(tr("الفهرس")) }
        ToolbarItemGroup(placement: .bottomBar) {
            Button { sheet = .look } label: { Image(systemName: "textformat.size") }.accessibilityLabel(tr("المظهر"))
            Spacer()
            Button { sheet = .memorize } label: { Image(systemName: store.hide == .none ? "eye.slash" : "eye.slash.fill") }.accessibilityLabel(tr("الحفظ"))
            Spacer()
            Button { if reciter.ayah == nil { listener.stop(); reciter.play(from: firstAyah) } else { reciter.stop() } } label: { Image(systemName: reciter.ayah == nil ? "play.fill" : "stop.fill") }.accessibilityLabel(reciter.ayah == nil ? tr("استمع") : tr("أوقف التلاوة"))
            Spacer()
            Button { sheet = .hifz } label: { Image(systemName: "checklist") }.accessibilityLabel(tr("أخطائي"))
        }
    }
    private var title: (String, String) {
        let m = Mushaf.shared, a = m.ayahs(onPage: control.page).lowerBound
        return (tr("سورة \(m.surahs[m.place(a).surah - 1].name)"), tr("الجزء \(m.juz(ofAyah: a)) · صفحة \(control.page)"))
    }
    /// أول آية تبدأ بالصفحة
    private var firstAyah: Int {
        let m = Mushaf.shared, r = m.ayahs(onPage: control.page)
        return m.page(ofAyah: r.lowerBound) == control.page || r.lowerBound == r.upperBound ? r.lowerBound : r.lowerBound + 1
    }
    private var busy: Bool { listener.active || (hifz.data.mode == .listen && reciter.ayah != nil) }
    /// ضغطة على خرزة الصوت
    private func voice() {
        if listener.active { listener.stop(); return }
        switch hifz.data.mode {
        case .listen: if reciter.ayah == nil { reciter.play(from: firstAyah) } else { reciter.stop() }
        case .test: reciter.stop(); test = true
        case .recite:
            // المتابعة كلمة كلمة مجانية، وكشف الأخطاء ضمن الباقة. ومع الكلمات المخفية يبدأ من أول الصفحة
            let hidden = store.hide != .none, mode: Recital.Mode = Nafis.shared.active ? .recite : .follow
            listener.start(mode, from: hidden ? firstAyah : nil, memory: hidden, page: Mushaf.shared.words(onPage: control.page))
        }
    }

    // MARK: الأسفل
    private var dock: some View {
        VStack(spacing: 10) {
            if reciter.ayah != nil { player } else if let s = listener.stuck { HaltCard(spot: s, ink: Color(uiColor: theme.ink)).transition(.move(edge: .bottom).combined(with: .opacity)) } else if listener.active { hearing }
            if let l = lesson { LessonBar(lesson: l, ink: Color(uiColor: theme.ink), close: { dismiss() }, step: study) { good in plan.self_(l, good: good); store.hide = .none } }
            if lesson == nil || listener.stuck != nil { GemMic(mode: hifz.data.mode, active: busy, beat: (listener.word ?? reciter.word) ?? 0, ink: Color(uiColor: theme.ink), alarm: listener.stuck != nil, tap: voice, pick: { hifz.data.mode = $0 }).zIndex(2) }
            if control.chrome, lesson == nil { JuzStrand(page: control.page, stone: model.stone, ink: Color(uiColor: theme.ink)) { control.go($0, animated: false) } }
        }
        .animation(.easeOut(duration: 0.25), value: reciter.ayah == nil).animation(.spring(response: 0.38, dampingFraction: 0.8), value: listener.stuck?.word)
    }
    private var player: some View {
        HStack(spacing: 12) {
            Button { sheet = .voice } label: {
                HStack(spacing: 10) {
                    GemIcon(stone: model.stone, lit: reciter.playing, size: reciter.playing ? 44 : 32).frame(width: 36, height: 36)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(reciter.ayah.map { Mushaf.shared.name($0) } ?? "").font(.subheadline.weight(.semibold)).foregroundStyle(Color(uiColor: theme.ink)).lineLimit(1)
                        Text(reciter.error ?? Voice.by(store.data.reciter).name).font(.caption).foregroundStyle(.secondary).lineLimit(reciter.error == nil ? 1 : 2)
                    }
                }
            }
            .buttonStyle(.plain).accessibilityHint(tr("تغيير القارئ"))
            Spacer(minLength: 0)
            HStack(spacing: 18) {
                Button { reciter.skip(-1) } label: { Image(systemName: "backward.end.fill") }.accessibilityLabel(tr("الآية السابقة"))
                Button { reciter.toggle() } label: { if reciter.loading { ProgressView() } else { Image(systemName: reciter.playing ? "pause.fill" : "play.fill").font(.title2) } }.frame(width: 26).accessibilityLabel(reciter.playing ? tr("إيقاف مؤقت") : tr("تشغيل"))
                Button { reciter.skip(1) } label: { Image(systemName: "forward.end.fill") }.accessibilityLabel(tr("الآية التالية"))
            }
            .environment(\.layoutDirection, .leftToRight).foregroundStyle(accent)
        }
        .padding(.horizontal, 16).padding(.vertical, 11).glassPanel(24)
    }
    private var hearing: some View {
        HStack(spacing: 12) {
            switch listener.state {
            case .loading(let f):
                ProgressView(value: f).frame(width: 90); Text(f < 1 && f > 0 ? tr("نجهّز السمع \(Int(f * 100))%") : tr("نجهّز السمع")).font(.subheadline.weight(.medium)); Spacer()
            case .failed(let t):
                VStack(alignment: .leading, spacing: 10) {
                    Text(t).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 22) { Button(tr("جرّب مرة ثانية")) { listener.retry() }.fontWeight(.semibold); Button(tr("إغلاق")) { listener.stop() }.foregroundStyle(.secondary) }.font(.subheadline)
                }
                Spacer(minLength: 0)
            default:
                Image(systemName: "waveform").font(.title3).foregroundStyle(accent).pulsing()
                VStack(alignment: .leading, spacing: 1) {
                    Text(listener.ayah.map { Mushaf.shared.name($0) } ?? tr("اقرأ، والمصحف يتابعك")).font(.subheadline.weight(.semibold)).lineLimit(1)
                    if listener.mode == .follow { Button { listener.stop(); pay = true } label: { Text(tr("كشف الأخطاء ضمن نَظْم برو")).font(.caption) }.buttonStyle(.plain).foregroundStyle(accent) }
                    else if listener.cheer { Text(tr("صح، كمّل")).font(.caption.weight(.semibold)).foregroundStyle(Stone.turquoise.tint) }
                    else { let n = listener.recital?.bad ?? 0; Text(n == 0 ? tr("ما فيه أخطاء") : (n == 1 ? tr("كلمة تحتاج مراجعة") : (n == 2 ? tr("كلمتين تحتاج مراجعة") : tr("\(n) \(n <= 10 ? tr("كلمات") : tr("كلمة")) تحتاج مراجعة")))).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                Button { listener.stop() } label: { Image(systemName: "stop.fill") }.accessibilityLabel(tr("أوقف التسميع"))
            }
        }
        .foregroundStyle(Color(uiColor: theme.ink)).padding(.horizontal, 18).padding(.vertical, 13).glassPanel(24)
    }

    @ViewBuilder private func panel(_ s: Sheet) -> some View {
        switch s {
        case .look: LookPanel(pay: { sheet = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { pay = true } }).presentationDetents([.medium, .large])
        case .index: NavigationStack { QuranIndex(open: { p, a in sheet = nil; if let a { control.go(ayah: a) } else { control.go(p, animated: false) } }).navigationTitle(tr("الفهرس")).navigationBarTitleDisplayMode(.inline) }
        case .memorize: MemorizePanel(page: control.page, done: { sheet = nil }).presentationDetents([.medium, .large])
        case .hifz:
            NavigationStack {
                Locked(text: tr("كل كلمة تغلط فيها تنحفظ لك لين تتقنها")) { HifzView(open: { s in sheet = nil; if s.review { store.hide = .words; hifz.data.mode = .recite }; if let a = s.ayah { control.go(ayah: a) } else { control.go(s.page, animated: false) } }) }
                    .navigationTitle(tr("أخطائي ومراجعتي")).navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("تم")) { sheet = nil } } }
            }
            .modifier(SheetLook(dark: true, tint: Stone.turquoise.tint))
        case .voice: VoicePanel(surah: Mushaf.shared.place(reciter.ayah ?? firstAyah).surah).presentationDetents([.medium, .large])
        }
    }

    private static var sample: Recital {
        let m = Mushaf.shared, a = m.index(67, 1); var r = Recital(.recite, memory: true, from: m.ayahs[a])
        for w in m.ayahs[a]..<m.ayahs[a + 12] { r.reach(w) }
        r.note("1", m.ayahs[a + 2] + 7, .init(kind: .wrong)); r.note("2", m.ayahs[a + 7] + 3, .init(kind: .missed)); r.note("3", m.ayahs[a + 4] + 5, .init(kind: .tajweed, note: "الغنّة")); r.seconds = 214; return r
    }

    /// لقطات الاختبار
    private func shot() {
        guard let s = RootView.shot else { return }
        switch s {
        case "page": control.chrome = false
        case "mark": control.chrome = false; for (i, a) in Mushaf.shared.ayahs(onPage: control.page).prefix(9).enumerated() where i % 4 == 1 { store.setMark(a, Stone.allCases[(i / 4 + 1) % 5]) }
        case "ayahsheet": control.chrome = false; DispatchQueue.main.asyncAfter(deadline: .now() + 1) { control.selected = firstAyah + 1 }
        case "zoom": control.chrome = false; store.data.zoom = 1.6
        case "hide": store.hide = .words
        case "recite": reciter.play(from: firstAyah)
        case "listen": listener.start(.recite, page: Mushaf.shared.words(onPage: control.page), file: Listener.sample(Mushaf.shared.place(firstAyah).surah, Array(1...7)))
        // تسميع بدون تحديد وفيه آية ناقصة: لازم يوقف عندها. وfix يرجع لها فيكمّل وتطلع الخلاصة
        case "fix": listener.start(.recite, page: Mushaf.shared.words(onPage: control.page), file: Listener.sample(Mushaf.shared.place(firstAyah).surah, [1, 2, 4, 3, 4, 5]))
        case "slip": store.hide = .words; listener.start(.recite, from: firstAyah, memory: true, file: Listener.sample(Mushaf.shared.place(firstAyah).surah, [1, 2, 4, 5, 6]))
        case "summary": listener.done = Self.sample
        case "modes", "coach": break
        case "looks": sheet = .look
        default: break
        }
    }
}

/// شكل الورقة المنزلقة يتبع لون الصفحة
struct SheetLook: ViewModifier {
    let dark: Bool, tint: Color
    @EnvironmentObject private var model: AppModel
    func body(content: Content) -> some View {
        content.environmentObject(model).spoken().preferredColorScheme(dark ? .dark : .light).tint(tint)
    }
}

/// خيط الأجزاء: ثلاثين خرزة، اسحب عليها تنتقل بالمصحف كله
struct JuzStrand: View {
    let page: Int, stone: Stone, ink: Color
    let go: (Int) -> Void
    @State private var at: Int?
    private var shown: Int { at ?? page }
    private var juz: Int { Mushaf.shared.juz(ofAyah: Mushaf.shared.ayahs(onPage: shown).upperBound) }

    var body: some View {
        VStack(spacing: 6) {
            if let p = at {
                Text(verbatim: tr("صفحة \(p) · \(Mushaf.shared.surahs[Mushaf.shared.place(Mushaf.shared.ayahs(onPage: p).lowerBound).surah - 1].name) · الجزء \(juz)")).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(ink).padding(.top, 10)
            }
            GeometryReader { g in
                // الخرزة أكبر من مكانها شوي (التوهّج)، فالمكان ثابت والخرزة تطلع عنه
                let slot = max(1, g.size.width / 30)
                HStack(spacing: 0) {
                    ForEach(1...30, id: \.self) { j in
                        GemIcon(stone: stone, lit: j <= juz, size: slot * (j == juz ? 2.7 : (j < juz ? 1.5 : 1.05))).frame(width: slot).zIndex(j == juz ? 1 : 0)
                    }
                }
                .frame(height: g.size.height)
                .background { Capsule().fill(stone.tint.opacity(0.35)).frame(height: 1).padding(.horizontal, 6) }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        let p = max(1, min(604, 1 + Int((1 - v.location.x / g.size.width) * 604)))
                        if p != at { if at.map({ Mushaf.shared.juz(ofAyah: Mushaf.shared.ayahs(onPage: $0).upperBound) }) != Mushaf.shared.juz(ofAyah: Mushaf.shared.ayahs(onPage: p).upperBound) { UISelectionFeedbackGenerator().selectionChanged() }; at = p }
                    }
                    .onEnded { _ in if let p = at { go(p) }; at = nil })
            }
            .arabic()   // المصحف يمشي من اليمين بأي لغة
            .frame(height: 38)
        }
        .padding(.horizontal, 12).glassPanel(at == nil ? 19 : 24)
        .animation(.easeOut(duration: 0.18), value: at == nil)
        .accessibilityElement().accessibilityLabel(tr("خيط الأجزاء")).accessibilityValue(tr("الجزء \(juz)، صفحة \(page)"))
        .accessibilityAdjustableAction { d in go(d == .increment ? page + 20 : page - 20) }
    }
}

// MARK: الآية
struct AyahSheet: View {
    let ayah: Int
    let card: (ShareCard.Content) -> Void
    let close: () -> Void
    @ObservedObject private var store = QuranStore.shared
    @State private var part = 0
    @State private var share: String?
    @State private var copied = false
    private var m: Mushaf { .shared }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text(m.name(ayah)).font(.title3.bold())
                    Spacer()
                    Button { close() } label: { Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary) }.buttonStyle(.plain).accessibilityLabel(tr("إغلاق"))
                }
                HStack(spacing: 0) {
                    act(tr("استمع"), "play.fill") { Reciter.shared.play(from: ayah); close() }
                    act(tr("كرّر"), "repeat") { store.data.repeatEach = max(3, store.data.repeatEach); Reciter.shared.play(from: ayah, range: ayah...ayah, times: 1); close() }
                    act(copied ? tr("انتسخت") : tr("نسخ"), copied ? "checkmark" : "doc.on.doc") { UIPasteboard.general.string = m.quote(ayah); copied = true }
                    act(tr("مشاركة"), "square.and.arrow.up") { share = m.quote(ayah) }
                    act(tr("بطاقة"), "photo") { card(.ayah(ayah)) }
                }
                HStack(spacing: 0) {
                    ForEach(Stone.allCases) { s in
                        let on = store.mark(ayah)?.stone == s
                        Button { withAnimation(.spring(response: 0.3)) { store.setMark(ayah, on ? nil : s) }; UISelectionFeedbackGenerator().selectionChanged() } label: {
                            GemIcon(stone: s, lit: on, size: on ? 56 : 38, says: s.name).frame(maxWidth: .infinity).frame(height: 50).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityLabel(Text(verbatim: tr("علامة \(s.name)"))).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                let words = Tafsir.shared.meanings(ayah)
                if !words.isEmpty { Picker("", selection: $part) { Text(tr("التفسير")).tag(0); Text(tr("معاني الكلمات")).tag(1) }.pickerStyle(.segmented) }
                if part == 0 || words.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(Tafsir.shared.text(ayah)).font(.system(size: store.data.tafsirSize)).lineSpacing(store.data.tafsirSize * 0.45)
                        Text(tr("التفسير الميسر")).font(.footnote).foregroundStyle(.secondary)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(words.enumerated()), id: \.offset) { _, w in
                            VStack(alignment: .leading, spacing: 3) { Text(w.0).font(.mushaf(23)).arabic().foregroundStyle(.tint); Text(w.1).font(.system(size: store.data.tafsirSize - 1)) }
                        }
                        Text(tr("السراج في بيان غريب القرآن")).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(20).padding(.bottom, 20)
        }
        .sheet(isPresented: Binding(get: { share != nil }, set: { if !$0 { share = nil } })) { ShareItem(text: share ?? "").presentationDetents([.medium, .large]) }
    }
    private func act(_ t: String, _ i: String, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            VStack(spacing: 6) { Image(systemName: i).font(.system(size: 19, weight: .medium)).frame(width: 50, height: 50).background(.tint.opacity(0.16), in: Circle()); Text(t).font(.caption.weight(.medium)).foregroundStyle(.primary) }.frame(maxWidth: .infinity)
        }
        .buttonStyle(Press())
    }
}

// MARK: الإعدادات
struct LookPanel: View {
    var pay: () -> Void
    @ObservedObject private var store = QuranStore.shared
    @ObservedObject private var nafis = Nafis.shared
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(tr("المظهر")).font(.title3.bold())
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 14) {
                    ForEach(MushafTheme.all) { t in
                        let on = store.theme == t
                        Button { if t.premium && !nafis.active { pay() } else { store.data.theme = t.id } } label: {
                            VStack(spacing: 7) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(uiColor: t.bg))
                                    Text(Mushaf.shared.words[4..<7].joined(separator: " ")).font(.mushaf(17)).arabic().foregroundStyle(Color(uiColor: t.ink)).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 6)
                                    if t.premium && !nafis.active { Image(systemName: "lock.fill").font(.caption2).foregroundStyle(Color(uiColor: t.line)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(8) }
                                }
                                .frame(height: 66)
                                .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.14)), lineWidth: on ? 2.5 : 1) }
                                Text(t.name).font(.footnote.weight(on ? .semibold : .regular)).foregroundStyle(.primary)
                            }
                        }
                        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text(tr("حجم الخط")).font(.headline); Spacer(); if store.data.zoom > 1 { Button(tr("نفس الطبعة")) { store.data.zoom = 1 }.font(.subheadline) } }
                    HStack(spacing: 14) { Image(systemName: "textformat.size.smaller"); Slider(value: $store.data.zoom, in: 1...2.4, step: 0.2) { Text(tr("حجم الخط")) }; Image(systemName: "textformat.size.larger") }.foregroundStyle(.secondary)
                    Text(tr("أو كبّر بأصبعين على الصفحة نفسها.")).font(.footnote).foregroundStyle(.secondary)
                }
                Picker(tr("التقليب"), selection: $store.data.vertical) { Text(verbatim: Lang.en ? "Pages" : "صفحات").tag(false); Text(tr("نزول متواصل")).tag(true) }.pickerStyle(.segmented)
                Toggle(tr("مؤشر يتابع الكلمة مع القارئ"), isOn: $store.data.pointer)
                HStack { Text(tr("خط التفسير")); Spacer(); Stepper("\(Int(store.data.tafsirSize))", value: $store.data.tafsirSize, in: 15...28, step: 1).fixedSize() }
            }
            .padding(20)
        }
    }
}

struct MemorizePanel: View {
    let page: Int
    let done: () -> Void
    @ObservedObject private var store = QuranStore.shared
    @State private var from = 0
    @State private var to = 0
    @State private var times = 3
    private var ayahs: ClosedRange<Int> { let m = Mushaf.shared, r = m.ayahs(onPage: page), s = m.place(r.upperBound).surah, i = m.surahs[s - 1]; return min(r.lowerBound, i.f)...(i.f + i.c - 1) }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(tr("إخفاء"), selection: $store.hide) { Text(tr("بدون")).tag(QuranStore.Hide.none); Text(tr("أول كلمة تبقى")).tag(QuranStore.Hide.words); Text(tr("كل الكلمات")).tag(QuranStore.Hide.all) }.pickerStyle(.segmented)
                } header: { Text(tr("أخفِ الكلمات")) } footer: { Text(tr("اضغط على الكلمة المخفية تنكشف. ومع «سمّع» تنكشف وأنت تقرأ.")) }
                Section(tr("كرّر مقطع")) {
                    pick(tr("من"), $from); pick(tr("إلى"), $to)
                    Picker(tr("كل آية"), selection: $store.data.repeatEach) { ForEach([1, 2, 3, 5, 7, 10], id: \.self) { Text(Fmt.times($0)).tag($0) } }
                    Picker(tr("المقطع كامل"), selection: $times) { ForEach([1, 2, 3, 5, 10], id: \.self) { Text(Fmt.times($0)).tag($0) }; Text(tr("بدون توقف")).tag(0) }
                    Picker(tr("السرعة"), selection: Binding(get: { store.data.rate }, set: { Reciter.shared.rate($0) })) { ForEach([0.75, 1, 1.25, 1.5], id: \.self) { Text(verbatim: "\($0.formatted(.number.locale(Locale(identifier: "en"))))×").tag($0) } }
                    Button { Reciter.shared.play(from: min(from, to), range: min(from, to)...max(from, to), times: times); done() } label: { Label(tr("ابدأ التكرار"), systemImage: "play.fill") }
                }
            }
            .navigationTitle(tr("الحفظ")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("تم"), action: done) } }
        }
        .onAppear { let r = Mushaf.shared.ayahs(onPage: page); from = r.lowerBound; to = r.upperBound }
    }
    private func pick(_ t: String, _ v: Binding<Int>) -> some View {
        Picker(t, selection: v) { ForEach(Array(ayahs), id: \.self) { a in let p = Mushaf.shared.place(a); Text(verbatim: "\(Mushaf.shared.surahs[p.surah - 1].name) \(p.ayah)").tag(a) } }
    }
}

struct VoicePanel: View {
    let surah: Int
    @ObservedObject private var store = QuranStore.shared
    @ObservedObject private var reciter = Reciter.shared
    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let d = reciter.download { HStack { Text(tr("ننزّل سورة \(Mushaf.shared.surahs[d.surah - 1].name)")); Spacer(); ProgressView(value: d.done).frame(width: 90) } }
                    else if reciter.saved(surah) { Label(tr("سورة \(Mushaf.shared.surahs[surah - 1].name) محفوظة على جهازك"), systemImage: "checkmark.circle.fill").foregroundStyle(.secondary) }
                    else { Button { reciter.save(surah) } label: { Label(tr("نزّل سورة \(Mushaf.shared.surahs[surah - 1].name) للسماع بدون إنترنت"), systemImage: "arrow.down.circle") } }
                }
                Section(tr("القارئ")) {
                    ForEach(Voice.all) { v in
                        Button { store.data.reciter = v.id; if reciter.ayah != nil { reciter.restart() } } label: {
                            HStack { VStack(alignment: .leading, spacing: 2) { Text(v.name).foregroundStyle(Color.primary); Text(v.style).font(.footnote).foregroundStyle(.secondary) }; Spacer(); if store.data.reciter == v.id { Image(systemName: "checkmark").foregroundStyle(.tint) } }
                        }
                    }
                }
            }
            .navigationTitle(tr("التلاوة")).navigationBarTitleDisplayMode(.inline)
        }
    }
}
