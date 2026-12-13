import CoreGraphics
import CoreImage

/// Floute des zones (données personnelles) de façon illisible : pixellisation forte puis flou.
/// Le reste de l'image est recopié tel quel.
public enum Redactor {
    /// `rects` en pixels de l'image, origine en haut à gauche. Chaque zone reçoit une marge proportionnelle
    /// à la hauteur du texte (30 % sur les côtés, 20 % en haut et en bas), pour ne pas déborder sur les libellés voisins.
    public static func redact(_ image: CGImage, rects: [CGRect]) -> CGImage {
        guard !rects.isEmpty else { return image }
        let width = image.width
        let height = image.height
        let space = image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return image }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        context.draw(image, in: bounds)

        let source = CIImage(cgImage: image)
        let renderer = CIContext(options: [.workingColorSpace: space, .outputColorSpace: space])
        for rect in rects {
            // Coordonnées Core Graphics / Core Image : origine en bas à gauche.
            let zone = CGRect(x: rect.minX, y: CGFloat(height) - rect.maxY, width: rect.width, height: rect.height)
                .insetBy(dx: -rect.height * 0.3, dy: -rect.height * 0.2)
                .intersection(bounds)
                .integral
            guard !zone.isEmpty else { continue }
            // Flou fort d'abord (mélange les pixels), puis pixellisation (quantifie) : illisible et non réversible.
            let block = max(12, zone.height / 2)
            let patch = source.cropped(to: zone).clampedToExtent()
                .applyingGaussianBlur(sigma: block)
                .applyingFilter("CIPixellate", parameters: [kCIInputScaleKey: block, kCIInputCenterKey: CIVector(x: zone.minX, y: zone.minY)])
                .cropped(to: zone)
            guard let rendered = renderer.createCGImage(patch, from: zone) else { continue }
            context.draw(rendered, in: zone)
        }
        return context.makeImage() ?? image
    }
}
