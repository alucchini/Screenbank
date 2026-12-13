import Foundation
@testable import LibraryKit

/// Dossier temporaire supprimé à la fin du test.
func withTemporaryFolder(_ body: (URL) async throws -> Void) async throws {
    let url = FileManager.default.temporaryDirectory.appending(path: "Screenbank-\(UUID())", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: url) }
    try await body(url)
}

func exists(_ url: URL) -> Bool {
    FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
}

/// Contenu du fichier, pour suivre un écran à travers les renommages.
func content(_ url: URL) -> String? {
    (try? Data(contentsOf: url)).flatMap { String(data: $0, encoding: .utf8) }
}

let testDevice = SessionDocument.Device(name: "iPhone de test", model: "iPhone 16 Pro / 17 / 17 Pro")

/// Session avec `count` écrans dans « Flow 1 » ; chaque PNG contient « écran N ».
func makeSession(in root: URL, app: String = "Spotify", count: Int) throws -> SessionFolder {
    var session = try SessionFolder.create(in: root, app: app, device: testDevice, firstFlow: "Flow 1")
    let flow = session.document.flows[0].id
    for index in 1...max(1, count) where count > 0 {
        try session.addScreen(toFlow: flow, mode: .auto, width: 1206, height: 2622) { url in
            try Data("écran \(index)".utf8).write(to: url)
        }
    }
    return session
}

/// Corbeille de test : supprime et note les chemins.
final class TestTrash: @unchecked Sendable {
    // SAFETY: utilisé par un seul test à la fois, sans concurrence.
    private(set) var paths: [String] = []

    func callAsFunction(_ url: URL) throws {
        paths.append(url.lastPathComponent)
        try FileManager.default.removeItem(at: url)
    }
}
