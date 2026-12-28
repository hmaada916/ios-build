import SwiftUI

/// تنبيهات الصلاة: قبل الأذان، والأذان، والإقامة. وفوقها التنبيه نفسه زي ما بيوصلك، تقلّبه بيدك
struct AlertsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var kind = AdhanTexts.Kind.at
    @State private var turn = 0
    @State private var pull: CGFloat = 0
    @State private var denied = false
    @State private var sent = false
    private var tz: TimeZone { model.prefs.place.timeZone }

    static func summary(_ p: Prefs) -> String {
        switch (p.notifyPrayers, p.notifyIqama) { case (true, true): return tr("الأذان والإقامة"); case (true, false): return tr("الأذان"); case (false, true): return tr("الإقامة"); default: return tr("مقفلة") }
    }
    /// الصلاة الجاية هي اللي ينعرض تنبيهها
    private var next: (Salah, Date) { model.moment.map { ($0.next, $0.nextTime) } ?? (.maghrib, Date()) }
    private var item: Notifier.Item {
        var p = model.prefs; if kind == .pre && p.remindBefore == 0 { p.remindBefore = 10 }
        return Notifier.item(kind, next.0, adhan: next.1, p, shift: turn)
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 16) {
                    card
                    Picker("", selection: $kind) { Text(tr("قبل الأذان")).tag(AdhanTexts.Kind.pre); Text(tr("الأذان")).tag(AdhanTexts.Kind.at); Text(tr("الإقامة")).tag(AdhanTexts.Kind.iqama) }.pickerStyle(.segmented)
                    Button { Task { if await Notifier.ask() { denied = false; Notifier.test(item); withAnimation { sent = true } } else { denied = true } } } label: { Label(tr("جرّب التنبيه"), systemImage: "bell.and.waves.left.and.right.fill").font(.subheadline.weight(.semibold)) }.quietButton()
                    if denied { Text(tr("التنبيهات مقفلة للتطبيق. فعّلها من إعدادات الآيفون ثم ارجع.")).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                    else if sent { Text(tr("يوصلك بعد 5 ثواني. اقفل الشاشة عشان تشوفه مثل ما بيجيك.")).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                }
                .frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: 2, bottom: 0, trailing: 2)).listRowSeparator(.hidden)

            Section {
                AlertToggle(title: tr("الأذان"), key: \.notifyPrayers, denied: $denied)
                if model.prefs.notifyPrayers {
                    Picker(tr("تنبيه قبل الأذان"), selection: $model.prefs.remindBefore) { Text(tr("بدون")).tag(0); ForEach([5, 10, 15, 20, 30], id: \.self) { Text(Notifier.minutes($0)).tag($0) } }
                }
                Toggle(tr("دعاء مع كل تنبيه"), isOn: $model.prefs.notifyDua)
            } footer: { Text(tr("يتبدّل مع كل صلاة: أدعية من القرآن والسنة، وأحاديث عن الصلاة بمصدرها.")) }
            .row()

            Section {
                AlertToggle(title: tr("الإقامة"), key: \.notifyIqama, denied: $denied)
                if model.prefs.notifyIqama {
                    Picker(tr("ينبهك قبلها"), selection: $model.prefs.iqamaBefore) { Text(tr("وقتها")).tag(0); ForEach([3, 5, 10], id: \.self) { Text(Notifier.minutes($0)).tag($0) } }
                    ForEach(Salah.allCases) { s in gap(s) }
                }
            } footer: { Text(tr("كل مسجد له وقته، فعدّلها على مسجدك. والجمعة بدون تنبيه إقامة لأنها بعد الخطبة.")) }
            .row()
        }
        .scrollContentBackground(.hidden)
        .background(Backdrop(stone: next.0.stone, center: .top))
        .navigationTitle(tr("الأذان والإقامة")).navigationBarTitleDisplayMode(.inline)
        .onAppear { if RootView.shot == "alerts" { model.prefs.notifyPrayers = true; model.prefs.notifyIqama = true; model.prefs.remindBefore = 10; if let k = ProcessInfo.processInfo.environment["MISBAH_CAT"].flatMap(AdhanTexts.Kind.init(rawValue:)) { kind = k } } }
    }

    private func gap(_ s: Salah) -> some View {
        Stepper(value: Binding(get: { model.prefs.iqama[s.rawValue] }, set: { model.prefs.iqama[s.rawValue] = $0 }), in: 1...90) {
            HStack(spacing: 12) {
                GemIcon(stone: s.stone, lit: true, size: 38).frame(width: 28, height: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.name).font(.body.weight(.medium))
                    Text(verbatim: tr("بعد الأذان بـ \(Notifier.minutes(model.prefs.iqama[s.rawValue]))") + (model.moment.map { "، \(Fmt.time($0.today[s].addingTimeInterval(60 * Double(model.prefs.iqama[s.rawValue])), tz))" } ?? "")).font(.footnote).monospacedDigit().foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
        }
        .accessibilityIdentifier("iqama-\(s.rawValue)")
    }

    /// التنبيه: اسحبه يمين أو يسار ويجي اللي بعده
    private var card: some View {
        let i = item, st = next.0.stone
        return ZStack {
            Ellipse().fill(st.tint.opacity(0.30)).blur(radius: 50).frame(height: 120).offset(y: 14).allowsHitTesting(false)
            HStack(alignment: .top, spacing: 12) {
                GemIcon(stone: st, lit: true, size: 60).frame(width: 40, height: 44)
                VStack(alignment: .leading, spacing: 4) {
                    HStack { Text(i.title).font(.headline).foregroundStyle(.white); Spacer(); Text(tr("الآن")).font(.footnote).foregroundStyle(.secondary) }
                    Text(i.body).font(.subheadline).foregroundStyle(.white.opacity(0.88)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .topLeading).glassPanel(24)
            .id("\(kind.rawValue)-\(turn)").transition(.opacity.combined(with: .scale(scale: 0.96)))
            .offset(x: pull).rotationEffect(.degrees(Double(pull) / 34)).opacity(1 - min(0.5, Double(abs(pull)) / 340))
        }
        .frame(minHeight: 170).contentShape(Rectangle())
        .onTapGesture { flip(1) }
        .gesture(DragGesture(minimumDistance: 14)
            .onChanged { v in if abs(v.translation.width) > abs(v.translation.height) { pull = v.translation.width } }
            .onEnded { v in
                if abs(v.predictedEndTranslation.width) > 110 { flip(v.translation.width * Lang.flow > 0 ? 1 : -1) }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.68)) { pull = 0 }
            })
        .accessibilityElement(children: .combine).accessibilityIdentifier("preview").accessibilityHint(tr("اضغط مرتين للدعاء التالي"))
        .accessibilityAdjustableAction { flip($0 == .increment ? 1 : -1) }
    }
    private func flip(_ d: Int) { UISelectionFeedbackGenerator().selectionChanged(); withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { turn += d } }
}

/// مفتاح تنبيه: يطلب الإذن أول مرة، وإذا انرفض يرجع مقفل
struct AlertToggle: View {
    let title: String, key: WritableKeyPath<Prefs, Bool>
    @Binding var denied: Bool
    @EnvironmentObject private var model: AppModel
    var body: some View {
        Toggle(title, isOn: Binding(get: { model.prefs[keyPath: key] }, set: { on in
            if !on { model.prefs[keyPath: key] = false; return }
            Task { if await Notifier.ask() { model.prefs[keyPath: key] = true; denied = false } else { denied = true; model.objectWillChange.send() } }
        }))
    }
}
