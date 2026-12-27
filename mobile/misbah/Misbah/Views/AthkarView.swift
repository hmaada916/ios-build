import SwiftUI

struct AthkarView: View {
    @EnvironmentObject var model: AppModel
    @State private var q = ""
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
                    if !fav.isEmpty { Section("المفضلة") { ForEach(fav) { row($0) }.listRowBackground(Color.white.opacity(0.06)) } }
                    Section {
                        ForEach(lib.groups) { g in
                            NavigationLink(value: g.id) {
                                HStack(spacing: 14) {
                                    GemIcon(stone: stone(g.id), size: 42)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(g.n).font(.headline)
                                        Text(count(g) == 2 ? "بابان" : (count(g) <= 10 ? "\(count(g)) أبواب" : "\(count(g)) بابًا")).font(.subheadline).foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.vertical, 5)
                            }
                        }
                        .listRowBackground(Color.white.opacity(0.06))
                    }
                } else {
                    let r = lib.search(q)
                    if r.isEmpty {
                        VStack(spacing: 8) {
                            Text("ما لقينا «\(q)»").font(.headline)
                            Text("جرّب كلمة من الذكر نفسه أو اسم المناسبة، مثل «سفر» أو «كرب».").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 40).listRowBackground(Color.clear)
                    } else { ForEach(r) { row($0) }.listRowBackground(Color.white.opacity(0.06)) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Backdrop(stone: model.stone, center: .top))
            .navigationTitle("الأذكار")
            .searchable(text: $q, placement: .navigationBarDrawer(displayMode: .always), prompt: "ابحث في حصن المسلم")
            .navigationDestination(for: String.self) { id in
                List { ForEach(lib.categories.filter { $0.g == id }) { row($0) }.listRowBackground(Color.white.opacity(0.06)) }
                    .scrollContentBackground(.hidden)
                    .background(Backdrop(stone: stone(id), center: .top))
                    .navigationTitle(lib.groups.first { $0.id == id }?.n ?? "")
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
                if model.today.done.contains(c.id) { GemIcon(stone: model.stone, lit: true, size: 30).accessibilityLabel("مكتمل اليوم") }
            }
            .padding(.vertical, 3).contentShape(Rectangle())
        }
        .swipeActions(edge: .leading) {
            Button { model.toggleFavorite(c.id) } label: { Label(model.isFavorite(c.id) ? "إزالة" : "مفضلة", systemImage: model.isFavorite(c.id) ? "heart.slash" : "heart") }.tint(.pink)
        }
    }
}
