import Foundation

/// متى نوقف القارئ عند الغلط، ومتى نقول له «صح» ونكمل معه. منطق صافي بدون واجهة ولا صوت، فينفحص لحاله.
/// المحرك يحكم على كل كلمة مرة وحدة بس، فبعد كل وقفة تبدأ جلسة سمع جديدة، والمحاولة الثانية تنحكم لحالها
struct Halt: Equatable {
    struct Spot: Equatable { var word: Int, hit: Hifz.Hit, times = 1 }
    enum Mark { case open, sure, gone }                      // حكم المحرك: يشك، متأكد، طلع ما فيه شي
    enum Call: Equatable { case none, stop, again, remind, right }
    private(set) var at: Spot?
    private var pos = -1, peak = -1, first = 0, far = 0, back = false, seen = false, settle = 0, nags = 0
    private var trail: [Int] = []                         // آخر أربع مواضع: المؤشر يقفز لحظة مع الكلمة الغلط
    private var open: [String: Int] = [:], told: Set<String> = []
    init() {}

    /// انتقلت القراءة لكلمة p، وأول كلمة انسمعت بهالمقطع from
    mutating func moved(_ p: Int, from: Int) -> Call {
        let was = pos; pos = p; peak = max(peak, p); trail = trail.suffix(3) + [p]; first = was < 0 ? from : min(first, p)
        guard let a = at else { return .none }
        if was < 0 {                                         // أول ما انعرف مكانه بعد الوقفة
            if from <= a.word { back = true; if p >= a.word { seen = true; settle = p + 1 } } else { far = max(far, p) }
        } else if p < was, p <= a.word + 3 { back = true; settle = 0 }
        guard back else {
            guard p >= far + 8 else { return .none }         // ما انتبه وكمّل: نذكّره
            far = p; nags += 1; return nags <= 3 ? .remind : .none      // ثلاث تذكيرات تكفي، والبطاقة تبقى
        }
        if p == a.word { seen = true }
        if p > a.word, was >= 0, p - was >= 3 { settle = p + 2 }   // نط فوقها: ننتظر حكم المحرك
        return p >= max(settle, a.word + (seen && !a.hit.gap ? 2 : 3)) && clear ? release() : .none
    }
    /// حكم المحرك على كلمة
    mutating func mark(_ id: String, _ w: Int, _ hit: Hifz.Hit, _ m: Mark) -> Call {
        guard m == .sure else { open[id] = m == .open ? w : nil; return .none }
        open[id] = nil
        guard told.insert(id).inserted else { return .none }
        let top = max(w, pos)
        if at?.word == w { at?.times += 1; at?.hit = hit; fresh(); far = top; return .again }
        // كلمة قبل ما بدأ، أو ما وصلها، أو راحت من زمان: تتعلّم بدون وقفة
        guard pos >= 0, w >= first, w <= peak + 2, hit.kind == .skipped || trail.contains(where: { $0 - w <= 12 && w <= $0 + 2 }) else { return .none }
        if let a = at, w > a.word { return .none }           // قدّام الكلمة اللي ننتظرها
        at = Spot(word: w, hit: hit); fresh(); far = top; return .stop
    }
    /// سكت بعد ما قرأ الكلمة صح
    mutating func quiet() -> Call { at.map { back && seen && ($0.word...$0.word + 1).contains(pos) && clear } == true ? release() : .none }
    /// «كمّل»: يطلع من الوقفة بدون تصحيح
    mutating func leave() { at = nil }
    /// بدأت جلسة سمع جديدة
    mutating func fresh() { pos = -1; peak = -1; first = 0; far = at?.word ?? 0; back = false; seen = false; settle = 0; nags = 0; trail = []; open = [:]; told = [] }

    private var clear: Bool { !open.values.contains(at?.word ?? -1) }
    private mutating func release() -> Call { at = nil; return .right }
}

/// وين القارئ بالمصحف قبل ما نحدد له المقطع. الصفحة المفتوحة قدامه أولى من موضع يشبهها بسورة ثانية
struct Finder: Equatable {
    let page: Range<Int>                  // كلمات الصفحة المفتوحة
    private var near = 0, away = 0, last = -1
    init(page: Range<Int>) { self.page = page }
    /// المواضع المحتملة: (آخر كلمة، أول كلمة انقرت). يرجع أول كلمة إذا تأكد المكان
    mutating func hear(_ spots: [(word: Int, from: Int)]) -> Int? {
        if let s = spots.first(where: { page.contains($0.word) }) { near += 1; return near >= 2 ? s.from : nil }
        guard let s = spots.first else { return nil }
        if s.word != last { away += 1; last = s.word }
        return away >= 9 ? s.from : nil
    }
}
private extension Hifz.Hit { var gap: Bool { kind == .missed || kind == .skipped } }
