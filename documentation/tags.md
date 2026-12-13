# Tags et suggestions

> **Statut :** Implémentée · **Depuis :** 2026-11-06 (phase 5) · **Modules :** `TaggingKit`, `LibraryKit`, `Screenbank/Pipeline`, `Screenbank/Features/Inspector`, `Screenbank/Features/Library`, `Screenbank/Features/Settings`

## Spécification

### À quoi ça sert
Je classe chaque écran par type (connexion, paywall…), par composants visibles (barre d'onglets, carte…) et par tags libres, pour le retrouver ensuite.
Après chaque capture, le modèle local d'Apple propose des tags. Je les accepte ou je les rejette, sans rien taper.
Chaque app peut aussi recevoir une catégorie de l'App Store.

### Comportement attendu
- Je pose un type d'écran ou un composant depuis un menu, ou je tape un tag libre (autocomplété avec ceux déjà utilisés).
- Je sélectionne plusieurs écrans : les tags communs s'affichent ; ce que j'ajoute ou retire s'applique à tous.
- Après l'OCR d'une capture, des suggestions apparaissent : icône ✨ sur la miniature, écran listé dans « À valider ».
- J'accepte une suggestion (✓) : elle devient un tag d'origine `ai`. Je la rejette (✗) : elle ne sera plus jamais proposée pour cet écran.
- « Tout accepter » accepte les suggestions d'un écran ; le menu accepte celles de toute la sélection ou de tout ce qui est affiché.
- Un tag déjà posé n'est jamais suggéré ; un tag posé à la main retire la suggestion identique.
- Le modèle ne peut répondre qu'avec des valeurs du vocabulaire : aucun tag inventé.
- Modèle indisponible (Apple Intelligence désactivé, Mac non compatible…) : pas de suggestions, le reste de l'analyse continue, la raison s'affiche dans les Réglages.

### Critères d'acceptation
- [x] Un tag n'est posé qu'une fois par écran ; le retirer d'un écran ne touche pas les autres (test).
- [x] Suggestions sans doublon, sans tag déjà posé ni suggestion rejetée ; accepter crée des tags `ai` (test).
- [x] Libellés français des clés de tags et de catégories (test).
- [x] Indices de mise en page (barre d'onglets, titre, champs, prix, bouton) et prompt borné (tests).
- [x] Suggestions cohérentes sur de vrais écrans (6 écrans de Réglages, puis 11 écrans analysés dans l'app, 2026-11-06).
- [x] Accepter / rejeter / tout accepter / tag libre essayés dans l'app (2026-11-06).

### Hors périmètre
- Pas de suggestion de tags libres ni de catégorie d'app : le modèle ne propose que des types d'écran et des composants.
- Pas d'analyse de l'image par le modèle : il ne voit que le texte OCR, sa position et des indices de mise en page.
- Pas de renommage ni de fusion de tags.

## Réalisation

### Utilisation
- **Inspecteur, un écran** :
  - section « Suggestions » (✨) : une ligne par suggestion avec ✓ « Accepter » et ✗ « Rejeter », puis « Tout accepter » ;
  - section « Tags » : chaque tag avec ✕ pour le retirer, menus « Ajouter un type d'écran » et « Ajouter un composant », champ « Tag libre » (↩ ou bouton « Ajouter »).
- **Inspecteur, plusieurs écrans** : « Tags communs (appliqués à tous) », « Analyser (texte, floutage, tags) », « Accepter toutes les suggestions » s'il y en a.
- **Clic droit sur des miniatures** : Tags ▸ Type d'écran ▸ / Composant ▸ / « Accepter les suggestions ». S'applique à toute la sélection si l'écran cliqué en fait partie.
- **Menu Bibliothèque** : « Accepter les suggestions » (la sélection, sinon tout ce qu'affiche la barre latérale : un flow, une session, « À valider »…). Pas de raccourci.
- **Barre latérale** : « À valider » (✨), avec en badge le nombre d'écrans qui ont des suggestions.
- **Catégorie d'app** : clic droit sur l'app > Catégorie ▸, ou inspecteur de session (« Catégorie de l'app »). « Aucune » l'efface.
- **Réglages > Tags** :
  - « Suggérer des tags après chaque capture » (`suggestTags`, activé par défaut) ;
  - état du modèle : « Modèle local d'Apple disponible », ou la raison de l'indisponibilité.

### Comment ça marche
**Vocabulaire** ([TagVocabulary.swift](../ScreenbankKit/Sources/TaggingKit/TagVocabulary.swift)) : clés stables en anglais, libellés français. Le modifier = modifier ce fichier.
- Clé d'un tag : `kind:name`. Exemples : `screenType:login`, `component:tabBar`, `custom:Mode sombre`.
- 26 types d'écran (`ScreenType`), 29 composants (`ComponentType`), tags libres (`custom`), 25 catégories App Store (`appCategories`).

**Suggestions**, dans `ScreenEnricher`, juste après l'OCR et le floutage (voir [analyse-texte-floutage.md](analyse-texte-floutage.md)) :
1. Ignorées si `suggestTags` est faux ou si `SystemLanguageModel.default.isAvailable` est faux.
2. Contexte : app, catégorie, flow, position (« screen 3 of 7 »), taille en pixels, orientation, lignes OCR.
3. Indices de mise en page (`LayoutHints`), calculés depuis les boîtes OCR :
   - 3 à 5 libellés courts (≤ 14 caractères) dans les 12 % du bas, étalés sur plus de la moitié de la largeur → barre d'onglets ;
   - ligne haute (> 2,5 % de la hauteur) dans les 20 % du haut → grand titre ;
   - « e-mail », « mot de passe », « password », « identifiant », « username » → champs d'identifiants ;
   - ligne qui commence par « Continuer », « Suivant », « Subscribe »…, centrée, dans le quart du bas → bouton principal en bas ;
   - prix (€, $, £), « par mois », « /an »… → texte de prix ;
   - moins de 3 lignes → écran surtout visuel ou vide.
4. Prompt (anglais) : contexte, indices, puis le texte ligne par ligne préfixé `[top]` (< 25 %), `[middle]` ou `[bottom]` (> 75 %). Texte coupé à 1 500 caractères (fenêtre de contexte ~4 k tokens).
5. Une `LanguageModelSession` neuve par écran, avec des instructions fixes (labels prudents, « home » seulement pour l'écran d'accueil, « button » seulement pour un vrai bouton d'action).
6. Génération guidée : `respond(to:generating: ScreenTagSuggestion.self)`. Les enums `ScreenType` et `ComponentType` sont `@Generable` : le modèle ne peut sortir que leurs valeurs. Au plus 2 types d'écran et 6 composants (`.maximumCount`). Les descriptions des `@Guide` pèsent plus que les instructions : c'est là qu'on règle le comportement.
7. Les clés renvoyées passent par `setSuggestions` : on retire les doublons, les tags déjà posés et les suggestions déjà rejetées, puis on remplace `pendingSuggestions`.

Mesuré sur vraies captures : ~1,5 s par écran.

**Accepter, rejeter, poser** ([SessionFolder.swift](../ScreenbankKit/Sources/LibraryKit/SessionFolder.swift)) :
- `acceptSuggestions(for:only:)` : toutes les suggestions, ou une seule, deviennent des tags `source: "ai"`, retirées de la liste.
- `rejectSuggestion` : retirée de la liste et ajoutée à `rejectedSuggestions`.
- `addTag` : tag `source: "manual"`, ajouté une seule fois, et retiré des suggestions.
- `removeTag`.
- `setCategory` : catégorie écrite dans **chaque** session de l'app. Une nouvelle session reprend la catégorie connue de l'app ([CaptureModel.swift](../Screenbank/Features/Capture/CaptureModel.swift)).

**Recherche** : clés et noms des tags, et catégorie, entrent dans `searchText`. Les libellés français sont compris par la requête ([SearchQuery.swift](../ScreenbankKit/Sources/TaggingKit/SearchQuery.swift)).

### Implémentation
- [TagSuggester.swift](../ScreenbankKit/Sources/TaggingKit/TagSuggester.swift) : `ScreenContext`, `ScreenTagSuggestion` (`@Generable`), instructions, `prompt(for:)`, `suggest(for:)`, `isAvailable`, `unavailabilityReason`.
- [LayoutHints.swift](../ScreenbankKit/Sources/TaggingKit/LayoutHints.swift) : indices de mise en page.
- [TagVocabulary.swift](../ScreenbankKit/Sources/TaggingKit/TagVocabulary.swift) : enums, catégories, `key(kind:name:)`, `label(for:)`, `categoryLabel(for:)`.
- [ScreenEnricher.swift](../Screenbank/Pipeline/ScreenEnricher.swift) : `actor`, un écran à la fois ; appelle `TagSuggester.suggest` puis `LibraryStore.edit { setSuggestions }`.
- [LibraryModel.swift](../Screenbank/Features/Library/LibraryModel.swift) (`@MainActor`) : `addTag`, `removeTag`, `acceptSuggestions`, `rejectSuggestion`, `setCategory`, `customTags()` (autocomplétion), `commandTargets`.
  - Les écritures passent par une `SerialQueue` puis l'actor `LibraryStore`, session par session.
  - Elles sont refusées sur la session en cours de capture (message « Cette session est en cours de capture… »). L'analyse, elle, y écrit.
- UI :
  - [LibraryInspector.swift](../Screenbank/Features/Inspector/LibraryInspector.swift) : `ScreenInfo`, `SelectionInfo`, `TagsSection`, `SessionInfoForm` ;
  - [LibrarySidebar.swift](../Screenbank/Features/Library/LibrarySidebar.swift) : « À valider » (`@Query` sur `pendingCount > 0`), menu Catégorie ;
  - [ScreenGrid.swift](../Screenbank/Features/Library/ScreenGrid.swift) : filtre « À valider », icône ✨, menu Tags ;
  - [AppCommands.swift](../Screenbank/App/AppCommands.swift) : menu Bibliothèque ;
  - [SettingsView.swift](../Screenbank/Features/Settings/SettingsView.swift) : `TagSettings`.
- **Persistance** :
  - `session.json` ([SessionDocument.swift](../ScreenbankKit/Sources/LibraryKit/SessionDocument.swift)) : `tags` (`kind`, `name`, `source` = `manual` ou `ai`), `pendingSuggestions`, `rejectedSuggestions`, `app.category` ;
  - index ([LibraryModels.swift](../ScreenbankKit/Sources/LibraryKit/LibraryModels.swift)) : `Screen.tags` (clés), `pendingSuggestions`, `pendingCount` (filtrable par `#Predicate`), `appCategory`, `AppEntry.category`. Pas de modèle `Tag`. `source` et `rejectedSuggestions` ne sont que dans le JSON.

### Tests
- [TaggingTests.swift](../ScreenbankKit/Tests/TaggingKitTests/TaggingTests.swift) : libellés des clés et catégories, indices de mise en page (5 indices sur un écran fabriqué, « mostly visual »), prompt (contexte présent, zone `[top]`, moins de 2 000 caractères pour 200 lignes).
- [TagsTests.swift](../ScreenbankKit/Tests/LibraryKitTests/TagsTests.swift) : tags posés une fois / retirés, suggestion effacée par un tag manuel ; filtrage des suggestions ; acceptation (une puis toutes) avec `source`.
- Non couvert par les tests : la réponse du modèle (`suggest(for:)`) et l'UI. Vérifiés à la main le 2026-11-06 : suggestions jugées cohérentes après réglage des `@Guide`, accepter / rejeter / tout accepter, tag libre.

### Limites connues et pistes
- Le modèle ne voit que le texte : un écran presque sans texte reçoit des suggestions pauvres.
- Réanalyser remplace les suggestions en attente ; désactiver les suggestions ou un modèle indisponible les laisse telles quelles.
- Pas de retrait d'un tag depuis le clic droit (seulement depuis l'inspecteur).
- L'origine d'un tag (`manual` / `ai`) n'est pas filtrable (absente de l'index).
- Le cahier des charges prévoyait des chips (en pointillés pour les suggestions) et une valeur d'accessibilité « tags » sur les miniatures : le code utilise des lignes de formulaire et ne pose pas cette valeur.
- Spécification d'origine : [06-tagging-search.md](../.claude/06-tagging-search.md), [08-ui-ux.md](../.claude/08-ui-ux.md).
