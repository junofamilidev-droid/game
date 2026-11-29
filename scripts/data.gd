extends RefCounted
## Données de conception de Fournil : toutes les constantes d'équilibrage sont ici.

# --- Calendrier -------------------------------------------------------------
const WEEKDAYS := ["Lun", "Mar", "Mer", "Jeu", "Ven", "Sam", "Dim"]
const WEEKDAY_FACTOR := [0.85, 0.9, 0.95, 1.0, 1.1, 1.35, 1.2]
const SEASON_LENGTH := 28
const SEASONS := ["Printemps", "Été", "Automne", "Hiver"]
const SEASON_FACTOR := [1.0, 0.9, 1.05, 1.15]

# --- Partie -----------------------------------------------------------------
const START_CASH := 12000.0
const BANKRUPTCY_DAYS := 5
const GOAL_VALUE := 1000000.0        # victoire « Fortune » : valeur de l'entreprise
const GOAL_SHARE := 0.6              # victoire « Domination » : part de marché de la ville…
const GOAL_SHARE_DAYS := 56          # …tenue pendant ce nombre de jours

# --- Équipe -----------------------------------------------------------------
const BAKER_SALARY := 70.0
const BAKER_POINTS := 200.0          # points de travail par boulanger et par jour
const SELLER_SALARY := 50.0
const SELLER_CAPACITY := 450.0       # articles vendus par vendeur et par jour
const MANAGER_SALARY := 110.0        # le gérant pilote la production de sa boutique
const HIRE_FEE := 250.0
const HQ_COST_PER_SHOP := 40.0       # frais de siège par boutique au-delà de la première

# --- Marché -----------------------------------------------------------------
const OUTSIDE_OPTION := 0.55         # attractivité de « ne rien acheter / supermarché »
const AUTO_BUY_PREMIUM := 1.15
const PREMIUM_COST := 1.4            # ingrédients premium : +40 % de coût…
const PREMIUM_QUALITY := 0.2         # …et +0.2 de qualité
const LOAN_CHUNK := 10000.0
const LOAN_PER_SHOP := 40000.0       # plafond d'emprunt par boutique détenue
const LOAN_DAILY_RATE := 0.0015
const AI_OVERHEAD := 1.4            # frais de structure des enseignes concurrentes (× charges fixes)
const AI_DIVIDENDS := 0.7           # part des bénéfices quotidiens reversée aux actionnaires
const AI_PRICE_FLOOR := 0.75        # un concurrent ne descend pas sous 75 % de son prix visé
const STUDY_COST := 1500.0
const STUDY_DAYS := 28
const FAIR_PRICE := 1.25             # au-delà de ce ratio prix/référence, la réputation souffre

const INGREDIENTS := {
	"farine": {"name": "Farine", "base": 0.6, "vol": 0.04},
	"beurre": {"name": "Beurre", "base": 5.0, "vol": 0.06},
	"sucre": {"name": "Sucre", "base": 0.9, "vol": 0.03},
}
const INGREDIENT_ORDER := ["farine", "beurre", "sucre"]

# labor : points de travail par unité ; rate : achats par habitant-client et par jour ;
# elasticity : sensibilité au prix ; recipe : kg d'ingrédient par unité.
const PRODUCTS := {
	"baguette": {"name": "Baguette", "base_price": 1.1, "labor": 0.25, "rate": 1.0,
		"elasticity": 1.8, "recipe": {"farine": 0.25}, "unlock": 0},
	"croissant": {"name": "Croissant", "base_price": 1.3, "labor": 0.5, "rate": 0.8,
		"elasticity": 1.5, "recipe": {"farine": 0.06, "beurre": 0.03}, "unlock": 0},
	"tarte": {"name": "Tarte aux fruits", "base_price": 14.0, "labor": 4.0, "rate": 0.04,
		"elasticity": 1.2, "recipe": {"farine": 0.2, "beurre": 0.1, "sucre": 0.1}, "unlock": 2500},
	"gateau": {"name": "Gâteau de fête", "base_price": 35.0, "labor": 10.0, "rate": 0.012,
		"elasticity": 0.9, "recipe": {"farine": 0.4, "beurre": 0.3, "sucre": 0.4}, "unlock": 8000},
}
const PRODUCT_ORDER := ["baguette", "croissant", "tarte", "gateau"]

