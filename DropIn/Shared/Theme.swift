import RinkData
import SwiftUI

extension Color {
    static let card = Color(red: 0.110, green: 0.110, blue: 0.118)
    static let sheet = Color(red: 0.067, green: 0.067, blue: 0.075)
    static let muted = Color(red: 0.631, green: 0.631, blue: 0.651)
    static let faded = Color(red: 0.557, green: 0.557, blue: 0.576)
    static let past = Color(red: 0.086, green: 0.086, blue: 0.094)
    static let general = Color(red: 0.282, green: 0.282, blue: 0.290)
    static let closed = Color(red: 1.000, green: 0.541, blue: 0.502)
}

enum Metrics {
    static let margin: CGFloat = 20
    static let hourWidth: CGFloat = 84
}

struct PillStyle: ButtonStyle {
    var isSelected = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .foregroundStyle(isSelected ? Color.black : Color.white)
            .background(isSelected ? Color.white : Color.card, in: .capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(.capsule)
    }
}

struct RowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

extension Day {
    func title(relativeTo today: Day) -> String {
        if self == today { return "Today" }
        if self == today.adding(1) { return "Tomorrow" }
        return start.formatted(Self.style.weekday(.wide).month(.abbreviated).day())
    }

    func shortTitle(relativeTo today: Day) -> String {
        if self == today { return "Today" }
        return start.formatted(Self.style.weekday(.abbreviated).month(.abbreviated).day())
    }

    var weekdayName: String { start.formatted(Self.style.weekday(.abbreviated)) }
    var spoken: String { start.formatted(Self.style.weekday(.wide).month(.wide).day()) }

    private static var style: Date.FormatStyle {
        Date.FormatStyle(locale: Locale(identifier: "en_CA"), calendar: Toronto.calendar, timeZone: Toronto.timeZone)
    }
}

extension Rink {
    var surfaceSummary: String {
        if isIndoor { return "Indoor arena" }
        let rink = switch (surfaces.contains(.outdoorBoards), surfaces.contains(.outdoorOpen)) {
        case (true, true): "Outdoor ice, with and without boards"
        case (true, false): "Outdoor ice with boards"
        case (false, true): "Outdoor ice without boards"
        case (false, false): ""
        }
        guard surfaces.contains(.trail) else { return rink.isEmpty ? "Outdoor rink" : rink }
        return rink.isEmpty ? "Skating trail" : rink + ", skating trail"
    }

    func shortSurface(for sessions: [Session] = []) -> String {
        if isIndoor { return "indoor" }
        let used = Set(sessions.compactMap(\.surface))
        let ice = used.isEmpty ? Set(surfaces) : used
        switch (ice.contains(.outdoorBoards), ice.contains(.outdoorOpen)) {
        case (true, true): return "with and without boards"
        case (true, false): return "with boards"
        case (false, true): return "no boards"
        case (false, false): return ice.contains(.trail) ? "trail" : "outdoor"
        }
    }
}

extension Session {
    var place: String {
        guard let surface else { return "Outdoor" }
        return isSurfaceInferred ? "Usually " + surface.label.lowercased() : surface.label
    }

    var spoken: String {
        "\(activity.title), \(ageLabel), \(timeLabel), \(place)"
    }
}
