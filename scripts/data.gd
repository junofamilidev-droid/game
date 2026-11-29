extends RefCounted
## Données de conception de Fournil : toutes les constantes d'équilibrage sont ici.

# --- Calendrier -------------------------------------------------------------
const WEEKDAYS := ["Lun", "Mar", "Mer", "Jeu", "Ven", "Sam", "Dim"]
const WEEKDAY_FACTOR := [0.85, 0.9, 0.95, 1.0, 1.1, 1.35, 1.2]
const SEASON_LENGTH := 28
const SEASONS := ["Printemps", "Été", "Automne", "Hiver"]
const SEASON_FACTOR := [1.0, 0.9, 1.05, 1.15]

# --- Partie -----------------------------------------------------------------
const BANKRUPTCY_DAYS := 5
const GOAL_VALUE := 10000000.0       # victoire « Fortune »
const GOAL_SHARE := 0.5              # victoire « Domination » : part du marché national…
const GOAL_SHARE_DAYS := 56          # …tenue pendant ce nombre de jours
const HOME_CITY := "valmont"

# --- Personnel --------------------------------------------------------------
# base_salary : salaire attendu pour une compétence de 1.0 ; output : points de travail
# (boulangers, chefs) ou articles servis (vendeurs) par jour à compétence 1.0.
const ROLES := {
	"boulanger": {"name": "Boulanger·ère", "base_salary": 70.0, "output": 200.0},
	"vendeur": {"name": "Vendeur·euse", "base_salary": 50.0, "output": 450.0},
	"chef": {"name": "Chef boulanger", "base_salary": 150.0, "output": 160.0},
	"gerant": {"name": "Gérant·e", "base_salary": 110.0, "output": 0.0},  # +5 moral, production plus juste
}
const ROLE_ORDER := ["chef", "boulanger", "vendeur", "gerant"]
const HIRE_FEE := 250.0
const TRAIN_COST := 600.0            # formation individuelle (× 2 pour un chef)
const SEVERANCE_DAYS := 10           # indemnité de licenciement en jours de salaire
const HQ_COST_PER_SHOP := 40.0       # frais de siège par boutique au-delà de la première
const FIRST_NAMES := ["Camille", "Dominique", "Sacha", "Alex", "Charlie", "Claude", "Morgan", "Lou",
	"Noa", "Eden", "Maël", "Andréa", "Louison", "Swann", "Jules", "Inès", "Léon", "Manon", "Hugo",
	"Chloé", "Nora", "Yanis", "Lina", "Théo", "Zoé", "Rayan", "Jade", "Malo", "Aya", "Gabin"]
const LAST_NAMES := ["Martin", "Bernard", "Dubois", "Moreau", "Laurent", "Girard", "Roux", "Fournier",
	"Lambert", "Fontaine", "Rousseau", "Blanc", "Garnier", "Faure", "André", "Mercier", "Boyer",
	"Chevalier", "Perrin", "Morin", "Lemoine", "Barbier", "Renaud", "Picard", "Caron", "Aubert"]

# --- Marché -----------------------------------------------------------------
const OUTSIDE_OPTION := 0.55         # attractivité de « ne rien acheter / supermarché »
const LOAN_CHUNK := 10000.0
const LOAN_PER_SHOP := 40000.0
const LOAN_DAILY_RATE := 0.0015
const AI_DIVIDENDS := 0.7
const AI_PRICE_FLOOR := 0.75
const STUDY_COST := 1500.0
const STUDY_DAYS := 28
const FAIR_PRICE := 1.25             # au-delà de ce ratio prix/référence ancrée, la réputation souffre
const LOYALTY_CARD_COST := 0.03      # remise accordée aux clients fidèles (part du CA)
const LEASE_DAYS := 224              # durée d'un bail (2 ans de jeu)

