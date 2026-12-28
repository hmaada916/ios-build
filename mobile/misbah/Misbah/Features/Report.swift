import SwiftUI

/// تقرير التسميع: صورة للمشاركة السريعة، وملف PDF مفصّل للشيخ، ونص للواتساب
enum Report {
    enum Kind: Equatable { case week(HifzWeek, HifzWeek), take(Recital) }
    static func percent(_ s: Double) -> String { "\(Int((s * 100).rounded(.down)))%" }
    static func time(_ s: Int) -> String { s < 60 ? tr("أقل من دقيقة") : Fmt.minutes(s / 60) }
    static func range(_ w: HifzWeek) -> String { "\(Fmt.dayMonth(w.start)) – \(Fmt.dayMonth(w.start.addingTimeInterval(6 * 86400 + 43200)))" }
    static func passage(_ r: Recital) -> String {
        let m = Mushaf.shared, w = r.words.sorted(); guard let a = w.first.map(m.ayah), let z = w.last.map(m.ayah) else { return "" }
        let p = m.place(a), q = m.place(z)
        return p.surah == q.surah ? (p.ayah == q.ayah ? "\(m.title(p.surah)) \(p.ayah)" : "\(m.title(p.surah)) \(Fmt.range(p.ayah, q.ayah))") : "\(m.title(p.surah)) \(p.ayah) – \(m.title(q.surah)) \(q.ayah)"
    }
    /// أكثر الكلمات تكرارًا بالغلط
    @MainActor static func worst(_ n: Int) -> [Hifz.Slip] { Array(Hifz.shared.data.slips.filter { $0.hit.kind != .tajweed }.sorted { ($0.count, $0.at) > ($1.count, $1.at) }.prefix(n)) }
    static func word(_ w: Int) -> String { let m = Mushaf.shared, a = m.ayah(ofWord: w), p = m.place(a); return "«\(m.plain[w])» \(m.title(p.surah)) \(p.ayah)" }
    /// دروس الأسبوع، والمتصل منها ينضم
    @MainActor static func fresh(_ w: HifzWeek) -> [String] {
        let end = w.start.addingTimeInterval(7 * 86400), l = (PlanStore.shared.plan?.learnt ?? []).filter { $0.done! >= w.start && $0.done! < end }.sorted { $0.from < $1.from }
        var out: [Lesson] = []; let m = Mushaf.shared
        for x in l { if let z = out.last, z.range.upperBound + 1 == x.from, m.place(z.from).surah == m.place(x.from).surah { out[out.count - 1].to = x.to } else { out.append(x) } }
        return out.map(PlanStore.title)
    }

    @MainActor static func text(_ k: Kind, _ name: String) -> String {
        var l: [String] = []; let who = name.isEmpty ? "" : " · \(name)"
        switch k {
        case .week(let w, _):
            l.append(tr("تقرير الحفظ الأسبوعي") + who); l.append(range(w)); l.append("")
            let f = fresh(w); if !f.isEmpty { l.append(tr("حفظ جديد: \(f.joined(separator: "، "))")) }
            l.append(tr("سمّعت \(Fmt.words(w.words)) بإتقان \(percent(w.score))"))
            if w.pages > 0 { l.append(tr("راجعت \(Fmt.pages(w.pages))")) }
            l.append(tr("\(w.active) من 7 أيام، \(time(w.seconds))"))
            let s = worst(3); if !s.isEmpty { l.append(tr("تحتاج تثبيت: \(s.map { word($0.word) }.joined(separator: "، "))")) }
        case .take(let r):
            l.append(tr("تسميع \(passage(r))") + who); l.append(tr("الإتقان \(percent(r.score))، \(Fmt.words(r.words.count))، \(time(r.seconds))"))
            let s = r.slips.filter { $0.value.kind != .tajweed }.keys.sorted()
            l.append(s.isEmpty ? tr("بدون أخطاء، ما شاء الله") : tr("تحتاج مراجعة: \(s.prefix(6).map(word).joined(separator: "، "))"))
        }
        l.append(""); l.append(tr("من تطبيق نَظْم")); return l.joined(separator: "\n")
    }
    @MainActor static func image(_ k: Kind, _ name: String) -> UIImage? { let r = ImageRenderer(content: ReportCard(kind: k, name: name)); r.scale = 3; return r.uiImage }

