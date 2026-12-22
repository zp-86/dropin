import Foundation
import Testing
@testable import RinkData

func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}

@Suite struct ActivityTests {
    @Test(arguments: [
        ("Shinny", "Shinny", "General", false),
        ("Shinny: Adult (Unsupervised)", "Shinny", "Adult", true),
        ("Shinny: Adult (unsupervised)", "Shinny", "Adult", true),
        ("Shinny (Women) (Unsupervised)", "Shinny", "Women", true),
        ("Shinny: Older Adult (Women) (Unsupervised)", "Shinny", "Older Adult (Women)", true),
        ("Shinny with Family", "Shinny", "With Family", false),
        ("Pick Up Hockey: Adults (Unsupervised)", "Shinny", "Pick Up Hockey", true),
        ("Leisure Skate - (Unsupervised)", "Leisure Skate", "General", true),
        ("Leisure Skate (Pride Skate)", "Leisure Skate", "Pride Skate", false),
        ("Adapted Leisure Skate with Family", "Leisure Skate", "Adapted with Family", false),
        ("Speed Skating: Long Blade", "Speed Skating", "Long Blade", false),
        ("Curling: Youth", "Curling", "Youth", false)
    ])
    func parses(name: String, family: String, audience: String, unsupervised: Bool) {
        #expect(Activity(cityName: name) == Activity(family: family, audience: audience, isUnsupervised: unsupervised))
    }

    @Test func groupsAudiences() {
        #expect(Activity.group(for: "Adult (Women)") == .women)
        #expect(Activity.group(for: "Older Adult") == .older)
        #expect(Activity.group(for: "Child with Caregiver") == .child)
        #expect(Activity.group(for: "Pick Up Hockey") == .adult)
        #expect(Activity.sortAudiences(["Youth", "Zed", "Adult", "General"]) == ["General", "Adult", "Youth", "Zed"])
    }

    @Test func shortensAges() {
        #expect(AgeLabel.short("0 years and over") == "All ages")
        #expect(AgeLabel.short("19 - 98 years") == "19+")
        #expect(AgeLabel.short("13 - 17 years") == "13–17")
    }
}

@Suite struct TimeTests {
    @Test func parsesClockRanges() throws {
        let morning = try #require(ClockTime.range("12:00 AM - 12:00 PM"))
        #expect(morning.start == 0 && morning.end == 720)
        let late = try #require(ClockTime.range("10:30 PM - 12:15 AM"))
        #expect(late.start == 1350 && late.end == 1455)
        #expect(ClockTime.range("soon") == nil)
        #expect(ClockTime.rangeLabel(690, 780) == "11:30 AM–1 PM")
        #expect(ClockTime.rangeLabel(1170, 1275) == "7:30–9:15 PM")
    }

    @Test func daysUseTorontoCalendar() throws {
        let day = try #require(Day(key: "2026-12-27"))
        #expect(day.monday == Day(year: 2026, month: 12, day: 21))
        #expect(day.adding(5) == Day(year: 2027, month: 1, day: 1))
        #expect(Day(Date(timeIntervalSince1970: 1_798_002_000)).key == "2026-12-23")
        #expect(Day(Date(timeIntervalSince1970: 1_798_001_999)).key == "2026-12-22")
        #expect(day.date(atMinute: 1455) == day.adding(1).date(atMinute: 15))
    }

    @Test func clockSurvivesDaylightSaving() {
        let day = Day(year: 2027, month: 3, day: 14)
        #expect(Toronto.minuteOfDay(day.date(atMinute: 19 * 60 + 30)) == 19 * 60 + 30)
    }
}

@Suite struct FeedTests {
    @Test func readsDailySchedule() throws {
        let sessions = try CityFeeds.daily(fixture("daily_189"), rinkID: 189)
        #expect(sessions.count == 34)
        let evening = try #require(sessions.first { $0.day.key == "2026-12-22" && $0.activity.audience == "Women" })
        #expect(evening.timeLabel == "7:30–9:15 PM")
        #expect(evening.surface == .outdoorBoards)
        #expect(evening.ageLabel == "13+")
        #expect(sessions.contains { $0.surface == .outdoorOpen && $0.pad == "Ice Rink - 2" })
    }

