import Foundation
import LibraryKit

/// Un écran à exporter : son PNG visible et le titre affiché (« 01 Accueil »).
public struct ExportScreen: Sendable {
    public let title: String
    public let url: URL
    public let width: Int
    public let height: Int
}

public struct ExportFlow: Sendable {
    public let name: String
    public let screens: [ExportScreen]
}

/// Ce qu'on exporte : une session (ou certains de ses flows), lue depuis son session.json.
public struct ExportSession: Sendable {
    public let appName: String
    public let appVersion: String?
    public let date: Date
    public let deviceName: String
    public let deviceModel: String?
    public let folderName: String
    public let flows: [ExportFlow]

    /// `flowIDs` : seulement ces flows (tous si `nil`).
    public init(document: SessionDocument, sessionURL: URL, flowIDs: Set<UUID>? = nil) {
        appName = document.app.name
        appVersion = document.appVersion
        date = document.startedAt
        deviceName = document.device.name
        deviceModel = document.device.model
        folderName = document.folderName
        flows = document.flows
            .filter { flowIDs?.contains($0.id) ?? true }
            .map { flow in
                ExportFlow(name: flow.name, screens: flow.screens.map { screen in
                    let number = (screen.order + 1).formatted(.number.precision(.integerLength(2)))
                    return ExportScreen(
                        title: screen.name.map { "\(number) \($0)" } ?? number,
                        url: sessionURL.appending(path: screen.file), width: screen.width, height: screen.height)
                })
            }
    }

    /// « Spotify – Onboarding » pour un seul flow, sinon « Spotify – 2026-11-05 ».
    public var title: String {
        flows.count == 1 ? "\(appName) – \(flows[0].name)" : "\(appName) – \(folderName)"
    }
}
