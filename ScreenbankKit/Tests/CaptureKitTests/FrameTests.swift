import CoreVideo
import Foundation
import Testing
@testable import CaptureKit

/// Image BGRA unie, sans iPhone.
func makeFrame(gray: UInt8, width: Int = 120, height: Int = 260) throws -> Frame {
    var buffer: CVPixelBuffer?
    CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &buffer)
    let pixelBuffer = try #require(buffer)
    CVPixelBufferLockBaseAddress(pixelBuffer, [])
    let base = try #require(CVPixelBufferGetBaseAddress(pixelBuffer))
    base.initializeMemory(as: UInt8.self, repeating: gray, count: CVPixelBufferGetBytesPerRow(pixelBuffer) * height)
    CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
    return Frame(pixelBuffer: pixelBuffer, time: .zero)
}

@Test("Une image noire est sous le seuil d'écran noir")
func blackFrame() throws {
    #expect(try makeFrame(gray: 0).meanLuminance < 2.0 / 255)
}

@Test("Une image blanche a une luminance proche de 1")
func whiteFrame() throws {
    #expect(try makeFrame(gray: 255).meanLuminance > 0.99)
}

@Test("Un gris moyen donne une luminance moyenne")
func grayFrame() throws {
    #expect(abs(try makeFrame(gray: 128).meanLuminance - 128.0 / 255) < 0.01)
}

@Test("La copie en CGImage garde la taille et les pixels")
func imageCopy() throws {
    let frame = try makeFrame(gray: 77, width: 30, height: 60)
    let image = try #require(frame.makeImage())
    #expect(image.width == 30 && image.height == 60)
    let bytes = try #require(image.dataProvider?.data as Data?)
    #expect(bytes.prefix(4) == Data([77, 77, 77, 77]))
}

@Test("Les dimensions viennent du buffer")
func dimensions() throws {
    let frame = try makeFrame(gray: 0, width: 1206, height: 2622)
    #expect(frame.width == 1206 && frame.height == 2622)
}
