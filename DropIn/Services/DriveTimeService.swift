import CoreLocation
import MapKit
import RinkData

final class DriveTimeService {
    private static let lifetime: TimeInterval = 6 * 3600
    private static let requestsPerMinute = 40

    private let cache = DiskCache()
    private var recent: [Date] = []

    func minutes(from origin: Coordinate, to rinks: [Rink]) async -> [Int: Int] {
        let key = String(format: "drive-%.3f_%.3f", origin.latitude, origin.longitude)
        var known: [Int: Int] = [:]
        if let saved = await cache.read(key, as: [Int: Int].self), saved.isFresh(for: Self.lifetime, now: .now) {
            known = saved.value
        }
        recent.removeAll { $0.timeIntervalSinceNow < -60 }
        let wanted = rinks.filter { known[$0.id] == nil }.prefix(max(0, Self.requestsPerMinute - recent.count))
        guard !wanted.isEmpty else { return known }

        recent += wanted.map { _ in Date.now }
        var queue = wanted.makeIterator()
        await withTaskGroup(of: (Int, Int?).self) { group in
            for _ in 0..<4 {
                guard let rink = queue.next() else { break }
                group.addTask { (rink.id, await Self.minutes(from: origin, to: rink)) }
            }
            while let (id, minutes) = await group.next() {
                if let minutes { known[id] = minutes }
                guard let rink = queue.next() else { continue }
                group.addTask { (rink.id, await Self.minutes(from: origin, to: rink)) }
            }
        }
        if !known.isEmpty { await cache.write(known, for: key, at: .now) }
        return known
    }

    private static func minutes(from origin: Coordinate, to rink: Rink) async -> Int? {
        let request = MKDirections.Request()
        request.source = MKMapItem(origin)
        request.destination = MKMapItem(rink.coordinate)
        request.transportType = .automobile
        guard let response = try? await MKDirections(request: request).calculateETA() else { return nil }
        return max(1, Int((response.expectedTravelTime / 60).rounded()))
    }
}

extension MKMapItem {
    convenience init(_ coordinate: Coordinate) {
        self.init(location: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude), address: nil)
    }

    static func openDirections(to rink: Rink) {
        let item = MKMapItem(rink.coordinate)
        item.name = rink.name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }
}
