import Foundation

/// شهر هجري كامل (أم القرى) بأيامه الميلادية ومناسباته، للتقويم والودجت
struct HijriMonth {
    struct Day: Identifiable { let n: Int, greg: Int, today: Bool, mark: Stone?, note: String?; var id: Int { n } }
    let name: String, short: String, greg: String, lead: Int, days: [Day], todayNumber: Int

    init(_ now: Date, shift: Int = 0, tz: TimeZone) {
        var h = Calendar(identifier: .islamicUmmAlQura); h.timeZone = tz
        var g = Calendar(identifier: .gregorian); g.timeZone = tz
        let moon = Double(Fmt.hijriShift), noon = h.startOfDay(for: now).addingTimeInterval(43200 + 86400 * moon)
        let first = h.date(from: h.dateComponents([.year, .month], from: noon))!.addingTimeInterval(43200)
        let base = h.date(byAdding: .month, value: shift, to: first)!
        let y = h.component(.year, from: base), mo = h.component(.month, from: base), cur = h.component(.day, from: noon)
        todayNumber = cur
        let count = h.range(of: .day, in: .month, for: base)!.count
        let events: [Int: [(Int, String)]] = [1: [(1, tr("رأس السنة الهجرية")), (10, tr("عاشوراء"))], 9: [(1, tr("رمضان"))], 10: [(1, tr("عيد الفطر"))], 12: [(9, tr("يوم عرفة")), (10, tr("عيد الأضحى"))]]
        let f = DateFormatter(); f.calendar = h; f.timeZone = tz; f.locale = Locale(identifier: Lang.en ? "en_US@numbers=latn;calendar=islamic-umalqura" : "ar_SA@numbers=latn;calendar=islamic-umalqura"); f.dateFormat = "MMMM"
        short = f.string(from: base); name = "\(short) \(y)"
        let real = { (d: Int) in base.addingTimeInterval(86400 * (Double(d - 1) - moon)) }
        let e = DateFormatter(); e.calendar = g; e.timeZone = tz; e.locale = Fmt.locale; e.dateFormat = "MMMM"
        let a = e.string(from: real(1)), b = e.string(from: real(count)); greg = "\(a == b ? a : "\(a) – \(b)") \(g.component(.year, from: real(count)))"
        lead = g.component(.weekday, from: real(1)) - 1
        days = (1...count).map { d in
            let ev = events[mo]?.first { $0.0 == d }
            // أيام التشريق ما تنصام، فالثالث عشر من ذي الحجة مو من البيض
            let white = (13...15).contains(d) && mo != 9 && !(mo == 12 && d == 13)
            return Day(n: d, greg: g.component(.day, from: real(d)), today: shift == 0 && d == cur, mark: ev != nil ? .agate : (white ? .moon : nil), note: ev?.1 ?? (white ? tr("الأيام البيض") : nil))
        }
    }
}
