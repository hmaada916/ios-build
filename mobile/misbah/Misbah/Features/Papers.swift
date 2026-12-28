import SwiftUI

/// ملفات PDF: إمساكية الشهر وكتيّب الأذكار. ورق فاتح للطباعة، بنفس زخرفة المصحف
enum Paper {
    static let a4 = CGRect(x: 0, y: 0, width: 595, height: 842)
    static let theme = MushafTheme.by("sukkari")
    static func style(_ line: CGFloat, _ align: NSTextAlignment = .center) -> NSMutableParagraphStyle { let p = NSMutableParagraphStyle(); p.alignment = align; p.baseWritingDirection = .rightToLeft; p.lineSpacing = line; return p }
    static func text(_ s: String, _ f: UIFont, _ c: UIColor, _ r: CGRect, _ align: NSTextAlignment = .center, line: CGFloat = 0) { (s as NSString).draw(with: r, options: [.usesLineFragmentOrigin], attributes: [.font: f, .foregroundColor: c, .paragraphStyle: style(line, align)], context: nil) }
    static func font(_ n: String, _ s: CGFloat) -> UIFont { UIFont(name: n, size: s) ?? .systemFont(ofSize: s) }
    static func frame(_ c: UIGraphicsPDFRendererContext, _ title: String, _ sub: String) {
        c.beginPage(); theme.bg.setFill(); c.fill(a4)
        Ornaments.shared.draw("band", in: CGRect(x: 40, y: 36, width: 515, height: 57), theme, c.cgContext)
        text(title, font(Font.markName, 23), theme.ink, CGRect(x: 170, y: 45, width: 255, height: 40))
        if !sub.isEmpty { text(sub, .systemFont(ofSize: 11, weight: .medium), theme.mut, CGRect(x: 40, y: 102, width: 515, height: 18)) }
        NameMark.draw(c.cgContext, at: CGPoint(x: a4.midX, y: 816), size: 15, ink: theme.mut, dot: theme.mut)
    }
    static func save(_ name: String, _ f: (UIGraphicsPDFRendererContext) -> Void) -> URL? {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(name + ".pdf")
        do { try UIGraphicsPDFRenderer(bounds: a4).writePDF(to: u, withActions: f); return u } catch { return nil }
    }
}
struct Doc: Identifiable { let url: URL; var id: URL { url } }

struct TimesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var shift = 0
    @State private var doc: Doc?
    private var tz: TimeZone { model.prefs.place.timeZone }
    private struct Row: Identifiable { let id: Int, date: Date, t: DayTimes, today: Bool }
    private var month: (HijriMonth, [Row]) {
        let m = HijriMonth(model.now, shift: shift, tz: tz)
        var h = Calendar(identifier: .islamicUmmAlQura); h.timeZone = tz
        let noon = h.startOfDay(for: model.now).addingTimeInterval(43200 + 86400 * Double(model.prefs.hijriShift))
        let first = h.date(byAdding: .month, value: shift, to: h.date(from: h.dateComponents([.year, .month], from: noon))!)!.addingTimeInterval(43200 - 86400 * Double(model.prefs.hijriShift))
        return (m, m.days.compactMap { d in let x = first.addingTimeInterval(86400 * Double(d.n - 1)); return DayTimes(x, place: model.prefs.place, method: model.prefs.method, hanafi: model.prefs.hanafi).map { Row(id: d.n, date: x, t: $0, today: d.today) } })
    }
    var body: some View {
        let (m, rows) = month
        ScrollView {
            VStack(spacing: 14) {
                HStack {
                    Button { shift -= 1 } label: { Image(systemName: "chevron.backward") }.quietButton().accessibilityLabel(tr("الشهر السابق"))
                    Spacer(); VStack(spacing: 2) { Text(m.name).font(.title3.bold()); Text("\(model.prefs.place.title) · \(m.greg)").font(.footnote).foregroundStyle(.secondary) }; Spacer()
                    Button { shift += 1 } label: { Image(systemName: "chevron.forward") }.quietButton().accessibilityLabel(tr("الشهر التالي"))
                }
                Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                    GridRow { Text(""); ForEach(Salah.allCases) { s in VStack(spacing: 3) { GemIcon(stone: s.stone, lit: true, size: 30).frame(height: 24); Text(s.name).font(.caption.weight(.semibold)) }.frame(maxWidth: .infinity) } }.padding(.bottom, 8)
                    ForEach(rows) { r in
                        GridRow {
                            VStack(spacing: 0) { Text("\(r.id)").font(.system(.body, design: .rounded).weight(.bold)); Text(Fmt.weekday(r.date, tz)).font(.system(size: 9.5)).foregroundStyle(.secondary) }.frame(width: 52)
                            ForEach(Salah.allCases) { s in Text(Fmt.time(r.t[s], tz)).font(.system(.subheadline, design: .rounded).weight(.medium)).monospacedDigit().frame(maxWidth: .infinity) }
                        }
                        .padding(.vertical, 7).background(r.today ? model.stone.tint.opacity(0.2) : (r.id % 2 == 0 ? .white.opacity(0.04) : .clear), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(12).panel(26)
                Button { export(m, rows) } label: { Label(tr("ملف PDF للطباعة"), systemImage: "square.and.arrow.up").font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity) }.mainButton()
            }
            .padding(20)
        }
        .background(Backdrop(stone: .turquoise, center: .top))
        .sheet(item: $doc) { ShareItem($0.url).presentationDetents([.medium, .large]) }
    }
    private func export(_ m: HijriMonth, _ rows: [Row]) {
        let u = Paper.save(tr("إمساكية \(m.short)")) { c in
            Paper.frame(c, m.name, "\(model.prefs.place.title) · \(m.greg) · \(model.prefs.method.resolved(model.prefs.place.country).name)")
            let x = { (i: Int) -> CGFloat in 505 - CGFloat(i) * 66 }, h = 650 / CGFloat(rows.count + 1)
            let head = [tr("اليوم"), tr("الفجر"), tr("الشروق"), tr("الظهر"), tr("العصر"), tr("المغرب"), tr("العشاء")]
            for (i, t) in head.enumerated() { Paper.text(t, .systemFont(ofSize: 12, weight: .bold), Paper.theme.line, CGRect(x: x(i) - 20, y: 132, width: 66, height: 18)) }
            for (k, r) in rows.enumerated() {
                let y = 132 + h * CGFloat(k + 1)
                if k % 2 == 0 { Paper.theme.plate.setFill(); UIBezierPath(roundedRect: CGRect(x: 40, y: y - 3, width: 515, height: h), cornerRadius: 5).fill() }
                let v = ["\(r.id) \(Fmt.weekday(r.date, tz))"] + [r.t[.fajr], r.t.sunrise, r.t[.dhuhr], r.t[.asr], r.t[.maghrib], r.t[.isha]].map { Fmt.time($0, tz) }
                for (i, s) in v.enumerated() { Paper.text(s, .systemFont(ofSize: i == 0 ? 10.5 : 11.5, weight: i == 0 ? .semibold : .regular), Paper.theme.ink, CGRect(x: x(i) - (i == 0 ? 28 : 20), y: y + h / 2 - 11, width: i == 0 ? 82 : 66, height: 16)) }
            }
        }
        doc = u.map(Doc.init)
    }
}

