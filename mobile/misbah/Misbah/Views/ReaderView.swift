import SwiftUI

/// قراءة الأذكار: النص فوق، والمسبحة تحت بعدد التكرار. اضغط بأي مكان أو اسحب الخرزة
struct ReaderView: View {
    let category: DhikrCategory
    var modal = false
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var counts: [Int: Int] = [:]
    @State private var scene = StrandScene(.horizontal)
    @State private var forward = true
    @State private var finished = false
    @State private var share: String?
    @State private var advance: Task<Void, Never>?
    @State private var solo = SoloScene()
    @State private var card: ShareCard.Content?
    @State private var mushaf: MushafStart?
    @State private var pay = false
    @StateObject private var voice = VoiceNotes()
    @ObservedObject private var nafis = Nafis.shared

    private var item: Dhikr { category.i[index] }
    private var count: Int { counts[index] ?? 0 }
    private var clip: String { "\(category.id)-\(index)" }

    var body: some View {
        ZStack {
            Backdrop(stone: model.stone, center: UnitPoint(x: 0.5, y: 0.95), strength: 1.2)
            if finished { ending } else { reading }
        }
        .navigationTitle(category.n)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if modal { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(tr("إغلاق")) } }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { model.toggleFavorite(category.id) } label: { Label(model.isFavorite(category.id) ? tr("إزالة من المفضلة") : tr("إضافة للمفضلة"), systemImage: model.isFavorite(category.id) ? "heart.slash" : "heart") }
                    Button { UIPasteboard.general.string = Library.shared.copyText(item) } label: { Label(tr("نسخ الذكر"), systemImage: "doc.on.doc") }
                    Button { share = Library.shared.copyText(item) } label: { Label(tr("مشاركة"), systemImage: "square.and.arrow.up") }
                    Button { card = .text(cardText, item.q == nil ? (item.s ?? category.n) : (item.q?.first.flatMap { Library.shared.quranPart($0)?.title } ?? ""), item.t == nil) } label: { Label(tr("بطاقة صورة"), systemImage: "photo") }
                    if let a = ayah { Button { mushaf = MushafStart(page: Mushaf.shared.page(ofAyah: a), ayah: a) } label: { Label(tr("افتح في المصحف"), systemImage: "book") } }
                    Section(tr("صوتك")) {
                        Button { if nafis.active { voice.record(clip) } else { pay = true } } label: { Label(voice.recording ? tr("أوقف التسجيل") : (voice.has(clip) ? tr("سجّل من جديد") : tr("سجّل الذكر بصوتك")), systemImage: voice.recording ? "stop.circle" : "mic") }
                        if voice.has(clip) && !voice.recording { Button(role: .destructive) { voice.delete(clip) } label: { Label(tr("احذف التسجيل"), systemImage: "trash") } }
                    }
                    Section(tr("حجم الخط")) {
                        Button { model.prefs.fontSize = min(46, model.prefs.fontSize + 3) } label: { Label(tr("أكبر"), systemImage: "textformat.size.larger") }
                        Button { model.prefs.fontSize = max(20, model.prefs.fontSize - 3) } label: { Label(tr("أصغر"), systemImage: "textformat.size.smaller") }
                    }
                } label: { Image(systemName: "ellipsis") }.accessibilityLabel(tr("خيارات"))
            }
        }
        .sheet(isPresented: Binding(get: { share != nil }, set: { if !$0 { share = nil } })) { ShareItem(text: share ?? "").presentationDetents([.medium, .large]) }
        .sheet(item: $card) { CardMaker(content: $0).modifier(SheetLook(dark: true, tint: model.stone.tint)) }
        .sheet(isPresented: $pay) { NafisView().modifier(SheetLook(dark: true, tint: model.stone.tint)) }
        .fullScreenCover(item: $mushaf) { MushafScreen(start: $0).environmentObject(model).spoken() }
        .onAppear {
            if category.i.indices.contains(model.openAt) { index = model.openAt }; model.openAt = 0
            UIApplicationIdle.hold(true)
            scene.material = model.stone.material; solo.material = model.stone.material; Feel.shared.ready()
            scene.onCount = { n in counted(n) }
            if RootView.shot == "ayah" { index = 0 } else if RootView.shot == "reader" { index = min(5, category.i.count - 1); counts[index] = 0 }
            if let i = ProcessInfo.processInfo.environment["MISBAH_INDEX"].flatMap(Int.init), RootView.shot != nil { index = min(i, category.i.count - 1); counts[index] = item.c / 2 }
            if RootView.shot == "done" { finished = true }
            scene.set(count: count, total: item.c)
        }
        .onDisappear { UIApplicationIdle.hold(false); advance?.cancel(); voice.stop() }
    }

    // MARK: القراءة
    private var reading: some View {
        VStack(spacing: 0) {
            progressBar.padding(.horizontal, 24).padding(.top, 6)
            GeometryReader { g in
                ScrollView(showsIndicators: false) {
                    DhikrText(item: item, size: model.prefs.fontSize, ref: index == category.i.count - 1 ? category.ref : nil)
                        .padding(.horizontal, 26).padding(.vertical, 24)
                        .frame(maxWidth: .infinity, minHeight: g.size.height)
                        .contentShape(Rectangle())
                        .onTapGesture { scene.tap() }
                }
                .id(index)
                .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity), removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
            }
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.04), .init(color: .black, location: 0.94), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { v in
                guard abs(v.translation.width) > 70, abs(v.translation.width) > abs(v.translation.height) * 1.6 else { return }
                go(v.translation.width * Lang.flow > 0 ? 1 : -1)
            })
            if voice.recording || voice.has(clip) || voice.note != nil { voiceBar }
            strand
        }
    }
    private var voiceBar: some View {
        HStack(spacing: 10) {
            if voice.recording { Image(systemName: "waveform").foregroundStyle(.red).pulsing(); Text(tr("نسجّل صوتك")); Button(tr("تم")) { voice.record(clip) }.fontWeight(.semibold) }
            else if let n = voice.note { Text(n) }
            else { Button { voice.play(clip) } label: { Label(voice.playing ? tr("أوقف") : tr("اسمع صوتك"), systemImage: voice.playing ? "stop.fill" : "play.fill") } }
        }
        .font(.subheadline).padding(.vertical, 8)
    }
    private var ayah: Int? {
        guard let p = item.q?.first?.split(separator: ":"), let s = Int(p[0]), (1...114).contains(s) else { return nil }
        return Mushaf.shared.index(s, p.count == 1 ? 1 : Int(p[1].split(separator: "-")[0]) ?? 1)
    }
    private var cardText: String { item.t ?? (item.q?.first.flatMap { Library.shared.quranPart($0) }?.verses.map(\.1).joined(separator: " ") ?? "") }

    private var progressBar: some View {
        HStack(spacing: 12) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.10))
                    Capsule().fill(model.stone.tint).frame(width: max(4, g.size.width * CGFloat(index) / CGFloat(max(1, category.i.count))))
                }
            }
            .frame(height: 4)
            Text(tr("\(index + 1) من \(category.i.count)")).font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(.secondary)
        }
        .animation(.easeOut(duration: 0.3), value: index)
        .accessibilityElement(children: .ignore).accessibilityLabel(tr("الذكر \(index + 1) من \(category.i.count)"))
    }

    private var strand: some View {
        ZStack(alignment: .top) {
            GemView(scene: scene).frame(height: 190)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(count)").font(.system(size: 40, weight: .semibold, design: .rounded)).monospacedDigit().numberRoll(count).foregroundStyle(count >= item.c ? model.stone.tint : .white)
                Text(tr("من \(item.c)")).font(.headline).foregroundStyle(.secondary)
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 6).onChanged { scene.drag($0.translation) }.onEnded { _ in scene.release() })
        .onTapGesture { scene.tap() }
        .accessibilityElement().accessibilityLabel(tr("العداد")).accessibilityValue(tr("\(count) من \(item.c)")).accessibilityAddTraits(.isButton)
        .accessibilityAction { scene.tap() }
    }

    private func counted(_ n: Int) {
        counts[index] = n
        Feel.shared.bead(model.prefs)
        guard n >= item.c else { return }
        if item.c > 1 { Feel.shared.milestone(model.prefs) }
        advance?.cancel()
        advance = Task { try? await Task.sleep(nanoseconds: 480_000_000); if !Task.isCancelled { go(1) } }
    }

    private func go(_ d: Int) {
        advance?.cancel(); voice.stop(); voice.note = nil
        let n = index + d
        guard n >= 0 else { return }
        if n >= category.i.count {
            // يُحسب الورد مكتمل فقط إذا انقرت كل الأذكار بعددها
            if category.i.indices.allSatisfy({ (counts[$0] ?? 0) >= category.i[$0].c }) {
                model.finished(category.id); Feel.shared.done(model.prefs)
                withAnimation(.easeInOut(duration: 0.5)) { finished = true }
            } else if let miss = category.i.indices.first(where: { (counts[$0] ?? 0) < category.i[$0].c }), miss != index {
                move(to: miss, forward: false)
            }
            return
        }
        move(to: n, forward: d > 0)
    }
    private func move(to n: Int, forward f: Bool) {
        forward = f
        withAnimation(.spring(response: 0.42, dampingFraction: 0.88)) { index = n }
        scene.set(count: counts[n] ?? 0, total: category.i[n].c)
    }

    // MARK: الختام
    private var ending: some View {
        VStack(spacing: 14) {
            Spacer()
            GemView(scene: solo).frame(height: 400).padding(.vertical, -50)
            Text(tr("تقبّل الله")).font(.mark(46)).foregroundStyle(model.stone.tint)
            Text(tr("ختمت \(category.n)")).font(.title3.weight(.medium))
            if AppModel.full(model.today), model.streak > 1 { Text(tr("\(Fmt.days(model.streak)) متواصلة")).font(.subheadline).foregroundStyle(.secondary) }
            Spacer()
            Button { dismiss() } label: { Text(tr("تم")).font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity) }.mainButton().padding(.horizontal, 28)
            Button(tr("إعادة من البداية")) { counts = [:]; index = 0; scene.set(count: 0, total: item.c); withAnimation { finished = false } }.font(.subheadline).padding(.vertical, 10)
        }
        .padding(.bottom, 12)
        .transition(.opacity)
    }
}

