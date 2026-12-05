import SwiftUI
import WidgetKit

// The widget views (specs.md, Widgets). They only display: a tap opens the
// app on the server or the list through `widgetURL` (FR-032).

private extension Text {
    /// A text with `{time}` replaced by [date] in the phone's own time style.
    static func timed(_ template: String, _ date: Date) -> Text {
        let parts = template.components(separatedBy: "{time}")
        guard parts.count > 1 else { return Text(verbatim: template) }
        let tail = parts.dropFirst().joined(separator: "{time}")
        return Text("\(parts[0])\(date, style: .time)\(tail)")
    }
}

/// The game tile: initials on a soft rounded square.
private struct GameTile: View {
    let initials: String
    let size: CGFloat

    var body: some View {
        Text(initials)
            .font(.system(size: size * 0.38, weight: .bold))
            .foregroundStyle(GP.tileText)
            .frame(width: size, height: size)
            .background(GP.tileBackground, in: RoundedRectangle(cornerRadius: size * 0.3))
            .accessibilityHidden(true)
    }
}

/// The state pill: a dot and the state name on the state's soft colour.
private struct StateChip: View {
    let entry: ServerEntry
    let font: Font

    var body: some View {
        let look = StateLook.of(entry.state)
        HStack(spacing: 5) {
            Circle().fill(look.dot).frame(width: 8, height: 8)
            Text(entry.stateLabel).font(font).foregroundStyle(look.text).lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(look.chip, in: Capsule())
    }
}

private struct PlayersLine: View {
    let text: String
    let font: Font
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "person.2").imageScale(.small).foregroundStyle(GP.muted)
            Text(text).font(font).foregroundStyle(color).lineLimit(1)
        }
    }
}

/// "Updated 18:42", or the stale text in the warning colour.
private struct AgeLine: View {
    let strings: WidgetStrings
    let date: Date
    let stale: Bool
    let withReason: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: stale ? "wifi.slash" : "clock")
                .imageScale(.small)
                .foregroundStyle(stale ? GP.warningText : GP.muted)
            if stale {
                if withReason {
                    Text.timed("\(strings["dataFrom"]) \u{00B7} \(strings["cannotReach"])", date)
                        .font(.caption2).foregroundStyle(GP.warningText).lineLimit(1)
                } else {
                    Text.timed(strings["dataFrom"], date).font(.caption2).foregroundStyle(GP.warningText).lineLimit(1)
                }
            } else {
                Text.timed(strings["updated"], date).font(.caption2).foregroundStyle(GP.muted).lineLimit(1)
            }
        }
    }
}

private func ageDescription(_ strings: WidgetStrings, _ date: Date, _ stale: Bool) -> String {
    stale
        ? "\(strings.withTime("dataFrom", date)). \(strings["cannotReach"])"
        : strings.withTime("updated", date)
}

struct MessageView: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundStyle(GP.muted)
                .frame(width: 40, height: 40)
                .background(GP.tileBackground, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            Text(title).font(.headline).foregroundStyle(GP.foreground).lineLimit(1).minimumScaleFactor(0.8)
            Text(message).font(.footnote).foregroundStyle(GP.muted).multilineTextAlignment(.center).lineLimit(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

struct ServerSmallView: View {
    let entry: ServerEntry
    let fetchedAt: Date
    let stale: Bool
    let strings: WidgetStrings

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                GameTile(initials: entry.initials, size: 32)
                Spacer(minLength: 4)
                StateChip(entry: entry, font: .caption.weight(.medium))
            }
            Spacer(minLength: 4)
            Text(entry.name).font(.headline).foregroundStyle(GP.foreground).lineLimit(1).minimumScaleFactor(0.8)
            PlayersLine(text: entry.playersLabel, font: .footnote, color: GP.muted)
            if stale {
                Text(strings["cannotReach"]).font(.caption2).foregroundStyle(GP.warningText).lineLimit(1)
                    .padding(.top, 6)
            }
            AgeLine(strings: strings, date: fetchedAt, stale: stale, withReason: false)
                .padding(.top, stale ? 1 : 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.description). \(ageDescription(strings, fetchedAt, stale))")
    }
}

