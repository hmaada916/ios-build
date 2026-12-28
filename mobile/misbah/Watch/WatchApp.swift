import SwiftUI
import WatchKit

@main
struct NazmWatchApp: App {
    @StateObject private var store = WatchStore.shared
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            WatchRoot().environmentObject(store).id(store.card.lang).spoken().tint(store.stone.tint)
                .onOpenURL { u in store.opened = nil; switch u.host { case "tasbih": store.page = 1; case "wird": store.page = 2; default: store.page = 0 } }
                .onChange(of: phase) { p in if p == .active { store.tick(); store.locate() } else { store.flush() } }
        }
    }
}
extension Font {
    static func dhikr(_ s: CGFloat) -> Font { .custom("Amiri-Regular", size: s) }
    static func hafs(_ s: CGFloat) -> Font { .custom("KFGQPCHAFSUthmanicScript-Regula", size: s) }
}
/// حجر من نفس مشهد الجوال، صورة جاهزة
struct Gem: View {
    let stone: Stone; var lit = true; var size: CGFloat
    var body: some View { Image("\(stone.rawValue)-\(lit ? "lit" : "off")").resizable().frame(width: lit ? size * 1.5 : size, height: lit ? size * 1.5 : size).frame(width: size, height: size).accessibilityHidden(true) }
}
struct Dusk: View {
    let stone: Stone; var at = UnitPoint.center
    var body: some View { RadialGradient(colors: [stone.night, stone.night.opacity(0.3), .black], center: at, startRadius: 0, endRadius: 170).ignoresSafeArea() }
}
struct WatchRoot: View {
    @EnvironmentObject private var store: WatchStore
    var body: some View {
        TabView(selection: $store.page) { PrayerPage().tag(0); BeadsPage().tag(1); WirdPage().tag(2) }.tabViewStyle(.page)
    }
}

