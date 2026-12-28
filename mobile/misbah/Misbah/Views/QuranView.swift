import SwiftUI

/// واجهة المصحف: صفحتك اللي وقفت عليها تمسكها بيدك، وورد الختمة، والفهرس
struct QuranView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var store = QuranStore.shared

    var body: some View {
        NavigationStack {
            QuranIndex(head: AnyView(hero), open: { p, a in if let a { model.read(ayah: a) } else { model.go(MushafStart(page: p, ayah: nil)) } })
                .background(Backdrop(stone: model.stone, center: UnitPoint(x: 0.7, y: 0.18)))
                .navigationTitle(tr("المصحف"))
        }
    }
    private var hero: some View {
        let m = Mushaf.shared, p = store.data.page, a = m.ayahs(onPage: p).lowerBound
        return VStack(spacing: 18) {
            HStack(spacing: 24) {
                PagePeek(page: p, theme: store.theme, stone: model.stone) { model.go(MushafStart(page: p, ayah: nil)) }.frame(width: 150, height: 252)
                VStack(alignment: .leading, spacing: 6) {
                    Text(p == 1 && store.data.read.isEmpty ? tr("ابدأ القراءة") : tr("وقفت هنا")).font(.subheadline.weight(.medium)).foregroundStyle(model.stone.tint)
                    Text(tr("سورة \(m.surahs[m.place(a).surah - 1].name)")).font(.title.bold()).lineLimit(2).minimumScaleFactor(0.7)
                    Text(verbatim: tr("صفحة \(p)")).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                    Text(verbatim: tr("الجزء \(m.juz(ofAyah: a))")).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                    Button { model.go(MushafStart(page: p, ayah: nil)) } label: { Text(tr("اقرأ")).font(.headline).foregroundStyle(.black).padding(.horizontal, 12) }.mainButton().padding(.top, 10)
                }
                Spacer(minLength: 0)
            }
            Button {
                if let r = store.portion { model.go(MushafStart(page: r.lowerBound, ayah: nil)) } else { model.openFeature = .khatma }
            } label: {
                HStack(spacing: 14) {
                    GemIcon(stone: .turquoise, lit: store.portion != nil, size: store.portion != nil ? 52 : 36).frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.portion == nil ? tr("ابدأ ختمة") : tr("ورد الختمة اليوم")).font(.headline).foregroundStyle(.white)
                        Text(verbatim: store.portion.map { tr("من صفحة \($0.lowerBound) إلى \($0.upperBound)") } ?? tr("اختر المدة، ونقسّم لك المصحف على أيامك")).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14).panel(22)
            }
            .buttonStyle(Press())
            LessonCard()
            HStack(spacing: 6) { FeatureGem(feature: .find); FeatureGem(feature: .test); FeatureGem(feature: .hifz) }.padding(.top, 6)
        }
        .padding(.vertical, 6)
    }
}

