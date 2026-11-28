# Fournil

Petit jeu de gestion / tycoon réalisé avec **Godot 4.3** : vous dirigez une boulangerie
et devez atteindre **100 000 €** de trésorerie sans faire faillite.

## Lancer le jeu

1. Installer [Godot 4.3+](https://godotengine.org/download) (version standard, pas .NET).
2. Ouvrir Godot → *Importer* → choisir `project.godot`.
3. Appuyer sur **F5**.

## Comment jouer

Chaque jour, vos boulangers produisent les quantités planifiées (dans la limite de leur
temps de travail et des ingrédients en stock), puis les clients achètent.

| Levier | Effet |
|---|---|
| **Prix** | Comparé au concurrent (La Mie Dorée) : trop cher → moins de clients et réputation en baisse ; moins cher → guerre des prix. |
| **Production** | Les invendus sont perdus ; les ruptures font baisser la réputation. Visez la *demande estimée*. |
| **Ingrédients** | Le marché fluctue. Achetez en gros quand c'est vert, ou laissez l'achat automatique (+15 %). |
| **Équipe** | Boulangers = capacité de production. Vendeurs = clients servis par jour. |
| **Investir** | Four (capacité), boutique (clientèle, mais loyer plus cher), marketing, nouvelles recettes. |
| **Finance** | Emprunts par tranches de 5 000 € (plafond 30 000 €). |

Des événements aléatoires (fête du quartier, pénurie, panne de four, critique gastronomique,
inspection sanitaire…) viennent bousculer vos plans. Cinq jours consécutifs dans le rouge
et c'est la faillite.

**Raccourcis :** `Espace` pause · `1`–`4` vitesse · `N` jour suivant (en pause).
La partie peut être sauvegardée / chargée depuis le menu *Partie*.

## Structure

```
project.godot
scenes/main.tscn         # scène racine (l'interface est construite en code)
scripts/simulation.gd    # moteur de simulation, indépendant de l'interface
scripts/main.gd          # interface utilisateur
scripts/line_chart.gd    # graphique de trésorerie
tests/balance_test.gd    # test d'équilibrage headless
```

Toutes les constantes d'équilibrage (prix, salaires, recettes, niveaux, événements)
sont regroupées en haut de `scripts/simulation.gd`.

## Test d'équilibrage

```bash
godot --headless --path . --script res://tests/balance_test.gd
```

Le test fait jouer une stratégie passive et une stratégie active sur 8 graines, vérifie
que la stratégie active gagne, et que la sauvegarde/chargement est fidèle.
