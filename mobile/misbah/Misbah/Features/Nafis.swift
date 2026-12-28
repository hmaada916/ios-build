import SwiftUI
import StoreKit

/// باقة نَظْم برو. المصحف والتلاوة والتفسير وكل الأذكار مجانية دائمًا، والباقة للإضافات بس
@MainActor
final class Nafis: ObservableObject {
    static let shared = Nafis()
    static let ids = ["app.kon.nazm.pro.year", "app.kon.nazm.pro.month"]
    @Published private(set) var products: [Product] = []
    @Published private(set) var owned = false
    @Published var note: String?
    @Published private(set) var busy = false
    /// نسخة التجربة (IPA موقّع بحسابك، بدون متجر آبل): مفتاح يفتح الباقة عشان تجربها. ينشال بنسخة المتجر
    @Published var trial: Bool { didSet { UserDefaults.standard.set(trial, forKey: "nafis-trial") } }
    static var preview: Bool {
        #if PREVIEW
        return true
        #else
        return false
        #endif
    }
    var active: Bool { owned || (Self.preview && trial) }

    private init() {
        trial = UserDefaults.standard.object(forKey: "nafis-trial") as? Bool ?? (ProcessInfo.processInfo.environment["MISBAH_NAFIS"] == "1")
        Task { for await x in Transaction.updates { if case .verified(let t) = x { await t.finish() }; await check() } }
        Task { await check(); products = ((try? await Product.products(for: Self.ids)) ?? []).sorted { Self.ids.firstIndex(of: $0.id)! < Self.ids.firstIndex(of: $1.id)! } }
    }
    func check() async {
        var on = false
        for await x in Transaction.currentEntitlements { if case .verified(let t) = x, Self.ids.contains(t.productID), t.revocationDate == nil { on = true } }
        owned = on
    }
    func buy(_ id: String) {
        guard let p = products.first(where: { $0.id == id }) else { note = Self.preview ? tr("الشراء يشتغل بعد نشر التطبيق في متجر آبل. جرّب الميزات بالمفتاح تحت.") : tr("ما قدرنا نوصل لمتجر آبل. تأكد من الإنترنت وجرّب."); return }
        busy = true
        Task {
            defer { busy = false }
            do {
                switch try await p.purchase() {
                case .success(.verified(let t)): await t.finish(); await check(); note = nil
                case .success(.unverified): note = tr("ما قدرنا نتأكد من العملية. تواصل مع دعم آبل.")
                case .pending: note = tr("العملية تنتظر الموافقة.")
                default: break
                }
            } catch { note = tr("ما تمت العملية. ما انسحب منك شي.") }
        }
    }
    func restore() { busy = true; Task { try? await AppStore.sync(); await check(); busy = false; note = owned ? nil : tr("ما لقينا اشتراك سابق على حسابك.") } }
}

