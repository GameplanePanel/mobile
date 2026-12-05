import SwiftUI
import WidgetKit

/// How often the widgets ask WidgetKit for a new timeline (FR-031): the app
/// asks for a refresh of the data every 30 minutes and iOS decides when the
/// widget is reloaded; the widget always shows the time of its data.
private let reloadInterval: TimeInterval = 30 * 60

struct WidgetEntry: TimelineEntry {
    let date: Date
    let content: WidgetContent
}

struct ServerProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> WidgetEntry {
        WidgetEntry(date: Date(), content: .placeholder)
    }

    private func content(_ configuration: ServerWidgetIntent) -> WidgetContent {
        let server = configuration.server.map { (cluster: $0.cluster, namespace: $0.namespace, name: $0.serverName) }
        return WidgetContent.load(panelId: configuration.panel?.id, server: server, list: false)
    }

    func snapshot(for configuration: ServerWidgetIntent, in context: Context) async -> WidgetEntry {
        WidgetEntry(date: Date(), content: context.isPreview ? .placeholder : content(configuration))
    }

    func timeline(for configuration: ServerWidgetIntent, in context: Context) async -> Timeline<WidgetEntry> {
        let now = Date()
        return Timeline(
            entries: [WidgetEntry(date: now, content: content(configuration))],
            policy: .after(now.addingTimeInterval(reloadInterval))
        )
    }
}

struct ServersProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> WidgetEntry {
        WidgetEntry(date: Date(), content: .placeholder)
    }

    private func content(_ configuration: ServersWidgetIntent) -> WidgetContent {
        WidgetContent.load(panelId: configuration.panel?.id, server: nil, list: true)
    }

    func snapshot(for configuration: ServersWidgetIntent, in context: Context) async -> WidgetEntry {
        WidgetEntry(date: Date(), content: context.isPreview ? .placeholder : content(configuration))
    }

    func timeline(for configuration: ServersWidgetIntent, in context: Context) async -> Timeline<WidgetEntry> {
        let now = Date()
        return Timeline(
            entries: [WidgetEntry(date: now, content: content(configuration))],
            policy: .after(now.addingTimeInterval(reloadInterval))
        )
    }
}

private struct EntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WidgetEntry

    var body: some View {
        WidgetBody(content: entry.content, family: family)
    }
}

/// One server: state and players (small, medium).
struct GameplaneServerWidget: Widget {
    let kind = "GameplaneServerWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: ServerWidgetIntent.self, provider: ServerProvider()) { entry in
            EntryView(entry: entry)
        }
        .configurationDisplayName("Server")
        .description("State and players of one server.")
        .supportedFamilies([.systemSmall, .systemMedium])
        // The small widget is not offered in StandBy, which shows widgets on
        // a locked, charging phone.
        .disfavoredLocations([.standBy], for: [.systemSmall])
    }
}

/// The user's servers with their state (medium, large).
struct GameplaneServersWidget: Widget {
    let kind = "GameplaneServersWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: ServersWidgetIntent.self, provider: ServersProvider()) { entry in
            EntryView(entry: entry)
        }
        .configurationDisplayName("My servers")
        .description("A short list of your servers with their state.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

@main
struct GameplaneWidgetBundle: WidgetBundle {
    var body: some Widget {
        GameplaneServerWidget()
        GameplaneServersWidget()
    }
}
