import AVFoundation
import Tilawa

/// تقرأ والمصحف يتابعك كلمة كلمة ويعلّم الغلط. كل شي على الجهاز، والصوت ما يطلع منه
@MainActor
final class Listener: ObservableObject {
    static let shared = Listener()
    enum State: Equatable { case off, loading(Double), listening, failed(String) }
    @Published private(set) var state = State.off
    @Published private(set) var ayah: Int?
    @Published private(set) var word: Int?
    @Published private(set) var slips: [String: Int] = [:]      // رقم الخطأ ← الكلمة
    private var engine: Tilawa?
    private var session: TilawaSession?
    private var mic: Microphone?
    private var job: Task<Void, Never>?
    private var last: (Int?, [URL]) = (nil, [])
    var active: Bool { state != .off }
    func retry() { start(from: last.0, file: last.1) }

    /// أول مرة ينزل النموذج من الإنترنت. الشبكة تقطع أحيانًا، فنعيد لحالنا مرتين قبل ما نقول للقارئ
    private static func load() async throws -> Tilawa {
        for n in 1...3 {
            do {
                return try await Tilawa.create(TilawaOptions(telemetry: false, onProgress: { p in
                    let f = p.stage == "model" ? p.fraction * 0.8 : 0.8 + p.fraction * 0.2
                    Task { @MainActor in if case .loading = Listener.shared.state { Listener.shared.state = .loading(f) } }
                }))
            } catch {
                if Task.isCancelled || n == 3 { throw error }
                NSLog("MISBAH listen try \(n) \(error)"); try await Task.sleep(nanoseconds: UInt64(n) * 1_500_000_000)
            }
        }
        throw CancellationError()
    }

    /// from: آية البداية بالتسميع من الحفظ، وnil = اقرأ من أي مكان وهو يلقاك
    func start(from a: Int? = nil, file: [URL] = []) {
        stop(); last = (a, file); Reciter.shared.stop(); state = .loading(0); slips = [:]; QuranStore.shared.wrong = []
        job = Task {
            do {
                if engine == nil { engine = try await Self.load() }
                try Task.checkCancellation()
                guard let engine else { return }
                let s: TilawaSession
                if let a { let p = Mushaf.shared.place(a); s = try await engine.startMemorization(Passage(surah: p.surah, fromAyah: p.ayah, toAyah: Mushaf.shared.surahs[p.surah - 1].c), policy: SessionPolicy(confirm: .nextWord)) }
                else { s = try await engine.startFreeRecitation(policy: SessionPolicy(confirm: .nextWord)) }
                session = s
                let events = s.events
                if file.isEmpty { mic = try await engine.listen(s) } else { Task { await Self.feed(file, s) } }
                try Task.checkCancellation()
                state = .listening
                for try await e in events { take(e) }
            } catch is CancellationError {} catch {
                guard !Task.isCancelled else { return }
                let t = error as? TilawaError
                state = .failed(t?.name == "MicrophoneError" ? (t?.reason == "denied" ? "المايك مقفل للتطبيق. افتحه من إعدادات الآيفون." : "ما قدرنا نفتح المايك الحين.") : "أول مرة نحتاج إنترنت عشان ننزّل نموذج السمع (42 م.ب). تأكد من الشبكة.")
                NSLog("MISBAH listen gave up \(error)")
            }
        }
    }
    func stop() {
        job?.cancel(); job = nil
        let m = mic, s = session; mic = nil; session = nil
        if m != nil || s != nil { Task { if let m { _ = try? await m.stop() } else { _ = try? await s?.end() }; s?.dispose(); Library.audio(false) } }
        state = .off; ayah = nil; word = nil
    }

    private func index(_ w: WordRef) -> Int? {
        let m = Mushaf.shared
        guard (1...114).contains(w.surah), w.ayah >= 1, w.ayah <= m.surahs[w.surah - 1].c else { return nil }
        let r = m.words(ofAyah: m.index(w.surah, w.ayah)); return min(r.upperBound - 1, r.lowerBound + max(0, w.word - 1))
    }
    private func take(_ e: TilawaEvent) {
        switch e {
        case .position(let p):
            guard p.state == .locked, let w = p.observed.first?.word, let i = index(w) else { return }
            let a = Mushaf.shared.ayah(ofWord: i); if ayah != a { ayah = a; NSLog("MISBAH listen \(w.surah):\(w.ayah):\(w.word)") }
            if word != i { word = i }
        case .checker(let c):
            if c.state == .confirmed || c.due == true, let i = index(c.location) { slips[c.id] = i; UINotificationFeedbackGeneratorBox.warn() }
            else if c.state == .resolved || c.state == .uncertain { slips[c.id] = nil }
            QuranStore.shared.wrong = Set(slips.values)
        default: break
        }
    }
    /// للاختبار بالمحاكي (بدون مايك): تلاوة مسجلة كأنها صوت القارئ
    private static func feed(_ files: [URL], _ s: TilawaSession) async {
        for u in files {
            guard let (tmp, _) = try? await URLSession.shared.download(from: u) else { NSLog("MISBAH listen no file"); continue }
            let f = tmp.deletingPathExtension().appendingPathExtension("mp3"); try? FileManager.default.moveItem(at: tmp, to: f)
            guard let a = try? AVAudioFile(forReading: f) else { continue }
            let n = AVAudioFrameCount(a.processingFormat.sampleRate / 10)
            while a.framePosition < a.length, let b = AVAudioPCMBuffer(pcmFormat: a.processingFormat, frameCapacity: n), (try? a.read(into: b, frameCount: n)) != nil {
                s.pushAudio(b); try? await Task.sleep(nanoseconds: 60_000_000)
            }
        }
    }
}
