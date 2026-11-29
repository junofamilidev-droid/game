# Fournil

Jeu de gestion / stratégie réalisé avec **Godot 4.3**. Artisan indépendant avec une échoppe
dans le Faubourg de Valmont, bâtissez un empire mondial de la boulangerie : chaîne locale,
enseigne régionale, nationale, puis multinationale.

## Lancer le jeu

1. Installer [Godot 4.3+](https://godotengine.org/download) (version standard, pas .NET).
2. Ouvrir Godot → *Importer* → choisir `project.godot`.
3. Appuyer sur **F5**.

**Exécutable** : préréglages Windows, Linux et macOS fournis. *Éditeur → Gérer les modèles
d'export* (une fois), puis *Projet → Exporter…*.

## Prise en main

L'écran principal est un **plateau** : la ville, ses quartiers et leurs emplacements sous forme
de pastilles — vos boutiques (anneau vert, orange ou rouge selon leur santé), celles des rivaux
(leur initiale) et les places libres (+). Un clic ouvre la fiche correspondante :

- **Fiche boutique** : clientèle attirée, positionnement (3 boutons), un seul curseur de prix,
  vitrine en étiquettes à cocher (les étoiles indiquent l'attrait pour le quartier), équipe,
  agrandissements.
- **Emplacement libre** : chiffre d'affaires estimé, coût, ouverture ou franchise.
- **Boutique rivale** : rivalité, rachat.

Le **pilote automatique** de chaque boutique gère le quotidien (production calée sur la
demande, recrutements, prix, entretien de la vitrine) : vos décisions portent sur la stratégie.
La colonne **À faire** liste ce qui mérite votre attention, avec un bouton pour y aller ; le
**bandeau d'objectif** propose « Y aller ». Les **leviers** du bas (Bilan, Recettes & marque,
Équipes, Marché, Rivaux, Contrats, Achats, Expansion) ouvrent des fenêtres dédiées et
apparaissent au fil de la partie, quand ils deviennent utiles.

## Cœur de jeu

**Les clients.** Chaque quartier mélange quatre types de clients — *pressés*, *familles*,
*gourmets*, *touristes* — dans des proportions qui dépendent de son type (résidentiel, centre,
affaires, touristique, universitaire, chic, populaire, gare). Pour chaque produit, chaque type
de client choisit entre les boutiques qui le proposent selon le prix (comparé au prix jugé
normal pour leur positionnement), la qualité, le cadre, le choix, la fidélité, l'emplacement
et le service.

**La boutique.**
- *Positionnement* discount, traditionnel ou haut de gamme.
- *Vitrine* limitée à 4, 6, 9 ou 12 produits selon la taille, à composer parmi **17 recettes**
  (pains, viennoiseries, pâtisseries, snacking, produits de saison).
- *Fidélité* propre à chaque boutique, renforcée par la carte de fidélité.
- *Emplacement* (place du marché, face à la gare, rue calme…) avec son passage, son loyer et
  un bail à renouveler.

**Les équipes.** Boulangers, vendeurs, chefs et gérants nommés, avec compétence, salaire, moral
et fatigue. Recrutement parmi des candidats renouvelés chaque semaine, formation, augmentation,
mutation, licenciement. Démissions si le moral s'effondre.

**Les achats.** Plusieurs fournisseurs par ingrédient (prix, qualité, fiabilité), entrepôt par
ville à capacité limitée, ingrédients périssables, achats d'urgence quand une livraison manque.

**Les rivaux.** Une douzaine d'enseignes dans quatre pays, chacune avec un patron, une stratégie
et une jauge de rivalité. Au-delà d'un seuil, elles attaquent : guerre des prix ciblée, ouverture
à côté de votre meilleure boutique, débauchage, exclusivité avec votre fournisseur, dénigrement,
surenchère sur vos baux. L'étude de marché révèle leurs intentions une semaine à l'avance ;
ripostez par une trêve, une campagne comparative ou une plainte. Elles se rachètent aussi entre elles.

**La croissance.**

| Statut | Condition | Débloque |
|---|---|---|
| Indépendant | — | — |
| Chaîne locale | 3 boutiques | Laboratoire central, carte de fidélité, autres villes |
| Enseigne régionale | 2 villes, 5 points de vente | Franchise |
| Enseigne nationale | 4 villes, 12 points de vente | Centrale d'achat, international |
| Multinationale | 2 pays, 28 points de vente | Notoriété internationale |
| Empire mondial | 4 pays, 45 points de vente | Victoire |

Les emplacements libres se raréfient : il faut racheter des boutiques ou des enseignes — sauf
là où vous détenez déjà 40 % du marché, l'Autorité de la concurrence s'y oppose. Les frais de
siège croissent plus vite que le réseau.

**Le reste.** Campagne de 16 objectifs servant de tutoriel, événements à choix (entente sur les
prix, revendications, investisseur…), contrats professionnels, trois difficultés, 18 succès,
classement, sauvegardes multiples, musique et effets synthétisés.

**Victoires** : *Empire*, *Fortune* (valeur ≥ 10 M€), *Domination* (≥ 50 % du marché national
pendant 56 jours), *Monopole* (plus aucun concurrent dans votre ville d'origine).

**Raccourcis :** `Espace` pause · `1`–`4` vitesse · `N` jour suivant · `Échap` menu.

## Structure

```
scripts/data.gd         constantes : clients, positionnements, recettes, quartiers, villes, statuts, IA
scripts/content.gd      difficultés, missions, succès, décisions, clients pros
scripts/world.gd        construction du monde
scripts/simulation.gd   boucle journalière, comptes, réputation, régulation, sauvegarde
scripts/market.gd       modèle de demande par type de client
scripts/staff.gd        personnel nommé
scripts/supply.gd       fournisseurs, entrepôts, stocks périssables
scripts/expansion.gd    statuts, ouvertures, franchises, laboratoires, baux
scripts/ai.gd           concurrents : gestion, expansion, fusions, rivalité et coups bas
scripts/contracts.gd, decisions.gd, progress.gd, profile.gd, audio.gd
scripts/app.gd, game.gd, ui/   interface
tests/balance_test.gd, tests/bot.gd
```

## Test d'équilibrage

```bash
godot --headless --path . --script res://tests/balance_test.gd
```

Deux stratégies automatiques : la « naïve » (ancienne recette gagnante : prix de référence,
catalogue par défaut, positionnement unique) ne doit plus gagner ; l'« experte » (adapter
vitrine et positionnement aux clients, recruter, s'étendre, franchiser, racheter) doit
atteindre l'Empire. Ajouter `-- --quick` pour une version courte.
