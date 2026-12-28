import SwiftUI

/// أشكال ودجت شاشة القفل. نفس الرسم للودجت ولصفحة «شاشة القفل» داخل التطبيق
enum LockFace: String, CaseIterable, Identifiable {
    case next, dateNext, date, day, number, twoDate, prev, three, count, icon, short, morning, evening, times1, times2, all, today, moon, ramadan, athkar, dhikr, ayah
    var id: String { rawValue }
    private var info: (String, String, round: Bool, wide: Bool) {
        switch self {
        case .next: return (tr("الصلاة القادمة"), tr("وقت الصلاة القادمة، والباقي عليها."), true, true)
        case .dateNext: return (tr("التاريخ والصلاة القادمة"), tr("التاريخ، والصلاة القادمة، والباقي عليها."), false, true)
        case .date: return (tr("التاريخ"), tr("التاريخ الهجري أو الميلادي."), true, true)
        case .day: return (tr("اليوم والتاريخ"), tr("اسم اليوم مع التاريخ."), true, true)
        case .number: return (tr("رقم اليوم"), tr("رقم اليوم واسم الشهر فوقه."), true, true)
        case .twoDate: return (tr("التاريخ مع صلاتين"), tr("التاريخ مع الصلاة السابقة والقادمة."), false, true)
        case .prev: return (tr("الصلاة السابقة"), tr("وقت الصلاة السابقة، وكم مضى عليها."), true, true)
        case .three: return (tr("ثلاث مواقيت"), tr("اللي مضى، والقادم، واللي بعده."), false, true)
        case .count: return (tr("عدّاد الصلاة"), tr("ينزل قبل الأذان، ويطلع نص ساعة بعده مع علامة ✓."), false, true)
        case .icon: return (tr("الصلاة القادمة بأيقونة"), tr("أيقونة الوقت مع الاسم والباقي."), true, true)
        case .short: return (tr("الصلاة القادمة مختصرة"), tr("الاسم والوقت بسطر واحد كبير."), true, true)
        case .morning: return (tr("الفجر والشروق والظهر"), tr("ثلاث مواقيت، والنقطة على القادمة."), false, true)
        case .evening: return (tr("العصر والمغرب والعشاء"), tr("ثلاث مواقيت، والنقطة على القادمة."), false, true)
        case .times1: return (tr("مواقيت الصلاة 1"), tr("الفجر والشروق والظهر، مع إبراز القادمة."), false, true)
        case .times2: return (tr("مواقيت الصلاة 2"), tr("العصر والمغرب والعشاء، مع إبراز القادمة."), false, true)
        case .all: return (tr("كل المواقيت"), tr("ستة مواقيت بودجت واحد."), false, true)
        case .today: return (tr("اليوم"), tr("اسم اليوم مخطوط."), true, true)
        case .moon: return (tr("حالة القمر"), tr("شكل القمر الليلة مع اليوم الهجري."), true, true)
        case .ramadan: return (tr("كم باقي على رمضان"), tr("عدّ تنازلي لرمضان."), false, true)
        case .athkar: return (tr("أذكار الوقت"), tr("الصباح أو المساء أو النوم حسب الوقت. اضغطه يفتح وردك."), true, true)
        case .dhikr: return (tr("أذكار منوّعة"), tr("ذكر قصير يتبدّل كل ست ساعات."), false, true)
        case .ayah: return (tr("آيات قرآنية"), tr("آية قصيرة تتبدّل كل ست ساعات."), false, true)
        }
    }
    var title: String { info.0 }
    var about: String { info.1 }
    var round: Bool { info.round }
    var wide: Bool { info.wide }
    /// تختار له هجري أو ميلادي (iOS 17 وفوق)
    var dated: Bool { [.dateNext, .date, .day, .number, .twoDate].contains(self) }
    func link(_ d: LockData?) -> URL? {
        switch self {
        case .date, .day, .number, .today, .moon: return URL(string: "nazm://feature/calendar")
        case .ramadan: return URL(string: "nazm://feature/ramadan")
        case .athkar: return URL(string: "nazm://wird")
        case .dhikr: return URL(string: "nazm://home")
        case .ayah: return URL(string: d?.verse.a.map { "nazm://ayah/\($0)" } ?? "nazm://home")
        default: return URL(string: "nazm://prayer")
        }
    }
}

