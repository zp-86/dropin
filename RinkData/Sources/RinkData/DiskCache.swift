import Foundation

public struct Stamped<Value: Codable & Sendable>: Codable, Sendable {
    public let savedAt: Date
    public let value: Value

    public func isFresh(for lifetime: TimeInterval, now: Date) -> Bool {
        let age = now.timeIntervalSince(savedAt)
        return age >= 0 && age < lifetime
    }
}

public actor DiskCache {
    private let folder: URL

    public init(folder: URL? = nil) {
        self.folder = folder ?? URL.cachesDirectory.appending(path: "CityData", directoryHint: .isDirectory)
    }

    public func read<Value: Codable & Sendable>(_ key: String, as type: Value.Type) -> Stamped<Value>? {
        guard let data = try? Data(contentsOf: file(key)) else { return nil }
        return try? JSONDecoder().decode(Stamped<Value>.self, from: data)
    }

    public func write<Value: Codable & Sendable>(_ value: Value, for key: String, at date: Date) {
        guard let data = try? JSONEncoder().encode(Stamped(savedAt: date, value: value)) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file(key), options: .atomic)
    }

    private func file(_ key: String) -> URL { folder.appending(path: key + ".json") }
}
