import SwiftUI

// MARK: أذكاري
struct OwnView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var nafis = Nafis.shared
    @State private var edit: OwnDhikr?
    @State private var pay = false
    var body: some View {
        List {
            if model.prefs.own.isEmpty {
                VStack(spacing: 10) {
                    GemIcon(stone: .amber, lit: true, size: 110).frame(height: 96)
                    Text("ذكرك ودعاؤك بكلماتك").font(.title3.bold())
                    Text("اكتب أي دعاء أو ورد خاص فيك، وحدد عدده، ويصير له سبحة مثل باقي الأذكار.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 30).listRowBackground(Color.clear)
            } else {
                Section {
                    Button { model.go(Self.category(model.prefs.own)) } label: { Label { Text("ابدأ وردي") } icon: { Image(systemName: "play.fill").foregroundStyle(Stone.amber.tint) }.font(.headline) }.row()
                }
                Section {
                    ForEach(model.prefs.own) { d in
                        Button { edit = d } label: {
                            VStack(alignment: .leading, spacing: 6) { Text(d.text).font(.dhikr(22)).foregroundStyle(.white).lineLimit(3).lineSpacing(6); Text(Fmt.times(d.count)).font(.footnote).foregroundStyle(.secondary) }.padding(.vertical, 4)
                        }
                    }
                    .onDelete { model.prefs.own.remove(atOffsets: $0) }.onMove { model.prefs.own.move(fromOffsets: $0, toOffset: $1) }
                    .row()
                }
            }
            Section {
                Button { if model.prefs.own.count >= 5 && !nafis.active { pay = true } else { edit = OwnDhikr() } } label: { Label { Text("أضف ذكرًا") } icon: { Image(systemName: "plus").foregroundStyle(Stone.amber.tint) } }.row()
            } footer: { if !nafis.active { Text("المجاني: خمسة أذكار. ونَظْم برو بلا حد.") } }
        }
        .scrollContentBackground(.hidden).background(Backdrop(stone: .amber, center: .top))
        .toolbar { if model.prefs.own.count > 1 { EditButton() } }
        .sheet(item: $edit) { d in OwnEditor(item: d).modifier(SheetLook(dark: true, tint: Stone.amber.tint)) }
        .sheet(isPresented: $pay) { NafisView().modifier(SheetLook(dark: true, tint: model.stone.tint)) }
    }
    static func category(_ l: [OwnDhikr]) -> DhikrCategory {
        DhikrCategory(id: "own", g: "own", n: "وردي", ref: nil, i: l.map { Dhikr(c: $0.count, t: $0.text, q: nil, note: $0.note.isEmpty ? nil : $0.note, f: nil, s: nil) })
    }
}
struct OwnEditor: View {
    @State var item: OwnDhikr
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("النص") { TextField("اللهم…", text: $item.text, axis: .vertical).font(.dhikr(23)).lineLimit(4...12) }
                Section { Stepper("العدد: \(item.count)", value: $item.count, in: 1...1000); TextField("ملاحظة (اختياري)", text: $item.note) }
            }
            .navigationTitle(model.prefs.own.contains { $0.id == item.id } ? "تعديل" : "ذكر جديد").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        item.text = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
                        if let i = model.prefs.own.firstIndex(where: { $0.id == item.id }) { model.prefs.own[i] = item } else { model.prefs.own.append(item) }
                        dismiss()
                    }
                    .disabled(item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

// MARK: أحبابي
struct LovedView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var nafis = Nafis.shared
    @State private var adding = false
    @State private var pay = false
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Quote(id: "loved").padding(.bottom, 8)
                ForEach(model.prefs.loved) { p in person(p) }
                Button { if model.prefs.loved.count >= 2 && !nafis.active { pay = true } else { adding = true } } label: { Label("أضف شخصًا تدعي له", systemImage: "plus").font(.headline).foregroundStyle(.black) }.mainButton().padding(.top, 8)
                if !nafis.active { Text("المجاني: شخصان. ونَظْم برو بلا حد.").font(.footnote).foregroundStyle(.secondary) }
            }
            .padding(20)
        }
        .background(Backdrop(stone: .agate, center: .top))
        .sheet(isPresented: $adding) { LovedEditor(color: 1 + model.prefs.loved.count % 4).modifier(SheetLook(dark: true, tint: Stone.agate.tint)).presentationDetents([.medium]) }
        .sheet(isPresented: $pay) { NafisView().modifier(SheetLook(dark: true, tint: model.stone.tint)) }
    }
    private func person(_ p: Loved) -> some View {
        let k = model.key(model.now), on = p.days.contains(k), to = p.her ? "لها" : "له"
        return HStack(spacing: 14) {
            Button { if let i = model.prefs.loved.firstIndex(of: p) { if on { model.prefs.loved[i].days.remove(k) } else { model.prefs.loved[i].days.insert(k); Feel.shared.bead(model.prefs) } } } label: { GemIcon(stone: p.stone, lit: on, size: on ? 78 : 56, says: p.name).frame(width: 60, height: 60) }
                .buttonStyle(Press()).accessibilityLabel("دعيت لـ\(p.name) اليوم").accessibilityAddTraits(on ? .isSelected : [])
            VStack(alignment: .leading, spacing: 3) {
                Text(p.name).font(.title3.bold())
                Text(on ? "دعيت \(to) اليوم" : (p.passed ? (p.her ? "رحمها الله" : "رحمه الله") : "اضغط الحجر إذا دعيت \(to)")).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button { model.go(category(p)) } label: { Text("ادعُ \(to)").font(.subheadline.weight(.semibold)) }.quietButton()
        }
        .padding(14).panel()
        .contextMenu { Button(role: .destructive) { model.prefs.loved.removeAll { $0.id == p.id } } label: { Label("حذف", systemImage: "trash") } }
    }
    /// النصوص كما وردت بدون تغيير، والاسم بالعنوان بس
    private func category(_ p: Loved) -> DhikrCategory {
        let l = Library.shared
        if p.passed, let c = l.category("x-dead") { return DhikrCategory(id: "loved", g: "own", n: "الدعاء لـ\(p.name)", ref: nil, i: c.i) }
        let refs = ["14:41-41", "17:24:8-12", "59:10:6-23", "71:28:1-10", "40:7:14-27"]
        let i = (l.category("x-quran")?.i ?? []).filter { d in d.q?.first.map(refs.contains) ?? false }
        return DhikrCategory(id: "loved", g: "own", n: "الدعاء لـ\(p.name)", ref: nil, i: i.isEmpty ? (l.category("x-prophet")?.i ?? []) : i)
    }
}

