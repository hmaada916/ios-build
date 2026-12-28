import SwiftUI

struct PrayerView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var nafis = Nafis.shared
    @State private var path: [Int] = []
    private var tz: TimeZone { model.prefs.place.timeZone }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if let m = model.moment {
                    Section {
                        ForEach(Salah.allCases) { s in
                            row(s, m)
                            if s == .fajr {
                                HStack { Text(tr("الشروق")).foregroundStyle(.secondary).padding(.leading, 58); Spacer(); Text(Fmt.full(m.today.sunrise, tz)).monospacedDigit().foregroundStyle(.secondary) }.font(.subheadline)
                                    .listRowBackground(Color.white.opacity(0.06))
                            }
                        }
                    } header: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.prefs.place.title).font(.title2.bold()).foregroundStyle(.white)
                            Text(verbatim: "\(Fmt.weekday(m.now, tz))\(Lang.en ? "," : "،") \(Fmt.hijri(m.now, tz))").font(.subheadline).foregroundStyle(.secondary)
                        }
                        .textCase(nil).padding(.bottom, 10)
                    } footer: { Text(tr("اضغط الحجر إذا صلّيت، ينوّر. الحساب: \(model.prefs.method.resolved(model.prefs.place.country).name).")) }
                }
                Section {
                    NavigationLink(value: 1) {
                        HStack(spacing: 14) {
                            Image(systemName: "location.north.line.fill").font(.title2).foregroundStyle(model.stone.tint).rotationEffect(.degrees(QiblaMath.direction(model.prefs.place))).frame(width: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tr("اتجاه القبلة")).font(.headline)
                                Text(verbatim: tr("\(Int(QiblaMath.direction(model.prefs.place).rounded()))° · \(QiblaMath.distanceKm(model.prefs.place).formatted(.number.locale(Locale(identifier: "en")))) كم عن مكة")).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    .listRowBackground(Color.white.opacity(0.06))
                    NavigationLink(value: 2) {
                        HStack(spacing: 14) {
                            Image(systemName: model.prefs.notifyPrayers || model.prefs.notifyIqama ? "bell.badge.fill" : "bell.fill").font(.title3).foregroundStyle(model.stone.tint).frame(width: 44)
                            VStack(alignment: .leading, spacing: 2) { Text(tr("تنبيهات الأذان والإقامة")).font(.headline); Text(AlertsView.summary(model.prefs)).font(.subheadline).foregroundStyle(.secondary) }
                        }
                        .padding(.vertical, 6)
                    }
                    .row()
                    Button { model.openFeature = .times } label: { line(tr("إمساكية الشهر"), "tablecells.fill") }.row()
                    if LiveCountdown.available {
                        Toggle(isOn: Binding(get: { model.prefs.live }, set: { on in if on && !nafis.active { model.paywall = true } else { model.prefs.live = on } })) { line(tr("عدّاد على شاشة القفل"), "lock.iphone") }.row()
                    }
                }
                Section(tr("مناسبات قادمة")) {
                    ForEach(Occasion.upcoming(model.now, tz).prefix(4)) { o in
                        HStack {
                            Text(o.name).font(.body.weight(.medium)); Spacer()
                            Text(o.days == 0 ? tr("اليوم") : tr("بعد \(Fmt.days(o.days))")).monospacedDigit().foregroundStyle(o.days < 30 ? model.stone.tint : .secondary)
                        }
                    }
                    .listRowBackground(Color.white.opacity(0.06))
                }
            }
            .scrollContentBackground(.hidden)
            .background(Backdrop(stone: model.stone, center: .top))
            .navigationTitle(tr("الصلاة")).navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Int.self) { if $0 == 2 { AlertsView() } else { QiblaView() } }
        }
        .onAppear { if RootView.shot == "qibla" { path = [1] } else if RootView.shot == "alerts" { path = [2] } }
    }

    private func line(_ t: String, _ i: String) -> some View {
        HStack(spacing: 14) { Image(systemName: i).font(.title3).foregroundStyle(model.stone.tint).frame(width: 44); Text(t).font(.headline).foregroundStyle(.white) }.padding(.vertical, 6)
    }
    private func row(_ s: Salah, _ m: Moment) -> some View {
        let done = model.today.prayers.contains(s.rawValue), now = s == m.current, passed = m.today[s] <= m.now
        return HStack(spacing: 14) {
            Button { model.togglePrayer(s); Feel.shared.bead(model.prefs) } label: {
                GemIcon(stone: s.stone, lit: done, size: done ? 56 : 42).frame(width: 44, height: 48).opacity(passed || done ? 1 : 0.4)
            }
            .buttonStyle(.plain).disabled(!passed && !done)
            .accessibilityLabel(tr("صلّيت \(s.name)")).accessibilityAddTraits(done ? .isSelected : [])
            VStack(alignment: .leading, spacing: 1) {
                Text(s.name).font(.title3.weight(now ? .bold : .medium))
                if model.prefs.notifyIqama, !(s == .dhuhr && Notifier.friday(m.today[s], tz)) {
                    Text(verbatim: tr("الإقامة \(Fmt.time(m.today[s].addingTimeInterval(60 * Double(model.prefs.iqama[s.rawValue])), tz))")).font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            if now { Text(tr("الآن")).font(.caption.weight(.semibold)).foregroundStyle(s.stone.tint) }
            Spacer()
            Text(Fmt.time(m.today[s], tz)).font(.system(.title2, design: .rounded).weight(.semibold)).monospacedDigit().foregroundStyle(now ? s.stone.tint : .white)
            Text(Fmt.ampm(m.today[s], tz)).font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
        .listRowBackground(now ? s.stone.tint.opacity(0.13) : Color.white.opacity(0.06))
    }
}

struct QiblaView: View {
    @EnvironmentObject var model: AppModel
    @State private var turn = 0.0
    @State private var aligned = false

    private var bearing: Double { QiblaMath.direction(model.prefs.place) }
    private var heading: Double { model.heading ?? (RootView.shot == "qibla" ? 210 : 0) }
    private var delta: Double { var d = (bearing - heading).truncatingRemainder(dividingBy: 360); if d > 180 { d -= 360 }; if d < -180 { d += 360 }; return d }

    var body: some View {
        VStack(spacing: 34) {
            Spacer(minLength: 0)
            ZStack {
                // قرص الاتجاهات يلف مع الجوال
                ZStack {
                    ForEach(0..<72, id: \.self) { i in
                        Capsule().fill(.white.opacity(i % 18 == 0 ? 0.9 : (i % 6 == 0 ? 0.4 : 0.16))).frame(width: i % 18 == 0 ? 2.5 : 1.5, height: i % 6 == 0 ? 14 : 8).offset(y: -148).rotationEffect(.degrees(Double(i) * 5))
                    }
                    ForEach(Array([tr("شمال"), tr("شرق"), tr("جنوب"), tr("غرب")].enumerated()), id: \.offset) { i, t in
                        Text(t).font(.footnote.weight(.semibold)).foregroundStyle(i == 0 ? .white : .secondary).rotationEffect(.degrees(-Double(i) * 90 + turn)).offset(y: -120).rotationEffect(.degrees(Double(i) * 90))
                    }
                    GemIcon(stone: aligned ? .turquoise : model.stone, lit: true, size: 92).rotationEffect(.degrees(-bearing + turn)).offset(y: -148).rotationEffect(.degrees(bearing))
                }
                .rotationEffect(.degrees(-turn))
                Image(systemName: "location.north.fill").font(.system(size: 54, weight: .medium)).foregroundStyle(aligned ? Stone.turquoise.tint : .white)
            }
            .environment(\.layoutDirection, .leftToRight)
            .frame(width: 340, height: 360)
            .accessibilityElement().accessibilityLabel(tr("بوصلة القبلة")).accessibilityValue(message)
            VStack(spacing: 8) {
                Text(message).font(.title2.bold()).foregroundStyle(aligned ? Stone.turquoise.tint : .white).multilineTextAlignment(.center)
                Text(tr("من \(model.prefs.place.title): \(Int(bearing.rounded()))° من الشمال")).font(.subheadline).foregroundStyle(.secondary)
                if model.headingWeak { Text(tr("البوصلة تحتاج معايرة: حرّك الجوال على شكل ∞ وابعده عن المعادن.")).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.top, 6) }
            }
            .padding(.horizontal, 30)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Backdrop(stone: aligned ? .turquoise : model.stone, center: .center))
        .navigationTitle(tr("القبلة")).navigationBarTitleDisplayMode(.inline)
        .onAppear { turn = heading; model.startCompass(); if !model.prefs.placeChosen { model.locate() } }
        .onDisappear { model.stopCompass() }
        .onChange(of: model.heading) { h in
            guard let h else { return }
            // أقصر لفّة، بدون قفزة عند 360
            var d = (h - turn).truncatingRemainder(dividingBy: 360); if d > 180 { d -= 360 }; if d < -180 { d += 360 }
            withAnimation(.easeOut(duration: 0.18)) { turn += d }
            let a = abs(delta) < 4
            if a != aligned { withAnimation(.easeInOut(duration: 0.3)) { aligned = a }; if a { Feel.shared.done(model.prefs) } }
        }
    }
    private var message: String {
        if !model.hasCompass && RootView.shot == nil { return tr("هذا الجهاز ما فيه بوصلة") }
        if aligned { return tr("أنت باتجاه القبلة") }
        return delta > 0 ? tr("لف يمين \(Int(abs(delta).rounded()))°") : tr("لف يسار \(Int(abs(delta).rounded()))°")
    }
}
