import AVFoundation
import UIKit

/// الإحساس: اهتزازة وصوت خرزة على خرزة
@MainActor
final class Feel {
    static let shared = Feel()
    private let soft = UIImpactFeedbackGenerator(style: .rigid)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let note = UINotificationFeedbackGenerator()
    private var players: [AVAudioPlayer] = []
    private var turn = 0
    private let slipSound: AVAudioPlayer?, knockSound: AVAudioPlayer?, rightSound: AVAudioPlayer?
    private lazy var teacher = AVSpeechSynthesizer()

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        func load(_ n: String) -> AVAudioPlayer? { let p = Bundle.main.url(forResource: n, withExtension: "wav").flatMap { try? AVAudioPlayer(contentsOf: $0) }; p?.prepareToPlay(); return p }
        slipSound = load("slip"); knockSound = load("knock"); rightSound = load("right")
        if let u = Bundle.main.url(forResource: "bead", withExtension: "wav") {
            players = (0..<4).compactMap { _ in let p = try? AVAudioPlayer(contentsOf: u); p?.enableRate = true; p?.prepareToPlay(); return p }
        }
    }
    func ready() { soft.prepare() }
    func bead(_ p: Prefs) {
        if p.haptics { soft.impactOccurred(intensity: 0.75); soft.prepare() }
        if p.sound, !players.isEmpty {
            let a = players[turn % players.count]; turn += 1
            a.currentTime = 0; a.volume = 0.5; a.rate = Float.random(in: 0.94...1.07); a.play()
        }
    }
    func milestone(_ p: Prefs) { if p.haptics { heavy.impactOccurred() } }
    /// غلط بالتسميع: اهتزازة وصوت يختارهم من إعدادات التسميع. sound = false وهو يكمّل قراءته، عشان ما يدخل الصوت على المايك
    func slip(sound: Bool = true) {
        let d = Hifz.shared.data
        if d.buzz { note.notificationOccurred(.error) }
        guard sound else { return }
        switch d.tone {
        case .beads: slipSound?.currentTime = 0; slipSound?.play()
        case .knock: knockSound?.currentTime = 0; knockSound?.play()
        case .hasbuk:
            let u = AVSpeechUtterance(string: "حَسْبُك"); u.voice = AVSpeechSynthesisVoice(language: "ar-SA") ?? AVSpeechSynthesisVoice(language: "ar-001"); u.rate = 0.46
            teacher.stopSpeaking(at: .immediate); teacher.speak(u)
        case .off: break
        }
    }
    /// صححها: كمّل
    func right() { let d = Hifz.shared.data; if d.buzz { note.notificationOccurred(.success) }; if d.tone != .off { rightSound?.currentTime = 0; rightSound?.volume = 0.7; rightSound?.play() } }
    func done(_ p: Prefs) { if p.haptics { note.notificationOccurred(.success) } }
}

/// الشاشة ما تنطفي وأنت تقرأ أو تسمّع
@MainActor enum UIApplicationIdle {
    private static var n = 0
    static func hold(_ on: Bool) { n = max(0, n + (on ? 1 : -1)); UIApplication.shared.isIdleTimerDisabled = n > 0 }
}
