import SwiftUI
import WidgetKit

struct MomentWidgets: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: SharedStore.widgetKind,
                               intent: CountdownConfiguration.self,
                               provider: CountdownProvider()) { entry in
            CountdownWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackdrop(entry: entry) }
        }
        .configurationDisplayName("Тот самый момент")
        .description("Задайте дату или выберите событие.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

private struct CountdownWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    let entry: CountdownEntry

    var body: some View {
        CountdownWidgetFace(entry: entry, family: family, showsBackground: showsBackground)
            .widgetURL(destination)
    }

    private var destination: URL? {
        guard let event = entry.event, !entry.manual else { return URL(string: "moment://widgets") }
        return URL(string: "moment://event/\(event.id.uuidString)")
    }
}
