import Foundation

// حسابات بحتة بدون شاشات، عشان تنفحص لحالها (Tools/check)

/// خريطة المصحف اللي تحتاجها الحسابات: أول آية بكل سورة وعدد آياتها، وأول كلمة بكل آية، وأول كلمة بكل صفحة
struct QuranMap {
    let firsts: [Int], counts: [Int], words: [Int], pages: [Int]
    func surah(_ a: Int) -> Int { var l = 0, h = firsts.count - 1; while l < h { let m = (l + h + 1) / 2; if firsts[m] <= a { l = m } else { h = m - 1 } }; return l + 1 }
    func ayahs(_ s: Int) -> ClosedRange<Int> { firsts[s - 1]...(firsts[s - 1] + counts[s - 1] - 1) }
    func weight(_ r: ClosedRange<Int>) -> Int { words[r.upperBound + 1] - words[r.lowerBound] }
    private func at(_ l: [Int], _ v: Int) -> Int { var a = 0, b = l.count - 1; while a < b { let m = (a + b + 1) / 2; if l[m] <= v { a = m } else { b = m - 1 } }; return a }
    func page(_ a: Int) -> Int { at(pages, words[a]) + 1 }
    func lastPage(_ a: Int) -> Int { at(pages, words[a + 1] - 1) + 1 }
    /// كل الآيات اللي لها كلمة بالصفحة
    func on(_ p: Int) -> ClosedRange<Int> { at(words, pages[p - 1])...at(words, (p < pages.count ? pages[p] : words[words.count - 1]) - 1) }
}

/// درس واحد: آيات متتالية من سورة وحدة، وموعد مراجعته القريبة
struct Lesson: Codable, Equatable, Identifiable {
    var id = UUID()
    var from: Int, to: Int
    var given = Date()
    var heard = false, read = false
    var done: Date? = nil
    var score = 0.0
    var stage = 0, due = Date()              // المراجعة القريبة: كم مرة راجعه، ومتى الجاية
    var range: ClosedRange<Int> { from...max(from, to) }
}

/// خطة الحفظ: من وين يبدأ، وكم كل يوم، وأي أيام
struct HifzPlan: Codable, Equatable {
    enum Order: String, Codable, CaseIterable, Identifiable { case up, down; var id: String { rawValue } }
    var order = Order.up                     // up: من الناس طالع للبقرة، وdown: من البقرة نازل
    var first = 114                          // السورة اللي يبدأ منها
    var lines = 5                            // المقدار بأسطر المصحف (الصفحة 15)
    var days: Set<Int> = [1, 2, 3, 4, 5, 6, 7]   // 1 الأحد
    var started = Date()
    var minute: Int? = nil                   // وقت التذكير بالدقائق من أول اليوم
    var lessons: [Lesson] = []

    static let wordsPerLine = 128.0 / 15
    /// أبعد ما نراجع الدرس لحاله، بعدها تنتقل صفحته للمراجعة البعيدة
    static let steps = [1, 2, 4, 7, 14]

    var open: Lesson? { lessons.last { $0.done == nil } }
    var learnt: [Lesson] { lessons.filter { $0.done != nil } }

    /// السور بترتيب الخطة
    var route: [Int] { order == .up ? Array((1...max(1, first)).reversed()) : Array(min(first, 114)...114) }

    /// الدرس الجاي: يكمل من بعد آخر درس. known: آيات محفوظة من قبل، نتخطاها
    func next(_ m: QuranMap, known: (Int) -> Bool, now: Date = Date()) -> Lesson? {
        let taken = Set(lessons.flatMap { Array($0.range) }), budget = Double(lines) * Self.wordsPerLine
        for s in route {
            let r = m.ayahs(s); guard let a = r.first(where: { !taken.contains($0) && !known($0) }) else { continue }
            var z = a
            while z < r.upperBound, !taken.contains(z + 1), !known(z + 1), Double(m.weight(a...(z + 1))) <= budget * 1.2 { z += 1 }
            // بقي ذيل صغير من السورة: يدخل مع الدرس بدل ما يصير درس لحاله
            var e = z; while e < r.upperBound, !taken.contains(e + 1), !known(e + 1) { e += 1 }
            if e == r.upperBound, e > z, Double(m.weight((z + 1)...e)) <= budget * 0.35 { z = e }
            return Lesson(from: a, to: z, given: now, due: now)
        }
        return nil
    }

