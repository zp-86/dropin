import Foundation

public enum Toronto {
    public static let timeZone = TimeZone(identifier: "America/Toronto") ?? .current
    public static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.firstWeekday = 2
        calendar.locale = Locale(identifier: "en_CA")
        return calendar
    }()

    public static func minuteOfDay(_ date: Date) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
}

public struct Day: Hashable, Comparable, Codable, Sendable, Identifiable {
    public let year: Int
    public let month: Int
    public let day: Int

    public var id: String { key }

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date) {
        let parts = Toronto.calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 2000, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    public init?(key: String) {
        let parts = key.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    public static var today: Day { Day(Date()) }

    public var key: String { String(format: "%04d-%02d-%02d", year, month, day) }

    public var start: Date {
        Toronto.calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }

    public func date(atMinute minute: Int) -> Date {
        let base = adding(minute / 1440)
        let components = DateComponents(
            year: base.year, month: base.month, day: base.day,
            hour: (minute % 1440) / 60, minute: minute % 60
        )
        return Toronto.calendar.date(from: components) ?? start
    }

    public func adding(_ days: Int) -> Day {
        guard days != 0 else { return self }
        return Day(Toronto.calendar.date(byAdding: .day, value: days, to: start) ?? start)
    }

    public var weekdayFromMonday: Int {
        (Toronto.calendar.component(.weekday, from: start) + 5) % 7
    }

    public var monday: Day { adding(-weekdayFromMonday) }

    public static func < (lhs: Day, rhs: Day) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}
