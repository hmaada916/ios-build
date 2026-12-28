import SwiftUI

/// ذاكرة الحفظ: كل كلمة غلطت فيها، وكل جلسة، ومتى ترجع لكل صفحة. كلها على الجهاز
@MainActor
final class Hifz: ObservableObject {
    enum Kind: String, Codable {
        case wrong, missed, added, skipped, tajweed
        var title: String { switch self { case .wrong: return tr("هنا غلط"); case .missed: return tr("نسيت كلمة"); case .added: return tr("زدت كلمة"); case .skipped: return tr("فاتك من هنا"); case .tajweed: return tr("ملاحظة نطق") } }
        var name: String { switch self { case .wrong: return tr("كلمة غلط"); case .missed: return tr("كلمة ناقصة"); case .added: return tr("كلمة زايدة"); case .skipped: return tr("تجاوزت آية"); case .tajweed: return tr("ملاحظة نطق") } }
    }
    struct Hit: Codable, Equatable { var kind: Kind, note: String? = nil; var name: String { note.map { "\(kind.name): \(tr(data: $0))" } ?? kind.name } }
    struct Slip: Codable, Equatable, Identifiable { var word: Int, hit: Hit, count = 1, at = Date(), good = 0; var id: Int { word } }
    struct Take: Codable, Equatable, Identifiable { var id = UUID(), at = Date(), seconds = 0, words = 0, slips = 0, from = 0, to = 0, test = false }
    struct Page: Codable, Equatable { var every = 1.0, due = Date(), score = 0.0, times = 0 }
    enum Mode: String, Codable, CaseIterable, Identifiable {
        case listen, recite, test
        var id: String { rawValue }
        var name: String { switch self { case .listen: return tr("استمع"); case .recite: return tr("سمّع"); case .test: return tr("اختبر") } }
        var symbol: String { switch self { case .listen: return "speaker.wave.2.fill"; case .recite: return "mic.fill"; case .test: return "questionmark" } }
        var stone: Stone { switch self { case .listen: return .lapis; case .recite: return .turquoise; case .test: return .amber } }
    }
    /// صوت التنبيه إذا غلط، وكم ثانية نصم المايك لين يخلص
    enum Tone: String, Codable, CaseIterable, Identifiable {
        case beads, knock, hasbuk, off
        var id: String { rawValue }
        var name: String { switch self { case .beads: return tr("خرزتين"); case .knock: return tr("طرقتين"); case .hasbuk: return tr("«حسبك»"); case .off: return tr("بدون") } }
        var length: Double { switch self { case .beads: return 0.45; case .knock: return 0.35; case .hasbuk: return 1; case .off: return 0 } }
    }
    struct Data: Codable, Equatable {
        var slips: [Slip] = []
        var takes: [Take] = []
        var pages: [String: Page] = [:]          // رقم الصفحة ← موعد مراجعتها
        var hours = Array(repeating: 0, count: 24)   // متى تقرأ عادة
        var halt = true                          // يوقف القارئ عند الغلط لين يصححه
        var tone = Tone.beads, buzz = true
        var pronounce = false                    // ملاحظات النطق والتجويد
        var coach = false                        // شاف بطاقات التعريف
        var mode = Mode.recite
    }
    static let shared = Hifz()
    @Published var data: Data { didSet { if data != oldValue { Saver.later(data, "hifz") } } }
    private init() { data = Tolerant.load("hifz", or: Data()); if data.hours.count != 24 { data.hours = Array(repeating: 0, count: 24) } }

