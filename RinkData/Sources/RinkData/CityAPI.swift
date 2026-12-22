import Foundation

public enum CityError: Error, Equatable {
    case notPublished
    case server(Int)
}

public protocol CityFetching: Sendable {
    func data(from url: URL) async throws -> Data
}

public struct CityFetcher: CityFetching {
    private let session: URLSession

    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.httpMaximumConnectionsPerHost = 4
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: configuration)
    }

    public func data(from url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 200
        if status == 404 { throw CityError.notPublished }
        guard (200..<300).contains(status) else { throw CityError.server(status) }
        return data
    }
}

public enum CityURL {
    static let live = "https://www.toronto.ca/data/parks/live"

    public static func daily(_ id: Int) -> URL { url("\(live)/dropin/skate/\(id).json") }
    public static func weekIndex(_ id: Int) -> URL { url("\(live)/locations/\(id)/skate/info.json") }
    public static func week(_ id: Int, file: String) -> URL { url("\(live)/locations/\(id)/skate/\(file)") }
    public static func contact(_ id: Int) -> URL { url("\(live)/locations/\(id)/info.json") }
    public static let alerts = url("\(live)/skate_allupdates.json")
    public static let rinks = url(
        "https://services3.arcgis.com/b9WvedVPoizGfvfD/arcgis/rest/services/Skate_Locations_v2/FeatureServer/0/query"
            + "?f=json&where=Show_On_Map%20%3D%20%27Yes%27&returnGeometry=false&outFields=*&resultRecordCount=2000"
    )

    private static func url(_ text: String) -> URL {
        guard let url = URL(string: text) else { preconditionFailure(text) }
        return url
    }
}
