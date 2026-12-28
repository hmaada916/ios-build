import SwiftUI

/// أخطائي ومراجعتي: وش غلطت فيه، ووش وقته اليوم، وكيف مشى حفظك
struct HifzView: View {
    var open: ((MushafStart) -> Void)?          // من داخل المصحف: ينتقل بنفس الشاشة
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var hifz = Hifz.shared
    @State private var day: Int?
    @State private var known = false
    @State private var test = false
    private var m: Mushaf { .shared }
    private func go(_ s: MushafStart) { Reciter.shared.stop(); if let open { open(s) } else { model.go(s) } }

    var body: some View {
        let due = hifz.due, slips = hifz.data.slips.sorted { ($0.count, $0.at) > ($1.count, $1.at) }
        List {
            Section { chart }.listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: 2, bottom: 0, trailing: 2)).listRowSeparator(.hidden)
            Section {
                if hifz.data.pages.isEmpty {
                    Text(tr("قل لنا وش حافظ، ونوزّع لك المراجعة على أيامك. الصفحة المتقنة تبعد عنك، واللي فيها أخطاء ترجع لك بكرة.")).font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 4)
                } else if due.isEmpty {
                    HStack(spacing: 14) { GemIcon(stone: .turquoise, lit: true, size: 50).frame(width: 38, height: 38); Text(tr("خلّصت مراجعة اليوم")).font(.headline) }
                } else {
                    Button { go(MushafStart(page: due[0], ayah: nil, review: true)) } label: {
                        HStack(spacing: 14) {
                            GemIcon(stone: .turquoise, size: 40).frame(width: 38, height: 38)
                            VStack(alignment: .leading, spacing: 2) { Text(tr("ابدأ المراجعة")).font(.headline).foregroundStyle(Color.primary); Text(verbatim: due.count == 1 ? tr("صفحة وحدة حان وقتها") : (due.count == 2 ? tr("صفحتين حان وقتها") : tr("\(due.count) \(due.count <= 10 ? tr("صفحات") : tr("صفحة")) حان وقتها"))).font(.subheadline).foregroundStyle(.secondary) }
                            Spacer(); Image(systemName: "play.fill").foregroundStyle(.tint)
                        }
                        .contentShape(Rectangle())
                    }
                    ForEach(due.prefix(4), id: \.self) { p in
                        Button { go(MushafStart(page: p, ayah: nil, review: true)) } label: {
                            HStack { Text(verbatim: tr("صفحة \(p)")).foregroundStyle(Color.primary); Text(m.surahs[m.place(m.ayahs(onPage: p).lowerBound).surah - 1].name).foregroundStyle(.secondary); Spacer(); if let k = hifz.data.pages["\(p)"], k.times > 0 { Text(verbatim: tr("آخر مرة \(Int((k.score * 100).rounded(.down)))%")).font(.subheadline).monospacedDigit().foregroundStyle(.secondary) } }.contentShape(Rectangle())
                        }
                    }
                }
                Button { known = true } label: { Label(tr("محفوظي"), systemImage: "plus.circle.fill") }
            } header: { Text(tr("مراجعة اليوم")) }
            .row()
            Section {
                if slips.isEmpty { Text(tr("سمّع بصوتك، وأي كلمة تغلط فيها تجي هنا لين تتقنها.")).font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 4) }
                else { Button { test = true } label: { Label(tr("اختبرني فيها"), systemImage: "questionmark.circle.fill") } }
                ForEach(slips) { s in
                    SlipRow(word: s.word, hit: s.hit, count: s.count).contentShape(Rectangle())
                        .onTapGesture { go(MushafStart(page: m.page(ofWord: s.word), ayah: m.ayah(ofWord: s.word))) }
                        .accessibilityAction(named: tr("افتحها بالمصحف")) { go(MushafStart(page: m.page(ofWord: s.word), ayah: m.ayah(ofWord: s.word))) }
                }
                .onDelete { i in let w = Set(i.map { slips[$0].word }); hifz.data.slips.removeAll { w.contains($0.word) } }
            } header: { Text(tr("كلمات تحتاج مراجعة")) } footer: { if !slips.isEmpty { Text(tr("إذا قريتها صح مرتين تطلع من القائمة لحالها.")) } }
            .row()
            Section {
                Toggle(tr("وقّفني لين أصححها"), isOn: $hifz.data.halt)
                Picker(tr("صوت التنبيه"), selection: $hifz.data.tone) { ForEach(Hifz.Tone.allCases) { Text($0.name).tag($0) } }.onChange(of: hifz.data.tone) { _ in Feel.shared.slip() }
                Toggle(tr("اهتزاز"), isOn: $hifz.data.buzz)
            } header: { Text(tr("إذا غلطت وأنت تسمّع")) } footer: { Text(hifz.data.halt ? tr("يوقف عند الكلمة الغلط وينبّهك، وما يكمّل لين تقراها صح. ولو أنت متأكد منها اضغط «قريتها صح».") : tr("يعلّم على الكلمة بالأحمر وتكمّل قراءتك، وتلقاها بالخلاصة.")) }.row()
            if !hifz.data.takes.isEmpty {
                Section(tr("آخر التسميع")) {
                    ForEach(hifz.data.takes.prefix(8)) { t in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) { Text(verbatim: "\(m.surahs[m.place(t.from).surah - 1].name)\(t.test ? tr(" · اختبار") : "")").font(.body.weight(.medium)); Text(verbatim: tr("\(Fmt.weekday(t.at, .current)) \(Fmt.dayMonth(t.at)) · \(t.words) كلمة")).font(.footnote).monospacedDigit().foregroundStyle(.secondary) }
                            Spacer()
                            Text(verbatim: "\(t.words == 0 ? 0 : max(0, 100 - t.slips * 100 / t.words))%").font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit().foregroundStyle(.tint)
                        }
                    }
                }
                .row()
            }
            Section { Toggle(tr("ملاحظات النطق والتجويد"), isOn: $hifz.data.pronounce) } footer: { Text(tr("يعلّم بالذهبي على الغنّة والمد والقلقلة ومخارج الحروف. للتدريب بس، وما تغني عن القراءة على شيخ.")) }.row()
        }
        .scrollContentBackground(.hidden)
        .background(Backdrop(stone: .turquoise, center: .top))
        .sheet(isPresented: $known) { KnownSurahs().modifier(SheetLook(dark: true, tint: Stone.turquoise.tint)) }
        .fullScreenCover(isPresented: $test) { TestCover(scope: .slips, open: { a in go(MushafStart(page: m.page(ofAyah: a), ayah: a)) }).modifier(SheetLook(dark: true, tint: Stone.amber.tint)) }
        .onDisappear { Reciter.shared.stop() }
    }

    /// أسبوعين من التسميع: مرر أصبعك على الأيام
    private var chart: some View {
        let l = hifz.daily(14), top = max(1, l.map { $0.1.words }.max() ?? 1), pick = day.map { l[$0] }, s = pick?.1 ?? hifz.sum(days: 7)
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: pick.map { "\(Fmt.weekday($0.0, .current)) \(Fmt.dayMonth($0.0))" } ?? tr("آخر سبعة أيام")).font(.subheadline.weight(.medium)).foregroundStyle(.tint)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: "\(s.words)").font(.system(size: 46, weight: .semibold, design: .rounded)).monospacedDigit().numberRoll(s.words); Text(tr("كلمة")).font(.headline).foregroundStyle(.secondary)
                    Spacer()
                    if s.words > 0 { VStack(alignment: .trailing, spacing: 1) { Text(verbatim: tr("إتقان \(Int((s.score * 100).rounded(.down)))%")).font(.headline).monospacedDigit(); Text(Notifier.minutes(max(1, s.seconds / 60))).font(.footnote).foregroundStyle(.secondary) } }
                }
            }
            GeometryReader { g in
                let slot = g.size.width / CGFloat(l.count)
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(l.indices, id: \.self) { i in
                        let w = l[i].1.words
                        Capsule().fill(w == 0 ? AnyShapeStyle(Color.white.opacity(0.12)) : AnyShapeStyle(LinearGradient(colors: [Stone.turquoise.tint, Stone.turquoise.tint.opacity(0.35)], startPoint: .top, endPoint: .bottom)))
                            .frame(width: slot * 0.46, height: w == 0 ? 5 : max(10, g.size.height * CGFloat(w) / CGFloat(top))).frame(width: slot).opacity(day == nil || day == i ? 1 : 0.35)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom).contentShape(Rectangle())
                .onTapGesture { p in look(p.x, slot, l.count, of: g.size.width); rest() }
                .gesture(DragGesture(minimumDistance: 8).onChanged { look($0.location.x, slot, l.count, of: g.size.width) }.onEnded { _ in rest() })
            }
            .frame(height: 96)
            .accessibilityElement().accessibilityLabel(tr("تسميع آخر أسبوعين")).accessibilityValue(l.filter { $0.1.words > 0 }.map { tr("\(Fmt.dayMonth($0.0)) \($0.1.words) كلمة") }.joined(separator: "، "))
        }
        .padding(18).panel()
    }
    /// اليوم اللي تحت الأصبع، والأقدم أول الصف
    private func look(_ x: CGFloat, _ slot: CGFloat, _ n: Int, of w: CGFloat) {
        let i = max(0, min(n - 1, Int((Lang.en ? x : w - x) / slot))); guard i != day else { return }
        UISelectionFeedbackGenerator().selectionChanged(); withAnimation(.easeOut(duration: 0.15)) { day = i }
    }
    private func rest() { let d = day; DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { if day == d { withAnimation { day = nil } } } }
}