# Types de clients. price_sens : sensibilité au prix ; quality_w : poids de la qualité ;
# variety_w : poids du choix en vitrine ; ambience_w : poids de la taille/du cadre ;
# service_w : poids de la rapidité (vendeurs) ; fit : affinité avec chaque positionnement.
const SEGMENTS := {
	"presses": {"name": "Pressés", "price_sens": 0.8, "quality_w": 0.6, "variety_w": 0.3,
		"ambience_w": 0.2, "service_w": 1.0,
		"fit": {"discount": 1.0, "traditionnel": 1.0, "premium": 0.8},
		"desc": "Actifs pressés : rapidité, snacking, viennoiseries le matin."},
	"familles": {"name": "Familles", "price_sens": 1.35, "quality_w": 0.8, "variety_w": 0.4,
		"ambience_w": 0.3, "service_w": 0.4,
		"fit": {"discount": 1.25, "traditionnel": 1.0, "premium": 0.6},
		"desc": "Budget serré, gros volumes de pain."},
	"gourmets": {"name": "Gourmets", "price_sens": 0.55, "quality_w": 2.0, "variety_w": 0.8,
		"ambience_w": 0.8, "service_w": 0.3,
		"fit": {"discount": 0.45, "traditionnel": 1.0, "premium": 1.45},
		"desc": "Exigeants sur la qualité, aiment les spécialités et la pâtisserie fine."},
	"touristes": {"name": "Touristes", "price_sens": 0.7, "quality_w": 1.0, "variety_w": 0.6,
		"ambience_w": 1.2, "service_w": 0.5,
		"fit": {"discount": 0.8, "traditionnel": 1.15, "premium": 1.2},
		"desc": "De passage : spécialités, cadre agréable, glaces l'été."},
}
const SEGMENT_ORDER := ["presses", "familles", "gourmets", "touristes"]

# Positionnement d'une boutique. price_anchor : prix que les clients jugent normal (× référence) ;
# quality : qualité perçue ; ingredient_cost / wage : surcoûts associés.
const POSITIONS := {
	"discount": {"name": "Discount", "price_anchor": 0.8, "quality": 0.85, "ingredient_cost": 0.9, "wage": 0.95,
		"desc": "Prix bas, volumes : attire les familles, repousse les gourmets."},
	"traditionnel": {"name": "Traditionnel", "price_anchor": 1.0, "quality": 1.0, "ingredient_cost": 1.0, "wage": 1.0,
		"desc": "La boulangerie de quartier : plaît à tout le monde sans exceller."},
	"premium": {"name": "Haut de gamme", "price_anchor": 1.3, "quality": 1.2, "ingredient_cost": 1.25, "wage": 1.15,
		"desc": "Produits d'exception et prix élevés : gourmets et touristes."},
}
const POSITION_ORDER := ["discount", "traditionnel", "premium"]

# --- Ingrédients et fournisseurs --------------------------------------------
# base : prix de marché (€/kg) ; vol : volatilité ; shelf : durée de conservation (jours).
const INGREDIENTS := {
	"farine": {"name": "Farine", "base": 0.6, "vol": 0.04, "shelf": 120},
	"beurre": {"name": "Beurre", "base": 5.0, "vol": 0.06, "shelf": 20},
	"sucre": {"name": "Sucre", "base": 0.9, "vol": 0.03, "shelf": 365},
	"oeufs": {"name": "Œufs", "base": 2.5, "vol": 0.05, "shelf": 14},
	"chocolat": {"name": "Chocolat", "base": 8.0, "vol": 0.05, "shelf": 180},
	"fruits": {"name": "Fruits", "base": 3.5, "vol": 0.08, "shelf": 6},
	"garniture": {"name": "Garnitures", "base": 7.0, "vol": 0.05, "shelf": 5},
}
const INGREDIENT_ORDER := ["farine", "beurre", "sucre", "oeufs", "chocolat", "fruits", "garniture"]
# price : × prix du marché ; quality : effet sur la qualité des produits ; reliability : probabilité
# de livrer à temps (sinon achat d'urgence au comptant, +40 %).
const SUPPLIERS := {
	"farine": [
		{"id": "duval", "name": "Minoterie Duval", "price": 0.85, "quality": 0.9, "reliability": 0.93},
		{"id": "pres", "name": "Moulin des Prés", "price": 1.0, "quality": 1.0, "reliability": 0.98},
		{"id": "lefort", "name": "Moulins Lefort (bio)", "price": 1.45, "quality": 1.2, "reliability": 0.95}],
	"beurre": [
		{"id": "lacto", "name": "Laiterie Lacto", "price": 0.85, "quality": 0.88, "reliability": 0.97},
		{"id": "coop", "name": "Coopérative des Prés-Salés", "price": 1.0, "quality": 1.05, "reliability": 0.96},
		{"id": "argences", "name": "Crèmerie d'Argences (AOP)", "price": 1.4, "quality": 1.25, "reliability": 0.93}],
	"sucre": [
		{"id": "sucrerie", "name": "Sucrerie du Nord", "price": 1.0, "quality": 1.0, "reliability": 0.99}],
	"oeufs": [
		{"id": "elevage", "name": "Élevages Réunis", "price": 0.9, "quality": 0.92, "reliability": 0.96},
		{"id": "plein_air", "name": "Ferme du Plein Air", "price": 1.25, "quality": 1.15, "reliability": 0.94}],
	"chocolat": [
		{"id": "choco_std", "name": "Chocolaterie Industrielle", "price": 0.9, "quality": 0.9, "reliability": 0.98},
		{"id": "grand_cru", "name": "Cacao Grand Cru", "price": 1.5, "quality": 1.3, "reliability": 0.95}],
	"fruits": [
		{"id": "grossiste", "name": "Grossiste du MIN", "price": 0.9, "quality": 0.95, "reliability": 0.95},
		{"id": "vergers", "name": "Vergers du Coin", "price": 1.3, "quality": 1.2, "reliability": 0.9}],
	"garniture": [
		{"id": "traiteur", "name": "Traiteur Pro", "price": 1.0, "quality": 1.0, "reliability": 0.96},
		{"id": "charcutier", "name": "Charcuterie Artisanale", "price": 1.35, "quality": 1.2, "reliability": 0.93}],
}
const WAREHOUSE_LEVELS := [
	{"name": "Réserve", "capacity": 1500.0, "cost": 0},
	{"name": "Chambre froide", "capacity": 4000.0, "cost": 6000},
	{"name": "Entrepôt", "capacity": 10000.0, "cost": 18000},
	{"name": "Plateforme logistique", "capacity": 25000.0, "cost": 50000},
]
const EMERGENCY_PREMIUM := 1.4

