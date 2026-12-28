import SwiftUI
import WidgetKit

/// على وجه الساعة: نفس رسم ودجت شاشة القفل، وفوقها شكل للزاوية
@main
struct NazmWatchWidgets: WidgetBundle {
    var body: some Widget { Lock<IsNext>(); CornerNext(); Lock<IsCount>(); Lock<IsDateNext>(); Lock<IsAll>(); Lock<IsDate>(); Lock<IsAthkar>(); Lock<IsMoon>(); OpenBeads() }
}
/// الزاوية: أيقونة الوقت، وحولها الاسم والباقي
struct CornerNext: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "corner.next", provider: LockProvider()) { e in
            Group {
                if let d = e.data { Image(systemName: d.next.symbol).font(.title2).widgetLabel { Text(verbatim: "\(d.next.name) ") + Text(d.next.time, style: .timer) } } else { Image(systemName: "moon.stars.fill") }
            }
            .modifier(NoBack()).widgetURL(URL(string: "nazm://prayer"))
        }
        .configurationDisplayName(tr("الصلاة القادمة")).description(tr("وقت الصلاة القادمة، والباقي عليها.")).supportedFamilies([.accessoryCorner])
    }
}
struct OpenBeads: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "open.beads", provider: LockProvider()) { _ in
            ZStack { AccessoryWidgetBackground(); Image("amber-lit").resizable().padding(2) }.modifier(NoBack()).widgetURL(URL(string: "nazm://tasbih"))
        }
        .configurationDisplayName(tr("السبحة")).description(tr("تفتح السبحة على طول.")).supportedFamilies([.accessoryCircular, .accessoryCorner])
    }
}
