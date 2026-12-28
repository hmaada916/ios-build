import XCTest

/// يلمس التطبيق مثل المستخدم: سحب الخرزة، لف خيط اليوم، وختم ورد كامل
final class TouchTests: XCTestCase {
    private func launch(_ shot: String, _ cat: String = "morning", index: Int? = nil, en: Bool = false, fresh: Bool = false) -> XCUIApplication {
        continueAfterFailure = true
        let a = XCUIApplication()
        a.launchEnvironment = ["MISBAH_SHOT": shot, "MISBAH_CAT": cat, "MISBAH_NOW": "2026-12-27T13:20:00Z", "MISBAH_NAFIS": "1", "MISBAH_FPS": "4"]
        if fresh { a.launchEnvironment["MISBAH_FRESH"] = "1" }          // اللقطات قبله تركت خطة وختمة تجريبية
        if shot == "live" { a.launchEnvironment["MISBAH_NOW"] = nil }   // العدّاد على الشاشة يمشي بالوقت الحقيقي
        if let index { a.launchEnvironment["MISBAH_INDEX"] = "\(index)" }
        a.launchArguments = en ? ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"] : ["-AppleLanguages", "(ar)", "-AppleLocale", "ar_SA"]
        a.launch(); return a
    }
    private func drag(_ e: XCUIElement, _ dx: CGFloat, _ dy: CGFloat) {
        let s = e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        s.press(forDuration: 0.02, thenDragTo: s.withOffset(CGVector(dx: dx, dy: dy)))
    }
    func testTasbihPullAndTap() {
        let a = launch("tasbih"), s = a.buttons["سُبْحَانَ اللَّهِ"]
        XCTAssert(s.waitForExistence(timeout: 20)); XCTAssertEqual(s.value as? String, "21 من 33")
        s.tap(); XCTAssertEqual(s.value as? String, "22 من 33")
        drag(s, 0, 110); let v = Int((s.value as! String).split(separator: " ")[0])!
        XCTAssert(v >= 23 && v <= 24, "\(v)")
        drag(s, 0, -110); XCTAssertEqual(s.value as? String, "\(v) من 33")
    }
    func testDayStrand() {
        let a = launch("today"), s = a.otherElements["صلوات اليوم"]
        XCTAssert(s.waitForExistence(timeout: 20)); XCTAssert((s.value as! String).contains("العصر"), "\(s.value!)")
        drag(s, 150, 0); XCTAssert((s.value as! String).contains("المغرب"), "\(s.value!)")
        // بعد خمس ثواني يرجع لحاله على صلاة الحين
        let back = expectation(for: NSPredicate(format: "value CONTAINS %@", "العصر"), evaluatedWith: s); wait(for: [back], timeout: 20)
        drag(s, -150, 0); XCTAssert((s.value as! String).contains("الظهر"), "\(s.value!)")
        snap("20-today-dhuhr")
        a.swipeUp(); snap("21-today-bottom")
    }
    func testFinishWird() {
        let a = launch("ayah", "h17"), c = a.buttons["العداد"]
        XCTAssert(c.waitForExistence(timeout: 20))
        for _ in 0..<40 where c.exists { c.tap(); if a.staticTexts["تقبّل الله"].waitForExistence(timeout: 0.7) { break } }
        XCTAssert(a.staticTexts["تقبّل الله"].exists)
        a.buttons["تم"].tap(); XCTAssert(a.otherElements["صلوات اليوم"].waitForExistence(timeout: 5))
    }
    private func has(_ a: XCUIApplication, _ t: String) -> XCUIElement { a.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", t)).firstMatch }
    /// المحاكي يكتب على قرص الجهاز نفسه، فتنسحب اللقطات بعد الاختبار
    private func snap(_ n: String) {
        try? FileManager.default.createDirectory(atPath: "/tmp/misbah-ui", withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/misbah-ui/\(n).png"))
    }
    func testSearch() {
        let a = launch("athkar"); let f = a.searchFields.firstMatch
        XCTAssert(f.waitForExistence(timeout: 20)); f.tap(); f.typeText("سفر")
        let r = has(a, "دعاء السفر"); XCTAssert(r.waitForExistence(timeout: 5)); snap("22-search")
        r.tap(); XCTAssert(a.buttons["العداد"].waitForExistence(timeout: 5))
    }
    /// المصحف: يفتح، يقلّب بالسحب، يعلّم آية بالضغط المطوّل، ويطلع الفهرس
    func testMushaf() {
        let a = launch("page", index: 592), v = a.collectionViews.firstMatch
        XCTAssert(v.waitForExistence(timeout: 20)); Thread.sleep(forTimeInterval: 2)
        let one = a.descendants(matching: .any)["ayah-88-1"]; XCTAssert(one.waitForExistence(timeout: 5), "592")
        v.swipeRight(); Thread.sleep(forTimeInterval: 1.5); snap("30-mushaf-593"); let two = a.descendants(matching: .any)["ayah-89-1"].waitForExistence(timeout: 5)
        if !two { NSLog("MISBAH ayahs \(a.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'ayah-'")).allElementsBoundByIndex.map(\.identifier))") }
        XCTAssert(two, "593")
        v.swipeLeft(); XCTAssert(one.waitForExistence(timeout: 5))
        one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.8)   // على الآية نفسها، مهما كان مقاس الشاشة
        XCTAssert(a.buttons["نسخ"].waitForExistence(timeout: 5)); let mk = a.buttons["علامة فيروز"]; XCTAssert(mk.waitForExistence(timeout: 5), "أزرار: \(a.buttons.allElementsBoundByIndex.map(\.label))"); if mk.exists { mk.tap() }; snap("31-mushaf-sheet"); a.buttons["إغلاق"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1); snap("32-mushaf-marked")
        v.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); XCTAssert(a.buttons["الفهرس"].waitForExistence(timeout: 5)); snap("33-mushaf-tools")
        // خيط الأجزاء: يمين = أول المصحف، يسار = آخره
        let j = a.descendants(matching: .any)["خيط الأجزاء"].firstMatch; XCTAssert(j.waitForExistence(timeout: 5))
        for (x, ok) in [(0.92, 1...4), (0.1, 26...30)] {
            j.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: j.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5))); Thread.sleep(forTimeInterval: 1)
            let v = (j.value as? String) ?? "", n = Int(v.replacingOccurrences(of: "الجزء ", with: "").prefix { $0.isNumber }) ?? 0; XCTAssert(ok.contains(n), "خيط الأجزاء \(x): \(v)")
        }
        snap("33-mushaf-strand")
        a.buttons["الفهرس"].tap(); let k = has(a, "الكهف"); XCTAssert(a.staticTexts["الفاتحة"].waitForExistence(timeout: 5)); snap("34-index"); for _ in 0..<5 where !k.exists || !k.isHittable { a.swipeUp() }; XCTAssert(k.exists); k.tap()
        XCTAssert(a.descendants(matching: .any)["ayah-18-1"].waitForExistence(timeout: 5), "الكهف")
    }
    func testFeatures() {
        let a = launch("features"); let n = a.buttons["feature-names"]
        XCTAssert(n.waitForExistence(timeout: 20)); n.tap()
        let g = a.buttons["الرحمن"]; _ = g.waitForExistence(timeout: 3); for _ in 0..<4 where !g.exists || !g.isHittable { a.swipeUp() }
        XCTAssert(g.exists); g.tap(); Thread.sleep(forTimeInterval: 1); snap("40-name")
        a.swipeRight(); Thread.sleep(forTimeInterval: 1); XCTAssert(a.staticTexts["الرحيم"].exists, "الاسم التالي"); snap("41-name-next")
        let b = launch("feature", "umrah"); let c = b.buttons["عدّاد الطواف"]
        for _ in 0..<4 where !c.isHittable { b.swipeUp() }
        c.tap(); Thread.sleep(forTimeInterval: 1); let m = b.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)); for _ in 0..<3 { m.tap(); Thread.sleep(forTimeInterval: 0.4) }
        XCTAssert(has(b, "الشوط 4").waitForExistence(timeout: 3)); snap("42-tawaf")
        let o = launch("feature", "own"); XCTAssert(o.buttons["أضف ذكرًا"].waitForExistence(timeout: 20)); o.buttons["أضف ذكرًا"].tap()
        let t = o.textViews.firstMatch.exists ? o.textViews.firstMatch : o.textFields.firstMatch; XCTAssert(t.waitForExistence(timeout: 5)); t.tap(); t.typeText("اللهم صل على محمد"); o.buttons["حفظ"].tap()
        XCTAssert(o.buttons["ابدأ وردي"].waitForExistence(timeout: 5)); o.buttons["ابدأ وردي"].tap(); XCTAssert(o.buttons["العداد"].waitForExistence(timeout: 5)); snap("43-own")
    }
    /// الودجت الحقيقية من معرض النظام، بكل مقاس. لقطات للمراجعة
    func testWidgets() {
        _ = launch("live"); Thread.sleep(forTimeInterval: 2)
        let s = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 2); snap("70-island")
        s.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)).press(forDuration: 1.4); Thread.sleep(forTimeInterval: 2.5); snap("71-island-open")
        XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 1)
        s.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.68)).press(forDuration: 2)
        snap("72-edit"); let e = s.buttons["Edit"]; if e.waitForExistence(timeout: 4) { e.tap(); let w = s.buttons["Add Widget"]; if w.waitForExistence(timeout: 4) { w.tap() } }
        _ = s.searchFields.firstMatch.waitForExistence(timeout: 8); Thread.sleep(forTimeInterval: 1)
        // حق مكتبة التطبيقات (dewey) موجود دايم ورا الشاشة، نستثنيه بالاستعلام نفسه
        let f = s.searchFields.matching(NSPredicate(format: "identifier != 'dewey-search-field'")).firstMatch
        guard f.waitForExistence(timeout: 6), f.isHittable else { snap("72-gallery-missing"); XCTFail("معرض الودجت ما فتح"); return }
        f.tap(); f.typeText("Nazm"); Thread.sleep(forTimeInterval: 2); snap("72-gallery")
        var add: XCUIElement?
        let c = s.descendants(matching: .any).matching(NSPredicate(format: "(label CONTAINS %@ OR label CONTAINS 'Nazm') AND NOT label CONTAINS 'Search'", "ظْم")).allElementsBoundByIndex.last(where: \.isHittable); c?.tap(); Thread.sleep(forTimeInterval: 3)
        // السحبة السريعة تنطّ صفحة أو ثنتين وتوصل لآخر المعرض. الأبطأ منها ترجع مكانها
        for i in 0..<12 {
            snap(String(format: "73-widget-%02d", i)); if i == 1 { add = s.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch }
            s.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.46)).press(forDuration: 0.01, thenDragTo: s.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.46)), withVelocity: XCUIGestureVelocity(rawValue: 1800), thenHoldForDuration: 0); Thread.sleep(forTimeInterval: 1.3)
        }
        // يضيف آخر واحدة وصلنا لها، ويصوّر الشاشة الرئيسية
        if let add, add.exists { add.tap(); let ok = s.buttons["Allow"]; if ok.waitForExistence(timeout: 4) { ok.tap() }; XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 2); snap("74-home") }
    }
    /// صفحة «شاشة القفل»: كل الأشكال، واختيار شكل يبيّن فوق
    func testLock() {
        let a = launch("feature", "lock"), top = has(a, "معاينة"); XCTAssert(top.waitForExistence(timeout: 20)); Thread.sleep(forTimeInterval: 1); snap("80-lock-0")
        for i in 1..<9 { a.swipeUp(velocity: .slow); Thread.sleep(forTimeInterval: 0.6); snap("80-lock-\(i)") }
        let c = a.buttons["lock-ayah"]; XCTAssert(c.waitForExistence(timeout: 3)); for _ in 0..<3 where !c.isHittable { a.swipeUp() }
        c.tap(); Thread.sleep(forTimeInterval: 1); XCTAssert(top.label.contains("آيات قرآنية"), top.label); snap("81-lock-pick")
    }
    /// شاشة القفل الحقيقية: يفتح التخصيص ومعرض الودجت. للمراجعة بالعين، فما يفشّل البناء لو النظام غيّر شاشاته
    func testLockScreen() {
        _ = launch("today"); let s = XCUIApplication(bundleIdentifier: "com.apple.springboard"), lock = NSSelectorFromString("pressLockButton")
        func see(_ n: String) { snap(n); try? s.debugDescription.write(toFile: "/tmp/misbah-ui/\(n).txt", atomically: true, encoding: .utf8) }
        func at(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate { s.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
        XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 1)
        XCUIDevice.shared.perform(lock); Thread.sleep(forTimeInterval: 2); XCUIDevice.shared.perform(lock); Thread.sleep(forTimeInterval: 2); see("90-lockscreen")
        at(0.5, 0.6).press(forDuration: 1.6); Thread.sleep(forTimeInterval: 2); see("91-customize")
        let z = s.buttons["Customize"].firstMatch; guard z.waitForExistence(timeout: 4) else { return }
        z.tap(); Thread.sleep(forTimeInterval: 2); see("92-choose")
        // iOS 27 يفتح التخصيص مباشرة. قبله يسأل: القفل أو الرئيسية
        if !s.buttons["editing-done"].firstMatch.waitForExistence(timeout: 3) {
            let k = s.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Lock Screen'")).allElementsBoundByIndex.first(where: \.isHittable); (k ?? s).tap(); Thread.sleep(forTimeInterval: 2)
        }
        see("93-edit")
        // أكثر من عنصر بنفس الاسم على iOS 27: ناخذ مكانه ونضغط عليه
        let box = s.buttons.matching(identifier: "grouped-widgets-reticle-view").firstMatch
        let w = box.exists ? box : s.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'add widget'")).firstMatch
        if w.exists { let f = w.frame; at(f.midX / s.frame.width, f.midY / s.frame.height).tap() } else { at(0.5, 0.33).tap() }
        Thread.sleep(forTimeInterval: 3); see("94-widgets")
        let app = { s.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS 'Nazm'", "ظْم")).allElementsBoundByIndex.last(where: \.isHittable) }
        for _ in 0..<8 where app() == nil { at(0.5, 0.9).press(forDuration: 0.05, thenDragTo: at(0.5, 0.55)); Thread.sleep(forTimeInterval: 1) }
        guard let g = app() else { see("95-no-app"); return }
        g.tap(); Thread.sleep(forTimeInterval: 7); see("95-gallery-00")
        func shape(_ n: String, _ wide: Bool) -> XCUIElement? { s.buttons.matching(NSPredicate(format: "label ENDSWITH %@", n)).allElementsBoundByIndex.first { $0.isHittable && ($0.frame.width > 120) == wide } }
        let any = s.buttons.matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS 'Nazm, '", "ظْم, ")).allElementsBoundByIndex.first(where: \.isHittable)
        let y = any.map { $0.frame.midY / max(1, s.frame.height) } ?? 0.72
        // صفحة صفحة: يصوّر كل ودجت بالمعرض، ويضيف ثلاث منها على شاشة القفل فعلًا (بترتيب الصفحات)
        var want = [("Date and next prayer", true), (", Today", false), ("Moon phase", false)]
        func add() { if let n = want.first, let e = shape(n.0, n.1) { e.tap(); want.removeFirst(); Thread.sleep(forTimeInterval: 1.5); snap("96-added-\(3 - want.count)") } }
        func page(_ from: CGFloat, _ to: CGFloat) { at(from, y).press(forDuration: 0.01, thenDragTo: at(to, y), withVelocity: XCUIGestureVelocity(rawValue: 900), thenHoldForDuration: 0); Thread.sleep(forTimeInterval: 0.9) }
        for i in 1..<24 { add(); page(0.75, 0.3); snap(String(format: "95-gallery-%02d", i)) }
        for _ in 0..<12 where !want.isEmpty { add(); page(0.3, 0.75) }
        see("97-end")
        let x = s.buttons.matching(NSPredicate(format: "identifier ==[c] 'close' OR label ==[c] 'close'")).firstMatch; if x.exists { x.tap(); Thread.sleep(forTimeInterval: 1.5) }
        let done = s.buttons["editing-done"].firstMatch; if done.waitForExistence(timeout: 3) { done.tap(); Thread.sleep(forTimeInterval: 2.5) }; see("98-done")
        let pair = s.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'pair'")).firstMatch; if pair.exists { pair.tap(); Thread.sleep(forTimeInterval: 2.5) }
        at(0.5, 0.5).tap(); Thread.sleep(forTimeInterval: 3); see("99-lock")
        XCUIDevice.shared.perform(lock); Thread.sleep(forTimeInterval: 2); XCUIDevice.shared.perform(lock); Thread.sleep(forTimeInterval: 2.5); snap("99-lock-2")
    }
    /// شاشة الإطلاق: نفسها داخل التطبيق، ثم فتح من الأيقونة ولقطات ورا بعض
    func testSplash() {
        let a = launch("splash"); Thread.sleep(forTimeInterval: 5); snap("70-splash"); a.terminate()
        let s = XCUIApplication(bundleIdentifier: "com.apple.springboard"); XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 2)
        guard let i = s.icons.matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS 'Nazm'", "ظْم")).allElementsBoundByIndex.first(where: \.isHittable) else { snap("71-no-icon"); return }
        i.tap(); for n in 0..<8 { snap("71-open-\(n)") }
    }
    /// تنبيهات الأذان: الدعاء يتبدّل بالسحب، والأنواع الثلاثة، ووقت إقامة كل صلاة
    func testAlerts() {
        let a = launch("alerts", "at"), c = a.descendants(matching: .any)["preview"].firstMatch
        XCTAssert(c.waitForExistence(timeout: 20)); XCTAssert(c.label.contains("أذان"), c.label); let one = c.label
        drag(c, 190, 0); Thread.sleep(forTimeInterval: 1); XCTAssertNotEqual(c.label, one, "الدعاء ما تبدّل"); snap("26-alerts")
        a.buttons["الإقامة"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1); XCTAssert(c.label.contains("الإقامة لصلاة"), c.label)
        a.swipeUp(); Thread.sleep(forTimeInterval: 1); snap("26-alerts-iqama")
        let s = a.descendants(matching: .any).matching(identifier: "iqama-3").firstMatch; for _ in 0..<3 where !s.exists || !s.isHittable { a.swipeUp() }
        XCTAssert(has(a, "بعد الأذان بـ 10 دقائق").exists); let plus = s.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'increment' OR identifier CONTAINS[c] 'increment'")).firstMatch
        XCTAssert(plus.exists, s.debugDescription); if plus.exists { plus.tap(); XCTAssert(has(a, "بعد الأذان بـ 11 دقيقة").waitForExistence(timeout: 3)) }
    }
    /// التنبيه الحقيقي: يوصل، ويطلع معه زر «صلّيت»
    func testNotification() {
        let a = launch("alerts", "at"), s = XCUIApplication(bundleIdentifier: "com.apple.springboard"), t = a.buttons["جرّب التنبيه"]
        XCTAssert(t.waitForExistence(timeout: 20)); t.tap(); let ok = s.buttons["Allow"]; if ok.waitForExistence(timeout: 4) { ok.tap() }
        XCTAssert(has(a, "يوصلك بعد 5").waitForExistence(timeout: 5)); XCUIDevice.shared.press(.home)
        let n = s.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "يحين الآن موعد أذان")).firstMatch
        XCTAssert(n.waitForExistence(timeout: 12), "ما وصل"); snap("27-notification"); if n.exists { n.press(forDuration: 1.2); Thread.sleep(forTimeInterval: 1.5); snap("27-notification-open"); XCTAssert(s.buttons["صلّيت"].exists, "زر صلّيت") }
    }
    /// خرزة الصوت: ضغطة مطوّلة وسحب على «اختبر»، ثم اختبار كامل باليد
    func testVoiceGem() {
        let k = launch("coach", index: 562); for t in ["التالي", "التالي", "التالي", "ابدأ"] { let b = k.buttons[t]; XCTAssert(b.waitForExistence(timeout: 20), t); b.tap(); Thread.sleep(forTimeInterval: 0.7) }
        XCTAssert(k.buttons["gem-mic"].waitForExistence(timeout: 5)); snap("60-gem")
        let a = launch("hide", index: 562), g = a.buttons["gem-mic"]; XCTAssert(g.waitForExistence(timeout: 20)); Thread.sleep(forTimeInterval: 1)
        let c = g.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)); c.press(forDuration: 0.6, thenDragTo: c.withOffset(CGVector(dx: -86, dy: -110)))
        Thread.sleep(forTimeInterval: 0.8); XCTAssertEqual(g.label, "اختبر"); snap("61-gem-test"); g.tap()
        XCTAssert(a.staticTexts["كم آية تكمّلها من حفظك؟"].waitForExistence(timeout: 6)); snap("62-test-setup")
        let v = a.switches.firstMatch; for _ in 0..<3 where !v.isHittable { a.swipeUp() }; if v.value as? String == "1" { v.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5)).tap() }
        if v.value as? String == "1" { v.switches.firstMatch.tap() }; XCTAssertEqual(v.value as? String, "0")
        a.buttons["ابدأ"].tap()
        for i in 0..<5 {
            let all = a.buttons["اكشفها كلها"]; XCTAssert(all.waitForExistence(timeout: 6), "سؤال \(i)"); if i == 0 { a.descendants(matching: .any)["answer"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.4); snap("63-test-ask") }
            all.tap(); let y = a.buttons[i == 2 ? "تلخبطت" : "حافظها"]; XCTAssert(y.waitForExistence(timeout: 4)); y.tap()
            let n = a.buttons[i == 4 ? "النتيجة" : "السؤال التالي"]; XCTAssert(n.waitForExistence(timeout: 4)); n.tap(); Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssert(a.staticTexts["4 من 5"].waitForExistence(timeout: 5)); Thread.sleep(forTimeInterval: 1.5); snap("64-test-result")
    }
    /// محفوظي يدخل جدول المراجعة، والبحث بالمعنى يلقى آيات ما فيها الكلمة نفسها
    func testHifzAndMeaning() {
        let a = launch("feature", "hifz"), b = a.buttons["محفوظي"]; XCTAssert(b.waitForExistence(timeout: 20)); b.tap()
        let f = a.searchFields.firstMatch; XCTAssert(f.waitForExistence(timeout: 5)); f.tap(); f.typeText("الملك"); let m = a.buttons["الملك"].firstMatch; XCTAssert(m.waitForExistence(timeout: 5)); if !m.isSelected { m.tap() }; snap("65-known")
        // البحث المفتوح يغطي شريط العنوان، فيتقفل أول
        if !a.buttons["تم"].firstMatch.waitForExistence(timeout: 2) { a.buttons.matching(NSPredicate(format: "label IN %@", ["إلغاء", "إغلاق", "Cancel", "Close", "close"])).allElementsBoundByIndex.last(where: { $0.isHittable })?.tap() }
        a.buttons["تم"].firstMatch.tap(); XCTAssert(has(a, "ابدأ المراجعة").waitForExistence(timeout: 5)); snap("66-hifz")
        let halt = a.switches["وقّفني لين أصححها"].firstMatch; for _ in 0..<5 where !halt.isHittable { a.swipeUp() }; XCTAssert(halt.isHittable); snap("66-halt-settings")
        let q = launch("quran"), s = q.searchFields.firstMatch; XCTAssert(s.waitForExistence(timeout: 20)); s.tap(); s.typeText("بر الوالدين")
        XCTAssert(has(q, "بر الوالدين").waitForExistence(timeout: 25)); XCTAssert(has(q, "الإسراء، الآية 23").waitForExistence(timeout: 25)); snap("67-meaning")
    }
    /// نقص آية وهو يسمّع: يوقف عندها ويطلع له الموضع، و«كمّل» تفكّه
    func testHaltAtMistake() {
        let a = launch("slip", index: 562), go = a.buttons["كمّل"]; XCTAssert(go.waitForExistence(timeout: 150))
        XCTAssert(a.staticTexts["فاتك من هنا"].exists || a.staticTexts["لسى، فاتك من هنا"].exists); XCTAssert(a.buttons["قريتها صح"].isHittable); XCTAssert(a.buttons["اسمعها"].isHittable); snap("68-halt")
        go.tap(); XCTAssert(go.waitForNonExistence(timeout: 5)); snap("69-halt-off")
    }
    func testPrayerAndSettings() {
        let a = launch("prayer"), b = a.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "صلّيت", "العصر")).firstMatch
        XCTAssert(b.waitForExistence(timeout: 20)); b.tap(); XCTAssert(b.isSelected); a.swipeUp(); snap("24-prayer-bottom")
        a.swipeDown(); b.tap()
        let c = launch("settings"); XCTAssert(c.buttons["تم"].waitForExistence(timeout: 20)); c.swipeUp(); c.swipeUp(); snap("25-settings-bottom")
    }
    /// رفيق الحفظ من الصفر: يختار ويبدأ، ويطلع له درس اليوم، ويفتح المصحف عليه
    func testPlan() {
        let a = launch("feature", "plan", fresh: true), go = a.buttons["ابدأ الخطة"]; XCTAssert(go.waitForExistence(timeout: 20)); snap("40-plan-new")
        a.buttons["ابدأ الخطة"].tap(); let b = a.buttons["ابدأ الدرس"]; XCTAssert(b.waitForExistence(timeout: 5)); Thread.sleep(forTimeInterval: 1); snap("41-plan")
        b.tap(); XCTAssert(has(a, "اقرأه ناظر").waitForExistence(timeout: 8)); Thread.sleep(forTimeInterval: 1.5); snap("42-lesson")
    }
    /// ختمة العائلة من الصفر، والزكاة بأرقام، والبحث بالمعنى في الأحاديث
    func testNewFeatures() {
        var a = launch("feature", "family", fresh: true); let s = a.buttons["ابدأ ختمة"]; XCTAssert(s.waitForExistence(timeout: 20)); snap("43-family-new"); s.tap(); Thread.sleep(forTimeInterval: 1.5); snap("44-family-make")
        a.terminate(); a = launch("feature", "zakat"); XCTAssert(has(a, "اكتب سعر الجرام أول").waitForExistence(timeout: 20)); let f = a.textFields.allElementsBoundByIndex; XCTAssert(f.count >= 2, "\(f.count)")
        if f.count >= 2 { f[0].tap(); f[0].typeText("450"); Thread.sleep(forTimeInterval: 0.5); snap("45-zakat") }
        a.terminate(); a = launch("feature", "hadith"); let q = a.searchFields.firstMatch; XCTAssert(q.waitForExistence(timeout: 20)); q.tap(); q.typeText("بر الوالدين"); Thread.sleep(forTimeInterval: 3); snap("46-hadith")
    }
    /// الواجهة الإنجليزية: كل التبويبات، وما يبقى فيها زر عربي
    func testEnglish() {
        let a = launch("today", en: true); for (i, t) in ["Today", "Adhkar", "Tasbih", "Quran", "Prayer"].enumerated() {
            let b = a.buttons[t].firstMatch; XCTAssert(b.waitForExistence(timeout: 20), t); if b.isHittable { b.tap() }; Thread.sleep(forTimeInterval: 1.5); snap("5\(i)-en-\(t)")
            let left = a.buttons.allElementsBoundByIndex.map(\.label).filter { $0.range(of: "[\u{0621}-\u{064A}]", options: .regularExpression) != nil }; if !left.isEmpty { print("MISBAH arabic \(t): \(left.prefix(12))") }
        }
    }
}