struct LovedEditor: View {
    let color: Int
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var p = Loved()
    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("الاسم، مثل: أبوي", text: $p.name) }
                Section {
                    Picker("الدعاء", selection: $p.her) { Text("له").tag(false); Text("لها").tag(true) }.pickerStyle(.segmented)
                    Toggle(p.her ? "متوفاة" : "متوفى", isOn: $p.passed)
                }
            }
            .navigationTitle("من تدعي له؟").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") { p.name = p.name.trimmingCharacters(in: .whitespacesAndNewlines); p.stone = p.passed ? .moon : Stone.allCases[color]; model.prefs.loved.append(p); dismiss() }
                        .disabled(p.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

// MARK: الأدلة
struct GuideView: View {
    let ids: [String]
    let stone: Stone
    @EnvironmentObject private var model: AppModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                ForEach(ids.compactMap { i in Library.shared.guides.first { $0.id == i } }) { g in GuideBody(guide: g, stone: stone, title: ids.count > 1) }
            }
            .padding(20)
        }
        .background(Backdrop(stone: stone, center: .top))
    }
}
struct GuideBody: View {
    let guide: Guide, stone: Stone
    var title = false
    @EnvironmentObject private var model: AppModel
    private var steps: Bool { guide.id == "umrah" || guide.id == "hajj" }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if title { Text(guide.n).font(.title2.bold()) }
            ForEach(Array(guide.sec.enumerated()), id: \.offset) { k, s in
                VStack(alignment: .leading, spacing: 12) {
                    if !s.t.isEmpty { Text(s.t).font(.headline).foregroundStyle(stone.tint) }
                    ForEach(Array(s.i.enumerated()), id: \.offset) { n, i in item(i, steps && k == 0 ? n + 1 : nil, "g-\(guide.id)-\(k)-\(n)") }
                }
            }
        }
    }
    @ViewBuilder private func item(_ i: Guide.Item, _ n: Int?, _ key: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Button { model.toggle(key); Feel.shared.bead(model.prefs) } label: {
                ZStack { GemIcon(stone: stone, lit: model.has(key), size: model.has(key) ? 56 : 42); if let n { Text("\(n)").font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(.white).shadow(color: .black.opacity(0.7), radius: 2) } }.frame(width: 44, height: 44)
            }
            .buttonStyle(Press()).accessibilityLabel("تم: \(i.t)").accessibilityAddTraits(model.has(key) ? .isSelected : [])
            VStack(alignment: .leading, spacing: 8) {
                Text(i.t).font(.headline).padding(.top, 9)
                if let b = i.b { Text(b).font(.subheadline).foregroundStyle(.white.opacity(0.78)).lineSpacing(5).fixedSize(horizontal: false, vertical: true) }
                if let h = i.h { Text(h).font(.dhikr(21)).lineSpacing(8).fixedSize(horizontal: false, vertical: true) }
                if let s = i.s { Text(s).font(.footnote).foregroundStyle(.secondary) }
                if let c = i.cat { target(c) }
            }
            Spacer(minLength: 0)
        }
        .padding(16).panel(22)
    }
    @ViewBuilder private func target(_ c: String) -> some View {
        if c.hasPrefix("counter:") {
            NavigationLink { CounterView(sai: c.hasSuffix("sai")) } label: { Label(c.hasSuffix("sai") ? "عدّاد السعي" : "عدّاد الطواف", systemImage: "circle.dotted").font(.subheadline.weight(.semibold)) }.quietButton()
        } else {
            Button {
                if c.hasPrefix("surah:"), let n = Int(c.dropFirst(6)) { model.read(ayah: Mushaf.shared.index(n, 1)) } else { model.go(Library.shared.category(c)) }
            } label: { Label(c.hasPrefix("surah:") ? "اقرأ السورة" : (Library.shared.category(c)?.n ?? "اقرأ"), systemImage: "book").font(.subheadline.weight(.semibold)) }.quietButton()
        }
    }
}

