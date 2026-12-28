import Foundation
import Adhan

enum Salah: Int, CaseIterable, Identifiable {
    case fajr, dhuhr, asr, maghrib, isha
    var id: Int { rawValue }
    var name: String { [tr("الفجر"), tr("الظهر"), tr("العصر"), tr("المغرب"), tr("العشاء")][rawValue] }
    var stone: Stone { Stone.allCases[rawValue] }
    var symbol: String { ["sun.horizon.fill", "sun.max.fill", "sun.min.fill", "sunset.fill", "moon.stars.fill"][rawValue] }
}

struct Place: Codable, Equatable, Hashable {
    var name: String, lat: Double, lon: Double, tz: String, country: String
    var timeZone: TimeZone { TimeZone(identifier: tz) ?? .current }
    /// الاسم بلغة الواجهة
    var title: String { tr(data: name) }

    static let riyadh = Place(name: "الرياض", lat: 24.7136, lon: 46.6753, tz: "Asia/Riyadh", country: "SA")
    static let cities: [Place] = [
        riyadh,
        .init(name: "مكة المكرمة", lat: 21.4225, lon: 39.8262, tz: "Asia/Riyadh", country: "SA"),
        .init(name: "المدينة المنورة", lat: 24.4672, lon: 39.6111, tz: "Asia/Riyadh", country: "SA"),
        .init(name: "جدة", lat: 21.4858, lon: 39.1925, tz: "Asia/Riyadh", country: "SA"),
        .init(name: "الدمام", lat: 26.4207, lon: 50.0888, tz: "Asia/Riyadh", country: "SA"),
        .init(name: "الأحساء", lat: 25.3833, lon: 49.5861, tz: "Asia/Riyadh", country: "SA"),
        .init(name: "بريدة", lat: 26.3260, lon: 43.9750, tz: "Asia/Riyadh", country: "SA"),
        .init(name: "الطائف", lat: 21.2703, lon: 40.4158, tz: "Asia/Riyadh", country: "SA"),
        .init(name: "تبوك", lat: 28.3838, lon: 36.5550, tz: "Asia/Riyadh", country: "SA"),
        .init(name: "حائل", lat: 27.5114, lon: 41.7208, tz: "Asia/Riyadh", country: "SA"),
        .init(name: "أبها", lat: 18.2164, lon: 42.5053, tz: "Asia/Riyadh", country: "SA"),
        .init(name: "جازان", lat: 16.8892, lon: 42.5511, tz: "Asia/Riyadh", country: "SA"),
        .init(name: "نجران", lat: 17.4917, lon: 44.1322, tz: "Asia/Riyadh", country: "SA"),
        .init(name: "الباحة", lat: 20.0129, lon: 41.4677, tz: "Asia/Riyadh", country: "SA"),
        .init(name: "سكاكا", lat: 29.9697, lon: 40.2064, tz: "Asia/Riyadh", country: "SA"),
        .init(name: "عرعر", lat: 30.9753, lon: 41.0381, tz: "Asia/Riyadh", country: "SA"),
        .init(name: "دبي", lat: 25.2048, lon: 55.2708, tz: "Asia/Dubai", country: "AE"),
        .init(name: "أبوظبي", lat: 24.4539, lon: 54.3773, tz: "Asia/Dubai", country: "AE"),
        .init(name: "الكويت", lat: 29.3759, lon: 47.9774, tz: "Asia/Kuwait", country: "KW"),
        .init(name: "الدوحة", lat: 25.2854, lon: 51.5310, tz: "Asia/Qatar", country: "QA"),
        .init(name: "المنامة", lat: 26.2235, lon: 50.5876, tz: "Asia/Bahrain", country: "BH"),
        .init(name: "مسقط", lat: 23.5880, lon: 58.3829, tz: "Asia/Muscat", country: "OM"),
        .init(name: "القاهرة", lat: 30.0444, lon: 31.2357, tz: "Africa/Cairo", country: "EG"),
        .init(name: "عمّان", lat: 31.9539, lon: 35.9106, tz: "Asia/Amman", country: "JO"),
        .init(name: "إسطنبول", lat: 41.0082, lon: 28.9784, tz: "Europe/Istanbul", country: "TR"),
        .init(name: "لندن", lat: 51.5072, lon: -0.1276, tz: "Europe/London", country: "GB"),
    ]
}

