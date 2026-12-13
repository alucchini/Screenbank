import CoreGraphics
import Foundation
import LibraryKit
import ProcessingKit

/// Fichier visible d'un écran, toujours refait depuis l'original : zones floutées, puis barre de statut.
nonisolated enum ScreenRenderer {
    /// Écrit le fichier visible traité et renvoie sa taille ; `nil` s'il n'y a rien à traiter
    /// (le fichier visible redevient alors un lien vers l'original).
    static func render(_ screen: ScreenDocument, original: URL, visible: URL) throws -> (width: Int, height: Int)? {
        let mode = StatusBarMode(rawValue: screen.statusBar) ?? .keep
        guard mode != .keep || !screen.redactions.isEmpty else { return nil }
        guard let image = ImageFile.read(original) else { throw CocoaError(.fileReadCorruptFile) }
        let rects = screen.redactions.map { CGRect(x: $0.x, y: $0.y, width: $0.width, height: $0.height) }
        let output = StatusBar.apply(mode, to: Redactor.redact(image, rects: rects))
        guard output !== image else { return nil }
        try PNGWriter.write(output, to: visible)
        return (output.width, output.height)
    }
}