/// ميقات واحد من الستة: الخمس والشروق
struct LockSlot {
    let ar: String, symbol: String, time: Date, salah: Salah?
    /// «فجر» للمكان الضيق و«الفجر» للواسع، وبالإنجليزي اسم واحد
    var short: String { Lang.en ? name : ar }
    var name: String { salah?.name ?? tr("الشروق") }
    static func day(_ t: DayTimes) -> [LockSlot] {
        [LockSlot(ar: "فجر", symbol: "sunrise.fill", time: t[.fajr], salah: .fajr), LockSlot(ar: "شروق", symbol: "sun.horizon.fill", time: t.sunrise, salah: nil),
         LockSlot(ar: "ظهر", symbol: "sun.max.fill", time: t[.dhuhr], salah: .dhuhr), LockSlot(ar: "عصر", symbol: "sun.min.fill", time: t[.asr], salah: .asr),
         LockSlot(ar: "مغرب", symbol: "sunset.fill", time: t[.maghrib], salah: .maghrib), LockSlot(ar: "عشاء", symbol: "moon.stars.fill", time: t[.isha], salah: .isha)]
    }
}

/// كل اللي تحتاجه الأشكال في لحظة وحدة
struct LockData {
    let now: Date, tz: TimeZone, hijri: Bool, still: Bool
    /// ستة مواقيت اليوم، وبعد العشاء مواقيت بكرة
    let day: [LockSlot]
    let next: LockSlot, prev: LockSlot
    /// اللي مضى والقادم واللي بعده، والشروق معهم
    let around: [LockSlot]
    let verse: DailyText, dhikr: DailyText
    /// كل لحظة يتغيّر فيها شي، لجدول الودجت
    let changes: [Date]
    static let after: TimeInterval = 1800

    init?(_ now: Date, place: Place, method: Method = .auto, hanafi: Bool = false, hijri: Bool = true, still: Bool = false) {
        let days = [-1.0, 0, 1].compactMap { DayTimes(now.addingTimeInterval(86400 * $0), place: place, method: method, hanafi: hanafi) }.map(LockSlot.day)
        let flat = days.flatMap { $0 }
        guard days.count == 3, let i = flat.firstIndex(where: { $0.time > now }), i > 0, i + 1 < flat.count,
              let n = flat.first(where: { $0.salah != nil && $0.time > now }), let p = flat.last(where: { $0.salah != nil && $0.time <= now }) else { return nil }
        self.now = now; tz = place.timeZone; self.hijri = hijri; self.still = still
        day = days[i / 6]; next = n; prev = p; around = Array(flat[(i - 1)...(i + 1)])
        var g = Calendar(identifier: .gregorian); g.timeZone = place.timeZone
        let dawn = g.startOfDay(for: now), q = g.component(.hour, from: now) / 6
        let number = Int((dawn.timeIntervalSince1970 + Double(place.timeZone.secondsFromGMT(for: dawn))) / 86400) * 4 + q
        verse = LockText.pick(LockText.verses, number * 7); dhikr = LockText.pick(LockText.athkar, number * 5)
        let quarters = (1...4).map { dawn.addingTimeInterval(21600 * Double($0)) }
        changes = (flat.map(\.time) + flat.filter { $0.salah != nil }.map { $0.time.addingTimeInterval(Self.after) } + quarters).filter { $0 > now }.sorted()
    }
    func on(_ s: LockSlot) -> Bool { s.time == around[1].time }
    /// أول نص ساعة بعد الأذان
    var called: Bool { now.timeIntervalSince(prev.time) < Self.after }
    func time(_ s: LockSlot) -> String { Fmt.time(s.time, tz) }
    func full(_ s: LockSlot) -> String { Fmt.full(s.time, tz) }

