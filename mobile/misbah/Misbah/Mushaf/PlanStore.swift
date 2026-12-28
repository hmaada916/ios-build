import SwiftUI

/// رفيق الحفظ: خطتك، ودرس اليوم، ومراجعته القريبة. التسميع نفسه يكمّلها لحاله
@MainActor
final class PlanStore: ObservableObject {
    struct Data: Codable, Equatable { var now: HifzPlan?; var at = 0.0 }
    /// وش صار بالدرس بعد آخر تسميع، تنعرض مع الخلاصة
    enum Verdict: Equatable { case learnt(Lesson), short(Lesson, Double), kept(Lesson), slipped(Lesson) }
    static let shared = PlanStore()
    @Published var data: Data { didSet { if data != oldValue { Saver.later(data, "plan") } } }
    @Published private(set) var verdict: (id: Date, v: Verdict)?
    private init() { data = Tolerant.load("plan", or: Data()) }

    static let map: QuranMap = { let m = Mushaf.shared; return QuranMap(firsts: m.surahs.map(\.f), counts: m.surahs.map(\.c), words: m.ayahs, pages: m.pages) }()
    var plan: HifzPlan? { data.now }
    private var pages: [String: Hifz.Page] { Hifz.shared.data.pages }

    /// محفوظ من قبل: كل صفحات الآية بجدول المراجعة
    private func known(_ pages: Set<Int>) -> (Int) -> Bool { let m = Self.map; return { pages.contains(m.page($0)) && pages.contains(m.lastPage($0)) } }
    private var scheduled: Set<Int> { Set(pages.keys.compactMap(Int.init)) }

    // MARK: درس اليوم
    enum Today: Equatable { case none, lesson(Lesson), done(Int), rest, complete }
    var today: Today {
        guard let p = plan else { return .none }
        if let l = p.open { return .lesson(l) }
        let n = p.finished(on: Date()).count
        if n > 0 { return .done(n) }
        return p.active(Date()) ? .complete : .rest
    }
    /// يجهّز درس اليوم إذا جاء يومه. extra: يبي زيادة على درسه
    func prepare(extra: Bool = false) {
        guard var p = plan, p.open == nil else { return }
        guard extra || (p.active(Date()) && p.finished(on: Date()).isEmpty) else { return }
        guard let l = p.next(Self.map, known: known(scheduled)) else { return }
        p.lessons.append(l); data.now = p
    }
    func start(_ p: HifzPlan) { var x = p; x.started = Date(); x.lessons = plan?.lessons.filter { $0.done != nil } ?? []; data = Data(now: x, at: Date().timeIntervalSince1970); prepare(extra: true) }
    func change(_ p: HifzPlan) { var x = p; x.lessons.removeAll { $0.done == nil && !$0.heard && !$0.read }; data.now = x; prepare() }
    func drop() { data = Data(now: nil, at: Date().timeIntervalSince1970) }
    func lesson(_ id: UUID?) -> Lesson? { id.flatMap { i in plan?.lessons.first { $0.id == i } } }
    func step(_ id: UUID, heard: Bool? = nil, read: Bool? = nil) {
        guard var p = plan, let i = p.lessons.firstIndex(where: { $0.id == id }) else { return }
        if let heard { p.lessons[i].heard = heard }; if let read { p.lessons[i].read = read }; data.now = p
    }

    /// بعد كل تسميع من الحفظ: إذا غطّى درس اليوم أو درس مراجعة ينحسب له لحاله
    func hear(_ r: Recital) {
        verdict = nil
        guard var p = plan, r.mode == .recite, r.memory else { return }
        let m = Self.map
        func score(_ l: Lesson) -> Double? {
            guard HifzPlan.covered(r.words, l.range, m) >= 0.85 else { return nil }
            let w = m.words[l.from]..<m.words[l.range.upperBound + 1], n = r.words.filter(w.contains).count, bad = r.slips.filter { w.contains($0.key) && $0.value.kind != .tajweed }.count
            return max(0, 1 - Double(bad) / Double(max(1, n)))
        }
        if let l = p.open, let s = score(l) {
            if s >= 0.9 { p.finish(l.id, score: s); data.now = p; hand(l); verdict = (r.began, .learnt(l)) } else { verdict = (r.began, .short(l, s)) }
        }
        for l in p.near() { if let s = score(l) { p.review(l.id, score: s); data.now = p; if verdict == nil { verdict = (r.began, s >= 0.85 ? .kept(l) : .slipped(l)) } } }
        Notifier.reschedule(AppModel.shared.prefs)
    }
    /// بدون مايك: يحكم على نفسه
    func self_(_ l: Lesson, good: Bool) {
        guard var p = plan else { return }
        if l.done == nil { guard good else { return }; p.finish(l.id, score: 1); data.now = p; hand(l) } else { p.review(l.id, score: good ? 1 : 0.8); data.now = p }
        Feel.shared.done(AppModel.shared.prefs); Notifier.reschedule(AppModel.shared.prefs)
    }
    /// اكتملت كل آيات الصفحة: تدخل المراجعة البعيدة بعد أسبوع
    private func hand(_ l: Lesson) {
        guard let p = plan else { return }
        let m = Self.map, mine = Set(p.learnt.flatMap { Array($0.range) }), had = known(scheduled); var d = Hifz.shared.data
        for q in m.page(l.from)...m.lastPage(l.range.upperBound) where d.pages["\(q)"] == nil && m.on(q).allSatisfy({ mine.contains($0) || had($0) }) {
            d.pages["\(q)"] = Hifz.Page(every: 7, due: HifzPlan.day(Date(), 7, .current))
        }
        Hifz.shared.data = d
    }