# --- Catalogue --------------------------------------------------------------
# cat : famille ; labor : points de travail ; rate : achats par client et par jour ;
# elasticity : sensibilité au prix ; recipe : kg par unité ; unlock : coût de mise au point ;
# appeal : attrait par type de client (1.0 par défaut) ; season : saison exclusive (-1 = toute l'année).
const PRODUCTS := {
	"baguette": {"name": "Baguette", "cat": "Pain", "base_price": 1.1, "labor": 0.25, "rate": 0.9,
		"elasticity": 1.8, "recipe": {"farine": 0.25}, "unlock": 0, "season": -1,
		"appeal": {"familles": 1.3, "gourmets": 0.7}},
	"campagne": {"name": "Pain de campagne", "cat": "Pain", "base_price": 2.8, "labor": 0.35, "rate": 0.22,
		"elasticity": 1.5, "recipe": {"farine": 0.45}, "unlock": 0, "season": -1,
		"appeal": {"familles": 1.2, "presses": 0.5}},
	"levain": {"name": "Pain au levain", "cat": "Pain", "base_price": 3.8, "labor": 0.6, "rate": 0.16,
		"elasticity": 1.2, "recipe": {"farine": 0.5}, "unlock": 1500, "season": -1,
		"appeal": {"gourmets": 2.6, "familles": 0.6, "presses": 0.4}},
	"cereales": {"name": "Pain aux céréales", "cat": "Pain", "base_price": 3.2, "labor": 0.4, "rate": 0.14,
		"elasticity": 1.3, "recipe": {"farine": 0.4}, "unlock": 1500, "season": -1,
		"appeal": {"gourmets": 1.6, "presses": 1.1}},
	"croissant": {"name": "Croissant", "cat": "Viennoiserie", "base_price": 1.3, "labor": 0.5, "rate": 0.6,
		"elasticity": 1.5, "recipe": {"farine": 0.06, "beurre": 0.03}, "unlock": 0, "season": -1,
		"appeal": {"presses": 1.5, "touristes": 1.3}},
	"pain_choc": {"name": "Pain au chocolat", "cat": "Viennoiserie", "base_price": 1.4, "labor": 0.55, "rate": 0.5,
		"elasticity": 1.5, "recipe": {"farine": 0.06, "beurre": 0.03, "chocolat": 0.01}, "unlock": 0, "season": -1,
		"appeal": {"presses": 1.3, "familles": 1.2}},
	"brioche": {"name": "Brioche", "cat": "Viennoiserie", "base_price": 6.5, "labor": 1.5, "rate": 0.07,
		"elasticity": 1.3, "recipe": {"farine": 0.25, "beurre": 0.08, "oeufs": 0.06, "sucre": 0.04}, "unlock": 2500,
		"season": -1, "appeal": {"familles": 1.4, "touristes": 1.2}},
	"tarte": {"name": "Tarte aux fruits", "cat": "Pâtisserie", "base_price": 14.0, "labor": 4.0, "rate": 0.035,
		"elasticity": 1.2, "recipe": {"farine": 0.2, "beurre": 0.1, "sucre": 0.1, "fruits": 0.3}, "unlock": 2500,
		"season": -1, "appeal": {"gourmets": 1.5, "familles": 0.9, "presses": 0.3}},
	"eclair": {"name": "Éclair", "cat": "Pâtisserie", "base_price": 3.2, "labor": 1.0, "rate": 0.09,
		"elasticity": 1.2, "recipe": {"farine": 0.03, "beurre": 0.02, "oeufs": 0.03, "sucre": 0.02, "chocolat": 0.01},
		"unlock": 3000, "season": -1, "appeal": {"gourmets": 1.4, "touristes": 1.4, "presses": 0.8}},
	"gateau": {"name": "Gâteau de fête", "cat": "Pâtisserie", "base_price": 35.0, "labor": 10.0, "rate": 0.011,
		"elasticity": 0.9, "recipe": {"farine": 0.4, "beurre": 0.3, "sucre": 0.4, "oeufs": 0.3}, "unlock": 8000,
		"season": -1, "appeal": {"gourmets": 1.8, "familles": 1.0, "presses": 0.2, "touristes": 0.4}},
	"macarons": {"name": "Coffret de macarons", "cat": "Pâtisserie", "base_price": 9.0, "labor": 2.5, "rate": 0.04,
		"elasticity": 0.8, "recipe": {"sucre": 0.06, "oeufs": 0.03, "chocolat": 0.02}, "unlock": 10000, "season": -1,
		"appeal": {"gourmets": 3.0, "touristes": 2.5, "familles": 0.25, "presses": 0.4}},
	"sandwich": {"name": "Sandwich", "cat": "Snacking", "base_price": 5.5, "labor": 0.8, "rate": 0.2,
		"elasticity": 1.3, "recipe": {"farine": 0.12, "garniture": 0.08}, "unlock": 2000, "season": -1,
		"appeal": {"presses": 3.2, "touristes": 1.6, "familles": 0.35, "gourmets": 0.5}},
	"quiche": {"name": "Quiche", "cat": "Snacking", "base_price": 4.5, "labor": 1.0, "rate": 0.07,
		"elasticity": 1.3, "recipe": {"farine": 0.05, "beurre": 0.03, "oeufs": 0.07, "garniture": 0.05}, "unlock": 3000,
		"season": -1, "appeal": {"presses": 2.0, "familles": 0.8}},
	"chocolats": {"name": "Œufs en chocolat", "cat": "Saison", "base_price": 16.0, "labor": 3.0, "rate": 0.05,
		"elasticity": 1.0, "recipe": {"chocolat": 0.25, "sucre": 0.05}, "unlock": 2000, "season": 0,
		"appeal": {"familles": 1.5, "gourmets": 1.3}},
	"glace": {"name": "Glace artisanale", "cat": "Saison", "base_price": 3.5, "labor": 0.3, "rate": 0.16,
		"elasticity": 1.1, "recipe": {"sucre": 0.03, "fruits": 0.06, "oeufs": 0.02}, "unlock": 2000, "season": 1,
		"appeal": {"touristes": 3.0, "familles": 1.4}},
	"pain_epices": {"name": "Pain d'épices", "cat": "Saison", "base_price": 7.0, "labor": 1.5, "rate": 0.05,
		"elasticity": 1.0, "recipe": {"farine": 0.25, "sucre": 0.15}, "unlock": 2000, "season": 2,
		"appeal": {"familles": 1.3, "touristes": 1.3}},
	"galette": {"name": "Galette des rois", "cat": "Saison", "base_price": 22.0, "labor": 4.0, "rate": 0.05,
		"elasticity": 1.0, "recipe": {"farine": 0.3, "beurre": 0.25, "sucre": 0.15, "oeufs": 0.1}, "unlock": 2000,
		"season": 3, "appeal": {"familles": 1.5, "gourmets": 1.3, "presses": 0.5}},
}
const PRODUCT_ORDER := ["baguette", "campagne", "levain", "cereales", "croissant", "pain_choc", "brioche",
	"tarte", "eclair", "gateau", "macarons", "sandwich", "quiche", "chocolats", "glace", "pain_epices", "galette"]

