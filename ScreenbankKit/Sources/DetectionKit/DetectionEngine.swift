import Foundation
import Vision

/// Ressemblance entre deux écrans.
public struct Similarity: Equatable, Sendable {
    /// Part des pixels qui diffèrent (0 = identiques).
    public let pixelRatio: Double
    /// Distance entre empreintes Vision (0 = identiques).
    public let printDistance: Double
}

public enum DetectionEvent: Equatable, Sendable {
    /// Image noire : rien à faire.
    case black
    case moving
    /// Immobile, attend la durée de stabilité.
    case settling
    /// Immobile et déjà traité : attend un mouvement.
    case stable
    case duplicate(of: UUID, Similarity)
    /// Nouvel écran. `closest` : ressemblance avec l'écran capturé le plus proche, s'il y en a.
    case captured(UUID, closest: Similarity?)
}

public enum DetectionError: LocalizedError {
    case invalidImage

    public var errorDescription: String? { "Image impossible à analyser." }
}

/// Décide quand un écran est stable et nouveau (algorithme : .claude/03-detection.md).
/// Le temps vient de l'appelant : le moteur est pur et testable avec des images.
public actor DetectionEngine {
    private struct Capture {
        let id: UUID
        let image: GrayImage
        let print: FeaturePrintObservation
    }

    private var settings: DetectionSettings
    private var previous: GrayImage?
    private var stableSince: Duration?
    /// Une seule capture par période stable : il faut un mouvement pour réarmer.
    private var armed = true
    private var captures: [Capture] = []

    public init(settings: DetectionSettings = DetectionSettings()) {
        self.settings = settings
    }

    public func update(_ settings: DetectionSettings) {
        self.settings = settings
    }

    public func process(_ image: GrayImage, at time: Duration) async throws -> DetectionEvent {
        if image.meanLuminance < 2.0 / 255 { return .black } // avant le masque, qui ajoute du gris
        let small = image.masked(settings.zones)
        guard let previous, previous.width == small.width, previous.height == small.height else {
            self.previous = small
            stableSince = nil
            armed = true
            return .moving
        }
        self.previous = small
        if small.changedRatio(to: previous) > settings.motionRatio {
            stableSince = nil
            armed = true
            return .moving
        }
        let since = stableSince ?? time
        stableSince = since
        guard armed else { return .stable }
        guard time - since >= settings.stabilityDuration else { return .settling }

        armed = false
        let print = try await Self.featurePrint(small)
        var closest: Similarity?
        for capture in captures {
            let similarity = Similarity(
                pixelRatio: small.changedRatio(to: capture.image),
                printDistance: try print.distance(to: capture.print))
            if similarity.pixelRatio < settings.duplicatePixelRatio
                || similarity.printDistance < settings.duplicatePrintDistance {
                return .duplicate(of: capture.id, similarity)
            }
            if similarity.printDistance < closest?.printDistance ?? .infinity { closest = similarity }
        }
        let id = UUID()
        captures.append(Capture(id: id, image: small, print: print))
        return .captured(id, closest: closest)
    }

    /// Capture manuelle : enregistre l'empreinte sans test de doublon.
    public func forceCapture(_ image: GrayImage) async throws -> UUID {
        let small = image.masked(settings.zones)
        let print = try await Self.featurePrint(small)
        let id = UUID()
        captures.append(Capture(id: id, image: small, print: print))
        armed = false
        return id
    }

    /// Oublie une capture annulée : l'écran pourra être recapturé.
    public func removeCapture(_ id: UUID) {
        captures.removeAll { $0.id == id }
    }

    /// Reprise après une pause : le prochain écran stable sera évalué.
    public func rearm() {
        armed = true
        stableSince = nil
    }

    /// Nouvelle session.
    public func reset() {
        captures = []
        previous = nil
        stableSince = nil
        armed = true
    }

    private static func featurePrint(_ image: GrayImage) async throws -> FeaturePrintObservation {
        guard let cgImage = image.cgImage() else { throw DetectionError.invalidImage }
        return try await GenerateImageFeaturePrintRequest().perform(on: cgImage)
    }
}
