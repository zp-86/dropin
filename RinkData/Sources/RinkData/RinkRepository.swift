import Foundation

public struct DaySchedule: Codable, Hashable, Sendable {
    public let sessions: [Session]
    public let updatedAt: Date
    public let isStale: Bool

    public init(sessions: [Session], updatedAt: Date, isStale: Bool = false) {
        self.sessions = sessions
        self.updatedAt = updatedAt
        self.isStale = isStale
    }
}

public actor RinkRepository {
    public static let scheduleLifetime: TimeInterval = 24 * 3600
    public static let alertLifetime: TimeInterval = 15 * 60
    public static let directoryLifetime: TimeInterval = 7 * 24 * 3600

    private struct Loaded<Value: Codable & Sendable>: Sendable {
        let value: Value
        let savedAt: Date
        let isStale: Bool
    }

    private let fetcher: any CityFetching
    private let cache: DiskCache
    private let now: @Sendable () -> Date
    private var inFlight: [URL: Task<Data, Error>] = [:]

    public init(
        fetcher: any CityFetching = CityFetcher(), cache: DiskCache = DiskCache(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.fetcher = fetcher
        self.cache = cache
        self.now = now
    }

    public static func bundledRinks() -> [Rink] {
        guard let url = Bundle.module.url(forResource: "rinks", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Rink].self, from: data)) ?? []
    }

    public func rinks() async -> [Rink] {
        let bundled = Self.bundledRinks()
        let loaded = try? await load("directory", from: CityURL.rinks, lifetime: Self.directoryLifetime) {
            let rinks = try CityFeeds.rinks($0, enriching: bundled)
            guard rinks.count >= bundled.count / 2 else { throw CityError.server(200) }
            return rinks
        }
        guard let rinks = loaded?.value else { return bundled }
        return Self.applyingPhotos(from: bundled, to: rinks)
    }

    static func applyingPhotos(from bundled: [Rink], to rinks: [Rink]) -> [Rink] {
        let known = Dictionary(bundled.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return rinks.map { rink in
            guard let match = known[rink.id] else { return rink }
            var updated = rink
            updated.photo = match.photo
            return updated
        }
    }

    public func alerts(force: Bool = false) async throws -> [RinkAlert] {
        try await load("alerts", from: CityURL.alerts, lifetime: Self.alertLifetime, force: force) {
            try CityFeeds.alerts($0)
        }.value
    }

    public func contact(for rink: Rink) async throws -> RinkContact {
        try await load("contact-\(rink.id)", from: CityURL.contact(rink.id), lifetime: Self.directoryLifetime) {
            try CityFeeds.contact($0)
        }.value
    }

    public func schedule(for rink: Rink, on day: Day, force: Bool = false) async throws -> DaySchedule {
        guard rink.publishesSchedule else { throw CityError.notPublished }
        let id = rink.id
        let daily = try await load(
            "daily-\(id)", from: CityURL.daily(id), lifetime: Self.scheduleLifetime, force: force, whenMissing: []
        ) { try CityFeeds.daily($0, rinkID: id) }

        let today = daily.value.filter { $0.day == day }
        if !today.isEmpty {
            return DaySchedule(sessions: today, updatedAt: daily.savedAt, isStale: daily.isStale)
        }

        let weekly: Loaded<[Session]>
        do {
            weekly = try await week(of: day, rinkID: id, force: force)
        } catch {
            guard let last = daily.value.map(\.day).max(), day <= last else { throw error }
            return DaySchedule(sessions: [], updatedAt: daily.savedAt, isStale: daily.isStale)
        }
        let sessions = weekly.value.filter { $0.day == day }.map {
            Self.inferSurface($0, rink: rink, from: daily.value)
        }
        return DaySchedule(
            sessions: sessions, updatedAt: min(daily.savedAt, weekly.savedAt),
            isStale: daily.isStale || weekly.isStale
        )
    }

    public static func inferSurface(_ session: Session, rink: Rink, from known: [Session]) -> Session {
        guard session.surface == nil else { return session }
        let sameFamily = Set(known.filter { $0.activity.family == session.activity.family }.compactMap(\.surface))
        let candidates = sameFamily.isEmpty ? Set(rink.surfaces) : sameFamily
        var result = session
        if rink.isIndoor {
            result.surface = .indoor
        } else if candidates.count == 1 {
            result.surface = candidates.first
            result.isSurfaceInferred = true
        }
        return result
    }

    private func week(of day: Day, rinkID id: Int, force: Bool) async throws -> Loaded<[Session]> {
        let index = try await load(
            "weeks-\(id)", from: CityURL.weekIndex(id), lifetime: Self.scheduleLifetime, force: force, whenMissing: []
        ) { try CityFeeds.weekFiles($0) }
        let monday = day.monday
        guard let entry = index.value.first(where: { $0.monday == monday }), entry.hasPrograms else {
            return Loaded(value: [], savedAt: index.savedAt, isStale: index.isStale)
        }
        return try await load(
            "week-\(id)-\(monday.key)", from: CityURL.week(id, file: entry.file),
            lifetime: Self.scheduleLifetime, force: force, whenMissing: []
        ) { try CityFeeds.week($0, rinkID: id, monday: monday) }
    }

    private func load<Value: Codable & Sendable>(
        _ key: String, from url: URL, lifetime: TimeInterval, force: Bool = false, whenMissing fallback: Value? = nil,
        parse: (Data) throws -> Value
    ) async throws -> Loaded<Value> {
        let cached = await cache.read(key, as: Value.self)
        if let cached, !force, cached.isFresh(for: lifetime, now: now()) {
            return Loaded(value: cached.value, savedAt: cached.savedAt, isStale: false)
        }
        do {
            let value: Value
            do {
                value = try parse(try await fetch(url))
            } catch CityError.notPublished {
                guard let fallback else { throw CityError.notPublished }
                value = fallback
            }
            let date = now()
            await cache.write(value, for: key, at: date)
            return Loaded(value: value, savedAt: date, isStale: false)
        } catch {
            guard let cached else { throw error }
            return Loaded(value: cached.value, savedAt: cached.savedAt, isStale: true)
        }
    }

    private func fetch(_ url: URL) async throws -> Data {
        if let running = inFlight[url] { return try await running.value }
        let task = Task { [fetcher] in try await fetcher.data(from: url) }
        inFlight[url] = task
        defer { inFlight[url] = nil }
        return try await task.value
    }
}