    // MARK: التاريخ
    private var calendar: Calendar { var c = Calendar(identifier: hijri ? .islamicUmmAlQura : .gregorian); c.timeZone = tz; return c }
    private var parts: DateComponents { calendar.dateComponents([.year, .month, .day], from: hijri ? now.addingTimeInterval(86400 * Double(Fmt.hijriShift)) : now) }
    var dayNumber: Int { parts.day ?? 1 }
    var monthNumber: Int { parts.month ?? 1 }
    var year: Int { parts.year ?? 1448 }
    var stamp: String { String(format: "%d-%02d-%02d", year, monthNumber, dayNumber) }
    var month: String { (Lang.en ? (hijri ? LockText.hijriEn : LockText.gregEn) : hijri ? LockText.hijri : LockText.greg)[monthNumber - 1] }
    var longMonth: String { Lang.en ? month : (hijri ? LockText.hijriLong : LockText.gregLong)[monthNumber - 1] }
    var weekday: Int { var c = Calendar(identifier: .gregorian); c.timeZone = tz; return c.component(.weekday, from: now) - 1 }

    /// رمضان القادم: تاريخه الميلادي وكم باقي عليه بالأشهر الهجرية
    var ramadan: (date: String, left: String) {
        var h = Calendar(identifier: .islamicUmmAlQura); h.timeZone = tz
        var g = Calendar(identifier: .gregorian); g.timeZone = tz
        let shift = 86400 * Double(Fmt.hijriShift), today = h.startOfDay(for: now.addingTimeInterval(shift)), c = h.dateComponents([.year, .month, .day], from: today)
        if c.month == 9 { let all = h.range(of: .day, in: .month, for: today)?.count ?? 30, left = all - (c.day ?? 1); return (tr("اليوم \(c.day ?? 1)"), left == 0 ? tr("آخر يوم") : tr("باقي \(Fmt.days(left))")) }
        guard let first = h.date(from: DateComponents(year: (c.year ?? 1448) + ((c.month ?? 1) > 9 ? 1 : 0), month: 9, day: 1)) else { return ("", "") }
        let x = g.dateComponents([.year, .month, .day], from: first.addingTimeInterval(43200 - shift)), d = h.dateComponents([.month, .day], from: today, to: first)
        let m = d.month ?? 0, n = d.day ?? 0
        let months = Fmt.months(m)
        return (String(format: "%d / %02d / %02d", x.year ?? 0, x.month ?? 0, x.day ?? 0), tr("بعد ") + (m == 0 ? Fmt.days(n) : n == 0 ? months : tr("\(months) و \(n == 1 ? tr("يوم") : Fmt.days(n))")))
    }
    /// ورد الوقت، بنفس تقسيم التطبيق
    var wird: (name: String, symbol: String) {
        switch prev.salah {
        case .fajr: return (tr("أذكار الصباح"), "sun.max.fill")
        case .dhuhr: return (tr("أذكار الصلاة"), "hands.and.sparkles.fill")
        case .asr, .maghrib: return (tr("أذكار المساء"), "sunset.fill")
        default: return (tr("أذكار النوم"), "bed.double.fill")
        }
    }
    /// القمر الليلة: كم منوّر من وجهه، وهل هو يكبر
    var moon: (lit: Double, growing: Bool) {
        let t = (now.timeIntervalSince1970 / 86400 + 2440587.5 - 2451545) / 36525, r = Double.pi / 180
        let d = (297.8501921 + 445267.1114034 * t).truncatingRemainder(dividingBy: 360), m = (357.5291092 + 35999.0502909 * t) * r, a = (134.9633964 + 477198.8675055 * t) * r
        let i = 180 - d - 6.289 * sin(a) + 2.1 * sin(m) - 1.274 * sin(2 * d * r - a) - 0.658 * sin(2 * d * r) - 0.214 * sin(2 * a) - 0.11 * sin(d * r)
        return ((1 + cos(i * r)) / 2, (d + 360).truncatingRemainder(dividingBy: 360) < 180)
    }
}

