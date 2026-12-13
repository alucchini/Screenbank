# Recherche

> **Statut :** Implémentée · **Depuis :** phase 6 (2026-11-06) · **Modules :** `TaggingKit`, `LibraryKit`, `Screenbank/Features/Library`

## Spécification

### À quoi ça sert
Retrouver un écran en quelques secondes. Je tape des mots (texte affiché à l'écran, nom d'app, de flow, tag) et j'ajoute au besoin des filtres (tag, app, catégorie, mode de capture, période). La grille ne montre plus que les écrans qui correspondent.

### Comportement attendu
- ⌘F (menu Bibliothèque > Rechercher) passe en mode Bibliothèque et met le curseur dans le champ de recherche de la barre d'outils.
- Plusieurs mots : seuls les écrans qui contiennent **tous** les mots restent (ET). Accents et majuscules ne comptent pas : « Écran » trouve « ecran ».
- Un mot trouve aussi les tags et catégories dont le **libellé français** le contient : « abonnement » trouve les écrans taggés « Paywall / Abonnement », « musique » les apps de catégorie « Musique ».
- Pendant la frappe, des **jetons** sont proposés : types d'écran, composants, tags libres déjà utilisés, apps, catégories, « Capture manuelle » / « Capture automatique », « Aujourd'hui », « 7 derniers jours », « 30 derniers jours ». Un jeton choisi filtre exactement, en ET avec les mots et les autres jetons.
- La recherche porte sur l'élément choisi dans la barre latérale (Tous les écrans, Récents, À valider, une app, une session, un flow). Elle reste active quand on change d'élément.
- Champ vide et aucun jeton : tous les écrans de l'élément.
- Aucun écran trouvé : vue native « Aucun résultat ».

### Critères d'acceptation
- [x] Tous les mots sont requis, sans tenir compte des accents ni de la casse.
- [x] Un mot trouve les tags et catégories par leur libellé français.
- [x] Les jetons filtrent par tag, app, catégorie, mode de capture et période ; ils se combinent avec les mots.
- [x] Les jetons proposés suivent la frappe.
- [x] Le texte de recherche d'un écran regroupe app, catégorie, session, flow, nom, tags et OCR.
- [x] Recherche en moins de 200 ms sur 5 000 écrans synthétiques.
- [x] Essai dans l'app : « temps ecran » trouve « Temps d'écran », « navigation » trouve le tag « Barre de navigation ».
- [ ] Liste des jetons proposés vérifiée à l'œil dans l'interface (couverte par les tests seulement).

### Hors périmètre
- Pas de OU, pas d'exclusion, pas de tolérance aux fautes de frappe : recherche de sous-chaînes exactes (après repli).
- Pas d'index plein texte (SQLite FTS) : prévu seulement au-delà de ~100 k écrans.
- Pas de recherche par ressemblance visuelle.

## Réalisation

### Utilisation
- Champ dans la barre d'outils de la bibliothèque, invite « Texte, tag, app, période… ».
- ⌘F : menu Bibliothèque > Rechercher. Raccourci personnalisable dans Réglages Système > Clavier.
- Chaque jeton s'affiche avec une icône : tag, app, catégorie, appareil photo (mode de capture), calendrier (période).
- Aucun réglage.

