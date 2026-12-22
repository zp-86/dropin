import CoreLocation
import RinkData

enum LocatorError: Error {
    case denied, unavailable
}

final class Locator: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting: CheckedContinuation<Coordinate, Error>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    var isAuthorized: Bool {
        manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways
    }

    func locate() async throws -> Coordinate {
        guard waiting == nil else { throw LocatorError.unavailable }
        return try await withCheckedThrowingContinuation { continuation in
            waiting = continuation
            advance()
        }
    }

    private func advance() {
        guard waiting != nil else { return }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
        default: finish(.failure(LocatorError.denied))
        }
    }

    private func finish(_ result: Result<Coordinate, Error>) {
        waiting?.resume(with: result)
        waiting = nil
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager.authorizationStatus != .notDetermined else { return }
        advance()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        finish(.success(Coordinate(
            latitude: location.coordinate.latitude, longitude: location.coordinate.longitude
        )))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(.failure(LocatorError.unavailable))
    }
}
