import AVFoundation
import MediaPlayer
import UIKit

struct Voice: Identifiable, Hashable {
    let id: String, ar: String, how: String
    var name: String { tr(data: ar) }
    var style: String { tr(data: how) }
    private init(id: String, name: String, style: String) { self.id = id; ar = name; how = style }
    static let all: [Voice] = [
        .init(id: "Alafasy_128kbps", name: "مشاري العفاسي", style: "مرتل"),
        .init(id: "Husary_64kbps", name: "محمود خليل الحصري", style: "مرتل"),
        .init(id: "Husary_Muallim_128kbps", name: "الحصري المعلّم", style: "تعليم"),
        .init(id: "Minshawy_Murattal_128kbps", name: "محمد صديق المنشاوي", style: "مرتل"),
        .init(id: "Abdul_Basit_Murattal_64kbps", name: "عبدالباسط عبدالصمد", style: "مرتل"),
        .init(id: "Abdurrahmaan_As-Sudais_192kbps", name: "عبدالرحمن السديس", style: "مرتل"),
        .init(id: "Saood_ash-Shuraym_128kbps", name: "سعود الشريم", style: "مرتل"),
        .init(id: "Abu_Bakr_Ash-Shaatree_128kbps", name: "أبو بكر الشاطري", style: "مرتل"),
        .init(id: "Hani_Rifai_192kbps", name: "هاني الرفاعي", style: "مرتل"),
    ]
    static func by(_ id: String) -> Voice { all.first { $0.id == id } ?? all[0] }
}

/// التلاوة آية آية، مع مؤشر على الكلمة اللي يقراها الشيخ. الصوت ينزل أول مرة ويبقى على الجهاز
@MainActor
final class Reciter: NSObject, ObservableObject {
    static let shared = Reciter()
    @Published private(set) var ayah: Int?
    @Published private(set) var word: Int?
    @Published private(set) var playing = false
    @Published private(set) var loading = false
    @Published var error: String?
    @Published private(set) var download: (surah: Int, done: Double)?
    /// مدى التكرار: من آية إلى آية، وكم مرة (0 = بدون توقف)
    @Published var range: ClosedRange<Int>?
    @Published var rangeTimes = 1
    private var rangeDone = 0, eachDone = 0
    private var player: AVAudioPlayer?
    private var link: CADisplayLink?
    private var timing: (id: String, data: Data)?
    private var job: Task<Void, Never>?
    private var basmala = false
    private var store: QuranStore { .shared }

    // MARK: التشغيل
    func play(from a: Int, range r: ClosedRange<Int>? = nil, times: Int = 1) {
        range = r; rangeTimes = times; rangeDone = 0; eachDone = 0
        Library.audio(true); commands()
        let p = Mushaf.shared.place(a); basmala = p.ayah == 1 && p.surah != 1 && p.surah != 9
        start(a)
    }
    func toggle() {
        guard let p = player else { if let a = ayah { start(a) }; return }
        if p.isPlaying { p.pause(); playing = false } else { Library.audio(true); p.play(); playing = true }
        tick(playing); info()
    }
    func stop() {
        let was = ayah != nil || player != nil                 // ما كان فيه تلاوة: ما نلمس جلسة الصوت
        job?.cancel(); player?.stop(); player = nil; ayah = nil; word = nil; playing = false; loading = false; range = nil
        tick(false); MPNowPlayingInfoCenter.default().nowPlayingInfo = nil; if was { Library.audio(false) }
    }
    func skip(_ d: Int) { guard let a = ayah else { return }; eachDone = 0; basmala = false; start(max(0, min(6235, a + d))) }
    func rate(_ r: Double) { store.data.rate = r; player?.rate = Float(r); info() }
    func restart() { if let a = ayah { start(a) } }

    /// يقرأ كلمات من آية وحدة وقت التسميع، بدون ما يلمس جلسة الصوت (المايك شغال)
    func say(_ w: Range<Int>) async {
        let m = Mushaf.shared, a = m.ayah(ofWord: w.lowerBound)
        guard let u = try? await Self.local(a, store.data.reciter), let p = try? AVAudioPlayer(contentsOf: u) else { return }
        let from = times(w.lowerBound)?.0 ?? 0, to = times(w.upperBound - 1)?.1 ?? p.duration
        p.currentTime = max(0, from - 0.04); p.play()
        try? await Task.sleep(nanoseconds: UInt64(max(0.4, min(to, p.duration) - from + 0.12) * 1e9))
        p.setVolume(0, fadeDuration: 0.12); try? await Task.sleep(nanoseconds: 130_000_000); p.stop()
    }
    private func start(_ a: Int) {
        job?.cancel(); player?.stop(); player = nil; ayah = a; word = nil; error = nil
        let id = store.data.reciter, m = Mushaf.shared, file = basmala ? m.index(1, 1) : a
        loading = true
        job = Task {
            do {
                let u = try await Self.local(file, id)
                try Task.checkCancellation()
                let p = try AVAudioPlayer(contentsOf: u)
                p.enableRate = true; p.rate = Float(store.data.rate); p.delegate = self; p.prepareToPlay(); player = p
                loading = false; p.play(); playing = true; tick(true); info()
                for n in 1...2 where a + n < 6236 { _ = try? await Self.local(a + n, id) }
            } catch is CancellationError {} catch {
                guard !Task.isCancelled else { return }
                loading = false; playing = false; tick(false); self.error = tr("التلاوة تحتاج إنترنت أول مرة. تأكد من الاتصال وجرّب.")
            }
        }
    }
    fileprivate func ended() {
        guard let a = ayah else { return }
        if basmala { basmala = false; start(a); return }
        eachDone += 1
        if store.data.repeatEach == 0 || eachDone < store.data.repeatEach { player?.currentTime = 0; player?.play(); return }
        eachDone = 0
        if let r = range, a >= r.upperBound {
            rangeDone += 1
            if rangeTimes == 0 || rangeDone < rangeTimes { start(r.lowerBound) } else { stop() }
            return
        }
        guard a < 6235 else { return stop() }
        let p = Mushaf.shared.place(a + 1); basmala = p.ayah == 1 && p.surah != 9
        start(a + 1)
    }

