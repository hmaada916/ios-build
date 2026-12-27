import UserNotifications

enum Notifier {
    static func ask() async -> Bool { (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false }

    /// رقم اليوم الهجري على أيقونة التطبيق: تنبيهات صامتة نص الليل، بدون صوت ولا رسالة
    private static func badge(_ p: Prefs, _ c: UNUserNotificationCenter) {
        guard p.hijriBadge else { c.setBadgeCount(0); return }
        var h = Calendar(identifier: .islamicUmmAlQura); h.timeZone = p.place.timeZone
        var g = Calendar(identifier: .gregorian); g.timeZone = p.place.timeZone
        func day(_ d: Date) -> Int { h.component(.day, from: d.addingTimeInterval(86400 * Double(p.hijriShift))) }
        c.setBadgeCount(day(Date()))
        for i in 1...8 {
            let d = g.startOfDay(for: Date().addingTimeInterval(86400 * Double(i))), n = UNMutableNotificationContent(); n.badge = NSNumber(value: day(d.addingTimeInterval(3600)))
            var k = g.dateComponents([.year, .month, .day], from: d); k.hour = 0; k.minute = 1; k.timeZone = p.place.timeZone
            c.add(UNNotificationRequest(identifier: "badge-\(i)", content: n, trigger: UNCalendarNotificationTrigger(dateMatching: k, repeats: false)))
        }
    }

    /// آبل تسمح بـ 64 تنبيه مجدول: 8 أيام صلوات (5 مع التنبيه المبكر) + 8 لرقم اليوم + المتكرر. وتنجدد مع كل فتحة للتطبيق.
    static func reschedule(_ p: Prefs) {
        let c = UNUserNotificationCenter.current()
        c.removeAllPendingNotificationRequests()
        func add(_ id: String, _ title: String, _ body: String, _ comps: DateComponents, repeats: Bool) {
            let n = UNMutableNotificationContent()
            n.title = title; n.body = body; n.sound = .default; n.threadIdentifier = String(id.prefix(3))
            c.add(UNNotificationRequest(identifier: id, content: n, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: repeats)))
        }
        func daily(_ on: Bool, _ id: String, _ title: String, _ body: String, _ minutes: Int) {
            if on { add(id, title, body, DateComponents(hour: minutes / 60, minute: minutes % 60), repeats: true) }
        }
        daily(p.notifyMorning, "morning", "أذكار الصباح", "ابدأ يومك بذكر الله.", p.morningAt)
        daily(p.notifyEvening, "evening", "أذكار المساء", "حان وقت أذكار المساء.", p.eveningAt)
        daily(p.notifySleep, "sleep", "أذكار النوم", "قبل ما تنام، اختم يومك بالذكر.", p.sleepAt)
        if p.notifyKahf { add("kahf", "سورة الكهف", "اليوم الجمعة، لا تنسَ سورة الكهف والصلاة على النبي ﷺ.", DateComponents(hour: 9, minute: 0, weekday: 6), repeats: true) }
        badge(p, c)
        guard p.notifyPrayers else { return }
        var g = Calendar(identifier: .gregorian); g.timeZone = p.place.timeZone
        for d in 0..<(p.remindBefore > 0 ? 5 : 8) {
            guard let t = DayTimes(Date().addingTimeInterval(86400 * Double(d)), place: p.place, method: p.method, hanafi: p.hanafi) else { continue }
            for s in Salah.allCases where t[s] > Date() {
                var k = g.dateComponents([.year, .month, .day, .hour, .minute], from: t[s]); k.timeZone = p.place.timeZone
                add("pray-\(d)-\(s.rawValue)", "صلاة \(s.name)", "حان الآن وقت صلاة \(s.name) في \(p.place.name).", k, repeats: false)
                let early = t[s].addingTimeInterval(-60 * Double(p.remindBefore))
                if p.remindBefore > 0, early > Date() {
                    var e = g.dateComponents([.year, .month, .day, .hour, .minute], from: early); e.timeZone = p.place.timeZone
                    add("pre-\(d)-\(s.rawValue)", "\(s.name) بعد \(p.remindBefore) دقيقة", "تجهّز للصلاة.", e, repeats: false)
                }
            }
        }
    }
}
