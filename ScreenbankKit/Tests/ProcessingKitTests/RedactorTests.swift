import CoreGraphics
import Foundation
import Testing
@testable import ProcessingKit

/// Damier noir et blanc de cases de 4 px : du « texte » très contrasté.
func checkerboard(width: Int = 200, height: Int = 200) throws -> CGImage {
    var bytes = [UInt8](repeating: 255, count: width * height * 4)
    for y in 0..<height {
        for x in 0..<width where (x / 4 + y / 4).isMultiple(of: 2) {
            let index = (y * width + x) * 4
            bytes[index] = 0
            bytes[index + 1] = 0
            bytes[index + 2] = 0
        }
    }
    let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
    return try #require(CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
}

/// Pixels RGBA, ligne 0 en haut.
func pixels(_ image: CGImage) throws -> [UInt8] {
    let redrawn = try #require(Thumbnail.make(from: image, height: image.height))
    return Array(try #require(redrawn.dataProvider?.data as Data?))
}

/// Écart type de la luminance dans un rectangle (0 = uni).
func contrast(_ bytes: [UInt8], width: Int, rect: CGRect) -> Double {
    var values: [Double] = []
    for y in Int(rect.minY)..<Int(rect.maxY) {
        for x in Int(rect.minX)..<Int(rect.maxX) { values.append(Double(bytes[(y * width + x) * 4])) }
    }
    let mean = values.reduce(0, +) / Double(values.count)
    return (values.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(values.count)).squareRoot()
}

@Test("La zone floutée perd son contraste ; le reste est identique, même taille")
func redaction() throws {
    let image = try checkerboard()
    let zone = CGRect(x: 40, y: 20, width: 120, height: 30) // en haut de l'image
    let redacted = Redactor.redact(image, rects: [zone])
    #expect(redacted.width == 200 && redacted.height == 200)

    let before = try pixels(image)
    let after = try pixels(redacted)
    #expect(contrast(before, width: 200, rect: zone) > 100)
    #expect(contrast(after, width: 200, rect: zone) < 40) // illisible
    let farAway = CGRect(x: 0, y: 120, width: 200, height: 80) // bas de l'image, hors zone agrandie
    #expect(contrast(after, width: 200, rect: farAway) == contrast(before, width: 200, rect: farAway))
    let row = 150 * 200 * 4
    #expect(after[row..<(row + 800)] == before[row..<(row + 800)])
}

@Test("Sans zone, l'image est rendue telle quelle")
func noRedaction() throws {
    let image = try checkerboard()
    #expect(Redactor.redact(image, rects: []) === image)
}
