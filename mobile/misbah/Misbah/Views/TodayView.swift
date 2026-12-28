import SwiftUI

struct TodayView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var scene = DayScene()
    @State private var shown = AppModel.shared.moment?.current ?? .dhuhr   // صلاة الحين من أول رسمة، عشان ما يتبدّل اللون قدام العين
    @State private var settings = RootView.shot == "settings"
    @State private var back: Task<Void, Never>?
    @State private var width: CGFloat = 390
    @State private var card: ShareCard.Content?
    @State private var hub = RootView.shot == "features"
    @ObservedObject private var quran = QuranStore.shared
    @ObservedObject private var plan = PlanStore.shared
    /// وضع رمضان: يطلع لحاله من قبله بعشر أيام إلى آخر يوم
    private var ramadan: RamadanDays? { let x = RamadanDays(model.now, tz: model.prefs.place.timeZone, shift: model.prefs.hijriShift); return x.today != nil || x.until <= 10 ? x : nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 26) {
                    hero
                    VStack(spacing: 26) {
                        if let x = ramadan { RamadanCard(x: x) }
                        wird
                        if plan.plan != nil { LessonCard() }
                        if !model.prefs.placeChosen { placeCard }
                        dayStones
                        box
                        reading
                        verse
                        week
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 28)
            }
            .background(Backdrop(stone: shown.stone))
            .toolbar {
                ToolbarItem(placement: .principal) { NameMark(size: 27, tint: model.stone.tint).accessibilityAddTraits(.isHeader) }
                ToolbarItem(placement: .navigationBarTrailing) { Button { settings = true } label: { Image(systemName: "gearshape") }.accessibilityLabel(tr("الإعدادات")) }
            }
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $hub) { FeatureHub() }
        }
        .sheet(isPresented: $settings) { SettingsView().environmentObject(model).spoken().preferredColorScheme(.dark).tint(model.stone.tint) }
        .onAppear {
            scene.calm = calm
            scene.onSelect = { i in shown = Salah(rawValue: i)!; UISelectionFeedbackGenerator().selectionChanged() }
            sync(animated: false)
        }
        .onChange(of: model.moment?.current) { _ in sync(animated: true) }
        .onChange(of: model.moment?.progress) { _ in progress() }
    }

    private func progress() {
        guard let m = model.moment else { return }
        // بعد منتصف الليل وقبل الفجر: اليوم كله مضى
        scene.current = m.current.rawValue
        scene.progress = m.current == .isha ? 4 + CGFloat(m.progress) : CGFloat(m.current.rawValue) + CGFloat(m.progress)
        scene.wake()
    }
    private func sync(animated: Bool) {
        progress()
        shown = model.moment?.current ?? .dhuhr
        scene.select(shown.rawValue, animated: animated)
    }

    private var hero: some View {
        VStack(spacing: 0) {
            GemView(scene: scene)
                .frame(height: 410)
                .padding(.vertical, -74)
                .background(GeometryReader { g in Color.clear.onAppear { width = g.size.width } })
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 12)
                    .onChanged { v in back?.cancel(); scene.drag(v.translation.width) }
                    .onEnded { v in scene.release(v.predictedEndTranslation.width); goBack() })
                .onTapGesture { p in scene.tap(p.x); goBack() }
                .accessibilityElement()
                .accessibilityLabel(tr("صلوات اليوم"))
                .accessibilityValue(Text(verbatim: "\(shown.name) \(timeText(shown))"))
                .accessibilityAdjustableAction { d in
                    let i = max(0, min(4, shown.rawValue + (d == .increment ? 1 : -1))); scene.select(i); shown = Salah(rawValue: i)!
                }
            if let m = model.moment {
                VStack(spacing: 4) {
                    Text(shown.name).font(.title2.bold()).foregroundStyle(shown.stone.tint)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Fmt.time(m.today[shown], model.prefs.place.timeZone)).font(.system(size: 60, weight: .semibold, design: .rounded)).monospacedDigit()
                        Text(Fmt.ampm(m.today[shown], model.prefs.place.timeZone)).font(.title3.weight(.medium)).foregroundStyle(.secondary)
                    }
                    if shown == m.current || shown == m.next {
                        HStack(spacing: 5) {
                            Text(tr("\(m.next.name) بعد"))
                            if AppModel.fixedNow == nil { Text(m.nextTime, style: .timer).monospacedDigit().environment(\.locale, Locale(identifier: "en")) }
                            else { Text(verbatim: Fmt.span(m.nextTime.timeIntervalSince(m.now))).monospacedDigit() }
                        }
                        .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    } else {
let left = m.today[shown].timeIntervalSince(m.now)
                        Text(left > 0 ? tr("باقي \(String(Fmt.span(left).dropLast(3)))") : tr("مضى وقتها")).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    }
                }
                .animation(.easeOut(duration: 0.18), value: shown)
                .allowsHitTesting(false)
                HStack(spacing: 6) {
                    Text(verbatim: "\(Fmt.weekday(m.now, model.prefs.place.timeZone))، \(Fmt.hijri(m.now, model.prefs.place.timeZone))")
                    Text("·")
                    Text(model.prefs.place.title)
                }
                .font(.footnote).foregroundStyle(.secondary).padding(.top, 14)
            }
        }
    }
    private func timeText(_ s: Salah) -> String { model.moment.map { Fmt.full($0.today[s], model.prefs.place.timeZone) } ?? "" }
    private func goBack() {
        back?.cancel()
        back = Task { try? await Task.sleep(nanoseconds: 5_000_000_000); if !Task.isCancelled { withAnimation { sync(animated: true) } } }
    }

    private var placeCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(tr("المواقيت الحين لمدينة \(model.prefs.place.title)")).font(.headline)
            if let n = model.locationNote { Text(n).font(.footnote).foregroundStyle(.secondary) }
            HStack {
                Button { model.locate() } label: { if model.locating { ProgressView() } else { Label(tr("استخدم موقعي"), systemImage: "location.fill") } }.quietButton()
                Menu {
                    ForEach(Place.cities, id: \.self) { p in Button(p.title) { model.prefs.place = p; model.prefs.placeChosen = true } }
                } label: { Text(tr("اختر مدينة")) }.quietButton()
            }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).panel()
    }

    @ViewBuilder private var wird: some View {
        if let c = model.suggested {
            let done = model.today.done.contains(c.id)
            Button { model.openCategory = c } label: {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(done ? tr("تم وردك") : tr("وردك الآن")).font(.subheadline.weight(.medium)).foregroundStyle(model.stone.tint)
                        Text(c.n).font(.title.bold()).foregroundStyle(.white)
                        Text(Fmt.athkar(c.i.count)).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    GemIcon(stone: model.stone, lit: done, size: done ? 104 : 80).frame(width: 84, height: 84)
                }
                .padding(.horizontal, 22).padding(.vertical, 20)
                .background(LinearGradient(colors: [model.stone.tint.opacity(0.20), model.stone.tint.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            }
            .buttonStyle(Press())
        }
    }

    private var dayStones: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach([("morning", tr("الصباح"), Stone.amber), ("evening", tr("المساء"), .agate), ("h25", tr("بعد الصلاة"), .turquoise), ("h28", tr("النوم"), .lapis), ("h1", tr("الاستيقاظ"), .moon)], id: \.0) { id, name, st in
                Button { model.openCategory = Library.shared.category(id) } label: {
                    VStack(spacing: 4) {
                        GemIcon(stone: st, lit: model.today.done.contains(id), size: model.today.done.contains(id) ? 70 : 54).frame(width: 60, height: 60)
                        Text(name).font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(Press())
                .accessibilityLabel(tr("أذكار \(name)\(model.today.done.contains(id) ? tr("، مكتملة") : "")"))
            }
        }
    }

    /// خزانة الأحجار: ثمان ميزات تختارها أنت، والباقي ورا «الكل»
    private var box: some View {
        VStack(spacing: 18) {
            HStack(alignment: .firstTextBaseline) { Text(tr("خزانة الأحجار")).font(.title3.bold()).accessibilityAddTraits(.isHeader); Spacer(); Button(tr("كل الميزات")) { hub = true }.font(.subheadline.weight(.medium)) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 4), spacing: 18) { ForEach(model.prefs.home) { FeatureGem(feature: $0) } }
        }
    }
    private var reading: some View {
        let p = quran.data.page, m = Mushaf.shared, r = quran.portion
        return Button { model.go(MushafStart(page: r?.lowerBound ?? p, ayah: nil)) } label: {
            HStack(spacing: 16) {
                ZStack {
                    Circle().stroke(.white.opacity(0.1), lineWidth: 5)
                    Circle().trim(from: 0, to: max(0.004, CGFloat(quran.data.khatma?.page ?? p) / 604)).stroke(model.stone.tint, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                    Image(systemName: "book.fill").foregroundStyle(model.stone.tint)
                }
                .frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 3) {
                    Text(r == nil ? tr("تابع قراءتك") : tr("ورد الختمة اليوم")).font(.headline).foregroundStyle(.white)
                    Text(verbatim: r.map { tr("من صفحة \($0.lowerBound) إلى \($0.upperBound)") } ?? tr("سورة \(m.surahs[m.place(m.ayahs(onPage: p).lowerBound).surah - 1].name)، صفحة \(p)")).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(18).panel()
        }
        .buttonStyle(Press())
    }
    @ViewBuilder private var verse: some View {
        let v = Daily.shared.ayah(model.now)
        VStack(spacing: 16) {
            Text(tr("آية اليوم")).font(.subheadline.weight(.medium)).foregroundStyle(model.stone.tint)
            Text(v.t).font(.mushaf(25)).arabic().lineSpacing(14).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Text(v.s).font(.footnote).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                if let a = v.a {
                    Button { model.read(ayah: a) } label: { Label(tr("تفسيرها"), systemImage: "book") }.quietButton()
                    Button { model.read(ayah: a, play: true) } label: { Label(tr("استمع"), systemImage: "play.fill") }.quietButton()
                }
                Button { card = .verse(v) } label: { Label(tr("بطاقة"), systemImage: "photo") }.quietButton()
            }
            .font(.subheadline).labelStyle(.titleAndIcon)
        }
        .padding(22).frame(maxWidth: .infinity).panel(30)
        .sheet(item: $card) { CardMaker(content: $0).modifier(SheetLook(dark: true, tint: model.stone.tint)) }
    }

    private var week: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("مداومتك")).font(.title3.bold())
                Spacer()
                Text(model.streak > 0 ? tr("\(Fmt.days(model.streak)) متواصلة") : tr("ابدأ اليوم")).font(.subheadline).foregroundStyle(model.stone.tint)
            }
            HStack(spacing: 0) {
                ForEach((0..<7).reversed(), id: \.self) { i in
                    let d = model.day(i), on = AppModel.full(d.1)
                    VStack(spacing: 2) {
                        GemIcon(stone: model.stone, lit: on, size: on ? 46 : 34).frame(width: 40, height: 44).opacity(on ? 1 : 0.45)
                        Text(i == 0 ? tr("اليوم") : Fmt.shortWeekday(d.0, model.prefs.place.timeZone)).font(.caption2).foregroundStyle(i == 0 ? .primary : .secondary).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(Fmt.weekday(d.0, model.prefs.place.timeZone))\(on ? tr("، مكتمل") : "")")
                }
            }
            .background(alignment: .center) { Capsule().fill(model.stone.tint.opacity(0.22)).frame(height: 1.5).padding(.horizontal, 24).offset(y: -8) }
            Text(tr("تنوّر خرزة اليوم إذا ختمت أذكار الصباح أو المساء.")).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(20).panel()
    }
}

struct Press: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.scaleEffect(c.isPressed ? 0.97 : 1).opacity(c.isPressed ? 0.85 : 1).animation(.easeOut(duration: 0.14), value: c.isPressed)
    }
}