enum Method: String, CaseIterable, Identifiable, Codable {
    case auto, ummAlQura, mwl, egypt, karachi, northAmerica, dubai, kuwait, qatar, singapore, turkey
    var id: String { rawValue }
    var name: String {
        switch self {
        case .auto: return tr("تلقائي حسب الدولة")
        case .ummAlQura: return tr("أم القرى")
        case .mwl: return tr("رابطة العالم الإسلامي")
        case .egypt: return tr("الهيئة المصرية")
        case .karachi: return tr("جامعة كراتشي")
        case .northAmerica: return tr("أمريكا الشمالية")
        case .dubai: return tr("دبي")
        case .kuwait: return tr("الكويت")
        case .qatar: return tr("قطر")
        case .singapore: return tr("سنغافورة")
        case .turkey: return tr("تركيا")
        }
    }
    func resolved(_ country: String) -> Method {
        guard self == .auto else { return self }
        switch country {
        case "SA", "BH", "YE": return .ummAlQura
        case "AE", "OM": return .dubai
        case "KW": return .kuwait
        case "QA": return .qatar
        case "EG", "SD", "LY": return .egypt
        case "PK", "IN", "BD", "AF": return .karachi
        case "US", "CA": return .northAmerica
        case "SG", "MY", "ID": return .singapore
        case "TR": return .turkey
        default: return .mwl
        }
    }
    var params: CalculationParameters {
        switch self {
        case .auto, .mwl: return CalculationMethod.muslimWorldLeague.params
        case .ummAlQura: return CalculationMethod.ummAlQura.params
        case .egypt: return CalculationMethod.egyptian.params
        case .karachi: return CalculationMethod.karachi.params
        case .northAmerica: return CalculationMethod.northAmerica.params
        case .dubai: return CalculationMethod.dubai.params
        case .kuwait: return CalculationMethod.kuwait.params
        case .qatar: return CalculationMethod.qatar.params
        case .singapore: return CalculationMethod.singapore.params
        case .turkey: return CalculationMethod.turkey.params
        }
    }
}

/// مواقيت يوم واحد
struct DayTimes {
    let place: Place
    let times: [Date]      // بترتيب Salah
    let sunrise: Date
    subscript(_ s: Salah) -> Date { times[s.rawValue] }

    init?(_ day: Date, place: Place, method: Method, hanafi: Bool) {
        var g = Calendar(identifier: .gregorian); g.timeZone = place.timeZone
        let m = method.resolved(place.country)
        var p = m.params
        p.madhab = hanafi ? .hanafi : .shafi
        if abs(place.lat) > 48 { p.highLatitudeRule = .seventhOfTheNight }
        // تقويم أم القرى: العشاء برمضان بعد المغرب بساعتين
        if m == .ummAlQura {
            var h = Calendar(identifier: .islamicUmmAlQura); h.timeZone = place.timeZone
            if h.component(.month, from: day) == 9 { p.ishaInterval = 120 }
        }
        guard let t = PrayerTimes(coordinates: Coordinates(latitude: place.lat, longitude: place.lon),
                                  date: g.dateComponents([.year, .month, .day], from: day), calculationParameters: p) else { return nil }
        self.place = place
        times = [t.fajr, t.dhuhr, t.asr, t.maghrib, t.isha]
        sunrise = t.sunrise
    }
}

/// الوضع الحين: الصلاة الحالية والقادمة
struct Moment {
    let now: Date
    let today: DayTimes
    let current: Salah
    let next: Salah
    let nextTime: Date
    let previousTime: Date
    var progress: Double { min(1, max(0, now.timeIntervalSince(previousTime) / max(1, nextTime.timeIntervalSince(previousTime)))) }

