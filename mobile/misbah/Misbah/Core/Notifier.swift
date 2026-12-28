import UserNotifications
import BackgroundTasks

/// نصوص التنبيهات: أحاديث وأدعية قصيرة من adhan.json (مقصوصة من كتب الحديث والمصحف)، وكل تنبيه ياخذ اللي بعده
struct AdhanTexts: Decodable {
    struct Line: Decodable, Equatable { let t: String, s: String, p: [Int]?; var full: String { "\(t)\n(\(s))" } }
    let at, pre, iq: [Line]
    static let shared: AdhanTexts = Bundle.main.url(forResource: "adhan", withExtension: "json").flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(AdhanTexts.self, from: $0) } ?? AdhanTexts(at: [], pre: [], iq: [])

    enum Kind: String { case pre, at, iqama }
    /// n رقم الصلاة من أول الزمن: يزيد واحد مع كل صلاة، فما يتكرر نص إلا بعد ما تخلص القائمة كلها
    func line(_ k: Kind, _ s: Salah, _ n: Int) -> Line? {
        func pick(_ l: [Line], _ i: Int) -> Line? { l.isEmpty ? nil : l[((i % l.count) + l.count) % l.count] }
        switch k {
        case .at:
            let own = at.filter { $0.p?.contains(s.rawValue) == true }, all = at.filter { $0.p == nil }, day = n / 5
            // حديث يخص الصلاة نفسها (الفجر، العصر، العشاء) كل ثالث يوم، والباقي من القائمة العامة
            return !own.isEmpty && (day + s.rawValue) % 3 == 0 ? pick(own, day / 3) : pick(all, n * 7)
        case .pre: return pick(pre, n)
        case .iqama: return n % 4 == 0 ? pick(iq, n / 4) : pick(pre, n + pre.count / 2)
        }
    }
}

enum Notifier {
    static let refreshID = "app.kon.nazm.refresh"
    private static let limit = 64          // آبل ما تحفظ أكثر من 64 تنبيه مجدول

