# Documentation des features

Une fiche par feature : ce qu'elle fait, comment elle marche, comment elle est implémentée.
Les fiches décrivent le code tel qu'il est. Le cahier des charges d'origine reste dans [`.claude/`](../.claude/).

## Ajouter une feature
Toute feature commence par sa fiche, **avant le code** :
1. Avec Claude Code : lance `/create-feature <ce que la feature doit faire>`. Le skill enchaîne fiche, validation, implémentation, tests, fiche à jour et pull request.
2. À la main : copie [`_modele.md`](_modele.md) en `<nom>.md`, remplis la partie « Spécification », fais-la valider, puis suis les mêmes étapes que [le skill](../.claude/skills/create-feature/SKILL.md).

Rien n'arrive sur `main` sans pull request.

## Features
| Feature | Ce qu'elle fait |
|---|---|
| [Capture](capture.md) | Connexion de l'iPhone, aperçu en direct, sessions de capture. |
| [Détection](detection.md) | Repère chaque nouvel écran stable, ignore transitions et doublons. |
| [Bibliothèque](bibliotheque.md) | Stockage en dossiers lisibles, index reconstructible, navigation. |
| [Rangement](rangement.md) | Réordonner, déplacer, découper, renommer, mettre à la Corbeille. |
| [Barre de statut](barre-de-statut.md) | Garder ou recadrer la barre de statut, depuis l'original. |
| [Texte et floutage](analyse-texte-floutage.md) | OCR et floutage des données perso, en tâche de fond. |
| [Tags](tags.md) | Tags manuels et suggestions d'Apple Intelligence à valider. |
| [Recherche](recherche.md) | Recherche par mots et filtres (tags, app, catégorie, période). |
| [Exports](exports.md) | Planche PNG, PDF, Sketch (et Figma), JSON. |