    init?(_ now: Date = Date(), place: Place, method: Method, hanafi: Bool) {
        guard let t = DayTimes(now, place: place, method: method, hanafi: hanafi),
              let y = DayTimes(now.addingTimeInterval(-86400), place: place, method: method, hanafi: hanafi),
              let n = DayTimes(now.addingTimeInterval(86400), place: place, method: method, hanafi: hanafi) else { return nil }
        self.now = now; today = t
        let passed = Salah.allCases.filter { t[$0] <= now }
        if let c = passed.last {
            current = c; previousTime = t[c]
            if let nx = Salah(rawValue: c.rawValue + 1) { next = nx; nextTime = t[nx] } else { next = .fajr; nextTime = n[.fajr] }
        } else { current = .isha; previousTime = y[.isha]; next = .fajr; nextTime = t[.fajr] }
    }
}

enum QiblaMath {
    static func direction(_ p: Place) -> Double { Qibla(coordinates: Coordinates(latitude: p.lat, longitude: p.lon)).direction }
    static func distanceKm(_ p: Place) -> Int {
        let r = Double.pi / 180, a1 = p.lat * r, a2 = 21.4225 * r, d = (39.8262 - p.lon) * r
        return Int((6371 * acos(min(1, sin(a1) * sin(a2) + cos(a1) * cos(a2) * cos(d)))).rounded())
    }
}

/// المناسبات القادمة بالتقويم الهجري
struct Occasion: Identifiable {
    let ar: String, date: Date, days: Int
    var id: String { ar }
    var name: String { tr(data: ar) }
    private static let list = [("رمضان", 1, 9), ("عيد الفطر", 1, 10), ("يوم عرفة", 9, 12), ("عيد الأضحى", 10, 12), ("رأس السنة الهجرية", 1, 1), ("عاشوراء", 10, 1)]
    static func upcoming(_ now: Date, _ tz: TimeZone) -> [Occasion] {
        var h = Calendar(identifier: .islamicUmmAlQura); h.timeZone = tz
        let today = h.startOfDay(for: now)
        return list.compactMap { n, d, m in
            guard let x = h.nextDate(after: today.addingTimeInterval(-1), matching: DateComponents(month: m, day: d), matchingPolicy: .nextTime) else { return nil }
            let date = x.addingTimeInterval(-86400 * Double(Fmt.hijriShift))
            return Occasion(ar: n, date: date, days: h.dateComponents([.day], from: today, to: date).day ?? 0)
        }.filter { $0.days >= 0 }.sorted { $0.days < $1.days }
    }
}