    static func ask() async -> Bool { (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false }

    // MARK: التنبيه الواحد
    struct Item: Equatable { var id: String, kind: AdhanTexts.Kind, salah: Salah, at: Date, title: String, body: String, day: String }

    static func minutes(_ n: Int) -> String { Fmt.minutes(n) }
    static func friday(_ d: Date, _ tz: TimeZone) -> Bool { var g = Calendar(identifier: .gregorian); g.timeZone = tz; return g.component(.weekday, from: d) == 6 }
    static func number(_ d: Date, _ s: Salah, _ tz: TimeZone) -> Int { Int(((d.timeIntervalSince1970 + Double(tz.secondsFromGMT(for: d))) / 86400).rounded(.down)) * 5 + s.rawValue }

    static func item(_ k: AdhanTexts.Kind, _ s: Salah, adhan: Date, _ p: Prefs, shift: Int = 0) -> Item {
        let tz = p.place.timeZone, jumua = s == .dhuhr && friday(adhan, tz), name = jumua ? tr("الجمعة") : s.name, n = number(adhan, s, tz) + shift
        var g = Calendar(identifier: .gregorian); g.timeZone = tz
        let c = g.dateComponents([.year, .month, .day], from: adhan), day = String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        let title: String, first: String, at: Date
        switch k {
        case .at: title = tr("أذان \(name)"); first = tr("يحين الآن موعد أذان \(name) حسب توقيت \(p.place.title)"); at = adhan
        case .pre: title = tr("أذان \(name) بعد قليل"); first = tr("أذان \(name) بعد \(minutes(p.remindBefore))"); at = adhan.addingTimeInterval(-60 * Double(p.remindBefore))
        case .iqama:
            let gap = p.iqama[s.rawValue], lead = min(p.iqamaBefore, max(0, gap - 1))
            title = lead == 0 ? tr("إقامة \(name)") : tr("الإقامة بعد قليل")
            first = lead == 0 ? tr("يحين الآن موعد إقامة صلاة \(name)") : tr("الإقامة لصلاة \(name) بعد \(minutes(lead))"); at = adhan.addingTimeInterval(60 * Double(gap - lead))
        }
        let line = p.notifyDua ? AdhanTexts.shared.line(k, s, n) : nil
        return Item(id: "\(k.rawValue)-\(day)-\(s.rawValue)", kind: k, salah: s, at: at, title: title, body: line.map { "\(first)\n\n\($0.full)" } ?? first, day: day)
    }

    /// كل تنبيهات الصلاة الجاية مرتبة بوقتها
    static func upcoming(_ p: Prefs, from now: Date = Date(), days: Int = 14) -> [Item] {
        guard p.notifyPrayers || p.notifyIqama else { return [] }
        var r: [Item] = []
        for d in 0..<days {
            guard let t = DayTimes(now.addingTimeInterval(86400 * Double(d)), place: p.place, method: p.method, hanafi: p.hanafi) else { continue }
            for s in Salah.allCases {
                if p.notifyPrayers { if p.remindBefore > 0 { r.append(item(.pre, s, adhan: t[s], p)) }; r.append(item(.at, s, adhan: t[s], p)) }
                // الجمعة إقامتها بعد الخطبة، فما لها وقت ثابت ننبه عليه
                if p.notifyIqama, !(s == .dhuhr && friday(t[s], p.place.timeZone)) { r.append(item(.iqama, s, adhan: t[s], p)) }
            }
        }
        return r.filter { $0.at > now }.sorted { $0.at < $1.at }
    }

    private static func content(_ i: Item) -> UNMutableNotificationContent {
        let n = UNMutableNotificationContent()
        n.title = i.title; n.body = i.body; n.sound = .default; n.threadIdentifier = "prayer"; n.categoryIdentifier = i.kind.rawValue
        n.interruptionLevel = .timeSensitive; n.relevanceScore = i.kind == .at ? 1 : 0.7
        n.userInfo = ["kind": i.kind.rawValue, "salah": i.salah.rawValue, "day": i.day]
        return n
    }
    /// تنبيه تجربة بعد خمس ثواني، بنفس شكل الحقيقي
    static func test(_ i: Item) {
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "try", content: content(i), trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)))
    }

    // MARK: الجدولة
    /// رقم اليوم الهجري على أيقونة التطبيق: تنبيهات صامتة نص الليل، بدون صوت ولا رسالة
    private static func badge(_ p: Prefs, _ c: UNUserNotificationCenter, days: Int) {
        guard p.hijriBadge else { c.setBadgeCount(0); return }
        var h = Calendar(identifier: .islamicUmmAlQura); h.timeZone = p.place.timeZone
        var g = Calendar(identifier: .gregorian); g.timeZone = p.place.timeZone
        func day(_ d: Date) -> Int { h.component(.day, from: d.addingTimeInterval(86400 * Double(p.hijriShift))) }
        c.setBadgeCount(day(Date()))
        for i in 1...days {
            let d = g.startOfDay(for: Date().addingTimeInterval(86400 * Double(i))), n = UNMutableNotificationContent(); n.badge = NSNumber(value: day(d.addingTimeInterval(3600)))
            var k = g.dateComponents([.year, .month, .day], from: d); k.hour = 0; k.minute = 1; k.timeZone = p.place.timeZone
            c.add(UNNotificationRequest(identifier: "badge-\(i)", content: n, trigger: UNCalendarNotificationTrigger(dateMatching: k, repeats: false)))
        }
    }

    /// المتكرر أول، ثم رقم اليوم، والباقي كله للصلوات الأقرب فالأقرب. وتنجدد مع كل فتحة للتطبيق ومع التحديث بالخلفية
    @MainActor static func reschedule(_ p: Prefs) {
        let c = UNUserNotificationCenter.current()
        c.removeAllPendingNotificationRequests()
        var used = 0
        func daily(_ on: Bool, _ id: String, _ title: String, _ body: String, _ comps: DateComponents) {
            guard on else { return }
            let n = UNMutableNotificationContent(); n.title = title; n.body = body; n.sound = .default; n.threadIdentifier = id; n.userInfo = ["kind": id]
            c.add(UNNotificationRequest(identifier: id, content: n, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: true))); used += 1
        }
        func at(_ m: Int) -> DateComponents { DateComponents(hour: m / 60, minute: m % 60) }
        daily(p.notifyMorning, "morning", tr("أذكار الصباح"), tr("ابدأ يومك بذكر الله."), at(p.morningAt))
        daily(p.notifyEvening, "evening", tr("أذكار المساء"), tr("حان وقت أذكار المساء."), at(p.eveningAt))
        daily(p.notifySleep, "sleep", tr("أذكار النوم"), tr("قبل ما تنام، اختم يومك بالذكر."), at(p.sleepAt))
        daily(p.notifyKahf, "kahf", tr("سورة الكهف"), tr("اليوم الجمعة، لا تنسَ سورة الكهف والصلاة على النبي ﷺ."), DateComponents(hour: 9, minute: 0, weekday: 6))
        // تذكير القرآن: خمس أيام قدّام، بنص يومها هي
        if p.notifyQuran {
            for (k, q) in Hifz.shared.reminders(p.place.timeZone).enumerated() {
                let n = UNMutableNotificationContent(); n.title = q.title; n.body = q.body; n.sound = .default; n.threadIdentifier = "quran"; n.userInfo = ["kind": "quran"]
                var g = Calendar(identifier: .gregorian); g.timeZone = p.place.timeZone; var d = g.dateComponents([.year, .month, .day, .hour, .minute], from: q.at); d.timeZone = p.place.timeZone
                c.add(UNNotificationRequest(identifier: "quran-\(k)", content: n, trigger: UNCalendarNotificationTrigger(dateMatching: d, repeats: false))); used += 1
            }
        }

        // رفيق الحفظ، ورمضان، وقيام الليل، والزكاة: كل واحد بوقته هو
        func once(_ id: String, _ kind: String, _ title: String, _ body: String, _ when: Date) {
            guard when > Date() else { return }
            let n = UNMutableNotificationContent(); n.title = title; n.body = body; n.sound = .default; n.threadIdentifier = kind; n.userInfo = ["kind": kind]; if kind == "suhoor" || kind == "qiyam" { n.interruptionLevel = .timeSensitive }
            var g = Calendar(identifier: .gregorian); g.timeZone = p.place.timeZone; var d = g.dateComponents([.year, .month, .day, .hour, .minute], from: when); d.timeZone = p.place.timeZone
            c.add(UNNotificationRequest(identifier: id, content: n, trigger: UNCalendarNotificationTrigger(dateMatching: d, repeats: false))); used += 1
        }
        for r in PlanStore.shared.reminders(p.place.timeZone) {
            let n = UNMutableNotificationContent(); n.title = r.title; n.body = r.body; n.sound = .default; n.threadIdentifier = "plan"; n.userInfo = ["kind": "plan"]
            c.add(UNNotificationRequest(identifier: r.id, content: n, trigger: UNCalendarNotificationTrigger(dateMatching: r.at, repeats: false))); used += 1
        }
        if Nafis.shared.active, p.notifyQuran || PlanStore.shared.plan?.minute != nil, PlanStore.shared.week().takes > 0 {
            daily(true, "report", tr("تقرير الحفظ الأسبوعي"), tr("أسبوعك مع القرآن جاهز. شوفه وشاركه مع شيخك."), DateComponents(hour: 20, minute: 0, weekday: 7))
        }
        if p.suhoor > 0 {
            let r = RamadanDays(Date(), tz: p.place.timeZone, shift: p.hijriShift)
            for d in (r.today ?? 1)..<min(r.count + 1, (r.today ?? 1) + 6) { if let t = DayTimes(r.date(d), place: p.place, method: p.method, hanafi: p.hanafi) { once("suhoor-\(d)", "suhoor", tr("وقت السحور"), tr("باقي \(minutes(p.suhoor)) على أذان الفجر."), t[.fajr].addingTimeInterval(-60 * Double(p.suhoor))) } }
        }
        if p.qiyam { for d in 0..<5 { if let n = Night(Date().addingTimeInterval(86400 * Double(d)), p) { once("qiyam-\(d)", "qiyam", tr("الثلث الأخير"), tr("بدأ الثلث الأخير من الليل، والفجر \(Fmt.full(n.end, p.place.timeZone))."), n.last) } } }
        if let z = SeasonStore.shared.data.paid { once("zakat", "zakat", tr("موعد زكاتك"), tr("مرّت سنة هجرية على آخر زكاة. احسبها من جديد."), Calendar.current.startOfDay(for: ZakatView.next(z)).addingTimeInterval(10 * 3600)) }

        let per = (p.notifyPrayers ? (p.remindBefore > 0 ? 10 : 5) : 0) + (p.notifyIqama ? 5 : 0), days = per > 10 ? 4 : (per > 5 ? 6 : 8)
        badge(p, c, days: days); if p.hijriBadge { used += days }
        let all = upcoming(p), take = Array(all.prefix(limit - used))
        for (k, i) in take.enumerated() {
            let n = content(i)
            if k == take.count - 1 { n.body += tr("\n\nافتح نَظْم عشان تكمّل التنبيهات.") }   // آخر تنبيه مجدول: بعده ما يجي شي إلا إذا انفتح التطبيق
            var g = Calendar(identifier: .gregorian); g.timeZone = p.place.timeZone
            var comps = g.dateComponents([.year, .month, .day, .hour, .minute], from: i.at); comps.timeZone = p.place.timeZone
            c.add(UNNotificationRequest(identifier: i.id, content: n, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }
        NSLog("MISBAH notify \(take.count) of \(all.count), used \(used), last \(take.last?.id ?? "-")")
    }

    /// نطلب من النظام يصحّي التطبيق مرة باليوم يجدد التنبيهات، حتى لو ما فتحته
    static func planRefresh() {
        let r = BGAppRefreshTaskRequest(identifier: refreshID); r.earliestBeginDate = Date().addingTimeInterval(12 * 3600)
        try? BGTaskScheduler.shared.submit(r)
    }
}

