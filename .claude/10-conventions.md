# 10 — Conventions

## Principes
- Le plus simple qui marche. Pas d'abstraction sans second usage réel (un double de test compte).
- Frameworks Apple uniquement. Toute exception = justification écrite dans `CONTEXT.md`.
- Simplification volontaire → commentaire `// ponytail: …` qui dit la limite et quand évoluer.

## Swift
- Mode de langage Swift 6, vérification de concurrence complète, zéro warning.
- App : isolation par défaut `MainActor`. Kits : `nonisolated` par défaut.
- `@unchecked Sendable` et `nonisolated(unsafe)` interdits, sauf avec un commentaire `// SAFETY:` qui explique pourquoi c'est sûr.
- `DispatchQueue` seulement pour AVFoundation (file du delegate). Ailleurs : `async`/`await`, `actor`, `Task`.
- Pas de force unwrap hors tests et constantes évidentes.
- Erreurs : un `enum …Error: LocalizedError` par module, messages en français.
- Logs : `Logger(subsystem: "Screenbank", category: "<module>")`. Pas de `print`.
- Avant d'utiliser une API récente (Foundation Models, Liquid Glass, nouveautés SwiftUI) : lire la référence Apple (skills `apple-xcode-docs`, `swiftui-whats-new-27`).

## Nommage
- Code en anglais (types, fonctions, variables, clés JSON). Commentaires et docs en français.
- Types en `UpperCamelCase`, le reste en `lowerCamelCase`, sans préfixe.
- Un type principal par fichier, fichier nommé comme le type.
- Vues `…View` ; modèles de vue `…Model` (`@Observable`) ; services `…Service`, `…Store`, `…Engine`.

## SwiftUI
- MVVM léger : la vue lit un modèle `@Observable` ; pas de modèle pour une vue sans logique.
- Une feature = un dossier (`Features/Capture/…`).
- AppKit seulement dans des `NSViewRepresentable` isolés (aperçu vidéo).
- Textes via String Catalog ; couleurs et polices système ; libellé d'accessibilité sur tout contrôle icône.

## Tests
- Swift Testing (`import Testing`, `@Test`, `#expect`, `#require`). Pas de XCTest.
- Minimum : DetectionKit, ProcessingKit, LibraryKit, ExportKit ; plus TaggingKit (PII, recherche).
- Aucun iPhone requis : images synthétiques générées en code + fixtures dans `Tests/<Module>Tests/Fixtures/`.
- SwiftData en mémoire, dossiers temporaires nettoyés en fin de test.
- Un test = un comportement, nommé en français : `@Test("Un retour sur un écran déjà vu n'est pas capturé")`.

## Build
- `xcodebuild test -scheme Screenbank -destination 'platform=macOS,arch=arm64'` (app + tous les tests du package, via `Screenbank.xctestplan`).
- Nouvelle cible de tests dans le package → l'ajouter aussi à `Screenbank.xctestplan`.
- DerivedData par défaut : jamais `-derivedDataPath`, jamais de dossier de build personnalisé. Pas de `swift build` / `swift test` dans le package (ils créeraient `.build/` dans le projet).
- Un seul dossier projet : jamais de copie (`-v2`, `backup`…). L'historique, c'est Git.

## Git
- Branche `main`. Commits petits, fréquents, toujours compilables.
- Conventional Commits, description en français : `feat(detection): ignorer les zones dessinées`, `fix(library): collision au réordonnancement`, `docs: roadmap phase 2`.
- Tag `phase-N` à la fin de chaque phase validée.
- `.gitignore` : `xcuserdata/`, `*.xcuserstate`, `.DS_Store`, `.build/`.
- Pas de captures réelles dans le dépôt, sauf petites fixtures de test.
