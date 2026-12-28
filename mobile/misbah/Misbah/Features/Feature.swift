import SwiftUI

/// خزانة الأحجار: كل ميزة حجر، ينوّر اليوم اللي تستخدمه فيه
enum Feature: String, CaseIterable, Identifiable, Codable {
    case plan, hifz, test, find, khatma, names, duas, prophet, ruqyah, own, loved, sunan, friday, ramadan, umrah, hajj, adab, calendar, record, cards, voice, times, booklet, lock, icons, family, qiyam, zakat, hadith, sync, watch
    var id: String { rawValue }
    static let start: [Feature] = [.plan, .khatma, .family, .names, .duas, .hadith, .calendar, .cards]
    static let sections: [(String, [Feature])] = [
        ("حفظك وتلاوتك", [.plan, .hifz, .test, .find]),
        ("كل يوم", [.khatma, .family, .hadith, .names, .own, .loved, .sunan, .record]),
        ("أدعية ورقية", [.duas, .prophet, .ruqyah, .adab]),
        ("مواسم", [.ramadan, .qiyam, .zakat, .friday, .umrah, .hajj, .calendar]),
        ("أدواتك", [.cards, .watch, .lock, .sync, .voice, .times, .booklet, .icons]),
    ]
    private var info: (String, String, Stone) {
        switch self {
        case .plan: return ("رفيق الحفظ", "target", .turquoise)
        case .family: return ("ختمة العائلة", "person.3.fill", .amber)
        case .qiyam: return ("قيام الليل", "moon.zzz.fill", .moon)
        case .zakat: return ("الزكاة", "scalemass.fill", .amber)
        case .hadith: return ("الأحاديث", "quote.opening", .agate)
        case .sync: return ("المزامنة", "arrow.triangle.2.circlepath.icloud.fill", .turquoise)
        case .watch: return ("ساعة آبل", "applewatch", .moon)
        case .hifz: return ("أخطائي ومراجعتي", "checklist", .turquoise)
        case .test: return ("اختبرني", "questionmark", .amber)
        case .find: return ("وش هالآية؟", "waveform", .lapis)
        case .khatma: return ("الختمة", "book.closed.fill", .turquoise)
        case .names: return ("أسماء الله", "sparkles", .amber)
        case .duas: return ("أدعية القرآن", "text.book.closed.fill", .lapis)
        case .prophet: return ("أدعية نبوية", "hands.and.sparkles.fill", .agate)
        case .ruqyah: return ("الرقية", "shield.fill", .moon)
        case .own: return ("أذكاري", "square.and.pencil", .amber)
        case .loved: return ("أحبابي", "heart.fill", .agate)
        case .sunan: return ("السنن", "sun.max.fill", .amber)
        case .friday: return ("الجمعة", "star.fill", .turquoise)
        case .ramadan: return ("رمضان", "moon.stars.fill", .lapis)
        case .umrah: return ("العمرة", "arrow.triangle.2.circlepath", .moon)
        case .hajj: return ("الحج", "mountain.2.fill", .agate)
        case .adab: return ("آداب الدعاء", "leaf.fill", .turquoise)
        case .calendar: return ("التقويم", "calendar", .lapis)
        case .record: return ("سجلّي", "circle.grid.3x3.fill", .turquoise)
        case .cards: return ("البطاقات", "photo.fill", .moon)
        case .voice: return ("سبحة بصوتك", "mic.fill", .amber)
        case .times: return ("إمساكية الشهر", "tablecells.fill", .turquoise)
        case .booklet: return ("كتيّب PDF", "doc.richtext.fill", .agate)
        case .lock: return ("شاشة القفل", "lock.iphone", .lapis)
        case .icons: return ("أيقونة التطبيق", "app.fill", .lapis)
        }
    }
    var name: String { tr(data: info.0) }
    var symbol: String { info.1 }
    var stone: Stone { info.2 }
    var premium: Bool { [.hifz, .voice, .times, .booklet].contains(self) }
}

