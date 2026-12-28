import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var nafis = Nafis.shared
    @State private var denied = false
    @State private var pay = false

    var body: some View {
        NavigationStack {
            Form {
                Section { Button { pay = true } label: { HStack(spacing: 14) { HStack(spacing: -8) { ForEach(Stone.allCases) { GemIcon(stone: $0, lit: true, size: 34).frame(width: 24, height: 28) } }; NameMark(pro: true, size: 21, tint: model.stone.tint); Spacer(); Text(nafis.active ? "مفتوحة" : "شف الميزات").font(.subheadline).foregroundStyle(.secondary) } } }
                Section("المواقيت") {
                    Button { model.locate() } label: { HStack { Label("استخدم موقعي", systemImage: "location.fill"); Spacer(); if model.locating { ProgressView() } } }
                    if let n = model.locationNote { Text(n).font(.footnote).foregroundStyle(.secondary) }
                    NavigationLink { CityPicker() } label: { LabeledContent("المدينة", value: model.prefs.place.name) }
                    Picker("طريقة الحساب", selection: $model.prefs.method) { ForEach(Method.allCases) { Text($0.name).tag($0) } }
                    Picker("العصر", selection: $model.prefs.hanafi) { Text("الجمهور").tag(false); Text("الحنفي").tag(true) }
                    Picker("تعديل الهجري", selection: $model.prefs.hijriShift) { Text("ناقص يوم").tag(-1); Text("بدون").tag(0); Text("زايد يوم").tag(1) }
                }
                Section {
                    NavigationLink { AlertsView() } label: { LabeledContent("الأذان والإقامة", value: AlertsView.summary(model.prefs)) }
                    toggle("أذكار الصباح", \.notifyMorning); if model.prefs.notifyMorning { time("وقت الصباح", \.morningAt) }
                    toggle("أذكار المساء", \.notifyEvening); if model.prefs.notifyEvening { time("وقت المساء", \.eveningAt) }
                    toggle("أذكار النوم", \.notifySleep); if model.prefs.notifySleep { time("وقت النوم", \.sleepAt) }
                    toggle("سورة الكهف يوم الجمعة", \.notifyKahf)
                    toggle("تذكير وردك من القرآن", \.notifyQuran)
                } header: { Text("التنبيهات") } footer: {
                    if denied { Text("التنبيهات مقفلة للتطبيق. فعّلها من إعدادات الآيفون ثم ارجع.") }
                    else { Text("تذكير القرآن يتعلّم الوقت اللي تقرأ فيه عادة، ويجيك فيه.") }
                }
                Section("الحجر") {
                    HStack(spacing: 0) {
                        stoneButton(nil)
                        ForEach(Stone.allCases) { stoneButton($0) }
                    }
                    .buttonStyle(.plain)
                    Text(model.prefs.fixedStone == nil ? "يتبدّل مع كل صلاة" : model.prefs.fixedStone!.name).font(.subheadline).foregroundStyle(.secondary)
                }
                Section {
                    toggle("اليوم الهجري على الأيقونة", \.hijriBadge)
                    NavigationLink("أيقونة التطبيق") { IconsView().navigationTitle("أيقونة التطبيق") }
                } header: { Text("شاشة الجوال") } footer: { Text("رقم صغير على أيقونة نَظْم يتبدّل كل ليلة، بدون أي تنبيه.") }
                Section {
                    Picker("اللغة", selection: Binding(get: { Lang.chosen }, set: { Lang.chosen = $0; model.refresh(force: true); Notifier.reschedule(model.prefs) })) { Text("حسب الجهاز").tag(Lang?.none); ForEach(Lang.allCases) { Text(verbatim: $0.name).tag(Lang?.some($0)) } }
                    NavigationLink { SyncView().navigationTitle("المزامنة والنسخ").navigationBarTitleDisplayMode(.inline) } label: { Label("المزامنة والنسخ", systemImage: "arrow.triangle.2.circlepath.icloud") }
                }
                Section("القراءة والإحساس") {
                    VStack(alignment: .leading) {
                        Text("سُبْحَانَ اللَّهِ وَبِحَمْدِهِ").font(.dhikr(model.prefs.fontSize)).frame(maxWidth: .infinity)
                        Slider(value: $model.prefs.fontSize, in: 20...46, step: 1) { Text("حجم الخط") }
                    }
                    Toggle("اهتزاز مع كل خرزة", isOn: $model.prefs.haptics)
                    Toggle("صوت الخرز", isOn: $model.prefs.sound)
                }
                Section {
                    LabeledContent("الأذكار", value: "حصن المسلم")
                    LabeledContent("المصحف", value: "رواية حفص عن عاصم")
                    NavigationLink("المصادر والتراخيص") { SourcesView() }
                } header: { Text("عن نَظْم") } footer: {
                    HStack(spacing: 6) { Text("برمجة وتطوير").foregroundStyle(.secondary); Text("·"); Text("منصة كون").fontWeight(.semibold).foregroundStyle(.white) }
                        .font(.footnote).frame(maxWidth: .infinity).padding(.top, 22)
                }
            }
            .navigationTitle("الإعدادات").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } } }
            .sheet(isPresented: $pay) { NafisView().modifier(SheetLook(dark: true, tint: model.stone.tint)) }
        }
    }

    private func toggle(_ t: String, _ k: WritableKeyPath<Prefs, Bool>) -> some View {
        Toggle(t, isOn: Binding(get: { model.prefs[keyPath: k] }, set: { on in
            if !on { model.prefs[keyPath: k] = false; return }
            Task { if await Notifier.ask() { model.prefs[keyPath: k] = true; denied = false } else { denied = true; model.objectWillChange.send() } }
        }))
    }
    private func time(_ t: String, _ k: WritableKeyPath<Prefs, Int>) -> some View {
        DatePicker(t, selection: Binding(get: { Calendar.current.date(bySettingHour: model.prefs[keyPath: k] / 60, minute: model.prefs[keyPath: k] % 60, second: 0, of: Date()) ?? Date() },
                                         set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); model.prefs[keyPath: k] = (c.hour ?? 0) * 60 + (c.minute ?? 0) }), displayedComponents: .hourAndMinute)
    }
    private func stoneButton(_ s: Stone?) -> some View {
        let on = model.prefs.fixedStone == s
        return Button { model.prefs.fixedStone = s } label: {
            Group {
                if let s { GemIcon(stone: s, lit: on, size: on ? 52 : 38, says: s.name) } else { Image(systemName: "clock.arrow.2.circlepath").font(.title3).foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)) }
            }
            .frame(maxWidth: .infinity).frame(height: 54).contentShape(Rectangle())
        }
        .accessibilityLabel(s?.name ?? "تلقائي").accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct CityPicker: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var q = ""
    var body: some View {
        List(Place.cities.filter { q.isEmpty || Library.plain($0.name).contains(Library.plain(q)) }, id: \.self) { p in
            Button { model.prefs.place = p; model.prefs.placeChosen = true; dismiss() } label: {
                HStack { Text(p.name).foregroundStyle(.white); Spacer(); if p.name == model.prefs.place.name { Image(systemName: "checkmark").foregroundStyle(.tint) } }
            }
        }
        .searchable(text: $q, prompt: "ابحث عن مدينة").navigationTitle("المدينة")
    }
}

