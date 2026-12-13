import CoreGraphics

public enum Thumbnail {
    /// Copie réduite de `image` à `height` pixels de haut (proportions gardées).
    public static func make(from image: CGImage, height: Int) -> CGImage? {
        let width = max(1, image.width * height / max(1, image.height))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }
}
