import Foundation

public enum ClockTime {
    public static func minutes(_ text: some StringProtocol) -> Int? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).uppercased()
        let isPM = cleaned.hasSuffix("PM")
        guard isPM || cleaned.hasSuffix("AM") else { return nil }
        let digits = cleaned.dropLast(2).trimmingCharacters(in: .whitespaces).split(separator: ":")
        guard let hour = digits.first.flatMap({ Int($0) }), (1...12).contains(hour) else { return nil }
        let minute = digits.count > 1 ? Int(digits[1]) ?? 0 : 0
        guard (0...59).contains(minute) else { return nil }
        return (hour % 12 + (isPM ? 12 : 0)) * 60 + minute
    }

    public static func range(_ text: String) -> (start: Int, end: Int)? {
        let normalized = text.replacingOccurrences(of: "–", with: "-").replacingOccurrences(of: " to ", with: "-")
        let parts = normalized.split(separator: "-")
        guard parts.count == 2, let start = minutes(parts[0]), var end = minutes(parts[1]) else { return nil }
        if end <= start { end += 1440 }
        return (start, end)
    }

    public static func label(_ minute: Int, showsPeriod: Bool = true) -> String {
        let wrapped = ((minute % 1440) + 1440) % 1440
        let hour = wrapped / 60 % 12 == 0 ? 12 : wrapped / 60 % 12
        let clock = wrapped % 60 == 0 ? "\(hour)" : "\(hour):" + String(format: "%02d", wrapped % 60)
        return showsPeriod ? clock + (wrapped < 720 ? " AM" : " PM") : clock
    }

    public static func rangeLabel(_ start: Int, _ end: Int) -> String {
        let samePeriod = (start % 1440 < 720) == (end % 1440 < 720)
        return label(start, showsPeriod: !samePeriod) + "–" + label(end)
    }
}
