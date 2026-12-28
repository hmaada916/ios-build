import SwiftUI
import WatchConnectivity

/// الجوال مع الساعة: يرسل لها يومك، وياخذ منها اللي سويته عليها
@MainActor
final class WatchBridge: NSObject, ObservableObject {
    static let shared = WatchBridge()
    @Published private(set) var paired = false
    @Published private(set) var installed = false
    private var inbox: WatchInbox = UserDefaults.standard.data(forKey: "watch").flatMap { try? JSONDecoder().decode(WatchInbox.self, from: $0) } ?? WatchInbox()
    private var soon: Task<Void, Never>?, last: WatchCard?

    func start() { guard WCSession.isSupported() else { return }; WCSession.default.delegate = self; WCSession.default.activate() }
    /// أي تغيير بالجوال ينجمع ثانية وينرسل مرة وحدة
    func push() { guard installed else { return }; soon?.cancel(); soon = Task { try? await Task.sleep(nanoseconds: 1_000_000_000); if !Task.isCancelled { send() } } }

    private func send() {
        let s = WCSession.default; guard s.activationState == .activated, s.isPaired, s.isWatchAppInstalled else { return }
        let c = card(); guard c != last, let d = try? JSONEncoder().encode(c) else { return }
        do { try s.updateApplicationContext(["card": d]); last = c } catch { NSLog("MISBAH watch \(error.localizedDescription)") }
    }
    private func card() -> WatchCard {
        let m = AppModel.shared, p = m.prefs, t = m.today, q = QuranStore.shared, k = WatchCard.key(m.now, p.place.timeZone), r = q.portion
        return WatchCard(place: p.place, method: p.method, hanafi: p.hanafi, hijriShift: p.hijriShift, stone: p.fixedStone, haptics: p.haptics, lang: Lang.chosen?.rawValue,
                         phrases: p.phrases.map { .init(text: $0.text, target: $0.target) }, day: WatchDay(day: k, prayers: t.prayers, tasbih: t.tasbih, done: t.done, pages: q.readToday),
                         from: r?.lowerBound ?? 0, to: r?.upperBound ?? 0, page: q.data.khatma?.page ?? 0, seen: inbox.seen)
    }
    private func took(_ run: String, _ l: [WatchEvent]) {
        for e in inbox.new(run, l) { AppModel.shared.fromWatch(e) }
        if let d = try? JSONEncoder().encode(inbox) { UserDefaults.standard.set(d, forKey: "watch") }
        push()
    }
    private func look() { let s = WCSession.default; paired = s.isPaired; installed = s.isWatchAppInstalled; if installed { push() } }
}
extension WatchBridge: WCSessionDelegate {
    nonisolated func session(_ s: WCSession, activationDidCompleteWith a: WCSessionActivationState, error: Error?) { Task { @MainActor in self.look() } }
    nonisolated func sessionDidBecomeInactive(_ s: WCSession) {}
    nonisolated func sessionDidDeactivate(_ s: WCSession) { s.activate() }          // بدّل ساعته
    nonisolated func sessionWatchStateDidChange(_ s: WCSession) { Task { @MainActor in self.look() } }
    nonisolated func session(_ s: WCSession, didReceiveUserInfo u: [String: Any]) {
        guard let run = u["run"] as? String, let l = (u["events"] as? Data).flatMap({ try? JSONDecoder().decode([WatchEvent].self, from: $0) }) else { return }
        Task { @MainActor in self.took(run, l) }
    }
}

