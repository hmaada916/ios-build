// فحص الحسابات بدون شاشات: خطة الحفظ، المزامنة، ختمة العائلة، الزكاة. يتشغّل بـ Tools/check/run.sh
import Foundation

nonisolated(unsafe) var bad = 0, good = 0
func ok(_ c: Bool, _ s: String) { if c { good += 1 } else { bad += 1; print("✗", s) } }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
func date(_ s: String) -> Date { let f = ISO8601DateFormatter(); return f.date(from: s + "T12:00:00Z")! }

// MARK: الخطة على المصحف الحقيقي
let raw = readLine(strippingNewline: true)!, idx = try! JSONSerialization.jsonObject(with: Data(raw.utf8)) as! [String: Any]
let su = idx["surahs"] as! [[String: Any]]
let map = QuranMap(firsts: su.map { $0["f"] as! Int }, counts: su.map { $0["c"] as! Int }, words: (idx["ayahs"] as! [Int]) + [77432], pages: idx["pages"] as! [Int])
ok(map.surah(0) == 1 && map.surah(6235) == 114 && map.surah(map.firsts[66]) == 67, "surah lookup")
ok(map.page(0) == 1 && map.lastPage(6235) == 604, "page lookup")
for lines in [3, 5, 8, 15, 30] {
    for (order, first) in [(HifzPlan.Order.up, 114), (.down, 2), (.up, 67), (.down, 18)] {
        var p = HifzPlan(order: order, first: first, lines: lines, started: date("2027-01-03")); var n = 0, seen = Set<Int>(), over = 0, d = date("2027-01-03")
        while let l = p.next(map, known: { _ in false }, now: d) {
            n += 1; ok(l.from <= l.to && map.surah(l.from) == map.surah(l.to), "one surah"); ok(seen.isDisjoint(with: Set(l.range)), "no repeat"); seen.formUnion(l.range)
            if l.range.count > 1, Double(map.weight(l.range)) > Double(lines) * HifzPlan.wordsPerLine * 1.56 { over += 1 }
            p.lessons.append(l); p.finish(l.id, score: 1, now: d, cal: cal); d = d.addingTimeInterval(86400); if n > (lines < 8 ? 150 : 700) { break }
        }
        ok(over == 0, "budget \(lines) \(order) over \(over)")
        if lines >= 8 { ok(Set(p.route.flatMap { Array(map.ayahs($0)) }) == seen || n > 700, "covers all \(lines) \(order) \(n)") }
        if lines == 5, order == .up, first == 114 { print("خمس أسطر من الناس:", p.lessons.prefix(8).map { "\(map.surah($0.from)):\($0.from - map.firsts[map.surah($0.from) - 1] + 1)-\($0.to - map.firsts[map.surah($0.from) - 1] + 1)" }.joined(separator: " ")) }
    }
}
do {   // محفوظ من قبل ينتخطى، والدرس المفتوح ما ينعاد
    var p = HifzPlan(order: .up, first: 114, lines: 15); let l = p.next(map, known: { map.surah($0) >= 100 }, now: date("2027-01-03"))!
    ok(map.surah(l.from) == 99, "skips known")
    p.lessons = [l]; ok(p.open?.id == l.id && p.learnt.isEmpty, "open")
    let t = date("2027-01-03"); p.finish(l.id, score: 0.97, now: t, cal: cal); ok(p.open == nil && p.near(t).isEmpty && p.near(date("2027-01-04")).count == 1, "due tomorrow")
    var day = date("2027-01-04"), gaps: [Int] = []
    for _ in 0..<5 { p.review(l.id, score: 1, now: day, cal: cal); let n = p.lessons[0].due; if p.near(n).isEmpty { break }; gaps.append(Int((n.timeIntervalSince(cal.startOfDay(for: day)) / 86400).rounded())); day = n.addingTimeInterval(3600) }
    ok(gaps == [2, 4, 7, 14], "gaps \(gaps)"); ok(p.lessons[0].stage == 5 && p.near(date("2030-01-01")).isEmpty, "handover")
    p.lessons[0].stage = 3; p.review(l.id, score: 0.6, now: day, cal: cal); ok(p.lessons[0].stage == 2 && p.near(day.addingTimeInterval(86400)).count == 1, "slip back")
    ok(HifzPlan.covered(Set(map.words[l.from]..<map.words[l.to + 1]), l.range, map) == 1 && HifzPlan.covered([], l.range, map) == 0, "covered")
    let f = p.finish(map, words: 1280, from: date("2027-01-03")); ok(f != nil && Int(f!.timeIntervalSince(date("2027-01-03")) / 86400) == 10, "finish \(String(describing: f))")
}
do {   // أسبوع التقرير يبدأ الأحد
    let now = date("2027-01-06") // الأربعاء
    let logs = [HifzWeek.Log(at: date("2027-01-03"), words: 100, slips: 5, seconds: 60, pages: 1), .init(at: date("2027-01-06"), words: 50, slips: 0, seconds: 30, pages: 0), .init(at: date("2027-01-02"), words: 999, slips: 9, seconds: 9, pages: 9)]
    let w = HifzWeek.make(logs, nil, now: now, cal: cal), o = HifzWeek.make(logs, nil, back: 1, now: now, cal: cal)
    ok(w.words == 150 && w.days == [100, 0, 0, 50, 0, 0, 0] && w.active == 2 && w.pages == 1, "week \(w)"); ok(o.words == 999 && o.days[6] == 999, "last week")
}

