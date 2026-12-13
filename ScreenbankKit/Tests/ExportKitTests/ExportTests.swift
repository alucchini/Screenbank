import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Testing
import UniformTypeIdentifiers
@testable import ExportKit
@testable import LibraryKit

// MARK: Données de test

/// Dossier temporaire supprimé à la fin du test.
func withTemporaryFolder(_ body: (URL) async throws -> Void) async throws {
    let url = FileManager.default.temporaryDirectory.appending(path: "ScreenbankExport-\(UUID())", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: url) }
    try await body(url)
}

/// PNG uni de `width`×`height`, teinte selon `index`.
func writePNG(to url: URL, index: Int, width: Int = 120, height: Int = 260) throws {
    let context = try #require(CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(CGColor(red: Double(index % 5) / 5, green: 0.4, blue: 0.8, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
    #expect(CGImageDestinationFinalize(destination))
}

/// Session « Spotify » : flow « Onboarding » (3 écrans, le 2e nommé) et flow « Paywall » (2 écrans).
func makeSession(in root: URL) throws -> SessionFolder {
    var session = try SessionFolder.create(
        in: root, app: "Spotify", category: "music", appVersion: "9.0", device: .init(name: "iPhone de test", model: "iPhone 16 Pro"),
        firstFlow: "Onboarding")
    let paywall = try session.addFlow(named: "Paywall")
    var index = 0
    for (flow, count) in [(session.document.flows[0].id, 3), (paywall, 2)] {
        for _ in 0..<count {
            index += 1
            let number = index
            try session.addScreen(toFlow: flow, mode: .auto, width: 120, height: 260) { try writePNG(to: $0, index: number) }
        }
    }
    try session.renameScreen(session.document.flows[0].screens[1].id, to: "Choix des artistes")
    try session.annotate(session.document.screens[0].id, ocrText: "Bienvenue", redactions: [])
    return session
}

func export(_ session: SessionFolder, flows: Set<UUID>? = nil) -> ExportSession {
    ExportSession(document: session.document, sessionURL: session.url, flowIDs: flows)
}

/// Décompresse avec l'outil du système (vérifie aussi les CRC).
func unzip(_ data: Data, into folder: URL) throws -> Int32 {
    let archive = folder.appending(path: "archive.zip")
    try data.write(to: archive)
    let process = Process()
    process.executableURL = URL(filePath: "/usr/bin/ditto")
    process.arguments = ["-x", "-k", archive.path(percentEncoded: false), folder.appending(path: "out").path(percentEncoded: false)]
    try process.run()
    process.waitUntilExit()
    return process.terminationStatus
}

func jsonObject(_ url: URL) throws -> [String: Any] {
    try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
}

// MARK: Tests

@Test("Les titres d'écran sont « 01 », « 02 Nom »… et le titre d'export suit la portée")
func exportSource() async throws {
    try await withTemporaryFolder { root in
        let session = try makeSession(in: root)
        let all = export(session)
        #expect(all.flows.map(\.name) == ["Onboarding", "Paywall"])
        #expect(all.flows[0].screens.map(\.title) == ["01", "02 Choix des artistes", "03"])
        #expect(all.title == "Spotify – \(session.document.folderName)")
        #expect(export(session, flows: [session.document.flows[1].id]).title == "Spotify – Paywall")
    }
}

@Test("Le ZIP est relu par l'outil du système, contenus et noms UTF-8 intacts")
func zip() async throws {
    try await withTemporaryFolder { folder in
        var writer = ZipWriter()
        writer.add("document.json", Data("{}".utf8))
        writer.add("images/écran 1.png", Data(repeating: 7, count: 10_000))
        let status = try unzip(writer.finish(), into: folder)
        #expect(status == 0)
        let out = folder.appending(path: "out")
        #expect(try Data(contentsOf: out.appending(path: "document.json")) == Data("{}".utf8))
        #expect(try Data(contentsOf: out.appending(path: "images/écran 1.png")) == Data(repeating: 7, count: 10_000))
    }
}

