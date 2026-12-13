import Foundation
@testable import DetectionKit

/// Écran synthétique : fond clair et six barres sombres dont la position et la longueur dépendent de `seed`.
func screen(_ seed: Int, shift: Int = 0, width: Int = 128, height: Int = 278) -> GrayImage {
    var image = GrayImage(width: width, height: height, fill: 240)
    for row in 0..<6 {
        let top = 30 + row * 40 + (seed * 7) % 20 + shift
        let length = 40 + (seed * 13 + row * 17) % 70
        guard top + 12 <= height else { break }
        for y in top..<(top + 12) {
            for x in 10..<(10 + length) { image.pixels[y * width + x] = 30 }
        }
    }
    return image
}

/// Copie de `image` avec un rectangle sombre à `(x, y)`.
func drawing(_ image: GrayImage, x: Int, y: Int, width: Int, height: Int) -> GrayImage {
    var copy = image
    for row in y..<(y + height) {
        for column in x..<(x + width) { copy.pixels[row * image.width + column] = 0 }
    }
    return copy
}

/// Réglages déterministes : doublon seulement sur les pixels (l'empreinte Vision est testée à part).
func pixelOnlySettings() -> DetectionSettings {
    var settings = DetectionSettings()
    settings.duplicatePrintDistance = 0
    return settings
}

/// Présente des images au moteur à 5 img/s, en avançant une horloge simulée.
struct Feeder {
    let engine: DetectionEngine
    var time = Duration.zero
    var events: [DetectionEvent] = []

    init(_ settings: DetectionSettings = pixelOnlySettings()) {
        engine = DetectionEngine(settings: settings)
    }

    mutating func show(_ image: GrayImage, for duration: Duration) async throws {
        let end = time + duration
        while time < end {
            events.append(try await engine.process(image, at: time))
            time += .milliseconds(200)
        }
    }

    /// Une suite d'images toutes différentes (transition animée).
    mutating func transition(frames: Int = 5) async throws {
        for index in 0..<frames { try await show(screen(100 + index * 3), for: .milliseconds(200)) }
    }

    var capturedIDs: [UUID] {
        events.compactMap { if case .captured(let id, _) = $0 { id } else { nil } }
    }

    var duplicates: [UUID] {
        events.compactMap { if case .duplicate(let id, _) = $0 { id } else { nil } }
    }
}