// MARK: الزكاة
do {
    var z = Zakat(); ok(!z.ready, "needs price"); z.goldPrice = 400; z.cash = 33999; ok(z.ready && !z.reached && z.nisab == 34000, "below nisab")
    z.cash = 40000; ok(z.reached && z.due == 1000, "2.5% \(z.due)"); z.gold21 = 80; ok(abs(z.pureGold - 70) < 1e-9 && abs(z.due - (40000 + 28000) * 0.025) < 0.01, "21k")
    z.gold21 = 0; z.debts = 10000; ok(z.due == 1000, "debts off"); z.minusDebts = true; ok(z.due == 0, "debts on"); z.minusDebts = false
    z.bySilver = true; ok(!z.ready, "silver price"); z.silverPrice = 5; ok(z.nisab == 2975 && z.reached, "silver nisab")
    let g = 85.0 * 24 / 21; ok(abs(g - 97.142857) < 1e-4, "21k nisab")
}

// MARK: ختمة العائلة
do {
    var a = Family(id: "k1", name: "عائلة الصالحي", start: 1_800_000_000, days: 30, at: 1_800_000_000)
    for (i, n) in ["سعد", "نورة", "أمي", "أبوي"].enumerated() { a.members.append(.init(id: "m\(i)", name: n, stone: i, at: 1_800_000_000 + i)) }
    a.deal(now: 1_800_000_010); ok(a.parts.allSatisfy { $0.who != nil } && a.members.map { a.parts(of: $0.id).count }.sorted() == [7, 7, 8, 8], "deal"); ok(a.parts(of: "m0") == Array(0..<8), "in a row")
    let text = Family.mark + Family.text(a.packed()); print("طول الرمز بدون ضغط:", text.count)
    let back = Family.find("السلام عليكم\n\(text)\nحياكم").flatMap(Family.data).flatMap(Family.unpack)
    ok(back == a, "round trip"); ok(Family.find("NAZM1.abc") == nil && Family.unpack(Data("[1,2]".utf8)) == nil && Family.unpack(Data("{}".utf8)) == nil, "rejects junk")
    var b = back!; b.me = "m1"; a.me = "m0"
    a.mark(0, true, now: 1_800_000_100); b.mark(8, true, now: 1_800_000_200); b.take(1, "m1", now: 1_800_000_300)
    var x = a, y = b; x.merge(b); y.merge(a); ok(x.parts == y.parts && x.done == 2 && x.parts[1].who == "m1" && x.me == "m0" && y.me == "m1", "merge both ways")
    var z = x; z.merge(b); z.merge(a); ok(z == x, "idempotent"); ok(x.ranking.first.map { x.score($0.id) } == 1, "ranking")
    y.again(now: 1_800_009_000); x.merge(y); ok(x.round == 2 && x.done == 0, "new round wins"); x.merge(a); ok(x.round == 2 && x.done == 0, "old round ignored")
    x.remove("m3", now: 1_800_009_100); ok(x.parts(of: "m3").isEmpty && x.members.count == 3, "remove")
}