/// سبعة أحجار على خاتم: كل شوط حجر ينوّر
struct CounterView: View {
    let sai: Bool
    @EnvironmentObject private var model: AppModel
    @State private var ring = RingScene(7, [Stone.moon.material])
    @State private var n = 0
    private let ends = ["الصفا إلى المروة", "المروة إلى الصفا"]
    var body: some View {
        VStack(spacing: 10) {
            Spacer(minLength: 0)
            ZStack {
                GemView(scene: ring).frame(height: 400)
                Text("\(n)").font(.system(size: 84, weight: .semibold, design: .rounded)).monospacedDigit().numberRoll(n).offset(y: -14).allowsHitTesting(false).accessibilityLabel("\(n) من 7")
            }
            Text(n >= 7 ? (sai ? "تم السعي. تقبّل الله." : "تم الطواف. تقبّل الله.") : (sai ? "الشوط \(n + 1): من \(ends[n % 2])" : "الشوط \(n + 1): من الحجر الأسود وإليه")).font(.title3.weight(.semibold)).multilineTextAlignment(.center)
            Text(n >= 7 ? "" : "اضغط بأي مكان إذا خلّصت الشوط.").font(.subheadline).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Button("تصفير") { n = 0; ring.fill(0) }.disabled(n == 0).padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        .onTapGesture { tap() }
        .gesture(DragGesture(minimumDistance: 10).onChanged { ring.drag($0.translation.width) }.onEnded { ring.release($0.predictedEndTranslation.width - $0.translation.width, back: true) })
        .background(Backdrop(stone: .moon, center: .center, strength: 1.3))
        .navigationTitle(sai ? "السعي" : "الطواف")
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction { tap() }
        .onAppear { ring.tilt = 0.55; ring.fill(n, animated: false); UIApplicationIdle.hold(true) }.onDisappear { UIApplicationIdle.hold(false) }
    }
    private func tap() { guard n < 7 else { return }; n += 1; ring.fill(n); Feel.shared.milestone(model.prefs); if n == 7 { Feel.shared.done(model.prefs) } }
}

// MARK: رمضان
struct RamadanView: View {
    @EnvironmentObject private var model: AppModel
    private var info: (days: Int, year: Int, today: Int?) {
        var h = Calendar(identifier: .islamicUmmAlQura); h.timeZone = model.prefs.place.timeZone
        let d = model.now.addingTimeInterval(86400 * Double(model.prefs.hijriShift)), c = h.dateComponents([.year, .month, .day], from: d)
        if c.month == 9 { return (0, c.year!, c.day) }
        return (Occasion.upcoming(model.now, model.prefs.place.timeZone).first { $0.name == "رمضان" }?.days ?? 0, c.month! < 9 ? c.year! : c.year! + 1, nil)
    }
    var body: some View {
        let x = info
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(spacing: 6) {
                    GemIcon(stone: .lapis, lit: true, size: 170).frame(height: 160)
                    Text(x.today == nil ? "\(x.days)" : "\(x.today!)").font(.system(size: 72, weight: .semibold, design: .rounded)).monospacedDigit()
                    Text(x.today == nil ? "يوم على رمضان \(String(x.year))" : "رمضان \(String(x.year))").font(.title3).foregroundStyle(.secondary)
                    if x.today != nil, let m = model.moment {
                        HStack(spacing: 28) { time("الإمساك والفجر", m.today[.fajr]); time("الإفطار", m.today[.maghrib]) }.padding(.top, 14)
                    }
                }
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 14) {
                    HStack { Text("صيامك").font(.title3.bold()); Spacer(); Text(verbatim: "\(model.prefs.fasted.filter { $0.hasPrefix("\(x.year)-") }.count) من 30").monospacedDigit().foregroundStyle(.secondary) }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 6), spacing: 6) {
                        ForEach(1...30, id: \.self) { d in
                            let k = "\(x.year)-\(d)", on = model.prefs.fasted.contains(k)
                            Button { if on { model.prefs.fasted.remove(k) } else { model.prefs.fasted.insert(k); Feel.shared.bead(model.prefs) } } label: {
                                ZStack { GemIcon(stone: .lapis, lit: on, size: on ? 60 : 44); Text("\(d)").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.white).shadow(color: .black.opacity(0.7), radius: 2) }.frame(height: 50).frame(maxWidth: .infinity)
                            }
                            .buttonStyle(Press()).accessibilityLabel("يوم \(d)").accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    Text("اضغط يومك إذا صمته، والأيام اللي ما نوّرت تعرف إن عليك قضاءها.").font(.footnote).foregroundStyle(.secondary)
                }
                .padding(18).panel()
                if let g = Library.shared.guides.first(where: { $0.id == "ramadan" }) { GuideBody(guide: g, stone: .lapis) }
            }
            .padding(20)
        }
        .background(Backdrop(stone: .lapis, center: .top, strength: 1.3))
    }
    private func time(_ t: String, _ d: Date) -> some View { VStack(spacing: 2) { Text(Fmt.full(d, model.prefs.place.timeZone)).font(.title2.weight(.semibold)).monospacedDigit(); Text(t).font(.footnote).foregroundStyle(.secondary) } }
}

