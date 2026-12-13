# 00 — Vision

## Objectif
Construire, sur mon Mac, une bibliothèque personnelle d'écrans d'apps iOS (référence design, façon Mobbin), remplie automatiquement pendant que je navigue sur mon iPhone branché en câble.

## Usage type
1. Je branche l'iPhone, j'ouvre Screenbank, je passe en mode Capture.
2. Je saisis le nom de l'app (et sa version si je la connais), je démarre.
3. Je navigue sur l'iPhone. Chaque écran stable et nouveau est enregistré ; les miniatures arrivent en direct.
4. Je change de flow (⇧⌘N) quand je passe, par exemple, de l'onboarding aux réglages.
5. J'arrête. Je range : réordonner, supprimer, renommer, découper en flows, valider les tags proposés.
6. Plus tard : je cherche « paywall annuel », je filtre par type d'écran, j'exporte une planche ou un `.sketch`.

## Utilisateur
Moi seul. Un Mac. Un ou plusieurs iPhones.

## Critères de réussite
- Un parcours de 10 écrans distincts donne 10 captures (± 1), sans écran de transition.
- Revenir sur un écran déjà capturé ne crée pas de doublon.
- Supprimer la base SwiftData puis « Réimporter depuis le dossier » restaure tout.
- PNG à la résolution native, sans perte.
- Aucun gel de l'interface pendant la capture.

## Hors périmètre (V1)
- Distribution (App Store, notarisation, mises à jour).
- Capture sans fil (AirPlay, Wi‑Fi). iPad (peut marcher, non testé). Android.
- Enregistrement vidéo des parcours.
- Captures longues (assemblage d'un écran scrollé).
- Navigation automatique dans les apps.
- Synchro iCloud, partage, multi-utilisateur.
- Format `.fig` natif de Figma (on passe par l'import `.sketch`).
- Raccourci global quand Screenbank n'est pas au premier plan.
- Détection automatique du clavier (V1 : zone activable à la main).
- Suivi en direct des modifications faites dans le Finder (V1 : « Réimporter »).
- Annuler/rétablir dans la bibliothèque (V1 : suppression = Corbeille ; ⌘Z seulement pour la dernière capture).
