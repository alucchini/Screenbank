import CoreGraphics
import Foundation
import Testing
@testable import ProcessingKit

/// Image portrait : les `barHeight` premières lignes en rouge, le reste en bleu.
func screenWithStatusBar(width: Int, height: Int, barHeight: Int) throws -> CGImage {
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    for y in 0..<height {
        for x in 0..<width {
            let index = (y * width + x) * 4
            if y < barHeight { bytes[index] = 255 } else { bytes[index + 2] = 255 }
            bytes[index + 3] = 255
        }
    }
    let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
    return try #require(CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
}

/// Premier pixel (R, G, B) de l'image.
func firstPixel(_ image: CGImage) throws -> [UInt8] {
    let thumbnail = try #require(Thumbnail.make(from: image, height: image.height))
    let data = try #require(thumbnail.dataProvider?.data as Data?)
    return Array(data.prefix(3))
}

@Test("La hauteur de barre vient de la table, sinon 7,5 % de la hauteur")
func statusBarHeights() {
    #expect(StatusBar.height(width: 1206, height: 2622) == 186)
    #expect(StatusBar.height(width: 1179, height: 2556) == 162)
    #expect(StatusBar.height(width: 750, height: 1334) == 40)
    #expect(StatusBar.height(width: 1000, height: 2000) == 150)
}

@Test("Recadrer retire exactement la barre de statut, par le haut")
func cropRemovesStatusBar() throws {
    let image = try screenWithStatusBar(width: 1206, height: 2622, barHeight: 186)
    let cropped = StatusBar.apply(.crop, to: image)
    #expect(cropped.width == 1206 && cropped.height == 2622 - 186)
    #expect(try firstPixel(cropped) == [0, 0, 255]) // plus de rouge
}

@Test("Garder ne change rien, et le paysage n'est jamais recadré")
func keepAndLandscape() throws {
    let portrait = try screenWithStatusBar(width: 1206, height: 2622, barHeight: 186)
    #expect(StatusBar.apply(.keep, to: portrait) === portrait)
    let landscape = try screenWithStatusBar(width: 2622, height: 1206, barHeight: 0)
    #expect(StatusBar.apply(.crop, to: landscape) === landscape)
}

@Test("Une image écrite puis relue garde sa taille")
func readBack() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).png")
    defer { try? FileManager.default.removeItem(at: url) }
    try PNGWriter.write(try screenWithStatusBar(width: 40, height: 80, barHeight: 6), to: url)
    let image = try #require(ImageFile.read(url))
    #expect(image.width == 40 && image.height == 80)
}
