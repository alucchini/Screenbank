# 06 — Tagging et recherche (TaggingKit)

## Mise en œuvre (phase 5)
- **Analyse en tâche de fond** (`ScreenEnricher`, app) : après chaque capture, un écran à la fois : OCR → zones à flouter → fichier visible refait depuis l'original → suggestions. Le fichier visible reste donc non flouté quelques secondes après la capture. Réglages relus à chaque écran.
- Écrans existants : clic droit / menu Bibliothèque > « Analyser » (sans sélection : tout ce qui est affiché).
- Mesuré sur vraies captures (1206×2622) : OCR ~0,25 s, suggestions ~1,5 s par écran.
- Pas de modèle SwiftData `Tag` : `Screen.tags` (clés `kind:name`), `pendingSuggestions` et `pendingCount` (filtrable) suffisent ; la recherche (phase 6) passera par `searchText`.
- Pas de protocole `TagSuggester` : le prompt est testé directement, le filtrage des suggestions (posées / rejetées) est dans `SessionFolder`.

## OCR
- Vision, API Swift : `RecognizeTextRequest`, niveau `.accurate`, langues `fr-FR` + `en-US`, correction linguistique activée.
- Lancé sur l'original pleine résolution, **sans la barre de statut** (sinon « 09:41 » partout dans le texte et le prompt).
- Stocké : texte brut, lignes de haut en bas, dans `ocrText`. Les boîtes ne sont pas stockées (utilisées seulement pour le floutage et les indices de mise en page).

## Données personnelles (`PIIDetector`)
Sur chaque ligne OCR :
| Type | Méthode |
|---|---|
| E-mail | regex `[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}`, insensible à la casse |
| Téléphone | `NSDataDetector` (`.phoneNumber`) |
| Carte bancaire | regex `(?:\d[ -]?){13,19}` + contrôle de Luhn |

Rectangle de la sous-chaîne : `boundingBox(for: range)` du texte reconnu → pixels → ProcessingKit.

## Vocabulaire
Clés stables en anglais (code, JSON), libellés en français (UI). Défini dans `TagVocabulary.swift` : le modifier = modifier le code.

**Types d'écran** (`screenType`)
splash Lancement · onboarding Onboarding · login Connexion · signup Inscription · permission Demande d'autorisation · home Accueil / Feed · list Liste · detail Détail · search Recherche · filter Filtres / Tri · profile Profil · settings Réglages · paywall Paywall / Abonnement · checkout Panier / Paiement · confirmation Confirmation / Succès · empty État vide · error Erreur · loading Chargement · editor Création / Édition · chat Messagerie · notifications Notifications · media Lecteur média · map Carte · share Partage · stats Statistiques · help Aide / Support

**Composants** (`component`)
tabBar Barre d'onglets · navBar Barre de navigation · searchBar Barre de recherche · toolbar Barre d'outils · sheet Modale / Sheet · alert Alerte · actionSheet Menu d'actions · contextMenu Menu contextuel · form Formulaire · textField Champ de texte · button Bouton principal · card Carte · list Liste · grid Grille · carousel Carrousel · segmentedControl Contrôle segmenté · toggle Interrupteur · picker Sélecteur · slider Curseur · fab Bouton flottant · toast Bannière / Toast · badge Badge · avatar Avatar · chart Graphique · video Vidéo · mapView Carte géographique · keyboard Clavier · pageControl Pagination · progress Progression

**Catégories d'app** (portées par l'App, pas par l'écran — catégories de l'App Store)
books Livres · business Économie et entreprise · developer Outils de développement · education Éducation · entertainment Divertissement · finance Finance · food Cuisine et boissons · games Jeux · design Graphisme et design · health Santé et forme · kids Enfants · lifestyle Style de vie · medical Médecine · music Musique · navigation Navigation · news Actualités · photo Photo et vidéo · productivity Productivité · reference Référence · shopping Shopping · social Réseaux sociaux · sports Sports · travel Voyages · utilities Utilitaires · weather Météo

**Tags libres** (`custom`) : texte libre, autocomplété depuis les tags déjà utilisés.

## Tags manuels
Inspecteur : chips par type ; ajout par menu (types, composants) ou champ autocomplété (libres). Multi-sélection dans la grille → appliquer / retirer un tag sur tous les écrans choisis.

## Suggestions automatiques (Foundation Models)
- Après l'OCR, en tâche de fond `.utility`, une requête par écran, une à la fois.
- `SystemLanguageModel.default.availability` différent de `.available` → pas de suggestions, message discret dans les Réglages.
- Résultat → `pendingSuggestions`, sans les tags déjà posés ni ceux déjà rejetés pour cet écran.
- UI : chips en pointillés avec ✓ / ✗ ; « Tout accepter » au niveau du flow ; entrée « À valider » dans la barre latérale. Accepter → tag `source: ai`. Rejeter → `rejectedSuggestions`.