/// صفحة الساعة: وش تسوي، وكيف تنزل
struct WatchGuide: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var link = WatchBridge.shared
    var body: some View {
        List {
            Section { WatchPicture(moment: model.moment, done: model.today.prayers).frame(maxWidth: .infinity).padding(.vertical, 14) }.listRowBackground(Color.clear)
            Section { state }.row()
            Section(tr("على معصمك")) {
                line("location.north.fill", tr("الصلاة القادمة والباقي عليها، وخرزة لكل صلاة تضغطها إذا صلّيت."))
                line("circle.hexagongrid.fill", tr("سبحة: اضغط، أو لف التاج، أو ضم أصبعينك (Series 9 وفوق). ومع كل خرزة نبضة."))
                line("sun.horizon.fill", tr("وردك اليومي: أذكار الصباح والمساء وبعد الصلاة والنوم، ووردك من الختمة."))
                line("clock.fill", tr("وعلى وجه الساعة: الصلاة القادمة، والتاريخ، وأذكار الوقت، والقمر."))
            }
            .row()
            if !link.installed {
                Section(tr("كيف ينزل")) {
                    step(1, tr("افتح تطبيق Watch على الآيفون.")); step(2, tr("انزل لتحت إلى «التطبيقات المتوفرة».")); step(3, tr("اضغط «تثبيت» جنب نَظْم."))
                }
                .row()
            }
        }
        .scrollContentBackground(.hidden).background(Backdrop(stone: .moon, center: .top))
    }
    @ViewBuilder private var state: some View {
        if link.installed { Label(tr("نَظْم على ساعتك، وتسبيحك وصلواتك توصل للجوال لحالها."), systemImage: "checkmark.circle.fill").foregroundStyle(.tint) }
        else if link.paired { Label(tr("ساعتك مربوطة، بس نَظْم ما نزل عليها."), systemImage: "applewatch") }
        else { Label(tr("ما لقينا ساعة مربوطة بهذا الآيفون."), systemImage: "applewatch.slash") }
    }
    private func line(_ i: String, _ t: String) -> some View { HStack(alignment: .firstTextBaseline, spacing: 14) { Image(systemName: i).foregroundStyle(.tint).frame(width: 26); Text(t).lineSpacing(4) }.padding(.vertical, 4) }
    private func step(_ n: Int, _ t: String) -> some View { HStack(spacing: 14) { Text(verbatim: "\(n)").font(.headline.monospacedDigit()).foregroundStyle(.tint).frame(width: 26); Text(t) }.padding(.vertical, 4) }
}
/// رسم الساعة وعليها شاشة الصلاة
private struct WatchPicture: View {
    private func band(_ up: Bool) -> some View {
        let g = LinearGradient(colors: [Color.white.opacity(0.02), Color.white.opacity(0.13)], startPoint: up ? .top : .bottom, endPoint: up ? .bottom : .top)
        return UnevenBand(up: up).fill(g).frame(width: 118, height: 58)
    }
    let moment: Moment?, done: Set<Int>
    var body: some View {
        let w: CGFloat = 178, h: CGFloat = 214
        ZStack {
            VStack(spacing: h - 26) { band(true); band(false) }
            RoundedRectangle(cornerRadius: 58, style: .continuous).fill(LinearGradient(colors: [Color(hex: 0x4A4D55), Color(hex: 0x17181C), Color(hex: 0x33353B)], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: w + 26, height: h + 26)
            Capsule().fill(LinearGradient(colors: [Color(hex: 0x6A6D76), Color(hex: 0x222327)], startPoint: .top, endPoint: .bottom)).frame(width: 10, height: 36).offset(x: (w + 34) / 2, y: -34)
            RoundedRectangle(cornerRadius: 48, style: .continuous).fill(.black).frame(width: w + 10, height: h + 10)
            ZStack {
                RadialGradient(colors: [(moment?.next.stone ?? .moon).night, .black], center: .center, startRadius: 0, endRadius: 130)
                ForEach(Salah.allCases) { s in
                    let a = Double(s.rawValue) / 5 * 2 * .pi - .pi / 2, on = moment?.next == s
                    GemIcon(stone: s.stone, lit: on || done.contains(s.rawValue), size: on ? 46 : 34).frame(width: 46, height: 46).offset(x: cos(a) * 66, y: sin(a) * 66)
                }
                if let m = moment { VStack(spacing: 1) { Text(m.next.name).font(.headline).foregroundStyle(m.next.stone.tint); Text(verbatim: Fmt.time(m.nextTime, m.today.place.timeZone)).font(.system(size: 28, weight: .semibold, design: .rounded)).monospacedDigit() } }
            }
            .frame(width: w, height: h).clipShape(RoundedRectangle(cornerRadius: 43, style: .continuous))
        }
        .frame(height: 300).accessibilityHidden(true)
    }
}
private struct UnevenBand: Shape {
    let up: Bool
    func path(in r: CGRect) -> Path { var p = Path(); let d: CGFloat = 12; let a = up ? r.minY : r.maxY, b = up ? r.maxY : r.minY
        p.move(to: CGPoint(x: r.minX + d, y: a)); p.addLine(to: CGPoint(x: r.maxX - d, y: a)); p.addLine(to: CGPoint(x: r.maxX, y: b)); p.addLine(to: CGPoint(x: r.minX, y: b)); p.closeSubpath(); return p }
}