/// صفحة صغيرة ثلاثية الأبعاد: اسحبها تميل، واضغطها تنفتح
struct PagePeek: View {
    let page: Int, theme: MushafTheme, stone: Stone
    let open: () -> Void
    @State private var image: UIImage?
    @State private var tilt = CGSize(width: 34, height: 0)
    @GestureState private var held = false
    var body: some View {
        ZStack {
            Ellipse().fill(stone.tint.opacity(0.34)).blur(radius: 44).frame(width: 150, height: 230)
            ForEach([2, 1], id: \.self) { i in
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(uiColor: theme.bg)).overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(uiColor: theme.line).opacity(0.5), lineWidth: 0.7) }.brightness(-0.02 * Double(i)).offset(x: tilt.width * 0.11 * CGFloat(i), y: CGFloat(i) * 2)
            }
            Group { if let image { Image(uiImage: image).resizable().aspectRatio(contentMode: .fill) } else { Color(uiColor: theme.bg) } }
                .frame(width: 150, height: 252).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(LinearGradient(colors: [.white.opacity(0.16), .clear, .black.opacity(0.18)], startPoint: UnitPoint(x: 0.5 - tilt.width / 90, y: 0), endPoint: UnitPoint(x: 0.5 + tilt.width / 60, y: 1))) }
                .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(uiColor: theme.line).opacity(0.7), lineWidth: 0.7) }
        }
        .frame(width: 150, height: 252)
        .rotation3DEffect(.degrees(Double(tilt.width) * 0.62), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
        .rotation3DEffect(.degrees(Double(-tilt.height) * 0.4), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .gesture(DragGesture(minimumDistance: 8)
            .onChanged { v in withAnimation(.interactiveSpring()) { tilt = CGSize(width: max(-60, min(60, 34 + v.translation.width * 0.6)), height: max(-40, min(40, v.translation.height * 0.4))) } }
            .onEnded { _ in withAnimation(.spring(response: 0.6, dampingFraction: 0.55)) { tilt = CGSize(width: 34, height: 0) } })
        .task(id: "\(page)-\(theme.id)") {
            var k = PageLook(); k.theme = theme; let look = k, p = page
            image = await Task.detached(priority: .userInitiated) { PageCanvas.image(page: p, size: CGSize(width: 393, height: 660), look: look, scale: 1.4) }.value
        }
        .accessibilityElement().accessibilityLabel(tr("افتح صفحة \(page)")).accessibilityAddTraits(.isButton).accessibilityAction { open() }
    }
}

/// السور والأجزاء والعلامات، والبحث بالقرآن كله
struct QuranIndex: View {
    var head: AnyView?
    let open: (Int, Int?) -> Void
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var store = QuranStore.shared
    @State private var q = ""
    @State private var part = 0
    @State private var found: [Int] = []
    @State private var close = Meaning.Result()       // بالمعنى: مواضيع، وآيات تفسيرها قريب
    private let m = Mushaf.shared
    init(head: AnyView? = nil, open: @escaping (Int, Int?) -> Void) { self.head = head; self.open = open }