    // MARK: الملفات
    private static func dir(_ id: String) -> URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("recite/\(id)", isDirectory: true) }
    static func file(_ a: Int, _ id: String) -> URL { let p = Mushaf.shared.place(a); return dir(id).appendingPathComponent(String(format: "%03d%03d.mp3", p.surah, p.ayah)) }
    private static func local(_ a: Int, _ id: String) async throws -> URL {
        let f = file(a, id)
        if FileManager.default.fileExists(atPath: f.path) { return f }
        let (tmp, r) = try await URLSession.shared.download(from: URL(string: "https://everyayah.com/data/\(id)/\(f.lastPathComponent)")!)
        guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        try FileManager.default.createDirectory(at: dir(id), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: f); try FileManager.default.moveItem(at: tmp, to: f)
        return f
    }
    func saved(_ s: Int) -> Bool { let i = Mushaf.shared.surahs[s - 1]; return (i.f..<(i.f + i.c)).allSatisfy { FileManager.default.fileExists(atPath: Self.file($0, store.data.reciter).path) } }
    func save(_ s: Int) {
        guard download == nil else { return }
        let i = Mushaf.shared.surahs[s - 1], id = store.data.reciter; download = (s, 0)
        Task {
            for k in 0..<i.c {
                do { _ = try await Self.local(i.f + k, id) } catch { self.error = tr("وقف التنزيل. تأكد من الإنترنت وكمّل."); break }
                download = (s, Double(k + 1) / Double(i.c))
            }
            download = nil
        }
    }

    // MARK: المؤشر
    private func times(_ w: Int) -> (Double, Double)? {
        let id = store.data.reciter
        if timing?.id != id { timing = Bundle.main.url(forResource: "timing-\(id)", withExtension: "bin").flatMap { try? Data(contentsOf: $0, options: .mappedIfSafe) }.map { (id, $0) } }
        guard let d = timing?.data, d.count >= w * 4 + 4 else { return nil }
        func v(_ o: Int) -> Double { Double(UInt16(d[d.startIndex + o]) | UInt16(d[d.startIndex + o + 1]) << 8) / 100 }
        let a = v(w * 4), b = v(w * 4 + 2)
        return b > a ? (a, b) : nil
    }
    private func tick(_ on: Bool) {
        link?.invalidate(); link = nil
        guard on else { return }
        let l = CADisplayLink(target: Tick(self), selector: #selector(Tick.fire)); l.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
        l.add(to: .main, forMode: .common); link = l
    }
    private final class Tick: NSObject { weak var r: Reciter?; init(_ r: Reciter) { self.r = r }; @objc func fire() { MainActor.assumeIsolated { r?.follow() } } }
    fileprivate func follow() {
        guard let p = player, let a = ayah, !basmala else { return }
        let t = p.currentTime + 0.06; var now: Int?
        for w in Mushaf.shared.words(ofAyah: a) { if let x = times(w) { if x.0 <= t { now = w } else { break } } }
        if now != word { word = now }
    }

    // MARK: شاشة القفل
    private var wired = false
    private func commands() {
        guard !wired else { return }; wired = true
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in Task { @MainActor in if self?.playing == false { self?.toggle() } }; return .success }
        c.pauseCommand.addTarget { [weak self] _ in Task { @MainActor in if self?.playing == true { self?.toggle() } }; return .success }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.toggle() }; return .success }
        c.nextTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.skip(1) }; return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.skip(-1) }; return .success }
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            let began = (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue
            Task { @MainActor in if began, self?.playing == true { self?.toggle() } }
        }
    }
    private func info() {
        guard let a = ayah, let p = player else { return }
        var i: [String: Any] = [MPMediaItemPropertyTitle: Mushaf.shared.name(a), MPMediaItemPropertyArtist: Voice.by(store.data.reciter).name,
                                MPMediaItemPropertyPlaybackDuration: p.duration, MPNowPlayingInfoPropertyElapsedPlaybackTime: p.currentTime, MPNowPlayingInfoPropertyPlaybackRate: playing ? store.data.rate : 0]
        if let g = GemGPU.shared.image(AppModel.shared.stone, lit: true, size: 200) { i[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: g.size) { @Sendable _ in g } }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = i
    }
}
extension Reciter: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully ok: Bool) { Task { @MainActor in self.ended() } }
}