    // MARK: بعد كل جلسة
    func record(_ r: Recital) {
        guard r.words.count >= 3 else { return }
        var d = data
        for (w, h) in r.slips {
            if let i = d.slips.firstIndex(where: { $0.word == w }) { d.slips[i].count += 1; d.slips[i].at = Date(); d.slips[i].good = 0; d.slips[i].hit = h }
            else { d.slips.append(Slip(word: w, hit: h)) }
        }
        // قريتها صح مرتين بعد الغلط: انحفظت وتطلع من القائمة
        for i in d.slips.indices where r.words.contains(d.slips[i].word) && r.slips[d.slips[i].word] == nil { d.slips[i].good += 1 }
        d.slips.removeAll { $0.good >= 2 }
        let m = Mushaf.shared, w = r.words.sorted()
        d.takes.insert(Take(seconds: r.seconds, words: r.words.count, slips: r.bad, from: m.ayah(ofWord: w[0]), to: m.ayah(ofWord: w[w.count - 1]), test: r.mode == .test), at: 0)
        if d.takes.count > 400 { d.takes.removeLast(d.takes.count - 400) }
        if r.memory {
            for p in Set(w.map { m.page(ofWord: $0) }) {
                let all = m.words(onPage: p), got = w.filter(all.contains)
                guard Double(got.count) >= Double(all.count) * 0.6 else { continue }
                let bad = r.slips.filter { all.contains($0.key) && $0.value.kind != .tajweed }.count
                d.pages["\(p)"] = Self.next(d.pages["\(p)"], bad: bad, of: got.count)
            }
        }
        data = d; seen(); PlanStore.shared.hear(r)
    }
    /// مواعيد المراجعة: الصفحة المتقنة تبعد كل مرة لين ثلاثة أشهر، وغلطة وحدة تقرّبها، واللي فيها أخطاء ترجع لك بكرة
    static func next(_ o: Page?, bad: Int, of n: Int, now: Date = Date()) -> Page {
        var p = o ?? Page(every: 1, due: now), days: Double; let first = p.times == 0
        switch bad {
        case 0: p.every = first ? max(3, p.every) : min(90, max(3, p.every * 2.2)); days = p.every
        case 1: p.every = max(2, p.every * 0.6); days = p.every
        default: p.every = max(1, p.every * 0.25); days = 1
        }
        p.score = 1 - Double(bad) / Double(max(1, n)); p.times += 1; p.due = Calendar.current.startOfDay(for: now).addingTimeInterval(86400 * days.rounded()); return p
    }
    var due: [Int] { due(by: Date()) }
    func due(by d: Date) -> [Int] { data.pages.filter { $0.value.due <= d }.sorted { $0.value.due < $1.value.due }.compactMap { Int($0.key) } }
    /// «محفوظي»: السور اللي حفظها من قبل تتوزع مراجعتها على الأيام، خمس صفحات باليوم بالكثير أول مرة
    func add(surah s: Int) {
        let m = Mushaf.shared, i = m.surahs[s - 1], r = m.page(ofAyah: i.f)...m.page(ofAyah: i.f + i.c - 1), day = Calendar.current.startOfDay(for: Date())
        var d = data, k = d.pages.values.filter { $0.times == 0 }.count
        for p in r where d.pages["\(p)"] == nil { d.pages["\(p)"] = Page(every: 7, due: day.addingTimeInterval(86400 * Double(k / 5))); k += 1 }
        data = d
    }
    func remove(surah s: Int) {
        let m = Mushaf.shared, i = m.surahs[s - 1]; var d = data
        for p in m.page(ofAyah: i.f)...m.page(ofAyah: i.f + i.c - 1) where d.pages["\(p)"]?.times == 0 { d.pages["\(p)"] = nil }
        data = d
    }
    func has(surah s: Int) -> Bool { let m = Mushaf.shared, i = m.surahs[s - 1]; return (m.page(ofAyah: i.f)...m.page(ofAyah: i.f + i.c - 1)).allSatisfy { data.pages["\($0)"] != nil } }

    // MARK: تذكير يتعلّم وقتك
    func seen() { data.hours[Calendar.current.component(.hour, from: Date())] += 1 }
    /// الساعة اللي تقرأ فيها أكثر شي. قبل ما نعرفك: تسعة الليل
    var hour: Int {
        let h = data.hours; guard h.reduce(0, +) >= 5 else { return 21 }
        func s(_ i: Int) -> Int { h[i] * 2 + h[(i + 23) % 24] + h[(i + 1) % 24] }
        return (0..<24).max { s($0) < s($1) } ?? 21
    }
    func reminders(_ tz: TimeZone) -> [(title: String, body: String, at: Date)] {
        var g = Calendar(identifier: .gregorian); g.timeZone = tz
        let q = QuranStore.shared, m = Mushaf.shared, today = g.startOfDay(for: Date()), a = m.ayahs(onPage: q.data.page).lowerBound
        return (0..<5).compactMap { i in
            guard let d = g.date(byAdding: .day, value: i, to: today), let t = g.date(bySettingHour: hour, minute: 0, second: 0, of: d), t > Date() else { return nil }
            if i == 0, q.readToday >= q.data.pageGoal { return nil }     // خلّص ورده اليوم
            let n = due(by: t).count
            if n > 0 { return (tr("مراجعة اليوم"), n == 1 ? tr("عندك صفحة وحدة حان وقت مراجعتها.") : (n == 2 ? tr("عندك صفحتين حان وقت مراجعتهم.") : tr("عندك \(n) \(n <= 10 ? tr("صفحات") : tr("صفحة")) حان وقت مراجعتها.")), t) }
            if let r = q.portion { return (tr("ورد الختمة"), tr("وردك اليوم يبدأ من صفحة \(r.lowerBound)."), t) }
            return (tr("وردك من القرآن"), tr("وقفت عند سورة \(m.surahs[m.place(a).surah - 1].name)، صفحة \(q.data.page)."), t)
        }
    }