struct NafisView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var nafis = Nafis.shared
    @Environment(\.dismiss) private var dismiss
    @State private var ring = RingScene(5, Stone.allCases.map(\.material))
    @State private var plan = Nafis.ids[0]

    private let perks: [(Stone, String, String)] = [
        (.turquoise, tr("كشف الأخطاء"), tr("تسمّع من حفظك، ويعلّم لك الكلمة الغلط والناقصة والزايدة، مع ملاحظات للنطق.")),
        (.lapis, tr("أخطائي ومراجعتي"), tr("كل كلمة غلطت فيها تنحفظ، وترجع لك الصفحة قبل ما تنساها.")),
        (.moon, tr("اختبار بصوتك"), tr("يعطيك آية وتكمّل من حفظك، والتصحيح لحاله.")),
        (.amber, tr("السبحة بصوتك"), tr("سبّح بلسانك والخرز ينزل لحاله.")),
        (.agate, tr("بطاقات فاخرة"), tr("أربع تصاميم زيادة لمشاركة الآيات والأذكار.")),
        (.lapis, tr("ألوان المصحف"), tr("كهرمان وفيروز وعقيق ولازورد وحجر القمر.")),
        (.moon, tr("أحبابي بلا حد"), tr("دعاء يومي لكل شخص غالي عليك، حي أو متوفى.")),
        (.turquoise, tr("سجل سنة كاملة"), tr("كل يوم من سنتك خرزة، وتنوّر بقدر ذكرك.")),
        (.amber, tr("إمساكية الشهر"), tr("مواقيت الشهر كامل، وتطلعها ملف PDF.")),
        (.agate, tr("كتيّب أذكارك"), tr("أورادك بملف PDF جاهز للطباعة.")),
        (.lapis, tr("شاشة القفل"), tr("عدّاد حي للصلاة القادمة، وودجت الشهر الهجري.")),
        (.moon, tr("أيقونات الأحجار"), tr("خمس أيقونات للتطبيق.")),
    ]
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 26) {
                    GemView(scene: ring).frame(height: 230).contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 4).onChanged { ring.drag($0.translation.width) }.onEnded { ring.release($0.predictedEndTranslation.width - $0.translation.width, back: false) })
                        .accessibilityHidden(true)
                    VStack(spacing: 8) {
                        NameMark(pro: true, size: 62, tint: model.stone.tint).padding(.bottom, 6)
                        Text(nafis.active ? tr("الباقة مفتوحة عندك. تقبّل الله منك.") : tr("المصحف وكل الأذكار مجانية دائمًا، ونَظْم برو يزيدك فوقها.")).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .padding(.top, -14)
                    VStack(alignment: .leading, spacing: 20) {
                        ForEach(perks, id: \.1) { s, t, d in
                            HStack(alignment: .top, spacing: 14) {
                                GemIcon(stone: s, lit: true, size: 48).frame(width: 34, height: 34)
                                VStack(alignment: .leading, spacing: 3) { Text(t).font(.headline); Text(d).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    .padding(22).panel(30)
                    if Nafis.preview {
                        Toggle(isOn: $nafis.trial) { VStack(alignment: .leading, spacing: 2) { Text(tr("افتح نَظْم برو للتجربة")).font(.headline); Text(tr("هذا المفتاح بنسختك التجريبية بس.")).font(.footnote).foregroundStyle(.secondary) } }.padding(18).panel(22)
                    }
                    Text(tr("الاشتراك يتجدد لحاله، وتقدر توقفه بأي وقت من إعدادات حسابك بمتجر آبل.")).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding(.horizontal, 20).padding(.bottom, 30)
            }
            .background(Backdrop(stone: model.stone, center: .top, strength: 1.3))
            .safeAreaInset(edge: .bottom) {
                if !nafis.active {
                    VStack(spacing: 12) {
                        plans
                        if let n = nafis.note { Text(n).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                        Button { nafis.buy(plan) } label: { Group { if nafis.busy { ProgressView() } else { Text(tr("اشترك")) } }.font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity) }.mainButton().disabled(nafis.busy)
                    }
                    .padding(14).glassPanel(34).padding(.horizontal, 12).padding(.bottom, 4)
                }
            }
            .navigationBarTitleDisplayMode(.inline).toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(tr("إغلاق")) }
                ToolbarItem(placement: .primaryAction) { Button(tr("استعادة")) { nafis.restore() } }
            }
        }
        .onAppear { ring.idle = 0.22; ring.fill(5, animated: false) }
    }
    /// الخطط جنب زر الاشتراك دايمًا: تشوف السعر قبل ما تضغط
    private var plans: some View {
        HStack(spacing: 8) {
            ForEach([(Nafis.ids[0], tr("سنوي"), tr("كل سنة")), (Nafis.ids[1], tr("شهري"), tr("كل شهر"))], id: \.0) { id, t, d in
                let on = plan == id, price = nafis.products.first { $0.id == id }?.displayPrice
                Button { withAnimation(.easeOut(duration: 0.16)) { plan = id }; UISelectionFeedbackGenerator().selectionChanged() } label: {
                    VStack(spacing: 2) {
                        Text(t).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        if let price { Text(price).font(.headline).foregroundStyle(.white) }
                        Text(d).font(.caption).foregroundStyle(.white.opacity(0.66))
                    }
                    .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity).padding(.vertical, 11).padding(.horizontal, 6)
                    .background(on ? model.stone.tint.opacity(0.24) : Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(on ? model.stone.tint : .clear, lineWidth: 1.5) }
                }
                .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// يغطي ميزة مدفوعة بقفل واضح، والمحتوى يبان وراها
struct Locked<C: View>: View {
    let text: String
    @ViewBuilder let content: C
    @ObservedObject private var nafis = Nafis.shared
    @EnvironmentObject private var model: AppModel
    @State private var pay = false
    var body: some View {
        if nafis.active { content } else {
            content.blur(radius: 5).allowsHitTesting(false).accessibilityHidden(true)
                .overlay {
                    VStack(spacing: 12) {
                        Text(text).font(.headline).multilineTextAlignment(.center)
                        Button { pay = true } label: { Label(tr("افتحها بنَظْم برو"), systemImage: "lock.open.fill").font(.subheadline.weight(.semibold)).foregroundStyle(.black) }.mainButton()
                    }
                    .padding(20)
                }
                .sheet(isPresented: $pay) { NafisView().modifier(SheetLook(dark: true, tint: model.stone.tint)) }
        }
    }
}