    // MARK: أرقام
    /// كل الآيات المحفوظة: من الخطة ومن «محفوظي»
    var held: Set<Int> {
        let m = Self.map, s = scheduled, k = known(s); var o = Set(plan?.learnt.flatMap { Array($0.range) } ?? [])
        for p in s { for a in m.on(p) where k(a) { o.insert(a) } }
        return o
    }
    /// نسبة المحفوظ من كل جزء، لحلقة الأحجار
    func juz(_ held: Set<Int>) -> [Double] {
        let j = Mushaf.shared.juz + [6236]
        return (0..<30).map { i in let r = j[i]..<j[i + 1]; return Double(r.reduce(0) { $0 + (held.contains($1) ? 1 : 0) }) / Double(max(1, r.count)) }
    }
    func end(_ held: Set<Int>) -> Date? {
        guard let p = plan else { return nil }
        let m = Self.map, left = p.route.reduce(0) { n, s in n + m.ayahs(s).reduce(0) { held.contains($1) ? $0 : $0 + m.words[$1 + 1] - m.words[$1] } }
        return p.finish(m, words: left)
    }
    /// آخر أسابيع: 0 هذا الأسبوع
    func week(_ back: Int = 0) -> HifzWeek {
        let m = Mushaf.shared
        let logs = Hifz.shared.data.takes.map { t in HifzWeek.Log(at: t.at, words: t.words, slips: t.slips, seconds: t.seconds, pages: t.test || t.words < 60 ? 0 : max(1, m.page(ofAyah: t.to) - m.page(ofAyah: t.from))) }
        return HifzWeek.make(logs, plan, back: back)
    }
    static func title(_ l: Lesson) -> String {
        let m = Mushaf.shared, a = m.place(l.from), z = m.place(l.range.upperBound), n = m.title(a.surah)
        return a.ayah == z.ayah ? tr("\(n)، الآية \(a.ayah)") : (a.ayah == 1 && z.ayah == m.surahs[a.surah - 1].c ? tr("سورة \(n) كاملة") : "\(n) \(Fmt.range(a.ayah, z.ayah))")
    }
    static func words(_ l: Lesson) -> Int { map.weight(l.range) }

    // MARK: التذكير
    func reminders(_ tz: TimeZone) -> [(id: String, title: String, body: String, at: DateComponents)] {
        guard let p = plan, let t = p.minute else { return [] }
        var g = Calendar(identifier: .gregorian); g.timeZone = tz; let now = Date()
        return (0..<4).compactMap { i in
            let d = g.date(byAdding: .day, value: i, to: now)!, at = g.startOfDay(for: d).addingTimeInterval(60 * Double(t))
            guard at > now else { return nil }
            let near = p.near(at).count, new = p.active(d, g) && !(i == 0 && !p.finished(on: now, g).isEmpty)
            guard new || near > 0 else { return nil }
            var c = g.dateComponents([.year, .month, .day, .hour, .minute], from: at); c.timeZone = tz
            let l = i == 0 ? p.open : nil
            return ("plan-\(i)", tr("درس الحفظ"), new ? (l.map { tr("\(Self.title($0)) ينتظرك. كم دقيقة وتخلّصه.") } ?? tr("درسك الجديد جاهز. كم دقيقة وتخلّصه.")) : tr("راجع درس الأمس قبل ما تنساه."), c)
        }
    }

    func demo() {
        guard RootView.shot != nil else { return }
        let m = Mushaf.shared; var p = HifzPlan(order: .up, first: 67, lines: 5, started: Date().addingTimeInterval(-86400 * 12), minute: 20 * 60)
        for (i, r) in [(1, 4), (5, 7), (8, 10), (11, 14), (15, 18), (19, 21)].enumerated() {
            let d = Date().addingTimeInterval(-86400 * Double(7 - i)); var l = Lesson(from: m.index(67, r.0), to: m.index(67, r.1), given: d); l.heard = true; l.read = true; l.done = d; l.score = 0.97; l.stage = min(4, 5 - i); l.due = i > 3 ? Date().addingTimeInterval(-60) : Date().addingTimeInterval(86400 * Double(5 - i))
            p.lessons.append(l)
        }
        var l = Lesson(from: m.index(67, 22), to: m.index(67, 24)); l.heard = true; p.lessons.append(l); data.now = p
    }
}
