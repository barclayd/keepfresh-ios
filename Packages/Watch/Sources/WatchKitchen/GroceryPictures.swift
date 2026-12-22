import CoreGraphics
import Foundation
import ImageIO
import Models
import Networking
import UniformTypeIdentifiers

/// The app's food artwork, shrunk to watch size and kept on disk so widgets can draw it too.
public actor GroceryPictures {
    private static let maxPixels = 360

    private let folder: URL
    private let download: @Sendable (String) async throws -> Data?
    private var requests: [String: Task<CGImage?, Never>] = [:]
    private var missing: Set<String> = []

    public init(folder: URL, download: @escaping @Sendable (String) async throws -> Data?) {
        self.folder = folder.appending(path: "Pictures")
        self.download = download
    }

    /// What's already on disk, shrunk to `maxPixels` and without asking the network.
    public static func saved(_ icon: String, in folder: URL, maxPixels: Int) -> CGImage? {
        picture(at: url(for: icon, in: folder.appending(path: "Pictures")), maxPixels: maxPixels)
    }

    /// A picture from anywhere on disk, such as one that came with a notification.
    public static func picture(at url: URL, maxPixels: Int) -> CGImage? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { shrink($0, to: maxPixels) }
    }

    public func picture(for icon: String) async -> CGImage? {
        let url = Self.url(for: icon, in: folder)
        if let image = Self.image(at: url) { return image }
        guard !missing.contains(icon) else { return nil }
        if let request = requests[icon] { return await request.value }

        let request = Task { await fetch(icon, savingTo: url) }
        requests[icon] = request
        defer { requests[icon] = nil }
        return await request.value
    }

    private func fetch(_ icon: String, savingTo url: URL) async -> CGImage? {
        do {
            guard let data = try await download(icon), let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = Self.shrink(source, to: Self.maxPixels)
            else {
                missing.insert(icon)
                return nil
            }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(destination, image, nil)
                CGImageDestinationFinalize(destination)
            }
            return image
        } catch let APIError.httpError(statusCode, _) where statusCode == 404 {
            missing.insert(icon)
            return nil
        } catch {
            return nil
        }
    }

    private static func url(for icon: String, in folder: URL) -> URL {
        let name = icon.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_"))) ?? "unknown"
        return folder.appending(path: "\(name).png")
    }

    private static func image(at url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private static func shrink(_ source: CGImageSource, to maxPixels: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ] as CFDictionary)
    }
}