enum LockText {
    static let hijri = ["محرم", "صفر", "ربيع الأول", "ربيع الآخر", "جمادى الأولى", "جمادى الآخرة", "رجب", "شعبان", "رمضان", "شوال", "ذو القعدة", "ذو الحجة"]
    static let greg = ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو", "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"]
    static let hijriLong = ["محـــــرم", "صفـــــــر", "ربيـــع الأول", "ربيـــع الآخر", "جمـــادى الأولى", "جمـــادى الآخرة", "رجـــــــب", "شعبـــــان", "رمضـــــان", "شـــــــوال", "ذو القعـــدة", "ذو الحجـــة"]
    static let gregLong = ["ينايـــــر", "فبرايــــر", "مــــــارس", "أبريـــــل", "مايـــــــو", "يونيـــــو", "يوليـــــو", "أغسطــس", "سبتمبــــر", "أكتوبــــر", "نوفمبــــر", "ديسمبــــر"]
    static let days = ["أحد", "إثنين", "ثلاثاء", "أربعاء", "خميس", "جمعة", "سبت"]
    static let daysLong = ["الأحـــــد", "الإثنيـــن", "الثلاثـــاء", "الأربعـــاء", "الخميـــس", "الجمعـــة", "السبـــــت"]

    static let hijriEn = ["Muharram", "Safar", "Rabi I", "Rabi II", "Jumada I", "Jumada II", "Rajab", "Shaban", "Ramadan", "Shawwal", "Dhul Qadah", "Dhul Hijjah"]
    static let gregEn = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    static let daysEn = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    /// اسم اليوم: «أحد» أو Sunday، والمختصر Sun
    static func day(_ i: Int, short: Bool = false) -> String { Lang.en ? (short ? String(daysEn[i].prefix(3)) : daysEn[i]) : days[i] }

    /// بدون التشكيل: كم حرف فعلًا
    static func letters(_ t: String) -> Int { t.unicodeScalars.filter { !(0x64B...0x670 ~= $0.value || 0x6D6...0x6ED ~= $0.value) }.count }
    static let verses = Daily.shared.ayat.filter { letters($0.t) <= 48 }
    static let athkar = Daily.shared.athkar.filter { letters($0.t) <= 43 }
    static func pick(_ l: [DailyText], _ n: Int) -> DailyText { l.isEmpty ? DailyText(t: "", s: "", a: nil) : l[((n % l.count) + l.count) % l.count] }
    /// يقسم النص سطرين متقاربين بدل سطر مليان وكلمة وحيدة
    static func halves(_ t: String) -> String {
        let w = t.split(separator: " ").map(String.init), all = letters(t)
        guard all > 20, w.count > 2 else { return t }
        let cut = (1..<w.count).min { a, b in abs(all - 2 * letters(w[..<a].joined(separator: " "))) < abs(all - 2 * letters(w[..<b].joined(separator: " "))) }!
        return w[..<cut].joined(separator: " ") + "\n" + w[cut...].joined(separator: " ")
    }
}

/// الرسم: قياسه 160×72 للعريض و72×72 للدائري، ويكبر ويصغر مع الجوال
struct LockView: View {
    let face: LockFace, d: LockData
    var round = false
    var body: some View {
        GeometryReader { g in
            LockArt(face: face, d: d, round: round, k: round ? min(g.size.width, g.size.height) / 72 : min(g.size.width / 160, g.size.height / 72)).frame(width: g.size.width, height: g.size.height)
        }
        .foregroundStyle(.white).environment(\.layoutDirection, Lang.direction).environment(\.locale, Locale(identifier: "en")).environment(\.colorScheme, .dark)
    }
}

private struct LockArt: View {
    enum W: String {
        case light = "NazmLock-Light", mid = "NazmLock-Regular", bold = "NazmLock-SemiBold"
        /// خطنا عربي وأرقام بس، فالإنجليزي بخط النظام
        func font(_ s: CGFloat) -> Font { Lang.en ? .system(size: s * 0.96, weight: self == .light ? .regular : self == .mid ? .medium : .semibold) : .custom(rawValue, fixedSize: s) }
    }
    let face: LockFace, d: LockData, round: Bool, k: CGFloat

