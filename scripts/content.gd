extends RefCounted
## Contenu narratif et progression : difficultés, missions, succès, décisions, clients pros.
## Les conditions sont des chaînes « type:valeur » évaluées par Simulation.check().

# --- Difficultés ------------------------------------------------------------
const DIFFICULTIES := {
	"facile": {"name": "Apprenti", "desc": "Trésorerie confortable, concurrents prudents. Idéal pour découvrir.",
		"start_cash": 20000.0, "start_rep": 50.0, "ai_overhead": 1.6, "ai_expand": 0.6, "ai_react": 0.7,
		"score": 0.75},
	"normal": {"name": "Artisan", "desc": "L'expérience prévue : une vraie bataille pour la ville.",
		"start_cash": 12000.0, "start_rep": 45.0, "ai_overhead": 1.4, "ai_expand": 1.0, "ai_react": 1.0,
		"score": 1.0},
	"difficile": {"name": "Meilleur ouvrier", "desc": "Peu de fonds, concurrents agressifs et efficaces.",
		"start_cash": 6000.0, "start_rep": 38.0, "ai_overhead": 1.15, "ai_expand": 1.8, "ai_react": 1.3,
		"score": 1.5},
}
const DIFFICULTY_ORDER := ["facile", "normal", "difficile"]

# --- Campagne d'objectifs (sert aussi de tutoriel) --------------------------
const MISSIONS := [
	{"title": "Premiers pas", "cond": "plan_ok",
		"desc": "Produisez au moins 90 % de la demande prévue de baguettes et de croissants.",
		"hint": "Onglet Boutiques : comparez la colonne « Demande » et ajustez « À produire ».", "reward": 500.0},
	{"title": "Une nouvelle recette", "cond": "unlocked:tarte",
		"desc": "Débloquez la tarte aux fruits : elle rapporte bien plus par unité.",
		"hint": "Onglet Entreprise → Recettes.", "reward": 1000.0},
	{"title": "Bien servir", "cond": "rep:55",
		"desc": "Atteignez 55 de réputation en évitant les ruptures et les prix abusifs.",
		"hint": "Produisez un peu plus que la demande et restez près du prix de référence.", "reward": 1000.0},
	{"title": "Connaître l'ennemi", "cond": "study",
		"desc": "Commandez une étude de marché pour analyser la concurrence.",
		"hint": "Onglet Marché & concurrence → « Étude de marché ».", "reward": 1500.0},
	{"title": "Deuxième adresse", "cond": "shops:2",
		"desc": "Ouvrez ou rachetez une deuxième boutique.",
		"hint": "Onglet Marché : comparez le « potentiel » des quartiers et leur coût d'ouverture.", "reward": 2500.0},
	{"title": "Premier contrat", "cond": "contracts:1",
		"desc": "Honorez un contrat professionnel jusqu'au bout.",
		"hint": "Onglet Contrats : acceptez une offre que vos boulangers peuvent absorber.", "reward": 2000.0},
	{"title": "Savoir-faire", "cond": "training:1",
		"desc": "Formez vos équipes pour améliorer la qualité de la marque.",
		"hint": "Onglet Entreprise → Qualité de la marque.", "reward": 2000.0},
	{"title": "Une petite chaîne", "cond": "shops:3",
		"desc": "Possédez trois boutiques.", "hint": "Le gérant automatique soulage la gestion quotidienne.",
		"reward": 3000.0},
	{"title": "Le quart de la ville", "cond": "share:0.25",
		"desc": "Détenez 25 % du marché de la ville.", "hint": "Taille des boutiques, qualité et marketing augmentent votre attractivité.",
		"reward": 5000.0},
	{"title": "Croissance externe", "cond": "acquisitions:1",
		"desc": "Rachetez une boutique ou une enseigne concurrente.",
		"hint": "Les enseignes en difficulté (voir l'étude de marché) se vendent moins cher.", "reward": 5000.0},
	{"title": "Pièces montées", "cond": "unlocked:gateau",
		"desc": "Mettez le gâteau de fête au menu.", "hint": "Il se vend surtout dans les quartiers riches.",
		"reward": 3000.0},
	{"title": "Salon de thé", "cond": "level:2",
		"desc": "Agrandissez une boutique jusqu'au salon de thé.", "hint": "Onglet Boutiques → Agrandir.",
		"reward": 5000.0},
	{"title": "Entreprise prospère", "cond": "value:200000",
		"desc": "Faites grimper la valeur de l'entreprise à 200 000 €.", "hint": "Les boutiques rentables valent plus cher.",
		"reward": 10000.0},
	{"title": "Leader du marché", "cond": "share:0.45",
		"desc": "Détenez 45 % du marché — attention à l'Autorité de la concurrence.",
		"hint": "Gardez des prix raisonnables pour éviter les amendes.", "reward": 10000.0},
]

