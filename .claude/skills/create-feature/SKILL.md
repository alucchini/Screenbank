---
name: create-feature
description: Crée une feature de Screenbank de bout en bout — fiche de spécification dans documentation/ d'abord, validation, implémentation, tests, fiche mise à jour, puis pull request en anglais. À utiliser dès qu'on veut ajouter ou faire évoluer une feature de l'app.
argument-hint: <ce que la feature doit faire>
---

# Créer une feature

Feature demandée : $ARGUMENTS
(Si c'est vide, demande d'abord ce que la feature doit faire.)

Lancer ce skill vaut accord pour créer la branche, commiter, la pousser et ouvrir la PR à la fin. Rien d'autre (pas de merge, pas de push sur `main`).

## Règles
- **Une feature = une branche `feat/<nom>` = une fiche `documentation/<nom>.md` = une PR.** `<nom>` : court, en français, en kebab-case (`export-figma`, `detection-video`).
- **La fiche vient avant le code.** Aucune ligne de code avant que la spécification soit validée par la personne qui a lancé le skill.
- **Jamais de commit ni de push sur `main`.** GitHub ne le bloque pas techniquement (dépôt privé) : c'est la règle de l'équipe. Tout arrive sur `main` par une PR relue.
- Contraintes du projet, dans `CONTEXT.md` : macOS 26, Swift 6 strict, SwiftUI (AppKit isolé dans un wrapper), **aucune dépendance tierce**, warnings = erreurs, DerivedData par défaut, jamais de dossier projet dupliqué.
- Ne jamais commiter `Config/Local.xcconfig`, des captures ou des données perso.
- Réponds en français. Seule la PR est en anglais.

## 1. Préparer
1. `git status` doit être propre. Sinon, arrête-toi et demande quoi faire des modifications en cours.
2. `git switch main && git pull --ff-only`
3. Lis `CONTEXT.md` et `documentation/README.md`. Si une fiche existe déjà pour cette feature, c'est une **évolution** : tu mettras à jour cette fiche au lieu d'en créer une (branche `feat/<nom>-<évolution>`).
4. `git switch -c feat/<nom>`

## 2. Spécifier (avant tout code)
1. Lis les fiches des features touchées et le code concerné.
2. Copie `documentation/_modele.md` en `documentation/<nom>.md`. Remplis la partie **Spécification** :
   - À quoi ça sert ;
   - comportement attendu, cas d'erreur et cas limites compris ;
   - critères d'acceptation **vérifiables**, un par ligne ;
   - hors périmètre.
   Statut « Spécifiée ». Dans « Implémentation », note en quelques lignes le plan prévu (modules, fichiers, nouveaux types), marqué *(prévu)*.
3. S'il reste des points vraiment ambigus, pose les questions (une décision à la fois, avec une option recommandée).
4. Montre la fiche et demande une **validation explicite**. Intègre les retours. **N'implémente rien avant le « go ».**
5. Commit : `docs: spécifier <nom>`.

## 3. Implémenter
- Logique dans le module `ScreenbankKit` qui convient (code non isolé, testable sans l'app). UI dans `Screenbank/Features/<Feature>/`. L'app orchestre ; les modules ne dépendent pas les uns des autres (voir `CONTEXT.md` › Architecture).
- Actions dans les menus (`Screenbank/App/AppCommands.swift`) avec un raccourci si utile. Textes en français. Libellé d'accessibilité sur tout bouton icône.
- Modèles SwiftData modifiés → augmente `indexVersion` dans `LibraryModel` (l'index se reconstruit).
- Tests (Swift Testing) dans `ScreenbankKit/Tests/<Module>Tests/` pour chaque logique non triviale. Nouvelle cible de tests → ajoute-la à `Screenbank.xctestplan`.
- Petits commits en français, format Conventional Commits (`feat: …`, `fix: …`, `test: …`).

## 4. Vérifier
1. `xcodebuild test -scheme Screenbank -destination 'platform=macOS,arch=arm64'` : tout passe, zéro warning.
2. Vérifie chaque critère d'acceptation, par un test ou en lançant l'app. Ce qui demande l'iPhone en main : dis-le et demande à la personne de vérifier. Ne coche que ce qui a vraiment été vérifié.

## 5. Documenter
1. Mets à jour `documentation/<nom>.md` :
   - partie **Réalisation** complète : utilisation, comment ça marche, implémentation (fichiers en liens relatifs, types, isolation, persistance), tests, limites ;
   - critères cochés, plan *(prévu)* remplacé par ce qui a été fait ;
   - statut « Implémentée ».
   Valeurs réelles uniquement, tirées du code.
2. Ajoute ou mets à jour la ligne de la feature dans `documentation/README.md`.
3. Mets à jour les fiches des autres features que tu as modifiées.
4. Décision structurante (nouveau choix technique, format, contrainte) → une ligne dans le « Journal des décisions » de `CONTEXT.md`.
5. Commit : `docs: documenter <nom>`.

## 6. Ouvrir la pull request
1. `git push -u origin feat/<nom>`
2. `gh pr create --base main --title "<type>: <short English title>" --body-file <fichier>`. Corps **en anglais, court et concis**, pour la relecture :
   ```markdown
   ## What
   One or two sentences: what the feature does for the user.

   ## How
   - 2 to 4 bullets: the key changes.

   ## Testing
   - Tests added, and what was checked by hand.

   Spec: `documentation/<nom>.md`
   ```
3. Donne le lien de la PR. **Ne merge pas** : le merge se fait sur GitHub après relecture.
