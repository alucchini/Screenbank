import Accelerate
import CoreGraphics
import CoreVideo
import Foundation

/// Petite image en niveaux de gris (128 px de large par défaut) pour comparer des écrans vite.
public struct GrayImage: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public var pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(pixels.count == width * height, "taille incohérente")
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    public init(width: Int, height: Int, fill: UInt8) {
        self.init(width: width, height: height, pixels: Array(repeating: fill, count: width * height))
    }

    /// Réduit une image BGRA 32 bits à `targetWidth` pixels de large, en niveaux de gris (vImage).
    public init?(pixelBuffer: CVPixelBuffer, width targetWidth: Int = 128) {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return nil }
        let sourceWidth = CVPixelBufferGetWidth(pixelBuffer)
        let sourceHeight = CVPixelBufferGetHeight(pixelBuffer)
        let width = targetWidth
        let height = max(1, sourceHeight * targetWidth / max(1, sourceWidth))
        var source = vImage_Buffer(
            data: base, height: vImagePixelCount(sourceHeight), width: vImagePixelCount(sourceWidth),
            rowBytes: CVPixelBufferGetBytesPerRow(pixelBuffer))
        var scaled = [UInt8](repeating: 0, count: width * height * 4)
        var gray = [UInt8](repeating: 0, count: width * height)
        let error: vImage_Error = scaled.withUnsafeMutableBytes { scaledBytes in
            var small = vImage_Buffer(
                data: scaledBytes.baseAddress, height: vImagePixelCount(height), width: vImagePixelCount(width),
                rowBytes: width * 4)
            let scaleError = vImageScale_ARGB8888(&source, &small, nil, vImage_Flags(kvImageNoFlags))
            guard scaleError == kvImageNoError else { return scaleError }
            return gray.withUnsafeMutableBytes { grayBytes in
                var planar = vImage_Buffer(
                    data: grayBytes.baseAddress, height: vImagePixelCount(height), width: vImagePixelCount(width),
                    rowBytes: width)
                // Luminance Rec. 709 en virgule fixe (÷ 256), canaux dans l'ordre mémoire B, G, R, A.
                let matrix: [Int16] = [18, 183, 54, 0]
                return vImageMatrixMultiply_ARGB8888ToPlanar8(
                    &small, &planar, matrix, 256, nil, 0, vImage_Flags(kvImageNoFlags))
            }
        }
        guard error == kvImageNoError else { return nil }
        self.init(width: width, height: height, pixels: gray)
    }

    /// Luminance moyenne entre 0 et 1.
    public var meanLuminance: Double {
        Double(pixels.reduce(0) { $0 + Int($1) }) / Double(max(1, pixels.count)) / 255
    }

    /// Copie dont les zones (rectangles normalisés 0–1, origine en haut à gauche) sont remplies de gris neutre.
    public func masked(_ zones: [CGRect]) -> GrayImage {
        var copy = self
        for zone in zones {
            let rect = zone.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            guard !rect.isNull, !rect.isEmpty else { continue }
            let x0 = Int((rect.minX * Double(width)).rounded(.down))
            let x1 = min(width, Int((rect.maxX * Double(width)).rounded(.up)))
            let y0 = Int((rect.minY * Double(height)).rounded(.down))
            let y1 = min(height, Int((rect.maxY * Double(height)).rounded(.up)))
            guard x0 < x1, y0 < y1 else { continue }
            for y in y0..<y1 {
                copy.pixels.replaceSubrange(y * width + x0 ..< y * width + x1, with: repeatElement(128, count: x1 - x0))
            }
        }
        return copy
    }

    /// Part des pixels qui diffèrent de plus de `delta` niveaux. 1 si les tailles diffèrent.
    // ponytail: boucle simple sur ~35 k pixels, largement assez rapide à 5 img/s ; vDSP si ça change.
    public func changedRatio(to other: GrayImage, delta: Int = 16) -> Double {
        guard width == other.width, height == other.height else { return 1 }
        var changed = 0
        for index in pixels.indices where abs(Int(pixels[index]) - Int(other.pixels[index])) > delta {
            changed += 1
        }
        return Double(changed) / Double(max(1, pixels.count))
    }

    func cgImage() -> CGImage? {
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