    @Test func readsWeeklySchedule() throws {
        let monday = Day(year: 2026, month: 12, day: 21)
        let sessions = try CityFeeds.week(fixture("week1_638"), rinkID: 638, monday: monday)
        let eve = sessions.filter { $0.day.key == "2026-12-24" }
        #expect(eve.map(\.activity.title) == ["Shinny: Adult", "Shinny: Child", "Shinny: Youth", "Leisure Skate"])
        #expect(try CityFeeds.week(Data(), rinkID: 330, monday: monday).isEmpty)
        #expect(try CityFeeds.weekFiles(fixture("info_638")).map(\.monday.key) == ["2026-12-21", "2026-12-28", "2027-01-04", "2027-01-11"])
    }

    @Test func readsAlerts() throws {
        let alerts = try CityFeeds.alerts(fixture("alerts"))
        #expect(Set(alerts.filter(\.isClosed).map(\.rinkID)) == [1053, 2007, 9001])
        #expect(alerts.first { $0.rinkID == 1053 }?.message == "Maintenance/Repairs")
        #expect(alerts.first { $0.rinkID == 2007 }?.message == "Planned Closure")
    }

    @Test func readsDirectory() throws {
        let rinks = try CityFeeds.rinks(fixture("locations"), enriching: RinkRepository.bundledRinks())
        let bell = try #require(rinks.first { $0.id == 3488 })
        #expect(!bell.publishesSchedule)
        #expect(rinks.first { $0.id == 1500 }?.surfaces.contains(.trail) == true)
    }

    @Test func skipsBrokenRows() throws {
        let json = #"[{"id":1,"r":[{"c":"Shinny"},{"c":"Shinny","d":"2026-12-22","t":"09:00 AM - 10:00 AM","age":null}]}]"#
        #expect(try CityFeeds.daily(Data(json.utf8), rinkID: 1).count == 1)
    }

    @Test func savedDirectoryPicksUpNewPhotos() throws {
        let bundled = RinkRepository.bundledRinks()
        var saved = bundled
        for index in saved.indices { saved[index].photo = nil }
        saved.append(Rink(id: -1, name: "New", address: "", latitude: 0, longitude: 0, isIndoor: false, photo: "x"))
        let merged = RinkRepository.applyingPhotos(from: bundled, to: saved)
        #expect(Array(merged.dropLast()) == bundled)
        #expect(merged.last?.photo == "x")
    }

    @Test func bundledDirectoryIsComplete() {
        let rinks = RinkRepository.bundledRinks()
        #expect(rinks.count == 105)
        #expect(Set(rinks.map(\.id)).count == 105)
        #expect(rinks.allSatisfy { !$0.address.isEmpty && !$0.surfaces.isEmpty })
        #expect(rinks.allSatisfy { $0.photo?.hasPrefix("https://www.toronto.ca/ext/pfr/img/\($0.id)/") ?? true })
    }
}

@Suite struct FilterTests {
    func session(_ name: String, surface: Surface? = .outdoorBoards) -> Session {
        Session(rinkID: 1, day: Day(year: 2026, month: 12, day: 22), start: 600, end: 660,
                activity: Activity(cityName: name), ages: "", surface: surface)
    }

    @Test func combinesSubcategories() {
        var filter = ActivityFilter(audiences: ["Adult", "General"])
        #expect(filter.matches(session("Shinny")))
        #expect(filter.matches(session("Shinny: Adult (Unsupervised)")))
        #expect(!filter.matches(session("Shinny: Youth")))
        #expect(!filter.matches(session("Leisure Skate: Adult")))
        filter.supervision = .unsupervised
        #expect(!filter.matches(session("Shinny: Adult")))
        filter.supervision = .any
        filter.surfaces = [.indoor]
        #expect(!filter.matches(session("Shinny: Adult")))
        #expect(filter.matches(session("Shinny: Adult", surface: nil)))
    }

