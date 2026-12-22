import Foundation

public enum Surface: String, CaseIterable, Codable, Sendable {
    case indoor, outdoorBoards, outdoorOpen, trail

    public init?(cityName: String) {
        let text = cityName.lowercased()
        if text.contains("trail") {
            self = .trail
        } else if text.contains("without boards") {
            self = .outdoorOpen
        } else if text.contains("with boards") {
            self = .outdoorBoards
        } else if text.contains("indoor") {
            self = .indoor
        } else {
            return nil
        }
    }

    public var label: String {
        switch self {
        case .indoor: "Indoor"
        case .outdoorBoards: "Outdoor, with boards"
        case .outdoorOpen: "Outdoor, no boards"
        case .trail: "Skating trail"
        }
    }

    public var shortLabel: String {
        switch self {
        case .indoor: "Indoor"
        case .outdoorBoards: "Boards"
        case .outdoorOpen: "No boards"
        case .trail: "Trail"
        }
    }
}

public struct Rink: Codable, Identifiable, Hashable, Sendable {
    public let id: Int
    public let name: String
    public let address: String
    public let latitude: Double
    public let longitude: Double
    public let isIndoor: Bool
    public let amenities: [String]
    public let advertised: [String]
    public var photo: String?
    public var surfaces: [Surface]

    public init(
        id: Int, name: String, address: String, latitude: Double, longitude: Double, isIndoor: Bool,
        amenities: [String] = [], advertised: [String] = [], photo: String? = nil, surfaces: [Surface] = []
    ) {
        self.id = id
        self.name = name
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
        self.isIndoor = isIndoor
        self.amenities = amenities
        self.advertised = advertised
        self.photo = photo
        self.surfaces = surfaces
    }

    public var publishesSchedule: Bool { !advertised.isEmpty }

    public var photoURL: URL? { photo.flatMap { URL(string: $0) } }

    public var cityPage: URL? {
        URL(string: "https://www.toronto.ca/explore-enjoy/parks-recreation/places-spaces/parks-and-recreation-facilities/location/?id=\(id)")
    }

    public func advertises(family: String) -> Bool {
        advertised.contains { Activity(cityName: $0).family == family }
    }

    public func kilometres(from coordinate: Coordinate) -> Double {
        coordinate.kilometres(to: Coordinate(latitude: latitude, longitude: longitude))
    }
}

public struct Coordinate: Codable, Hashable, Sendable {
    public let latitude: Double
    public let longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    public static let cityHall = Coordinate(latitude: 43.6534, longitude: -79.3839)

    public func kilometres(to other: Coordinate) -> Double {
        let radians = Double.pi / 180
        let deltaLatitude = (other.latitude - latitude) * radians
        let deltaLongitude = (other.longitude - longitude) * radians
        let a = pow(sin(deltaLatitude / 2), 2)
            + cos(latitude * radians) * cos(other.latitude * radians) * pow(sin(deltaLongitude / 2), 2)
        return 6371 * 2 * atan2(sqrt(a), sqrt(1 - a))
    }

    public func estimatedDriveMinutes(to other: Coordinate) -> Int {
        max(1, Int((3 + kilometres(to: other) * 1.35 / 30 * 60).rounded()))
    }
}

public struct Session: Codable, Hashable, Identifiable, Sendable {
    public let rinkID: Int
    public let day: Day
    public let start: Int
    public let end: Int
    public let activity: Activity
    public let ages: String
    public let pad: String?
    public var surface: Surface?
    public var isSurfaceInferred: Bool
    public let isCancelled: Bool

    public init(
        rinkID: Int, day: Day, start: Int, end: Int, activity: Activity, ages: String,
        pad: String? = nil, surface: Surface? = nil, isSurfaceInferred: Bool = false, isCancelled: Bool = false
    ) {
        self.rinkID = rinkID
        self.day = day
        self.start = start
        self.end = end
        self.activity = activity
        self.ages = ages
        self.pad = pad
        self.surface = surface
        self.isSurfaceInferred = isSurfaceInferred
        self.isCancelled = isCancelled
    }

    public var id: String {
        "\(rinkID)|\(day.key)|\(start)|\(end)|\(activity.title)|\(activity.isUnsupervised)|\(ages)|\(pad ?? "")"
    }

    public var ageLabel: String { AgeLabel.short(ages) }
    public var timeLabel: String { ClockTime.rangeLabel(start, end) }
    public var startDate: Date { day.date(atMinute: start) }
    public var endDate: Date { day.date(atMinute: end) }
    public func isRunning(atMinute minute: Int) -> Bool { start <= minute && minute < end }
}

public struct RinkAlert: Codable, Hashable, Identifiable, Sendable {
    public let rinkID: Int
    public let assetID: Int
    public let assetName: String
    public let posted: String
    public let reason: String?
    public let comments: String?
    public let isClosed: Bool

    public var id: String { "\(rinkID)-\(assetID)-\(posted)" }

    public var message: String {
        let detail = comments?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !detail.isEmpty, detail.filter({ !$0.isWhitespace }) != reason?.filter({ !$0.isWhitespace }) { return detail }
        return reason ?? (isClosed ? "Closed" : "Service alert")
    }

    public var postedDay: Day? { Day(key: posted) }
}

public struct RinkContact: Codable, Hashable, Sendable {
    public let phone: String?
}
