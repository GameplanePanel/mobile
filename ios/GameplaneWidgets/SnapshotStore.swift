import Foundation

// What the Dart side of the app writes for the widgets, read from the App
// Group shared with the app. The widgets only read it and lay it out (FR-033);
// see specs.md, Widgets, for the contract. The keys are the ones of
// `lib/features/widgets/widget_storage.dart`.

let gameplaneAppGroup = "group.io.gameplane.gameplane"

/// One server of a snapshot; the texts are already in the app language.
struct ServerEntry: Hashable {
    let cluster: String
    let namespace: String
    let name: String
    let game: String
    let initials: String
    let state: String
    let stateLabel: String
    let playersLabel: String
    let playersShort: String
    let description: String

    /// Id of the server in the widget's "Edit Widget" choices.
    var entityId: String { [cluster, namespace, name].joined(separator: "\u{1F}") }
}

/// The data of one panel: `ok`, `sign_in`, `no_access` or `unreachable`.
struct PanelSnapshot {
    let host: String
    let status: String
    let fetchedAt: Date?
    let servers: [ServerEntry]
    let noAccess: [(cluster: String, namespace: String)]

    /// The user lost the rights to see the namespace (not deleted).
    func withheld(cluster: String, namespace: String) -> Bool {
        noAccess.contains { $0.cluster == cluster && ($0.namespace.isEmpty || $0.namespace == namespace) }
    }
}

struct PanelRef: Hashable {
    let id: String
    let host: String
}

/// The texts of the widgets in the app language. Until the app has written
/// them (a widget added before its first start) English defaults are used.
struct WidgetStrings {
    let map: [String: String]

    private static let defaults: [String: String] = [
        "updated": "Updated {time}",
        "dataFrom": "Data from {time}",
        "fromTime": "From {time}",
        "cannotReach": "Cannot reach the panel",
        "signInTitle": "Sign in",
        "signInBody": "Open Gameplane to sign in",
        "noAccessTitle": "No access",
        "noAccessBody": "You can no longer see this server",
        "goneTitle": "Server is gone",
        "goneBody": "Tap to pick another",
        "noDataTitle": "Nothing to show yet",
        "noDataBody": "Open Gameplane to load your servers",
        "listTitle": "My servers",
        "empty": "No servers yet",
        "more": "{shown} of {total} servers",
    ]

    subscript(key: String) -> String { map[key] ?? WidgetStrings.defaults[key] ?? "" }

    /// [key]'s text with `{time}` replaced by the phone's short time of [date].
    func withTime(_ key: String, _ date: Date?) -> String {
        let time = date.map { $0.formatted(date: .omitted, time: .shortened) } ?? ""
        return self[key].replacingOccurrences(of: "{time}", with: time)
    }
}

enum SnapshotStore {
    private static var defaults: UserDefaults? { UserDefaults(suiteName: gameplaneAppGroup) }

    private static func object(_ key: String) -> [String: Any]? {
        guard let text = defaults?.string(forKey: key), let data = text.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static func array(_ key: String) -> [[String: Any]]? {
        guard let text = defaults?.string(forKey: key), let data = text.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]]
    }

    static func strings() -> WidgetStrings {
        var map: [String: String] = [:]
        for (key, value) in object("gameplane_widget_strings") ?? [:] {
            if let text = value as? String { map[key] = text }
        }
        return WidgetStrings(map: map)
    }

    /// The panels on the phone, as the app listed them last.
    static func panels() -> [PanelRef] {
        (array("gameplane_widget_panels") ?? []).compactMap { entry in
            guard let id = entry["id"] as? String else { return nil }
            return PanelRef(id: id, host: entry["host"] as? String ?? id)
        }
    }

    /// Whether the app lists [panelId] (false once it was removed).
    static func panelKnown(_ panelId: String) -> Bool {
        guard let list = array("gameplane_widget_panels") else { return true }
        return list.contains { ($0["id"] as? String) == panelId }
    }

    static func snapshot(panelId: String) -> PanelSnapshot? {
        guard let json = object("gameplane_widget_snapshot_\(panelId)") else { return nil }
        let servers: [ServerEntry] = (json["servers"] as? [[String: Any]] ?? []).map { s in
            func text(_ key: String) -> String { s[key] as? String ?? "" }
            return ServerEntry(
                cluster: text("cluster"),
                namespace: text("namespace"),
                name: text("name"),
                game: text("game"),
                initials: text("initials"),
                state: text("state"),
                stateLabel: text("stateLabel"),
                playersLabel: text("playersLabel"),
                playersShort: text("playersShort"),
                description: text("description")
            )
        }
        let gaps = (json["noAccess"] as? [[String: Any]] ?? []).map {
            (cluster: $0["cluster"] as? String ?? "", namespace: $0["namespace"] as? String ?? "")
        }
        var fetched: Date?
        if let millis = json["fetchedAt"] as? NSNumber {
            fetched = Date(timeIntervalSince1970: millis.doubleValue / 1000)
        }
        return PanelSnapshot(
            host: json["host"] as? String ?? "",
            status: json["status"] as? String ?? "",
            fetchedAt: fetched,
            servers: servers,
            noAccess: gaps
        )
    }

    /// The servers of [panelId] for the "Edit Widget" sheet.
    static func servers(panelId: String) -> [ServerEntry] {
        snapshot(panelId: panelId)?.servers ?? []
    }
}
