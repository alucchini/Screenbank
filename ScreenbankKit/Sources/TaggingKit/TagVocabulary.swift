import FoundationModels

// Vocabulaire des tags (voir .claude/06-tagging-search.md). Clés stables en anglais, libellés en français.
// Le modifier = modifier ce fichier.

@Generable
public enum ScreenType: String, CaseIterable, Sendable {
    case splash, onboarding, login, signup, permission, home, list, detail, search, filter, profile, settings
    case paywall, checkout, confirmation, empty, error, loading, editor, chat, notifications, media, map, share
    case stats, help

    public var label: String {
        switch self {
        case .splash: "Lancement"
        case .onboarding: "Onboarding"
        case .login: "Connexion"
        case .signup: "Inscription"
        case .permission: "Demande d'autorisation"
        case .home: "Accueil / Feed"
        case .list: "Liste"
        case .detail: "Détail"
        case .search: "Recherche"
        case .filter: "Filtres / Tri"
        case .profile: "Profil"
        case .settings: "Réglages"
        case .paywall: "Paywall / Abonnement"
        case .checkout: "Panier / Paiement"
        case .confirmation: "Confirmation / Succès"
        case .empty: "État vide"
        case .error: "Erreur"
        case .loading: "Chargement"
        case .editor: "Création / Édition"
        case .chat: "Messagerie"
        case .notifications: "Notifications"
        case .media: "Lecteur média"
        case .map: "Carte"
        case .share: "Partage"
        case .stats: "Statistiques"
        case .help: "Aide / Support"
        }
    }
}

@Generable
public enum ComponentType: String, CaseIterable, Sendable {
    case tabBar, navBar, searchBar, toolbar, sheet, alert, actionSheet, contextMenu, form, textField, button
    case card, list, grid, carousel, segmentedControl, toggle, picker, slider, fab, toast, badge, avatar, chart
    case video, mapView, keyboard, pageControl, progress

    public var label: String {
        switch self {
        case .tabBar: "Barre d'onglets"
        case .navBar: "Barre de navigation"
        case .searchBar: "Barre de recherche"
        case .toolbar: "Barre d'outils"
        case .sheet: "Modale / Sheet"
        case .alert: "Alerte"
        case .actionSheet: "Menu d'actions"
        case .contextMenu: "Menu contextuel"
        case .form: "Formulaire"
        case .textField: "Champ de texte"
        case .button: "Bouton principal"
        case .card: "Carte"
        case .list: "Liste"
        case .grid: "Grille"
        case .carousel: "Carrousel"
        case .segmentedControl: "Contrôle segmenté"
        case .toggle: "Interrupteur"
        case .picker: "Sélecteur"
        case .slider: "Curseur"
        case .fab: "Bouton flottant"
        case .toast: "Bannière / Toast"
        case .badge: "Badge"
        case .avatar: "Avatar"
        case .chart: "Graphique"
        case .video: "Vidéo"
        case .mapView: "Carte géographique"
        case .keyboard: "Clavier"
        case .pageControl: "Pagination"
        case .progress: "Progression"
        }
    }
}

public enum TagVocabulary {
    public static let screenTypeKind = "screenType"
    public static let componentKind = "component"
    public static let customKind = "custom"

    /// Catégories de l'App Store (portées par l'app, pas par l'écran).
    public static let appCategories: [(key: String, label: String)] = [
        ("books", "Livres"), ("business", "Économie et entreprise"), ("developer", "Outils de développement"),
        ("education", "Éducation"), ("entertainment", "Divertissement"), ("finance", "Finance"),
        ("food", "Cuisine et boissons"), ("games", "Jeux"), ("design", "Graphisme et design"),
        ("health", "Santé et forme"), ("kids", "Enfants"), ("lifestyle", "Style de vie"), ("medical", "Médecine"),
        ("music", "Musique"), ("navigation", "Navigation"), ("news", "Actualités"), ("photo", "Photo et vidéo"),
        ("productivity", "Productivité"), ("reference", "Référence"), ("shopping", "Shopping"),
        ("social", "Réseaux sociaux"), ("sports", "Sports"), ("travel", "Voyages"), ("utilities", "Utilitaires"),
        ("weather", "Météo"),
    ]

    /// `screenType:login`
    public static func key(kind: String, name: String) -> String { "\(kind):\(name)" }

    /// Libellé affichable d'une clé `kind:name` (le nom brut pour un tag libre).
    public static func label(for key: String) -> String {
        let parts = key.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return key }
        switch parts[0] {
        case screenTypeKind: return ScreenType(rawValue: parts[1])?.label ?? parts[1]
        case componentKind: return ComponentType(rawValue: parts[1])?.label ?? parts[1]
        default: return parts[1]
        }
    }

    public static func categoryLabel(for key: String?) -> String? {
        key.flatMap { key in appCategories.first { $0.key == key }?.label }
    }
}
