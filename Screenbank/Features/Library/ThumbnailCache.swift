import CoreGraphics
import Foundation
import ImageIO

/// Miniatures des PNG, décodées hors du main thread et gardées en mémoire.
/// Clé = écran + `renderKey` (barre de statut, zones floutées) : le contenu suit l'écran quand son fichier
/// est renommé, et change quand il est retraité ou flouté autrement.
actor ThumbnailCache {
    static let shared = ThumbnailCache()

    private let cache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.countLimit = 300
        return cache
    }()

    func image(for key: String, at url: URL) async -> CGImage? {
        if let image = cache.object(forKey: key as NSString) { return image }
        let image = await Task.detached(priority: .utility) { Self.decode(url) }.value
        if let image { cache.setObject(image, forKey: key as NSString) }
        return image
    }

    nonisolated private static func decode(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 800,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
