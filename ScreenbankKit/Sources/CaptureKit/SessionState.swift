/// État d'une session de capture (voir .claude/02-capture.md).
public enum SessionState: Equatable, Sendable {
    case idle
    case running
    case paused
    /// En pause automatique : l'iPhone a été débranché pendant la session.
    case disconnected

    /// Démarrer, mettre en pause ou reprendre (⌘R).
    public mutating func toggle() {
        switch self {
        case .idle, .paused: self = .running
        case .running: self = .paused
        case .disconnected: break
        }
    }

    /// Arrêter la session (⌘.).
    public mutating func stop() {
        self = .idle
    }

    /// Vrai si la session vient de passer en pause automatique (à annoncer).
    @discardableResult
    public mutating func deviceLost() -> Bool {
        guard self == .running else { return false }
        self = .disconnected
        return true
    }

    public mutating func deviceBack() {
        if self == .disconnected { self = .running }
    }
}
