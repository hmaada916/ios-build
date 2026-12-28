import SwiftUI

/// ودجت شاشة القفل: جرّب الشكل على شاشة قفل مصغّرة قبل ما تضيفه
struct LockGuide: View {
    @EnvironmentObject private var model: AppModel
    @State private var wide = LockFace.dateNext
    @State private var round = LockFace.moon
    private var data: LockData? { LockData(model.now, place: model.prefs.place, method: model.prefs.method, hanafi: model.prefs.hanafi, still: AppModel.fixedNow != nil) }

    var body: some View {
        ScrollViewReader { roll in
            ScrollView {
                if let d = data {
                    VStack(alignment: .leading, spacing: 28) {
                        phone(d).id("top")
                        steps
                        ForEach(LockFace.allCases) { f in
                            VStack(alignment: .leading, spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) { Text(f.title).font(.headline); Text(f.about).font(.footnote).foregroundStyle(.secondary) }
                                HStack(spacing: 14) {
                                    if f.wide { card(f, d, false, roll) }
                                    if f.round { card(f, d, true, roll) }
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                    }
                    .padding(20)
                }
            }
        }
        .background(Backdrop(stone: .lapis, center: .top, strength: 1.2))
    }

    private func card(_ f: LockFace, _ d: LockData, _ r: Bool, _ roll: ScrollViewProxy) -> some View {
        let on = r ? round == f : wide == f
        return Button {
            UISelectionFeedbackGenerator().selectionChanged()
            withAnimation(.easeOut(duration: 0.3)) { if r { round = f } else { wide = f }; roll.scrollTo("top", anchor: .top) }
        } label: {
            LockView(face: f, d: d, round: r).frame(width: r ? 72 : 160, height: 72).padding(6)
                .background(LinearGradient(colors: [.white.opacity(0.13), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Stone.lapis.tint.opacity(on ? 0.9 : 0), lineWidth: 1.5))
        }
        .buttonStyle(Press()).accessibilityLabel("\(f.title)\(r ? tr("، دائري") : "")").accessibilityIdentifier("lock-\(f.rawValue)\(r ? "-round" : "")").accessibilityAddTraits(on ? .isSelected : [])
    }

    /// شاشة قفل مصغّرة: الساعة وتحتها اللي اخترته
    private func phone(_ d: LockData) -> some View {
        VStack(spacing: 0) {
            Text(verbatim: "\(Fmt.weekday(d.now, d.tz)) \(Fmt.dayMonth(d.now))").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white.opacity(0.9)).padding(.top, 30)
            Text(verbatim: Fmt.time(d.now, d.tz)).font(.system(size: 88, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(LinearGradient(colors: [.white, .white.opacity(0.72)], startPoint: .top, endPoint: .bottom)).lineLimit(1).minimumScaleFactor(0.6)
            HStack(spacing: 18) {
                LockView(face: round, d: d, round: true).frame(width: 72, height: 72).id(round).transition(.opacity)
                LockView(face: wide, d: d).frame(width: 160, height: 72).id(wide).transition(.opacity)
            }
            .padding(.top, 2).padding(.bottom, 34)
        }
        .frame(maxWidth: .infinity)
        .background {
            ZStack { Color.black; RadialGradient(colors: [Stone.lapis.tint.opacity(0.5), Stone.lapis.night, .black], center: UnitPoint(x: 0.5, y: 1.15), startRadius: 0, endRadius: 330) }
                .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 34, style: .continuous).strokeBorder(.white.opacity(0.16), lineWidth: 1))
        }
        .accessibilityElement(children: .combine).accessibilityLabel(tr("معاينة: \(wide.title)، و\(round.title)"))
    }
    private var steps: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(Array([tr("اضغط مطوّلًا على شاشة القفل، ثم «تخصيص»."), tr("اختر شاشة القفل، واضغط المستطيل اللي تحت الساعة."), tr("اختر «نَظْم»، واسحب للشكل اللي تبيه.")].enumerated()), id: \.offset) { i, s in
                HStack(alignment: .firstTextBaseline, spacing: 10) { Text("\(i + 1)").font(.subheadline.bold()).foregroundStyle(Stone.lapis.tint).frame(width: 14); Text(s).font(.subheadline) }
            }
            if #available(iOS 17, *) { Text(tr("أشكال التاريخ تقدر تخليها ميلادي: اضغطها وأنت تخصّص.")).font(.footnote).foregroundStyle(.secondary).padding(.top, 2) }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).panel()
    }
}
