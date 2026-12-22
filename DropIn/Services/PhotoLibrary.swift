import Foundation
import ImageIO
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
        guard let url = rink.photoURL else { return nil }
        let file = folder.appending(path: "\(rink.id).jpg")
        let task = Task.detached(priority: .utility) { await Self.fetch(url, savingTo: file) }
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
