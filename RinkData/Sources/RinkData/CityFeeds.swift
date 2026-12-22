import Foundation

struct Lossy<Element: Decodable>: Decodable {
    let elements: [Element]

    private struct Skip: Decodable {}

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var result: [Element] = []
        while !container.isAtEnd {
            if let element = try? container.decode(Element.self) {
                result.append(element)
            } else {
                _ = try container.decode(Skip.self)
            }
        }
        elements = result
    }
}

public struct WeekFile: Codable, Hashable, Sendable {
    public let monday: Day
    public let file: String
    public let hasPrograms: Bool
}

public enum CityFeeds {
    public static func daily(_ data: Data, rinkID: Int) throws -> [Session] {
        struct Location: Decodable { let r: Lossy<Row>? }
        struct Row: Decodable {
            let c: String
            let d: String
            let t: String
            let f: String?
            let ft: String?
            let age: String?
        }
        let rows = try JSONDecoder().decode([Location].self, from: data).flatMap { $0.r?.elements ?? [] }
        return unique(rows.compactMap { row in
            guard let day = Day(key: row.d), let time = ClockTime.range(row.t) else { return nil }
            return Session(
                rinkID: rinkID, day: day, start: time.start, end: time.end,
                activity: Activity(cityName: row.c), ages: row.age ?? "",
                pad: row.f, surface: row.ft.flatMap(Surface.init(cityName:))
            )
        })
    }

    public static func week(_ data: Data, rinkID: Int, monday: Day) throws -> [Session] {
        struct Week: Decodable { let programs: Lossy<Program>? }
        struct Program: Decodable { let days: Lossy<Entry>? }
        struct Entry: Decodable {
            let title: String
            let age: String?
            let status: String?
            let times: Lossy<Slot>?
        }
        struct Slot: Decodable {
            let day: String
            let title: String
            let status: String?
        }
        guard !data.isEmpty else { return [] }
        let week = try JSONDecoder().decode(Week.self, from: data)
        let entries = (week.programs?.elements ?? []).flatMap { $0.days?.elements ?? [] }
        return unique(entries.flatMap { entry in
            (entry.times?.elements ?? []).compactMap { slot -> Session? in
                guard let offset = weekdays.firstIndex(of: slot.day.lowercased()),
                      let time = ClockTime.range(slot.title) else { return nil }
                return Session(
                    rinkID: rinkID, day: monday.adding(offset), start: time.start, end: time.end,
                    activity: Activity(cityName: entry.title), ages: entry.age ?? "",
                    isCancelled: isCancelled(entry.status) || isCancelled(slot.status)
                )
            }
        })
    }

    public static func weekFiles(_ data: Data) throws -> [WeekFile] {
        struct Info: Decodable { let weeks: Lossy<Week>? }
        struct Week: Decodable {
            let title: String
            let json: String
            let hasPrograms: String?
        }
        guard !data.isEmpty else { return [] }
        return try (JSONDecoder().decode(Info.self, from: data).weeks?.elements ?? []).compactMap { week in
            Day(key: week.title).map { WeekFile(monday: $0, file: week.json, hasPrograms: week.hasPrograms != "false") }
        }
    }

    public static func alerts(_ data: Data) throws -> [RinkAlert] {
        struct Feed: Decodable { let locations: [String: Lossy<Item>] }
        struct Item: Decodable {
            let LocationID: Int
            let AssetID: Int
            let PostedDate: String
            let AssetName: String
            let Reason: String?
            let Comments: String?
            let Status: Int
        }
        return try JSONDecoder().decode(Feed.self, from: data).locations.values
            .flatMap(\.elements)
            .filter { $0.Status == 0 || $0.Status == 2 }
            .map {
                RinkAlert(
                    rinkID: $0.LocationID, assetID: $0.AssetID, assetName: $0.AssetName, posted: $0.PostedDate,
                    reason: $0.Reason, comments: $0.Comments, isClosed: $0.Status == 0
                )
            }
            .sorted { $0.posted > $1.posted }
    }

    public static func rinks(_ data: Data, enriching bundled: [Rink]) throws -> [Rink] {
        struct Feed: Decodable { let features: Lossy<Feature> }
        struct Feature: Decodable { let attributes: Attributes }
        struct Attributes: Decodable {
            let location: String
            let locationid: Double
            let x: Double
            let y: Double
            let address: String?
            let amenities: String?
            let location_type: String?
            let activity_type: String?
        }
        let known = Dictionary(bundled.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return try JSONDecoder().decode(Feed.self, from: data).features.elements.map(\.attributes).map { item in
            let id = Int(item.locationid)
            let amenities = list(item.amenities)
            let isIndoor = item.location_type?.lowercased() == "indoor"
            let hasTrail = amenities.contains { $0.lowercased().contains("trail") }
            return Rink(
                id: id, name: item.location.trimmingCharacters(in: .whitespaces),
                address: item.address?.trimmingCharacters(in: .whitespaces) ?? "",
                latitude: item.y, longitude: item.x, isIndoor: isIndoor,
                amenities: amenities, advertised: list(item.activity_type),
                photo: known[id].map(\.photo) ?? "https://www.toronto.ca/ext/pfr/img/\(id)/rink.jpg",
                surfaces: known[id]?.surfaces ?? (isIndoor ? [.indoor] : []) + (hasTrail ? [.trail] : [])
            )
        }
    }

    public static func contact(_ data: Data) throws -> RinkContact {
        let contact = try JSONDecoder().decode(RinkContact.self, from: data)
        let phone = contact.phone?.trimmingCharacters(in: .whitespaces)
        return RinkContact(phone: phone?.isEmpty == true ? nil : phone)
    }

    private static let weekdays = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]

    private static func isCancelled(_ status: String?) -> Bool {
        status?.lowercased().contains("cancel") == true
    }

    private static func list(_ text: String?) -> [String] {
        (text ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private static func unique(_ sessions: [Session]) -> [Session] {
        var seen = Set<String>()
        return sessions.filter { seen.insert($0.id).inserted }
            .sorted { ($0.day, $0.start, $0.end, $0.id) < ($1.day, $1.start, $1.end, $1.id) }
    }
}