struct DhikrText: View {
    let item: Dhikr
    let size: Double
    var ref: [String]?
    @State private var sources = false

    var body: some View {
        VStack(spacing: 22) {
            if let n = item.note { Text(tr(data: n)).font(.subheadline.weight(.medium)).foregroundStyle(.secondary).multilineTextAlignment(.center) }
            if let t = item.t {
                Text(t).font(.dhikr(t.count < 60 ? size * 1.35 : size)).arabic().lineSpacing(size * 0.42).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(item.q ?? [], id: \.self) { r in
                if let p = Library.shared.quranPart(r) {
                    VStack(spacing: 10) {
                        Text(p.title).font(.footnote.weight(.semibold)).foregroundStyle(.tint)
                        if p.basmala { Text(Library.basmala).font(.mushaf(size * 0.9)).arabic().foregroundStyle(.secondary) }
                        ayat(p).font(.mushaf(size * 1.02)).arabic().lineSpacing(size * 0.5).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if let f = item.f, !f.isEmpty { Text(f).font(.subheadline).foregroundStyle(.secondary).lineSpacing(5).multilineTextAlignment(.center) }
            if item.s != nil || ref != nil {
                Button { withAnimation(.easeOut(duration: 0.2)) { sources.toggle() } } label: { Label(tr("التخريج"), systemImage: sources ? "chevron.up" : "chevron.down").font(.footnote.weight(.medium)) }
                if sources { Text(item.s ?? ref!.joined(separator: "\n")).font(.footnote).foregroundStyle(.secondary).lineSpacing(4).multilineTextAlignment(.center) }
            }
        }
    }
    private func ayat(_ p: Library.QuranPart) -> Text {
        p.verses.reduce(Text("")) { $0 + Text($1.1 + " ") + Text(Library.ayahMark($1.0) + " ").foregroundColor(.white.opacity(0.55)) }
    }
}