// MARK: المزامنة
do {
    let u = UUID().uuidString, u2 = UUID().uuidString
    let one: [String: Any] = ["prefs": ["own": [["id": u, "text": "ذكر", "count": 3]], "favorites": ["b", "a"], "fontSize": 30, "loved": [["id": u2, "name": "أمي", "days": ["2027-01-01"]]]],
                              "log": ["2027-01-01": ["done": ["morning"], "tasbih": 33, "prayers": [0, 1], "extra": []]], "quran": ["page": 10, "read": ["2027-01-01": 4], "marks": [["ayah": 5, "stone": "moon"]], "theme": "night"]]
    var A = SyncState(); ok(A.note(SyncState.flat(one), at: 100), "first note"); ok(!A.note(SyncState.flat(one), at: 101), "no change")
    // جهاز ثاني فاضي ياخذ كل شي ويحافظ على إعداداته
    var B = SyncState(); let empty: [String: Any] = ["prefs": ["own": [], "favorites": [], "fontSize": 22, "loved": []], "log": [:], "quran": ["page": 1, "read": [:], "marks": [], "theme": "sukkari"]]
    _ = B.note(SyncState.flat(empty), at: 50); ok(B.merge(A), "merge in"); var two = B.build(over: empty)
    ok(SyncState.flat(two) == SyncState.flat(one), "same after merge"); ok((two["prefs"] as! [String: Any])["fontSize"] as! Int == 22 && (two["quran"] as! [String: Any])["theme"] as! String == "sukkari", "keeps device settings")
    ok(!B.note(SyncState.flat(two), at: 200), "no echo")
    // تغييرات متوازية: تسبيح هنا، وصلاة وحذف هناك
    var q = two["log"] as! [String: Any], d = q["2027-01-01"] as! [String: Any]; d["tasbih"] = 100; d["prayers"] = [0, 1, 2]; q["2027-01-01"] = d; two["log"] = q
    var pr = two["prefs"] as! [String: Any]; pr["own"] = [Any](); var lv = (pr["loved"] as! [[String: Any]]); lv[0]["days"] = ["2027-01-01", "2027-01-02"]; pr["loved"] = lv; two["prefs"] = pr
    _ = B.note(SyncState.flat(two), at: 300)
    var one2 = one; one2["log"] = ["2027-01-01": ["done": ["morning", "evening"], "tasbih": 60, "prayers": [0], "extra": []]]; var p1 = one["prefs"] as! [String: Any]; var l1 = p1["loved"] as! [[String: Any]]; l1[0]["name"] = "الوالدة"; p1["loved"] = l1; one2["prefs"] = p1
    _ = A.note(SyncState.flat(one2), at: 310)
    var A2 = A, B2 = B; _ = A2.merge(B); _ = B2.merge(A); ok(A2 == B2, "converges")
    let r = A2.build(over: one2), l = (r["log"] as! [String: Any])["2027-01-01"] as! [String: Any], rp = r["prefs"] as! [String: Any]
    ok(l["tasbih"] as! Int == 100, "max"); ok(Set(l["done"] as! [String]) == ["morning", "evening"], "both done"); ok(Set(l["prayers"] as! [Int]) == [0, 2], "prayer add and remove"); ok((rp["own"] as! [Any]).isEmpty, "delete wins")
    let love = (rp["loved"] as! [[String: Any]])[0]; ok(love["name"] as! String == "الوالدة" && (love["days"] as! [String]).count == 2, "nested"); ok(rp["favorites"] as! [String] == ["b", "a"], "order kept")
    ok(SyncState(packed: A2.packed) == A2, "pack"); ok(SyncState(packed: Data("x".utf8)) == nil, "junk")
    var P = A2; P.prune(before: 305); ok(P.cells.values.filter { $0.v == nil }.count < A2.cells.values.filter { $0.v == nil }.count, "prune")
    // رجّع عنصر محذوف
    var back = r; var bp = rp; bp["own"] = [["id": u, "text": "ذكر", "count": 3]]; back["prefs"] = bp; ok(A2.note(SyncState.flat(back), at: 320), "re-add"); _ = B2.merge(A2); ok(((B2.build(over: r)["prefs"] as! [String: Any])["own"] as! [Any]).count == 1, "re-add wins")
}
// MARK: الساعة
do {
    var box = WatchOutbox(), inbox = WatchInbox(), phone = WatchDay(day: "d1")
    box.add(.tasbih, "d1", v: 1); box.add(.tasbih, "d1", v: 1); box.add(.prayer, "d1", v: 2); box.add(.tasbih, "d1", v: 5)
    ok(box.waiting.count == 3 && box.now(phone, "d1").tasbih == 7, "الساعة: التسبيح ينجمع")
    let a = box.take(); ok(a.count == 3 && box.take().isEmpty, "الساعة: كل حدث ينرسل مرة")
    box.add(.tasbih, "d1", v: 3); ok(box.waiting.count == 4, "الساعة: بعد الإرسال حدث جديد")
    for e in inbox.new(box.run, a) { e.apply(&phone) }; for e in inbox.new(box.run, a) { e.apply(&phone) }
    ok(phone.tasbih == 7 && phone.prayers == [2], "الجوال: التكرار ما ينحسب")
    ok(box.now(phone, "d1").tasbih == 17, "قبل ما يوصل الرد: لازم نحذف اللي وصل")
    box.arrived(inbox.seen[box.run]!); ok(box.now(phone, "d1").tasbih == 10 && box.waiting.count == 1, "بعد الرد")
    box.add(.unpray, "d1", v: 2); ok(box.now(phone, "d1").prayers.isEmpty, "إلغاء صلاة")
    ok(box.now(phone, "d2") == WatchDay(day: "d2"), "يوم جديد يبدأ من صفر")
    var again = WatchOutbox(); again.add(.done, "d1", id: "morning"); ok(inbox.new(again.run, again.take()).count == 1, "ساعة ثانية لها عدّادها")
}
print(bad == 0 ? "تمام: \(good) فحص" : "فشل \(bad) من \(good + bad)")
