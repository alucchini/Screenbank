import CoreGraphics
import Testing
@testable import DetectionKit

@Test("Un écran stable 600 ms est capturé une seule fois")
func stableScreenCapturedOnce() async throws {
    var feeder = Feeder()
    try await feeder.show(screen(1), for: .seconds(2))
    #expect(feeder.capturedIDs.count == 1)
}

@Test("Un écran stable moins de 400 ms n'est pas capturé")
func shortPauseNotCaptured() async throws {
    var feeder = Feeder()
    try await feeder.show(screen(1), for: .milliseconds(400))
    try await feeder.transition()
    #expect(feeder.capturedIDs.isEmpty)
}

@Test("Une transition entre deux écrans ne produit que les deux écrans")
func transitionIgnored() async throws {
    var feeder = Feeder()
    try await feeder.show(screen(1), for: .seconds(1))
    try await feeder.transition()
    try await feeder.show(screen(2), for: .seconds(1))
    #expect(feeder.capturedIDs.count == 2)
}

@Test("Un retour sur un écran déjà vu n'est pas capturé")
func returnIsDuplicate() async throws {
    var feeder = Feeder()
    try await feeder.show(screen(1), for: .seconds(1))
    try await feeder.transition()
    try await feeder.show(screen(2), for: .seconds(1))
    try await feeder.transition()
    try await feeder.show(screen(1), for: .seconds(1))
    #expect(feeder.capturedIDs.count == 2)
    #expect(feeder.duplicates == [feeder.capturedIDs[0]])
}

@Test("Un changement dans la barre de statut ou une zone dessinée est ignoré")
func ignoredZones() async throws {
    var settings = pixelOnlySettings()
    settings.customZones = [CGRect(x: 0.5, y: 0.8, width: 0.5, height: 0.2)]
    var feeder = Feeder(settings)
    let base = screen(1)
    try await feeder.show(base, for: .seconds(1))
    try await feeder.show(drawing(base, x: 0, y: 2, width: 128, height: 15), for: .seconds(1)) // barre de statut
    try await feeder.show(drawing(base, x: 70, y: 230, width: 50, height: 40), for: .seconds(1)) // zone dessinée
    #expect(feeder.capturedIDs.count == 1)
    #expect(!feeder.events.contains(.moving) || feeder.events.firstIndex(of: .moving) == 0)
}

@Test("Un curseur qui clignote ne compte pas comme un mouvement")
func blinkingCursor() async throws {
    var feeder = Feeder()
    let base = screen(1)
    let withCursor = drawing(base, x: 60, y: 260, width: 1, height: 8)
    try await feeder.show(base, for: .seconds(1))
    for _ in 0..<5 {
        try await feeder.show(withCursor, for: .milliseconds(200))
        try await feeder.show(base, for: .milliseconds(200))
    }
    #expect(feeder.capturedIDs.count == 1)
    #expect(feeder.events.dropFirst().allSatisfy { $0 != .moving })
}

@Test("Des images noires ne sont jamais capturées")
func blackFrames() async throws {
    var feeder = Feeder()
    try await feeder.show(GrayImage(width: 128, height: 278, fill: 0), for: .seconds(2))
    #expect(feeder.capturedIDs.isEmpty)
    #expect(feeder.events.allSatisfy { $0 == .black })
}

@Test("La capture manuelle passe outre le test de doublon")
func manualCaptureSkipsDuplicateCheck() async throws {
    var feeder = Feeder()
    try await feeder.show(screen(1), for: .seconds(1))
    let manual = try await feeder.engine.forceCapture(screen(1))
    #expect(feeder.capturedIDs.count == 1)
    #expect(manual != feeder.capturedIDs[0])
}

@Test("Une capture annulée peut être refaite")
func removedCaptureCanBeRecaptured() async throws {
    var feeder = Feeder()
    try await feeder.show(screen(1), for: .seconds(1))
    let first = try #require(feeder.capturedIDs.first)
    await feeder.engine.removeCapture(first)
    try await feeder.transition()
    try await feeder.show(screen(1), for: .seconds(1))
    #expect(feeder.capturedIDs.count == 2)
    #expect(feeder.duplicates.isEmpty)
}

@Test("Un changement de taille (rotation) repart de zéro sans planter")
func dimensionChange() async throws {
    var feeder = Feeder()
    try await feeder.show(screen(1), for: .seconds(1))
    try await feeder.show(screen(3, width: 278, height: 128), for: .seconds(1))
    #expect(feeder.capturedIDs.count == 2)
}

@Test("Après une pause, l'écran courant est réévalué")
func rearmAfterPause() async throws {
    var feeder = Feeder()
    try await feeder.show(screen(1), for: .seconds(1))
    await feeder.engine.rearm()
    try await feeder.show(screen(1), for: .seconds(1))
    #expect(feeder.capturedIDs.count == 1)
    #expect(feeder.duplicates.count == 1)
}

@Test("Avec les réglages par défaut, un léger décalage est un doublon et un autre écran est nouveau")
func featurePrintWithDefaults() async throws {
    var feeder = Feeder(DetectionSettings())
    try await feeder.show(screen(1), for: .seconds(1))
    try await feeder.transition()
    try await feeder.show(screen(2), for: .seconds(1))
    try await feeder.transition()
    try await feeder.show(screen(1, shift: 3), for: .seconds(1)) // 7 % des pixels changent, même écran
    #expect(feeder.capturedIDs.count == 2)
    #expect(feeder.duplicates == [feeder.capturedIDs[0]])
}