    /// للشيخ: كل جلسة بسطر، وكل كلمة تحتاج تثبيت مع موضعها
    @MainActor static func pdf(_ w: HifzWeek, _ name: String) -> URL? {
        let t = Paper.theme, m = Mushaf.shared, end = w.start.addingTimeInterval(7 * 86400)
        let takes = Hifz.shared.data.takes.filter { $0.at >= w.start && $0.at < end }.sorted { $0.at < $1.at }, slips = worst(24), en = Lang.en, side: NSTextAlignment = en ? .left : .right
        return Paper.save(tr("تقرير الحفظ") + " " + Fmt.dayMonth(w.start)) { c in
            func page() { Paper.frame(c, tr("تقرير الحفظ"), [name, range(w)].filter { !$0.isEmpty }.joined(separator: " · ")) }
            /// عمود من جهة البداية: يمين بالعربي، يسار بالإنجليزي
            func col(_ x: CGFloat, _ wd: CGFloat, _ y: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: en ? 48 + x : 547 - x - wd, y: y, width: wd, height: h) }
            page(); var y: CGFloat = 134
            let stats = [(Lang.en ? "Words" : "كلمات", "\(w.words)"), (tr("إتقان"), percent(w.score)), (tr("حفظ جديد"), Fmt.ayat(w.ayahs)), (tr("مراجعة"), Fmt.pages(w.pages)), (tr("أيام"), "\(w.active)/7")]
            for (i, s) in stats.enumerated() {
                let r = col(CGFloat(i) * 100.5, 96, y, 54); t.plate.setFill(); UIBezierPath(roundedRect: r, cornerRadius: 10).fill()
                Paper.text(s.1, .systemFont(ofSize: 15, weight: .bold), t.ink, CGRect(x: r.minX + 2, y: r.minY + 9, width: r.width - 4, height: 20)); Paper.text(s.0, .systemFont(ofSize: 10), t.mut, CGRect(x: r.minX, y: r.minY + 32, width: r.width, height: 14))
            }
            y += 76
            func title(_ s: String) { if y > 730 { page(); y = 134 }; Paper.text(s, .systemFont(ofSize: 14, weight: .bold), t.line, col(0, 499, y, 20), side); y += 26 }
            func line(_ cells: [(String, CGFloat, CGFloat)], bold: Bool = false, shade: Bool) {
                if y > 772 { page(); y = 134 }
                if shade { t.plate.withAlphaComponent(0.5).setFill(); UIBezierPath(roundedRect: CGRect(x: 42, y: y - 4, width: 511, height: 21), cornerRadius: 5).fill() }
                for (s, x, wd) in cells { Paper.text(s, .systemFont(ofSize: 11, weight: bold ? .semibold : .regular), bold ? t.mut : t.ink, col(x, wd, y, 16), side) }; y += 21
            }
            let f = fresh(w); if !f.isEmpty { title(tr("الحفظ الجديد")); for (i, s) in f.enumerated() { line([(s, 6, 480)], shade: i % 2 == 0) }; y += 10 }
            title(tr("جلسات التسميع"))
            if takes.isEmpty { line([(tr("ما فيه تسميع هذا الأسبوع"), 6, 480)], shade: false) } else { line([(tr("اليوم"), 6, 130), (tr("الموضع"), 140, 170), (Lang.en ? "Words" : "كلمات", 315, 60), (tr("أخطاء"), 380, 55), (tr("إتقان"), 440, 55)], bold: true, shade: false) }
            for (i, k) in takes.enumerated() {
                let a = m.place(k.from), z = m.place(k.to), at = a.surah == z.surah ? "\(m.title(a.surah)) \(Fmt.range(a.ayah, z.ayah))" : "\(m.title(a.surah)) \(a.ayah) – \(m.title(z.surah)) \(z.ayah)"
                line([("\(Fmt.weekday(k.at, .current)) \(Fmt.dayMonth(k.at))", 6, 130), (at, 140, 172), ("\(k.words)", 315, 60), ("\(k.slips)", 380, 55), (percent(k.words == 0 ? 0 : max(0, 1 - Double(k.slips) / Double(k.words))), 440, 55)], shade: i % 2 == 0)
            }
            if !slips.isEmpty {
                y += 12; title(tr("كلمات تحتاج تثبيت"))
                for (i, s) in slips.enumerated() {
                    let a = m.ayah(ofWord: s.word), r = m.words(ofAyah: a), lo = max(r.lowerBound, s.word - 2), hi = min(r.upperBound, s.word + 3), p = m.place(a)
                    if y > 762 { page(); y = 134 }
                    if i % 2 == 0 { t.plate.withAlphaComponent(0.5).setFill(); UIBezierPath(roundedRect: CGRect(x: 42, y: y - 4, width: 511, height: 34), cornerRadius: 6).fill() }
                    let q = NSMutableAttributedString(string: m.words[lo..<hi].joined(separator: " "), attributes: [.font: Paper.font(QuranFonts.hafs, 16), .foregroundColor: t.mut, .paragraphStyle: Paper.style(0, side)])
                    let from = m.words[lo..<s.word].joined(separator: " ").utf16.count + (s.word > lo ? 1 : 0); q.addAttribute(.foregroundColor, value: UIColor(red: 0.72, green: 0.16, blue: 0.12, alpha: 1), range: NSRange(location: from, length: m.words[s.word].utf16.count))
                    q.draw(in: col(6, 250, y - 2, 32))
                    Paper.text("\(m.title(p.surah)) \(p.ayah)", .systemFont(ofSize: 11), t.ink, col(262, 120, y + 5, 16), side); Paper.text(s.hit.kind.name + (s.count > 1 ? " · \(Fmt.times(s.count))" : ""), .systemFont(ofSize: 10.5), t.mut, col(384, 112, y + 5, 16), side); y += 36
                }
            }
        }
    }
}

