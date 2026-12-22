import SwiftUI
import WatchKitchen
import WatchUI
import WidgetKit

/// Opens KeepFresh from the watch face.
struct LauncherWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: WidgetKind.launcher,
            provider: KitchenTimeline { _ in [] })
        { _ in
            LauncherView().widgetURL(KitchenLink.today.url)
        }
        .configurationDisplayName("KeepFresh")
        .description("Opens KeepFresh.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner])
    }
}

private struct LauncherView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .accessoryCorner {
                AvocadoMark().widgetLabel {
                    Text("KeepFresh").foregroundStyle(Color.watchGood)
                }
            } else {
                ZStack {
                    BlueCircle()
                    AvocadoMark().padding(8)
                }
            }
        }
        .containerBackground(.clear, for: .widget)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Open KeepFresh")
    }
}
