import AVFoundation
import Tilawa
import UIKit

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
    @Published private(set) var stuck: Halt.Spot?          // الكلمة اللي وقفنا عندها لين يصححها
    @Published private(set) var nudge = 0                  // كل تنبيه يزيدها، والواجهة تهتز معها
    @Published private(set) var cheer = false              // صححها قبل لحظة
    @Published private(set) var saying = false             // الشيخ يقرأ له الكلمة
    private var engine: Tilawa?
    private var session: TilawaSession?
    private var pump: Task<Void, Never>?                   // أحداث الجلسة الحالية
    private var voice: Task<Void, Never>?
    private var ear: Ear?
    private var turn = 0, moving = false                   // رقم جلسة السمع، والتبديل بين جلستين
    private var halt = Halt()
    private var finder: Finder?                            // لسى ندوّر وين يقرأ
    private var base = 0..<0, off = 0, ahead: Int?
    private var calm: Task<Void, Never>?
    private var job: Task<Void, Never>?
    private var closing: Task<Void, Never>?
    private var plan = Plan()
    private struct Plan { var mode = Recital.Mode.follow, from: Int?, to: Int?, memory = false, page = 0..<0, file: [URL] = [] }
    var active: Bool { state != .off }
    var mode: Recital.Mode? { active ? plan.mode : nil }
    var slips: [Int: Hifz.Hit] { recital?.slips ?? [:] }
    private var judged: Bool { plan.mode == .recite || plan.mode == .test }
    private var halting: Bool { plan.mode == .recite && Hifz.shared.data.halt }
    func retry() { let p = plan; start(p.mode, from: p.from, to: p.to, memory: p.memory, page: p.page, file: p.file) }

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

    /// from وto أرقام آيات: من عندها التسميع وإلى وين. بدون from يلقاك المصحف من أي مكان، وpage كلمات الصفحة المفتوحة قدامك
    func start(_ mode: Recital.Mode, from a: Int? = nil, to z: Int? = nil, memory: Bool = false, page: Range<Int> = 0..<0, file: [URL] = []) {
        stop(save: false); plan = Plan(mode: mode, from: a, to: z, memory: memory, page: page, file: file)
        Reciter.shared.stop(); _ = Feel.shared; state = .loading(0); QuranStore.shared.wrong = []; QuranStore.shared.soft = []
        halt = Halt(); ahead = nil; moving = false; finder = a == nil && mode == .recite ? Finder(page: page) : nil
        let before = closing
        job = Task {
            do {
                await before?.value              // الجلسة اللي قبل تقفل المايك أول
                if engine == nil { engine = try await Self.load() }
                try Task.checkCancellation()
                let e = Ear(); ear = e; recital = Recital(mode, memory: memory, from: a.map { Mushaf.shared.ayahs[$0] })
                try await aim(a, to: z, keep: finder != nil)
                if file.isEmpty { await Feel.shared.sounds.ready(); try await e.open() } else { Task { await Self.feed(file, e); if RootView.shot == "fix" { try? await Task.sleep(nanoseconds: 4_000_000_000); stop() } } }
                try Task.checkCancellation()
                state = .listening
            } catch { if !Task.isCancelled { fail(error) } }
        }
    }
    private func fail(_ error: Error) {
        guard !(error is CancellationError) else { return }
        if let e = ear { Task.detached { e.close() } }
        state = .failed(error as? Ear.Fault == .denied ? tr("المايك مقفل للتطبيق. افتحه من إعدادات الآيفون.") : (error is Ear.Fault ? tr("ما قدرنا نفتح المايك الحين.") : tr("أول مرة نحتاج إنترنت ننزّل ملف السمع (42 ميجا). تأكد من الاتصال وجرّب.")))
        NSLog("MISBAH listen gave up \(error)")
    }
    /// يفتح جلسة سمع جديدة والمايك ما ينقطع: حرة، أو من آية لآخر السورة (أو z)
    private func aim(_ a: Int?, to z: Int? = nil, keep: Bool = false) async throws {
        guard let engine, let ear, let me = recital?.began else { throw CancellationError() }
        let policy = SessionPolicy(confirm: .nextWord, pronunciation: Hifz.shared.data.pronounce && judged ? .all : nil), m = Mushaf.shared, s: TilawaSession
        if let a {
            let p = m.place(a), i = m.surahs[p.surah - 1], e = z.map { m.place($0) }, last = e?.surah == p.surah ? e!.ayah : i.c
            s = try await engine.startMemorization(Passage(surah: p.surah, fromAyah: p.ayah, toAyah: last), policy: policy)
            base = m.ayahs[a]..<m.ayahs[i.f + last]
        } else { s = try await engine.startFreeRecitation(policy: policy); base = 0..<0 }
        guard recital?.began == me else { s.dispose(); throw CancellationError() }
        let old = session
        turn += 1; off = 0; session = s; if halt.at == nil { halt.fresh() }
        let n = turn, l = s.events
        pump?.cancel()
        pump = Task { do { for try await e in l { guard n == turn, !Task.isCancelled else { return }; take(e) } } catch { if n == turn, !Task.isCancelled { fail(error) } } }
        ear.give(s, keep: keep); old?.dispose()
    }
    /// نفسها وسط القراءة: اللي ينقال وقت التبديل ينحفظ وينعاد على الجلسة الجديدة
    private func move(_ a: Int?, to z: Int? = nil, fresh: Bool = true) {
        guard !moving else { return }
        moving = true; if fresh { ear?.hold() }
        Task { do { try await aim(a, to: z, keep: a == nil) } catch { if !(error is CancellationError) { NSLog("MISBAH listen move \(error)") } }; moving = false }
    }
    /// save: نحسب الجلسة ونعرض خلاصتها. آخر كلمة ينحكم عليها بعد ما يخلص الصوت، فنسمع باقي المحرك قبل الحساب
    func stop(save: Bool = true) {
        job?.cancel(); job = nil; pump?.cancel(); pump = nil; calm?.cancel(); voice?.cancel()
        let e = ear, s = session, r = recital, judged = judged, waiting = halt.at != nil || finder != nil || moving, n = turn
        ear = nil; session = nil; recital = nil; state = .off; ayah = nil; word = nil; stuck = nil; cheer = false; saying = false; halt = Halt(); finder = nil; moving = false
        guard e != nil || s != nil else { return }
        closing = Task {
            await Task.detached { e?.close() }.value
            let tail = (try? await s?.end()) ?? []
            s?.dispose(); Library.audio(false)
            guard save, judged, var r else { return }
            if !waiting { for e in tail { Self.add(e, to: &r, turn: n) } }
            r.close(); NSLog("MISBAH recital \(r.mode) words \(r.words.count) bad \(r.bad) slips \(r.slips.count)")
            Hifz.shared.record(r); if r.words.count >= 3 || r.mode == .test { done = r }
        }
    }

    // MARK: الوقفة عند الغلط
    /// الشيخ يقرأ له الموضع، والمايك مسكّر لين يخلص
    func say() {
        guard let s = stuck, !saying else { return }
        let m = Mushaf.shared, a = m.words(ofAyah: m.ayah(ofWord: s.word))
        saying = true; ear?.hush(120)
        voice = Task {
            await Reciter.shared.say(s.hit.kind == .skipped ? s.word..<a.upperBound : max(a.lowerBound, s.word - 1)..<s.word + 1)
            saying = false; ear?.hush(0.2)
        }
    }
    /// «كمّل»: ندوّر وين بيكمّل من جديد. وright: المحرك غلطان، فتنشال من الأخطاء
    func pass(right: Bool) {
        guard let s = stuck else { return }
        voice?.cancel()
        if right, var r = recital { r.hits = r.hits.filter { $0.value.0 != s.word }; recital = r; paint(old: [:]) }
        NSLog("MISBAH halt pass \(right)"); halt.leave(); stuck = nil
        finder = Finder(page: Mushaf.shared.words(onPage: Mushaf.shared.page(ofWord: s.word))); move(nil)
    }
    private func act(_ c: Halt.Call) {
        let m = Mushaf.shared
        switch c {
        case .none: return
        case .stop, .again:
            guard let s = halt.at else { return }
            let a = m.ayah(ofWord: s.word), p = m.place(a), w = s.word - m.ayahs[a]
            NSLog("MISBAH halt \(c) \(p.surah):\(p.ayah):\(w + 1) \(s.hit.kind)")
            stuck = s; cheer = false; ahead = nil; ayah = a; word = s.word; nudge += 1
            Feel.shared.slip(); ear?.hush(Hifz.shared.data.tone.length)
            UIAccessibility.post(notification: .announcement, argument: tr("\(s.hit.kind.title)، ارجع لها"))
            move(w < 8 && p.ayah > 1 ? a - 1 : a, to: plan.to)     // ممكن يرجع من الآية اللي قبلها
        case .remind: nudge += 1; Feel.shared.slip(); ear?.hush(Hifz.shared.data.tone.length)
        case .right:
            NSLog("MISBAH halt right"); stuck = nil; cheer = true; Feel.shared.right()
            let n = nudge; Task { try? await Task.sleep(nanoseconds: 1_800_000_000); if n == nudge { cheer = false } }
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
    private static func add(_ e: TilawaEvent, to r: inout Recital, turn: Int) {
        switch e {
        case .position(let p): if p.state == .locked, let o = p.observed.first, let i = index(o.word) { r.reach(i, from: index(o.span.start)) }
        case .checker(let c):
            guard r.mode == .recite || r.mode == .test else { return }     // المتابعة المجانية بدون حكم على القراءة
            let id = "\(turn)·\(c.id)"
            if c.state == .confirmed || c.due == true, let i = index(c.location) { r.note(id, i, hit(c.errorClass)) } else if c.state == .resolved || c.state == .uncertain { r.drop(id) }
        default: break
        }
    }
    private func take(_ e: TilawaEvent) {
        guard !moving, var r = recital else { return }
        if finder != nil { return find(e) }
        let old = r.slips; var call = Halt.Call.none, count = !halting || halt.at == nil
        if halting {
            switch e {
            case .position(let p):
                guard p.state == .locked, let o = p.observed.first, let i = Self.index(o.word) else { break }
                call = halt.moved(i, from: Self.index(o.span.start) ?? i); count = halt.at == nil; calm?.cancel()
                if halt.at != nil { calm = Task { try? await Task.sleep(nanoseconds: 1_200_000_000); if !Task.isCancelled, !moving { act(halt.quiet()) } } }
            case .checker(let c):
                let h = Self.hit(c.errorClass)
                guard h.kind != .tajweed, let i = Self.index(c.location) else { break }
                call = halt.mark(c.id, i, h, c.state == .confirmed || c.due == true ? .sure : (c.state == .suspected ? .open : .gone))
                count = halt.at == nil || call == .stop          // وهو واقف ما نحسب عليه غيرها
            default: break
            }
        }
        if count { Self.add(e, to: &r, turn: turn) }
        if case .position = e, count, let i = r.last, r.words.contains(i) { show(i) }
        if let c = recital, r.last != c.last || r.hits.keys != c.hits.keys || r.slips != old { recital = r }
        if r.slips != old { paint(old: old, quiet: call != .none) }
        act(call)
        if case .position(let p) = e, let i = p.observed.first.flatMap({ Self.index($0.word) }), p.state == .locked { stray(i) }
        // وصل آخر المقطع: نعطيه لحظة ونقفل لحالنا
        if halt.at == nil, let z = plan.to, let w = word, w >= Mushaf.shared.words(ofAyah: z).upperBound - 1, !ending {
            ending = true; let began = r.began
            Task { try? await Task.sleep(nanoseconds: 1_400_000_000); ending = false; if recital?.began == began, halt.at == nil { stop() } }
        }
    }
    /// أول القراءة بدون تحديد: أول ما نعرف مكانه نحدد السورة من عنده، ونعيد عليها اللي قاله. كذا الكلمة الناقصة تبان بعد كلمتين بدل آيتين
    private func find(_ e: TilawaEvent) {
        guard case .position(let p) = e, p.state == .locked else { return }
        let all = (p.observed + (p.hypotheses ?? [])).compactMap { o in Self.index(o.word).map { (word: $0, from: Self.index(o.span.start) ?? $0) } }
        guard let best = all.first(where: { plan.page.contains($0.word) }) ?? all.first else { return }
        show(best.word)
        if let f = finder?.hear(all) { finder = nil; ahead = best.word; move(Mushaf.shared.ayah(ofWord: f), fresh: false) }
    }
    /// راح لمكان ثاني غير المقطع: نتبعه
    private func stray(_ i: Int) {
        guard !base.isEmpty, plan.to == nil, plan.mode == .recite, halt.at == nil else { return }
        off = base.contains(i) ? 0 : off + 1
        if off >= 4 { move(Mushaf.shared.ayah(ofWord: i)) }
    }
    private func show(_ i: Int) {
        guard stuck == nil else { return }                                    // واقف: المؤشر ثابت على الكلمة
        if let a = ahead { if i < a, i > a - 60 { return }; ahead = nil }     // يعيد اللي انسمع قبل، والمؤشر ما يرجع
        let m = Mushaf.shared, a = m.ayah(ofWord: i)
        if ayah != a { ayah = a; let p = m.place(a); NSLog("MISBAH listen \(p.surah):\(p.ayah)") }
        if word != i { word = i }
    }
    private func paint(old: [Int: Hifz.Hit], quiet: Bool = true) {
        let new = slips
        if !quiet, new.contains(where: { old[$0.key] == nil && $0.value.kind != .tajweed }) { Feel.shared.slip(sound: false) }   // يكمّل قراءته، فبدون صوت يدخل على المايك
        QuranStore.shared.wrong = Set(new.filter { $0.value.kind != .tajweed }.keys); QuranStore.shared.soft = Set(new.filter { $0.value.kind == .tajweed }.keys)
    }
    private var ending = false

    /// للاختبار بالمحاكي (بدون مايك): تلاوة مسجلة كأنها صوت القارئ
    private static func feed(_ files: [URL], _ ear: Ear) async {
        for u in files {
            guard let (tmp, _) = try? await URLSession.shared.download(from: u) else { NSLog("MISBAH listen no file"); continue }
            let f = tmp.deletingPathExtension().appendingPathExtension("mp3"); try? FileManager.default.moveItem(at: tmp, to: f)
            guard let a = try? AVAudioFile(forReading: f) else { continue }
            let n = AVAudioFrameCount(a.processingFormat.sampleRate / 10)
            while a.framePosition < a.length, let b = AVAudioPCMBuffer(pcmFormat: a.processingFormat, frameCapacity: n), (try? a.read(into: b, frameCount: n)) != nil {
                ear.hear(b); try? await Task.sleep(nanoseconds: 60_000_000)
            }
        }
        NSLog("MISBAH listen fed")
    }
    static func sample(_ surah: Int, _ ayahs: [Int]) -> [URL] { ayahs.map { URL(string: String(format: "https://everyayah.com/data/Husary_64kbps/%03d%03d.mp3", surah, $0))! } }
}
