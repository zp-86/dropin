import Foundation
import ImageIO
import MapKit
import RinkData
import UIKit
import UniformTypeIdentifiers

actor PhotoLibrary {
    static let shared = PhotoLibrary()

    private static let maxPixels = 1200
    private let folder = URL.cachesDirectory.appending(path: "RinkPhotos", directoryHint: .isDirectory)
    private let memory = NSCache<NSNumber, UIImage>()
    private var running: [Int: Task<UIImage?, Never>] = [:]

    func photo(for rink: Rink) async -> UIImage? {
        if let image = memory.object(forKey: rink.id as NSNumber) { return image }
        if let task = running[rink.id] { return await task.value }
        let folder = folder
        let task = Task.detached(priority: .utility) {
            guard let url = rink.photoURL else { return await StreetPhoto.image(of: rink.coordinate) }
            return await Self.fetch(url, savingTo: folder.appending(path: "\(rink.id)-\(url.lastPathComponent)"))
        }
        running[rink.id] = task
        let image = await task.value
        running[rink.id] = nil
        if let image { memory.setObject(image, forKey: rink.id as NSNumber) }
        return image
    }

    private static func fetch(_ url: URL, savingTo file: URL) async -> UIImage? {
        if let data = try? Data(contentsOf: file), let image = UIImage(data: data) {
            return await image.byPreparingForDisplay() ?? image
        }
        guard let (download, response) = try? await URLSession.shared.download(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let source = CGImageSourceCreateWithURL(download as CFURL, nil),
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceShouldCacheImmediately: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxPixels
              ] as CFDictionary) else { return nil }
        try? FileManager.default.removeItem(at: download)
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        if let output = CGImageDestinationCreateWithURL(file as CFURL, UTType.jpeg.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(output, small, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
            CGImageDestinationFinalize(output)
        }
        return UIImage(cgImage: small)
    }
}

@MainActor
private enum StreetPhoto {
    private static let size = CGSize(width: 400, height: 280)

    static func image(of place: Coordinate) async -> UIImage? {
        let center = CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude)
        if let scene = try? await MKLookAroundSceneRequest(coordinate: center).scene {
            let options = MKLookAroundSnapshotter.Options()
            options.size = size
            if let snapshot = try? await MKLookAroundSnapshotter(scene: scene, options: options).snapshot {
                return snapshot.image
            }
        }
        let options = MKMapSnapshotter.Options()
        options.size = size
        options.region = MKCoordinateRegion(center: center, latitudinalMeters: 180, longitudinalMeters: 260)
        options.preferredConfiguration = MKImageryMapConfiguration()
        return try? await MKMapSnapshotter(options: options).start().image
    }
}