    @Test func remembersChoicesPerEvent() {
        var filter = ActivityFilter(audiences: ["Adult"])
        filter.family = "Leisure Skate"
        #expect(filter.audiences.isEmpty)
        filter.toggle("Youth")
        filter.family = "Shinny"
        #expect(filter.audiences == ["Adult"])
    }
}

actor StubCity: CityFetching {
    var responses: [URL: Data] = [:]
    var requests: [URL] = []
    var isOffline = false

    init(_ responses: [URL: Data]) { self.responses = responses }

    func goOffline() { isOffline = true }

    func data(from url: URL) async throws -> Data {
        requests.append(url)
        if isOffline { throw URLError(.notConnectedToInternet) }
        guard let data = responses[url] else { throw CityError.notPublished }
        return data
    }
}

final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var date = Date(timeIntervalSince1970: 1_797_960_000)
    func now() -> Date { lock.withLock { date } }
    func advance(hours: Double) { lock.withLock { date += hours * 3600 } }
}

@Suite struct RepositoryTests {
    let clock = Clock()
    let glenLong = Rink(id: 638, name: "Glen Long", address: "35 Glen Long Ave", latitude: 43.7, longitude: -79.4,
                        isIndoor: false, advertised: ["Shinny: Adult"], surfaces: [.outdoorBoards])

    func make(_ stub: StubCity) -> RinkRepository {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        return RinkRepository(fetcher: stub, cache: DiskCache(folder: folder), now: { [clock] in clock.now() })
    }

    func stub() throws -> StubCity {
        StubCity([
            CityURL.daily(638): try fixture("daily_638"),
            CityURL.weekIndex(638): try fixture("info_638"),
            CityURL.week(638, file: "week1.json"): try fixture("week1_638")
        ])
    }

    @Test func asksTheCityOncePerDay() async throws {
        let city = try stub()
        let repository = make(city)
        let day = Day(year: 2026, month: 12, day: 22)
        _ = try await repository.schedule(for: glenLong, on: day)
        _ = try await repository.schedule(for: glenLong, on: day.adding(1))
        #expect(await city.requests.count == 1)
        clock.advance(hours: 25)
        _ = try await repository.schedule(for: glenLong, on: day.adding(1))
        #expect(await city.requests.count == 2)
    }

    @Test func fillsMissingDaysFromTheWeeklyFeed() async throws {
        let schedule = try await make(stub()).schedule(for: glenLong, on: Day(year: 2026, month: 12, day: 24))
        #expect(schedule.sessions.count == 4)
        #expect(schedule.sessions.allSatisfy { $0.surface == .outdoorBoards && $0.isSurfaceInferred })
    }

    @Test func servesSavedScheduleOffline() async throws {
        let city = try stub()
        let repository = make(city)
        let day = Day(year: 2026, month: 12, day: 22)
        _ = try await repository.schedule(for: glenLong, on: day)
        clock.advance(hours: 30)
        await city.goOffline()
        let schedule = try await repository.schedule(for: glenLong, on: day)
        #expect(schedule.isStale)
        #expect(!schedule.sessions.isEmpty)
    }

    @Test func reportsArenasThatRunTheirOwnSchedule() async throws {
        let arena = Rink(id: 3488, name: "George Bell", address: "", latitude: 0, longitude: 0, isIndoor: true)
        await #expect(throws: CityError.notPublished) {
            try await make(StubCity([:])).schedule(for: arena, on: .today)
        }
    }

    @Test func throwsWhenOfflineWithNothingSaved() async throws {
        let city = StubCity([:])
        await city.goOffline()
        await #expect(throws: URLError.self) { try await make(city).schedule(for: glenLong, on: .today) }
    }
}