/// بطاقة التقرير بصورة وحدة
struct ReportCard: View {
    let kind: Report.Kind, name: String
    private var score: Double { switch kind { case .week(let w, _): return w.score; case .take(let r): return r.score } }
    var body: some View {
        let lit = ScoreRing.beads(score)
        VStack(spacing: 16) {
            ZStack {
                Capsule().fill(Stone.turquoise.tint.opacity(0.4)).frame(width: 420, height: 1.2)
                HStack(spacing: -4) { ForEach(0..<5, id: \.self) { i in GemIcon(stone: Stone.allCases[i], lit: i < lit, size: i == 2 ? 86 : 60).frame(width: i == 2 ? 78 : 64, height: 88) } }
            }
            .frame(height: 88)
            VStack(spacing: 3) {
                Text(title).font(.system(size: 21, weight: .bold)).multilineTextAlignment(.center)
                Text(verbatim: sub).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.6))
            }
            switch kind {
            case .week(let w, _): week(w)
            case .take(let r): take(r)
            }
            NameMark(size: 17, tint: Stone.turquoise.tint, ink: .white.opacity(0.72)).padding(.top, 2)
        }
        .padding(.horizontal, 24).padding(.vertical, 26).frame(width: 360).foregroundStyle(.white)
        .background { ZStack { Color.ink; RadialGradient(colors: [Stone.turquoise.night, Stone.turquoise.night.opacity(0.4), .clear], center: UnitPoint(x: 0.5, y: 0.1), startRadius: 0, endRadius: 460) } }
        .spoken().environment(\.colorScheme, .dark)
    }
    private var title: String { switch kind { case .week: return name.isEmpty ? tr("أسبوعي مع القرآن") : tr("أسبوع \(name) مع القرآن"); case .take(let r): return Report.passage(r) } }
    private var sub: String { switch kind { case .week(let w, _): return Report.range(w); case .take: return [name, Fmt.dayMonth(Date())].filter { !$0.isEmpty }.joined(separator: " · ") } }
    @ViewBuilder private func week(_ w: HifzWeek) -> some View {
        HStack(spacing: 8) { stat("\(w.words)", tr("كلمة")); stat(Report.percent(w.score), tr("إتقان")); stat("\(w.ayahs)", tr("آية جديدة")); stat("\(w.pages)", tr("صفحة مراجعة")) }
        WeekBeads(days: w.days, size: 32).padding(.vertical, 12).padding(.horizontal, 4).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        let f = Report.fresh(w); if !f.isEmpty { lines(tr("حفظ جديد"), f.prefix(3).joined(separator: "، ")) }
        let s = Report.worst(3); if !s.isEmpty { lines(tr("تحتاج تثبيت"), s.map { Report.word($0.word) }.joined(separator: "، ")) }
    }
    @ViewBuilder private func take(_ r: Recital) -> some View {
        HStack(spacing: 8) { stat("\(r.words.count)", tr("كلمة")); stat(Report.percent(r.score), tr("إتقان")); stat("\(r.bad)", tr("أخطاء")) }
        let s = r.slips.filter { $0.value.kind != .tajweed }.keys.sorted()
        lines(s.isEmpty ? tr("بدون أخطاء") : tr("تحتاج مراجعة"), s.isEmpty ? tr("ما شاء الله تبارك الله") : s.prefix(5).map(Report.word).joined(separator: "، "))
    }
    private func stat(_ v: String, _ t: String) -> some View { VStack(spacing: 2) { Text(verbatim: v).font(.system(size: 21, weight: .semibold, design: .rounded)).monospacedDigit(); Text(verbatim: t).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.6)) }.lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity).padding(.vertical, 10).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous)) }
    private func lines(_ t: String, _ s: String) -> some View { VStack(alignment: .leading, spacing: 3) { Text(verbatim: t).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Stone.turquoise.tint); Text(verbatim: s).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, alignment: .leading) }
}

