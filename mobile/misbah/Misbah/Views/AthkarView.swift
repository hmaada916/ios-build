import SwiftUI

struct AthkarView: View {
    @EnvironmentObject var model: AppModel
    @State private var q = RootView.shot == "athkar-search" ? (Lang.en ? "I can't sleep" : "ما أقدر أنام") : ""
    @State private var near: [Sense.Place] = []
    @State private var ear = RootView.shot == "voice-search"
    @State private var hadith: HadithView.Reading?
    private let lib = Library.shared

    private func stone(_ g: String) -> Stone {
        ["dua": .lapis, "ruqyah": .moon, "daily": .amber, "prayer": .turquoise, "relief": .lapis, "illness": .moon, "travel": .agate, "food": .amber, "hajj": .moon, "home": .turquoise, "weather": .lapis, "people": .agate, "virtue": .amber][g] ?? .amber
    }
    private func count(_ g: DhikrGroup) -> Int { lib.categories.filter { $0.g == g.id }.count }

    var body: some View {
        NavigationStack {
            List {
                if q.trimmingCharacters(in: .whitespaces).isEmpty {
                    let fav = model.prefs.favorites.compactMap { lib.category($0) }
                    if !fav.isEmpty { Section(tr("المفضلة")) { ForEach(fav) { row($0) }.listRowBackground(Color.white.opacity(0.06)) } }
                    Section {
                        ForEach(lib.groups) { g in
                            NavigationLink(value: g.id) {
                                HStack(spacing: 14) {
                                    GemIcon(stone: stone(g.id), size: 42)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(g.n).font(.headline)
                                        Text(Fmt.chapters(count(g))).font(.subheadline).foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.vertical, 5)
                            }
                        }
                        .listRowBackground(Color.white.opacity(0.06))
                    }
                } else {
                    let r = lib.search(q)
                    if !r.isEmpty { Section(tr("أذكار فيها كلامك")) { ForEach(r.prefix(8)) { row($0) } }.listRowBackground(Color.white.opacity(0.06)) }
                    if !near.isEmpty { Section(r.isEmpty ? tr("أقرب الأذكار لكلامك") : tr("وقريب من معناه")) { ForEach(near) { close($0) } }.listRowBackground(Color.white.opacity(0.06)) }
                    FoundHadith(q: q, few: true) { hadith = $0 }
                    if r.isEmpty, near.isEmpty {
                        VStack(spacing: 8) {
                            Text(tr("ما لقينا «\(q)»")).font(.headline)
                            Text(tr("جرّب كلمة من الذكر نفسه أو اسم المناسبة، مثل «سفر» أو «كرب».")).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 40).listRowBackground(Color.clear)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Backdrop(stone: model.stone, center: .top))
            .navigationTitle(tr("الأذكار"))
            .searchable(text: $q, placement: .navigationBarDrawer(displayMode: .always), prompt: tr("ذكر، أو اللي بخاطرك مثل: ما أقدر أنام"))
            .toolbar { ToolbarItem(placement: .primaryAction) { Button { ear = true } label: { Image(systemName: "mic.fill") }.accessibilityLabel(tr("ابحث بصوتك")) } }
            .sheet(isPresented: $ear) { VoiceSearch { q = $0 }.modifier(SheetLook(dark: true, tint: model.stone.tint)).presentationDetents([.medium]) }
            .sheet(item: $hadith) { HadithReader(list: $0.list, at: $0.at).modifier(SheetLook(dark: true, tint: Stone.agate.tint)) }
            .task(id: q) {
                let t = q; guard !t.trimmingCharacters(in: .whitespaces).isEmpty else { near = []; return }
                try? await Task.sleep(nanoseconds: 180_000_000); guard !Task.isCancelled else { return }
                let r = await Task.detached(priority: .userInitiated) { Sense.shared.athkar(t) }.value; if !Task.isCancelled { near = r }
            }
            .navigationDestination(for: String.self) { id in
                List { ForEach(lib.categories.filter { $0.g == id }) { row($0) }.listRowBackground(Color.white.opacity(0.06)) }
                    .scrollContentBackground(.hidden)
                    .background(Backdrop(stone: stone(id), center: .top))
                    .navigationTitle(lib.groups.first { $0.id == id }?.n ?? "")
            }
        }
    }

    /// ذكر واحد من باب: ينفتح الباب عليه
    @ViewBuilder private func close(_ p: Sense.Place) -> some View {
        if let c = lib.category(p.cat) {
            Button { model.openAt = p.item; model.openCategory = c } label: {
                VStack(alignment: .leading, spacing: 5) { Text(lib.copyText(c.i[p.item])).font(.dhikr(19)).lineSpacing(6).lineLimit(2).foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading).arabic(); Text(tr(data: c.n)).font(.caption).foregroundStyle(Color.secondary) }.padding(.vertical, 3).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
        }
    }
    private func row(_ c: DhikrCategory) -> some View {
        Button { model.openCategory = c } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.n).font(.body.weight(.medium)).foregroundStyle(.white)
                    Text(Fmt.athkar(c.i.count)).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                if model.today.done.contains(c.id) { GemIcon(stone: model.stone, lit: true, size: 30).accessibilityLabel(tr("مكتمل اليوم")) }
            }
            .padding(.vertical, 3).contentShape(Rectangle())
        }
        .swipeActions(edge: .leading) {
            Button { model.toggleFavorite(c.id) } label: { Label(model.isFavorite(c.id) ? tr("إزالة") : tr("مفضلة"), systemImage: model.isFavorite(c.id) ? "heart.slash" : "heart") }.tint(.pink)
        }
    }
}