    // MARK: أرقام
    struct Sum { var words = 0, slips = 0, seconds = 0; var score: Double { words == 0 ? 0 : max(0, 1 - Double(slips) / Double(words)) } }
    func sum(days: Int) -> Sum { data.takes.filter { $0.at > Calendar.current.startOfDay(for: Date()).addingTimeInterval(-86400 * Double(days - 1)) }.reduce(into: Sum()) { $0.words += $1.words; $0.slips += $1.slips; $0.seconds += $1.seconds } }
    /// كلمات كل يوم، من الأقدم لليوم
    func daily(_ n: Int) -> [(Date, Sum)] {
        let c = Calendar.current, t = c.startOfDay(for: Date())
        return (0..<n).reversed().map { i in
            let d = c.date(byAdding: .day, value: -i, to: t)!
            return (d, data.takes.filter { c.isDate($0.at, inSameDayAs: d) }.reduce(into: Sum()) { $0.words += $1.words; $0.slips += $1.slips; $0.seconds += $1.seconds })
        }
    }

    /// بيانات للّقطات بس
    func demo() {
        guard RootView.shot != nil else { return }
        let m = Mushaf.shared; var d = Data(); d.coach = true
        for (i, w) in [(m.index(67, 3), 7), (m.index(67, 8), 3), (m.index(18, 10), 5), (m.index(36, 12), 6), (m.index(55, 33), 4)].map({ m.ayahs[$0.0] + $0.1 }).enumerated() {
            d.slips.append(Slip(word: w, hit: [Hit(kind: .wrong), Hit(kind: .missed), Hit(kind: .tajweed, note: "الغنّة"), Hit(kind: .missed), Hit(kind: .wrong)][i], count: [3, 1, 2, 1, 2][i], at: Date().addingTimeInterval(-9000 * Double(i + 1))))
        }
        for i in 0..<14 where i % 5 != 3 { d.takes.append(Take(at: Date().addingTimeInterval(-86400 * Double(i) - 600), seconds: 260 + (i * 97) % 400, words: 120 + (i * 83) % 260, slips: (i * 7) % 9, from: m.index(67, 1), to: m.index(67, 12))) }
        for (i, p) in (562...568).enumerated() { d.pages["\(p)"] = Page(every: 4, due: Date().addingTimeInterval(86400 * Double(i - 3)), score: 0.97, times: 2) }
        data = d
    }
}

extension Mushaf {
    func words(onPage p: Int) -> Range<Int> { pages[p - 1]..<(p < Self.pageCount ? pages[p] : Self.wordCount) }
}

/// تسميع واحد من أوله لآخره
struct Recital: Equatable, Identifiable {
    var id: Date { began }
    enum Mode: Equatable { case follow, recite, test, find }
    var mode: Mode, memory: Bool
    var words: Set<Int> = []
    var hits: [String: (Int, Hifz.Hit)] = [:]     // رقم الملاحظة من المحرك ← الكلمة ونوعها
    var last: Int?
    var began = Date(), seconds = 0
    init(_ m: Mode, memory: Bool, from: Int? = nil) { mode = m; self.memory = memory; last = from.map { $0 - 1 } }
    static func == (a: Recital, b: Recital) -> Bool { a.words == b.words && a.seconds == b.seconds && a.slips == b.slips && a.began == b.began }

    var slips: [Int: Hifz.Hit] { Dictionary(hits.values.map { ($0.0, $0.1) }) { a, b in a.kind == .tajweed ? b : a } }
    /// الأخطاء اللي تنحسب: كلمات. ملاحظات النطق ما تنقص الدرجة
    var bad: Int { slips.values.filter { $0.kind != .tajweed }.count }
    var score: Double { words.isEmpty ? 0 : max(0, 1 - Double(bad) / Double(words.count)) }

    /// انتقلت القراءة لكلمة: نحسبها مع اللي بينها وبين السابقة
    mutating func reach(_ w: Int, from f: Int? = nil) {
        if last == nil, let f, f <= w { last = f - 1 }
        if let l = last, w > l, w - l <= 25 { words.formUnion((l + 1)...w) } else { words.insert(w) }
        last = w
    }
    mutating func note(_ id: String, _ w: Int, _ h: Hifz.Hit) { hits[id] = (w, h) }
    mutating func drop(_ id: String) { hits[id] = nil }
    mutating func close() { seconds = max(1, Int(Date().timeIntervalSince(began))) }
}
