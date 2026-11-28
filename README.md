# Fournil

Jeu de gestion / stratégie réalisé avec **Godot 4.3** : partez d'une petite échoppe et
bâtissez une chaîne de boulangeries dans une ville disputée par des enseignes concurrentes.

## Lancer le jeu

1. Installer [Godot 4.3+](https://godotengine.org/download) (version standard, pas .NET).
2. Ouvrir Godot → *Importer* → choisir `project.godot`.
3. Appuyer sur **F5**.

## Le jeu

**La ville** compte 6 quartiers aux profils très différents : population, pouvoir d'achat,
sensibilité au prix, loyers, goûts (le quartier des affaires adore les croissants mais se
vide le week-end, le Vieux-Port explose l'été, Les Hauts raffolent de pâtisserie fine…).

**Le marché** : dans chaque quartier, les clients répartissent leurs achats entre les
boulangeries présentes selon le prix (comparé à la référence du quartier), la qualité,
la réputation, la taille de la boutique et le marketing. Une partie n'achète rien.

**Les concurrents**, pilotés par une IA, ont chacun leur stratégie :

| Enseigne | Stratégie |
|---|---|
| La Mie Dorée | Équilibrée, présente partout |
| Pains & Cie | Discount, réagit vite aux baisses de prix |
| Maison Verrier | Haut de gamme, vise les quartiers riches |
| Nouveaux entrants | Arrivent là où vous êtes seul et cher, ou dans les quartiers vides |

Ils fixent leurs prix, embauchent, s'agrandissent, ouvrent et ferment des boutiques,
et peuvent faire faillite.

**Vos leviers**

- **Boutiques** : prix, production, équipe (boulangers / vendeurs), gérant automatique,
  agrandissement, four. Une boutique par quartier.
- **Marché & concurrence** : parts de marché par quartier, potentiel estimé d'une
  ouverture, rachat d'une boutique ou d'une enseigne entière (moins chère si elle est en
  difficulté), **étude de marché** révélant trésorerie, rentabilité et parts des rivaux.
- **Approvisionnement** : entrepôt central, cours des ingrédients, achat automatique,
  gamme premium (plus chère, meilleure qualité).
- **Entreprise** : qualité de la marque (formation), recettes, marketing, emprunts.

**Monopole et régulation** : au-delà de 45 % de part de marché, l'Autorité de la
concurrence enquête et sanctionne les prix abusifs. Être seul et cher dans un quartier
attire de nouveaux concurrents.

**Victoire** (une seule suffit, la partie continue ensuite) :
*Fortune* (valeur de l'entreprise ≥ 500 000 €), *Domination* (≥ 60 % du marché pendant
28 jours) ou *Monopole* (plus aucun concurrent). Cinq jours de suite dans le rouge : faillite.

**Raccourcis :** `Espace` pause · `1`–`4` vitesse · `N` jour suivant.
Sauvegarde / chargement depuis le menu *Partie*.

## Structure

```
project.godot
scenes/main.tscn            # scène racine (l'interface est construite en code)
scripts/data.gd             # toutes les constantes d'équilibrage
scripts/simulation.gd       # moteur : marché, boutiques, enseignes, événements, régulation
scripts/ai.gd               # IA des concurrents
scripts/main.gd             # coque de l'interface (barre, onglets, journal, temps)
scripts/ui/                 # pages : tableau de bord, boutiques, marché, approvisionnement, entreprise
tests/balance_test.gd       # test d'équilibrage headless
tests/bot.gd                # stratégie automatique utilisée par le test
```

## Test d'équilibrage

```bash
godot --headless --path . --script res://tests/balance_test.gd
```

Fait jouer une stratégie passive et une stratégie d'expansion sur 6 graines, vérifie que
l'expansion mène à la victoire et que la sauvegarde est fidèle (`-- --verbose` pour suivre
une partie).
