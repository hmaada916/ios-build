import SwiftUI

/// لغة الواجهة: تمشي مع لغة الجهاز، أو اللي تختارها من الإعدادات.
/// النص العربي بالكود هو المفتاح نفسه، وترجمته في Strings/en.lproj (يولّدها Tools/strings.py). القرآن والأذكار والأحاديث تبقى عربية دايمًا
enum Lang: String, CaseIterable, Identifiable {
    case ar, eng = "en"        // en نفسه سؤال: هل الواجهة إنجليزية؟
    var id: String { rawValue }
    var name: String { self == .ar ? "العربية" : "English" }

    /// اللي اختاره المستخدم، أو nil يعني حسب الجهاز
    static var chosen: Lang? {
        get { UserDefaults.standard.string(forKey: "lang").flatMap(Lang.init(rawValue:)) }
        set {
            UserDefaults.standard.set(newValue?.rawValue, forKey: "lang")
            // عشان نوافذ النظام نفسها (المشاركة، البحث، التنبيهات) تطلع بنفس اللغة من الفتحة الجاية
            if let v = newValue { UserDefaults.standard.set([v.rawValue], forKey: "AppleLanguages") } else { UserDefaults.standard.removeObject(forKey: "AppleLanguages") }
            now = newValue ?? device; cached = nil
        }
    }
    private static var device: Lang { Locale.preferredLanguages.first.map { $0.hasPrefix("ar") } == true ? .ar : .eng }
    private(set) static var now: Lang = chosen ?? (Bundle.main.preferredLocalizations.first?.hasPrefix("en") == true ? .eng : .ar)
    static var en: Bool { now == .eng }
    static var direction: LayoutDirection { en ? .leftToRight : .rightToLeft }
    static var locale: Locale { Locale(identifier: en ? "en_US@numbers=latn;calendar=gregorian" : "ar_SA@numbers=latn;calendar=gregorian") }
    /// السحب لليمين يجيب اللي بعده بالعربي، واللي قبله بالإنجليزي
    static var flow: Double { en ? -1 : 1 }

    /// الترجمة الإنجليزية نفسها، للبحث بالإنجليزي حتى لو الواجهة عربي
    static let english: Bundle = Bundle.main.path(forResource: "en", ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
    private static var cached: Bundle?
    static var bundle: Bundle {
        if let b = cached { return b }
        let b = Bundle.main.path(forResource: now.rawValue, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
        cached = b; return b
    }
}

/// نص الواجهة باللغة الحالية، لأي مكان ياخذ String
func tr(_ s: String.LocalizationValue) -> String { String(localized: s, bundle: Lang.bundle, locale: Lang.locale) }
/// نص موجود كبيانات (اسم باب، اسم مدينة): مفتاحه هو نفسه
func tr(data s: String) -> String { Lang.en ? Lang.bundle.localizedString(forKey: s, value: s, table: "Data") : s }

extension View {
    /// لغة واتجاه الشاشة. أي شاشة تنفتح فوق غيرها تحتاجها من جديد
    func spoken() -> some View { environment(\.layoutDirection, Lang.direction).environment(\.locale, Lang.locale) }
    /// دايرة تقدّم مرسومة بـ trim: تبدأ من فوق وتمشي مع اتجاه اللغة
    func ring() -> some View { rotationEffect(.degrees(-90)).scaleEffect(x: Lang.en ? 1 : -1, y: 1).environment(\.layoutDirection, .leftToRight) }
    /// القرآن والأذكار والأحاديث: عربية ومن اليمين مهما كانت لغة الواجهة
    func arabic() -> some View { environment(\.layoutDirection, .rightToLeft) }
}
