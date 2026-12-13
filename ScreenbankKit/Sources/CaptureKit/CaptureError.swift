import AVFoundation

public enum CaptureError: LocalizedError, Equatable, Sendable {
    case deviceNotFound
    case deviceBusy
    case cannotUseDevice
    case other(String)

    init(_ error: (any Error)?) {
        switch (error as? AVError)?.code {
        case .deviceAlreadyUsedByAnotherSession?, .deviceInUseByAnotherApplication?: self = .deviceBusy
        default: self = .other(error?.localizedDescription ?? "Erreur inconnue.")
        }
    }

    public var errorDescription: String? {
        switch self {
        case .deviceNotFound: "iPhone introuvable. Rebranche-le."
        case .deviceBusy: "L'iPhone est utilisé par une autre app (QuickTime ?)."
        case .cannotUseDevice: "Impossible d'utiliser cet appareil."
        case .other(let message): message
        }
    }
}