# --- Quartiers --------------------------------------------------------------
# mix : répartition des types de clients ; wealth : pouvoir d'achat ; rent : loyer ;
# weekend / summer : profil temporel.
const ARCHETYPES := {
	"residentiel": {"name": "Résidentiel", "mix": {"presses": 0.2, "familles": 0.6, "gourmets": 0.15, "touristes": 0.05},
		"wealth": 0.95, "rent": 0.8, "weekend": 1.1, "summer": 1.0},
	"centre": {"name": "Centre", "mix": {"presses": 0.35, "familles": 0.25, "gourmets": 0.25, "touristes": 0.15},
		"wealth": 1.25, "rent": 1.6, "weekend": 1.0, "summer": 1.1},
	"affaires": {"name": "Affaires", "mix": {"presses": 0.7, "familles": 0.05, "gourmets": 0.2, "touristes": 0.05},
		"wealth": 1.2, "rent": 1.4, "weekend": 0.45, "summer": 0.85},
	"touristique": {"name": "Touristique", "mix": {"presses": 0.15, "familles": 0.2, "gourmets": 0.15, "touristes": 0.5},
		"wealth": 1.1, "rent": 1.1, "weekend": 1.3, "summer": 1.5},
	"universitaire": {"name": "Universitaire", "mix": {"presses": 0.45, "familles": 0.45, "gourmets": 0.05, "touristes": 0.05},
		"wealth": 0.7, "rent": 0.6, "weekend": 0.8, "summer": 0.5},
	"chic": {"name": "Chic", "mix": {"presses": 0.15, "familles": 0.25, "gourmets": 0.55, "touristes": 0.05},
		"wealth": 1.6, "rent": 1.3, "weekend": 1.2, "summer": 1.0},
	"populaire": {"name": "Populaire", "mix": {"presses": 0.25, "familles": 0.7, "gourmets": 0.03, "touristes": 0.02},
		"wealth": 0.75, "rent": 0.55, "weekend": 1.15, "summer": 0.95},
	"gare": {"name": "Gare", "mix": {"presses": 0.6, "familles": 0.15, "gourmets": 0.05, "touristes": 0.2},
		"wealth": 1.0, "rent": 1.2, "weekend": 0.9, "summer": 1.1},
}
# Emplacements possibles dans un quartier : passage (traffic) et loyer.
const SITE_TYPES := {
	"marche": {"name": "Place du marché", "traffic": 1.25, "rent": 1.3},
	"commercante": {"name": "Rue commerçante", "traffic": 1.0, "rent": 1.0},
	"calme": {"name": "Rue calme", "traffic": 0.75, "rent": 0.7},
	"angle": {"name": "Angle de boulevard", "traffic": 1.15, "rent": 1.15},
	"gare": {"name": "Face à la gare", "traffic": 1.35, "rent": 1.5},
	"galerie": {"name": "Galerie commerciale", "traffic": 1.1, "rent": 1.2},
}
const OPEN_COST := 9000.0            # × loyer du quartier × loyer de l'emplacement

