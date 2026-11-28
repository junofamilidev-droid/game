extends RefCounted
## Moteur de simulation de Fournil.
## Ne dépend d'aucun nœud d'interface : il peut tourner en headless (voir tests/).

signal message(text: String, kind: String)  # kind : "info", "good", "bad", "event"

# --- Calendrier -------------------------------------------------------------
const WEEKDAYS := ["Lun", "Mar", "Mer", "Jeu", "Ven", "Sam", "Dim"]
const WEEKDAY_FACTOR := [0.85, 0.9, 0.95, 1.0, 1.1, 1.35, 1.2]
const SEASON_LENGTH := 28
const SEASONS := ["Printemps", "Été", "Automne", "Hiver"]
const SEASON_FACTOR := [1.0, 0.9, 1.05, 1.15]

# --- Objectifs --------------------------------------------------------------
const GOAL_CASH := 100000.0
const BANKRUPTCY_DAYS := 5

# --- Équipe -----------------------------------------------------------------
const BAKER_SALARY := 80.0
const BAKER_POINTS := 200.0      # points de travail par boulanger et par jour
const SELLER_SALARY := 60.0
const SELLER_CAPACITY := 200.0   # clients servis par vendeur et par jour
const HIRE_FEE := 250.0

# --- Marché -----------------------------------------------------------------
const BASE_CUSTOMERS := 220.0
const AUTO_BUY_PREMIUM := 1.15   # l'achat automatique coûte 15 % plus cher
const LOAN_CHUNK := 5000.0
const LOAN_MAX := 30000.0
const LOAN_DAILY_RATE := 0.0015

const INGREDIENTS := {
	"farine": {"name": "Farine", "base": 0.8, "vol": 0.04},
	"beurre": {"name": "Beurre", "base": 7.0, "vol": 0.06},
	"sucre": {"name": "Sucre", "base": 1.2, "vol": 0.03},
}
const INGREDIENT_ORDER := ["farine", "beurre", "sucre"]

# labor : points de travail par unité ; rate : achats par client ;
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

const OVEN_LEVELS := [
	{"name": "Four à sole", "mult": 1.0, "cost": 0},
	{"name": "Four ventilé", "mult": 1.5, "cost": 5000},
	{"name": "Four à étages", "mult": 2.2, "cost": 15000},
	{"name": "Ligne de cuisson", "mult": 3.2, "cost": 40000},
]
const SHOP_LEVELS := [
	{"name": "Échoppe", "mult": 1.0, "rent": 90.0, "cost": 0},
	{"name": "Boutique", "mult": 1.8, "rent": 180.0, "cost": 10000},
	{"name": "Boutique + salon de thé", "mult": 2.8, "rent": 320.0, "cost": 30000},
	{"name": "Enseigne de quartier", "mult": 4.2, "rent": 520.0, "cost": 70000},
]

# Effets possibles : demand, capacity, ingredient+price, product{}, competitor, reputation.
const EVENTS := [
	{"id": "fete", "name": "Fête du quartier", "days": 3, "weight": 3, "demand": 1.5,
		"text": "La fête du quartier attire du monde : la demande grimpe !", "kind": "good"},
	{"id": "penurie", "name": "Pénurie de farine", "days": 5, "weight": 2,
		"ingredient": "farine", "price": 1.9,
		"text": "Pénurie de farine : les prix du marché s'envolent.", "kind": "bad"},
	{"id": "beurre", "name": "Flambée du beurre", "days": 6, "weight": 2,
		"ingredient": "beurre", "price": 1.7,
		"text": "Le prix du beurre flambe.", "kind": "bad"},
	{"id": "panne", "name": "Panne du four", "days": 2, "weight": 2, "capacity": 0.5,
		"text": "Le four tombe en panne : capacité de production réduite de moitié.", "kind": "bad"},
	{"id": "canicule", "name": "Canicule", "days": 4, "weight": 2, "demand": 0.9,
		"product": {"gateau": 0.5, "tarte": 0.7},
		"text": "Canicule : personne ne veut de pâtisserie lourde.", "kind": "bad"},
	{"id": "critique", "name": "Visite d'un critique", "days": 1, "weight": 2, "reputation": 6.0,
		"text": "Un critique gastronomique vante votre boutique !", "kind": "good"},
	{"id": "inspection", "name": "Inspection sanitaire", "days": 1, "weight": 1,
		"text": "Inspection sanitaire surprise.", "kind": "event"},
	{"id": "promo", "name": "Promo chez la concurrence", "days": 4, "weight": 2, "competitor": 0.8,
		"text": "La Mie Dorée lance une promotion agressive.", "kind": "bad"},
	{"id": "mariages", "name": "Saison des mariages", "days": 5, "weight": 1,
		"product": {"gateau": 3.0, "tarte": 1.5},
		"text": "Saison des mariages : les commandes de gâteaux explosent.", "kind": "good"},
]
const COMPETITOR_NAME := "La Mie Dorée"

