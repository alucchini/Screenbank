import LibraryKit
import ProcessingKit
import QuickLook
import SwiftData
import SwiftUI
import TaggingKit

/// Grille des écrans de l'élément choisi dans la barre latérale, groupés par flow.
struct ScreenGrid: View {
    @Bindable var library: LibraryModel
    let item: SidebarItem
    @Query private var screens: [Screen]
    @State private var modifiers: EventModifiers = []
    @State private var columns = 1
    @FocusState private var isFocused: Bool

    private struct Group: Identifiable {
        let id: String
        let title: String?
        let screens: [Screen]
    }

    init(library: LibraryModel, item: SidebarItem) {
        self.library = library
        self.item = item
        _screens = Query(filter: Self.filter(for: item), sort: \Screen.capturedAt, order: .reverse)
    }

    private static func filter(for item: SidebarItem) -> Predicate<Screen>? {
        switch item {
        case .all:
            return nil
        case .recent:
            let since = Date.now.addingTimeInterval(-7 * 24 * 3600)
            return #Predicate { $0.capturedAt > since }
        case .pending:
            return #Predicate { $0.pendingCount > 0 }
        case .app(let name):
            return #Predicate { $0.flow?.session?.app?.name == name }
        case .session(let id):
            return #Predicate { $0.flow?.session?.id == id }
        case .flow(let id):
            return #Predicate { $0.flow?.id == id }
        }
    }

    /// Tous / récents : du plus récent au plus ancien. Sinon : par session, flow, puis ordre.
    private func groups(of screens: [Screen]) -> [Group] {
        switch item {
        case .all, .recent, .pending:
            return [Group(id: "all", title: nil, screens: screens)]
        case .app, .session, .flow:
            let byFlow = Dictionary(grouping: screens) { $0.flow?.id }
            return byFlow.values
                .compactMap { screens -> (Flow, [Screen])? in screens.first?.flow.map { ($0, screens) } }
                .sorted { lhs, rhs in
                    let (left, right) = (lhs.0, rhs.0)
                    if left.session?.id != right.session?.id {
                        return (left.session?.startedAt ?? .distantPast) > (right.session?.startedAt ?? .distantPast)
                    }
                    return left.order < right.order
                }
                .map { flow, screens in
                    let title: String? = switch item {
                    case .flow: nil
                    case .app: "\(flow.session?.folderName ?? "") · \(flow.name)"
                    default: flow.name
                    }
                    return Group(id: flow.id.uuidString, title: title, screens: screens.sorted { $0.order < $1.order })
                }
        }
    }

    var body: some View {
        let query = library.searchQuery
        let found = query.isEmpty ? screens : screens.filter { library.matches($0, query) }
        let groups = groups(of: found)
        let ordered = groups.flatMap(\.screens)
        if screens.isEmpty {
            ContentUnavailableView("Aucun écran", systemImage: "photo.on.rectangle", description: Text("Les captures apparaissent ici."))
        } else if found.isEmpty {
            ContentUnavailableView.search(text: library.searchText)
        } else {
            keyboardHandling(grid(groups, ordered: ordered), ordered: ordered)
        }
    }

    private func grid(_ groups: [Group], ordered: [Screen]) -> some View {
        GeometryReader { geometry in
            ScrollView {
                LazyVGrid(columns: gridColumns, alignment: .leading, spacing: 20, pinnedViews: .sectionHeaders) {
                    ForEach(groups) { group in
                        Section {
                            ForEach(group.screens, id: \.id) { screen in cell(screen, ordered: ordered) }
                        } header: {
                            header(group.title)
                        }
                    }
                }
                .padding()
            }
            .onChange(of: geometry.size.width, initial: true) { _, width in
                columns = max(1, Int((width - 32 + 16) / (library.thumbnailSize + 16)))
            }
        }
    }

    private var gridColumns: [GridItem] {
        [GridItem(.adaptive(minimum: library.thumbnailSize, maximum: library.thumbnailSize), spacing: 16)]
    }

