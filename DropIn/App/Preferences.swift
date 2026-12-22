import Foundation
import RinkData

struct StartPoint: Codable, Hashable {
    enum Kind: String, Codable {
        case device, place
    }

    let kind: Kind
    let name: String
    let coordinate: Coordinate

    static let cityHall = StartPoint(kind: .place, name: "City Hall", coordinate: .cityHall)
}

enum Preferences {
    enum Key: String {
        case startPoint, favourites, scheduleFilter, findFilter
    }

    static func load<Value: Decodable>(_ key: Key) -> Value? {
        UserDefaults.standard.data(forKey: key.rawValue).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    static func save(_ value: some Encodable, for key: Key) {
        UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: key.rawValue)
    }
}
