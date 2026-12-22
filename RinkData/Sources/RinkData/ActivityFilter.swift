import Foundation

public enum Supervision: String, CaseIterable, Codable, Sendable {
    case any, supervised, unsupervised
}

public struct ActivityFilter: Codable, Hashable, Sendable {
    public var family: String
    public var supervision: Supervision
    public var surfaces: Set<Surface>
    private var audiencesByFamily: [String: Set<String>]

    public init(family: String = "Shinny", audiences: Set<String> = [], supervision: Supervision = .any, surfaces: Set<Surface> = []) {
        self.family = family
        self.supervision = supervision
        self.surfaces = surfaces
        self.audiencesByFamily = [family: audiences]
    }

    public var audiences: Set<String> {
        get { audiencesByFamily[family] ?? [] }
        set { audiencesByFamily[family] = newValue }
    }

    public mutating func toggle(_ audience: String) {
        if audiences.contains(audience) {
            audiences.remove(audience)
        } else {
            audiences.insert(audience)
        }
    }

    public func matches(_ session: Session) -> Bool {
        guard session.activity.family == family else { return false }
        if !audiences.isEmpty, !audiences.contains(session.activity.audience) { return false }
        switch supervision {
        case .any: break
        case .supervised: if session.activity.isUnsupervised { return false }
        case .unsupervised: if !session.activity.isUnsupervised { return false }
        }
        if !surfaces.isEmpty, let surface = session.surface, !surfaces.contains(surface) { return false }
        return true
    }
}