/// حجر منقوش عليه رمز الميزة
struct FeatureGem: View {
    let feature: Feature
    var size: CGFloat = 62
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var nafis = Nafis.shared
    var body: some View {
        let lit = model.has("f-" + feature.rawValue)
        Button { model.openFeature = feature } label: {
            VStack(spacing: 7) {
                ZStack {
                    GemIcon(stone: feature.stone, lit: lit, size: lit ? size * 1.28 : size)
                    Image(systemName: feature.symbol).font(.system(size: size * 0.33, weight: .semibold)).foregroundStyle(.white.opacity(0.94))
                        .shadow(color: .black.opacity(0.55), radius: 2, y: 1.5)
                    if feature.premium && !nafis.active { Image(systemName: "lock.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(.white).padding(5).background(.black.opacity(0.65), in: Circle()).offset(x: size * 0.36, y: -size * 0.34) }
                }
                .frame(width: size, height: size)
                Text(feature.name).font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.88)).lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(Press())
        .contextMenu {
            if let i = model.prefs.home.firstIndex(of: feature) { Button { model.prefs.home.remove(at: i) } label: { Label("شيلها من الرئيسية", systemImage: "pin.slash") } }
            else { Button { model.prefs.home.append(feature) } label: { Label("ثبّتها بالرئيسية", systemImage: "pin") } }
        }
        .accessibilityLabel(feature.name).accessibilityIdentifier("feature-\(feature.rawValue)")
    }
}

struct FeatureHub: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                NafisCard()
                ForEach(Feature.sections, id: \.0) { t, l in
                    VStack(alignment: .leading, spacing: 16) {
                        SectionTitle(text: tr(data: t))
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 20) { ForEach(l) { FeatureGem(feature: $0) } }
                    }
                }
                Text("اضغط مطوّلًا على أي حجر عشان تثبّته بالرئيسية أو تشيله.").font(.footnote).foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .background(Backdrop(stone: model.stone, center: .top))
        .navigationTitle("خزانة الأحجار")
    }
}

struct NafisCard: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var nafis = Nafis.shared
    var body: some View {
        Button { model.paywall = true } label: {
            HStack(spacing: 14) {
                HStack(spacing: -9) { ForEach(Stone.allCases) { GemIcon(stone: $0, lit: true, size: 40).frame(width: 30, height: 34) } }
                VStack(alignment: .leading, spacing: 1) {
                    NameMark(pro: true, size: 24, tint: model.stone.tint)
                    Text(nafis.active ? "كل الميزات مفتوحة" : "ميزات حصرية فوق المجاني").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(LinearGradient(colors: [model.stone.tint.opacity(0.18), .white.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(Press()).accessibilityLabel("باقة نَظْم برو")
    }
}

/// شاشة أي ميزة
struct FeatureScreen: View {
    let feature: Feature
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            content
                .navigationTitle(feature.name).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("إغلاق") } }
        }
        .modifier(SheetLook(dark: true, tint: feature.stone.tint))
        .onAppear { if !model.has("f-" + feature.rawValue) { model.toggle("f-" + feature.rawValue) } }
        // المصحف والأذكار ينفتحون من هنا فوق الميزة نفسها
        .fullScreenCover(item: $model.innerMushaf) { MushafScreen(start: $0).environmentObject(model).spoken() }
        .fullScreenCover(item: $model.innerCategory) { c in NavigationStack { ReaderView(category: c, modal: true) }.modifier(SheetLook(dark: true, tint: model.stone.tint)) }
    }
    @ViewBuilder private var content: some View {
        switch feature {
        case .plan: PlanView()
        case .family: FamilyView()
        case .qiyam: QiyamView()
        case .zakat: ZakatView()
        case .hadith: HadithView()
        case .sync: SyncView()
        case .watch: WatchGuide()
        case .hifz: Locked(text: "كل كلمة تغلط فيها تنحفظ لك لين تتقنها") { HifzView() }
        case .test: TestView()
        case .find: FindView()
        case .khatma: KhatmaView()
        case .names: NamesView()
        case .duas: DuaList(ids: ["x-quran"], stone: feature.stone)
        case .prophet: DuaList(ids: ["x-prophet", "x-hamd", "x-istighfar", "x-qadr"], stone: feature.stone)
        case .ruqyah: RuqyahView()
        case .own: OwnView()
        case .loved: LovedView()
        case .sunan: GuideView(ids: ["rawatib", "duha", "forbidden"], stone: feature.stone)
        case .friday: GuideView(ids: ["friday"], stone: feature.stone)
        case .ramadan: RamadanView()
        case .umrah: GuideView(ids: ["umrah"], stone: feature.stone)
        case .hajj: GuideView(ids: ["hajj"], stone: feature.stone)
        case .adab: GuideView(ids: ["adab"], stone: feature.stone)
        case .calendar: CalendarView()
        case .record: RecordView()
        case .cards: CardMaker(content: .verse(Daily.shared.ayah(model.now)), inside: true)
        case .voice: Locked(text: "سبّح بلسانك والخرز ينزل لحاله") { TasbihCore(inside: true) }
        case .times: Locked(text: "مواقيت الشهر كامل بملف PDF") { TimesView() }
        case .booklet: Locked(text: "أورادك بكتيّب جاهز للطباعة") { BookletView() }
        case .lock: LockGuide()
        case .icons: IconsView()
        }
    }
}
