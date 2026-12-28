import ActivityKit
import Foundation

/// يشغّل عدّاد شاشة القفل ويحدّثه كل ما دخل وقت جديد والتطبيق مفتوح
@MainActor
enum LiveCountdown {
    private static var last = ""
    static var available: Bool { if #available(iOS 16.2, *) { return ActivityAuthorizationInfo().areActivitiesEnabled }; return false }
    static func sync(_ m: Moment?, _ p: Prefs) {
        guard #available(iOS 16.2, *) else { return }
        guard p.live, let m else { if !last.isEmpty { last = ""; end() }; return }
        let k = "\(m.next.rawValue)-\(Int(m.nextTime.timeIntervalSince1970))-\(p.place.title)"
        guard k != last, AppModel.fixedNow == nil || RootView.shot == "live" else { return }
        last = k; let old = Activity<PrayerAttributes>.activities
        let c = ActivityContent(state: PrayerAttributes.ContentState(name: m.next.name, stone: m.next.stone.rawValue, from: m.previousTime, to: m.nextTime), staleDate: m.nextTime)
        if let a = old.first, a.attributes.place == p.place.title, a.activityState == .active || a.activityState == .stale { Task { await a.update(c) }; return }
        Task {
            for a in old { await a.end(nil, dismissalPolicy: .immediate) }
            do { _ = try Activity.request(attributes: PrayerAttributes(place: p.place.title), content: c) } catch { NSLog("MISBAH live \(error)"); last = "" }
        }
    }
    @available(iOS 16.2, *) private static func end() { Task { for a in Activity<PrayerAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) } } }
}