    // MARK: قطع مشتركة
    private func row(_ t: Text, _ s: CGFloat, _ w: W, _ h: CGFloat) -> some View {
        t.font(w.font(s * k)).lineLimit(1).minimumScaleFactor(0.65).fixedSize(horizontal: false, vertical: true).frame(height: h * k)
    }
    private func t(_ s: String, _ size: CGFloat = 15.4, _ w: W = .light, h: CGFloat = 19.5) -> some View { row(Text(verbatim: s).monospacedDigit(), size, w, h) }
    /// التاريخ أرقام بس، فاتجاهه من اليسار
    private func date(_ s: String, _ size: CGFloat = 14.8, h: CGFloat = 19.5) -> some View { row(Text(verbatim: s), size, .light, h).environment(\.layoutDirection, .leftToRight) }
    /// عدّاد حي: ينزل للصلاة القادمة، ويطلع من السابقة
    private func clock(_ s: LockSlot, _ size: CGFloat = 15.4, _ w: W = .mid, h: CGFloat = 19.5) -> some View {
        row(d.still ? Text(verbatim: Fmt.span(abs(s.time.timeIntervalSince(d.now)))).monospacedDigit() : Text(s.time, style: .timer).monospacedDigit(), size, w, h)
    }
    private func long(_ s: String, _ size: CGFloat) -> some View { Text(verbatim: s).font(Lang.en ? .system(size: size * k * 0.8, weight: .semibold) : .custom("Amiri-Bold", fixedSize: size * k)).lineLimit(1).minimumScaleFactor(0.4) }
    /// الكلمة المخطوطة بالعربي، وبالإنجليزي بخط مزخرف من النظام يملأ نفس المكان
    @ViewBuilder private func inked(_ s: String, _ art: Thuluth) -> some View {
        if Lang.en { Text(verbatim: s).font(.system(size: 34 * k, weight: .bold, design: .serif)).lineLimit(1).minimumScaleFactor(0.3) } else { art }
    }
    private func faded(_ n: Int, _ size: CGFloat) -> some View {
        Text(verbatim: "\(n)").font(.system(size: size * k, weight: .semibold, design: .rounded)).foregroundStyle(LinearGradient(colors: [.white.opacity(0.62), .white.opacity(0.26)], startPoint: .top, endPoint: .bottom)).fixedSize()
    }
    private func bar(_ h: CGFloat) -> some View { Rectangle().fill(.white.opacity(0.45)).frame(width: 0.7, height: h * k) }
    private func box(_ on: Bool, _ r: CGFloat) -> some View { RoundedRectangle(cornerRadius: r * k, style: .continuous).fill(.white.opacity(on ? 0.24 : 0)) }

