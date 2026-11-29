# Fournil

Jeu de gestion / stratégie réalisé avec **Godot 4.3** : partez d'une petite échoppe et
bâtissez l'empire de la boulangerie dans une ville disputée par des enseignes concurrentes.

## Lancer le jeu

1. Installer [Godot 4.3+](https://godotengine.org/download) (version standard, pas .NET).
2. Ouvrir Godot → *Importer* → choisir `project.godot`.
3. Appuyer sur **F5**.

### Fabriquer un exécutable

Des préréglages d'export Windows, Linux et macOS sont fournis (`export_presets.cfg`).
Dans Godot : *Éditeur → Gérer les modèles d'export* (télécharger une fois), puis
*Projet → Exporter…* → choisir la plateforme → *Exporter le projet*.
Le jeu complet tient en un seul fichier (`export/windows/Fournil.exe`, etc.).

## Le jeu

**Menu principal** : nouvelle partie (nom de votre enseigne, 3 difficultés), continuer,
charger (3 emplacements + sauvegarde automatique hebdomadaire), succès, meilleurs scores, options
(musique, effets, plein écran).

**La ville** compte 6 quartiers aux profils très différents : population, pouvoir d'achat,
sensibilité au prix, loyers, goûts, saisonnalité (le quartier des affaires se vide le
week-end, le Vieux-Port explose l'été, Les Hauts raffolent de pâtisserie fine…).

**Le marché** : dans chaque quartier, les clients répartissent leurs achats entre les
boulangeries présentes selon le prix, la qualité, la réputation, la taille et le marketing.

**Les concurrents** (IA) ont chacun leur stratégie — La Mie Dorée (équilibrée), Pains & Cie
(discount), Maison Verrier (haut de gamme) — et de nouveaux entrants arrivent là où vous êtes
seul et cher. Ils fixent leurs prix, s'agrandissent, ouvrent et ferment des boutiques,
**se rachètent entre eux** et peuvent faire faillite.

**Vos leviers**

| Onglet | Contenu |
|---|---|
| Tableau de bord | Indicateurs, graphiques, boutiques, campagne, objectifs de victoire |
| Boutiques | Prix, production, équipe, gérant automatique, agrandissement, four |
| Marché & concurrence | Parts de marché, potentiel des quartiers, ouverture, rachats, étude de marché |
| Contrats | Commandes d'hôtels, cantines, bureaux : livraisons quotidiennes et pénalités |
| Approvisionnement | Entrepôt central, cours des ingrédients, achat auto, gamme premium |
| Entreprise | Qualité, recettes, marketing, emprunts, charges, valeur |

**Campagne** : 14 objectifs successifs, récompensés, qui servent de tutoriel guidé
(bandeau orange + conseil au survol).

**Décisions** : des dilemmes interrompent la partie — offre d'un meunier, revendication
salariale, émission de télé, **proposition d'entente sur les prix** (que l'Autorité peut
découvrir… ou que vous pouvez dénoncer), lot suspect, investisseur, cession à prix cassé…

**Monopole et régulation** : au-delà de 45 % du marché, l'Autorité de la concurrence enquête
et sanctionne les prix abusifs.

**Victoire** (la partie continue ensuite) : *Fortune* (valeur ≥ 1 000 000 €), *Domination*
(≥ 60 % du marché pendant 56 jours) ou *Monopole*. Prenez votre retraite depuis le menu pour
enregistrer votre **score** (valeur, part de marché, réputation, victoires, difficulté, rapidité).
15 **succès** sont conservés d'une partie à l'autre.

**Son** : musique d'ambiance et effets sonores synthétisés par le jeu (aucun fichier audio).

**Raccourcis :** `Espace` pause · `1`–`4` vitesse · `N` jour suivant · `Échap` menu.

## Structure

```
project.godot, icon.svg, export_presets.cfg
scenes/main.tscn            # scène racine → scripts/app.gd
scripts/app.gd              # bascule menu principal / partie, affichage
scripts/game.gd             # écran de partie : temps, décisions, notifications, pause, bilan
scripts/data.gd             # constantes d'équilibrage (produits, quartiers, niveaux, IA)
scripts/content.gd          # difficultés, missions, succès, décisions, clients pros
scripts/simulation.gd       # moteur : marché, boutiques, enseignes, événements, régulation, score
scripts/ai.gd               # IA des concurrents (prix, expansion, fermetures, fusions)
scripts/contracts.gd        # contrats professionnels
scripts/decisions.gd        # événements à choix et leurs effets
scripts/progress.gd         # conditions, campagne
scripts/profile.gd          # options, succès, scores, emplacements de sauvegarde
scripts/audio.gd            # autoload « Sfx » : musique et effets synthétisés
scripts/ui/                 # menu principal, options, pages de jeu, widgets
tests/balance_test.gd       # test d'équilibrage headless (3 difficultés)
tests/bot.gd                # stratégie automatique utilisée par le test
```

## Test d'équilibrage

```bash
godot --headless --path . --script res://tests/balance_test.gd
```

Fait jouer une stratégie passive et une stratégie d'expansion sur 5 graines et 3 difficultés,
vérifie que l'expansion gagne et que la sauvegarde est fidèle (`-- --verbose` pour suivre une
partie).
