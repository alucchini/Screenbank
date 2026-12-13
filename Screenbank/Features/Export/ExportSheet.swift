import ExportKit
import LibraryKit
import SwiftUI
import UniformTypeIdentifiers

/// Ce qu'on exporte.
enum ExportScope: Identifiable, Hashable {
    case flow(session: UUID, flow: UUID)
    case session(UUID)
    case library

    var id: Self { self }
}

/// Feuille d'export (⌘E) : planche PNG, PDF, Sketch (+ Figma) ou JSON.
struct ExportSheet: View {
    enum Format: String, CaseIterable, Identifiable {
        case contactSheet, pdf, sketch, json
        var id: Self { self }

        var label: LocalizedStringKey {
            switch self {
            case .contactSheet: "Planche PNG"
            case .pdf: "PDF"
            case .sketch: "Sketch (et Figma)"
            case .json: "JSON"
            }
        }

        var contentType: UTType {
            switch self {
            case .contactSheet: .png
            case .pdf: .pdf
            case .sketch: UTType(filenameExtension: "sketch", conformingTo: .zip) ?? .zip
            case .json: .json
            }
        }
    }

    let library: LibraryModel
    let scope: ExportScope
    @State private var format = Format.sketch
    @State private var sheet = ContactSheet.Options()
    @State private var pdfGrid = false
    @State private var pdfColumns = 4
    @State private var includesOCR = true
    @State private var file: ExportFile?
    @State private var isExporting = false
    @State private var isWorking = false
    @State private var errorMessage: String?
    @Environment(\.dismiss) private var dismiss

    private var formats: [Format] {
        switch scope {
        case .flow: Format.allCases
        case .session: [.pdf, .sketch, .json]
        case .library: [.json]
        }
    }

    private var scopeDescription: String {
        switch scope {
        case .flow(let session, let flow):
            "Flow « \(library.flow(flow)?.name ?? "") » · \(library.session(session)?.app?.name ?? "")"
        case .session(let id):
            "Session \(library.session(id)?.folderName ?? "") · \(library.session(id)?.app?.name ?? "")"
        case .library:
            "Toute la bibliothèque"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                LabeledContent("Exporter", value: scopeDescription)
                Picker("Format", selection: $format) {
                    ForEach(formats) { Text($0.label).tag($0) }
                }
                options
            }
            .formStyle(.grouped)

            HStack {
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                }
                Spacer()
                if isWorking { ProgressView().controlSize(.small) }
                Button("Annuler", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Exporter…") { Task { await prepare() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(isWorking)
            }
            .padding()
        }
        .frame(width: 520)
        .onAppear { if !formats.contains(format) { format = formats[0] } }
        .fileExporter(isPresented: $isExporting, document: file, contentType: format.contentType, defaultFilename: file?.name) { result in
            if case .failure(let error) = result { errorMessage = error.localizedDescription } else { dismiss() }
        }
    }

    @ViewBuilder private var options: some View {
        switch format {
        case .contactSheet:
            Picker("Échelle", selection: $sheet.scale) {
                Text("100 %").tag(1.0)
                Text("50 %").tag(0.5)
                Text("25 %").tag(0.25)
            }
            Stepper("Écrans par ligne : \(sheet.maxColumns)", value: $sheet.maxColumns, in: 1...30)
            Picker("Fond", selection: $sheet.background) {
                Text("Blanc").tag(ContactSheet.Background.white)
                Text("Noir").tag(ContactSheet.Background.black)
                Text("Transparent").tag(ContactSheet.Background.transparent)
            }
            Picker("Légendes", selection: $sheet.captions) {
                Text("Aucune").tag(ContactSheet.Captions.none)
                Text("Numéro").tag(ContactSheet.Captions.number)
                Text("Numéro et nom").tag(ContactSheet.Captions.numberAndName)
            }
            Toggle("Titre du flow en en-tête", isOn: $sheet.showsTitle)
        case .pdf:
            Picker("Mise en page", selection: $pdfGrid) {
                Text("Un écran par page").tag(false)
                Text("Grille (A4 paysage)").tag(true)
            }
            if pdfGrid { Stepper("Colonnes : \(pdfColumns)", value: $pdfColumns, in: 2...8) }
        case .sketch:
            Text("Une page par flow, un artboard par écran, nommés et dans l'ordre. Pour Figma : Fichier > Importer le .sketch.")
                .font(.callout)
                .foregroundStyle(.secondary)
        case .json:
            Toggle("Inclure le texte reconnu (OCR)", isOn: $includesOCR)
        }
    }

    /// Prépare le fichier hors du main thread, puis ouvre le panneau d'enregistrement.
    private func prepare() async {
        guard let root = library.root else { return }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            let (format, sheet, pdfLayout, includesOCR) = (format, sheet, pdfGrid ? PDFExporter.Layout.grid(columns: pdfColumns) : .onePerPage, includesOCR)
            switch scope {
            case .library:
                let data = try await Task.detached { try JSONExporter.library(root: root, includesOCR: includesOCR) }.value
                file = ExportFile(data: data, name: "Bibliothèque Screenbank.json")
            case .flow(let sessionID, _), .session(let sessionID):
                guard let session = library.session(sessionID), let url = library.url(of: session) else { return }
                let flowIDs: Set<UUID>? = if case .flow(_, let flow) = scope { [flow] } else { nil }
                let document = try await library.store.read(url) { $0.document }
                let export = ExportSession(document: document, sessionURL: url, flowIDs: flowIDs)
                let data = try await Task.detached { () throws -> Data in
                    let data: Data? = switch format {
                    case .contactSheet: export.flows.first.flatMap { ContactSheet.png($0, title: export.title, options: sheet) }
                    case .pdf: PDFExporter.pdf(export, layout: pdfLayout)
                    case .sketch: try SketchExporter.sketch(export)
                    case .json: try JSONExporter.session(document, includesOCR: includesOCR)
                    }
                    guard let data else { throw CocoaError(.fileWriteUnknown) }
                    return data
                }.value
                let extensionName = format.contentType.preferredFilenameExtension ?? "sketch"
                file = ExportFile(data: data, name: "\(export.title).\(extensionName)")
            }
            isExporting = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// Fichier déjà calculé, écrit tel quel par le panneau d'enregistrement.
nonisolated struct ExportFile: FileDocument {
    static let readableContentTypes: [UTType] = []
    static let writableContentTypes: [UTType] = [.png, .pdf, .json, .zip, UTType(filenameExtension: "sketch", conformingTo: .zip) ?? .zip]

    let data: Data
    let name: String

    init(data: Data, name: String) {
        self.data = data
        self.name = name
    }

    init(configuration: ReadConfiguration) throws {
        throw CocoaError(.featureUnsupported)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