### Sortie guidée
```swift
@Generable enum ScreenType: String, CaseIterable { case splash, onboarding, login, /* … */ help }
@Generable enum ComponentType: String, CaseIterable { case tabBar, navBar, /* … */ progress }

@Generable struct ScreenTagSuggestion {
    @Guide(description: "The single screen type that best describes this screen. Add a second one only if the screen clearly serves two purposes.", .maximumCount(2))
    var screenTypes: [ScreenType]
    @Guide(description: "UI components clearly visible on this screen. Leave out 'button' unless there is a large call-to-action button.", .maximumCount(6))
    var components: [ComponentType]
}
```
Le modèle ne peut renvoyer que des valeurs des enums : pas de tag inventé. Les descriptions des `@Guide` pèsent plus que les instructions : avec « The 1 or 2… », il ajoutait presque toujours « accueil » et « bouton ».

### Instructions de session
```
You label screenshots of iOS apps for a personal design-reference library.
You get the text read on the screen (OCR) with its position, and simple layout hints.
Answer only with the allowed values. Prefer a few confident labels over many guesses.
Never add a component that the text or the hints do not support.
Use "home" only for the main landing screen of the app, not for any list.
Use "button" only when a prominent call-to-action button is visible (e.g. "Continue", "Subscribe").
Describe what the screen is for, not which app it belongs to.
```

Résultat sur 6 écrans réels de Réglages (2026-11-06) : « Réglages » + liste / barre de navigation partout, « Connexion » + champ de texte pour l'écran du code ; « accueil » seulement sur l'écran principal de Réglages.

### Prompt par écran
```
App: {appName} ({appCategory, or "unknown category"})
Flow: {flowName}, screen {order} of {count}
Screen: {width}×{height} px, {portrait|landscape}
Layout hints:
{one line per hint}
On-screen text, top to bottom, as [zone] text:
{[top|middle|bottom] line}
```
Texte tronqué à ~1 500 caractères (fenêtre de contexte ~4 k tokens ; instructions + prompt < 1 k).

Indices de mise en page (`LayoutHints`), calculés depuis les boîtes OCR par heuristiques simples :
- 3 à 5 libellés courts alignés dans les 10 % du bas → « likely tab bar »
- grand titre dans les 20 % du haut → « large title »
- libellés « E-mail », « Mot de passe », « Password »… → « text fields »
- texte court centré en bas (« Continuer », « Suivant », « S'abonner »…) → « primary button at bottom »
- prix, « par mois », « /an » → « pricing text »
- moins de 3 lignes de texte → « mostly visual or empty »

## Recherche (phase 6, en place)
- `Screen.searchText` (LibraryKit `SearchIndex`) = app + clé de catégorie + dossier de session + flow + nom d'écran + clés et noms des tags + `ocrText`, en minuscules sans accents. Calculé à l'indexation (chaque modification réindexe la session entière). `appName` et `appCategory` sont aussi recopiés sur `Screen` pour filtrer sans parcourir les relations.
- Les **libellés français** ne sont pas dans l'index (LibraryKit ne dépend pas de TaggingKit) : c'est la requête qui étend chaque mot aux clés dont le libellé le contient (« abonnement » → `screentype:paywall`, « musique » → `music`).
- Requête (TaggingKit `SearchQuery`) : mots en ET ; chaque mot présent tel quel ou via une clé étendue. Jetons en ET : tag, app, catégorie, mode de capture, période (aujourd'hui, 7 j, 30 j).
- Filtrage **en mémoire** sur les écrans de l'élément choisi dans la barre latérale (pas de `#Predicate` : nombre de mots variable). Recherche d'octets (`memmem`) sur le texte replié, ~10× plus rapide que `String.contains` : **5 000 écrans × 4 Ko de texte en < 50 ms** (test). `// ponytail:` au-delà de ~100 k écrans, index plein texte (SQLite FTS).
- UI : `.searchable(text:tokens:suggestedTokens:)` dans la barre d'outils, ⌘F (menu Bibliothèque > Rechercher) ; jetons proposés pendant la frappe ; « Aucun résultat » natif.
- Changement de modèles SwiftData → `indexVersion` (LibraryModel) : l'index est reconstruit au lancement, sinon les nouveaux champs restent vides sur les écrans existants.

## Tests
- PII : e-mails, téléphones FR et internationaux, cartes valides / invalides (Luhn), faux positifs (numéros de commande).
- OCR : fixture au texte connu (fr + en) → lignes attendues.
- `LayoutHints` : boîtes OCR fabriquées → indices attendus.
- Suggestions : `TagSuggester` factice ; filtrage des tags déjà posés ou rejetés.
- Recherche : `searchText` (accents, casse), requêtes multi-mots + filtres sur base en mémoire.
