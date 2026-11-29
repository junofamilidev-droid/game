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
	{"title": "Premiers pas", "tab": "shops", "cond": "plan_ok",
		"desc": "Produisez au moins 90 % de la demande prévue pour chaque produit de votre vitrine.",
		"hint": "Onglet Boutiques : comparez la colonne « Demande » et ajustez « À produire ».", "reward": 500.0},
	{"title": "Connaître ses clients", "tab": "company", "cond": "recipes:5",
		"desc": "Mettez au point une nouvelle recette adaptée à la clientèle de votre quartier.",
		"hint": "La répartition des clients (onglet Boutiques) indique ce qui plaira. Les recettes se mettent au point dans l'onglet Entreprise.", "reward": 1000.0},
	{"title": "Bien servir", "tab": "shops", "cond": "rep:55",
		"desc": "Atteignez 55 de réputation en évitant les ruptures et les prix abusifs.",
		"hint": "Produisez un peu plus que la demande et restez près du prix de référence.", "reward": 1000.0},
	{"title": "Un talent en cuisine", "tab": "staff", "cond": "chefs:1",
		"desc": "Recrutez un chef boulanger : il améliore la qualité de toute sa boutique.",
		"hint": "Onglet Équipes : les candidats changent chaque semaine.", "reward": 1500.0},
	{"title": "Deuxième adresse", "tab": "market", "cond": "shops:2",
		"desc": "Ouvrez ou rachetez une deuxième boutique.",
		"hint": "Onglet Marché : comparez le potentiel des emplacements libres.", "reward": 2500.0},
	{"title": "Connaître l'ennemi", "tab": "rivals", "cond": "study",
		"desc": "Commandez une étude de marché pour percer les intentions de vos rivaux.",
		"hint": "Onglet Rivaux → « Étude de marché ».", "reward": 1500.0},
	{"title": "Premier contrat", "tab": "contracts", "cond": "contracts:1",
		"desc": "Honorez un contrat professionnel jusqu'au bout.",
		"hint": "Onglet Contrats : acceptez une offre que vos boulangers peuvent absorber.", "reward": 2000.0},
	{"title": "Chaîne locale", "tab": "market", "cond": "tier:1",
		"desc": "Possédez trois boutiques : vous devenez une chaîne locale.",
		"hint": "Variez les positionnements selon les quartiers.", "reward": 4000.0},
	{"title": "Fidéliser", "tab": "company", "cond": "loyalty_card",
		"desc": "Lancez la carte de fidélité de l'enseigne.", "hint": "Onglet Entreprise.", "reward": 2000.0},
	{"title": "Laboratoire central", "tab": "expansion", "cond": "labs:1",
		"desc": "Construisez un laboratoire central dans une ville où vous avez 3 boutiques.",
		"hint": "Onglet Achats : il rend vos boulangers bien plus productifs.", "reward": 8000.0},
	{"title": "Au-delà des murs", "tab": "expansion", "cond": "cities:2",
		"desc": "Implantez-vous dans une deuxième ville.", "hint": "Onglet Expansion.", "reward": 6000.0},
	{"title": "Premier franchisé", "tab": "market", "cond": "franchises:1",
		"desc": "Ouvrez une boutique en franchise.", "hint": "Le franchisé paie l'ouverture et vous verse une redevance.",
		"reward": 5000.0},
	{"title": "Enseigne nationale", "tab": "expansion", "cond": "tier:3",
		"desc": "Soyez présent dans 4 villes avec 12 points de vente.", "hint": "La franchise accélère le maillage.",
		"reward": 20000.0},
	{"title": "Passer la frontière", "tab": "expansion", "cond": "countries:2",
		"desc": "Ouvrez votre première boutique à l'étranger.", "hint": "Chaque pays a ses propres enseignes.",
		"reward": 20000.0},
	{"title": "Multinationale", "tab": "expansion", "cond": "tier:4",
		"desc": "Devenez une multinationale (2 pays, 28 points de vente).", "hint": "", "reward": 40000.0},
	{"title": "Empire mondial", "tab": "expansion", "cond": "tier:5",
		"desc": "4 pays et 45 points de vente : la victoire « Empire ».", "hint": "", "reward": 0.0},
]