// MARK: التقويم
struct CalendarView: View {
    @EnvironmentObject private var model: AppModel
    @State private var shift = 0
    @State private var date = Date()
    private var cal: Calendar { var h = Calendar(identifier: .islamicUmmAlQura); h.timeZone = model.prefs.place.timeZone; h.locale = Fmt.locale; return h }
    private var tz: TimeZone { model.prefs.place.timeZone }
    var body: some View {
        let m = HijriMonth(model.now, shift: shift, tz: tz)
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 14) {
                    HStack {
                        Button { move(-1) } label: { Image(systemName: "chevron.backward") }.quietButton().accessibilityLabel("الشهر السابق")
                        Spacer(); VStack(spacing: 2) { Text(m.name).font(.title2.bold()); Text(m.greg).font(.footnote).foregroundStyle(.secondary) }; Spacer()
                        Button { move(1) } label: { Image(systemName: "chevron.forward") }.quietButton().accessibilityLabel("الشهر التالي")
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 6) {
                        ForEach(["أحد", "اثنين", "ثلاثاء", "أربعاء", "خميس", "جمعة", "سبت"], id: \.self) { Text($0).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7) }
                        ForEach((0..<m.lead).map { -1 - $0 }, id: \.self) { _ in Color.clear.frame(height: 46) }   // أرقام سالبة عشان ما تتكرر مع أيام الشهر
                        ForEach(m.days) { d in
                            ZStack {
                                if d.today { GemIcon(stone: .lapis, lit: true, size: 60) } else if let s = d.mark { GemIcon(stone: s, size: 38).opacity(0.9) }
                                VStack(spacing: -1) { Text("\(d.n)").font(.system(size: 17, weight: d.today ? .bold : .medium, design: .rounded)); Text("\(d.greg)").font(.system(size: 9, weight: .medium)).foregroundStyle(.white.opacity(0.55)) }.shadow(color: .black.opacity(0.6), radius: d.today || d.mark != nil ? 2 : 0)
                            }
                            .frame(height: 46).frame(maxWidth: .infinity).accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: "\(d.n) \(m.name)\(d.note.map { "، \($0)" } ?? "")"))
                        }
                    }
                }
                .padding(16).panel(30)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 24).onEnded { v in if abs(v.translation.width) > abs(v.translation.height) * 1.4 { move(v.translation.width > 0 ? 1 : -1) } })
                HStack(spacing: 16) { key(.moon, "الأيام البيض"); key(.agate, "مناسبة") }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Occasion.upcoming(model.now, tz)) { o in
                        HStack { VStack(alignment: .leading, spacing: 2) { Text(o.name).font(.body.weight(.medium)); Text(Fmt.dayMonth(o.date)).font(.footnote).foregroundStyle(.secondary) }; Spacer(); Text(o.days == 0 ? "اليوم" : "بعد \(Fmt.days(o.days))").monospacedDigit().foregroundStyle(o.days < 30 ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)) }.padding(.vertical, 11)
                    }
                }
                .padding(.horizontal, 18).padding(.vertical, 6).panel()
                VStack(alignment: .leading, spacing: 12) {
                    Text("حوّل تاريخ").font(.headline)
                    DatePicker("ميلادي", selection: $date, displayedComponents: .date)
                    HStack { Text("هجري"); Spacer(); Text(Fmt.hijri(date, tz)).font(.title3.weight(.semibold)).foregroundStyle(.tint) }
                }
                .padding(18).panel()
            }
            .padding(20)
        }
        .background(Backdrop(stone: .lapis, center: .top))
        .onAppear { date = model.now }
    }
    private func move(_ d: Int) { withAnimation(.easeInOut(duration: 0.22)) { shift += d }; UISelectionFeedbackGenerator().selectionChanged() }
    private func key(_ s: Stone, _ t: String) -> some View { HStack(spacing: 6) { GemIcon(stone: s, size: 18); Text(t).font(.footnote).foregroundStyle(.secondary) } }
}

