import CoreGraphics
import CoreVideo
import Testing
@testable import DetectionKit

@Test("Une image BGRA est réduite à 128 px de large en gris")
func downscaleFromPixelBuffer() throws {
    var buffer: CVPixelBuffer?
    CVPixelBufferCreate(nil, 1206, 2622, kCVPixelFormatType_32BGRA, nil, &buffer)
    let pixelBuffer = try #require(buffer)
    CVPixelBufferLockBaseAddress(pixelBuffer, [])
    let base = try #require(CVPixelBufferGetBaseAddress(pixelBuffer))
    base.initializeMemory(as: UInt8.self, repeating: 255, count: CVPixelBufferGetBytesPerRow(pixelBuffer) * 2622)
    CVPixelBufferUnlockBaseAddress(pixelBuffer, [])

    let gray = try #require(GrayImage(pixelBuffer: pixelBuffer))
    #expect(gray.width == 128 && gray.height == 278)
    #expect(gray.meanLuminance > 0.98)
}

@Test("Les zones masquées deviennent gris neutre, le reste est intact")
func masking() {
    let image = GrayImage(width: 10, height: 10, fill: 0)
    let masked = image.masked([CGRect(x: 0, y: 0, width: 1, height: 0.2)])
    #expect(masked.pixels[0..<20].allSatisfy { $0 == 128 })
    #expect(masked.pixels[20...].allSatisfy { $0 == 0 })
}

@Test("La part de pixels changés compte les écarts au-delà du seuil")
func changedRatio() {
    let black = GrayImage(width: 10, height: 10, fill: 0)
    var half = black
    for index in 0..<50 { half.pixels[index] = 200 }
    #expect(black.changedRatio(to: half) == 0.5)
    #expect(black.changedRatio(to: GrayImage(width: 10, height: 10, fill: 10)) == 0) // sous le seuil
    #expect(black.changedRatio(to: GrayImage(width: 5, height: 20, fill: 0)) == 1) // tailles différentes
}