@Test("Sketch : une page par flow, un artboard nommé par écran dans l'ordre, chaque image présente")
func sketch() async throws {
    try await withTemporaryFolder { root in
        let session = try makeSession(in: root)
        let data = try SketchExporter.sketch(export(session))
        let work = root.appending(path: "work")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let status = try unzip(data, into: work)
        #expect(status == 0)
        let out = work.appending(path: "out")

        let document = try jsonObject(out.appending(path: "document.json"))
        let pages = try #require(document["pages"] as? [[String: Any]])
        #expect(pages.count == 2)
        var names: [[String]] = []
        for reference in pages {
            let path = try #require(reference["_ref"] as? String)
            let page = try jsonObject(out.appending(path: path + ".json"))
            #expect(page["_class"] as? String == "page")
            let artboards = try #require(page["layers"] as? [[String: Any]])
            names.append(artboards.compactMap { $0["name"] as? String })
            let xs = artboards.compactMap { ($0["frame"] as? [String: Any])?["x"] as? Double }
            #expect(xs == xs.sorted()) // de gauche à droite dans l'ordre
            for artboard in artboards {
                let frame = try #require(artboard["frame"] as? [String: Any])
                #expect(frame["width"] as? Double == 60 && frame["height"] as? Double == 130) // 120×260 px à l'échelle 2
                let bitmap = try #require((artboard["layers"] as? [[String: Any]])?.first)
                let image = try #require((bitmap["image"] as? [String: Any])?["_ref"] as? String)
                #expect(FileManager.default.fileExists(atPath: out.appending(path: image).path(percentEncoded: false)))
            }
        }
        #expect(names == [["01", "02 Choix des artistes", "03"], ["01", "02"]])
        let meta = try jsonObject(out.appending(path: "meta.json"))
        #expect((meta["pagesAndArtboards"] as? [String: Any])?.count == 2)
        #expect(meta["version"] as? Int == SketchExporter.formatVersion)
    }
}

@Test("PDF : page de titre puis un écran par page, ou des grilles de 4")
func pdf() async throws {
    try await withTemporaryFolder { root in
        let session = try makeSession(in: root)
        let single = try #require(PDFExporter.pdf(export(session), layout: .onePerPage))
        #expect(PDFDocument(data: single)?.pageCount == 1 + 5)
        let grid = try #require(PDFExporter.pdf(export(session), layout: .grid(columns: 4)))
        #expect(PDFDocument(data: grid)?.pageCount == 1 + 2) // une page par flow (3 et 2 écrans tiennent sur une page)
        let page = try #require(PDFDocument(data: single)?.page(at: 1))
        #expect(page.bounds(for: .mediaBox).size == CGSize(width: 60 + 72, height: 130 + 72 + 28))
    }
}

@Test("Planche : dimensions selon échelle, colonnes, marges ; échelle réduite au-delà de 32 000 px")
func contactSheet() async throws {
    try await withTemporaryFolder { root in
        let flow = export(try makeSession(in: root)).flows[0] // 3 écrans 120×260
        var options = ContactSheet.Options()
        options.scale = 1
        options.captions = .none
        options.showsTitle = false
        let row = try #require(ContactSheet.render(flow, title: "", options: options))
        #expect(row.image.width == 2 * 120 + 3 * 120 + 2 * 80 && row.image.height == 2 * 120 + 260)

        options.maxColumns = 2
        let wrapped = try #require(ContactSheet.render(flow, title: "", options: options))
        #expect(wrapped.image.width == 2 * 120 + 2 * 120 + 80 && wrapped.image.height == 2 * 120 + 2 * 260 + 80)

        options.scale = 100 // 3 écrans de 12 000 px de large : la planche dépasserait 32 000 px
        let huge = try #require(ContactSheet.render(flow, title: "", options: options))
        #expect(huge.scale < 100)
        #expect(max(huge.image.width, huge.image.height) <= 32_000)
    }
}

@Test("JSON : la session est identique à session.json ; la bibliothèque regroupe par app, sans OCR si demandé")
func json() async throws {
    try await withTemporaryFolder { root in
        let session = try makeSession(in: root)
        _ = try SessionFolder.create(in: root, app: "Deezer", device: .init(name: "iPhone"), firstFlow: "Flow 1")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        #expect(try decoder.decode(SessionDocument.self, from: JSONExporter.session(session.document)) == session.document)

        let library = try JSONSerialization.jsonObject(with: JSONExporter.library(root: root, includesOCR: false)) as? [String: Any]
        let apps = try #require(library?["apps"] as? [[String: Any]])
        #expect(apps.compactMap { $0["name"] as? String } == ["Deezer", "Spotify"])
        let text = String(decoding: try JSONExporter.library(root: root, includesOCR: false), as: UTF8.self)
        #expect(!text.contains("Bienvenue"))
        #expect(String(decoding: try JSONExporter.library(root: root), as: UTF8.self).contains("Bienvenue"))
    }
}