// MARK: سجلّي
struct RecordView: View {
    @EnvironmentObject private var model: AppModel
    @State private var picked: Int?
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                HStack(spacing: 10) { stat("\(model.streak)", "أيام متواصلة"); stat("\(model.totalTasbih)", "تسبيحة"); stat("\(QuranStore.shared.data.read.values.reduce(0, +))", "صفحة") }
                VStack(alignment: .leading, spacing: 14) {
                    Text("آخر أسبوعين").font(.title3.bold())
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 8) {
                        ForEach((0..<14).reversed(), id: \.self) { i in
                            let d = model.day(i), l = d.1.level
                            Button { withAnimation { picked = i } } label: {
                                VStack(spacing: 2) { GemIcon(stone: .turquoise, lit: l > 0, size: l > 0 ? 34 + CGFloat(l) * 4 : 30).opacity(l > 0 ? 0.55 + Double(l) * 0.112 : 0.4).frame(height: 46); Text(verbatim: "\(Calendar.current.component(.day, from: d.0))").font(.caption2).monospacedDigit().foregroundStyle(i == (picked ?? 0) ? .primary : .secondary) }.frame(maxWidth: .infinity)
                            }
                            .buttonStyle(Press())
                        }
                    }
                    let x = model.day(picked ?? 0)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(verbatim: "\(Fmt.weekday(x.0, model.prefs.place.timeZone)) \(Fmt.dayMonth(x.0))").font(.headline)
                        Text(line(x.1)).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(18).frame(maxWidth: .infinity, alignment: .leading).panel()
                VStack(alignment: .leading, spacing: 14) {
                    Text("سنتك كاملة").font(.title3.bold())
                    Locked(text: "كل يوم من سنتك خرزة") { YearBeads().frame(height: 210) }
                }
                .padding(18).frame(maxWidth: .infinity, alignment: .leading).panel()
            }
            .padding(20)
        }
        .background(Backdrop(stone: .turquoise, center: .top))
    }
    private func stat(_ v: String, _ t: String) -> some View { VStack(spacing: 4) { Text(v).font(.system(size: 30, weight: .semibold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5); Text(t).font(.footnote).foregroundStyle(.secondary) }.frame(maxWidth: .infinity).padding(.vertical, 16).panel(22) }
    private func line(_ d: DayLog) -> String {
        var a: [String] = []
        if d.done.contains("morning") { a.append("أذكار الصباح") }; if d.done.contains("evening") { a.append("أذكار المساء") }
        if d.tasbih > 0 { a.append("\(d.tasbih) تسبيحة") }; if !d.prayers.isEmpty { a.append("\(d.prayers.count) من 5 صلوات") }
        return a.isEmpty ? "ما انكتب شي بهذا اليوم" : a.joined(separator: "، ")
    }
}
/// 52 أسبوع × 7 أيام: خرز ينوّر بقدر اليوم. اسحب إصبعك عليه وشوف أي يوم
struct YearBeads: View {
    @EnvironmentObject private var model: AppModel
    @State private var at: Int?
    var body: some View {
        let lit = GemGPU.shared.image(.turquoise, lit: true, size: 14), off = GemGPU.shared.image(.turquoise, lit: false, size: 14)
        VStack(spacing: 10) {
            GeometryReader { g in
                let cols = 27, rows = 14, w = g.size.width / CGFloat(cols), h = min(w, g.size.height / CGFloat(rows))
                Canvas { c, _ in
                    for i in 0..<364 {
                        let x = g.size.width - (CGFloat(i / rows) + 0.5) * w, y = (CGFloat(i % rows) + 0.5) * h, l = model.day(363 - i).1.level
                        let s = (l > 0 ? h * 1.5 : h * 0.72) * (at == i ? 1.7 : 1)
                        if let im = l > 0 ? lit : off { c.opacity = l > 0 ? 0.5 + Double(l) * 0.125 : 0.35; c.draw(Image(uiImage: im), in: CGRect(x: x - s / 2, y: y - s / 2, width: s, height: s)) }
                    }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in at = max(0, min(363, Int((g.size.width - v.location.x) / w) * rows + max(0, min(rows - 1, Int(v.location.y / h))))) }.onEnded { _ in at = nil })
            }
            let d = model.day(363 - (at ?? 363))
            Text(verbatim: "\(Fmt.dayMonth(d.0)) · \(d.1.level == 0 ? "بدون أذكار" : "\(d.1.level) من 4")").font(.footnote).monospacedDigit().foregroundStyle(.secondary)
        }
    }
}