/// الأوقات والتواريخ والأعداد بلغة الواجهة
enum Fmt {
    static var locale: Locale { Lang.locale }
    private static let lock = NSLock()
    private static var made: [String: DateFormatter] = [:]
    /// تجهيز المنسّق أغلى من استخدامه بكثير، فكل واحد ينعمل مرة ويتخزن
    private static func text(_ d: Date, _ f: String, _ tz: TimeZone, hijri: Bool = false) -> String {
        let k = "\(f)|\(tz.identifier)|\(hijri)|\(Lang.now.rawValue)"; lock.lock(); defer { lock.unlock() }
        if let m = made[k] { return m.string(from: d) }
        let m = DateFormatter()
        if hijri { m.calendar = Calendar(identifier: .islamicUmmAlQura); m.locale = Locale(identifier: Lang.en ? "en_US@numbers=latn;calendar=islamic-umalqura" : "ar_SA@numbers=latn;calendar=islamic-umalqura") } else { m.locale = locale }
        m.timeZone = tz; m.dateFormat = f; made[k] = m; return m.string(from: d)
    }
    static func time(_ d: Date, _ tz: TimeZone) -> String { text(d, "h:mm", tz) }
    static func ampm(_ d: Date, _ tz: TimeZone) -> String {
        if Lang.en { return text(d, "a", tz) }
        var c = Calendar(identifier: .gregorian); c.timeZone = tz; return c.component(.hour, from: d) < 12 ? "ص" : "م"
    }
    static func full(_ d: Date, _ tz: TimeZone) -> String { "\(time(d, tz)) \(ampm(d, tz))" }
    static func span(_ s: TimeInterval) -> String { let n = Int(s); return String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60) }
    /// فرق رؤية الهلال (يوم زيادة أو نقص)
    static var hijriShift = 0
    static func hijri(_ d0: Date, _ tz: TimeZone, _ f: String = "d MMMM yyyy") -> String { text(d0.addingTimeInterval(86400 * Double(hijriShift)), f, tz, hijri: true) }
    static func weekday(_ d: Date, _ tz: TimeZone) -> String { text(d, "EEEE", tz) }
    /// اسم اليوم مختصر: «أحد» بدون «الـ»، أو Sun
    static func shortWeekday(_ d: Date, _ tz: TimeZone) -> String { Lang.en ? text(d, "EEE", tz) : weekday(d, tz).replacingOccurrences(of: "ال", with: "") }
    static func dayMonth(_ d: Date, _ tz: TimeZone = .current) -> String { text(d, "d MMMM", tz) }

    // MARK: الأعداد
    /// العدد مع معدوده: مفرد، مثنى، جمع القلة (3 إلى 10)، والباقي. وبالإنجليزي مفرد وجمع
    private static func count(_ n: Int, _ one: String, _ two: String, _ few: String, _ many: String, _ en: (String, String)) -> String {
        if Lang.en { return "\(n) \(n == 1 ? en.0 : en.1)" }
        switch n { case 1: return one; case 2: return two; case 3...10: return "\(n) \(few)"; default: return "\(n) \(many)" }
    }
    static func times(_ n: Int) -> String { Lang.en ? (n == 1 ? "Once" : n == 2 ? "Twice" : "\(n) times") : count(n, "مرة واحدة", "مرتين", "مرات", "مرة", ("time", "times")) }
    static func days(_ n: Int) -> String { count(n, "يوم واحد", "يومين", "أيام", "يوم", ("day", "days")) }
    static func athkar(_ n: Int) -> String { count(n, "ذكر واحد", "ذكران", "أذكار", "ذكرًا", ("dhikr", "adhkar")) }
    static func minutes(_ n: Int) -> String { count(n, "دقيقة", "دقيقتين", "دقائق", "دقيقة", ("minute", "minutes")) }
    static func pages(_ n: Int) -> String { count(n, "صفحة وحدة", "صفحتين", "صفحات", "صفحة", ("page", "pages")) }
    static func words(_ n: Int) -> String { count(n, "كلمة وحدة", "كلمتين", "كلمات", "كلمة", ("word", "words")) }
    static func ayat(_ n: Int) -> String { count(n, "آية وحدة", "آيتين", "آيات", "آية", ("ayah", "ayat")) }
    static func chapters(_ n: Int) -> String { count(n, "باب واحد", "بابان", "أبواب", "بابًا", ("chapter", "chapters")) }
    static func rakaat(_ n: Int) -> String { count(n, "ركعة وحدة", "ركعتين", "ركعات", "ركعة", ("rak‘ah", "rak‘ahs")) }
    static func months(_ n: Int) -> String { count(n, "شهر", "شهرين", "أشهر", "شهر", ("month", "months")) }
    static func ajza(_ n: Int) -> String { count(n, "جزء واحد", "جزأين", "أجزاء", "جزءًا", ("juz", "juz")) }
    static func hadiths(_ n: Int) -> String { count(n, "حديث واحد", "حديثين", "أحاديث", "حديث", ("hadith", "hadiths")) }
    /// «22–24» تنقرا بنفس الترتيب جنب أي كلمة عربية
    static func range(_ a: Int, _ b: Int) -> String { "\u{2066}\(a)–\(b)\u{2069}" }
    static func money(_ v: Double) -> String { v.formatted(.number.locale(Locale(identifier: "en_US")).precision(.fractionLength(v == v.rounded() ? 0 : 2))) }
}
