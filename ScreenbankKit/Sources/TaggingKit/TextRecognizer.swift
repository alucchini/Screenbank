import CoreGraphics
import Foundation
import Vision

/// Une ligne de texte lue à l'écran.
public struct TextLine: Equatable, Sendable {
    public let text: String
    /// Position normalisée 0–1, origine en haut à gauche.
    public let box: CGRect

    public init(text: String, box: CGRect) {
        self.text = text
        self.box = box
    }
}

/// Zone sensible à flouter, en pixels de l'image (origine en haut à gauche).
public struct PIIRegion: Equatable, Sendable {
    public let kind: PIIKind
    public let rect: CGRect
}

public struct OCRResult: Sendable {
    public let lines: [TextLine]
    public let regions: [PIIRegion]

    /// Texte brut, lignes de haut en bas.
    public var text: String { lines.map(\.text).joined(separator: "\n") }
}

public enum TextRecognizer {
    /// OCR français + anglais (Vision, précis). Repère aussi les données personnelles des types demandés.
    /// `ignoringTop` : part de la hauteur à ignorer en haut (barre de statut : « 09:41 » partout, inutile).
    public static func recognize(_ image: CGImage, piiKinds: Set<PIIKind> = [], ignoringTop: Double = 0) async throws -> OCRResult {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = [Locale.Language(identifier: "fr-FR"), Locale.Language(identifier: "en-US")]
        request.usesLanguageCorrection = true
        let observations = try await request.perform(on: image)
        let size = CGSize(width: image.width, height: image.height)

        var lines: [TextLine] = []
        var regions: [PIIRegion] = []
        for observation in observations {
            guard let candidate = observation.topCandidates(1).first else { continue }
            let box = observation.boundingBox.toImageCoordinates(CGSize(width: 1, height: 1), origin: .upperLeft)
            guard box.midY >= ignoringTop else { continue }
            lines.append(TextLine(text: candidate.string, box: box))
            for match in PIIDetector.matches(in: candidate.string, kinds: piiKinds) {
                guard let rectangle = candidate.boundingBox(for: match.range) else { continue }
                regions.append(PIIRegion(kind: match.kind, rect: rectangle.boundingBox.toImageCoordinates(size, origin: .upperLeft)))
            }
        }
        lines.sort { ($0.box.minY, $0.box.minX) < ($1.box.minY, $1.box.minX) }
        return OCRResult(lines: lines, regions: regions)
    }
}