# --- État -------------------------------------------------------------------
var rng := RandomNumberGenerator.new()
var day := 1
var cash := 6000.0
var reputation := 35.0
var bakers := 1
var sellers := 1
var oven_level := 0
var shop_level := 0
var marketing := 0.0
var loan := 0.0
var auto_buy := true
var prices := {}
var plan := {}
var unlocked := {}
var stock := {}
var market := {}
var competitor := {}
var active_events: Array = []
var history_cash: Array = []
var history_profit: Array = []
var last_report := {}
var negative_days := 0
var game_over := false
var victory := false
var pending_purchases := 0.0
var pending_fees := 0.0


func _init(seed_value: int = -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	for id in PRODUCT_ORDER:
		var p: Dictionary = PRODUCTS[id]
		prices[id] = p.base_price
		competitor[id] = p.base_price * 1.05
		unlocked[id] = p.unlock == 0
		plan[id] = 0
	plan["baguette"] = 200
	plan["croissant"] = 150
	for id in INGREDIENT_ORDER:
		market[id] = INGREDIENTS[id].base
		stock[id] = 0.0
	stock["farine"] = 100.0
	stock["beurre"] = 8.0
	history_cash.append(cash)


# --- Lecture de l'état ------------------------------------------------------
func weekday_name(d: int = day) -> String:
	return WEEKDAYS[(d - 1) % 7]


func season_index(d: int = day) -> int:
	return int((d - 1) / SEASON_LENGTH) % 4


func season_name(d: int = day) -> String:
	return SEASONS[season_index(d)]


func capacity() -> float:
	return bakers * BAKER_POINTS * OVEN_LEVELS[oven_level].mult * _modifiers().capacity


func planned_labor() -> float:
	var total := 0.0
	for id in PRODUCT_ORDER:
		if unlocked[id]:
			total += plan[id] * PRODUCTS[id].labor
	return total


func service_capacity() -> float:
	return sellers * SELLER_CAPACITY


func daily_fixed_costs() -> float:
	return bakers * BAKER_SALARY + sellers * SELLER_SALARY + SHOP_LEVELS[shop_level].rent \
		+ marketing + loan * LOAN_DAILY_RATE


func unit_cost(id: String) -> float:
	## Coût en ingrédients au prix du marché du jour.
	var total := 0.0
	var recipe: Dictionary = PRODUCTS[id].recipe
	for ing in recipe:
		total += recipe[ing] * market[ing]
	return total


func marketing_effect() -> float:
	return 0.6 * (1.0 - exp(-marketing / 250.0))


func expected_customers(d: int = day) -> float:
	var m := _modifiers()
	return BASE_CUSTOMERS * SHOP_LEVELS[shop_level].mult * (0.4 + reputation / 80.0) \
		* SEASON_FACTOR[season_index(d)] * WEEKDAY_FACTOR[(d - 1) % 7] \
		* m.demand * (1.0 + marketing_effect())


func expected_demand(id: String) -> float:
	## Demande attendue pour le prochain jour (sans aléa ni limite de service).
	if not unlocked[id]:
		return 0.0
	return _product_demand(id, expected_customers(), _modifiers())


func _product_demand(id: String, customers: float, m: Dictionary) -> float:
	var p: Dictionary = PRODUCTS[id]
	var price: float = prices[id]
	var comp: float = competitor[id] * m.competitor
	var vs_comp := clampf(pow(price / comp, -p.elasticity), 0.05, 2.0)
	var vs_base := pow(price / p.base_price, -0.6)
	return customers * p.rate * vs_comp * vs_base * m.product.get(id, 1.0)


func _modifiers() -> Dictionary:
	var m := {"demand": 1.0, "capacity": 1.0, "competitor": 1.0, "product": {}, "ingredient": {}}
	for ev in active_events:
		var def: Dictionary = ev.def
		m.demand *= def.get("demand", 1.0)
		m.capacity *= def.get("capacity", 1.0)
		m.competitor *= def.get("competitor", 1.0)
		if def.has("ingredient"):
			m.ingredient[def.ingredient] = m.ingredient.get(def.ingredient, 1.0) * def.price
		for pid in def.get("product", {}):
			m.product[pid] = m.product.get(pid, 1.0) * def.product[pid]
	return m


# --- Actions du joueur ------------------------------------------------------
func set_price(id: String, value: float) -> void:
	prices[id] = maxf(0.05, value)


func set_plan(id: String, value: int) -> void:
	plan[id] = maxi(0, value)


func buy_ingredient(id: String, kg: float) -> bool:
	var cost: float = kg * market[id]
	if cost > cash:
		_say("Pas assez de trésorerie pour acheter %d kg de %s." % [int(kg), INGREDIENTS[id].name.to_lower()], "bad")
		return false
	cash -= cost
	pending_purchases += cost
	stock[id] += kg
	return true


func hire(role: String) -> bool:
	if cash < HIRE_FEE:
		_say("Recruter coûte %d €." % HIRE_FEE, "bad")
		return false
	cash -= HIRE_FEE
	pending_fees += HIRE_FEE
	if role == "baker":
		bakers += 1
	else:
		sellers += 1
	return true


func fire(role: String) -> bool:
	if role == "baker" and bakers > 1:
		bakers -= 1
		return true
	if role == "seller" and sellers > 1:
		sellers -= 1
		return true
	_say("Il faut garder au moins une personne à ce poste.", "bad")
	return false


func upgrade_oven() -> bool:
	if oven_level + 1 >= OVEN_LEVELS.size():
		return false
	var next: Dictionary = OVEN_LEVELS[oven_level + 1]
	if not _spend(next.cost, "pending_fees"):
		return false
	oven_level += 1
	_say("Nouveau four installé : %s." % next.name, "good")
	return true


func upgrade_shop() -> bool:
	if shop_level + 1 >= SHOP_LEVELS.size():
		return false
	var next: Dictionary = SHOP_LEVELS[shop_level + 1]
	if not _spend(next.cost, "pending_fees"):
		return false
	shop_level += 1
	_say("Agrandissement terminé : %s." % next.name, "good")
	return true


func unlock_product(id: String) -> bool:
	if unlocked[id]:
		return false
	if not _spend(PRODUCTS[id].unlock, "pending_fees"):
		return false
	unlocked[id] = true
	plan[id] = 5
	_say("Nouvelle recette au menu : %s." % PRODUCTS[id].name, "good")
	return true


func set_marketing(value: float) -> void:
	marketing = clampf(value, 0.0, 1000.0)


func borrow() -> bool:
	if loan + LOAN_CHUNK > LOAN_MAX:
		_say("La banque refuse : plafond d'emprunt atteint.", "bad")
		return false
	loan += LOAN_CHUNK
	cash += LOAN_CHUNK
	_say("Emprunt de %d € accordé." % LOAN_CHUNK, "info")
	return true


func repay() -> bool:
	var amount := minf(LOAN_CHUNK, loan)
	if amount <= 0.0 or cash < amount:
		return false
	loan -= amount
	cash -= amount
	_say("Remboursement de %d €." % amount, "info")
	return true


func _spend(amount: float, bucket: String) -> bool:
	if cash < amount:
		_say("Trésorerie insuffisante (%s requis)." % format_money(amount), "bad")
		return false
	cash -= amount
	set(bucket, get(bucket) + amount)
	return true


# --- Boucle journalière -----------------------------------------------------
func advance_day() -> Dictionary:
	if game_over:
		return last_report

	_tick_events()
	_maybe_start_event()
	var m := _modifiers()
	_update_market(m)
	if (day - 1) % 7 == 0:
		_update_competitor()

	# 1. Production, bornée par la capacité puis par les ingrédients.
	var cap := capacity()
	var labor := planned_labor()
	var labor_scale := 1.0 if labor <= cap or labor == 0.0 else cap / labor
	var produced := {}
	var needed := {}
	for ing in INGREDIENT_ORDER:
		needed[ing] = 0.0
	for id in PRODUCT_ORDER:
		produced[id] = int(floor(plan[id] * labor_scale)) if unlocked[id] else 0
		for ing in PRODUCTS[id].recipe:
			needed[ing] += produced[id] * PRODUCTS[id].recipe[ing]

	var auto_cost := 0.0
	if auto_buy:
		for ing in INGREDIENT_ORDER:
			var missing: float = needed[ing] - stock[ing]
			if missing > 0.0:
				var kg := ceilf(missing)
				auto_cost += kg * market[ing] * AUTO_BUY_PREMIUM
				stock[ing] += kg
	cash -= auto_cost

	var ing_scale := 1.0
	for ing in INGREDIENT_ORDER:
		if needed[ing] > 0.0:
			ing_scale = minf(ing_scale, stock[ing] / needed[ing])
	if ing_scale < 1.0:
		_say("Ingrédients insuffisants : production réduite à %d %%." % int(ing_scale * 100), "bad")
		for id in PRODUCT_ORDER:
			produced[id] = int(floor(produced[id] * ing_scale))
	for id in PRODUCT_ORDER:
		for ing in PRODUCTS[id].recipe:
			stock[ing] = maxf(0.0, stock[ing] - produced[id] * PRODUCTS[id].recipe[ing])

	# 2. Demande et ventes.
	var customers := expected_customers() * rng.randf_range(0.9, 1.1)
	var service_cap := service_capacity()
	var service_scale := 1.0 if customers <= service_cap else service_cap / customers
	var demand := {}
	var sold := {}
	var revenue := 0.0
	var total_demand := 0.0
	var total_sold := 0.0
	var price_ratio_weighted := 0.0
	for id in PRODUCT_ORDER:
		if not unlocked[id]:
			demand[id] = 0
			sold[id] = 0
			continue
		var d := _product_demand(id, customers, m) * rng.randf_range(0.92, 1.08)
		demand[id] = int(round(d))
		var reachable := int(round(d * service_scale))
		sold[id] = mini(reachable, produced[id])
		revenue += sold[id] * prices[id]
		total_demand += demand[id] * PRODUCTS[id].base_price
		total_sold += sold[id] * PRODUCTS[id].base_price
		price_ratio_weighted += (prices[id] / competitor[id]) * demand[id] * PRODUCTS[id].base_price

	# 3. Comptes.
	var salaries := bakers * BAKER_SALARY + sellers * SELLER_SALARY
	var rent: float = SHOP_LEVELS[shop_level].rent
	var interest := loan * LOAN_DAILY_RATE
	var expenses := salaries + rent + marketing + interest + auto_cost + pending_purchases + pending_fees
	cash += revenue - salaries - rent - marketing - interest
	var profit := revenue - expenses

	# 4. Réputation : servir tout le monde à un prix juste.
	var unmet := 0.0 if total_demand <= 0.0 else 1.0 - total_sold / total_demand
	var fairness := 1.0 if total_demand <= 0.0 else price_ratio_weighted / total_demand
	var rep_delta := 0.4 - 2.5 * unmet - 1.5 * maxf(0.0, fairness - 1.15)
	for ev in active_events:
		if ev.days_left == ev.def.days:
			rep_delta += ev.def.get("reputation", 0.0)
	reputation = clampf(reputation + rep_delta, 0.0, 100.0)

	last_report = {
		"day": day, "customers": int(customers), "produced": produced, "demand": demand,
		"sold": sold, "revenue": revenue, "salaries": salaries, "rent": rent,
		"marketing": marketing, "interest": interest, "ingredients": auto_cost + pending_purchases,
		"fees": pending_fees, "profit": profit, "rep_delta": rep_delta,
		"service_lost": maxi(0, int(customers - service_cap)),
	}
	pending_purchases = 0.0
	pending_fees = 0.0

	history_cash.append(cash)
	history_profit.append(profit)
	if history_cash.size() > 365:
		history_cash.pop_front()
		history_profit.pop_front()

	_check_end()
	day += 1
	return last_report


func _tick_events() -> void:
	var still: Array = []
	for ev in active_events:
		ev.days_left -= 1
		if ev.days_left > 0:
			still.append(ev)
		else:
			_say("Fin de l'événement : %s." % ev.def.name, "info")
	active_events = still


func _maybe_start_event() -> void:
	if day < 5 or active_events.size() >= 2 or rng.randf() > 0.12:
		return
	var total := 0
	for def in EVENTS:
		total += def.weight
	var pick := rng.randi_range(1, total)
	for def in EVENTS:
		pick -= def.weight
		if pick <= 0:
			for ev in active_events:
				if ev.def.id == def.id:
					return
			start_event(def.id)
			return


func start_event(id: String) -> void:
	for def in EVENTS:
		if def.id != id:
			continue
		active_events.append({"def": def, "days_left": def.days})
		_say(def.text, def.kind)
		if id == "inspection":
			if rng.randf() < 0.5 + reputation / 200.0:
				reputation = minf(100.0, reputation + 3.0)
				_say("Inspection réussie : clients rassurés (+3 réputation).", "good")
			else:
				cash -= 400.0
				pending_fees += 400.0
				reputation = maxf(0.0, reputation - 5.0)
				_say("Inspection ratée : amende de 400 € et -5 réputation.", "bad")
		return


func _update_market(m: Dictionary) -> void:
	for ing in INGREDIENT_ORDER:
		var def: Dictionary = INGREDIENTS[ing]
		var target: float = def.base * m.ingredient.get(ing, 1.0)
		var p: float = market[ing]
		p += (target - p) * 0.15 + def.base * def.vol * rng.randfn(0.0, 1.0)
		market[ing] = clampf(p, def.base * 0.5, def.base * 3.0)


func _update_competitor() -> void:
	var war := false
	for id in PRODUCT_ORDER:
		var base: float = PRODUCTS[id].base_price
		var c: float = competitor[id]
		if unlocked[id] and prices[id] < c * 0.95:
			c = maxf(base * 0.75, lerpf(c, prices[id] * 0.98, 0.5))
			war = true
		else:
			c = lerpf(c, base * 1.05, 0.3)
		competitor[id] = c
	if war:
		_say("%s baisse ses prix pour vous suivre." % COMPETITOR_NAME, "event")


func _check_end() -> void:
	if cash < 0.0:
		negative_days += 1
		if negative_days >= BANKRUPTCY_DAYS:
			game_over = true
			_say("Faillite : %d jours consécutifs dans le rouge." % BANKRUPTCY_DAYS, "bad")
		else:
			_say("Trésorerie négative ! Faillite dans %d jour(s)." % (BANKRUPTCY_DAYS - negative_days), "bad")
	else:
		negative_days = 0
	if not victory and cash >= GOAL_CASH:
		victory = true
		_say("Objectif atteint : %s en caisse ! Vous pouvez continuer." % format_money(GOAL_CASH), "good")


func _say(text: String, kind: String) -> void:
	message.emit(text, kind)


# --- Sauvegarde -------------------------------------------------------------
const SAVE_FIELDS := ["day", "cash", "reputation", "bakers", "sellers", "oven_level", "shop_level",
	"marketing", "loan", "auto_buy", "prices", "plan", "unlocked", "stock", "market", "competitor",
	"history_cash", "history_profit", "negative_days", "game_over", "victory"]


func to_dict() -> Dictionary:
	var d := {}
	for f in SAVE_FIELDS:
		d[f] = get(f)
	var evs: Array = []
	for ev in active_events:
		evs.append({"id": ev.def.id, "days_left": ev.days_left})
	d["events"] = evs
	return d


func from_dict(d: Dictionary) -> void:
	for f in SAVE_FIELDS:
		if d.has(f):
			var v = d[f]
			if typeof(get(f)) == TYPE_INT:
				v = int(v)
			set(f, v)
	active_events = []
	for e in d.get("events", []):
		for def in EVENTS:
			if def.id == e.id:
				active_events.append({"def": def, "days_left": int(e.days_left)})
	for id in PRODUCT_ORDER:
		plan[id] = int(plan.get(id, 0))


static func format_money(v: float) -> String:
	var negative := v < 0.0
	var s := str(int(round(absf(v))))
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if negative else "") + s + out + " €"
