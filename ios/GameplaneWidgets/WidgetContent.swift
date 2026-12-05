import Foundation

/// What a widget shows once its configuration and the snapshots are read.
/// The same decisions as the Android renderer (specs.md, Widgets): a missing
/// server is "gone" (or "no access" when the panel withheld its namespace),
/// never another server.
enum WidgetContent {
    case message(icon: String, title: String, body: String, link: URL?)
    case server(ServerEntry, host: String, fetchedAt: Date, stale: Bool, link: URL?, strings: WidgetStrings)
    case list([ServerEntry], host: String, fetchedAt: Date, stale: Bool, link: URL?, strings: WidgetStrings)

    static let placeholder = WidgetContent.server(
        ServerEntry(
            cluster: "", namespace: "", name: "mc-survival", game: "Minecraft Java", initials: "MC",
            state: "running", stateLabel: "Running", playersLabel: "14/20 players", playersShort: "14/20",
            description: "mc-survival"
        ),
        host: "homelab.example.net", fetchedAt: Date(), stale: false, link: nil, strings: WidgetStrings(map: [:])
    )

    private static func url(_ path: String, _ items: [URLQueryItem]) -> URL? {
        var parts = URLComponents()
        parts.scheme = "gameplane"
        parts.host = "widget"
        parts.path = "/" + path
        // The bare "homeWidget" item is how the home_widget plugin tells a
        // widget tap from any other link.
        parts.queryItems = items + [URLQueryItem(name: "homeWidget", value: nil)]
        return parts.url
    }

    /// The address a tap opens in the app: the panel's server list.
    static func listLink(_ panelId: String) -> URL? {
        url("servers", [URLQueryItem(name: "panel", value: panelId)])
    }

    /// The address a tap opens in the app: one server.
    static func serverLink(_ panelId: String, _ s: ServerEntry) -> URL? {
        url("server", [
            URLQueryItem(name: "panel", value: panelId),
            URLQueryItem(name: "cluster", value: s.cluster),
            URLQueryItem(name: "namespace", value: s.namespace),
            URLQueryItem(name: "name", value: s.name),
        ])
    }

    /// A widget with no panel chosen yet.
    static func notConfigured(_ strings: WidgetStrings) -> WidgetContent {
        .message(icon: "server.rack", title: strings["noDataTitle"], body: strings["noDataBody"], link: nil)
    }

    /// The content of a widget for [panelId] showing [server] (nil: the list).
    static func load(
        panelId: String?, server: (cluster: String, namespace: String, name: String)?, list: Bool
    ) -> WidgetContent {
        let strings = SnapshotStore.strings()
        guard let panelId = panelId else { return notConfigured(strings) }
        guard SnapshotStore.panelKnown(panelId) else {
            // The panel was removed from the phone: no server data stays.
            return .message(icon: "lock", title: strings["signInTitle"], body: strings["signInBody"], link: nil)
        }
        let tap = listLink(panelId)
        guard let snapshot = SnapshotStore.snapshot(panelId: panelId) else {
            return .message(icon: "server.rack", title: strings["noDataTitle"], body: strings["noDataBody"], link: tap)
        }
        switch snapshot.status {
        case "sign_in":
            return .message(icon: "lock", title: strings["signInTitle"], body: strings["signInBody"], link: tap)
        case "no_access":
            return .message(icon: "eye", title: strings["noAccessTitle"], body: strings["noAccessBody"], link: tap)
        default:
            break
        }
        let stale = snapshot.status == "unreachable"
        guard let fetched = snapshot.fetchedAt else {
            return .message(
                icon: "wifi.slash",
                title: strings[stale ? "cannotReach" : "noDataTitle"],
                body: strings["noDataBody"],
                link: tap
            )
        }
        if list {
            return .list(snapshot.servers, host: snapshot.host, fetchedAt: fetched, stale: stale, link: tap, strings: strings)
        }
        guard let wanted = server,
            let found = snapshot.servers.first(where: {
                $0.cluster == wanted.cluster && $0.namespace == wanted.namespace && $0.name == wanted.name
            })
        else {
            if let wanted = server, snapshot.withheld(cluster: wanted.cluster, namespace: wanted.namespace) {
                return .message(icon: "eye", title: strings["noAccessTitle"], body: strings["noAccessBody"], link: tap)
            }
            return .message(icon: "server.rack", title: strings["goneTitle"], body: strings["goneBody"], link: tap)
        }
        return .server(
            found, host: snapshot.host, fetchedAt: fetched, stale: stale,
            link: serverLink(panelId, found), strings: strings
        )
    }
}