/// زر المشاركة: لمن ترسله؟ صورة، ملف، أو نص
struct ShareReport: View {
    let kind: Report.Kind
    @EnvironmentObject private var model: AppModel
    @State private var out: Out?
    @State private var ask = false
    private struct Out: Identifiable { let id = UUID(); let item: Any }
    private var name: String { model.prefs.name.trimmingCharacters(in: .whitespaces) }
    var body: some View {
        VStack(spacing: 12) {
            TextField(tr("اسمك (يطلع بالتقرير)"), text: $model.prefs.name).textFieldStyle(.plain).padding(.horizontal, 16).padding(.vertical, 12).background(.white.opacity(0.07), in: Capsule()).submitLabel(.done)
            Menu {
                Button { if let i = Report.image(kind, name) { out = Out(item: i) } } label: { Label(tr("صورة لصديق"), systemImage: "photo") }
                if case .week(let w, _) = kind { Button { if let u = Report.pdf(w, name) { out = Out(item: u) } } label: { Label(tr("ملف مفصّل للشيخ (PDF)"), systemImage: "doc.richtext") } }
                Button { out = Out(item: Report.text(kind, name)) } label: { Label(tr("رسالة نصية"), systemImage: "text.bubble") }
            } label: { Label(tr("شارك التقرير"), systemImage: "square.and.arrow.up").font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity) }.mainButton()
        }
        .sheet(item: $out) { ShareItem($0.item).presentationDetents([.medium, .large]) }
    }
}