/// السور المحفوظة: تعلّمها وتدخل جدول المراجعة
struct KnownSurahs: View {
    @ObservedObject private var hifz = Hifz.shared
    @Environment(\.dismiss) private var dismiss
    @State private var q = ""
    var body: some View {
        NavigationStack {
            List((1...114).reversed().filter { q.isEmpty || Library.plain(Mushaf.shared.surahs[$0 - 1].n).contains(Library.plain(q)) }, id: \.self) { s in
                let on = hifz.has(surah: s)
                Button { UISelectionFeedbackGenerator().selectionChanged(); on ? hifz.remove(surah: s) : hifz.add(surah: s) } label: {
                    HStack(spacing: 14) { GemIcon(stone: .turquoise, lit: on, size: on ? 46 : 34).frame(width: 36, height: 36); Text(Mushaf.shared.surahs[s - 1].name).font(.body.weight(on ? .semibold : .regular)).foregroundStyle(Color.primary); Spacer() }.contentShape(Rectangle())
                }
                .accessibilityAddTraits(on ? .isSelected : []).row()
            }
            .scrollContentBackground(.hidden).background(Backdrop(stone: .turquoise, center: .top))
            .searchable(text: $q, placement: .navigationBarDrawer(displayMode: .always), prompt: tr("اسم السورة"))
            .navigationTitle(tr("محفوظي")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("تم")) { dismiss() } } }
        }
    }
}

/// الاختبار من داخل شاشة ثانية: بشريطه وزر إغلاقه
struct TestCover: View {
    var page = QuranStore.shared.data.page
    var scope: TestView.Scope?
    var open: ((Int) -> Void)?
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            TestView(page: page, scope: scope, open: { a in dismiss(); open?(a) }).navigationTitle(tr("اختبرني")).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(tr("إغلاق")) } }
        }
    }
}
