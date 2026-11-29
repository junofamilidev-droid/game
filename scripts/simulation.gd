extends RefCounted
## Moteur de simulation de Fournil : une ville, des quartiers, des enseignes concurrentes.
## Ne dépend d'aucun nœud d'interface : il tourne aussi en headless (voir tests/).

signal message(text: String, kind: String)  # kind : "info", "good", "bad", "event"
signal notified(title: String, text: String, kind: String)  # notifications importantes (toasts)

const D := preload("res://scripts/data.gd")
const C := preload("res://scripts/content.gd")
const AI := preload("res://scripts/ai.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Decisions := preload("res://scripts/decisions.gd")
const Progress := preload("res://scripts/progress.gd")

const PLAYER := 0
const FIRM_COLORS := ["e0a458", "7fb2e5", "c98bdb", "6cc08b", "e5d37f", "e58f7f", "8fd3d0", "b0a4e8"]

# --- État -------------------------------------------------------------------
var rng := RandomNumberGenerator.new()
var day := 1
var firms: Array = []          # {id, name, personality, cash, reputation, alive, color, profit_hist}
var shops: Array = []          # voir _make_shop()
var next_shop_id := 1
var market := {}               # prix du marché des ingrédients (€/kg)
var stock := {}                # entrepôt central du joueur (kg)
var auto_buy := true
var premium := false
var training := 0
var marketing := 0.0
var loan := 0.0
var unlocked := {}
var active_events: Array = []  # {def, days_left, district}
var study_until := 0
var share_days := 0
var victories := {"fortune": false, "domination": false, "monopole": false}
var negative_days := 0
var game_over := false
var history_cash: Array = []
var history_profit: Array = []
var history_share: Array = []
var last_report := {}
var district_stats := {}       # district -> {value, by_firm: {firm_id: value}}
var city_share := 0.0
var entrant_watch := {}
var used_entrant_names: Array = []
var pending_purchases := 0.0
var pending_fees := 0.0
# Partie
var company_name := "Votre fournil"
var difficulty := "normal"
var diff: Dictionary = {}
var mission_index := 0
var stats := {}
# Contrats
var contracts: Array = []
var contract_offers: Array = []
var next_contract_id := 1
# Décisions et leurs effets durables
var pending_decision := {}
var next_decision_day := 12
var last_decision := ""
var salary_mult := 1.0
var flour_fixed := {}
var strike_until := 0
var apprentices_until := 0
var boost := {}
var royalty := {}
var cartel := {}


func _init(seed_value: int = -1, difficulty_id: String = "normal", name: String = "") -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	difficulty = difficulty_id if C.DIFFICULTIES.has(difficulty_id) else "normal"
	diff = C.DIFFICULTIES[difficulty]
	if name.strip_edges() != "":
		company_name = name.strip_edges()
	for ing in D.INGREDIENT_ORDER:
		market[ing] = D.INGREDIENTS[ing].base
		stock[ing] = 0.0
	firms.append({"id": PLAYER, "name": company_name, "personality": "", "cash": diff.start_cash,
		"reputation": diff.start_rep, "alive": true, "color": FIRM_COLORS[0], "profit_hist": []})
	for c in D.START_COMPETITORS:
		var f := _add_firm(c.name, c.personality, c.cash, c.reputation)
		for dist in c.shops:
			_open_shop_for(f.id, dist, false)
	for id in D.PRODUCT_ORDER:
		unlocked[id] = D.PRODUCTS[id].unlock == 0
	stock["farine"] = 100.0
	stock["beurre"] = 8.0
	for dist in D.DISTRICT_ORDER:
		entrant_watch[dist] = 0
	var s := _open_shop_for(PLAYER, "faubourg", false)
	for sh in shops:
		if sh.firm != PLAYER:
			AI.plan_production(self, sh)
			AI.staff(self, sh)
	for pid in D.PRODUCT_ORDER:
		s.plan[pid] = int(round(forecast(s, pid)))
	_compute_shares_estimate()
	history_cash.append(cash())
	history_share.append(city_share)
	Contracts.refresh_offers(self)


# ============================================================================
# Accès
# ============================================================================
func cash() -> float:
	return firms[PLAYER].cash


func firm(id: int) -> Dictionary:
	return firms[id]


func player_shops() -> Array:
	return shops_of(PLAYER)


func shops_of(firm_id: int) -> Array:
	return shops.filter(func(s): return s.firm == firm_id)


func shops_in(district: String) -> Array:
	return shops.filter(func(s): return s.district == district)


func shop_by_id(id: int) -> Dictionary:
	for s in shops:
		if s.id == id:
			return s
	return {}


func player_shop_in(district: String) -> Dictionary:
	for s in shops:
		if s.firm == PLAYER and s.district == district:
			return s
	return {}


func rivals() -> Array:
	return firms.filter(func(f): return f.alive and f.id != PLAYER)


func study_active() -> bool:
	return day <= study_until


func weekday_name(d: int = day) -> String:
	return D.WEEKDAYS[(d - 1) % 7]


func season_index(d: int = day) -> int:
	@warning_ignore("integer_division")
	return ((d - 1) / D.SEASON_LENGTH) % 4


func season_name(d: int = day) -> String:
	return D.SEASONS[season_index(d)]


func quality(firm_id: int) -> float:
	if firm_id == PLAYER:
		return 1.0 + D.TRAINING_LEVELS[training].quality + (D.PREMIUM_QUALITY if premium else 0.0)
	return D.PERSONALITIES[firms[firm_id].personality].quality


func marketing_mult(firm_id: int) -> float:
	if firm_id != PLAYER:
		return 1.0
	var n := maxi(1, player_shops().size())
	var m := 1.0 + 0.5 * (1.0 - exp(-marketing / (200.0 * sqrt(n))))
	if not boost.is_empty() and day <= boost.until:
		m *= boost.mult
	return m


func ref_price(pid: String, district: String) -> float:
	return D.PRODUCTS[pid].base_price * pow(D.DISTRICTS[district].wealth, 0.6)


func sells(shop: Dictionary, pid: String) -> bool:
	if shop.firm == PLAYER:
		return unlocked[pid]
	return pid in D.PERSONALITIES[firms[shop.firm].personality].products


func capacity(shop: Dictionary) -> float:
	var m := _modifiers(shop.district)
	var cap: float = shop.bakers * D.BAKER_POINTS * D.OVEN_LEVELS[shop.oven].mult
	if shop.firm == PLAYER:
		cap *= m.capacity.get(shop.id, 1.0)
		if day <= strike_until:
			cap *= 0.5
		if day <= apprentices_until:
			cap *= 1.15
	return cap


func planned_labor(shop: Dictionary) -> float:
	var total := 0.0
	for pid in D.PRODUCT_ORDER:
		if sells(shop, pid):
			total += shop.plan[pid] * D.PRODUCTS[pid].labor
	return total


func service_capacity(shop: Dictionary) -> float:
	return shop.sellers * D.SELLER_CAPACITY


func shop_rent(shop: Dictionary) -> float:
	return D.SHOP_LEVELS[shop.level].rent * D.DISTRICTS[shop.district].rent


func shop_fixed_costs(shop: Dictionary) -> float:
	var staff: float = shop.bakers * D.BAKER_SALARY + shop.sellers * D.SELLER_SALARY \
		+ (D.MANAGER_SALARY if shop.manager else 0.0)
	if shop.firm == PLAYER:
		staff *= salary_mult
		if day <= apprentices_until:
			staff += 40.0
	return staff + shop_rent(shop)


func open_cost(district: String) -> float:
	return D.OPEN_COST * D.DISTRICTS[district].rent


func player_price(ing: String) -> float:
	## Prix d'achat du joueur (tient compte d'un contrat fournisseur).
	if ing == "farine" and not flour_fixed.is_empty() and day <= flour_fixed.until:
		return flour_fixed.price
	return market[ing]


func ingredient_cost(pid: String, firm_id: int) -> float:
	var total := 0.0
	var recipe: Dictionary = D.PRODUCTS[pid].recipe
	for ing in recipe:
		total += recipe[ing] * (player_price(ing) if firm_id == PLAYER else market[ing])
	if firm_id == PLAYER and premium:
		total *= D.PREMIUM_COST
	return total


func unit_margin(shop: Dictionary, pid: String) -> float:
	var labor: float = D.PRODUCTS[pid].labor * D.BAKER_SALARY / D.BAKER_POINTS
	return shop.prices[pid] - ingredient_cost(pid, shop.firm) - labor


func loan_limit() -> float:
	return D.LOAN_PER_SHOP * maxi(1, player_shops().size())


func daily_fixed_costs() -> float:
	var total := marketing + loan * D.LOAN_DAILY_RATE + _hq_cost(PLAYER)
	for s in player_shops():
		total += shop_fixed_costs(s)
	return total


func _hq_cost(firm_id: int) -> float:
	return maxi(0, shops_of(firm_id).size() - 1) * D.HQ_COST_PER_SHOP


# --- Valeur & rachats -------------------------------------------------------
func shop_value(shop: Dictionary) -> float:
	var v := open_cost(shop.district) * 0.7
	for i in range(1, shop.level + 1):
		v += D.SHOP_LEVELS[i].cost * 0.6
	for i in range(1, shop.oven + 1):
		v += D.OVEN_LEVELS[i].cost * 0.5
	return v + 25.0 * maxf(0.0, _avg(shop.profit_hist))


func company_value(firm_id: int = PLAYER) -> float:
	var v: float = firms[firm_id].cash
	for s in shops_of(firm_id):
		v += shop_value(s)
	if firm_id == PLAYER:
		v -= loan
		for i in range(1, training + 1):
			v += D.TRAINING_LEVELS[i].cost * 0.3
	return v


func distressed(firm_id: int) -> bool:
	return firms[firm_id].cash < 5000.0 or _avg(firms[firm_id].profit_hist) < 0.0


func shop_price(shop: Dictionary) -> float:
	return shop_value(shop) * (0.8 if distressed(shop.firm) else 1.3)


func firm_price(firm_id: int) -> float:
	return maxf(5000.0, company_value(firm_id)) * (0.75 if distressed(firm_id) else 1.4)


# ============================================================================
# Demande
# ============================================================================
func district_demand(district: String, pid: String, d: int = day) -> float:
	## Demande totale potentielle du quartier pour un produit (avant partage).
	var dist: Dictionary = D.DISTRICTS[district]
	var m := _modifiers(district)
	var f: float = D.SEASON_FACTOR[season_index(d)] * D.WEEKDAY_FACTOR[(d - 1) % 7]
	if (d - 1) % 7 >= 5:
		f *= dist.weekend
	if season_index(d) == 1:
		f *= dist.summer
	return dist.pop * D.PRODUCTS[pid].rate * dist.prefs.get(pid, 1.0) * f * m.demand \
		* m.product.get(pid, 1.0)


func attractiveness(shop: Dictionary, pid: String) -> float:
	var dist: Dictionary = D.DISTRICTS[shop.district]
	var f: Dictionary = firms[shop.firm]
	var price: float = shop.prices[pid] * _modifiers(shop.district).promo.get(shop.firm, 1.0)
	var ratio := price / ref_price(pid, shop.district)
	var e: float = D.PRODUCTS[pid].elasticity * dist.sens
	var price_term := clampf(pow(ratio, -e), 0.02, 3.0)
	return pow(quality(shop.firm), 1.5) * (0.5 + f.reputation / 100.0) \
		* D.SHOP_LEVELS[shop.level].attract * marketing_mult(shop.firm) * price_term


func share_of(shop: Dictionary, pid: String, selling: Dictionary = {}) -> float:
	## Part de la demande du quartier captée par la boutique pour ce produit.
	## `selling` : shop_id -> bool pour savoir qui vend effectivement (par défaut : la gamme).
	var mine := attractiveness(shop, pid)
	var total := D.OUTSIDE_OPTION
	for s in shops_in(shop.district):
		var active: bool = selling.get(s.id, sells(s, pid)) if s.id != shop.id else true
		if active:
			total += attractiveness(s, pid) if s.id != shop.id else mine
	return mine / total


func forecast(shop: Dictionary, pid: String) -> float:
	## Demande attendue demain pour cette boutique (sans aléa ni limite de service).
	if not sells(shop, pid):
		return 0.0
	return district_demand(shop.district, pid, day) * share_of(shop, pid)


func _modifiers(district: String) -> Dictionary:
	var m := {"demand": 1.0, "capacity": {}, "product": {}, "ingredient": {}, "promo": {}}
	for ev in active_events:
		var def: Dictionary = ev.def
		if def.scope == "district" and ev.district != district:
			continue
		m.demand *= def.get("demand", 1.0)
		if def.has("capacity"):
			m.capacity[ev.shop] = m.capacity.get(ev.shop, 1.0) * def.capacity
		if def.has("ingredient"):
			m.ingredient[def.ingredient] = m.ingredient.get(def.ingredient, 1.0) * def.price
		for pid in def.get("product", {}):
			m.product[pid] = m.product.get(pid, 1.0) * def.product[pid]
		if def.id == "promo":
			m.promo[ev.firm] = 0.8
	return m


# ============================================================================
# Actions du joueur
# ============================================================================
func set_price(shop: Dictionary, pid: String, value: float) -> void:
	shop.prices[pid] = maxf(0.05, value)


func apply_prices_everywhere(from: Dictionary) -> void:
	for s in player_shops():
		for pid in D.PRODUCT_ORDER:
			s.prices[pid] = from.prices[pid]
	_say("Grille de prix appliquée à toutes vos boutiques.", "info")


func set_plan(shop: Dictionary, pid: String, value: int) -> void:
	shop.plan[pid] = maxi(0, value)


func set_manager(shop: Dictionary, on: bool) -> void:
	shop.manager = on


func hire(shop: Dictionary, role: String) -> bool:
	if not _spend(D.HIRE_FEE):
		return false
	if role == "baker":
		shop.bakers += 1
	else:
		shop.sellers += 1
	return true


func fire(shop: Dictionary, role: String) -> bool:
	var key := "bakers" if role == "baker" else "sellers"
	if shop[key] <= 1:
		_say("Il faut garder au moins une personne à ce poste.", "bad")
		return false
	shop[key] -= 1
	return true


func upgrade_shop(shop: Dictionary) -> bool:
	if shop.level + 1 >= D.SHOP_LEVELS.size():
		return false
	var next: Dictionary = D.SHOP_LEVELS[shop.level + 1]
	if not _spend(next.cost):
		return false
	shop.level += 1
	_say("%s agrandie : %s." % [shop_label(shop), next.name], "good")
	return true


func upgrade_oven(shop: Dictionary) -> bool:
	if shop.oven + 1 >= D.OVEN_LEVELS.size():
		return false
	var next: Dictionary = D.OVEN_LEVELS[shop.oven + 1]
	if not _spend(next.cost):
		return false
	shop.oven += 1
	_say("%s : nouveau %s." % [shop_label(shop), next.name.to_lower()], "good")
	return true


func open_shop(district: String) -> Dictionary:
	if not player_shop_in(district).is_empty():
		_say("Vous avez déjà une boutique dans ce quartier.", "bad")
		return {}
	if not _spend(open_cost(district)):
		return {}
	var s := _open_shop_for(PLAYER, district, true)
	var ref: Dictionary = player_shops()[0]
	for pid in D.PRODUCT_ORDER:
		s.prices[pid] = ref.prices[pid] if ref.id != s.id else s.prices[pid]
		s.plan[pid] = int(round(forecast(s, pid)))
	_say("Nouvelle boutique ouverte au %s !" % D.DISTRICTS[district].name, "good")
	_stat("shops_opened")
	return s


func close_shop(shop: Dictionary) -> bool:
	if player_shops().size() <= 1:
		_say("Impossible de fermer votre dernière boutique.", "bad")
		return false
	var refund := shop_value(shop) * 0.4
	firms[PLAYER].cash += refund
	shops.erase(shop)
	_say("Boutique du %s cédée pour %s." % [D.DISTRICTS[shop.district].name, format_money(refund)], "info")
	return true


func unlock_product(pid: String) -> bool:
	if unlocked[pid] or not _spend(D.PRODUCTS[pid].unlock):
		return false
	unlocked[pid] = true
	for s in player_shops():
		s.plan[pid] = int(round(forecast(s, pid)))
	_say("Nouvelle recette dans toutes vos boutiques : %s." % D.PRODUCTS[pid].name, "good")
	return true


func upgrade_training() -> bool:
	if training + 1 >= D.TRAINING_LEVELS.size():
		return false
	var next: Dictionary = D.TRAINING_LEVELS[training + 1]
	if not _spend(next.cost):
		return false
	training += 1
	_say("Qualité améliorée : %s." % next.name, "good")
	return true


func set_marketing(value: float) -> void:
	marketing = clampf(value, 0.0, 2000.0)


func buy_ingredient(ing: String, kg: float) -> bool:
	var cost: float = kg * player_price(ing) * (D.PREMIUM_COST if premium else 1.0)
	if cost > cash():
		_say("Trésorerie insuffisante pour cet achat.", "bad")
		return false
	firms[PLAYER].cash -= cost
	pending_purchases += cost
	stock[ing] += kg
	return true


func borrow() -> bool:
	if loan + D.LOAN_CHUNK > loan_limit():
		_say("La banque refuse : plafond atteint (%s pour %d boutique(s))." \
			% [format_money(loan_limit()), player_shops().size()], "bad")
		return false
	loan += D.LOAN_CHUNK
	firms[PLAYER].cash += D.LOAN_CHUNK
	_stat("loans_taken")
	_say("Emprunt de %s accordé." % format_money(D.LOAN_CHUNK), "info")
	return true


func repay() -> bool:
	var amount := minf(D.LOAN_CHUNK, loan)
	if amount <= 0.0 or cash() < amount:
		return false
	loan -= amount
	firms[PLAYER].cash -= amount
	_say("Remboursement de %s." % format_money(amount), "info")
	return true


func commission_study() -> bool:
	if not _spend(D.STUDY_COST):
		return false
	study_until = day + D.STUDY_DAYS - 1
	_say("Étude de marché commandée : données détaillées pendant %d jours." % D.STUDY_DAYS, "good")
	return true


func buy_shop(shop: Dictionary, price_factor: float = 1.0) -> bool:
	if shop.firm == PLAYER:
		return false
	if not player_shop_in(shop.district).is_empty():
		_say("Vous avez déjà une boutique au %s." % D.DISTRICTS[shop.district].name, "bad")
		return false
	var price := shop_price(shop) * price_factor
	if not _spend(price):
		return false
	var seller: Dictionary = firms[shop.firm]
	_stat("shops_bought")
	_stat("acquisitions")
	seller.cash += price
	_take_over(shop)
	_say("Rachat de la boutique %s du %s pour %s." % [seller.name, D.DISTRICTS[shop.district].name,
		format_money(price)], "good")
	if shops_of(seller.id).is_empty():
		seller.alive = false
		_say("%s disparaît du marché." % seller.name, "event")
	_after_acquisition()
	return true


func buy_firm(firm_id: int) -> bool:
	var target: Dictionary = firms[firm_id]
	if firm_id == PLAYER or not target.alive:
		return false
	var price := firm_price(firm_id)
	if not _spend(price):
		return false
	var refund := 0.0
	for s in shops_of(firm_id):
		if player_shop_in(s.district).is_empty():
			_take_over(s)
		else:
			refund += shop_value(s) * 0.5
			shops.erase(s)
	firms[PLAYER].cash += refund
	target.alive = false
	_stat("firms_bought")
	_stat("acquisitions")
	_say("Vous rachetez %s pour %s%s." % [target.name, format_money(price),
		" (doublons revendus : %s)" % format_money(refund) if refund > 0.0 else ""], "good")
	_after_acquisition()
	return true


func _take_over(shop: Dictionary) -> void:
	shop.firm = PLAYER
	shop.manager = false
	shop.profit_hist = []
	var ref: Array = player_shops()
	for pid in D.PRODUCT_ORDER:
		if ref.size() > 1:
			shop.prices[pid] = ref[0].prices[pid] if ref[0].id != shop.id else ref[1].prices[pid]
		shop.plan[pid] = int(round(forecast(shop, pid)))


func _after_acquisition() -> void:
	_compute_shares_estimate()
	if city_share > 0.5:
		_say("L'Autorité de la concurrence surveille de près votre position dominante.", "event")


func _spend(amount: float) -> bool:
	if cash() < amount:
		_say("Trésorerie insuffisante (%s requis)." % format_money(amount), "bad")
		return false
	firms[PLAYER].cash -= amount
	pending_fees += amount
	return true


# ============================================================================
# Boucle journalière
# ============================================================================
func advance_day() -> Dictionary:
	if game_over:
		return last_report

	_tick_events()
	_maybe_start_event()
	_update_market()
	for f in rivals():
		AI.daily(self, f)
	if (day - 1) % 7 == 0:
		for f in rivals():
			AI.weekly(self, f)
		AI.mergers(self)
		_maybe_spawn_entrant()
		Contracts.refresh_offers(self)
		Decisions.weekly(self)
	Decisions.maybe_trigger(self)
	contract_offers = contract_offers.filter(func(o): return o.expires >= day)

	for s in player_shops():
		if s.manager:
			for pid in D.PRODUCT_ORDER:
				s.plan[pid] = int(round(forecast(s, pid) * 1.08)) if sells(s, pid) else 0

	# 1. Production.
	var auto_cost := 0.0
	var produced := {}          # shop_id -> {pid: qty}
	var ing_cost := {}          # shop_id -> coût des ingrédients consommés
	var player_needs := {}
	for ing in D.INGREDIENT_ORDER:
		player_needs[ing] = 0.0
	var contract_q := {}        # shop_id -> {pid: unités dues aux clients pros}
	for s in shops:
		var cq: Dictionary = Contracts.qty_for(self, s.id) if s.firm == PLAYER else {}
		contract_q[s.id] = cq
		var cap := capacity(s)
		var labor := planned_labor(s)
		for pid in cq:
			labor += cq[pid] * D.PRODUCTS[pid].labor
		var scale := 1.0 if labor <= cap or labor == 0.0 else cap / labor
		var q := {}
		for pid in D.PRODUCT_ORDER:
			q[pid] = int(floor((s.plan[pid] + cq.get(pid, 0)) * scale)) if sells(s, pid) else 0
			if s.firm == PLAYER:
				for ing in D.PRODUCTS[pid].recipe:
					player_needs[ing] += q[pid] * D.PRODUCTS[pid].recipe[ing]
		produced[s.id] = q

	var price_mult := D.PREMIUM_COST if premium else 1.0
	if auto_buy:
		for ing in D.INGREDIENT_ORDER:
			var missing: float = player_needs[ing] - stock[ing]
			if missing > 0.0:
				var kg := ceilf(missing)
				auto_cost += kg * player_price(ing) * price_mult * D.AUTO_BUY_PREMIUM
				stock[ing] += kg
	firms[PLAYER].cash -= auto_cost
	var ing_scale := 1.0
	for ing in D.INGREDIENT_ORDER:
		if player_needs[ing] > 0.0:
			ing_scale = minf(ing_scale, stock[ing] / player_needs[ing])
	if ing_scale < 1.0:
		_say("Ingrédients insuffisants : production réduite à %d %%." % int(ing_scale * 100), "bad")
	for s in shops:
		var cost := 0.0
		for pid in D.PRODUCT_ORDER:
			if s.firm == PLAYER:
				produced[s.id][pid] = int(floor(produced[s.id][pid] * ing_scale))
				for ing in D.PRODUCTS[pid].recipe:
					stock[ing] = maxf(0.0, stock[ing] - produced[s.id][pid] * D.PRODUCTS[pid].recipe[ing])
			cost += produced[s.id][pid] * ingredient_cost(pid, s.firm)
		ing_cost[s.id] = cost

	# Les clients pros sont servis en priorité ; le reste part en boutique.
	var b2b := {}               # shop_id -> {revenue, penalty, delivered}
	for s in player_shops():
		var delivered := {}
		for pid in contract_q[s.id]:
			delivered[pid] = mini(contract_q[s.id][pid], produced[s.id][pid])
			produced[s.id][pid] -= delivered[pid]
		var res: Dictionary = Contracts.settle(self, s, delivered)
		res.delivered = delivered
		b2b[s.id] = res

	# 2. Demande, partage entre boutiques et ventes.
	for dist in D.DISTRICT_ORDER:
		district_stats[dist] = {"value": 0.0, "by_firm": {}}
	var noise := {}
	for dist in D.DISTRICT_ORDER:
		noise[dist] = rng.randf_range(0.9, 1.1)
	var city_value := 0.0
	var player_value := 0.0
	var rep_acc := {}           # firm_id -> [demand_value, sold_value, price_ratio_weighted]
	for f in firms:
		rep_acc[f.id] = [0.0, 0.0, 0.0]
	for s in shops:
		var selling := {}
		var demand := {}
		var units := 0.0
		for pid in D.PRODUCT_ORDER:
			for other in shops_in(s.district):
				selling[other.id] = produced[other.id][pid] > 0
			var dm := 0.0
			if produced[s.id][pid] > 0 or (s.firm == PLAYER and sells(s, pid)):
				dm = district_demand(s.district, pid) * noise[s.district] * share_of(s, pid, selling) \
					* rng.randf_range(0.94, 1.06)
			demand[pid] = int(round(dm))
			units += dm
		var service_scale := 1.0 if units <= service_capacity(s) else service_capacity(s) / units
		var sold := {}
		var revenue := 0.0
		var promo: float = _modifiers(s.district).promo.get(s.firm, 1.0)
		for pid in D.PRODUCT_ORDER:
			sold[pid] = mini(int(round(demand[pid] * service_scale)), produced[s.id][pid])
			revenue += sold[pid] * s.prices[pid] * promo
			var base: float = D.PRODUCTS[pid].base_price
			rep_acc[s.firm][0] += demand[pid] * base
			rep_acc[s.firm][1] += sold[pid] * base
			rep_acc[s.firm][2] += s.prices[pid] / ref_price(pid, s.district) * demand[pid] * base
		var fixed: float = shop_fixed_costs(s) * (1.0 if s.firm == PLAYER else diff.ai_overhead)
		var costs: float = fixed + ing_cost[s.id]
		var retail := revenue
		var pro: Dictionary = b2b.get(s.id, {"revenue": 0.0, "penalty": 0.0, "delivered": {}})
		revenue += pro.revenue - pro.penalty
		var profit: float = revenue - costs
		s.last = {"demand": demand, "produced": produced[s.id], "sold": sold, "revenue": revenue,
			"retail": retail, "b2b": pro.revenue, "penalty": pro.penalty, "delivered": pro.delivered,
			"costs": costs, "profit": profit, "service_lost": int(maxf(0.0, units - service_capacity(s)))}
		revenue = retail
		s.profit_hist.append(profit)
		if s.profit_hist.size() > 28:
			s.profit_hist.pop_front()
		var st: Dictionary = district_stats[s.district]
		st.value += retail
		st.by_firm[s.firm] = st.by_firm.get(s.firm, 0.0) + retail
		city_value += retail
		if s.firm == PLAYER:
			player_value += retail

	# 3. Comptes des enseignes.
	var p_revenue := 0.0
	var p_salaries := 0.0
	var p_rent := 0.0
	for s in player_shops():
		p_revenue += s.last.revenue
		p_salaries += shop_fixed_costs(s) - shop_rent(s)
		p_rent += shop_rent(s)
	var interest := loan * D.LOAN_DAILY_RATE
	var hq := _hq_cost(PLAYER)
	firms[PLAYER].cash += p_revenue - p_salaries - p_rent - marketing - interest - hq
	var p_profit := p_revenue - p_salaries - p_rent - marketing - interest - hq - auto_cost \
		- pending_purchases - pending_fees
	if not royalty.is_empty() and day <= royalty.until and p_profit > 0.0:
		var share_paid: float = p_profit * royalty.rate
		firms[PLAYER].cash -= share_paid
		p_profit -= share_paid
	stats.total_revenue = stats.get("total_revenue", 0.0) + p_revenue
	for f in rivals():
		var fp := -_hq_cost(f.id)
		for s in shops_of(f.id):
			fp += s.last.profit
		f.profit_hist.append(fp)
		if fp > 0.0:
			fp *= 1.0 - D.AI_DIVIDENDS
		f.cash += fp
		if f.profit_hist.size() > 28:
			f.profit_hist.pop_front()
	firms[PLAYER].profit_hist.append(p_profit)
	if firms[PLAYER].profit_hist.size() > 28:
		firms[PLAYER].profit_hist.pop_front()

	# 4. Réputation : servir tout le monde à un prix juste.
	var p_rep_delta := 0.0
	for f in firms:
		if not f.alive:
			continue
		var acc: Array = rep_acc[f.id]
		if acc[0] <= 0.0:
			continue
		var unmet: float = 1.0 - acc[1] / acc[0]
		var fairness: float = acc[2] / acc[0]
		var delta := 0.4 - 2.5 * unmet - 2.0 * maxf(0.0, fairness - D.FAIR_PRICE)
		if f.id == PLAYER:
			for ev in active_events:
				if ev.days_left == ev.def.days:
					delta += ev.def.get("reputation", 0.0)
			p_rep_delta = delta
		else:
			delta = clampf(delta, -1.0, 0.6) + (0.02 * (55.0 - f.reputation) / 10.0)
		f.reputation = clampf(f.reputation + delta, 0.0, 100.0)

	city_share = 0.0 if city_value <= 0.0 else player_value / city_value

	last_report = {"day": day, "revenue": p_revenue, "salaries": p_salaries, "rent": p_rent,
		"marketing": marketing, "interest": interest, "hq": hq,
		"ingredients": auto_cost + pending_purchases, "fees": pending_fees,
		"profit": p_profit, "rep_delta": p_rep_delta, "share": city_share}
	pending_purchases = 0.0
	pending_fees = 0.0

	# 5. Régulation, faillites, victoires.
	if (day - 1) % 7 == 6:
		_regulator_check()
	for f in rivals():
		if f.cash < -3000.0:
			_bankrupt(f)
	history_cash.append(cash())
	history_profit.append(p_profit)
	history_share.append(city_share)
	for h in [history_cash, history_profit, history_share]:
		if h.size() > 365:
			h.pop_front()
	_check_end()
	stats.max_share = maxf(stats.get("max_share", 0.0), city_share)
	stats.max_value = maxf(stats.get("max_value", 0.0), company_value())
	stats.max_shops = maxi(stats.get("max_shops", 0), player_shops().size())
	Progress.update_missions(self)
	day += 1
	return last_report


func _bankrupt(f: Dictionary) -> void:
	f.alive = false
	_stat("rivals_bankrupt")
	notify("Faillite d'un concurrent", f.name, "event")
	var gone := shops_of(f.id)
	for s in gone:
		shops.erase(s)
	_say("Faillite de %s : %d boutique(s) ferment." % [f.name, gone.size()], "event")


func _regulator_check() -> void:
	if city_share < 0.45 or rng.randf() > (city_share - 0.45) * 1.6:
		return
	var acc := 0.0
	var weight := 0.0
	for s in player_shops():
		for pid in D.PRODUCT_ORDER:
			var w: float = s.last.get("sold", {}).get(pid, 0) * D.PRODUCTS[pid].base_price
			acc += s.prices[pid] / ref_price(pid, s.district) * w
			weight += w
	var ratio := acc / maxf(weight, 1.0)
	if ratio > 1.15:
		var revenue28 := 0.0
		for s in player_shops():
			revenue28 += maxf(0.0, _avg(s.profit_hist) + shop_fixed_costs(s)) * 28.0
		var fine := revenue28 * 0.08 * (city_share / 0.5)
		firms[PLAYER].cash -= fine
		pending_fees += fine
		firms[PLAYER].reputation = maxf(0.0, firms[PLAYER].reputation - 6.0)
		_say("Autorité de la concurrence : abus de position dominante (prix %d %% au-dessus de la référence). Amende : %s, -6 réputation." \
			% [int((ratio - 1.0) * 100), format_money(fine)], "bad")
	else:
		_say("Enquête de l'Autorité de la concurrence close sans suite : vos prix sont jugés raisonnables.", "info")


func _maybe_spawn_entrant() -> void:
	## De nouveaux concurrents arrivent là où le joueur est seul et cher, ou dans les quartiers vides.
	for dist in D.DISTRICT_ORDER:
		var here := shops_in(dist)
		var mine := player_shop_in(dist)
		var rivals_here := here.filter(func(s): return s.firm != PLAYER).size()
		var tempting := false
		if here.is_empty():
			tempting = true
		elif not mine.is_empty() and rivals_here == 0:
			var ratio := 0.0
			for pid in ["baguette", "croissant"]:
				ratio += mine.prices[pid] / ref_price(pid, dist) / 2.0
			tempting = ratio > 1.1 or firms[PLAYER].reputation < 40.0
		entrant_watch[dist] = entrant_watch[dist] + 1 if tempting else 0
		if entrant_watch[dist] >= 3 and rng.randf() < 0.35:
			entrant_watch[dist] = 0
			var name := _entrant_name()
			var f := _add_firm(name, "independant", 15000.0, 45.0)
			var s := _open_shop_for(f.id, dist, false)
			AI.set_prices(self, s, true)
			AI.plan_production(self, s)
			AI.staff(self, s)
			_say("Nouvel entrant : %s ouvre au %s." % [name, D.DISTRICTS[dist].name], "event")
			return


func _entrant_name() -> String:
	var free: Array = D.ENTRANT_NAMES.filter(func(n): return not n in used_entrant_names)
	var name: String = free[rng.randi() % free.size()] if free.size() > 0 else "Nouvelle fournée %d" % day
	used_entrant_names.append(name)
	return name


func _tick_events() -> void:
	var still: Array = []
	for ev in active_events:
		ev.days_left -= 1
		if ev.days_left > 0:
			still.append(ev)
	active_events = still


func _maybe_start_event() -> void:
	if day < 5 or active_events.size() >= 3 or rng.randf() > 0.14:
		return
	var pool: Array = D.EVENTS.duplicate()
	pool.append({"id": "promo", "name": "Promo concurrente", "days": 4, "weight": 2, "scope": "firm",
		"text": "%s lance une promotion de -20 %%.", "kind": "bad"})
	var total := 0
	for def in pool:
		total += def.weight
	var pick := rng.randi_range(1, total)
	for def in pool:
		pick -= def.weight
		if pick > 0:
			continue
		for ev in active_events:
			if ev.def.id == def.id:
				return
		start_event(def)
		return


func start_event(def: Dictionary) -> void:
	var ev := {"def": def, "days_left": def.days, "district": "", "shop": -1, "firm": -1}
	var where := ""
	match def.scope:
		"district":
			ev.district = D.DISTRICT_ORDER[rng.randi() % D.DISTRICT_ORDER.size()]
			where = D.DISTRICTS[ev.district].name
		"player":
			var mine := player_shops()
			var s: Dictionary = mine[rng.randi() % mine.size()]
			ev.shop = s.id
			ev.district = s.district
			where = D.DISTRICTS[s.district].name
		"firm":
			var r := rivals()
			if r.is_empty():
				return
			var f: Dictionary = r[rng.randi() % r.size()]
			ev.firm = f.id
			where = f.name
	active_events.append(ev)
	_say(def.text % where if "%s" in def.text else def.text, def.kind)
	if def.id == "critique":
		_stat("critiques")
	if def.id == "inspection":
		if rng.randf() < 0.5 + firms[PLAYER].reputation / 200.0:
			firms[PLAYER].reputation = minf(100.0, firms[PLAYER].reputation + 3.0)
			_say("Inspection réussie : +3 réputation.", "good")
		else:
			firms[PLAYER].cash -= 400.0
			pending_fees += 400.0
			firms[PLAYER].reputation = maxf(0.0, firms[PLAYER].reputation - 5.0)
			_say("Inspection ratée : amende de 400 € et -5 réputation.", "bad")


func active_event_labels() -> Array:
	var out: Array = []
	for ev in active_events:
		var label: String = ev.def.name
		if ev.district != "" and ev.def.scope != "city":
			label += " · " + D.DISTRICTS[ev.district].name
		if ev.firm >= 0:
			label += " · " + firms[ev.firm].name
		out.append("%s (%dj)" % [label, ev.days_left])
	return out


func _update_market() -> void:
	var m := _modifiers("")
	for ing in D.INGREDIENT_ORDER:
		var def: Dictionary = D.INGREDIENTS[ing]
		var target: float = def.base * m.ingredient.get(ing, 1.0)
		var p: float = market[ing]
		p += (target - p) * 0.15 + def.base * def.vol * rng.randfn(0.0, 1.0)
		market[ing] = clampf(p, def.base * 0.5, def.base * 3.0)


func _compute_shares_estimate() -> void:
	## Estimation des parts de marché (pour l'affichage avant le premier jour et après un rachat).
	var city := 0.0
	var mine := 0.0
	for dist in D.DISTRICT_ORDER:
		district_stats[dist] = {"value": 0.0, "by_firm": {}}
	for s in shops:
		var v := 0.0
		for pid in D.PRODUCT_ORDER:
			v += forecast(s, pid) * s.prices[pid]
		var st: Dictionary = district_stats[s.district]
		st.value += v
		st.by_firm[s.firm] = st.by_firm.get(s.firm, 0.0) + v
		city += v
		if s.firm == PLAYER:
			mine += v
	city_share = 0.0 if city <= 0.0 else mine / city


func _check_end() -> void:
	if cash() < 0.0:
		negative_days += 1
		if negative_days >= D.BANKRUPTCY_DAYS:
			game_over = true
			_say("Faillite : %d jours consécutifs dans le rouge." % D.BANKRUPTCY_DAYS, "bad")
		else:
			_say("Trésorerie négative ! Faillite dans %d jour(s)." % (D.BANKRUPTCY_DAYS - negative_days), "bad")
	else:
		negative_days = 0
	share_days = share_days + 1 if city_share >= D.GOAL_SHARE else 0
	var had_victory: bool = victories.values().has(true)
	if not victories.fortune and company_value() >= D.GOAL_VALUE:
		victories.fortune = true
		_say("Victoire « Fortune » : votre entreprise vaut plus de %s !" % format_money(D.GOAL_VALUE), "good")
	if not victories.domination and share_days >= D.GOAL_SHARE_DAYS:
		victories.domination = true
		_say("Victoire « Domination » : %d %% du marché pendant %d jours !" \
			% [int(D.GOAL_SHARE * 100), D.GOAL_SHARE_DAYS], "good")
	if not victories.monopole and rivals().is_empty():
		victories.monopole = true
		_say("Victoire « Monopole » : plus aucun concurrent en ville. Gare aux nouveaux entrants…", "good")
	if not had_victory and victories.values().has(true):
		stats.first_victory_day = day


# ============================================================================
# Fabrication
# ============================================================================
func _add_firm(name: String, personality: String, money: float, rep: float) -> Dictionary:
	var f := {"id": firms.size(), "name": name, "personality": personality, "cash": money,
		"reputation": rep, "alive": true, "color": FIRM_COLORS[firms.size() % FIRM_COLORS.size()],
		"profit_hist": []}
	firms.append(f)
	return f


func _open_shop_for(firm_id: int, district: String, _paid: bool) -> Dictionary:
	var s := {"id": next_shop_id, "firm": firm_id, "district": district, "level": 0, "oven": 0,
		"bakers": 1, "sellers": 1, "manager": false, "prices": {}, "plan": {}, "last": {},
		"profit_hist": [], "opened": day}
	next_shop_id += 1
	for pid in D.PRODUCT_ORDER:
		s.prices[pid] = D.PRODUCTS[pid].base_price
		s.plan[pid] = 0
	shops.append(s)
	if firm_id != PLAYER:
		AI.set_prices(self, s, true)
	return s


func shop_label(shop: Dictionary) -> String:
	return "Boutique du %s" % D.DISTRICTS[shop.district].name


func _say(text: String, kind: String) -> void:
	message.emit(text, kind)


func notify(title: String, text: String, kind: String) -> void:
	notified.emit(title, text, kind)


func _stat(key: String, amount: int = 1) -> void:
	stats[key] = stats.get(key, 0) + amount


func resolve_decision(index: int) -> void:
	Decisions.resolve(self, index)


func accept_contract(offer_id: int) -> bool:
	return Contracts.accept(self, offer_id)


func decline_contract(offer_id: int) -> void:
	Contracts.decline(self, offer_id)


func cancel_contract(contract_id: int) -> void:
	Contracts.cancel(self, contract_id)


func current_mission() -> Dictionary:
	return Progress.current_mission(self)


func check(cond: String) -> bool:
	return Progress.check(self, cond)


func score() -> int:
	## Score final : valeur, part de marché, réputation et victoires, pondérés par la
	## difficulté et la rapidité.
	var wins: int = victories.values().filter(func(v): return v).size()
	var base: float = maxf(0.0, company_value()) / 1000.0 + stats.get("max_share", city_share) * 1000.0 \
		+ firms[PLAYER].reputation * 3.0 + wins * 500.0 + stats.get("contracts", 0) * 20.0
	var speed := clampf(1.5 - day / 1000.0, 0.6, 1.5)
	return int(round(base * diff.score * speed))


static func _avg(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var t := 0.0
	for v in a:
		t += v
	return t / a.size()


static func format_money(v: float) -> String:
	var negative := v < 0.0
	var s := str(int(round(absf(v))))
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if negative else "") + s + out + " €"


# ============================================================================
# Sauvegarde (store_var conserve les types)
# ============================================================================
const SAVE_FIELDS := ["day", "firms", "shops", "next_shop_id", "market", "stock", "auto_buy", "premium",
	"training", "marketing", "loan", "unlocked", "study_until", "share_days", "victories",
	"negative_days", "game_over", "history_cash", "history_profit", "history_share", "entrant_watch",
	"used_entrant_names", "city_share", "district_stats", "company_name", "difficulty", "mission_index",
	"stats", "contracts", "contract_offers", "next_contract_id", "pending_decision", "next_decision_day",
	"last_decision", "salary_mult", "flour_fixed", "strike_until", "apprentices_until", "boost", "royalty",
	"cartel", "last_report"]


func to_dict() -> Dictionary:
	var d := {"version": 3}
	for f in SAVE_FIELDS:
		d[f] = get(f)
	var evs: Array = []
	for ev in active_events:
		var e: Dictionary = ev.duplicate()
		e.def = ev.def.id
		evs.append(e)
	d["events"] = evs
	return d.duplicate(true)


func from_dict(d: Dictionary) -> bool:
	if d.get("version", 0) != 3:
		return false
	for f in SAVE_FIELDS:
		if d.has(f):
			set(f, d[f])
	diff = C.DIFFICULTIES.get(difficulty, C.DIFFICULTIES.normal)
	active_events = []
	for e in d.get("events", []):
		var defs: Array = D.EVENTS.filter(func(x): return x.id == e.def)
		if e.def == "promo":
			defs = [{"id": "promo", "name": "Promo concurrente", "days": 4, "weight": 2, "scope": "firm",
				"text": "", "kind": "bad"}]
		if defs.size() > 0:
			var ev: Dictionary = e.duplicate()
			ev.def = defs[0]
			active_events.append(ev)
	return true
