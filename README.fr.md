# Screenbank

**Français** · [English](README.md)

App macOS qui construit une bibliothèque de captures d'écrans d'apps iOS, façon Mobbin.

Tu branches ton iPhone en câble, tu navigues dans une app : chaque nouvel écran stable est enregistré en PNG natif, sans écrans de transition ni doublons. Ensuite tu ranges (App › Session › Flow › Écran), tu taggues, tu cherches et tu exportes.

## Fonctions
- **Capture** : aperçu en direct de l'iPhone, détection automatique des écrans stables, capture manuelle (⌘↩), zones à ignorer.
- **Bibliothèque** : dossiers lisibles dans le Finder (`<Racine>/<App>/<date>/<Flow>/NN.png` + `session.json`), index reconstructible, rangement (réordonner, déplacer, découper, renommer, Corbeille).
- **Traitement** : barre de statut gardée ou recadrée, originaux toujours conservés.
- **Analyse** (en local) : OCR, floutage des données perso, tags suggérés par Apple Intelligence.
- **Recherche** (⌘F) : texte, tags, app, catégorie, période.
- **Exports** : planche PNG, PDF, Sketch (importable dans Figma), JSON.

## Prérequis
- macOS 26 ou plus récent (Xcode 27 ou plus récent pour compiler).
- Un iPhone et son câble (l'iPhone doit être déverrouillé et « faire confiance » au Mac).
- Facultatif : Apple Intelligence activé pour les suggestions de tags.

## Télécharger
Prends le `.dmg` de la dernière [release](https://github.com/alucchini/Screenbank/releases/latest), ouvre-le et glisse Screenbank dans Applications. Si macOS dit qu'il ne peut pas vérifier l'app : Réglages Système › Confidentialité et sécurité › **Ouvrir quand même**.

## Lancer le projet
1. Ouvre `Screenbank.xcodeproj` et lance le schéma **Screenbank** (⌘R).
   Ça marche tout de suite, sans compte Apple (signature locale).
2. Facultatif, conseillé : avec une signature locale, macOS redemande l'accès à la caméra après chaque build. Pour l'éviter, signe avec ton compte :
   ```bash
   cp Config/Local.xcconfig.example Config/Local.xcconfig
   ```
   puis mets ton équipe et ton préfixe de bundle dans `Config/Local.xcconfig` (ce fichier n'est pas versionné).

Tests :
```bash
xcodebuild test -scheme Screenbank -destination 'platform=macOS,arch=arm64'
```

## Architecture
- `Screenbank/` : l'app SwiftUI.
- `ScreenbankKit/` : package local, un module par étape (`CaptureKit`, `DetectionKit`, `ProcessingKit`, `LibraryKit`, `TaggingKit`, `ExportKit`).
- Contraintes : Swift 6 strict, SwiftUI, aucune dépendance tierce.
- Fonctionnement et implémentation de chaque feature : [`documentation/`](documentation/).
- Contexte et choix techniques : [`CONTEXT.md`](CONTEXT.md). Cahier des charges d'origine : [`.claude/`](.claude/).

## Contribuer
- **Rien n'arrive sur `main` sans pull request**, propriétaire du dépôt compris.
- **Nouvelle feature** : elle commence par sa fiche dans [`documentation/`](documentation/), validée avant le code. Avec Claude Code, lance :
  ```
  /create-feature <ce que la feature doit faire>
  ```
  Le skill enchaîne fiche, validation, code, tests, fiche à jour et pull request.
- **Correction** : branche `fix/…` depuis `main`, puis pull request.
- Les tests doivent passer, sans aucun warning (ils sont traités comme des erreurs).
- Commits en français, format Conventional Commits (`feat: …`, `fix: …`). Description de PR en anglais, courte.

## Licence
[MIT](LICENSE)