# --- Villes et pays ---------------------------------------------------------
const COUNTRIES := {
	"france": {"name": "France", "entry": 0.0},
	"belgique": {"name": "Belgique", "entry": 90000.0},
	"suisse": {"name": "Suisse", "entry": 130000.0},
	"canada": {"name": "Canada", "entry": 180000.0},
}
const COUNTRY_ORDER := ["france", "belgique", "suisse", "canada"]
# districts : [identifiant, nom, archétype, population, emplacements]
const CITIES := {
	"valmont": {"name": "Valmont", "country": "france", "wealth": 1.0, "rent": 1.0, "entry": 0.0, "districts": [
		["faubourg", "Faubourg", "residentiel", 670, ["commercante", "calme", "angle"]],
		["centre", "Centre-ville", "centre", 730, ["marche", "commercante", "galerie"]],
		["affaires", "Quartier des affaires", "affaires", 620, ["angle", "galerie", "commercante"]],
		["port", "Vieux-Port", "touristique", 500, ["marche", "commercante", "calme"]],
		["universite", "Cité universitaire", "universitaire", 590, ["commercante", "calme", "angle"]],
		["hauts", "Les Hauts", "chic", 420, ["commercante", "calme"]]]},
	"montclair": {"name": "Montclair", "country": "france", "wealth": 1.0, "rent": 0.95, "entry": 30000.0, "districts": [
		["centre", "Centre", "centre", 650, ["marche", "commercante", "galerie"]],
		["gare", "Quartier de la gare", "gare", 560, ["gare", "angle", "commercante"]],
		["tanneurs", "Les Tanneurs", "populaire", 600, ["commercante", "calme", "angle"]],
		["bellevue", "Bellevue", "chic", 380, ["commercante", "calme"]],
		["campus", "Campus", "universitaire", 520, ["commercante", "angle"]]]},
	"saint_aubin": {"name": "Saint-Aubin-sur-Mer", "country": "france", "wealth": 1.05, "rent": 1.0, "entry": 30000.0, "districts": [
		["front", "Front de mer", "touristique", 540, ["marche", "angle", "commercante"]],
		["centre", "Centre", "centre", 420, ["commercante", "galerie"]],
		["dunes", "Les Dunes", "residentiel", 450, ["commercante", "calme"]],
		["port", "Port de pêche", "populaire", 400, ["marche", "calme"]]]},
	"lorvel": {"name": "Lorvel", "country": "france", "wealth": 1.0, "rent": 0.9, "entry": 30000.0, "districts": [
		["centre", "Centre", "centre", 480, ["marche", "commercante"]],
		["zone", "Zone d'affaires", "affaires", 520, ["galerie", "angle"]],
		["coteaux", "Les Coteaux", "residentiel", 500, ["commercante", "calme", "angle"]],
		["gare", "Gare", "gare", 430, ["gare", "commercante"]]]},
	"brevannes": {"name": "Brévannes", "country": "belgique", "wealth": 1.05, "rent": 1.0, "entry": 40000.0, "districts": [
		["grand_place", "Grand-Place", "touristique", 580, ["marche", "angle", "commercante"]],
		["europeen", "Quartier européen", "affaires", 620, ["galerie", "angle", "commercante"]],
		["ixelles", "Ixelles-le-Haut", "chic", 430, ["commercante", "calme"]],
		["marolles", "Les Marolles", "populaire", 540, ["marche", "commercante", "calme"]]]},
	"lacombe": {"name": "Lacombe", "country": "suisse", "wealth": 1.45, "rent": 1.5, "entry": 40000.0, "districts": [
		["vieille_ville", "Vieille ville", "touristique", 500, ["marche", "commercante"]],
		["banques", "Quartier des banques", "affaires", 580, ["galerie", "angle", "commercante"]],
		["rive", "Rive gauche", "chic", 460, ["commercante", "calme", "angle"]],
		["plainpalais", "Plainpalais", "universitaire", 440, ["commercante", "calme"]]]},
	"riviere": {"name": "Rivière-aux-Pins", "country": "canada", "wealth": 1.15, "rent": 1.0, "entry": 40000.0, "districts": [
		["vieux", "Vieux-Rivière", "touristique", 520, ["marche", "commercante", "angle"]],
		["affaires", "Centre des affaires", "affaires", 660, ["galerie", "angle", "commercante"]],
		["plateau", "Le Plateau", "residentiel", 580, ["commercante", "calme", "angle"]],
		["campus", "Campus", "universitaire", 500, ["commercante", "calme"]]]},
}
const CITY_ORDER := ["valmont", "montclair", "saint_aubin", "lorvel", "brevannes", "lacombe", "riviere"]