    /// خلّص الدرس: يدخل جدول المراجعة القريبة
    mutating func finish(_ id: UUID, score: Double, now: Date = Date(), cal: Calendar = .current) {
        guard let i = lessons.firstIndex(where: { $0.id == id }) else { return }
        lessons[i].done = lessons[i].done ?? now; lessons[i].score = score; lessons[i].stage = 0
        lessons[i].due = Self.day(now, Self.steps[0], cal)
    }
    /// راجعه: إذا أتقنه يبعد، وإذا تعثّر يرجع خطوة ويجيه بكرة
    mutating func review(_ id: UUID, score: Double, now: Date = Date(), cal: Calendar = .current) {
        guard let i = lessons.firstIndex(where: { $0.id == id }), lessons[i].done != nil else { return }
        lessons[i].score = score
        if score >= 0.95 { lessons[i].stage += 1 } else if score < 0.85 { lessons[i].stage = max(0, lessons[i].stage - 1) }
        let n = score < 0.85 ? 1 : Self.steps[min(lessons[i].stage, Self.steps.count - 1)]
        lessons[i].due = Self.day(now, n, cal)
    }
    static func day(_ d: Date, _ n: Int, _ c: Calendar) -> Date { c.date(byAdding: .day, value: n, to: c.startOfDay(for: d)) ?? d.addingTimeInterval(86400 * Double(n)) }
    /// المراجعة القريبة: دروس حان وقتها وما خلصت خطواتها
    func near(_ now: Date = Date()) -> [Lesson] { learnt.filter { $0.stage < Self.steps.count && $0.due <= now }.sorted { $0.due < $1.due } }

    /// كم درس خلص بيوم معيّن
    func finished(on d: Date, _ c: Calendar = .current) -> [Lesson] { lessons.filter { $0.done.map { c.isDate($0, inSameDayAs: d) } ?? false } }
    /// هل اليوم من أيام الحفظ
    func active(_ d: Date, _ c: Calendar = .current) -> Bool { days.contains(c.component(.weekday, from: d)) }

    /// متى يخلّص اللي باقي بهذا المعدل
    func finish(_ m: QuranMap, words left: Int, from now: Date = Date()) -> Date? {
        guard left > 0, !days.isEmpty else { return nil }
        let lessonsLeft = (Double(left) / (Double(lines) * Self.wordsPerLine)).rounded(.up)
        return now.addingTimeInterval(86400 * (lessonsLeft * 7 / Double(days.count)).rounded(.up))
    }

    /// تسميع غطّى الدرس وبإتقان: كم غطّى من كلماته
    static func covered(_ words: Set<Int>, _ r: ClosedRange<Int>, _ m: QuranMap) -> Double {
        let w = m.words[r.lowerBound]..<m.words[r.upperBound + 1]; guard !w.isEmpty else { return 0 }
        return Double(words.reduce(0) { $0 + (w.contains($1) ? 1 : 0) }) / Double(w.count)
    }
}

/// أرقام أسبوع واحد من الحفظ، للتقرير
struct HifzWeek: Codable, Equatable {
    var start = Date()
    var words = 0, slips = 0, seconds = 0, takes = 0
    var ayahs = 0, lessons = 0, pages = 0     // محفوظ جديد، ودروس، وصفحات مراجعة
    var days: [Int] = Array(repeating: 0, count: 7)   // كلمات كل يوم من الأحد
    var score: Double { words == 0 ? 0 : max(0, 1 - Double(slips) / Double(words)) }
    var active: Int { days.filter { $0 > 0 }.count }

    struct Log { var at: Date, words: Int, slips: Int, seconds: Int, pages: Int }
    /// أسبوع يبدأ الأحد. back: كم أسبوع ورا
    static func make(_ logs: [Log], _ plan: HifzPlan?, back: Int = 0, now: Date = Date(), cal c0: Calendar = .current) -> HifzWeek {
        var c = c0; c.firstWeekday = 1
        let today = c.startOfDay(for: now), sunday = c.date(byAdding: .day, value: -(c.component(.weekday, from: today) - 1) - 7 * back, to: today)!
        let end = c.date(byAdding: .day, value: 7, to: sunday)!
        var w = HifzWeek(start: sunday)
        for l in logs where l.at >= sunday && l.at < end {
            w.words += l.words; w.slips += l.slips; w.seconds += l.seconds; w.takes += 1; w.pages += l.pages
            w.days[c.component(.weekday, from: l.at) - 1] += l.words
        }
        for l in plan?.learnt ?? [] { if let d = l.done, d >= sunday, d < end { w.lessons += 1; w.ayahs += l.range.count; let i = c.component(.weekday, from: d) - 1; if w.days[i] == 0 { w.days[i] = 1 } } }
        return w
    }
}