/// التقرير الأسبوعي: هذا الأسبوع واللي قبله، وتتنقل بينهم بالسحب
struct WeekReport: View {
    @ObservedObject private var hifz = Hifz.shared
    @ObservedObject private var store = PlanStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var back = 0
    var body: some View {
        let w = store.week(back), o = store.week(back + 1), slips = Report.worst(4), fresh = Report.fresh(w)
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    Button { move(1) } label: { Image(systemName: "chevron.backward") }.quietButton().disabled(back >= 12).accessibilityLabel(tr("الأسبوع السابق"))
                    Spacer(); VStack(spacing: 2) { Text(back == 0 ? tr("هذا الأسبوع") : (back == 1 ? tr("الأسبوع الماضي") : tr("قبل \(back) أسابيع"))).font(.title3.bold()); Text(Report.range(w)).font(.footnote).foregroundStyle(.secondary) }; Spacer()
                    Button { move(-1) } label: { Image(systemName: "chevron.forward") }.quietButton().disabled(back == 0).accessibilityLabel(tr("الأسبوع التالي"))
                }
                ScoreRing(score: w.score).id(back).frame(height: 180).padding(.vertical, -12)
                HStack(spacing: 10) { stat("\(w.words)", tr("كلمة"), w.words - o.words); stat(Report.percent(w.score), tr("إتقان"), Int((w.score - (o.words == 0 ? w.score : o.score)) * 100)) }.fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) { stat("\(w.ayahs)", tr("آية جديدة"), w.ayahs - o.ayahs); stat("\(w.pages)", tr("صفحة مراجعة"), w.pages - o.pages); stat("\(w.seconds / 60)", tr("دقيقة"), (w.seconds - o.seconds) / 60) }.fixedSize(horizontal: false, vertical: true)
                WeekBeads(days: w.days, size: 42).padding(16).panel()
                if !fresh.isEmpty { list(tr("حفظ جديد")) { ForEach(fresh, id: \.self) { t in HStack(spacing: 12) { GemIcon(stone: .turquoise, lit: true, size: 34).frame(width: 26, height: 26); Text(t).font(.body.weight(.medium)) } } } }
                if !slips.isEmpty { list(tr("كلمات تحتاج تثبيت")) { ForEach(slips) { SlipRow(word: $0.word, hit: $0.hit, count: $0.count) } } }
                if w.takes == 0 && w.lessons == 0 { Text(tr("ما فيه تسميع بهذا الأسبوع. ابدأ درس اليوم وينكتب لك هنا.")).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                ShareReport(kind: .week(w, o))
            }
            .padding(20)
        }
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: 40).onEnded { v in if abs(v.translation.width) > abs(v.translation.height) * 2 { move(v.translation.width * Lang.flow > 0 ? -1 : 1) } })
        .background(Backdrop(stone: .turquoise, center: .top))
        .navigationTitle(tr("تقرير الحفظ")).navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("تم")) { dismiss() } } }
    }
    private func move(_ d: Int) { let n = max(0, min(12, back + d)); guard n != back else { return }; withAnimation(.easeInOut(duration: 0.2)) { back = n }; UISelectionFeedbackGenerator().selectionChanged() }
    private func stat(_ v: String, _ t: String, _ d: Int) -> some View {
        VStack(spacing: 3) {
            Text(verbatim: v).font(.system(size: 28, weight: .semibold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6); Text(t).font(.footnote).foregroundStyle(.secondary)
            if d != 0 { HStack(spacing: 2) { Image(systemName: d > 0 ? "arrow.up" : "arrow.down"); Text(verbatim: "\(abs(d))") }.font(.caption2.weight(.semibold)).foregroundStyle(d > 0 ? AnyShapeStyle(Stone.turquoise.tint) : AnyShapeStyle(.secondary)).accessibilityLabel(Text(d > 0 ? tr("زيادة \(d) عن الأسبوع اللي قبله") : tr("نقص \(-d) عن الأسبوع اللي قبله"))) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, 14).panel(20).accessibilityElement(children: .combine)
    }
    private func list<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View { VStack(alignment: .leading, spacing: 14) { Text(t).font(.headline); c() }.padding(18).frame(maxWidth: .infinity, alignment: .leading).panel() }
}
