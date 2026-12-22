import Foundation

public enum AudienceGroup: String, CaseIterable, Codable, Sendable {
    case general, adult, youth, child, older, women
}

public struct Activity: Hashable, Codable, Sendable {
    public let family: String
    public let audience: String
    public let isUnsupervised: Bool

    public static let general = "General"
    public static let families = [
        "Shinny", "Leisure Skate", "Figure Skating", "Ringette", "Speed Skating", "Ice Breakdancing"
    ]

    public init(family: String, audience: String, isUnsupervised: Bool) {
        self.family = family
        self.audience = audience
        self.isUnsupervised = isUnsupervised
    }

    public init(cityName: String) {
        var text = cityName.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        var unsupervised = false
        while let range = text.range(of: "(unsupervised)", options: .caseInsensitive) {
            text.removeSubrange(range)
            unsupervised = true
        }
        text = Self.trimmed(text)

        if let range = text.range(of: "pick up hockey", options: .caseInsensitive) {
            text.removeSubrange(range)
            let rest = Self.trimmed(text)
            let suffix = rest.isEmpty || rest.lowercased() == "adults" ? "" : " (\(rest))"
            self.init(family: "Shinny", audience: "Pick Up Hockey" + suffix, isUnsupervised: unsupervised)
            return
        }

        for family in Self.families {
            guard let range = text.range(of: family, options: .caseInsensitive) else { continue }
            text.removeSubrange(range)
            self.init(family: family, audience: Self.audienceName(text), isUnsupervised: unsupervised)
            return
        }

        if let split = text.firstIndex(where: { $0 == ":" || $0 == "(" }) {
            let family = Self.trimmed(String(text[..<split]))
            self.init(
                family: family.isEmpty ? "Other" : family,
                audience: Self.audienceName(String(text[split...])),
                isUnsupervised: unsupervised
            )
        } else {
            self.init(family: text.isEmpty ? "Other" : text, audience: Self.general, isUnsupervised: unsupervised)
        }
    }

    public var title: String {
        audience == Self.general ? family : "\(family): \(audience)"
    }

    public var group: AudienceGroup { Self.group(for: audience) }

    public static func group(for audience: String) -> AudienceGroup {
        let text = audience.lowercased()
        if text.contains("women") || text.contains("girl") { return .women }
        if text.contains("older") { return .older }
        if text.contains("child") || text.contains("early") || text.contains("family") { return .child }
        if text.contains("youth") { return .youth }
        if text.contains("adult") || text.contains("pick up") { return .adult }
        return .general
    }

    private static let order = [
        general, "Adult", "Women", "Adult (Women)", "Pick Up Hockey", "Youth", "Youth (Girls)",
        "Child", "Child (Girls)", "Child with Caregiver", "Early Years with Caregiver", "With Family",
        "Adapted with Family", "Older Adult", "Older Adult (Women)", "Pride Skate"
    ]

    public static func sortAudiences(_ audiences: some Sequence<String>) -> [String] {
        Set(audiences).sorted { lhs, rhs in
            let left = order.firstIndex(of: lhs) ?? order.count
            let right = order.firstIndex(of: rhs) ?? order.count
            return left == right ? lhs < rhs : left < right
        }
    }

    public static let listedByCity: [Activity] = [
        "Adapted Leisure Skate with Family", "Figure Skating", "Ice Breakdancing", "Leisure Skate",
        "Leisure Skate (Pride Skate)", "Leisure Skate (Unsupervised)", "Leisure Skate: Adult",
        "Leisure Skate: Adult (Unsupervised)", "Leisure Skate: Child with Caregiver",
        "Leisure Skate: Child with Caregiver (Unsupervised)", "Leisure Skate: Early Years with Caregiver",
        "Leisure Skate: Early Years with Caregiver (Unsupervised)", "Leisure Skate: Older Adult",
        "Leisure Skate: Older Adult (Unsupervised)", "Leisure Skate: Youth", "Pick Up Hockey: Adults",
        "Pick Up Hockey: Adults (Unsupervised)", "Ringette", "Shinny", "Shinny (Unsupervised)",
        "Shinny (Women)", "Shinny (Women) (Unsupervised)", "Shinny with Family", "Shinny: Adult",
        "Shinny: Adult (Unsupervised)", "Shinny: Adult (Women)", "Shinny: Child", "Shinny: Child (Girls)",
        "Shinny: Child (Unsupervised)", "Shinny: Child with Caregiver",
        "Shinny: Child with Caregiver (Unsupervised)", "Shinny: Early Years with Caregiver",
        "Shinny: Older Adult", "Shinny: Older Adult (Unsupervised)",
        "Shinny: Older Adult (Women) (Unsupervised)", "Shinny: Youth", "Shinny: Youth (Girls)",
        "Shinny: Youth (Unsupervised)", "Speed Skating: Long Blade"
    ].map(Activity.init(cityName:))

    private static func audienceName(_ text: String) -> String {
        var name = trimmed(text).split(separator: " ").joined(separator: " ")
        if name.hasPrefix("("), name.hasSuffix(")"), name.filter({ $0 == "(" }).count == 1 {
            name = trimmed(String(name.dropFirst().dropLast()))
        }
        guard let first = name.first else { return general }
        return first.uppercased() + name.dropFirst()
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: CharacterSet(charactersIn: " :-–,"))
    }
}

public enum AgeLabel {
    public static func short(_ text: String) -> String {
        let numbers = text.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard let low = numbers.first else { return text }
        let isOpenEnded = numbers.count == 1 || numbers[1] >= 90
        if isOpenEnded { return low == 0 ? "All ages" : "\(low)+" }
        return "\(low)–\(numbers[1])"
    }
}
