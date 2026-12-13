import LibraryKit
import SwiftUI
import TaggingKit

/// Bibliothèque : barre latérale (Apps > Sessions > Flows), grille d'écrans, inspecteur.
struct LibraryView: View {
    @Bindable var library: LibraryModel
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        NavigationSplitView {
            LibrarySidebar(library: library)
                .navigationSplitViewColumnWidth(min: 200, ideal: 250)
        } detail: {
            if library.root == nil {
                ContentUnavailableView {
                    Label("Aucune bibliothèque", systemImage: "folder.badge.questionmark")
                } description: {
                    Text("Choisis le dossier où ranger les captures (Réglages ⌘, ou au démarrage d'une capture).")
                }
            } else {
                ScreenGrid(library: library, item: library.sidebarSelection ?? .all)
                    .id(library.sidebarSelection)
                    .searchable(
                        text: $library.searchText, tokens: $library.searchTokens,
                        suggestedTokens: .constant(library.suggestedTokens), placement: .toolbar,
                        prompt: "Texte, tag, app, période…"
                    ) { token in
                        Label(token.label, systemImage: token.systemImage)
                    }
                    .searchFocused($isSearchFocused)
                    .onChange(of: library.searchFocusRequest) { isSearchFocused = true }
            }
        }
        .inspector(isPresented: $library.isInspectorPresented) {
            LibraryInspector(library: library)
                .inspectorColumnWidth(min: 240, ideal: 280)
        }
        .sheet(item: $library.exportScope) { scope in
            ExportSheet(library: library, scope: scope)
        }
        .alert("Renommer", isPresented: isRenaming) {
            TextField("Nom", text: renameText)
            Button("Renommer") { library.commitRename() }
            Button("Annuler", role: .cancel) { library.rename = nil }
        }
        .confirmationDialog("Mettre à la Corbeille ?", isPresented: isDeleting) {
            Button("Mettre à la Corbeille", role: .destructive) { library.confirmDeletion() }
        } message: {
            Text("Le dossier et toutes ses captures vont dans la Corbeille du Finder.")
        }
        .alert("Erreur", isPresented: hasError) {
            Button("OK") { library.errorMessage = nil }
        } message: {
            Text(library.errorMessage ?? "")
        }
        .alert("Réimportation terminée", isPresented: hasReport) {
            Button("OK") { library.report = nil }
        } message: {
            Text(reportSummary)
        }
    }

    private var isRenaming: Binding<Bool> {
        Binding { library.rename != nil } set: { if !$0 { library.rename = nil } }
    }

    private var renameText: Binding<String> {
        Binding { library.rename?.text ?? "" } set: { library.rename?.text = $0 }
    }

    private var isDeleting: Binding<Bool> {
        Binding { library.pendingDeletion != nil } set: { if !$0 { library.pendingDeletion = nil } }
    }

    private var hasError: Binding<Bool> {
        Binding { library.errorMessage != nil } set: { if !$0 { library.errorMessage = nil } }
    }

    private var hasReport: Binding<Bool> {
        Binding { library.report != nil } set: { if !$0 { library.report = nil } }
    }

    private var reportSummary: String {
        guard let report = library.report else { return "" }
        var lines = ["\(report.sessions) sessions, \(report.screens) écrans importés."]
        if report.missingFiles > 0 { lines.append("\(report.missingFiles) fichiers manquants (ignorés).") }
        if !report.unreferencedFiles.isEmpty { lines.append("\(report.unreferencedFiles.count) PNG non référencés.") }
        if !report.unreadableSessions.isEmpty {
            lines.append("Sans session.json lisible : \(report.unreadableSessions.joined(separator: ", ")).")
        }
        return lines.joined(separator: "\n")
    }
}