struct ServerMediumView: View {
    let entry: ServerEntry
    let host: String
    let fetchedAt: Date
    let stale: Bool
    let strings: WidgetStrings

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                GameTile(initials: entry.initials, size: 44)
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.name).font(.title3.weight(.semibold)).foregroundStyle(GP.foreground)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Text(entry.game.isEmpty ? host : "\(entry.game) \u{00B7} \(host)")
                        .font(.footnote).foregroundStyle(GP.muted).lineLimit(1)
                }
            }
            Spacer(minLength: 6)
            HStack(spacing: 12) {
                StateChip(entry: entry, font: .footnote.weight(.medium))
                PlayersLine(text: entry.playersLabel, font: .subheadline, color: GP.foreground)
            }
            Spacer(minLength: 6)
            AgeLine(strings: strings, date: fetchedAt, stale: stale, withReason: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.description). \(ageDescription(strings, fetchedAt, stale))")
    }
}

struct ServerListView: View {
    let servers: [ServerEntry]
    let host: String
    let fetchedAt: Date
    let stale: Bool
    let strings: WidgetStrings
    let family: WidgetFamily

    private var capacity: Int { family == .systemLarge ? 9 : 4 }

    private var shown: [ServerEntry] {
        let fits = min(capacity, 8)
        return servers.count <= fits ? servers : Array(servers.prefix(max(min(capacity - 1, 8), 1)))
    }

    private var spoken: String {
        var parts = ["\(strings["listTitle"]), \(host). \(ageDescription(strings, fetchedAt, stale))"]
        parts.append(contentsOf: shown.map { $0.description })
        if servers.count > shown.count { parts.append(more) }
        return parts.joined(separator: ". ")
    }

    private var more: String {
        strings["more"]
            .replacingOccurrences(of: "{shown}", with: "\(shown.count)")
            .replacingOccurrences(of: "{total}", with: "\(servers.count)")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(strings["listTitle"]).font(.headline).foregroundStyle(GP.foreground).lineLimit(1)
                Text(host).font(.caption).foregroundStyle(GP.muted).lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: stale ? "wifi.slash" : "clock").imageScale(.small)
                    .foregroundStyle(stale ? GP.warningText : GP.muted)
                if stale {
                    Text.timed(strings["fromTime"], fetchedAt).font(.caption).foregroundStyle(GP.warningText)
                } else {
                    Text(fetchedAt, style: .time).font(.caption).foregroundStyle(GP.muted)
                }
            }
            .padding(.bottom, 6)
            if servers.isEmpty {
                Text(strings["empty"]).font(.subheadline).foregroundStyle(GP.muted)
            }
            ForEach(shown, id: \.entityId) { s in
                let look = StateLook.of(s.state)
                HStack(spacing: 10) {
                    Circle().fill(look.dot).frame(width: 9, height: 9)
                    Text(s.name).font(.subheadline).foregroundStyle(GP.foreground).lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "person.2").imageScale(.small).foregroundStyle(GP.muted)
                    Text(s.playersShort).font(.footnote).foregroundStyle(GP.muted).lineLimit(1)
                    Text(s.stateLabel).font(.footnote.weight(.medium)).foregroundStyle(look.text).lineLimit(1)
                        .frame(minWidth: 60, alignment: .trailing)
                }
                .frame(minHeight: 24)
            }
            Spacer(minLength: 2)
            if servers.count > shown.count {
                Text(more).font(.caption).foregroundStyle(GP.muted).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}

/// The widget body for [content] at [family]; the system draws the surface
/// (`containerBackground`) in the colour of the phone's mode.
struct WidgetBody: View {
    let content: WidgetContent
    let family: WidgetFamily

    var body: some View {
        switch content {
        case let .message(icon, title, message, link):
            MessageView(icon: icon, title: title, message: message)
                .widgetURL(link)
                .privacySensitive()
                .containerBackground(GP.background, for: .widget)
        case let .server(entry, host, fetchedAt, stale, link, strings):
            Group {
                if family == .systemSmall {
                    ServerSmallView(entry: entry, fetchedAt: fetchedAt, stale: stale, strings: strings)
                } else {
                    ServerMediumView(entry: entry, host: host, fetchedAt: fetchedAt, stale: stale, strings: strings)
                }
            }
            .widgetURL(link)
            .privacySensitive()
            .containerBackground(GP.background, for: .widget)
        case let .list(servers, host, fetchedAt, stale, link, strings):
            ServerListView(
                servers: servers, host: host, fetchedAt: fetchedAt, stale: stale, strings: strings, family: family
            )
            .widgetURL(link)
            .privacySensitive()
            .containerBackground(GP.background, for: .widget)
        }
    }
}
