import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Petits outils de dessin communs à la planche et au PDF (Core Graphics + Core Text, sans AppKit).
enum Drawing {
    static func image(at url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    static func png(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// Écrit une ligne de texte. `top` : distance depuis le haut de la page (le contexte a son origine en bas).
    static func text(
        _ string: String, size: CGFloat, color: CGColor, x: CGFloat, top: CGFloat, pageHeight: CGFloat,
        bold: Bool = false, maxWidth: CGFloat? = nil, in context: CGContext
    ) {
        let font = CTFontCreateUIFontForLanguage(bold ? .emphasizedSystem : .system, size, nil)
            ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ]
        var line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attributes))
        if let maxWidth {
            let ellipsis = CTLineCreateWithAttributedString(NSAttributedString(string: "…", attributes: attributes))
            if let truncated = CTLineCreateTruncatedLine(line, maxWidth, .end, ellipsis) { line = truncated }
        }
        context.saveGState()
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: x, y: pageHeight - top - CTFontGetAscent(font))
        CTLineDraw(line, context)
        context.restoreGState()
    }

    /// Dessine `image` dans `rect` exprimé depuis le haut de la page.
    static func draw(_ image: CGImage, in rect: CGRect, pageHeight: CGFloat, context: CGContext) {
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: rect.minX, y: pageHeight - rect.maxY, width: rect.width, height: rect.height))
    }

    /// Échelle d'affichage d'un iPhone (points → pixels) : 2 pour les petits écrans, 3 sinon.
    static func screenScale(width: Int, height: Int) -> CGFloat {
        min(width, height) <= 828 ? 2 : 3
    }
}
