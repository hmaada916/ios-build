import AVFoundation
import UIKit

/// الأصوات على خيط لحالها: تجهيز الصوت على خيط الواجهة يعلّقها لحظة، وعلى جهاز بدون سماعة يوقفها دقايق
final class Sounds: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.kon.misbah.sounds", qos: .userInteractive)
    private var all: [String: [AVAudioPlayer]] = [:], turn = 0
    init() {
        queue.async { [self] in
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
            for (n, k) in [("bead", 4), ("slip", 1), ("knock", 1), ("right", 1)] {
                guard let u = Bundle.main.url(forResource: n, withExtension: "wav") else { continue }
                all[n] = (0..<k).compactMap { _ in let p = try? AVAudioPlayer(contentsOf: u); p?.enableRate = true; p?.prepareToPlay(); return p }
            }
        }
    }
    func play(_ n: String, volume: Float = 1, rate: Float = 1) {
        queue.async { [self] in
            guard let set = all[n], !set.isEmpty else { return }
            let p = set[turn % set.count]; turn += 1
            p.currentTime = 0; p.volume = volume; p.rate = rate; p.play()
        }
    }
    /// بعد ما تجهز. المايك ينتظرها، لأنها تغيّر نوع جلسة الصوت
    func ready() async { await withCheckedContinuation { k in queue.async { k.resume() } } }
}

/// الإحساس: اهتزازة وصوت خرزة على خرزة
@MainActor
final class Feel {
    static let shared = Feel()
    private let soft = UIImpactFeedbackGenerator(style: .rigid)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let note = UINotificationFeedbackGenerator()
    let sounds = Sounds()
    private lazy var teacher = AVSpeechSynthesizer()

    private init() {}
    func ready() { soft.prepare() }
    func bead(_ p: Prefs) {
        if p.haptics { soft.impactOccurred(intensity: 0.75); soft.prepare() }
        if p.sound { sounds.play("bead", volume: 0.5, rate: .random(in: 0.94...1.07)) }
    }
    func milestone(_ p: Prefs) { if p.haptics { heavy.impactOccurred() } }
    /// غلط بالتسميع: اهتزازة وصوت يختارهم من إعدادات التسميع. sound = false وهو يكمّل قراءته، عشان ما يدخل الصوت على المايك
    func slip(sound: Bool = true) {
        let d = Hifz.shared.data
        if d.buzz { note.notificationOccurred(.error) }
        guard sound else { return }
        switch d.tone {
        case .beads: sounds.play("slip")
        case .knock: sounds.play("knock")
        case .hasbuk:
            let u = AVSpeechUtterance(string: "حَسْبُك"); u.voice = AVSpeechSynthesisVoice(language: "ar-SA") ?? AVSpeechSynthesisVoice(language: "ar-001"); u.rate = 0.46
            teacher.stopSpeaking(at: .immediate); teacher.speak(u)
        case .off: break
        }
    }
    /// صححها: كمّل
    func right() { let d = Hifz.shared.data; if d.buzz { note.notificationOccurred(.success) }; if d.tone != .off { sounds.play("right", volume: 0.7) } }
    func done(_ p: Prefs) { if p.haptics { note.notificationOccurred(.success) } }
}

/// الشاشة ما تنطفي وأنت تقرأ أو تسمّع
@MainActor enum UIApplicationIdle {
    private static var n = 0
    static func hold(_ on: Bool) { n = max(0, n + (on ? 1 : -1)); UIApplication.shared.isIdleTimerDisabled = n > 0 }
}