    private func list(_ l: [LockSlot], _ w: W, dim: Bool) -> some View {
        VStack(spacing: 0) {
            ForEach(l, id: \.time) { s in
                HStack(spacing: 5 * k) {
                    Circle().strokeBorder(.white, lineWidth: max(0.8, k)).background(Circle().fill(.white.opacity(d.on(s) ? 1 : 0))).frame(width: 9.5 * k, height: 9.5 * k)
                    t(s.name, 15.2, w).frame(maxWidth: .infinity, alignment: .leading)
                    t(d.time(s), 15.2, w).frame(width: 48 * k, alignment: .trailing)
                }
                .opacity(dim && !d.on(s) ? 0.6 : 1)
            }
        }
        .padding(.horizontal, 22 * k)
    }
    private func columns(_ l: [LockSlot]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(l.enumerated()), id: \.offset) { i, s in
                if i > 0 { bar(42).opacity(d.on(s) || d.on(l[i - 1]) ? 0 : 1) }
                VStack(spacing: 0) { t(s.short, 14.5, h: 18.5); t(d.time(s), 13.2, h: 18.5) }.frame(width: 49 * k, height: 58 * k).background(box(d.on(s), 8)).opacity(d.on(s) ? 1 : 0.62)
            }
        }
    }
    private func half(_ l: [LockSlot]) -> some View {
        VStack(spacing: 3 * k) {
            ForEach(l, id: \.time) { s in
                HStack(spacing: 2) { t(s.short, 12, h: 18); Spacer(minLength: 0); t(d.time(s), 12, h: 18) }.padding(.horizontal, 5 * k).background(box(d.on(s), 5)).opacity(d.on(s) ? 1 : 0.66)
            }
        }
        .frame(width: 76 * k)
    }

    var body: some View { if round { small } else { wide } }

    // MARK: الدائري
    @ViewBuilder private var small: some View {
        switch face {
        case .prev: trio(d.prev)
        case .date: VStack(spacing: 0) { date("\(d.dayNumber)-\(d.monthNumber)"); date(String(d.year)) }
        case .day: VStack(spacing: 0) { long(LockText.day(d.weekday, short: true), 14.5).frame(height: 18 * k); faded(d.dayNumber, 21).frame(height: 22 * k); t(d.month, 12.5, h: 17).frame(width: 52 * k) }
        case .number: ZStack { faded(d.dayNumber, 38); long(d.longMonth, 15.5).frame(width: 60 * k).offset(y: k) }
        case .icon: VStack(spacing: 2 * k) { Image(systemName: d.next.symbol).font(.system(size: 17 * k)).frame(height: 20 * k); t(d.time(d.next), 14.5, .mid, h: 17) }
        case .short: VStack(spacing: 0) { t(d.next.short, 16.2); t(d.time(d.next), 16.2, .mid) }
        case .today: inked(LockText.day(d.weekday, short: true), Thuluth.day(d.weekday)).frame(width: 60 * k, height: 21 * k)
        case .moon: VStack(spacing: 3 * k) { MoonFace(moon: d.moon).frame(width: 30 * k, height: 30 * k); t("\(d.dayNumber)", 14.5, .bold, h: 17) }
        case .athkar: Image(systemName: d.wird.symbol).font(.system(size: 25 * k))
        default: trio(d.next)
        }
    }
    private func trio(_ s: LockSlot) -> some View {
        VStack(spacing: 0) { t(s.short, 14.5, .mid, h: 18); t(d.time(s), 14.5, .mid, h: 18); clock(s, 11.6, .light, h: 15).opacity(0.8).frame(width: 60 * k) }.multilineTextAlignment(.center)
    }

    // MARK: العريض
    @ViewBuilder private var wide: some View {
        switch face {
        case .next: big(d.next)
        case .prev: big(d.prev)
        case .dateNext:
            VStack(spacing: 0) { date(d.stamp); HStack(spacing: 9 * k) { t(d.next.name); t(d.time(d.next)) }; clock(d.next).opacity(0.85) }.multilineTextAlignment(.center)
        case .date:
            HStack(spacing: 10 * k) { Text(verbatim: "\(d.dayNumber)").font(.system(size: 39 * k, weight: .semibold)).fixedSize(); VStack(spacing: 0) { t(d.month, 15.4, h: 19); t(String(d.year), 15.4, .bold, h: 19).opacity(0.8) } }.padding(.horizontal, 8 * k)
        case .day:
            VStack(spacing: 0) {
                long(Lang.en ? LockText.day(d.weekday) : LockText.daysLong[d.weekday], 24).frame(height: 30 * k).offset(y: -k)
                HStack(spacing: 6 * k) { faded(d.dayNumber, 34); VStack(spacing: 0) { t(d.month, 14, h: 16); t(String(d.year), 14, .bold, h: 16).opacity(0.8) } }.frame(height: 34 * k)
            }
        case .number: ZStack { faded(d.dayNumber, 54); long(d.longMonth, 30).offset(y: 2 * k) }.padding(.horizontal, 8 * k)
        case .twoDate:
            VStack(spacing: 0) { date(d.stamp); HStack(spacing: 0) { pair(d.prev).opacity(0.62); Spacer(minLength: 0); pair(d.next) }.frame(width: 114 * k) }
        case .three: list(d.around, .light, dim: true)
        case .morning: list(Array(d.day[0..<3]), .mid, dim: false)
        case .evening: list(Array(d.day[3..<6]), .mid, dim: false)
        case .times1: columns(Array(d.day[0..<3]))
        case .times2: columns(Array(d.day[3..<6]))
        case .all: HStack(spacing: 0) { half([d.day[0], d.day[2], d.day[4]]); bar(58); half([d.day[1], d.day[3], d.day[5]]) }
        case .count:
            let s = d.called ? d.prev : d.next
            VStack(spacing: 0) {
                HStack(spacing: 4 * k) { t(s.name, 15.4, h: 19); t(d.time(s), 15.4, .bold, h: 19); if d.called { Image(systemName: "checkmark").font(.system(size: 11 * k, weight: .bold)) } }.opacity(0.85)
                clock(s, 18.5, .bold, h: 23).opacity(0.9)
            }
            .multilineTextAlignment(.center)
        case .icon:
            HStack(spacing: 9 * k) {
                Image(systemName: d.next.symbol).font(.system(size: 25 * k)).frame(width: 33 * k)
                VStack(alignment: .leading, spacing: 0) { t(d.next.name); t(d.full(d.next)).opacity(0.85); clock(d.next, 15.4, .light).opacity(0.66) }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 7 * k)
        case .short: VStack(spacing: 0) { t("\(d.next.name) \(d.full(d.next))", 18.3, h: 23); clock(d.next, 15.2, .light, h: 20).opacity(0.85) }.multilineTextAlignment(.center)
        case .today: inked(LockText.day(d.weekday), Thuluth.day(d.weekday)).frame(width: 140 * k, height: 42 * k)
        case .moon:
            HStack(spacing: 20 * k) {
                MoonFace(moon: d.moon).frame(width: 31 * k, height: 31 * k)
                VStack(spacing: 0) { t("\(d.dayNumber)", 21, .bold, h: 26); inked(d.month, Thuluth.month(d.monthNumber - 1)).frame(width: 86 * k, height: 30 * k) }
            }
            .padding(.horizontal, 10 * k)
        case .ramadan: let r = d.ramadan; VStack(spacing: 0) { t(tr("رمضان"), 15.6, .bold); if r.date.contains("/") { date(r.date) } else { t(r.date) }; t(r.left) }
        case .athkar: HStack(spacing: 10 * k) { Image(systemName: d.wird.symbol).font(.system(size: 25 * k)); t(d.wird.name, 16.6, .bold, h: 24) }
        case .dhikr:
            Text(verbatim: LockText.halves(d.dhikr.t)).font(.system(size: (LockText.letters(d.dhikr.t) < 34 ? 15.5 : 13.5) * k)).lineSpacing(2 * k).lineLimit(3).minimumScaleFactor(0.6).multilineTextAlignment(.center).padding(.horizontal, 5 * k)
        case .ayah:
            let n = LockText.letters(d.verse.t), s = (n < 26 ? 19.5 : n < 40 ? 17 : 15) * k, o = Font.custom("Amiri-Regular", fixedSize: s * 0.8)
            (Text(verbatim: "﴿ ").font(o) + Text(verbatim: LockText.halves(d.verse.t)) + Text(verbatim: " ﴾").font(o)).font(.custom("KFGQPCHAFSUthmanicScript-Regula", fixedSize: s))
                .lineSpacing(k).lineLimit(3).minimumScaleFactor(0.6).multilineTextAlignment(.center).padding(.horizontal, 3 * k)
        }
    }
    private func big(_ s: LockSlot) -> some View { VStack(spacing: 0) { t(s.name, 15.6); t(d.full(s), 15.6, .mid); clock(s, 15.6).opacity(0.85) }.multilineTextAlignment(.center) }
    private func pair(_ s: LockSlot) -> some View { VStack(spacing: 0) { t(s.name); t(d.time(s)) } }
}

