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

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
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
    func done(_ p: Prefs) { if p.haptics { note.notificationOccurred(.success) } }
}

/// الشاشة ما تنطفي وأنت تقرأ أو تسمّع
@MainActor enum UIApplicationIdle {
    private static var n = 0
    static func hold(_ on: Bool) { n = max(0, n + (on ? 1 : -1)); UIApplication.shared.isIdleTimerDisabled = n > 0 }
}
@MainActor enum UINotificationFeedbackGeneratorBox { static func warn() { UINotificationFeedbackGenerator().notificationOccurred(.warning) } }
