import CoreLocation
import Observation
import RinkData
import SwiftUI

enum DayState {
    case loading
    case loaded(DaySchedule)
    case unpublished
    case failed

    var sessions: [Session] {
        if case .loaded(let schedule) = self { return schedule.sessions }
        return []
    }
}

struct RinkDay: Hashable {
    let rinkID: Int
    let day: Day
}

@Observable
final class AppStore {
    private(set) var rinks = RinkRepository.bundledRinks()
    private(set) var alerts: [Int: [RinkAlert]] = [:]
    private(set) var states: [RinkDay: DayState] = [:]
    private(set) var driveMinutes: [Int: Int] = [:]
    private(set) var knownPads: [Int: Set<String>] = [:]
    private(set) var audiences: [String: Set<String>] = AppStore.listedAudiences
    private(set) var families = Activity.families
    private(set) var today = Day.today
    private(set) var isLocating = false
    private(set) var locationProblem: String?

    var startPoint: StartPoint {
        didSet {
            guard startPoint != oldValue else { return }
            Preferences.save(startPoint, for: .startPoint)
            driveMinutes = [:]
        }
    }

    var favourites: Set<Int> {
        didSet { Preferences.save(favourites, for: .favourites) }
    }

    var scheduleFilter: ActivityFilter {
        didSet { Preferences.save(scheduleFilter, for: .scheduleFilter) }
    }

    var findFilter: ActivityFilter {
        didSet { Preferences.save(findFilter, for: .findFilter) }
    }

    @ObservationIgnored private let repository = RinkRepository()
    @ObservationIgnored private let driveTimes = DriveTimeService()
    @ObservationIgnored private let locator = Locator()
    @ObservationIgnored private var hasStarted = false

    private static let listedAudiences = Dictionary(grouping: Activity.listedByCity, by: \.family)
        .mapValues { Set($0.map(\.audience)) }

    init() {
        startPoint = Preferences.load(.startPoint) ?? .cityHall
        favourites = Preferences.load(.favourites) ?? []
        scheduleFilter = Preferences.load(.scheduleFilter) ?? ActivityFilter()
        findFilter = Preferences.load(.findFilter) ?? ActivityFilter(audiences: ["Adult"])
    }

    func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        async let directory = repository.rinks()
        async let alertRefresh: Void = refreshAlerts()
        if startPoint.kind == .device, locator.isAuthorized { await useCurrentLocation() }
        rinks = await directory
        await alertRefresh
    }

    var horizon: [Day] {
        let last = today.monday.adding(27)
        return (0..<28).map { today.adding($0) }.filter { $0 <= last }
    }

    func refreshToday() {
        let current = Day.today
        if current != today { today = current }
    }

    func refreshAlerts(force: Bool = false) async {
        guard let latest = try? await repository.alerts(force: force) else { return }
        alerts = Dictionary(grouping: latest, by: \.rinkID)
    }

    func state(of rink: Rink, on day: Day) -> DayState? {
        states[RinkDay(rinkID: rink.id, day: day)]
    }

    func status(of rink: Rink) -> RinkStatus {
        RinkStatus(rink: rink, alerts: alerts[rink.id] ?? [], knownPads: knownPads[rink.id] ?? [])
    }

    func load(_ rinks: [Rink], on days: [Day], force: Bool = false) async {
        let jobs = rinks.flatMap { rink in days.map { (rink, $0) } }.filter { rink, day in
            if force { return true }
            switch states[RinkDay(rinkID: rink.id, day: day)] {
            case .loading, .loaded, .unpublished: return false
            case .failed, nil: return true
            }
        }
        for (rink, day) in jobs {
            let key = RinkDay(rinkID: rink.id, day: day)
            if case .loaded = states[key] { continue }
            states[key] = .loading
        }
        var remaining = jobs.makeIterator()
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<4 {
                guard let job = remaining.next() else { break }
                group.addTask { await self.load(job.0, on: job.1, force: force) }
            }
            while await group.next() != nil {
                guard let job = remaining.next() else { continue }
                group.addTask { await self.load(job.0, on: job.1, force: force) }
            }
        }
    }

    private func load(_ rink: Rink, on day: Day, force: Bool) async {
        let key = RinkDay(rinkID: rink.id, day: day)
        do {
            let schedule = try await repository.schedule(for: rink, on: day, force: force)
            states[key] = .loaded(schedule)
            learn(from: schedule.sessions, rink: rink)
        } catch CityError.notPublished {
            states[key] = .unpublished
        } catch {
            if case .loaded = states[key] { return }
            states[key] = .failed
        }
    }

    private func learn(from sessions: [Session], rink: Rink) {
        let pads = Set(sessions.compactMap(\.pad))
        if !pads.isSubset(of: knownPads[rink.id] ?? []) { knownPads[rink.id, default: []].formUnion(pads) }
        for session in sessions {
            let activity = session.activity
            if !families.contains(activity.family) { families.append(activity.family) }
            if audiences[activity.family]?.contains(activity.audience) != true {
                audiences[activity.family, default: []].insert(activity.audience)
            }
        }
    }

    func contact(for rink: Rink) async -> RinkContact? {
        try? await repository.contact(for: rink)
    }

    func toggleFavourite(_ rink: Rink) {
        if favourites.contains(rink.id) {
            favourites.remove(rink.id)
        } else {
            favourites.insert(rink.id)
        }
    }

    func minutes(to rink: Rink) -> Int {
        driveMinutes[rink.id] ?? startPoint.coordinate.estimatedDriveMinutes(to: rink.coordinate)
    }

    func driveLabel(to rink: Rink) -> String {
        (driveMinutes[rink.id] == nil ? "~" : "") + "\(minutes(to: rink)) min"
    }

    func sorted(_ rinks: [Rink]) -> [Rink] {
        rinks.sorted { lhs, rhs in
            let left = (favourites.contains(lhs.id) ? 0 : 1, minutes(to: lhs), lhs.name)
            let right = (favourites.contains(rhs.id) ? 0 : 1, minutes(to: rhs), rhs.name)
            return left < right
        }
    }

    func updateDriveTimes(for rinks: [Rink]) async {
        let origin = startPoint.coordinate
        let missing = rinks.filter { driveMinutes[$0.id] == nil }
            .sorted { $0.kilometres(from: origin) < $1.kilometres(from: origin) }
        guard !missing.isEmpty else { return }
        let found = await driveTimes.minutes(from: origin, to: missing)
        guard origin == startPoint.coordinate, !found.isEmpty else { return }
        withAnimation(.snappy) { driveMinutes.merge(found) { _, new in new } }
    }

    func useCurrentLocation() async {
        guard !isLocating else { return }
        isLocating = true
        locationProblem = nil
        defer { isLocating = false }
        do {
            let coordinate = try await locator.locate()
            startPoint = StartPoint(kind: .device, name: "Current location", coordinate: coordinate)
        } catch LocatorError.denied {
            locationProblem = "Location is off for Drop In. Turn it on in Settings, or search for an address."
        } catch {
            locationProblem = "Couldn't get your location. Try again, or search for an address."
        }
    }
}

extension Rink {
    var coordinate: Coordinate { Coordinate(latitude: latitude, longitude: longitude) }
}
