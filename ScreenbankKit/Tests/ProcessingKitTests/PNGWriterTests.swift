import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import ProcessingKit

/// Image RGBA dont chaque pixel a une couleur différente.
func gradientImage(width: Int = 64, height: Int = 32) throws -> CGImage {
    var bytes = [UInt8](repeating: 255, count: width * height * 4)
    for y in 0..<height {
        for x in 0..<width {
            let index = (y * width + x) * 4
            bytes[index] = UInt8(x * 4 % 256)
            bytes[index + 1] = UInt8(y * 8 % 256)
            bytes[index + 2] = UInt8((x + y) % 256)
        }
    }
    let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
    return try #require(CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
}

func rgbBytes(of image: CGImage) -> [UInt8] {
    let data = image.dataProvider?.data as Data? ?? Data()
    return data.enumerated().filter { $0.offset % 4 != 3 }.map(\.element)
}

@Test("Le PNG relu est identique pixel pour pixel")
func pngIsLossless() throws {
    let image = try gradientImage()
    let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).png")
    defer { try? FileManager.default.removeItem(at: url) }

    try PNGWriter.write(image, to: url)

    let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
    let decoded = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    #expect(decoded.width == 64 && decoded.height == 32)
    let redrawn = try #require(Thumbnail.make(from: decoded, height: 32)) // même taille, format RGBA connu
    let original = try #require(Thumbnail.make(from: image, height: 32))
    #expect(rgbBytes(of: redrawn) == rgbBytes(of: original))
}

@Test("La miniature garde les proportions")
func thumbnailSize() throws {
    let thumbnail = try #require(Thumbnail.make(from: gradientImage(width: 1206, height: 2622), height: 400))
    #expect(thumbnail.height == 400 && thumbnail.width == 183)
}
