import SwiftUI

extension Font {
    static func dhikr(_ s: CGFloat) -> Font { .custom("Amiri-Regular", size: s) }
    static func mushaf(_ s: CGFloat) -> Font { .custom("KFGQPCHAFSUthmanicScript-Regula", size: s) }
    static let markName = "Amiri-Bold"
    static func mark(_ s: CGFloat) -> Font { .custom(markName, size: s) }
}

/// ليل فيه نور بلون الحجر
struct Backdrop: View {
    let stone: Stone
    var center = UnitPoint(x: 0.5, y: 0.22)
    var strength = 1.0
    /// أول ما تنفتح الشاشة اللون موجود من أول لحظة. الحركة بس لما يتبدّل الحجر بعدها، وإلا يكبر اللون من الزاوية مع أول رسم
    @State private var settled = false
    var body: some View {
        ZStack {
            Color.ink
            RadialGradient(colors: [stone.night.opacity(strength), stone.night.opacity(0.35 * strength), .clear], center: center, startRadius: 0, endRadius: 620)
        }
        .ignoresSafeArea()
        .animation(settled ? .easeInOut(duration: 0.8) : nil, value: stone)
        .task { try? await Task.sleep(nanoseconds: 600_000_000); settled = true }
    }
}

struct Panel: ViewModifier {
    var radius: CGFloat = 26
    func body(content: Content) -> some View {
        content.background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}
extension View {
    func panel(_ r: CGFloat = 26) -> some View { modifier(Panel(radius: r)) }

    /// الزر الأساسي بشكل نظام الجهاز نفسه: زجاج على iOS 26 وفوق، والزر المعتاد قبله
    @ViewBuilder func mainButton() -> some View {
        if #available(iOS 26, *) { buttonStyle(.glassProminent).buttonBorderShape(.capsule).controlSize(.large) }
        else { buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.large) }
    }
    @ViewBuilder func quietButton() -> some View {
        if #available(iOS 26, *) { buttonStyle(.glass).buttonBorderShape(.capsule) }
        else { buttonStyle(.bordered).buttonBorderShape(.capsule) }
    }
    /// قبل iOS 26: أشرطة المصحف بلون الصفحة، عشان النص ما يختلط مع العنوان بالشاشات الصغيرة
    @ViewBuilder func solidBars(_ c: Color) -> some View {
        if #available(iOS 26, *) { self }
        else { toolbarBackground(c, for: .navigationBar, .bottomBar).toolbarBackground(.visible, for: .navigationBar, .bottomBar) }
    }
    /// قبل iOS 26: خلفية النظام للشريط السفلي حتى لو المشهد يمر تحته
    @ViewBuilder func solidTabBar() -> some View {
        if #available(iOS 26, *) { self } else { toolbarBackground(.visible, for: .tabBar) }
    }
    @ViewBuilder func numberRoll(_ v: Int) -> some View {
        if #available(iOS 17, *) { contentTransition(.numericText(value: Double(v))).animation(.snappy(duration: 0.22), value: v) } else { self }
    }
}

extension View {
    /// لوح عائم: زجاج حقيقي على iOS 26 وفوق، وخامة النظام قبله
    @ViewBuilder func glassPanel(_ r: CGFloat) -> some View {
        if #available(iOS 26, *) { glassEffect(.regular, in: .rect(cornerRadius: r)) }
        else { background(.regularMaterial, in: RoundedRectangle(cornerRadius: r, style: .continuous)) }
    }
    @ViewBuilder func pulsing(_ on: Bool = true) -> some View {
        if #available(iOS 17, *) { symbolEffect(.variableColor.iterative, options: .repeating, isActive: on) } else { self }
    }
    /// الورقة مفتوحة والصفحة وراها تنسحب
    @ViewBuilder func passThrough() -> some View {
        if #available(iOS 16.4, *) { presentationBackgroundInteraction(.enabled) } else { self }
    }
    func row() -> some View { listRowBackground(Color.white.opacity(0.06)) }
}

struct SectionTitle: View {
    let text: String
    var body: some View { Text(text).font(.title3.bold()).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader) }
}

struct ShareItem: UIViewControllerRepresentable {
    let items: [Any]
    init(text: String) { items = [text] }
    init(_ x: Any) { items = [x] }
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}
