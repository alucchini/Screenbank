# 08 — Interface (SwiftUI)

## Scènes
- `Window("Screenbank", id: "main")` : fenêtre principale unique.
- `Settings` : Réglages (⌘,).
- `.commands` : toutes les actions sont dans les menus avec leur raccourci → découvrables, et **personnalisables dans Réglages Système > Clavier > Raccourcis clavier > Raccourcis d'apps**.

## Fenêtre principale : Bibliothèque (⌘1)
`NavigationSplitView` en 3 colonnes.

**Barre latérale**
```
Bibliothèque
  Tous les écrans
  Récents (7 jours)
  À valider (suggestions en attente)
Apps
  ▾ Spotify
      ▾ 2026-11-05
          Onboarding (7)
          Réglages (4)
```
- `List` + `OutlineGroup` (arborescence native : chaque ligne est sélectionnable ; un `DisclosureGroup` ne l'est pas). Menu contextuel : Renommer…, Afficher dans le Finder, Mettre à la Corbeille… (confirmation pour une session ou une app). « À valider » arrive en phase 5, « Exporter… » en phase 7.
- Glisser des écrans sur un flow de la barre latérale = les déplacer.

**Grille (centre)**
- `LazyVGrid` adaptatif ; miniatures ImageIO + `NSCache` ; taille réglable (⌘+ / ⌘−).
- Sélection multiple (⌘-clic, ⇧-clic, ⌘A), flèches pour naviguer.
- Glisser-déposer pour réordonner dans un flow.
- Espace = Coup d'œil (`.quickLookPreview`).
- Menu contextuel : Renommer, Déplacer vers ▸, Nouveau flow à partir de la sélection, Tags ▸, Afficher dans le Finder, Supprimer.
- Vide : `ContentUnavailableView`.

**Inspecteur (droite)** — `.inspector`, ⌥⌘I
- Infos : app, version, date, appareil, modèle, résolution, flow, position, mode de capture.
- Tags : chips par type ; suggestions IA en pointillés avec ✓ / ✗ ; ajout.
- Texte OCR : sélectionnable, bouton Copier.
- Traitement : barre de statut appliquée, zones floutées (retirer une zone).
- Multi-sélection : champs communs, tags appliqués à tous.

**Recherche** : `.searchable` dans la barre d'outils (⌘F), jetons de filtre, résultats dans la grille.

## Mode Capture (⌘2)
Remplace la grille et l'inspecteur :
```
┌──────────────────────────────────────────────────────────┐
│ [iPhone ▾]  [Normal ▾]             ● Stable    12 écrans │  barre d'outils
├────────────────────────────────┬─────────────────────────┤
│                                │ Flow : Onboarding       │
│        Aperçu en direct        │ ┌───┐ ┌───┐ ┌───┐       │  dernières captures,
│    (zones à ignorer dessinées  │ │12 │ │11 │ │10 │  …    │  la plus récente d'abord,
│     par-dessus)                │ └───┘ └───┘ └───┘       │  apparition animée
│                                │                         │
├────────────────────────────────┴─────────────────────────┤
│  ▶︎ Démarrer   ⏸ Pause   ⏹ Arrêter   ◉ Capturer   ↶ Annuler │
└──────────────────────────────────────────────────────────┘
```
- Démarrer ouvre une feuille : nom de l'app (autocomplété), version (facultatif), nom du premier flow (« Flow 1 »).
- Indicateur : En mouvement · Stable · Doublon ignoré · Écran noir · En pause.
- Chaque capture : miniature animée + annonce VoiceOver « Écran 12 capturé ».
- Zones : outil « Zone à ignorer » (⌥⌘M) puis glisser sur l'aperçu ; bouton ✕ sur chaque zone pour la supprimer. Barre de statut et clavier : cases dans le menu « Zones ignorées » et le menu Capture.
- ⌘Z : en mode Capture, le menu Édition > Annuler devient « Annuler la dernière capture » ; ailleurs, annulation normale.
- HUD sur l'aperçu en verre (`glassEffect`) ; le reste en contrôles standards (Liquid Glass automatique).
- États vides : aucun iPhone (étapes à suivre), autorisation caméra refusée (bouton vers Réglages Système).

## Réglages (`TabView`, valeurs en `@AppStorage`)
| Onglet | Contenu |
|---|---|
| Détection | sensibilité, images analysées par seconde (1–15), stabilité avant capture (100–2000 ms), ignorer la barre de statut |
| Traitement | barre de statut des nouvelles captures (garder / recadrer) ; floutage en phase 5 |
| Bibliothèque | dossier racine (changer, afficher dans le Finder), Réimporter depuis le dossier ; suggestions IA en phase 5 |
| Raccourcis | liste des raccourcis + bouton vers Réglages Système pour les changer |

Menu **Bibliothèque** : Renommer…, Nouveau flow à partir de la sélection (⌥⌘N), Afficher dans le Finder (⇧⌘R), Mettre à la Corbeille (⌘⌫), Recadrer / Restaurer la barre de statut, Réimporter depuis le dossier. L'inspecteur lit la base avec `@Query` pour suivre chaque modification ; il permet aussi de changer la barre de statut d'un écran.

Accessibilité de la grille : chaque miniature a une action par défaut (activer = sélectionner), indispensable pour VoiceOver.

Phase 5 :
- Barre latérale : « À valider » (écrans avec suggestions, nombre en badge) ; en bas, « Analyse : n écrans en attente ». Catégorie d'app par clic droit sur l'app ou dans l'inspecteur de session.
- Miniature : icône ✨ s'il y a des suggestions à valider.
- Inspecteur (un écran) : suggestions (✓ / ✗, Tout accepter), tags (✕ pour retirer, menus « Ajouter un type d'écran / un composant », champ « Tag libre » autocomplété avec ↩ ou bouton « Ajouter »), texte reconnu (sélectionnable, Réanalyser), zones floutées (Retirer). Plusieurs écrans : tags communs appliqués à tous, Analyser, Accepter toutes les suggestions.
- Clic droit : Tags ▸ (types, composants, Accepter les suggestions), Analyser.
- Réglages > Traitement : flouter les données perso (e-mail, téléphone, carte) ; Réglages > Tags : suggestions on/off et disponibilité du modèle.

Phase 6–7 :
- Recherche dans la barre d'outils de la bibliothèque (⌘F, menu Bibliothèque > Rechercher), jetons proposés pendant la frappe.
- Export : ⌘E (menu Bibliothèque > Exporter…) selon la barre latérale (flow, session, sinon bibliothèque en JSON) ; clic droit > Exporter… sur un flow ou une session. Feuille : format, options, « Exporter… » → panneau d'enregistrement.

## Raccourcis
| Action | Raccourci |
|---|---|
| Bibliothèque / Capture | ⌘1 / ⌘2 |
| Démarrer / Pause / Reprendre | ⌘R |
| Arrêter la session | ⌘. |
| Capturer maintenant | ⌘↩ |
| Annuler la dernière capture | ⌘Z (mode Capture) |
| Nouveau flow (capture) | ⇧⌘N |
| Nouveau flow à partir de la sélection | ⌥⌘N |
| Zone à ignorer | ⌥⌘M |
| Zone clavier on/off | ⌥⌘K |
| Rechercher | ⌘F |
| Inspecteur | ⌥⌘I |
| Coup d'œil | Espace |
| Renommer | ↩ |
| Supprimer (Corbeille) | ⌘⌫ |
| Exporter | ⌘E |
| Afficher dans le Finder | ⇧⌘R |
| Taille des miniatures | ⌘+ / ⌘− |
| Réglages | ⌘, |

## Accessibilité
- Miniature : libellé « Écran 3, Onboarding, Spotify », valeur = tags, action par défaut = ouvrir.
- Aperçu : libellé « Aperçu de l'iPhone » + état de détection.
- Annonces VoiceOver : capture, écran noir, iPhone débranché.
- Tout bouton icône a un libellé texte ; ordre de focus logique ; navigation complète au clavier.
- Couleurs système uniquement (contraste OK en clair et sombre) ; « Réduire les animations » respecté.

## Apparence
- Contrôles, couleurs et polices système : mode sombre et Liquid Glass automatiques. Aucune couleur codée en dur.
- Textes en français via String Catalog (`Localizable.xcstrings`).
