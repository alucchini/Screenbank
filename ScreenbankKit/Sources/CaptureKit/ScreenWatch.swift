/// Alertes de l'aperçu, mises à jour deux fois par seconde par l'app (voir .claude/02-capture.md).
public struct ScreenWatch: Sendable {
    public enum Alert: Equatable, Sendable {
        /// Plus d'image depuis 2 s : iPhone verrouillé ou en veille.
        case frozen
        /// Images noires depuis 2 s : contenu protégé.
        case black
    }

    public private(set) var alert: Alert?
    private var blackSince: ContinuousClock.Instant?

    public init() {}

    /// `age` et `luminance` viennent de `CaptureService.snapshot()`.
    /// Retourne l'alerte si elle vient d'apparaître (à annoncer), sinon `nil`.
    public mutating func update(age: Duration, luminance: Double?, now: ContinuousClock.Instant) -> Alert? {
        blackSince = (luminance ?? 1) < 2.0 / 255 ? (blackSince ?? now) : nil
        let new: Alert? =
            if age > .seconds(2) { .frozen }
            else if let blackSince, now - blackSince > .seconds(2) { .black }
            else { nil }
        defer { alert = new }
        return new != alert ? new : nil
    }

    /// Plus de flux : aucune alerte.
    public mutating func reset() {
        self = ScreenWatch()
    }
}