// MARK: الصلاة
/// مسبحة من خمس خرزات، كل خرزة صلاة. تضغطها إذا صلّيت
struct PrayerPage: View {
    @EnvironmentObject private var store: WatchStore
    var body: some View {
        GeometryReader { g in
            let side = min(g.size.width, g.size.height), r = side * 0.39
            if let m = store.moment {
                ZStack {
                    Circle().stroke(.white.opacity(0.12), lineWidth: 2).frame(width: r * 2, height: r * 2)
                    Circle().trim(from: 0, to: CGFloat((Double(m.current.rawValue) + m.progress) / 5)).stroke(m.next.stone.tint, style: StrokeStyle(lineWidth: 3, lineCap: .round)).ring().frame(width: r * 2, height: r * 2)
                    ForEach(Salah.allCases) { s in
                        let a = Double(s.rawValue) / 5 * 2 * .pi - .pi / 2, on = store.today.prayers.contains(s.rawValue)
                        Button { store.pray(s) } label: { Gem(stone: s.stone, lit: on, size: side * (s == m.next ? 0.24 : 0.19)).frame(width: side * 0.26, height: side * 0.26).contentShape(Circle()) }
                            .buttonStyle(.plain).disabled(m.today[s] > store.now).offset(x: cos(a) * r, y: sin(a) * r)
                            .accessibilityLabel(s.name).accessibilityAddTraits(on ? .isSelected : [])
                    }
                    VStack(spacing: 0) {
                        Text(m.next.name).font(.system(size: side * 0.1, weight: .semibold)).foregroundStyle(m.next.stone.tint)
                        Text(verbatim: Fmt.time(m.nextTime, m.today.place.timeZone)).font(.system(size: side * 0.2, weight: .semibold, design: .rounded)).monospacedDigit()
                        Group { if WatchStore.fixedNow != nil { Text(verbatim: Fmt.span(m.nextTime.timeIntervalSince(m.now))) } else { Text(m.nextTime, style: .timer).environment(\.locale, Locale(identifier: "en")) } }
                            .font(.system(size: side * 0.09, weight: .medium, design: .rounded)).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .frame(width: r * 1.35).lineLimit(1).minimumScaleFactor(0.6).allowsHitTesting(false)
                }
                .frame(width: g.size.width, height: g.size.height)
            }
        }
        .background(Dusk(stone: store.moment?.next.stone ?? .moon))
    }
}

// MARK: السبحة
/// خرز يتحرك على خيطه: ضغطة، أو لفة تاج، أو ضمة أصبعين
struct BeadsPage: View {
    @EnvironmentObject private var store: WatchStore
    @AppStorage("phrase") private var phrase = 0
    @State private var count = WatchStore.shot == nil ? 0 : 21
    @State private var pos = 0.0
    @State private var crown = 0.0
    @State private var last = 0.0
    @State private var picking = false
    private var line: WatchCard.Line { let l = store.phrases; return l[min(max(0, phrase), l.count - 1)] }
    private var round: Int { count == 0 ? 0 : (count - 1) % line.target + 1 }
    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack {
                Button(action: tap) {
                    HStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(line.text).font(.dhikr(line.text.count > 26 ? 15 : 20)).arabic().lineLimit(3).minimumScaleFactor(0.7)
                            Spacer(minLength: 0)
                            Text(verbatim: "\(round)").font(.system(size: w * 0.33, weight: .semibold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(round == line.target ? store.stone.tint : .white)
                            Spacer(minLength: 0)
                            Text(tr("من \(line.target)")).font(.footnote.weight(.medium)).foregroundStyle(.secondary).frame(height: 34).padding(.leading, 42)      // جنب زر الأذكار
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        Strand(pos: pos, stone: store.stone, size: w * 0.3).frame(width: w * 0.42)
                    }
                    .frame(width: w, height: g.size.height).contentShape(Rectangle())
                }
                .buttonStyle(.plain).modifier(Pinch())
                .accessibilityLabel(line.text).accessibilityValue(tr("\(round) من \(line.target)"))
            }
        }
        .padding(.leading, 6)
        .overlay(alignment: .bottomLeading) { Button { picking = true } label: { Image(systemName: "list.bullet").font(.footnote.weight(.semibold)).frame(width: 34, height: 34).background(.white.opacity(0.13), in: Circle()) }.buttonStyle(.plain).padding(.leading, 6).accessibilityLabel(tr("اختر الذكر")) }
        .background(Dusk(stone: store.stone, at: UnitPoint(x: 0.8, y: 0.5)))
        .focusable().digitalCrownRotation($crown, from: -1_000_000, through: 1_000_000, by: 1, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: false)
        .onChange(of: crown) { c in if abs(c - last) >= 1 { last = c; tap() } }
        .sheet(isPresented: $picking) {
            List {
                ForEach(Array(store.phrases.enumerated()), id: \.element.id) { i, l in Button { phrase = i; count = 0; picking = false } label: { HStack { Text(l.text).font(.dhikr(17)).arabic(); Spacer(); Text(verbatim: "\(l.target)").foregroundStyle(.secondary) } } }
                Button(tr("ابدأ من صفر"), role: .destructive) { count = 0; picking = false }
            }
            .spoken()
        }
    }
    private func tap() { count += 1; withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) { pos += 1 }; store.bead(count % line.target == 0) }
}
/// الخرز كله نفس الشكل، فبعد كل نقلة يرجع الشكل نفسه وما يبين القفز
struct Strand: View, Animatable {
    var pos: Double
    let stone: Stone, size: CGFloat
    var animatableData: Double { get { pos } set { pos = newValue } }
    var body: some View {
        GeometryReader { g in
            let step = size * 1.06, f = CGFloat(pos - pos.rounded(.down))
            ZStack {
                Capsule().fill(LinearGradient(colors: [.clear, stone.tint.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom)).frame(width: 2)
                ForEach(-3..<3, id: \.self) { i in
                    let y = (CGFloat(i) + f) * step, near = max(0, 1 - abs(y) / step)
                    ZStack { Gem(stone: stone, lit: false, size: size); Gem(stone: stone, size: size).opacity(near) }.scaleEffect(0.86 + 0.2 * near).offset(y: y)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.24), .init(color: .black, location: 0.76), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)).accessibilityHidden(true)
    }
}
/// ضم الأصبعين مرتين (watchOS 11 وفوق، Series 9 وفوق)
struct Pinch: ViewModifier { func body(content: Content) -> some View { if #available(watchOS 11, *) { content.handGestureShortcut(.primaryAction) } else { content } } }

// MARK: الورد
struct WirdPage: View {
    @EnvironmentObject private var store: WatchStore
    var body: some View {
        NavigationStack {
            List {
                ForEach(store.ordered) { w in
                    let on = store.today.done.contains(w.id)
                    Button { store.opened = w } label: {
                        HStack(spacing: 10) { Gem(stone: store.stone, lit: on, size: 26); VStack(alignment: .leading) { Text(tr(data: w.n)).font(.headline); if on { Text(tr("تم اليوم")).font(.footnote).foregroundStyle(.tint) } else { Text(Fmt.athkar(w.i.count)).font(.footnote).foregroundStyle(.secondary) } } }
                    }
                }
                if let p = store.portion {
                    Section(tr("وردك من الختمة")) {
                        VStack(alignment: .leading, spacing: 6) { Text(tr("من صفحة \(p.lowerBound) إلى \(p.upperBound)")).font(.headline); Text(Fmt.pages(p.count)).font(.footnote).foregroundStyle(.secondary) }
                        Button { store.readPortion() } label: { Label(tr("قرأته"), systemImage: "checkmark") }
                    }
                }
            }
            .navigationTitle(tr("وردي"))
        }
        .fullScreenCover(item: $store.opened) { w in WirdReader(wird: w).environmentObject(store).spoken() }
    }
}
/// ذكر بكل شاشة: النص يمشي بالتاج، والحجر تحت يعد
struct WirdReader: View {
    let wird: WatchWird
    @EnvironmentObject private var store: WatchStore
    @Environment(\.dismiss) private var dismiss
    @State private var at = 0
    @State private var left = 0
    @State private var over = false
    private var item: WatchDhikr { wird.i[at] }
    var body: some View {
        Group {
            if over {
                VStack(spacing: 12) { Gem(stone: store.stone, size: 70).padding(.vertical, 10); Text(tr("تقبّل الله")).font(.dhikr(26)); Button(tr("تم")) { dismiss() } }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: "\(at + 1) / \(wird.i.count)").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                        Text(item.t ?? item.q ?? "").font(item.t == nil ? .hafs(21) : .dhikr(20)).lineSpacing(6).frame(maxWidth: .infinity, alignment: .leading).arabic()
                        if let n = item.n { Text(tr(data: n)).font(.footnote).foregroundStyle(.secondary) }
                    }
                    .padding(.horizontal, 4).padding(.bottom, 8).id(at)
                }
                .safeAreaInset(edge: .bottom) {
                    Button(action: tap) {
                        HStack(spacing: 10) { Gem(stone: store.stone, size: 24); Text(verbatim: "\(left)").font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit() }.frame(maxWidth: .infinity)
                    }
                    .modifier(Pinch()).accessibilityLabel(tr("باقي \(left)")).padding(.top, 14).background(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.3)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
                }
            }
        }
        .background(Dusk(stone: store.stone, at: .bottom))
        .onAppear { at = WatchStore.shot == nil ? saved : 6; left = item.c }
    }
    private var key: String { "at-\(wird.id)" }
    private var saved: Int { let p = (UserDefaults.standard.string(forKey: key) ?? "").split(separator: "|"); return p.count == 2 && p[0] == store.dayKey ? min(Int(p[1]) ?? 0, wird.i.count - 1) : 0 }
    private func tap() {
        left -= 1; if left > 0 { store.play(.click); return }
        if at + 1 < wird.i.count { store.play(.directionUp); withAnimation(.easeInOut(duration: 0.25)) { at += 1 }; left = item.c; UserDefaults.standard.set("\(store.dayKey)|\(at)", forKey: key) }
        else { UserDefaults.standard.removeObject(forKey: key); store.finish(wird); withAnimation { over = true } }
    }
}