/// وجه القمر الليلة: المنوّر أبيض، والباقي ظل خفيف
struct MoonFace: View {
    let moon: (lit: Double, growing: Bool)
    var body: some View {
        Canvas { c, s in
            let r = min(s.width, s.height) / 2, m = CGPoint(x: s.width / 2, y: s.height / 2), side: CGFloat = moon.growing ? 1 : -1, bulge = CGFloat(2 * moon.lit - 1)
            c.fill(Path(ellipseIn: CGRect(x: m.x - r, y: m.y - r, width: 2 * r, height: 2 * r)), with: .color(.white.opacity(0.2)))
            var p = Path(); let n = 48
            for i in 0...n { let a = (CGFloat(i) / CGFloat(n) - 0.5) * .pi, q = CGPoint(x: m.x + side * r * cos(a), y: m.y + r * sin(a)); if i == 0 { p.move(to: q) } else { p.addLine(to: q) } }
            for i in 0...n { let a = (0.5 - CGFloat(i) / CGFloat(n)) * .pi; p.addLine(to: CGPoint(x: m.x - side * bulge * r * cos(a), y: m.y + r * sin(a))) }
            p.closeSubpath(); c.fill(p, with: .color(.white))
        }
        .environment(\.layoutDirection, .leftToRight).accessibilityLabel(tr("القمر منوّر \(Int((moon.lit * 100).rounded())) بالمية"))
    }
}