/// اللمس على التنبيه وأزراره: «صلّيت» تنوّر الحجر بدون ما ينفتح التطبيق، و«أذكار الأذان» تفتحها على طول
final class NotifyDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotifyDelegate()
    func start() {
        let c = UNUserNotificationCenter.current(); c.delegate = self
        let done = UNNotificationAction(identifier: "done", title: tr("صلّيت"), options: [], icon: UNNotificationActionIcon(systemImageName: "checkmark.circle"))
        let dhikr = UNNotificationAction(identifier: "dhikr", title: tr("أذكار الأذان"), options: .foreground, icon: UNNotificationActionIcon(systemImageName: "hands.and.sparkles"))
        c.setNotificationCategories([
            UNNotificationCategory(identifier: "at", actions: [dhikr, done], intentIdentifiers: []),
            UNNotificationCategory(identifier: "iqama", actions: [done], intentIdentifiers: []),
        ])
    }
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .list, .sound] }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse) async {
        let u = r.notification.request.content.userInfo, kind = u["kind"] as? String ?? "", action = r.actionIdentifier
        let salah = (u["salah"] as? Int).flatMap(Salah.init(rawValue:)), day = u["day"] as? String
        await MainActor.run {
            let m = AppModel.shared
            if action == "done" { if let salah, let day { m.prayed(salah, day) }; return }
            m.show {
                switch kind {
                case "at": m.openCategory = Library.shared.category("h15")
                case "morning", "evening": m.openCategory = Library.shared.category(kind)
                case "sleep": m.openCategory = Library.shared.category("h28")
                case "kahf": m.read(ayah: Mushaf.shared.surahs[17].f)
                case "quran": m.tab = 3
                case "plan": m.openFeature = .plan
                case "report": PlanView.report = true; m.openFeature = .plan
                case "suhoor": m.openFeature = .ramadan
                case "qiyam": m.openFeature = .qiyam
                case "zakat": m.openFeature = .zakat
                default: m.tab = 4
                }
            }
        }
    }
}
