import CoreLocation
import SwiftUI
import WatchConnectivity
import WatchKit
import WidgetKit

struct WatchDhikr: Decodable, Hashable { let c: Int; let t: String?; let q: String?; let n: String? }
struct WatchWird: Decodable, Identifiable, Hashable { let id: String, n: String, i: [WatchDhikr] }

/// حالة الساعة: تشتغل لحالها، وإذا الجوال قريب ياخذ منها ويعطيها
@MainActor
final class WatchStore: NSObject, ObservableObject {
    static let shared = WatchStore()
    @Published private(set) var card: WatchCard { didSet { save(card, "card") } }
    @Published private(set) var box: WatchOutbox { didSet { save(box, "box") } }
    @Published private(set) var moment: Moment?
    @Published var page = 0
    @Published var opened: WatchWird?
    let wird: [WatchWird]
    private let manager = CLLocationManager()
    private var timer: Timer?, soon: Task<Void, Never>?
    static let fixedNow = ProcessInfo.processInfo.environment["MISBAH_NOW"].flatMap { ISO8601DateFormatter().date(from: $0) }
    static let shot = ProcessInfo.processInfo.environment["MISBAH_SHOT"]
    var now: Date { Self.fixedNow ?? Date() }

    override init() {
        func load<T: Decodable>(_ k: String) -> T? { UserDefaults.standard.data(forKey: k).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
        card = load("card") ?? WatchCard(); box = load("box") ?? WatchOutbox()
        wird = Bundle.main.url(forResource: "watch", withExtension: "json").flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([WatchWird].self, from: $0) } ?? []
        super.init()
        demo(); tick(); timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in Task { @MainActor in self?.tick() } }
        manager.delegate = self
        if WCSession.isSupported() { WCSession.default.delegate = self; WCSession.default.activate() }
    }
    private func save<T: Encodable>(_ v: T, _ k: String) { if Self.shot == nil, let d = try? JSONEncoder().encode(v) { UserDefaults.standard.set(d, forKey: k) } }

    // MARK: اليوم
    var dayKey: String { WatchCard.key(now, card.place.timeZone) }
    var today: WatchDay { box.now(card.day, dayKey) }
    var stone: Stone { card.stone ?? moment?.current.stone ?? .amber }
    var phrases: [WatchCard.Line] { card.phrases.isEmpty ? [.init(text: "سُبْحَانَ اللَّهِ", target: 33), .init(text: "الْحَمْدُ لِلَّهِ", target: 33), .init(text: "اللَّهُ أَكْبَرُ", target: 33), .init(text: "أَسْتَغْفِرُ اللَّهَ وَأَتُوبُ إِلَيْهِ", target: 100)] : card.phrases }
    func tick() {
        Fmt.hijriShift = card.hijriShift; let t = now
        if let m = moment, t >= m.now, t < m.nextTime, Int(t.timeIntervalSince1970 / 60) == Int(m.now.timeIntervalSince1970 / 60), m.today.place == card.place { return }
        moment = Moment(t, place: card.place, method: card.method, hanafi: card.hanafi)
    }
    /// ورد الوقت أول القائمة
    var ordered: [WatchWird] {
        let k: String; switch moment?.current { case .fajr: k = "morning"; case .dhuhr: k = "h25"; case .isha: k = "h28"; default: k = "evening" }
        return wird.filter { $0.id == k } + wird.filter { $0.id != k }
    }
    /// المتبقي من ورد الختمة
    var portion: ClosedRange<Int>? { guard card.from > 0, card.day.day == dayKey, !box.waiting.contains(where: { $0.kind == .khatma && $0.day == dayKey }) else { return nil }; return card.from...max(card.from, card.to) }

    func pray(_ s: Salah) { let on = today.prayers.contains(s.rawValue); box.add(on ? .unpray : .prayer, dayKey, v: s.rawValue); play(on ? .click : .success); send() }
    func bead(_ round: Bool) { box.add(.tasbih, dayKey, v: 1); play(round ? .success : .click); send(after: 3) }
    func finish(_ w: WatchWird) { box.add(.done, dayKey, id: w.id); play(.success); send() }
    func readPortion() { if let p = portion { box.add(.khatma, dayKey, v: p.count, id: "\(p.upperBound)"); play(.success); send() } }
    func play(_ h: WKHapticType) { if card.haptics { WKInterfaceDevice.current().play(h) } }

    // MARK: مع الجوال
    /// التسبيح ينجمع ويروح بعد ما توقف، والباقي على طول
    func send(after s: Double = 0.2) {
        soon?.cancel(); soon = Task { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)); if !Task.isCancelled { flush() } }
    }
    func flush() {
        guard Self.shot == nil, WCSession.default.activationState == .activated else { return }
        let l = box.take(); guard !l.isEmpty, let d = try? JSONEncoder().encode(l) else { return }
        WCSession.default.transferUserInfo(["run": box.run, "events": d])
    }
    private func got(_ c: WatchCard) {
        let moved = c.place != card.place || c.hijriShift != card.hijriShift; card = c; box.arrived(c.seen[box.run] ?? 0)
        if let l = c.lang.flatMap(Lang.init(rawValue:)), Lang.chosen != l { Lang.chosen = l }
        moment = nil; tick(); if moved { WidgetCenter.shared.reloadAllTimelines() }
    }
    /// بدون جوال: الساعة تحدد مكانها بنفسها
    func locate() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .denied, .restricted: break
        default: if card.day.day.isEmpty { manager.desiredAccuracy = kCLLocationAccuracyKilometer; manager.requestLocation() }
        }
    }
    fileprivate func found(_ l: CLLocation) {
        Task {
            let k = try? await CLGeocoder().reverseGeocodeLocation(l, preferredLocale: Lang.locale).first
            card.place = Place(name: k?.locality ?? k?.administrativeArea ?? tr("موقعي"), lat: l.coordinate.latitude, lon: l.coordinate.longitude, tz: k?.timeZone?.identifier ?? TimeZone.current.identifier, country: k?.isoCountryCode ?? "SA")
            moment = nil; tick()
        }
    }
    private func demo() {
        guard let s = Self.shot else { return }
        card = WatchCard(); card.day = WatchDay(day: WatchCard.key(now, .init(identifier: "Asia/Riyadh")!), prayers: [0, 1], tasbih: 66, done: ["morning"]); card.from = 222; card.to = 243; box = WatchOutbox()
        page = ["watch-beads": 1, "watch-wird": 2][s] ?? 0
        if s == "watch-read" { page = 2; opened = wird.first { $0.id == "evening" } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { NSLog("MISBAH ready \(s)") }
    }
}
extension WatchStore: WCSessionDelegate {
    nonisolated func session(_ s: WCSession, activationDidCompleteWith a: WCSessionActivationState, error: Error?) {
        let d = s.receivedApplicationContext["card"] as? Data; Task { @MainActor in self.read(d); self.flush() }
    }
    nonisolated func session(_ s: WCSession, didReceiveApplicationContext c: [String: Any]) { let d = c["card"] as? Data; Task { @MainActor in self.read(d) } }
    private func read(_ d: Data?) { if Self.shot == nil, let c = d.flatMap({ try? JSONDecoder().decode(WatchCard.self, from: $0) }) { got(c) } }
}
extension WatchStore: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) { let ok = [.authorizedAlways, .authorizedWhenInUse].contains(m.authorizationStatus); Task { @MainActor in if ok { self.locate(); WidgetCenter.shared.reloadAllTimelines() } } }
    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) { if let x = l.last { Task { @MainActor in self.found(x) } } }
    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError e: Error) {}
}
