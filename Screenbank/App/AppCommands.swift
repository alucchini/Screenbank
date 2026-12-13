import AppKit
import CaptureKit
import ProcessingKit
import SwiftUI

/// Menus et raccourcis (voir .claude/08-ui-ux.md). Personnalisables dans Réglages Système > Clavier.
struct AppCommands: Commands {
    let model: AppModel

    private var capture: CaptureModel { model.capture }
    private var library: LibraryModel { model.library }
    private var isCapturing: Bool { model.mode == .capture && capture.isSessionActive }
    private var hasSelection: Bool { model.mode == .library && !library.selection.isEmpty }

    var body: some Commands {
        // ⌘Z annule la dernière capture en mode Capture ; ailleurs, annulation normale (champs de texte).
        CommandGroup(replacing: .undoRedo) {
            if model.mode == .capture && capture.canUndoCapture {
                Button("Annuler la dernière capture") { capture.undoLastCapture() }
                    .keyboardShortcut("z")
            } else {
                Button("Annuler") { NSApp.sendAction(Selector(("undo:")), to: nil, from: nil) }
                    .keyboardShortcut("z")
            }
            Button("Rétablir") { NSApp.sendAction(Selector(("redo:")), to: nil, from: nil) }
                .keyboardShortcut("z", modifiers: [.command, .shift])
        }

        CommandGroup(before: .toolbar) {
            Button("Bibliothèque") { model.mode = .library }
                .keyboardShortcut("1")
            Button("Capture") { model.mode = .capture }
                .keyboardShortcut("2")
            Divider()
            Button("Agrandir les miniatures") { library.thumbnailSize = min(400, library.thumbnailSize + 40) }
                .keyboardShortcut("+")
            Button("Réduire les miniatures") { library.thumbnailSize = max(80, library.thumbnailSize - 40) }
                .keyboardShortcut("-")
            Divider()
        }

        InspectorCommands()

        CommandMenu("Bibliothèque") {
            Button("Rechercher") {
                model.mode = .library
                library.searchFocusRequest += 1
            }
            .keyboardShortcut("f")
            Button("Exporter…") {
                model.mode = .library
                library.beginExport()
            }
            .keyboardShortcut("e")
            .disabled(library.root == nil)
            Divider()
            Button("Renommer…") {
                if let id = library.selection.first { library.beginRename(.screen(id)) }
            }
            .disabled(!hasSelection || library.selection.count != 1)
            Button("Nouveau flow à partir de la sélection") { library.newFlow(from: library.selection) }
                .keyboardShortcut("n", modifiers: [.command, .option])
                .disabled(!hasSelection)
            Button("Afficher dans le Finder") {
                library.reveal(library.selectedScreens.compactMap(library.url(of:)))
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .disabled(!hasSelection)
            Button("Mettre à la Corbeille") { library.delete(library.selection) }
                .keyboardShortcut(.delete)
                .disabled(!hasSelection)
            Divider()
            // Sans sélection : tout ce qui est affiché (session, app, « À valider »…).
            Button("Analyser (texte, floutage, tags)") { library.analyze(library.commandTargets) }
                .disabled(model.mode != .library)
            Button("Accepter les suggestions") { library.acceptSuggestions(for: library.commandTargets) }
                .disabled(model.mode != .library)
            Divider()
            Button("Recadrer la barre de statut") { library.setStatusBar(.crop, for: library.selection) }
                .disabled(!hasSelection)
            Button("Restaurer la barre de statut") { library.setStatusBar(.keep, for: library.selection) }
                .disabled(!hasSelection)
            Divider()
            Button("Réimporter depuis le dossier") { library.reimport() }
                .disabled(library.root == nil)
        }

        CommandMenu("Capture") {
            Button(capture.toggleTitle) {
                model.mode = .capture
                capture.toggle()
            }
            .keyboardShortcut("r")
            .disabled(!capture.canToggle)

            Button("Arrêter la session") { capture.stop() }
                .keyboardShortcut(".")
                .disabled(!capture.isSessionActive)

            Divider()

            Button("Capturer maintenant") { capture.captureNow() }
                .keyboardShortcut(.return)
                .disabled(!isCapturing)
            Button("Nouveau flow") { capture.newFlow() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(!isCapturing)

            Divider()

            Toggle("Ignorer la barre de statut", isOn: Bindable(capture).ignoresStatusBar)
            Toggle("Ignorer le clavier", isOn: Bindable(capture).ignoresKeyboard)
                .keyboardShortcut("k", modifiers: [.command, .option])
            Button("Dessiner une zone à ignorer") {
                model.mode = .capture
                capture.isDrawingZone = true
            }
            .keyboardShortcut("m", modifiers: [.command, .option])
        }
    }
}