# --- Statut de l'entreprise -------------------------------------------------
# Conditions : shops (boutiques détenues), outlets (détenues + franchisées), cities, countries.
const TIERS := [
	{"id": "independant", "name": "Indépendant", "req": {},
		"perks": "Une ou deux boutiques dans votre ville.", "unlocks": []},
	{"id": "locale", "name": "Chaîne locale", "req": {"shops": 3},
		"perks": "Laboratoire central, carte de fidélité, implantation dans d'autres villes du pays.",
		"unlocks": ["lab", "loyalty", "other_cities"]},
	{"id": "regionale", "name": "Enseigne régionale", "req": {"cities": 2, "outlets": 5},
		"perks": "Franchise : des partenaires ouvrent des boutiques sous votre marque.", "unlocks": ["franchise"]},
	{"id": "nationale", "name": "Enseigne nationale", "req": {"cities": 4, "outlets": 12},
		"perks": "Centrale d'achat (−10 % sur les ingrédients), expansion à l'international.",
		"unlocks": ["purchasing", "international"]},
	{"id": "multinationale", "name": "Multinationale", "req": {"countries": 2, "outlets": 28},
		"perks": "Notoriété internationale : +5 % d'attractivité partout.", "unlocks": ["halo"]},
	{"id": "empire", "name": "Empire mondial", "req": {"countries": 4, "outlets": 45},
		"perks": "Victoire « Empire » : vous êtes la référence mondiale de la boulangerie.", "unlocks": []},
]
const LAB_COST := 45000.0
const LAB_DAILY := 400.0
const LAB_EFFICIENCY := 1.3          # productivité des boulangers de la ville
const LAB_INGREDIENTS := 0.92
const FRANCHISE_FEE := 3000.0        # droit d'entrée payé par le franchisé (net des frais d'accompagnement)
const FRANCHISES_PER_SHOP := 2       # chaque boutique en propre peut encadrer 2 franchisés
const FRANCHISE_ROYALTY := 0.05      # redevance sur le chiffre d'affaires

