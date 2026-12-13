# <Nom de la feature>

> **Statut :** Spécifiée | En cours | Implémentée · **Depuis :** <date ou PR> · **Modules :** <`XxxKit`, `Screenbank/Features/Xxx`>

<!--
Modèle de fiche feature. Copie ce fichier en documentation/<nom-en-kebab-case>.md.
1. AVANT de coder : remplis la partie « Spécification », statut « Spécifiée », fais-la valider.
2. APRÈS l'implémentation : remplis la partie « Réalisation », statut « Implémentée », ajoute la fiche à documentation/README.md.
Écris en français, simple et concis. Valeurs réelles (seuils, raccourcis, chemins) tirées du code, jamais inventées.
Supprime ce commentaire.
-->

## Spécification

### À quoi ça sert
2 à 4 phrases, du point de vue de la personne qui utilise l'app.

### Comportement attendu
- Scénarios concrets : « quand je fais X, il se passe Y ».
- Cas d'erreur et cas limites.

### Critères d'acceptation
- [ ] Vérifiable, un par ligne (tests ou essai à la main).

### Hors périmètre
- Ce que la feature ne fait volontairement pas.

## Réalisation

### Utilisation
- Où la trouver : menu, raccourci, écran, clic droit.
- Réglages liés et leurs valeurs par défaut.

### Comment ça marche
Le fonctionnement expliqué sans code : étapes, flux de données, seuils, formats.

### Implémentation
- Fichiers clés (liens relatifs) et rôle de chacun.
- Types principaux, isolation (actor, `@MainActor`), qui appelle qui.
- Persistance : fichiers, `session.json`, SwiftData.

### Tests
- Fichiers de tests et ce qu'ils couvrent.
- Ce qui a été vérifié à la main.

### Limites connues et pistes
- …
