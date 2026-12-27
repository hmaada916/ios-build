import AVFoundation
import Tilawa

/// تقرأ والمصحف يتابعك كلمة كلمة ويعلّم الغلط. النموذج كله على الجهاز، والصوت ما يطلع منه
@MainActor
final class Listener: ObservableObject {
    static let shared = Listener()
    enum State: Equatable { case off, loading(Double), listening, failed(String) }
    @Published private(set) var state = State.off
    @Published private(set) var ayah: Int?
    @Published private(set) var word: Int?
    @Published private(set) var recital: Recital?          // الجلسة الشغّالة
    @Published var done: Recital?                          // آخر جلسة خلصت، تنعرض خلاصتها
    private var engine: Tilawa?
    private var session: TilawaSession?
    private var mic: Microphone?
    private var job: Task<Void, Never>?
    private var closing: Task<Void, Never>?
    private var plan = Plan()
    private struct Plan { var mode = Recital.Mode.follow, from: Int?, to: Int?, memory = false, file: [URL] = [] }
    var active: Bool { state != .off }
    var mode: Recital.Mode? { active ? plan.mode : nil }
    var slips: [Int: Hifz.Hit] { recital?.slips ?? [:] }
    func retry() { let p = plan; start(p.mode, from: p.from, to: p.to, memory: p.memory, file: p.file) }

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

    /// from وto أرقام آيات: من عندها التسميع وإلى وين. بدون from يلقاك المصحف من أي مكان
    func start(_ mode: Recital.Mode, from a: Int? = nil, to z: Int? = nil, memory: Bool = false, file: [URL] = []) {
        stop(save: false); plan = Plan(mode: mode, from: a, to: z, memory: memory, file: file)
        Reciter.shared.stop(); state = .loading(0); QuranStore.shared.wrong = []; QuranStore.shared.soft = []
        let before = closing
        job = Task {
            do {
                await before?.value              // الجلسة اللي قبل تقفل المايك أول
                if engine == nil { engine = try await Self.load() }
                try Task.checkCancellation()
                guard let engine else { return }
                let policy = SessionPolicy(confirm: .nextWord, pronunciation: Hifz.shared.data.pronounce && (mode == .recite || mode == .test) ? .all : nil), s: TilawaSession
                if let a {
                    let m = Mushaf.shared, p = m.place(a), e = z.map { m.place($0) }
                    s = try await engine.startMemorization(Passage(surah: p.surah, fromAyah: p.ayah, toAyah: e?.surah == p.surah ? e!.ayah : m.surahs[p.surah - 1].c), policy: policy)
                } else { s = try await engine.startFreeRecitation(policy: policy) }
                session = s
                let events = s.events
                recital = Recital(mode, memory: memory, from: a.map { Mushaf.shared.ayahs[$0] })
                if file.isEmpty { mic = try await engine.listen(s) } else { Task { await Self.feed(file, s); if RootView.shot == "slip" { try? await Task.sleep(nanoseconds: 4_000_000_000); stop() } } }
                try Task.checkCancellation()
                state = .listening
                for try await e in events { take(e) }
            } catch is CancellationError {} catch {
                guard !Task.isCancelled else { return }
                let t = error as? TilawaError
                state = .failed(t?.name == "MicrophoneError" ? (t?.reason == "denied" ? "المايك مقفل للتطبيق. افتحه من إعدادات الآيفون." : "ما قدرنا نفتح المايك الحين.") : "أول مرة نحتاج إنترنت ننزّل ملف السمع (42 ميجا). تأكد من الاتصال وجرّب.")
                NSLog("MISBAH listen gave up \(error)")
            }
        }
    }
    /// save: نحسب الجلسة ونعرض خلاصتها. آخر كلمة ينحكم عليها بعد ما يخلص الصوت، فنسمع باقي المحرك قبل الحساب
    func stop(save: Bool = true) {
        job?.cancel(); job = nil
        let m = mic, s = session, r = recital, judged = plan.mode == .recite || plan.mode == .test
        mic = nil; session = nil; recital = nil; state = .off; ayah = nil; word = nil
        guard m != nil || s != nil else { return }
        closing = Task {
            var tail: [TilawaEvent] = []
            if let m { tail = (try? await m.stop()) ?? [] } else if let s { tail = (try? await s.end()) ?? [] }
            s?.dispose(); Library.audio(false)
            guard save, judged, var r else { return }
            for e in tail { Self.add(e, to: &r) }
            r.close(); NSLog("MISBAH recital \(r.mode) words \(r.words.count) bad \(r.bad) slips \(r.slips.count)")
            Hifz.shared.record(r); if r.words.count >= 3 || r.mode == .test { done = r }
        }
    }