struct BookletView: View {
    @EnvironmentObject private var model: AppModel
    @State private var on: Set<String> = ["morning", "evening"]
    @State private var doc: Doc?
    private var list: [DhikrCategory] {
        let l = Library.shared, base = ["morning", "evening", "h25", "h28", "h1", "x-ruqq", "x-ruqs", "x-prophet", "x-quran"] + model.prefs.favorites
        var seen = Set<String>(); var r = base.filter { seen.insert($0).inserted }.compactMap { l.category($0) }
        if !model.prefs.own.isEmpty { r.insert(OwnView.category(model.prefs.own), at: 0) }
        return r
    }
    var body: some View {
        List {
            Section { ForEach(list) { c in
                Button { if on.contains(c.id) { on.remove(c.id) } else { on.insert(c.id) } } label: {
                    HStack(spacing: 14) { GemIcon(stone: .agate, lit: on.contains(c.id), size: on.contains(c.id) ? 40 : 28).frame(width: 32, height: 32); Text(c.n).foregroundStyle(.white); Spacer(); Text(Fmt.athkar(c.i.count)).font(.footnote).foregroundStyle(.secondary) }
                }
                .accessibilityAddTraits(on.contains(c.id) ? .isSelected : [])
            } } header: { Text(tr("وش تبي بالكتيّب؟")) }.row()
        }
        .scrollContentBackground(.hidden).background(Backdrop(stone: .agate, center: .top))
        .safeAreaInset(edge: .bottom) { Button { export() } label: { Label(tr("اطلع ملف PDF"), systemImage: "doc.richtext").font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity) }.mainButton().disabled(on.isEmpty).padding(.horizontal, 24).padding(.vertical, 10) }
        .sheet(item: $doc) { ShareItem($0.url).presentationDetents([.medium, .large]) }
    }
    private func export() {
        let cats = list.filter { on.contains($0.id) }, l = Library.shared, t = Paper.theme
        doc = Paper.save(tr("أذكاري")) { c in
            for cat in cats {
                Paper.frame(c, cat.n, ""); var y: CGFloat = 116
                for d in cat.i {
                    let quran = d.t == nil, s = d.t ?? (d.q ?? []).compactMap { l.quranPart($0) }.map { p in (p.basmala ? Library.basmala + "\n" : "") + p.verses.map { "\($0.1) ﴿\(Mushaf.arabic($0.0))﴾" }.joined(separator: " ") }.joined(separator: "\n")
                    let f = Paper.font(quran ? QuranFonts.hafs : "Amiri-Regular", 17), a = NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: t.ink, .paragraphStyle: Paper.style(quran ? 9 : 6)])
                    let foot = [d.note.map { tr(data: $0) }, Fmt.times(d.c)].compactMap { $0 }.joined(separator: " · "), h = ceil(a.boundingRect(with: CGSize(width: 455, height: 4000), options: [.usesLineFragmentOrigin], context: nil).height)
                    if y + h + 46 > 800, y > 120 { Paper.frame(c, cat.n, ""); y = 116 }
                    t.plate.withAlphaComponent(0.55).setFill(); UIBezierPath(roundedRect: CGRect(x: 48, y: y, width: 499, height: h + 40), cornerRadius: 14).fill()
                    a.draw(with: CGRect(x: 70, y: y + 10, width: 455, height: h + 4), options: [.usesLineFragmentOrigin], context: nil)
                    Paper.text(foot, .systemFont(ofSize: 10, weight: .medium), t.line, CGRect(x: 70, y: y + h + 18, width: 455, height: 14)); y += h + 50
                }
            }
        }.map(Doc.init)
    }
}