# pop : clients potentiels par jour ; wealth : pouvoir d'achat (prix de référence) ;
# sens : sensibilité au prix ; rent : multiplicateur de loyer et de coût d'ouverture ;
# prefs : goûts ; weekend / summer : profil temporel.
const DISTRICTS := {
	"faubourg": {"name": "Faubourg", "pop": 672, "wealth": 0.95, "sens": 1.0, "rent": 0.8,
		"prefs": {"baguette": 1.2}, "weekend": 1.1, "summer": 1.0,
		"blurb": "Résidentiel et familial, fidèle à la baguette."},
	"centre": {"name": "Centre-ville", "pop": 728, "wealth": 1.25, "sens": 0.9, "rent": 1.6,
		"prefs": {"croissant": 1.3, "gateau": 1.2}, "weekend": 1.0, "summer": 1.1,
		"blurb": "Passant et aisé, mais loyers élevés."},
	"affaires": {"name": "Quartier des affaires", "pop": 616, "wealth": 1.2, "sens": 0.85, "rent": 1.4,
		"prefs": {"croissant": 1.5, "baguette": 1.1, "gateau": 0.6}, "weekend": 0.45, "summer": 0.85,
		"blurb": "Plein en semaine, désert le week-end."},
	"port": {"name": "Vieux-Port", "pop": 503, "wealth": 1.1, "sens": 0.95, "rent": 1.1,
		"prefs": {"tarte": 1.4, "gateau": 1.3}, "weekend": 1.3, "summer": 1.5,
		"blurb": "Touristique : explose l'été et le week-end."},
	"universite": {"name": "Cité universitaire", "pop": 588, "wealth": 0.7, "sens": 1.35, "rent": 0.6,
		"prefs": {"croissant": 1.2, "baguette": 1.1, "gateau": 0.5}, "weekend": 0.8, "summer": 0.5,
		"blurb": "Étudiants très sensibles au prix, vide l'été."},
	"hauts": {"name": "Les Hauts", "pop": 420, "wealth": 1.6, "sens": 0.65, "rent": 1.3,
		"prefs": {"gateau": 1.7, "tarte": 1.5}, "weekend": 1.2, "summer": 1.0,
		"blurb": "Chic et peu peuplé, amateur de pâtisserie fine."},
}
const DISTRICT_ORDER := ["faubourg", "centre", "affaires", "port", "universite", "hauts"]
const OPEN_COST := 9000.0            # × rent du quartier

const OVEN_LEVELS := [
	{"name": "Four à sole", "mult": 1.0, "cost": 0},
	{"name": "Four ventilé", "mult": 1.5, "cost": 5000},
	{"name": "Four à étages", "mult": 2.2, "cost": 15000},
	{"name": "Ligne de cuisson", "mult": 3.2, "cost": 40000},
]
# attract : poids dans le choix des clients ; rent : loyer de base (× quartier).
const SHOP_LEVELS := [
	{"name": "Échoppe", "attract": 1.0, "rent": 90.0, "cost": 0},
	{"name": "Boutique", "attract": 1.45, "rent": 160.0, "cost": 10000},
	{"name": "Boutique + salon de thé", "attract": 2.0, "rent": 260.0, "cost": 28000},
	{"name": "Grande enseigne", "attract": 2.7, "rent": 400.0, "cost": 60000},
]
const TRAINING_LEVELS := [
	{"name": "Savoir-faire de base", "quality": 0.0, "cost": 0},
	{"name": "Formation des équipes", "quality": 0.1, "cost": 4000},
	{"name": "Meilleur ouvrier", "quality": 0.2, "cost": 12000},
	{"name": "École maison", "quality": 0.32, "cost": 30000},
	{"name": "Excellence artisanale", "quality": 0.45, "cost": 60000},
]