# --- Succès (conservés d'une partie à l'autre) ------------------------------
const ACHIEVEMENTS := [
	{"id": "contract1", "name": "Livreur officiel", "desc": "Honorer un premier contrat professionnel.", "cond": "contracts:1"},
	{"id": "contract10", "name": "Partenaire des pros", "desc": "Honorer 10 contrats.", "cond": "contracts:10"},
	{"id": "chain6", "name": "Une boutique par quartier", "desc": "Posséder 6 boutiques.", "cond": "shops:6"},
	{"id": "rep100", "name": "Adorée du public", "desc": "Atteindre 100 de réputation.", "cond": "rep:100"},
	{"id": "opa", "name": "OPA", "desc": "Racheter une enseigne entière.", "cond": "firms_bought:1"},
	{"id": "pricewar", "name": "Guerre des prix", "desc": "Voir un concurrent faire faillite.", "cond": "rivals_bankrupt:1"},
	{"id": "share70", "name": "Incontournable", "desc": "Détenir 70 % du marché.", "cond": "share:0.7"},
	{"id": "whistle", "name": "Lanceur d'alerte", "desc": "Dénoncer une entente sur les prix.", "cond": "cartel_reported:1"},
	{"id": "excellence", "name": "Excellence", "desc": "Atteindre le niveau de qualité maximal.", "cond": "training:4"},
	{"id": "fortune", "name": "Fortune", "desc": "Remporter la victoire « Fortune ».", "cond": "victory:fortune"},
	{"id": "domination", "name": "Domination", "desc": "Remporter la victoire « Domination ».", "cond": "victory:domination"},
	{"id": "monopole", "name": "Monopole", "desc": "Remporter la victoire « Monopole ».", "cond": "victory:monopole"},
	{"id": "fast", "name": "Ascension éclair", "desc": "Gagner avant le jour 300.", "cond": "victory_before:300"},
	{"id": "noloan", "name": "Sans banquier", "desc": "Gagner sans jamais emprunter.", "cond": "victory_noloan"},
	{"id": "hard", "name": "Meilleur ouvrier de France", "desc": "Gagner en difficulté maximale.", "cond": "victory_diff:difficile"},
]

