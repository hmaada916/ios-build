import AVFoundation
import Speech

/// يسمعك تسبّح ويحسب، بميكروفون الجهاز وتعرّف آبل على العربي
@MainActor
final class VoiceCounter: ObservableObject {
    @Published private(set) var on = false { didSet { if on != oldValue { UIApplicationIdle.hold(on) } } }
    @Published var note: String?
    var hit: (() -> Void)?
    private let engine = AVAudioEngine()
    private let rec = SFSpeechRecognizer(locale: Locale(identifier: "ar-SA"))
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var words: [String] = [], counted = 0, round = 0

    func toggle(_ phrase: String) { if on { stop() } else { Task { await start(phrase) } } }
    func start(_ phrase: String) async {
        let speech = await withCheckedContinuation { k in SFSpeechRecognizer.requestAuthorization { k.resume(returning: $0 == .authorized) } }
        let mic = await withCheckedContinuation { k in AVAudioSession.sharedInstance().requestRecordPermission { k.resume(returning: $0) } }
        guard speech, mic else { note = tr("اسمح للتطبيق بالمايك والتعرف على الكلام من إعدادات الآيفون."); return }
        guard let rec, rec.isAvailable else { note = tr("التعرف على الكلام غير متاح الحين. تأكد من الإنترنت."); return }
        words = Library.plain(phrase).split(separator: " ").map(String.init); note = nil
        do {
            let s = AVAudioSession.sharedInstance(); try s.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .mixWithOthers]); try? s.setAllowHapticsAndSystemSoundsDuringRecording(true); try s.setActive(true)
            let i = engine.inputNode, f = i.outputFormat(forBus: 0); guard f.sampleRate > 0 else { throw CocoaError(.featureUnsupported) }
            listen(rec)
            i.installTap(onBus: 0, bufferSize: 2048, format: f) { [weak self] b, _ in self?.feed(b) }
            engine.prepare(); try engine.start(); on = true
        } catch { note = tr("ما قدرنا نفتح المايك الحين."); stop() }
    }
    private nonisolated func feed(_ b: AVAudioPCMBuffer) { box.value?.append(b) }
    private final class Box: @unchecked Sendable { private let l = NSLock(); private var v: SFSpeechAudioBufferRecognitionRequest?; var value: SFSpeechAudioBufferRecognitionRequest? { get { l.lock(); defer { l.unlock() }; return v } set { l.lock(); v = newValue; l.unlock() } } }
    private nonisolated let box = Box()

    /// آبل توقف كل جلسة بعد دقيقة تقريبًا، فنجددها قبل
    private func listen(_ rec: SFSpeechRecognizer) {
        task?.cancel(); request?.endAudio(); counted = 0; round += 1; let me = round
        let r = SFSpeechAudioBufferRecognitionRequest(); r.shouldReportPartialResults = true; r.contextualStrings = [words.joined(separator: " ")]
        if rec.supportsOnDeviceRecognition { r.requiresOnDeviceRecognition = true }
        request = r; box.value = r
        task = rec.recognitionTask(with: r) { [weak self] x, e in
            let t = x?.bestTranscription.formattedString, ended = e != nil || x?.isFinal == true
            Task { @MainActor in
                guard let self, self.round == me else { return }
                if let t { let n = self.count(t); while self.counted < n { self.counted += 1; self.hit?() } }
                if ended, self.on { self.listen(rec) }
            }
        }
        Task { try? await Task.sleep(nanoseconds: 48_000_000_000); if on, round == me { listen(rec) } }
    }
    /// كم مرة انقال الذكر كامل: نمشي على الكلام كلمة كلمة، ونسمح بفرق حرف
    private func count(_ t: String) -> Int {
        let said = Library.plain(t).split(separator: " ").map(String.init); guard !words.isEmpty else { return 0 }
        var i = 0, n = 0
        for w in said where Self.near(w, words[i]) { i += 1; if i == words.count { i = 0; n += 1 } }
        return n
    }
    private static func near(_ a: String, _ b: String) -> Bool {
        if a == b { return true }; let x = Array(a), y = Array(b); if abs(x.count - y.count) > 1 || min(x.count, y.count) < 3 { return false }
        var d = Array(0...y.count)
        for i in 1...x.count { var p = d[0]; d[0] = i; for j in 1...y.count { let q = d[j]; d[j] = min(d[j] + 1, d[j - 1] + 1, p + (x[i - 1] == y[j - 1] ? 0 : 1)); p = q } }
        return d[y.count] <= 1
    }
    func stop() {
        round += 1; on = false; if engine.isRunning { engine.stop() }; engine.inputNode.removeTap(onBus: 0)
        box.value = nil; request?.endAudio(); task?.cancel(); request = nil; task = nil; Library.audio(false)
    }
}

/// تسجيل صوتك لأي ذكر، وتسمعه وقت القراءة
@MainActor
final class VoiceNotes: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var recording = false
    @Published private(set) var playing = false
    @Published var note: String?
    private var rec: AVAudioRecorder?, player: AVAudioPlayer?
    private static func file(_ k: String) -> URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("voice", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); return d.appendingPathComponent(k + ".m4a")
    }
    func has(_ k: String) -> Bool { FileManager.default.fileExists(atPath: Self.file(k).path) }
    func record(_ k: String) {
        if recording { rec?.stop(); rec = nil; recording = false; Library.audio(false); return }
        AVAudioSession.sharedInstance().requestRecordPermission { ok in Task { @MainActor in
            guard ok else { self.note = tr("المايك مقفل للتطبيق. افتحه من إعدادات الآيفون."); return }
            do {
                let s = AVAudioSession.sharedInstance(); try s.setCategory(.playAndRecord, options: [.defaultToSpeaker]); try s.setActive(true)
                let r = try AVAudioRecorder(url: Self.file(k), settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1, AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue])
                r.record(forDuration: 180); self.rec = r; self.recording = true; self.note = nil
            } catch { self.note = tr("ما قدرنا نسجّل الحين.") }
        } }
    }
    func play(_ k: String) {
        if playing { player?.stop(); playing = false; Library.audio(false); return }
        Library.audio(true); player = try? AVAudioPlayer(contentsOf: Self.file(k)); player?.delegate = self; playing = player?.play() ?? false
    }
    func delete(_ k: String) { stop(); try? FileManager.default.removeItem(at: Self.file(k)); objectWillChange.send() }
    func stop() { if recording || playing { rec?.stop(); player?.stop(); recording = false; playing = false; Library.audio(false) } }
    nonisolated func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully ok: Bool) { Task { @MainActor in self.playing = false; Library.audio(false) } }
}