# --- Concurrents ------------------------------------------------------------
# price : multiplicateur de prix visé ; quality : qualité de base ;
# expand : appétit d'expansion (0..1) ; react : réaction aux baisses de prix (0..1) ;
# wealth_pref : préférence pour les quartiers riches ; products : gamme.
const PERSONALITIES := {
	"equilibre": {"label": "Équilibrée", "price": 1.03, "quality": 1.0, "expand": 0.5, "react": 0.6,
		"wealth_pref": 0.0, "products": ["baguette", "croissant", "tarte", "gateau"]},
	"discount": {"label": "Discount", "price": 0.85, "quality": 0.8, "expand": 0.8, "react": 0.9,
		"wealth_pref": -0.6, "products": ["baguette", "croissant", "tarte"]},
	"premium": {"label": "Haut de gamme", "price": 1.3, "quality": 1.4, "expand": 0.3, "react": 0.15,
		"wealth_pref": 1.0, "products": ["baguette", "croissant", "tarte", "gateau"]},
	"independant": {"label": "Indépendant", "price": 1.0, "quality": 1.05, "expand": 0.15, "react": 0.4,
		"wealth_pref": 0.0, "products": ["baguette", "croissant", "tarte"]},
}
const START_COMPETITORS := [
	{"name": "La Mie Dorée", "personality": "equilibre", "cash": 20000.0, "reputation": 45.0,
		"shops": ["faubourg", "centre"]},
	{"name": "Pains & Cie", "personality": "discount", "cash": 20000.0, "reputation": 40.0,
		"shops": ["universite", "affaires"]},
	{"name": "Maison Verrier", "personality": "premium", "cash": 25000.0, "reputation": 60.0,
		"shops": ["hauts", "port"]},
]
const ENTRANT_NAMES := ["Au Bon Levain", "Le Pétrin d'Or", "Farine & Fils", "Chez Lucette",
	"La Fournée", "Boulangerie du Marché", "Le Grain de Blé", "Pain Perdu & Co"]

# --- Événements -------------------------------------------------------------
# scope : "city", "district" (un quartier au hasard), "player" (le joueur).
const EVENTS := [
	{"id": "fete", "name": "Fête du quartier", "days": 3, "weight": 3, "scope": "district", "demand": 1.6,
		"text": "Fête au %s : la demande grimpe !", "kind": "good"},
	{"id": "penurie", "name": "Pénurie de farine", "days": 5, "weight": 2, "scope": "city",
		"ingredient": "farine", "price": 1.9, "text": "Pénurie de farine : les prix s'envolent.", "kind": "bad"},
	{"id": "beurre", "name": "Flambée du beurre", "days": 6, "weight": 2, "scope": "city",
		"ingredient": "beurre", "price": 1.7, "text": "Le prix du beurre flambe.", "kind": "bad"},
	{"id": "panne", "name": "Panne de four", "days": 2, "weight": 2, "scope": "player", "capacity": 0.5,
		"text": "Panne de four dans votre boutique du %s : production réduite de moitié.", "kind": "bad"},
	{"id": "canicule", "name": "Canicule", "days": 4, "weight": 2, "scope": "city", "demand": 0.9,
		"product": {"gateau": 0.5, "tarte": 0.7}, "text": "Canicule : la pâtisserie ne se vend plus.", "kind": "bad"},
	{"id": "critique", "name": "Critique gastronomique", "days": 1, "weight": 2, "scope": "player",
		"reputation": 5.0, "text": "Un critique encense votre boutique du %s !", "kind": "good"},
	{"id": "inspection", "name": "Inspection sanitaire", "days": 1, "weight": 1, "scope": "player",
		"text": "Inspection sanitaire surprise au %s.", "kind": "event"},
	{"id": "greve", "name": "Grève des transports", "days": 3, "weight": 1, "scope": "city", "demand": 0.8,
		"text": "Grève des transports : moins de passage partout.", "kind": "bad"},
	{"id": "mariages", "name": "Saison des mariages", "days": 5, "weight": 1, "scope": "city",
		"product": {"gateau": 2.5, "tarte": 1.4}, "text": "Saison des mariages : les gâteaux s'arrachent.", "kind": "good"},
]
