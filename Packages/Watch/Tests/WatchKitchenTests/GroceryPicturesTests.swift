import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import WatchKitchen

@Suite("Grocery pictures")
struct GroceryPicturesTests {
    @Test("Shrinks saved pictures to what a widget may draw")
    func shrinksSavedPicturesToWhatAWidgetMayDraw() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let artwork = try png(side: 800)
        let pictures = GroceryPictures(folder: folder) { _ in artwork }

        #expect(GroceryPictures.saved("milk", in: folder, maxPixels: 72) == nil)
        #expect(await pictures.picture(for: "milk")?.width == 360)
        #expect(GroceryPictures.saved("milk", in: folder, maxPixels: 72)?.width == 72)
    }

    private func png(side: Int) throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }
}
