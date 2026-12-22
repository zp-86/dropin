import Foundation

public struct NearbySelection: Equatable, Sendable {
    public let rinks: [Rink]
    public let radius: Double?
    public let nextStep: Int?
    public let nextRadius: Double?
    public let nextCount: Int
}

public enum Nearby {
    public static let radii: [Double] = [5, 8, 12, 18, 30]
    static let rareLimit = 12

    public static func select(
        from rinks: [Rink], origin: Coordinate, family: String, favourites: Set<Int>, step: Int, minimum: Int = 8
    ) -> NearbySelection {
        let pool = rinks.filter(\.publishesSchedule).map { (rink: $0, distance: $0.kilometres(from: origin)) }
        let advertisers = Set(pool.filter { $0.rink.advertises(family: family) }.map(\.rink.id))
        let always = favourites.union(advertisers.count <= rareLimit ? advertisers : [])

        func chosen(_ index: Int) -> [Rink] {
            let limit = index < radii.count ? radii[index] : .infinity
            return pool.filter { $0.distance <= limit || always.contains($0.rink.id) }.map(\.rink)
        }

        let base = radii.firstIndex { radius in
            pool.filter { $0.distance <= radius }.count >= min(minimum, pool.count)
        } ?? radii.count
        let index = min(base + max(0, step), radii.count)
        let current = chosen(index)
        let next = (index + 1..<radii.count + 2).first { $0 <= radii.count && chosen($0).count > current.count }
        return NearbySelection(
            rinks: current,
            radius: index < radii.count ? radii[index] : nil,
            nextStep: next.map { $0 - base },
            nextRadius: next.flatMap { $0 < radii.count ? radii[$0] : nil },
            nextCount: next.map { chosen($0).count - current.count } ?? 0
        )
    }
}

public enum RinkStatus: Equatable, Sendable {
    case open
    case notice(RinkAlert)
    case partlyClosed(RinkAlert)
    case closed(RinkAlert)

    public init(rink: Rink, alerts: [RinkAlert], knownPads: Set<String> = []) {
        let closures = alerts.filter(\.isClosed)
        if let closure = closures.first {
            let pads = max(1, rink.surfaces.count, knownPads.count)
            self = Set(closures.map(\.assetID)).count >= pads ? .closed(closure) : .partlyClosed(closure)
        } else if let alert = alerts.first {
            self = .notice(alert)
        } else {
            self = .open
        }
    }

    public var isClosed: Bool {
        if case .closed = self { return true }
        return false
    }

    public var alert: RinkAlert? {
        switch self {
        case .open: nil
        case .notice(let alert), .partlyClosed(let alert), .closed(let alert): alert
        }
    }
}

public enum LanePacker {
    public static func pack(_ sessions: [Session]) -> [[Session]] {
        var lanes: [[Session]] = []
        for session in sessions.sorted(by: { ($0.start, $0.end) < ($1.start, $1.end) }) {
            if let index = lanes.firstIndex(where: { ($0.last?.end ?? 0) <= session.start }) {
                lanes[index].append(session)
            } else {
                lanes.append([session])
            }
        }
        return lanes
    }
}

public struct OpenGap: Hashable, Identifiable, Sendable {
    public let start: Int
    public let next: Session
    public var end: Int { next.start }
    public var id: String { next.id }

    public static func find(in sessions: [Session], from opening: Int) -> [OpenGap] {
        var gaps: [OpenGap] = []
        var cursor = opening
        for session in sessions.filter({ !$0.isCancelled }).sorted(by: { ($0.start, $0.end) < ($1.start, $1.end) }) {
            if session.start > cursor { gaps.append(OpenGap(start: cursor, next: session)) }
            cursor = max(cursor, session.end)
        }
        return gaps
    }
}