### Comment ça marche
1. **Index, à l'écriture.** Chaque écran porte un champ dénormalisé `searchText`. Il réunit, séparés par des retours à la ligne : nom de l'app, clé de catégorie (`music`), nom du dossier de session (la date), nom du flow, nom de l'écran, pour chaque tag sa clé `kind:name` et son nom, puis le texte OCR. Le tout est **replié** : minuscules, sans accents. `appName` et `appCategory` sont aussi recopiés sur l'écran pour filtrer sans parcourir les relations.
2. **Calcul.** `searchText` est calculé dans l'initialiseur de `Screen`, donc à chaque indexation. Toute modification passe par `LibraryStore.edit`, qui remplace la session entière dans l'index : le texte de tous ses écrans est recalculé. Même chose au réimport.
3. **Requête.** Le texte tapé est replié de la même façon, puis découpé sur les espaces. Pour chaque mot, on prépare une liste d'alternatives : le mot lui-même, plus les clés du vocabulaire dont le libellé replié contient ce mot (`screentype:paywall`, `component:tabbar`, `music`…). Les libellés français ne sont donc jamais stockés dans l'index : LibraryKit ne dépend pas de TaggingKit.
4. **Filtre d'un écran.** D'abord les jetons, par comparaison exacte : clé présente dans `tags`, `appName`, `appCategory`, `captureMode`. Période : `capturedAt` après le début du jour (« Aujourd'hui ») ou après maintenant moins 7 × 86 400 s / 30 × 86 400 s. Ensuite les mots : pour chaque mot, au moins une alternative doit se trouver dans `searchText`.
5. **`memmem`.** La recherche de sous-chaîne se fait sur les octets UTF-8 avec `memmem`. Comme les deux côtés sont repliés pareil, c'est équivalent à `String.contains`, mais ~10× plus rapide (pas de comparaison Unicode caractère par caractère).
6. **Jetons proposés.** `SearchQuery.suggestions` construit tous les candidats (vocabulaire, tags libres de l'index, apps de l'index, catégories libellées « Catégorie : … », modes, périodes), garde ceux dont le libellé replié contient le texte tapé, 12 au plus. `LibraryModel` retire ceux déjà ajoutés.

**Où tourne le calcul.** L'index est écrit par l'actor `LibraryStore` (`@ModelActor`). Le filtrage se fait sur le main actor, en mémoire. `ScreenGrid` reçoit les écrans de l'élément de la barre latérale par `@Query` (un prédicat par élément, tri par date décroissante), puis filtre ce tableau dans `body`. Pas de `#Predicate` pour les mots : leur nombre varie.

**Performances.** Le test fait tourner 5 000 écrans de ~4 Ko de texte (120 lignes OCR), avec 3 mots dont un étendu par libellé, plus un jeton période. Le test exige moins de 200 ms ; le temps mesuré à la phase 6 est inférieur à 50 ms.

### Implémentation
- [SearchQuery.swift](../ScreenbankKit/Sources/TaggingKit/SearchQuery.swift) : `SearchToken` (types de jetons, icônes) et `SearchQuery` (`Sendable`) : repli, extension par libellés, `matches`, `suggestions`.
- [TagVocabulary.swift](../ScreenbankKit/Sources/TaggingKit/TagVocabulary.swift) : clés et libellés français des types d'écran, composants et catégories.
- [SearchIndex.swift](../ScreenbankKit/Sources/LibraryKit/SearchIndex.swift) : composition de `searchText` et repli (`folded`).
- [LibraryModels.swift](../ScreenbankKit/Sources/LibraryKit/LibraryModels.swift) : champs `searchText`, `appName`, `appCategory` de `Screen`, remplis à l'init.
- [LibraryStore.swift](../ScreenbankKit/Sources/LibraryKit/LibraryStore.swift) : `index(_:path:)` recrée les écrans d'une session.
- [LibraryModel.swift](../Screenbank/Features/Library/LibraryModel.swift) : état de la recherche (`searchText`, `searchTokens`, `searchFocusRequest`), `searchQuery`, `suggestedTokens`, `matches`, `customTags`, `indexVersion`.
- [LibraryView.swift](../Screenbank/Features/Library/LibraryView.swift) : `.searchable(text:tokens:suggestedTokens:)` en barre d'outils, focus sur ⌘F.
- [ScreenGrid.swift](../Screenbank/Features/Library/ScreenGrid.swift) : filtrage et `ContentUnavailableView.search`.
- [AppCommands.swift](../Screenbank/App/AppCommands.swift) : commande « Rechercher » (⌘F).

À savoir avant de modifier :
- `SearchQuery.fold` et `SearchIndex.folded` doivent rester identiques (deux modules indépendants, donc deux copies).
- Changer les modèles SwiftData : augmenter `indexVersion` (actuellement 3). Au lancement, si la version enregistrée diffère ou si la base est vide, l'index est reconstruit depuis les `session.json`.
- Changer la composition de `SearchIndex.text` : les écrans existants gardent l'ancien texte jusqu'à la reconstruction. Augmenter aussi `indexVersion`, ou Réimporter.
- Changer un libellé du vocabulaire ne demande aucune réindexation.

### Tests
- [SearchTests.swift](../ScreenbankKit/Tests/TaggingKitTests/SearchTests.swift) : mots en ET, accents et casse ; extension par libellé ; chaque type de jeton, période 7 / 30 jours ; mots + jetons ; jetons proposés ; performance sur 5 000 écrans.
- [TagsTests.swift](../ScreenbankKit/Tests/LibraryKitTests/TagsTests.swift) (`searchText`) : contenu de l'index après renommage, tag et OCR ; `appName` et `appCategory` recopiés.
- [LibraryStoreTests.swift](../ScreenbankKit/Tests/LibraryKitTests/LibraryStoreTests.swift) (`reimportOverExistingIndex`) : réimport dans une base déjà remplie, bug corrigé pendant la phase 6.
- À la main : « temps ecran » et « navigation » (voir critères). Non vérifié à l'œil : la liste des jetons proposés.

### Limites connues et pistes
- Mots découpés sur les espaces seulement : la ponctuation fait partie du mot (« d'ecran » est un seul mot).
- Les clés des tags sont dans l'index : taper « screentype » ou « component » trouve tous les écrans qui ont un tag de ce type.
- Les périodes 7 et 30 jours sont glissantes (en secondes), pas en jours calendaires.
- `suggestedTokens` relit toutes les apps et tous les écrans (pour les tags libres) à chaque rendu de la vue. Non mesuré ; à mettre en cache si la bibliothèque grossit.
- Au-delà de ~100 k écrans : passer à un index plein texte (SQLite FTS).
