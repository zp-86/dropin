import Foundation
import Testing
@testable import RinkData

@Suite struct NearbyTests {
    let rinks = RinkRepository.bundledRinks()

    @Test func startsCloseAndGrows() throws {
        let first = Nearby.select(from: rinks, origin: .cityHall, family: "Shinny", favourites: [], step: 0)
        #expect(first.rinks.count >= 8 && first.rinks.count < 40)
        let step = try #require(first.nextStep)
        let second = Nearby.select(from: rinks, origin: .cityHall, family: "Shinny", favourites: [], step: step)
        #expect(second.rinks.count == first.rinks.count + first.nextCount)
    }

    @Test func reachesEveryPublishedRink() {
        var step = 0
        var selection = Nearby.select(from: rinks, origin: .cityHall, family: "Shinny", favourites: [], step: 0)
        while let next = selection.nextStep {
            #expect(next > step)
            step = next
            selection = Nearby.select(from: rinks, origin: .cityHall, family: "Shinny", favourites: [], step: step)
        }
        #expect(selection.rinks.count == rinks.filter(\.publishesSchedule).count)
    }

    @Test func alwaysIncludesFavouritesAndRareEvents() {
        let shinny = Nearby.select(from: rinks, origin: .cityHall, family: "Shinny", favourites: [878], step: 0)
        #expect(shinny.rinks.contains { $0.id == 878 })
        let ringette = Nearby.select(from: rinks, origin: .cityHall, family: "Ringette", favourites: [], step: 0)
        #expect(Set(ringette.rinks.map(\.id)).isSuperset(of: [2642, 1012, 924]))
    }

    @Test func worksFarFromToronto() {
        let vancouver = Coordinate(latitude: 49.28, longitude: -123.12)
        let selection = Nearby.select(from: rinks, origin: vancouver, family: "Shinny", favourites: [], step: 0)
        #expect(!selection.rinks.isEmpty)
        #expect(selection.nextStep == nil)
    }

    @Test func separatesFullAndPartialClosures() {
        let alert = RinkAlert(rinkID: 1, assetID: 9, assetName: "Ice", posted: "2026-12-01", reason: "Repairs", comments: nil, isClosed: true)
        let single = Rink(id: 1, name: "", address: "", latitude: 0, longitude: 0, isIndoor: false, surfaces: [.outdoorBoards])
        let double = Rink(id: 1, name: "", address: "", latitude: 0, longitude: 0, isIndoor: false, surfaces: [.outdoorBoards, .outdoorOpen])
        #expect(RinkStatus(rink: single, alerts: [alert]) == .closed(alert))
        #expect(RinkStatus(rink: double, alerts: [alert]) == .partlyClosed(alert))
        #expect(RinkStatus(rink: single, alerts: [alert], knownPads: ["Ice Rink - 1", "Ice Rink - 2"]) == .partlyClosed(alert))
        #expect(RinkStatus(rink: single, alerts: []) == .open)
    }

    @Test func packsOverlappingSessionsIntoLanes() {
        func session(_ start: Int, _ end: Int) -> Session {
            Session(rinkID: 1, day: Day(year: 2026, month: 12, day: 22), start: start, end: end,
                    activity: Activity(cityName: "Shinny"), ages: "")
        }
        let lanes = LanePacker.pack([session(600, 700), session(540, 660), session(660, 720)])
        #expect(lanes.map(\.count) == [2, 1])
    }

    @Test func findsGapsBeforeTheNextSession() {
        func session(_ start: Int, _ end: Int, isCancelled: Bool = false) -> Session {
            Session(rinkID: 1, day: Day(year: 2026, month: 12, day: 22), start: start, end: end,
                    activity: Activity(cityName: "Shinny"), ages: "", isCancelled: isCancelled)
        }
        let gaps = OpenGap.find(in: [session(900, 960), session(540, 660), session(600, 720), session(720, 780),
                                     session(800, 860, isCancelled: true)], from: 480)
        #expect(gaps.map(\.start) == [480, 780])
        #expect(gaps.map(\.end) == [540, 900])
        #expect(OpenGap.find(in: [session(480, 540)], from: 480).isEmpty)
        #expect(OpenGap.find(in: [], from: 480).isEmpty)
    }
}