    private static func index(_ w: WordRef) -> Int? {
        let m = Mushaf.shared
        guard (1...114).contains(w.surah), w.ayah >= 1, w.ayah <= m.surahs[w.surah - 1].c else { return nil }
        let r = m.words(ofAyah: m.index(w.surah, w.ayah)); return min(r.upperBound - 1, r.lowerBound + max(0, w.word - 1))
    }
    private static func hit(_ c: ErrorClass) -> Hifz.Hit {
        switch c {
        case .wrongWord: return .init(kind: .wrong)
        case .omittedWord: return .init(kind: .missed)
        case .addedWord: return .init(kind: .added)
        case .skippedPassage: return .init(kind: .skipped)
        default:
            let n = ["short_vowel": "الحركة", "long_vowel": "حرف المد", "vowel_length": "طول المد", "madd_natural": "المد الطبيعي", "missing_shadda": "الشدّة", "tafkheem": "التفخيم والترقيق", "ghunna": "الغنّة", "qalqalah": "القلقلة"]
            return .init(kind: .tajweed, note: n[c.rawValue] ?? (c.rawValue.hasPrefix("consonant") ? "مخرج الحرف" : nil))
        }
    }
    private static func add(_ e: TilawaEvent, to r: inout Recital) {
        switch e {
        case .position(let p): if p.state == .locked, let w = p.observed.first?.word, let i = index(w) { r.reach(i) }
        case .checker(let c):
            guard r.mode == .recite || r.mode == .test else { return }     // المتابعة المجانية بدون حكم على القراءة
            if c.state == .confirmed || c.due == true, let i = index(c.location) { r.note(c.id, i, hit(c.errorClass)) } else if c.state == .resolved || c.state == .uncertain { r.drop(c.id) }
        default: break
        }
    }
    private func take(_ e: TilawaEvent) {
        guard var r = recital else { return }
        let old = r.slips; Self.add(e, to: &r)
        if case .position = e, let i = r.last, r.words.contains(i) {
            let a = Mushaf.shared.ayah(ofWord: i)
            if ayah != a { ayah = a; let p = Mushaf.shared.place(a); NSLog("MISBAH listen \(p.surah):\(p.ayah)") }
            if word != i { word = i }
        }
        if let c = recital, r.last != c.last || r.hits.keys != c.hits.keys || r.slips != old { recital = r }
        if r.slips != old {
            let new = r.slips; if new.contains(where: { old[$0.key] == nil && $0.value.kind != .tajweed }) { UINotificationFeedbackGeneratorBox.warn() }
            QuranStore.shared.wrong = Set(new.filter { $0.value.kind != .tajweed }.keys); QuranStore.shared.soft = Set(new.filter { $0.value.kind == .tajweed }.keys)
        }
        // وصل آخر المقطع: نعطيه لحظة ونقفل لحالنا
        if let z = plan.to, let w = word, w >= Mushaf.shared.words(ofAyah: z).upperBound - 1, !ending {
            ending = true; let began = r.began
            Task { try? await Task.sleep(nanoseconds: 1_400_000_000); ending = false; if recital?.began == began { stop() } }
        }
    }
    private var ending = false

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
        NSLog("MISBAH listen fed")
    }
    static func sample(_ surah: Int, _ ayahs: [Int]) -> [URL] { ayahs.map { URL(string: String(format: "https://everyayah.com/data/Husary_64kbps/%03d%03d.mp3", surah, $0))! } }
}