# --- Décisions --------------------------------------------------------------
# Effets reconnus par Simulation.apply_effects() :
#   cash, rep, flour_fixed [jours, prix], salary_mult, strike [proba, jours], boost [jours, mult],
#   gamble [proba, gain, gain_sinon], cartel [jours], report_cartel, risk [proba, rep],
#   apprentices [jours], royalty [jours, taux], buy_offer [remise].
# Les textes peuvent contenir {rival}, {district}, {staff_cost}.
const DECISIONS := [
	{"id": "meunier", "title": "Offre d'un meunier", "weight": 3, "min_day": 10,
		"text": "Un meunier indépendant propose de vous livrer toute votre farine à 0,45 €/kg pendant 60 jours, contre un acompte de 1 500 €.",
		"options": [
			{"label": "Signer", "desc": "−1 500 €, farine à prix fixe 60 jours", "effects": {"cash": -1500.0, "flour_fixed": [60, 0.45]}},
			{"label": "Décliner", "desc": "Rester au prix du marché", "effects": {}}]},
	{"id": "salaires", "title": "Revendication salariale", "weight": 2, "min_day": 30,
		"text": "Vos équipes réclament une augmentation de 10 %. Le climat se tend dans les fournils.",
		"options": [
			{"label": "Augmenter", "desc": "Salaires +10 % définitivement, +2 réputation", "effects": {"salary_mult": 1.1, "rep": 2.0}},
			{"label": "Prime unique", "desc": "Payer {staff_cost} une fois", "effects": {"staff_bonus": 1}},
			{"label": "Refuser", "desc": "Risque de grève (50 %) : production divisée par deux 3 jours", "effects": {"strike": [0.5, 3]}}]},
	{"id": "tele", "title": "Émission culinaire", "weight": 2, "min_day": 20,
		"text": "Une émission de télévision veut tourner un reportage dans votre boutique phare. Le tournage perturbe l'activité et coûte 2 500 €.",
		"options": [
			{"label": "Accepter", "desc": "−2 500 €, +6 réputation, attractivité +25 % pendant 14 jours", "effects": {"cash": -2500.0, "rep": 6.0, "boost": [14, 1.25]}},
			{"label": "Refuser", "desc": "Rien ne change", "effects": {}}]},
	{"id": "entente", "title": "Une proposition discrète", "weight": 2, "min_day": 40, "needs": "rival",
		"text": "Le patron de {rival} vous invite à déjeuner : « Et si nous arrêtions de nous faire la guerre ? Relevons tous les deux nos prix de 15 %… »",
		"options": [
			{"label": "Accepter l'entente", "desc": "Le rival monte ses prix 60 jours — mais l'Autorité peut le découvrir (amende lourde)", "effects": {"cartel": [60]}},
			{"label": "Refuser poliment", "desc": "+1 réputation", "effects": {"rep": 1.0}},
			{"label": "Dénoncer à l'Autorité", "desc": "Le rival est sanctionné, +4 réputation", "effects": {"report_cartel": 1}}]},
	{"id": "salon", "title": "Salon gourmand", "weight": 2, "min_day": 15,
		"text": "Le salon gourmand de la ville cherche des exposants. Le stand coûte 800 €.",
		"options": [
			{"label": "Exposer", "desc": "70 % de chances de gagner 2 600 €, sinon 300 €", "effects": {"cash": -800.0, "gamble": [0.7, 2600.0, 300.0]}},
			{"label": "Passer son tour", "desc": "Rien ne change", "effects": {}}]},
	{"id": "rappel", "title": "Lot de beurre suspect", "weight": 1, "min_day": 25,
		"text": "Votre fournisseur signale un lot de beurre potentiellement contaminé, déjà utilisé dans vos croissants.",
		"options": [
			{"label": "Rappeler les produits", "desc": "−1 200 €, +1 réputation", "effects": {"cash": -1200.0, "rep": 1.0}},
			{"label": "Ne rien dire", "desc": "40 % de risque de scandale : −12 réputation", "effects": {"risk": [0.4, -12.0]}}]},
	{"id": "apprentis", "title": "Apprentis de l'école hôtelière", "weight": 2, "min_day": 20,
		"text": "L'école hôtelière cherche des maisons d'accueil pour ses apprentis boulangers (40 € par jour et par boutique).",
		"options": [
			{"label": "Accueillir", "desc": "Capacité de production +15 % pendant 90 jours", "effects": {"apprentices": [90]}},
			{"label": "Décliner", "desc": "Rien ne change", "effects": {}}]},
	{"id": "investisseur", "title": "Un investisseur", "weight": 3, "min_day": 15, "needs": "low_cash",
		"text": "Un investisseur local croit en votre affaire : il propose 15 000 € tout de suite contre 15 % de vos bénéfices pendant 120 jours.",
		"options": [
			{"label": "Accepter", "desc": "+15 000 €, puis 15 % des bénéfices quotidiens pendant 120 jours", "effects": {"cash": 15000.0, "royalty": [120, 0.15]}},
			{"label": "Refuser", "desc": "Garder votre indépendance", "effects": {}}]},
	{"id": "cession", "title": "Cession à prix cassé", "weight": 3, "min_day": 30, "needs": "distressed_shop",
		"text": "{rival} traverse une mauvaise passe et vous propose sa boutique du {district} avec 30 % de remise.",
		"options": [
			{"label": "Racheter", "desc": "Prix réduit de 30 %", "effects": {"buy_offer": 0.3}},
			{"label": "Décliner", "desc": "Laisser passer l'occasion", "effects": {}}]},
]

# --- Clients professionnels -------------------------------------------------
const CLIENTS := [
	{"name": "Hôtel Belvédère", "district": "centre", "products": ["croissant", "baguette"]},
	{"name": "Cantine Jules-Ferry", "district": "faubourg", "products": ["baguette"]},
	{"name": "Cabinet Axiome", "district": "affaires", "products": ["croissant"]},
	{"name": "Restaurant La Criée", "district": "port", "products": ["baguette", "tarte"]},
	{"name": "Résidence étudiante", "district": "universite", "products": ["croissant", "baguette"]},
	{"name": "Traiteur des Hauts", "district": "hauts", "products": ["gateau", "tarte"]},
	{"name": "Clinique Saint-Roch", "district": "faubourg", "products": ["baguette", "croissant"]},
	{"name": "Café de la Gare", "district": "centre", "products": ["croissant", "tarte"]},
	{"name": "Siège de NovaBank", "district": "affaires", "products": ["croissant", "gateau"]},
	{"name": "Hôtel des Pins", "district": "port", "products": ["croissant", "baguette"]},
]
# Quantités quotidiennes [min, max] par produit.
const CONTRACT_QTY := {"baguette": [40, 160], "croissant": [30, 120], "tarte": [3, 12], "gateau": [1, 4]}
const MAX_CONTRACTS := 3
const MAX_OFFERS := 3
