import AppIntents
import WidgetKit

// The "Edit Widget" choices (design "Widget setup / iOS Edit Widget sheet"):
// the app supplies the panels and the servers through the snapshots it
// writes to the App Group. Nothing runs on a server from a widget (FR-033):
// these intents only choose what to display.

struct PanelEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Panel"
    static let defaultQuery = PanelQuery()

    let id: String
    let host: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(host)") }
}

struct PanelQuery: EntityQuery {
    private func all() -> [PanelEntity] {
        SnapshotStore.panels().map { PanelEntity(id: $0.id, host: $0.host) }
    }

    func entities(for identifiers: [String]) async throws -> [PanelEntity] {
        all().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [PanelEntity] { all() }

    func defaultResult() async -> PanelEntity? { all().first }
}

struct ServerEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Server"
    static let defaultQuery = ServerQuery()

    /// `cluster`, `namespace` and `name`, joined by the unit separator.
    let id: String
    let name: String
    let game: String

    var cluster: String { part(0) }
    var namespace: String { part(1) }
    var serverName: String { part(2) }

    private func part(_ index: Int) -> String {
        let parts = id.components(separatedBy: "\u{1F}")
        return index < parts.count ? parts[index] : ""
    }

    var displayRepresentation: DisplayRepresentation {
        game.isEmpty
            ? DisplayRepresentation(title: "\(name)")
            : DisplayRepresentation(title: "\(name)", subtitle: "\(game)")
    }

    init(id: String, name: String, game: String) {
        self.id = id
        self.name = name
        self.game = game
    }

    init(_ entry: ServerEntry) {
        id = entry.entityId
        name = entry.name
        game = entry.game
    }
}

struct ServerQuery: EntityQuery {
    @IntentParameterDependency<ServerWidgetIntent>(\.$panel)
    var intent

    private func all() -> [ServerEntity] {
        guard let panel = intent?.panel else { return [] }
        return SnapshotStore.servers(panelId: panel.id).map(ServerEntity.init)
    }

    /// Built from the identifier alone: a server that is hidden from the
    /// account now still resolves, and the widget then says "No access"
    /// instead of treating the choice as gone.
    func entities(for identifiers: [String]) async throws -> [ServerEntity] {
        let known = Dictionary(all().map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return identifiers.compactMap { id in
            if let entity = known[id] { return entity }
            let parts = id.components(separatedBy: "\u{1F}")
            guard parts.count == 3, !parts[2].isEmpty else { return nil }
            return ServerEntity(id: id, name: parts[2], game: "")
        }
    }

    func suggestedEntities() async throws -> [ServerEntity] { all() }

    func defaultResult() async -> ServerEntity? { all().first }
}

/// Configuration of the "Server" widget: a panel, then one of its servers.
struct ServerWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Server"
    static let description = IntentDescription("State and players of one server.")

    @Parameter(title: "Panel")
    var panel: PanelEntity?

    @Parameter(title: "Server")
    var server: ServerEntity?
}

/// Configuration of the "My servers" widget: a panel.
struct ServersWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "My servers"
    static let description = IntentDescription("A short list of your servers with their state.")

    @Parameter(title: "Panel")
    var panel: PanelEntity?
}