# --- Niveaux ----------------------------------------------------------------
const OVEN_LEVELS := [
	{"name": "Four à sole", "mult": 1.0, "cost": 0},
	{"name": "Four ventilé", "mult": 1.5, "cost": 5000},
	{"name": "Four à étages", "mult": 2.2, "cost": 15000},
	{"name": "Ligne de cuisson", "mult": 3.2, "cost": 40000},
]
# attract : cadre (pondéré par le goût de chaque client pour l'ambiance) ; slots : vitrine.
const SHOP_LEVELS := [
	{"name": "Échoppe", "attract": 1.0, "rent": 90.0, "cost": 0, "slots": 4},
	{"name": "Boutique", "attract": 1.45, "rent": 160.0, "cost": 10000, "slots": 6},
	{"name": "Boutique + salon de thé", "attract": 2.0, "rent": 260.0, "cost": 28000, "slots": 9},
	{"name": "Grande enseigne", "attract": 2.7, "rent": 400.0, "cost": 60000, "slots": 12},
]
const TRAINING_LEVELS := [
	{"name": "Savoir-faire de base", "quality": 0.0, "cost": 0},
	{"name": "Formation des équipes", "quality": 0.08, "cost": 4000},
	{"name": "Meilleur ouvrier", "quality": 0.16, "cost": 12000},
	{"name": "École maison", "quality": 0.26, "cost": 30000},
	{"name": "Excellence artisanale", "quality": 0.36, "cost": 60000},
]

# --- Concurrents ------------------------------------------------------------
# position : positionnement de leurs boutiques ; quality : savoir-faire ; expand : appétit d'expansion ;
# react : réaction aux baisses de prix ; aggression : propension aux coups bas ;
# wealth_pref : goût pour les quartiers riches ; catalog : gamme.
const PERSONALITIES := {
	"equilibre": {"label": "Équilibrée", "position": "traditionnel", "quality": 1.0, "expand": 0.5, "react": 0.6,
		"aggression": 0.5, "wealth_pref": 0.0,
		"catalog": ["baguette", "campagne", "croissant", "pain_choc", "tarte", "eclair", "sandwich", "gateau"]},
	"discount": {"label": "Discount", "position": "discount", "quality": 0.85, "expand": 0.8, "react": 0.9,
		"aggression": 0.8, "wealth_pref": -0.6,
		"catalog": ["baguette", "campagne", "croissant", "pain_choc", "sandwich", "brioche"]},
	"premium": {"label": "Haut de gamme", "position": "premium", "quality": 1.15, "expand": 0.3, "react": 0.15,
		"aggression": 0.3, "wealth_pref": 1.0,
		"catalog": ["baguette", "levain", "croissant", "pain_choc", "tarte", "eclair", "macarons", "gateau", "brioche"]},
	"independant": {"label": "Indépendant", "position": "traditionnel", "quality": 1.05, "expand": 0.15, "react": 0.4,
		"aggression": 0.2, "wealth_pref": 0.0,
		"catalog": ["baguette", "campagne", "croissant", "pain_choc", "tarte", "quiche"]},
}
# shops : [ville, quartier]
const START_COMPETITORS := [
	{"name": "La Mie Dorée", "leader": "Bernard Morel", "personality": "equilibre", "country": "france",
		"cash": 80000.0, "reputation": 50.0,
		"shops": [["valmont", "faubourg"], ["valmont", "centre"], ["montclair", "centre"], ["lorvel", "centre"], ["saint_aubin", "centre"]]},
	{"name": "Pains & Cie", "leader": "Sandra Costa", "personality": "discount", "country": "france",
		"cash": 70000.0, "reputation": 42.0,
		"shops": [["valmont", "universite"], ["valmont", "affaires"], ["montclair", "tanneurs"], ["saint_aubin", "port"], ["lorvel", "gare"]]},
	{"name": "Maison Verrier", "leader": "Hélène Verrier", "personality": "premium", "country": "france",
		"cash": 50000.0, "reputation": 62.0, "shops": [["valmont", "hauts"], ["valmont", "port"]]},
	{"name": "Au Pétrin de Montclair", "leader": "Yves Lagarde", "personality": "independant", "country": "france",
		"cash": 15000.0, "reputation": 50.0, "shops": [["montclair", "gare"], ["montclair", "bellevue"]]},
	{"name": "La Boulange des Dunes", "leader": "Marine Le Goff", "personality": "independant", "country": "france",
		"cash": 12000.0, "reputation": 50.0, "shops": [["saint_aubin", "front"]]},
	{"name": "Boulangerie Gaspard", "leader": "Paul Gaspard", "personality": "equilibre", "country": "france",
		"cash": 15000.0, "reputation": 50.0, "shops": [["lorvel", "coteaux"], ["lorvel", "zone"]]},
	{"name": "Maison Vandamme", "leader": "Pieter Vandamme", "personality": "premium", "country": "belgique",
		"cash": 50000.0, "reputation": 60.0, "shops": [["brevannes", "grand_place"], ["brevannes", "ixelles"]]},
	{"name": "Pain Express", "leader": "Karim Benali", "personality": "discount", "country": "belgique",
		"cash": 35000.0, "reputation": 42.0, "shops": [["brevannes", "europeen"], ["brevannes", "marolles"]]},
	{"name": "Confiserie Kessler", "leader": "Ursula Kessler", "personality": "premium", "country": "suisse",
		"cash": 70000.0, "reputation": 65.0, "shops": [["lacombe", "vieille_ville"], ["lacombe", "rive"]]},
	{"name": "Brot & Co", "leader": "Lukas Meier", "personality": "equilibre", "country": "suisse",
		"cash": 50000.0, "reputation": 50.0, "shops": [["lacombe", "banques"], ["lacombe", "plainpalais"]]},
	{"name": "Boulangeries Pelletier", "leader": "Josée Pelletier", "personality": "equilibre", "country": "canada",
		"cash": 55000.0, "reputation": 50.0, "shops": [["riviere", "affaires"], ["riviere", "plateau"], ["riviere", "vieux"]]},
	{"name": "Mie Express", "leader": "Kevin Tremblay", "personality": "discount", "country": "canada",
		"cash": 35000.0, "reputation": 40.0, "shops": [["riviere", "campus"]]},
]
const ENTRANT_NAMES := ["Au Bon Levain", "Le Pétrin d'Or", "Farine & Fils", "Chez Lucette",
	"La Fournée", "Boulangerie du Marché", "Le Grain de Blé", "Pain Perdu & Co", "L'Épi Doré",
	"Mie & Miel", "Le Fournil d'Antan", "Croûte & Co"]