// MARK: الأيقونات
struct IconsView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var nafis = Nafis.shared
    @State private var now = UIApplication.shared.alternateIconName
    @State private var pay = false
    @State private var note: String?
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ForEach([Stone.amber, .moon, .turquoise, .agate, .lapis]) { s in
                    let id: String? = s == .amber ? nil : "Icon-\(s.rawValue)", on = now == id
                    Button {
                        if id != nil && !nafis.active { pay = true; return }
                        UIApplication.shared.setAlternateIconName(id) { e in DispatchQueue.main.async { if e == nil { now = id } else { note = "ما تبدّلت الأيقونة. جرّب مرة ثانية." } } }
                    } label: {
                        HStack(spacing: 16) {
                            ZStack { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(s.night); GemIcon(stone: s, lit: true, size: 70) }.frame(width: 76, height: 76)
                            Text(s.name).font(.title3.weight(.semibold)).foregroundStyle(.white)
                            Spacer()
                            if on { Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.tint) } else if id != nil && !nafis.active { Image(systemName: "lock.fill").foregroundStyle(.secondary) }
                        }
                        .padding(12).panel()
                    }
                    .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                }
                if let note { Text(note).font(.footnote).foregroundStyle(.secondary) }
            }
            .padding(20)
        }
        .background(Backdrop(stone: .lapis, center: .top))
        .sheet(isPresented: $pay) { NafisView().modifier(SheetLook(dark: true, tint: model.stone.tint)) }
    }
}
