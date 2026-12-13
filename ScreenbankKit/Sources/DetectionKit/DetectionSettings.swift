import CoreGraphics

/// Préréglages de sensibilité (voir .claude/03-detection.md).
public enum Sensitivity: String, CaseIterable, Sendable {
    /// Seulement les écrans clairement différents.
    case strict
    case normal
    /// Aussi les petits changements d'état.
    case sensitive
}

public struct DetectionSettings: Equatable, Sendable {
    /// Part des pixels qui doivent changer pour parler de mouvement.
    public var motionRatio = 0.002
    /// Durée sans mouvement avant de capturer.
    public var stabilityDuration = Duration.milliseconds(400)
    /// Doublon si moins de cette part des pixels diffère…
    public var duplicatePixelRatio = 0.015
    /// … ou si la distance entre empreintes Vision est sous ce seuil.
    /// Échelle mesurée : ~0,002 pour un léger décalage, ~0,04 entre écrans différents (images synthétiques).
    public var duplicatePrintDistance = 0.01
    public var ignoresStatusBar = true
    public var ignoresKeyboard = false
    /// Zones dessinées sur l'aperçu, normalisées 0–1, origine en haut à gauche.
    public var customZones: [CGRect] = []

    public static let statusBarZone = CGRect(x: 0, y: 0, width: 1, height: 0.075)
    public static let keyboardZone = CGRect(x: 0, y: 0.58, width: 1, height: 0.42)

    public init(sensitivity: Sensitivity = .normal) {
        switch sensitivity {
        case .strict: (motionRatio, duplicatePixelRatio, duplicatePrintDistance) = (0.003, 0.03, 0.02)
        case .normal: (motionRatio, duplicatePixelRatio, duplicatePrintDistance) = (0.002, 0.015, 0.01)
        case .sensitive: (motionRatio, duplicatePixelRatio, duplicatePrintDistance) = (0.001, 0.005, 0.005)
        }
    }

    /// Toutes les zones ignorées.
    public var zones: [CGRect] {
        (ignoresStatusBar ? [Self.statusBarZone] : []) + (ignoresKeyboard ? [Self.keyboardZone] : []) + customZones
    }
}