const ENTRANT_LEADERS := ["Lucette Arnaud", "Romain Vidal", "Agnès Collin", "Samir Haddad",
	"Élodie Marchand", "Tom Riviera", "Nadia Ferreira", "Joël Brun"]

# --- Événements -------------------------------------------------------------
# scope : "city" (une ville au hasard), "district" (un quartier), "player" (une boutique du joueur).
const EVENTS := [
	{"id": "fete", "name": "Fête de quartier", "days": 3, "weight": 3, "scope": "district", "demand": 1.6,
		"text": "Fête dans le quartier %s : la demande grimpe !", "kind": "good"},
	{"id": "penurie", "name": "Pénurie de farine", "days": 5, "weight": 2, "scope": "world",
		"ingredient": "farine", "price": 1.9, "text": "Pénurie de farine : les prix s'envolent.", "kind": "bad"},
	{"id": "beurre", "name": "Flambée du beurre", "days": 6, "weight": 2, "scope": "world",
		"ingredient": "beurre", "price": 1.7, "text": "Le prix du beurre flambe.", "kind": "bad"},
	{"id": "panne", "name": "Panne de four", "days": 2, "weight": 2, "scope": "player", "capacity": 0.5,
		"text": "Panne de four dans votre boutique %s : production réduite de moitié.", "kind": "bad"},
	{"id": "canicule", "name": "Canicule", "days": 4, "weight": 2, "scope": "city", "demand": 0.9,
		"product": {"gateau": 0.5, "tarte": 0.7, "glace": 2.0}, "text": "Canicule à %s : la pâtisserie souffre, les glaces s'arrachent.", "kind": "event"},
	{"id": "critique", "name": "Critique gastronomique", "days": 1, "weight": 2, "scope": "player",
		"reputation": 4.0, "loyalty": 0.05, "text": "Un critique encense votre boutique %s !", "kind": "good"},
	{"id": "inspection", "name": "Inspection sanitaire", "days": 1, "weight": 1, "scope": "player",
		"text": "Inspection sanitaire surprise : boutique %s.", "kind": "event"},
	{"id": "greve", "name": "Grève des transports", "days": 3, "weight": 1, "scope": "city", "demand": 0.8,
		"text": "Grève des transports à %s : moins de passage.", "kind": "bad"},
	{"id": "mariages", "name": "Saison des mariages", "days": 5, "weight": 1, "scope": "city",
		"product": {"gateau": 2.5, "tarte": 1.4, "macarons": 1.8}, "text": "Saison des mariages à %s : les gâteaux s'arrachent.", "kind": "good"},
	{"id": "tendance_levain", "name": "Mode du pain au levain", "days": 14, "weight": 1, "scope": "world",
		"product": {"levain": 1.8, "cereales": 1.3}, "text": "Tendance : tout le monde veut du pain au levain !", "kind": "event"},
	{"id": "tendance_snack", "name": "Engouement pour le snacking", "days": 14, "weight": 1, "scope": "world",
		"product": {"sandwich": 1.5, "quiche": 1.5}, "text": "Tendance : la pause déjeuner rapide explose.", "kind": "event"},
]