# --- Succès (conservés d'une partie à l'autre) ------------------------------
const ACHIEVEMENTS := [
	{"id": "contract1", "name": "Livreur officiel", "desc": "Honorer un premier contrat professionnel.", "cond": "contracts:1"},
	{"id": "contract10", "name": "Partenaire des pros", "desc": "Honorer 10 contrats.", "cond": "contracts:10"},
	{"id": "local", "name": "Chaîne locale", "desc": "Atteindre le statut de chaîne locale.", "cond": "tier:1"},
	{"id": "national", "name": "Enseigne nationale", "desc": "Atteindre le statut d'enseigne nationale.", "cond": "tier:3"},
	{"id": "multinational", "name": "Multinationale", "desc": "Atteindre le statut de multinationale.", "cond": "tier:4"},
	{"id": "rep100", "name": "Adorée du public", "desc": "Atteindre 100 de réputation.", "cond": "rep:100"},
	{"id": "opa", "name": "OPA", "desc": "Racheter une enseigne entière.", "cond": "firms_bought:1"},
	{"id": "pricewar", "name": "Guerre des prix", "desc": "Voir un concurrent faire faillite.", "cond": "rivals_bankrupt:1"},
	{"id": "whistle", "name": "Lanceur d'alerte", "desc": "Dénoncer une entente sur les prix.", "cond": "cartel_reported:1"},
	{"id": "excellence", "name": "Excellence", "desc": "Atteindre le niveau de savoir-faire maximal.", "cond": "training:4"},
	{"id": "dream_team", "name": "Brigade d'élite", "desc": "Employer 3 chefs boulangers.", "cond": "chefs:3"},
	{"id": "loyal", "name": "Clientèle fidèle", "desc": "Une boutique à 50 % de fidélité.", "cond": "loyalty:0.5"},
	{"id": "fortune", "name": "Fortune", "desc": "Remporter la victoire « Fortune ».", "cond": "victory:fortune"},
	{"id": "domination", "name": "Domination", "desc": "Remporter la victoire « Domination ».", "cond": "victory:domination"},
	{"id": "monopole", "name": "Monopole", "desc": "Remporter la victoire « Monopole ».", "cond": "victory:monopole"},
	{"id": "empire", "name": "Empire", "desc": "Remporter la victoire « Empire ».", "cond": "victory:empire"},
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
# Modèles de clients, déclinés dans chaque ville selon le type de quartier.
const CLIENTS := [
	{"name": "Hôtel Belvédère", "archetypes": ["centre", "touristique", "chic"], "products": ["croissant", "pain_choc", "baguette"]},
	{"name": "Cantine scolaire", "archetypes": ["residentiel", "populaire"], "products": ["baguette", "campagne"]},
	{"name": "Cabinet Axiome", "archetypes": ["affaires"], "products": ["croissant", "sandwich"]},
	{"name": "Restaurant La Criée", "archetypes": ["touristique", "centre"], "products": ["campagne", "levain", "tarte"]},
	{"name": "Résidence étudiante", "archetypes": ["universitaire"], "products": ["croissant", "baguette", "sandwich"]},
	{"name": "Traiteur Prestige", "archetypes": ["chic", "centre"], "products": ["gateau", "macarons", "tarte"]},
	{"name": "Clinique Saint-Roch", "archetypes": ["residentiel", "centre"], "products": ["baguette", "campagne"]},
	{"name": "Café de la Gare", "archetypes": ["gare"], "products": ["croissant", "sandwich", "quiche"]},
	{"name": "Siège de NovaBank", "archetypes": ["affaires"], "products": ["croissant", "sandwich", "macarons"]},
	{"name": "Hôtel des Pins", "archetypes": ["touristique", "gare"], "products": ["croissant", "pain_choc", "brioche"]},
	{"name": "Maison de retraite Les Tilleuls", "archetypes": ["residentiel", "populaire"], "products": ["baguette", "brioche"]},
	{"name": "Salle de concert Le Phare", "archetypes": ["centre", "universitaire"], "products": ["sandwich", "quiche"]},
]
# Quantités quotidiennes [min, max] par produit.
const CONTRACT_QTY := {"baguette": [40, 160], "campagne": [10, 50], "levain": [8, 30], "croissant": [30, 120],
	"pain_choc": [30, 100], "brioche": [4, 15], "tarte": [3, 12], "gateau": [1, 4], "macarons": [5, 20],
	"sandwich": [20, 80], "quiche": [10, 40]}
const MAX_CONTRACTS := 3
const MAX_OFFERS := 3
