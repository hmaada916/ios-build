import SwiftUI

struct TasbihView: View { var body: some View { NavigationStack { TasbihCore() } } }

struct TasbihCore: View {
    var inside = false
    @EnvironmentObject var model: AppModel
    @ObservedObject private var nafis = Nafis.shared
    @StateObject private var voice = VoiceCounter()
    @State private var pay = false
    @State private var scene = StrandScene(.vertical)
    @State private var count = 0
    @State private var phrase = 0
    @State private var picking = false
    @State private var confirmReset = false

    private var current: Phrase { model.prefs.phrases.indices.contains(phrase) ? model.prefs.phrases[phrase] : Phrase(text: "سُبْحَانَ اللَّهِ", target: 33) }
    private var inRound: Int { count == 0 ? 0 : (count - 1) % current.target + 1 }
    private var rounds: Int { count / current.target }

    var body: some View {
        ZStack {
            Backdrop(stone: model.stone, center: UnitPoint(x: 0.7, y: 0.65), strength: 1.1)
            GemView(scene: scene).ignoresSafeArea()
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0.06), .init(color: .black, location: 0.2), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(current.text).font(.dhikr(current.text.count > 26 ? 25 : 32)).arabic().lineSpacing(8).fixedSize(horizontal: false, vertical: true)
                    Text("\(inRound)").font(.system(size: 104, weight: .semibold, design: .rounded)).monospacedDigit().numberRoll(inRound).lineLimit(1).minimumScaleFactor(0.5)
                        .foregroundStyle(inRound == current.target ? model.stone.tint : .white)
                    Text(tr("من \(current.target)")).font(.title3.weight(.medium)).foregroundStyle(.secondary)
                    if rounds > 0 { Text(rounds == 1 ? tr("دورة كاملة") : (rounds == 2 ? tr("دورتان") : (rounds <= 10 ? tr("\(rounds) دورات") : tr("\(rounds) دورة")))).font(.subheadline).foregroundStyle(model.stone.tint) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: UIScreen.main.bounds.width * 0.50)
            }
            .padding(.leading, 24)
            .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 6).onChanged { scene.drag($0.translation) }.onEnded { _ in scene.release() })
        .onTapGesture { scene.tap() }
        .accessibilityElement(children: .ignore).accessibilityLabel(current.text).accessibilityValue(tr("\(inRound) من \(current.target)")).accessibilityAddTraits(.isButton).accessibilityAction { scene.tap() }
        .overlay(alignment: .bottomLeading) { mic }
        .navigationTitle(tr("السبحة")).navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .solidTabBar()
        .toolbar {
            ToolbarItem(placement: inside ? .navigationBarTrailing : .navigationBarLeading) { Button { picking = true } label: { Image(systemName: "list.bullet") }.accessibilityLabel(tr("اختر الذكر")) }
            ToolbarItem(placement: .navigationBarTrailing) { Button { confirmReset = true } label: { Image(systemName: "arrow.counterclockwise") }.disabled(count == 0).accessibilityLabel(tr("تصفير")) }
        }
        .confirmationDialog(tr("تصفير العداد؟"), isPresented: $confirmReset, titleVisibility: .visible) { Button(tr("تصفير"), role: .destructive) { reset() } }
        .sheet(isPresented: $picking) {
            PhrasePicker(selected: $phrase) { reset() }.environmentObject(model).spoken().preferredColorScheme(.dark).tint(model.stone.tint).presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $pay) { NafisView().modifier(SheetLook(dark: true, tint: model.stone.tint)) }
        .onDisappear { if voice.on { voice.stop() } }
        .onAppear {
            voice.hit = { scene.tap() }
            Feel.shared.ready(); scene.material = model.stone.material; scene.group = current.target
            scene.onCount = { n in
                count = n; model.addTasbih(); Feel.shared.bead(model.prefs)
                if n % current.target == 0 { Feel.shared.done(model.prefs) }
            }
            if RootView.shot == "tasbih" { count = 21; scene.set(count: 21, total: nil) }
        }
        .onChange(of: model.stone) { scene.material = $0.material }
    }
    private var mic: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let n = voice.note { Text(n).font(.footnote).foregroundStyle(.secondary).frame(width: 190, alignment: .leading) }
            Button { if nafis.active { voice.toggle(current.text) } else { pay = true } } label: {
                HStack(spacing: 8) { Image(systemName: voice.on ? "waveform" : "mic.fill").pulsing(voice.on); Text(voice.on ? tr("أسمعك، سبّح") : tr("سبّح بصوتك")) }.font(.subheadline.weight(.semibold))
            }
            .quietButton()
        }
        .padding(.leading, 22).padding(.bottom, 22)
    }
    private func reset() { if voice.on { voice.stop() }; count = 0; scene.group = current.target; scene.set(count: 0, total: nil) }
}

struct PhrasePicker: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Binding var selected: Int
    var changed: () -> Void
    @State private var adding = false
    @State private var text = ""
    @State private var target = 33

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Array(model.prefs.phrases.enumerated()), id: \.element.id) { i, p in
                        Button { selected = i; changed(); dismiss() } label: {
                            HStack {
                                Text(p.text).font(.dhikr(22)).arabic().foregroundStyle(.white)
                                Spacer()
                                Text("\(p.target)").font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                                if i == selected { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }
                        }
                    }
                    .onDelete { s in if model.prefs.phrases.count > s.count { model.prefs.phrases.remove(atOffsets: s); selected = 0; changed() } }
                } footer: { Text(tr("سبّحت \(model.totalTasbih) تسبيحة منذ بدأت.")) }
                if adding {
                    Section(tr("ذكر جديد")) {
                        TextField(tr("نص الذكر"), text: $text)
                        Stepper(tr("العدد: \(target)"), value: $target, in: 1...1000)
                        Button(tr("إضافة")) {
                            model.prefs.phrases.append(Phrase(text: text.trimmingCharacters(in: .whitespacesAndNewlines), target: target)); text = ""; adding = false
                        }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .navigationTitle(tr("اختر الذكر")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("إغلاق")) { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button { withAnimation { adding.toggle() } } label: { Image(systemName: "plus") }.accessibilityLabel(tr("أضف ذكرًا")) }
            }
        }
    }
}