    @ViewBuilder private func header(_ title: String?) -> some View {
        if let title {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 6)
                .background(.background)
        }
    }

    /// Flèches, Espace (Coup d'œil), ↩ (renommer), ⌘A, ⌫.
    private func keyboardHandling(_ content: some View, ordered: [Screen]) -> some View {
        let ids = ordered.map(\.id)
        let urls = ordered.compactMap(library.url(of:))
        return content
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            .onModifierKeysChanged { _, new in modifiers = new }
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
                library.moveSelection(by: step(for: press.key), in: ids)
                return .handled
            }
            .onKeyPress(.space) {
                library.previewURL = library.selectedScreens.first.flatMap(library.url(of:))
                return .handled
            }
            .onKeyPress(.return) {
                guard library.selection.count == 1, let id = library.selection.first else { return .ignored }
                library.beginRename(.screen(id))
                return .handled
            }
            .onKeyPress(characters: ["a"]) { press in
                guard press.modifiers.contains(.command) else { return .ignored }
                library.selection = Set(ids)
                return .handled
            }
            .onDeleteCommand { library.delete(library.selection) }
            .quickLookPreview($library.previewURL, in: urls)
    }

    private func step(for key: KeyEquivalent) -> Int {
        switch key {
        case .leftArrow: -1
        case .rightArrow: 1
        case .upArrow: -columns
        default: columns
        }
    }

    private func cell(_ screen: Screen, ordered: [Screen]) -> some View {
        ScreenCell(
            screen: screen, url: library.url(of: screen), size: library.thumbnailSize,
            isSelected: library.selection.contains(screen.id))
            .onTapGesture {
                isFocused = true
                library.click(screen.id, in: ordered.map(\.id), modifiers: modifiers)
            }
            .accessibilityAction { // VoiceOver : activer = sélectionner (⌘ avec VO pour ajouter)
                library.click(screen.id, in: ordered.map(\.id), modifiers: modifiers)
            }
            .draggable(screen.id.uuidString)
            .dropDestination(for: String.self) { items, _ in
                guard let flow = screen.flow else { return false }
                return library.drop(items, onto: flow, before: screen.id)
            }
            .contextMenu { menu(for: screen) }
    }

    @ViewBuilder private func menu(for screen: Screen) -> some View {
        let targets = library.targets(for: screen.id)
        if targets.count == 1 {
            Button("Renommer…") { library.beginRename(.screen(screen.id)) }
        }
        if let session = screen.flow?.session {
            Menu("Déplacer vers") {
                ForEach(session.sortedFlows, id: \.id) { flow in
                    Button(flow.name) { library.move(Array(targets), to: flow) }
                }
            }
        }
        Menu("Tags") {
            Menu("Type d'écran") {
                ForEach(ScreenType.allCases, id: \.self) { type in
                    Button(type.label) { library.addTag(kind: TagVocabulary.screenTypeKind, name: type.rawValue, to: targets) }
                }
            }
            Menu("Composant") {
                ForEach(ComponentType.allCases, id: \.self) { component in
                    Button(component.label) { library.addTag(kind: TagVocabulary.componentKind, name: component.rawValue, to: targets) }
                }
            }
            Divider()
            Button("Accepter les suggestions") { library.acceptSuggestions(for: targets) }
        }
        Button("Analyser (texte, floutage, tags)") { library.analyze(targets) }
        Menu("Barre de statut") {
            Button("Recadrer") { library.setStatusBar(.crop, for: targets) }
            Button("Garder (restaurer l'original)") { library.setStatusBar(.keep, for: targets) }
        }
        Button("Nouveau flow à partir de la sélection") { library.newFlow(from: targets) }
        Button("Afficher dans le Finder") { library.reveal(library.screens(targets).compactMap(library.url(of:))) }
        Divider()
        Button("Mettre à la Corbeille", role: .destructive) { library.delete(targets) }
    }
}

struct ScreenCell: View {
    let screen: Screen
    let url: URL?
    let size: Double
    let isSelected: Bool
    @State private var image: CGImage?

    private var thumbnailKey: String { "\(screen.id)|\(screen.renderKey)" }

    private var title: String {
        let number = (screen.order + 1).formatted(.number.precision(.integerLength(2)))
        return screen.name.map { "\(number) \($0)" } ?? number
    }

    var body: some View {
        let aspect = screen.width > 0 ? Double(screen.height) / Double(screen.width) : 2.17
        VStack(spacing: 6) {
            ZStack {
                if let image {
                    Image(decorative: image, scale: 1).resizable().scaledToFit()
                } else {
                    Rectangle().fill(.quaternary)
                }
            }
            .frame(width: size, height: size * aspect)
            .clipShape(.rect(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: isSelected ? 3 : 1)
            }
            .overlay(alignment: .topTrailing) {
                if screen.pendingCount > 0 {
                    Image(systemName: "sparkles")
                        .padding(6)
                        .glassEffect()
                        .padding(6)
                        .accessibilityLabel("Suggestions à valider")
                }
            }
            Text(title)
                .font(.caption)
                .foregroundStyle(isSelected ? .primary : .secondary)
                .lineLimit(1)
                .frame(width: size)
        }
        .contentShape(.rect)
        .task(id: thumbnailKey) {
            if let url { image = await ThumbnailCache.shared.image(for: thumbnailKey, at: url) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Écran \(title), \(screen.flow?.name ?? "")")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
