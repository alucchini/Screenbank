import CoreGraphics
import Foundation
import ImageIO

public enum ImageFile {
    /// Lit une image (PNG) en pleine résolution.
    public static func read(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}
