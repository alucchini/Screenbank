import LibraryKit
import SwiftData
import SwiftUI
import TaggingKit

/// Barre latérale : Apps > Sessions > Flows, en arborescence native (chaque ligne est sélectionnable).
struct LibrarySidebar: View {
    @Bindable var library: LibraryModel
    @Query(sort: \AppEntry.name) private var apps: [AppEntry]
    @Query(filter: #Predicate<Screen> { $0.pendingCount > 0 }) private var pendingScreens: [Screen]

    private struct Node: Identifiable {
        let id: SidebarItem
        let title: String
        let systemImage: String
        var count: Int?
        var children: [Node]?
    }

    private var tree: [Node] {
        apps.map { app in
            Node(id: .app(app.name), title: app.name, systemImage: "app.dashed", children:
                app.sessions.sorted { $0.startedAt > $1.startedAt }.map { session in
                    Node(
                        id: .session(session.id), title: session.folderName,
                        systemImage: session.id == library.lockedSessionID ? "record.circle" : "calendar",
                        children: session.sortedFlows.map { flow in
                            Node(id: .flow(flow.id), title: flow.name, systemImage: "rectangle.stack", count: flow.screens.count)
                        })
                })
        }
    }

    var body: some View {
        List(selection: $library.sidebarSelection) {
            Section("Bibliothèque") {
                Label("Tous les écrans", systemImage: "square.grid.2x2").tag(SidebarItem.all)
                Label("Récents (7 jours)", systemImage: "clock").tag(SidebarItem.recent)
                Label("À valider", systemImage: "sparkles")
                    .badge(pendingScreens.count)
                    .tag(SidebarItem.pending)
            }
            Section("Apps") {
                OutlineGroup(tree, children: \.children) { node in
                    row(node)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if library.analysisPending > 0 {
                Label("Analyse : ^[\(library.analysisPending) écran](inflect: true) en attente", systemImage: "text.viewfinder")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
        }
    }

    @ViewBuilder private func row(_ node: Node) -> some View {
        let label = Label(node.title, systemImage: node.systemImage)
            .badge(node.count ?? 0)
            .tag(node.id)
        switch node.id {
        case .app(let name):
            label.contextMenu {
                Button("Renommer…") { library.beginRename(.app(name)) }
                Menu("Catégorie") {
                    Button("Aucune") { library.setCategory(nil, ofApp: name) }
                    ForEach(TagVocabulary.appCategories, id: \.key) { category in
                        Button(category.label) { library.setCategory(category.key, ofApp: name) }
                    }
                }
                Button("Afficher dans le Finder") {
                    let folder = library.app(name)?.sessions.first.flatMap(library.url(of:))?.deletingLastPathComponent()
                    library.reveal(folder.map { [$0] } ?? [])
                }
                Divider()
                Button("Mettre à la Corbeille…", role: .destructive) { library.pendingDeletion = .app(name) }
            }
        case .session(let id):
            label.contextMenu {
                Button("Exporter…") { library.exportScope = .session(id) }
                Button("Renommer…") { library.beginRename(.session(id)) }
                Button("Afficher dans le Finder") {
                    library.reveal(library.session(id).flatMap(library.url(of:)).map { [$0] } ?? [])
                }
                Divider()
                Button("Mettre à la Corbeille…", role: .destructive) { library.pendingDeletion = .session(id) }
            }
        case .flow(let id):
            label
                .dropDestination(for: String.self) { (items: [String], _: CGPoint) -> Bool in
                    guard let flow = library.flow(id) else { return false }
                    return library.drop(items, onto: flow, before: nil)
                }
                .contextMenu {
                    Button("Exporter…") {
                        if let session = library.flow(id)?.session { library.exportScope = .flow(session: session.id, flow: id) }
                    }
                    Button("Renommer…") { library.beginRename(.flow(id)) }
                    Divider()
                    Button("Supprimer le flow et ses écrans", role: .destructive) {
                        if let flow = library.flow(id) { library.deleteFlow(flow) }
                    }
                }
        case .all, .recent, .pending:
            label
        }
    }
}