    private var surahs: [Int] {
        let p = Library.plain(q.trimmingCharacters(in: .whitespaces))
        return p.isEmpty ? Array(1...114) : (1...114).filter { Library.plain(m.surahs[$0 - 1].n).contains(p) || m.surahs[$0 - 1].e.lowercased().contains(p.lowercased()) || "\($0)" == p }
    }
    private var searching: Bool { !q.trimmingCharacters(in: .whitespaces).isEmpty }
    var body: some View {
        List {
            if searching { results } else {
                if let head { head.listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 8, trailing: 4)) }
                Section {
                    switch part {
                    case 0: ForEach(1...114, id: \.self) { surah($0) }
                    case 1: ForEach(1...30, id: \.self) { juz($0) }
                    default:
                        if store.data.marks.isEmpty { Text(tr("اضغط مطوّلًا على أي آية واختر لون حجر، وتلقاها هنا.")).font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 12) }
                        ForEach(store.data.marks) { k in ayah(k.ayah, k.stone) }.onDelete { store.data.marks.remove(atOffsets: $0) }
                    }
                } header: {
                    Picker("", selection: $part) { Text(tr("السور")).tag(0); Text(tr("الأجزاء")).tag(1); Text(tr("علاماتي")).tag(2) }.pickerStyle(.segmented).textCase(nil).padding(.bottom, 8).listRowInsets(EdgeInsets())
                }
                .listRowBackground(Color.primary.opacity(0.06))
            }
        }
        .scrollContentBackground(head == nil ? .automatic : .hidden)
        .searchable(text: $q, placement: .navigationBarDrawer(displayMode: .always), prompt: tr("سورة، آية، أو معنى مثل الصبر"))
        .task(id: q) {
            let t = Sense.latin(q) ? await Task.detached { [q] in Sense.shared.terms(q).joined(separator: " ") }.value : q; guard searching else { found = []; close = .init(); return }
            try? await Task.sleep(nanoseconds: 180_000_000); guard !Task.isCancelled else { return }
            let r = await Task.detached { Mushaf.shared.search(t) }.value; guard !Task.isCancelled else { return }; found = r; let c = await Task.detached { Meaning.shared.search(t, except: Set(r)) }.value; if !Task.isCancelled { close = c }
        }
    }
    @ViewBuilder private var results: some View {
        if let n = Int(q.trimmingCharacters(in: .whitespaces)), (1...604).contains(n) {
            Section(tr("الصفحات")) { Button { open(n, nil) } label: { Text(verbatim: tr("صفحة \(n)")).foregroundStyle(Color.primary) } }.listRowBackground(Color.primary.opacity(0.06))
        }
        if !surahs.isEmpty { Section(tr("السور")) { ForEach(surahs, id: \.self) { surah($0) } }.listRowBackground(Color.primary.opacity(0.06)) }
        if !found.isEmpty { Section(found.count >= 200 ? tr("أول 200 آية") : tr("\(found.count) آية")) { ForEach(found, id: \.self) { ayah($0, nil) } }.listRowBackground(Color.primary.opacity(0.06)) }
        ForEach(close.topics) { t in Section(t.n) { ForEach(t.a, id: \.self) { ayah($0, nil) } }.listRowBackground(Color.primary.opacity(0.06)) }
        if !close.close.isEmpty { Section { ForEach(close.close, id: \.self) { ayah($0, nil) } } header: { Text(tr("قريبة بالمعنى")) } footer: { Text(tr("حسب التفسير الميسر.")) }.listRowBackground(Color.primary.opacity(0.06)) }
        if surahs.isEmpty && found.isEmpty && close.topics.isEmpty && close.close.isEmpty && Int(q) == nil {
            VStack(spacing: 6) { Text(tr("ما لقينا «\(q)»")).font(.headline); Text(tr("جرّب كلمة وحدة، أو اقرأها بـ«وش هالآية؟».")).font(.subheadline).foregroundStyle(.secondary) }.frame(maxWidth: .infinity).padding(.vertical, 40).listRowBackground(Color.clear)
        }
    }
    private func surah(_ s: Int) -> some View {
        let i = m.surahs[s - 1]
        return Button { open(m.firstPage(ofSurah: s), i.f) } label: {
            HStack(spacing: 14) {
                ZStack { GemIcon(stone: Stone.allCases[(s - 1) % 5], size: 38); Text(verbatim: "\(s)").font(.system(size: 13, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(.white).shadow(color: .black.opacity(0.6), radius: 2) }
                VStack(alignment: .leading, spacing: 1) { Text(i.name).font(.title3.weight(.medium)).foregroundStyle(Color.primary); Text(verbatim: tr("\(i.m ? tr("مكية") : tr("مدنية")) · \(i.c) آية")).font(.footnote).monospacedDigit().foregroundStyle(.secondary) }
                Spacer()
                Text(verbatim: tr("ص \(m.firstPage(ofSurah: s))")).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(tr("سورة \(i.name)"))
    }
    private func juz(_ j: Int) -> some View {
        let a = m.juz[j - 1]
        return Button { open(m.page(ofAyah: a), a) } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack { Text(verbatim: tr("الجزء \(j)")).font(.headline).foregroundStyle(Color.primary); Spacer(); Text(verbatim: tr("ص \(m.page(ofAyah: a))")).font(.subheadline).monospacedDigit().foregroundStyle(.secondary) }
                Text(m.words[m.words(ofAyah: a)].prefix(6).joined(separator: " ")).font(.mushaf(18)).arabic().foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
    private func ayah(_ a: Int, _ s: Stone?) -> some View {
        Button { open(m.page(ofAyah: a), a) } label: {
            HStack(spacing: 12) {
                if let s { GemIcon(stone: s, lit: true, size: 44).frame(width: 34, height: 34) }
                VStack(alignment: .leading, spacing: 5) { Text(m.text(a)).font(.mushaf(20)).arabic().foregroundStyle(Color.primary).lineLimit(3).lineSpacing(8); Text(m.name(a)).font(.footnote).foregroundStyle(.secondary) }
            }
        }
    }
}
