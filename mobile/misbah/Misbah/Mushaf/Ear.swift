import AVFoundation
import Tilawa

/// أذن المصحف: المايك يبقى مفتوح، ونبدّل جلسة السمع أو نصم لحظة (صوت التنبيه، أو الشيخ يقرأ الكلمة) بدون ما ينقطع
final class Ear: @unchecked Sendable {
    enum Fault: Error { case denied, silent }
    private static let rate = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!
    private let engine = AVAudioEngine(), queue = DispatchQueue(label: "app.kon.misbah.ear"), lock = NSLock()
    private var observers: [NSObjectProtocol] = [], running = false, closed = false       // على queue
    private var converter: AVAudioConverter?                                               // على خيط الصوت
    private var session: TilawaSession?, kept: [Float]?, deaf = 0.0                        // ورا القفل

    func open() async throws {
        guard await withCheckedContinuation({ k in AVAudioSession.sharedInstance().requestRecordPermission { k.resume(returning: $0) } }) else { throw Fault.denied }
        let a = AVAudioSession.sharedInstance()
        try a.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])  // بدون معالجة صوت، النموذج متدرب على الصوت الخام
        try? a.setAllowHapticsAndSystemSoundsDuringRecording(true)                          // بدونها الآيفون يكتم الاهتزاز طول ما المايك شغال
        try a.setActive(true)
        try queue.sync {
            guard !closed else { return }
            let c = NotificationCenter.default
            observers = [
                c.addObserver(forName: AVAudioSession.interruptionNotification, object: a, queue: nil) { [weak self] n in
                    let i = n.userInfo ?? [:], ended = (i[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.ended.rawValue
                    if ended, AVAudioSession.InterruptionOptions(rawValue: i[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0).contains(.shouldResume) { self?.again() }
                },
                c.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in self?.again() },
            ]
            try run()
        }
    }
    private func run() throws {
        let i = engine.inputNode, f = i.outputFormat(forBus: 0)
        guard f.sampleRate > 0, f.channelCount > 0 else { throw Fault.silent }
        i.installTap(onBus: 0, bufferSize: 4096, format: f) { [weak self] b, _ in self?.hear(b) }
        running = true; engine.prepare(); try engine.start()
    }
    /// بعد مكالمة أو تركيب سماعة
    private func again() { queue.async { [weak self] in guard let self, running, !closed else { return }; engine.stop(); engine.inputNode.removeTap(onBus: 0); try? run() } }
    func close() {
        queue.sync {
            guard !closed else { return }; closed = true
            observers.forEach(NotificationCenter.default.removeObserver); observers = []
            if running { engine.inputNode.removeTap(onBus: 0); engine.stop() }
        }
        lock.lock(); session = nil; kept = nil; lock.unlock()
    }

    func hear(_ b: AVAudioPCMBuffer) {
        if converter?.inputFormat != b.format { converter = AVAudioConverter(from: b.format, to: Self.rate); converter?.downmix = true }
        guard let v = converter, let o = AVAudioPCMBuffer(pcmFormat: Self.rate, frameCapacity: AVAudioFrameCount(Double(b.frameLength) * 16000 / b.format.sampleRate) + 32) else { return }
        var given = false
        v.convert(to: o, error: nil) { _, s in s.pointee = given ? .noDataNow : .haveData; defer { given = true }; return given ? nil : b }
        guard o.frameLength > 0, let p = o.floatChannelData?[0] else { return }
        let x = Array(UnsafeBufferPointer(start: p, count: Int(o.frameLength)))
        lock.lock(); defer { lock.unlock() }
        guard ProcessInfo.processInfo.systemUptime >= deaf else { return }
        if kept != nil { kept?.append(contentsOf: x); if kept!.count > 16000 * 60 { kept?.removeFirst(16000 * 5) } }
        session?.pushAudio(x, sampleRate: 16000)
    }
    /// يعطي السمع لجلسة ثانية، ومعه اللي انحفظ من الصوت
    func give(_ s: TilawaSession, keep: Bool) {
        lock.lock(); defer { lock.unlock() }
        if let k = kept, !k.isEmpty { for i in stride(from: 0, to: k.count, by: 8000) { s.pushAudio(Array(k[i..<min(k.count, i + 8000)]), sampleRate: 16000) } }
        session = s; kept = keep ? kept ?? [] : nil
    }
    /// يحفظ من الحين لين تجي الجلسة الجديدة
    func hold() { lock.lock(); session = nil; kept = []; lock.unlock() }
    func hush(_ seconds: Double) { lock.lock(); deaf = ProcessInfo.processInfo.systemUptime + seconds; lock.unlock() }
}