struct SourcesView: View {
    var body: some View {
        List {
            Section("النصوص") {
                Text("الأذكار: كتاب حصن المسلم للشيخ سعيد بن علي بن وهف القحطاني رحمه الله، عن Hisn-Muslim-Json و hisn_almuslim_json و Morning-And-Evening-Adhkar-DB (MIT).")
                Text("الأحاديث والتخريج: صحيح البخاري ومسلم والسنن الأربع، عن hadith-api لـ Fawaz Ahmed.")
                Text("المصحف: مصحف المدينة برواية حفص، مجمع الملك فهد لطباعة المصحف الشريف.")
                Text("التفسير: التفسير الميسر، مجمع الملك فهد. ومعاني الكلمات: السراج في بيان غريب القرآن للشيخ محمد الخضيري.")
            }
            Section("الصوت") {
                Text("التلاوات: everyayah.com. وتوقيت الكلمات: quran-align لـ Colin Fair (CC BY 4.0).")
                Text("التسميع والاختبار و«وش هالآية؟»: نموذج Tilawa للتعرّف على التلاوة (MIT)، ويشتغل على جهازك بدون ما يرسل صوتك.")
            }
            Section("الخطوط") {
                Text("خط حفص وخط صفحات المصحف QCF4: مجمع الملك فهد لطباعة المصحف الشريف، جميع الحقوق محفوظة للمجمع.")
                Text("Amiri، وخط ودجت شاشة القفل (مبني على Alexandria): رخصة SIL Open Font License 1.1.")
            }
            Section("المواقيت") { Text("Adhan Swift من Batoul Apps (MIT).") }
            Section { Text("إذا لاحظت خطأ في نص، بلّغنا عشان نصححه.").foregroundStyle(.secondary) }
        }
        .font(.subheadline).navigationTitle("المصادر والتراخيص").navigationBarTitleDisplayMode(.inline)
    }
}
