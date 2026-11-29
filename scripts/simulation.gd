extends RefCounted
## Moteur de simulation de Fournil : un monde de villes et de quartiers, des enseignes
## concurrentes, des boutiques avec leur vitrine, leur équipe et leur clientèle.
## Ne dépend d'aucun nœud d'interface : il tourne aussi en headless (voir tests/).

signal message(text: String, kind: String)                 # journal : "info", "good", "bad", "event"
signal notified(title: String, text: String, kind: String)  # notifications importantes

const D := preload("res://scripts/data.gd")
const C := preload("res://scripts/content.gd")
const World := preload("res://scripts/world.gd")
const Market := preload("res://scripts/market.gd")
const Staff := preload("res://scripts/staff.gd")
const Supply := preload("res://scripts/supply.gd")
const Expansion := preload("res://scripts/expansion.gd")
const AI := preload("res://scripts/ai.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Decisions := preload("res://scripts/decisions.gd")
const Progress := preload("res://scripts/progress.gd")
const Autopilot := preload("res://scripts/autopilot.gd")

const PLAYER := 0
const FIRM_COLORS := ["e0a458", "7fb2e5", "c98bdb", "6cc08b", "e5d37f", "e58f7f", "8fd3d0", "b0a4e8",
	"d4a5a5", "9fc6e7", "c7e59f", "e7b89f", "a5d4c4", "d7a5d4"]

# --- Monde ------------------------------------------------------------------
var rng := RandomNumberGenerator.new()
var day := 1
var districts := {}
var district_order: Array = []
var firms: Array = []
var shops: Array = []
var next_shop_id := 1
var next_employee_id := 1
var market := {}
var active_events: Array = []
var district_stats := {}       # quartier -> {value, by_firm}
var city_stats := {}           # ville -> {value, by_firm}
var city_share := 0.0          # part de marché dans la ville d'origine
var world_share := 0.0
var country_share := 0.0       # part de marché dans le pays d'origine (victoire « Domination »)
var entrant_watch := {}
var used_entrant_names: Array = []
var emergency_today := {}     # ville -> achats d'urgence de la journée
var emergency_last := {}      # ville -> achats d'urgence de la veille
var fc_cache := {}             # prévisions par quartier, valables pour la journée en cours
var fc_cache_day := -1
# --- Joueur -----------------------------------------------------------------
var company_name := "Votre fournil"
var difficulty := "normal"
var diff: Dictionary = {}
var tier := 0
var training := 0
var marketing := 0.0
var loan := 0.0
var unlocked := {}
var loyalty_card := false
var labs := {}
var brand_position := "traditionnel"
var brand_catalog: Array = ["baguette", "campagne", "croissant", "pain_choc"]
var warehouses := {}
var supplier_choice := {}
var supplier_blocked := {}
var auto_buy := true
var cover_days := 2
var candidates: Array = []
var study_until := 0
var share_days := 0
var victories := {"fortune": false, "domination": false, "monopole": false, "empire": false}
var negative_days := 0
var game_over := false
var history_cash: Array = []
var history_profit: Array = []
var history_share: Array = []
var last_report := {}
var pending_purchases := 0.0
var pending_fees := 0.0
var mission_index := 0
var stats := {}
# Onglets de l'interface débloqués au fil de la partie (découverte progressive).
var ui_unlocked := {"staff": false, "market": false, "rivals": false, "supply": false, "contracts": false, "expansion": false}
# Contrats et décisions
var contracts: Array = []
var contract_offers: Array = []
var next_contract_id := 1
var pending_decision := {}
var decision_queue: Array = []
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
		supplier_choice[ing] = D.SUPPLIERS[ing][min(1, D.SUPPLIERS[ing].size() - 1)].id
	for pid in D.PRODUCT_ORDER:
		unlocked[pid] = D.PRODUCTS[pid].unlock == 0
	World.build(self)
	for d in district_order:
		entrant_watch[d] = 0
	firms.append({"id": PLAYER, "name": company_name, "leader": "", "personality": "", "cash": diff.start_cash,
		"reputation": diff.start_rep, "alive": true, "color": FIRM_COLORS[0], "profit_hist": [],
		"country": "france", "rivalry": 0.0, "intent": {}, "cooldown": 0})
	World.spawn_competitors(self)
	var home: String = D.HOME_CITY + "/faubourg"
	var s := _open_shop_for(PLAYER, home, free_site(home))
	Staff.starter_team(self, s)
	Supply.ensure(self, D.HOME_CITY)
	var lots: Dictionary = warehouses[D.HOME_CITY].lots
	lots.farine.append([120.0, day + 60, market.farine])
	lots.beurre.append([8.0, day + 15, market.beurre])
	for sh in shops:
		if sh.firm != PLAYER:
			AI.plan_production(self, sh)
			AI.staff(self, sh)
	for pid in s.catalog:
		s.plan[pid] = int(round(Market.forecast(self, s, pid)))
	_estimate_shares()
	history_cash.append(cash())
	history_share.append(city_share)
	Contracts.refresh_offers(self)
	Staff.refresh_candidates(self)


# ============================================================================
# Accès
# ============================================================================
func cash() -> float:
	return firms[PLAYER].cash


func player_shops() -> Array:
	return shops_of(PLAYER)


func own_shops() -> Array:
	return shops.filter(func(s): return s.firm == PLAYER and not s.franchise)


func shops_of(firm_id: int) -> Array:
	return shops.filter(func(s): return s.firm == firm_id)


func shops_in(dist_id: String) -> Array:
	return shops.filter(func(s): return s.district == dist_id)


func shops_in_city(city: String) -> Array:
	return shops.filter(func(s): return districts[s.district].city == city)


func shop_by_id(id: int) -> Dictionary:
	for s in shops:
		if s.id == id:
			return s
	return {}


func city_of(shop: Dictionary) -> String:
	return districts[shop.district].city


func rivals() -> Array:
	return firms.filter(func(f): return f.alive and f.id != PLAYER)


func player_cities() -> Array:
	var out: Array = []
	for s in player_shops():
		var c := city_of(s)
		if not c in out:
			out.append(c)
	return out


func player_countries() -> Array:
	var out: Array = []
	for c in player_cities():
		if not D.CITIES[c].country in out:
			out.append(D.CITIES[c].country)
	return out


func site_owner(dist_id: String, site: int):
	for s in shops:
		if s.district == dist_id and s.site == site:
			return s
	return null


func free_site(dist_id: String) -> int:
	for i in range(districts[dist_id].sites.size()):
		if site_owner(dist_id, i) == null:
			return i
	return -1


func study_active() -> bool:
	return day <= study_until


func weekday_name(d: int = day) -> String:
	return D.WEEKDAYS[(d - 1) % 7]


func season_index(d: int = day) -> int:
	@warning_ignore("integer_division")
	return ((d - 1) / D.SEASON_LENGTH) % 4


func season_name(d: int = day) -> String:
	return D.SEASONS[season_index(d)]


func has_unlock(key: String) -> bool:
	return Expansion.has_unlock(self, key)


func tier_name() -> String:
	return D.TIERS[tier].name


func shop_label(shop: Dictionary) -> String:
	var d: Dictionary = districts[shop.district]
	return "%s · %s" % [d.name, D.CITIES[d.city].name]


func district_label(dist_id: String) -> String:
	return World.district_label(self, dist_id)


# --- Capacités et coûts -----------------------------------------------------
func capacity(shop: Dictionary) -> float:
	var cap: float = Staff.production(self, shop) * D.OVEN_LEVELS[shop.oven].mult
	if shop.firm == PLAYER:
		var m := modifiers(shop.district)
		cap *= m.capacity.get(shop.id, 1.0)
		if not shop.franchise:
			if labs.get(city_of(shop), false):
				cap *= D.LAB_EFFICIENCY
			if day <= strike_until:
				cap *= 0.5
			if day <= apprentices_until:
				cap *= 1.15
	return cap


func service_capacity(shop: Dictionary) -> float:
	return Staff.service(self, shop)


func planned_labor(shop: Dictionary) -> float:
	var total := 0.0
	for pid in shop.catalog:
		if Market.available(self, pid):
			total += shop.plan.get(pid, 0) * D.PRODUCTS[pid].labor
	return total


func shop_rent(shop: Dictionary) -> float:
	return D.SHOP_LEVELS[shop.level].rent * Expansion.site_rent(self, shop.district, shop.site) * shop.rent_factor


func shop_fixed_costs(shop: Dictionary) -> float:
	if shop.firm == PLAYER and shop.franchise:
		return 0.0
	var c: float = Staff.wages(self, shop) + shop_rent(shop)
	if shop.firm == PLAYER and day <= apprentices_until:
		c += 40.0
	return c


func ingredient_cost(shop: Dictionary, pid: String) -> float:
	var total := 0.0
	var recipe: Dictionary = D.PRODUCTS[pid].recipe
	var city := city_of(shop)
	for ing in recipe:
		var p: float = Supply.unit_price(self, ing, city) if shop.firm == PLAYER and not shop.franchise else market[ing]
		total += recipe[ing] * p
	return total * D.POSITIONS[shop.position].ingredient_cost


func unit_margin(shop: Dictionary, pid: String) -> float:
	var labor: float = D.PRODUCTS[pid].labor * D.ROLES.boulanger.base_salary / D.ROLES.boulanger.output
	return shop.prices[pid] - ingredient_cost(shop, pid) - labor


func marketing_mult(firm_id: int) -> float:
	if firm_id != PLAYER:
		return 1.0
	var n := 0
	for s in shops:
		if s.firm == PLAYER:
			n += 1
	n = maxi(1, n)
	var m := 1.0 + 0.5 * (1.0 - exp(-marketing / (200.0 * sqrt(n))))
	if not boost.is_empty() and day <= boost.until:
		m *= boost.mult
	return m


func loan_limit() -> float:
	return D.LOAN_PER_SHOP * maxi(1, own_shops().size())


func daily_fixed_costs() -> float:
	var total := marketing + loan * D.LOAN_DAILY_RATE + _hq_cost(PLAYER) + labs.size() * D.LAB_DAILY
	for s in own_shops():
		total += shop_fixed_costs(s)
	return total


func _hq_cost(firm_id: int) -> float:
	## Frais de structure : ils croissent plus vite que le réseau (coordination, contrôle, logistique).
	var n: int = shops_of(firm_id).size()
	return maxi(0, n - 1) * D.HQ_COST_PER_SHOP * (1.0 + n / 25.0)


func modifiers(dist_id: String) -> Dictionary:
	var city: String = districts[dist_id].city if dist_id != "" else ""
	var m := {"demand": 1.0, "capacity": {}, "product": {}, "ingredient": {}}
	for ev in active_events:
		var def: Dictionary = ev.def
		match def.scope:
			"district":
				if ev.district != dist_id:
					continue
			"city":
				if ev.city != city:
					continue
		m.demand *= def.get("demand", 1.0)
		if def.has("capacity"):
			m.capacity[ev.shop] = m.capacity.get(ev.shop, 1.0) * def.capacity
		if def.has("ingredient"):
			m.ingredient[def.ingredient] = m.ingredient.get(def.ingredient, 1.0) * def.price
		for pid in def.get("product", {}):
			m.product[pid] = m.product.get(pid, 1.0) * def.product[pid]
	return m


# --- Valeur & rachats -------------------------------------------------------
func shop_value(shop: Dictionary) -> float:
	if shop.franchise:
		return 25.0 * maxf(0.0, shop.last.get("revenue", 0.0)) * D.FRANCHISE_ROYALTY
	var v := D.OPEN_COST * Expansion.site_rent(self, shop.district, shop.site) * 0.7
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
		v += labs.size() * D.LAB_COST * 0.5
		for i in range(1, training + 1):
			v += D.TRAINING_LEVELS[i].cost * 0.3
	return v


func distressed(firm_id: int) -> bool:
	return firms[firm_id].cash < 5000.0 or _avg(firms[firm_id].profit_hist) < 0.0


func shop_price(shop: Dictionary) -> float:
	return shop_value(shop) * (1.0 if distressed(shop.firm) else 1.6)


func firm_price(firm_id: int) -> float:
	return maxf(5000.0, company_value(firm_id)) * (1.0 if distressed(firm_id) else 2.0)


const ANTITRUST_SHARE := 0.4


func antitrust_block(dist_id: String) -> String:
	## L'Autorité de la concurrence interdit les rachats dans une ville où vous êtes déjà dominant.
	var city: String = districts[dist_id].city
	if share_in_city(city) >= ANTITRUST_SHARE:
		return "L'Autorité de la concurrence s'oppose au rachat : vous détenez déjà %d %% du marché de %s" \
			% [int(share_in_city(city) * 100), D.CITIES[city].name]
	return ""


# ============================================================================
# Actions du joueur
# ============================================================================
func set_price(shop: Dictionary, pid: String, value: float) -> void:
	shop.prices[pid] = maxf(0.05, value)


func set_plan(shop: Dictionary, pid: String, value: int) -> void:
	shop.plan[pid] = maxi(0, value)


func apply_prices_everywhere(from: Dictionary) -> void:
	## Copie les prix relatifs (par rapport à la référence ancrée) dans toutes les boutiques en propre.
	for s in own_shops():
		if s.id == from.id:
			continue
		for pid in D.PRODUCT_ORDER:
			var rel: float = from.prices[pid] / Market.anchored_ref(self, from, pid)
			var step := 0.05 if D.PRODUCTS[pid].base_price < 5 else 0.5
			s.prices[pid] = snappedf(rel * Market.anchored_ref(self, s, pid), step)
	_say("Politique de prix appliquée à toutes vos boutiques (ajustée au pouvoir d'achat local).", "info")


func reposition_cost(shop: Dictionary) -> float:
	return 3000.0 * (shop.level + 1)


func set_position(shop: Dictionary, position: String) -> bool:
	if shop.position == position or shop.franchise:
		return false
	if not _spend(reposition_cost(shop)):
		return false
	var old_anchor: float = D.POSITIONS[shop.position].price_anchor
	shop.position = position
	for pid in D.PRODUCT_ORDER:
		var step := 0.05 if D.PRODUCTS[pid].base_price < 5 else 0.5
		shop.prices[pid] = snappedf(shop.prices[pid] / old_anchor * D.POSITIONS[position].price_anchor, step)
	shop.loyalty *= 0.5
	_say("Boutique %s repositionnée : %s. Les habitués sont déroutés (fidélité ÷ 2)." \
		% [shop_label(shop), D.POSITIONS[position].name], "info")
	return true


func slots(shop: Dictionary) -> int:
	return D.SHOP_LEVELS[shop.level].slots


func add_product(shop: Dictionary, pid: String) -> bool:
	if pid in shop.catalog or not unlocked.get(pid, false):
		return false
	if shop.catalog.size() >= slots(shop):
		_say("Vitrine pleine (%d produits) : agrandissez la boutique ou retirez un produit." % slots(shop), "bad")
		return false
	shop.catalog.append(pid)
	shop.plan[pid] = int(round(Market.forecast(self, shop, pid)))
	return true


func remove_product(shop: Dictionary, pid: String) -> void:
	shop.catalog.erase(pid)
	shop.plan[pid] = 0


func set_as_brand_model(shop: Dictionary) -> void:
	brand_position = shop.position
	brand_catalog = shop.catalog.duplicate()
	_say("La boutique %s devient le modèle de l'enseigne (nouvelles boutiques et franchises)." % shop_label(shop), "good")


func upgrade_shop(shop: Dictionary) -> bool:
	if shop.level + 1 >= D.SHOP_LEVELS.size():
		return false
	var next: Dictionary = D.SHOP_LEVELS[shop.level + 1]
	if not _spend(next.cost):
		return false
	shop.level += 1
	_say("Boutique %s agrandie : %s (%d produits en vitrine)." % [shop_label(shop), next.name, next.slots], "good")
	return true


func upgrade_oven(shop: Dictionary) -> bool:
	if shop.oven + 1 >= D.OVEN_LEVELS.size():
		return false
	var next: Dictionary = D.OVEN_LEVELS[shop.oven + 1]
	if not _spend(next.cost):
		return false
	shop.oven += 1
	_say("Boutique %s : nouveau %s." % [shop_label(shop), next.name.to_lower()], "good")
	return true


func open_shop(dist_id: String, site: int) -> Dictionary:
	return Expansion.open_shop(self, dist_id, site)


func open_franchise(dist_id: String, site: int) -> Dictionary:
	return Expansion.open_franchise(self, dist_id, site)


func close_shop(shop: Dictionary) -> bool:
	return Expansion.close_shop(self, shop)


func build_lab(city: String) -> bool:
	return Expansion.build_lab(self, city)


func unlock_product(pid: String) -> bool:
	if unlocked[pid] or not _spend(D.PRODUCTS[pid].unlock):
		return false
	unlocked[pid] = true
	_say("Nouvelle recette maîtrisée : %s. Ajoutez-la en vitrine là où elle plaira." % D.PRODUCTS[pid].name, "good")
	return true


func upgrade_training() -> bool:
	if training + 1 >= D.TRAINING_LEVELS.size():
		return false
	var next: Dictionary = D.TRAINING_LEVELS[training + 1]
	if not _spend(next.cost):
		return false
	training += 1
	_say("Savoir-faire de l'enseigne : %s." % next.name, "good")
	return true


func set_loyalty_card(on: bool) -> bool:
	if on and not has_unlock("loyalty"):
		_say("La carte de fidélité nécessite le statut « Chaîne locale ».", "bad")
		return false
	loyalty_card = on
	_say("Carte de fidélité %s." % ("lancée" if on else "arrêtée"), "info")
	return true


func set_marketing(value: float) -> void:
	marketing = clampf(value, 0.0, 5000.0)


func borrow() -> bool:
	if loan + D.LOAN_CHUNK > loan_limit():
		_say("La banque refuse : plafond atteint (%s)." % format_money(loan_limit()), "bad")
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


func study_cost() -> float:
	return D.STUDY_COST * maxi(1, player_cities().size())


func commission_study() -> bool:
	if not _spend(study_cost()):
		return false
	study_until = day + D.STUDY_DAYS - 1
	_say("Étude de marché commandée : parts de marché, finances et intentions des rivaux pendant %d jours." % D.STUDY_DAYS, "good")
	return true


func buy_shop(shop: Dictionary, price_factor: float = 1.0) -> bool:
	if shop.firm == PLAYER:
		return false
	var why := Expansion.can_enter(self, shop.district)
	if why == "":
		why = antitrust_block(shop.district)
	if why != "":
		_say(why + ".", "bad")
		return false
	var price := shop_price(shop) * price_factor
	if not _spend(price):
		return false
	var seller: Dictionary = firms[shop.firm]
	seller.cash += price
	_take_over(shop)
	_stat("shops_bought")
	_stat("acquisitions")
	_say("Rachat de la boutique %s (%s) pour %s." % [shop_label(shop), seller.name, format_money(price)], "good")
	if shops_of(seller.id).is_empty():
		seller.alive = false
		_say("%s disparaît du marché." % seller.name, "event")
	_after_acquisition()
	return true


func buy_firm(firm_id: int) -> bool:
	var target: Dictionary = firms[firm_id]
	if firm_id == PLAYER or not target.alive:
		return false
	for s in shops_of(firm_id):
		var why := Expansion.can_enter(self, s.district)
		if why == "":
			why = antitrust_block(s.district)
		if why != "":
			_say("Rachat impossible : %s (présence de %s dans un marché qui vous est fermé)." % [why, target.name], "bad")
			return false
	var price := firm_price(firm_id)
	if not _spend(price):
		return false
	for s in shops_of(firm_id):
		_take_over(s)
	target.alive = false
	_stat("firms_bought")
	_stat("acquisitions")
	_say("Vous rachetez %s et ses boutiques pour %s." % [target.name, format_money(price)], "good")
	_after_acquisition()
	return true


func _take_over(shop: Dictionary) -> void:
	var n_bakers: int = shop.ai_staff.bakers
	var n_sellers: int = shop.ai_staff.sellers
	shop.firm = PLAYER
	shop.franchise = false
	shop.profit_hist = []
	shop.staff = []
	var city := city_of(shop)
	for i in range(maxi(1, n_bakers)):
		shop.staff.append(Staff.make(self, "boulanger", rng.randf_range(0.85, 1.1), city))
	for i in range(maxi(1, n_sellers)):
		shop.staff.append(Staff.make(self, "vendeur", rng.randf_range(0.85, 1.1), city))
	shop.catalog = shop.catalog.filter(func(p): return unlocked[p])
	if shop.catalog.is_empty():
		shop.catalog = brand_catalog.duplicate()
	shop.lease_end = day + D.LEASE_DAYS
	Supply.ensure(self, city)
	for pid in shop.catalog:
		shop.plan[pid] = int(round(Market.forecast(self, shop, pid)))


func _after_acquisition() -> void:
	_estimate_shares()
	Expansion.update_tier(self)
	if city_share > 0.5:
		_say("L'Autorité de la concurrence surveille de près votre position dominante à %s." % D.CITIES[D.HOME_CITY].name, "event")


# --- Ripostes contre un rival ----------------------------------------------
func propose_truce(firm_id: int) -> bool:
	var f: Dictionary = firms[firm_id]
	if f.rivalry < 20.0:
		_say("%s ne vous considère pas comme une menace : inutile de négocier." % f.name, "info")
		return false
	if not _spend(3000.0):
		return false
	f.rivalry = maxf(0.0, f.rivalry - 40.0)
	f.cooldown = day + 28
	f.intent = {}
	_say("Trêve conclue avec %s (%s) : les hostilités se calment pour un mois." % [f.name, f.leader], "good")
	return true


func comparative_campaign(firm_id: int) -> bool:
	var f: Dictionary = firms[firm_id]
	if not _spend(2500.0):
		return false
	f.reputation = maxf(0.0, f.reputation - 6.0)
	firms[PLAYER].reputation = maxf(0.0, firms[PLAYER].reputation - 1.0)
	f.rivalry = minf(100.0, f.rivalry + 15.0)
	_say("Campagne comparative contre %s : sa réputation chute, mais la rivalité s'envenime." % f.name, "event")
	return true


func file_complaint(firm_id: int) -> bool:
	var f: Dictionary = firms[firm_id]
	var war := shops_of(firm_id).any(func(s): return s.get("price_cut_until", 0) >= day)
	if not war:
		_say("Aucune pratique de prix prédateurs constatée chez %s." % f.name, "bad")
		return false
	if not study_active():
		_say("Il vous faut des preuves : commandez d'abord une étude de marché.", "bad")
		return false
	if not _spend(1000.0):
		return false
	var fine := maxf(5000.0, f.cash * 0.2)
	f.cash -= fine
	for s in shops_of(firm_id):
		s.price_cut_until = 0
	f.rivalry = minf(100.0, f.rivalry + 10.0)
	_say("Plainte accueillie : %s condamné à %s d'amende, la guerre des prix cesse." % [f.name, format_money(fine)], "good")
	return true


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

	fc_cache_day = -1
	emergency_today = {}
	_tick_events()
	_maybe_start_event()
	_update_market()
	Supply.expire(self)
	Expansion.leases(self)
	for f in rivals():
		AI.daily(self, f)
	if (day - 1) % 7 == 0:
		for f in rivals():
			AI.weekly(self, f)
		AI.rivalry(self)
		AI.mergers(self)
		_maybe_spawn_entrant()
		Contracts.refresh_offers(self)
		Decisions.weekly(self)
		Staff.refresh_candidates(self)
	Decisions.maybe_trigger(self)
	contract_offers = contract_offers.filter(func(o): return o.expires >= day)

	# Pilotage automatique des boutiques en propre ; les franchisés gèrent les leurs.
	for s in player_shops():
		if s.franchise:
			var fc: Dictionary = Market.forecast_shop(self, s, true).demand
			for pid in D.PRODUCT_ORDER:
				s.plan[pid] = int(round(fc.get(pid, 0.0) * 1.05)) if Market.carries(self, s, pid) else 0
			AI.staff(self, s)
		else:
			Autopilot.run(self, s)

	# 1. Production.
	var produced := {}
	var contract_q := {}
	var labor_need := {}
	var city_needs := {}         # ville -> {ingrédient: kg}
	for s in shops:
		var own: bool = s.firm == PLAYER and not s.franchise
		var cq: Dictionary = Contracts.qty_for(self, s.id) if own else {}
		contract_q[s.id] = cq
		var cap := capacity(s)
		var labor := planned_labor(s)
		for pid in cq:
			labor += cq[pid] * D.PRODUCTS[pid].labor
		labor_need[s.id] = labor
		var scale := 1.0 if labor <= cap or labor == 0.0 else cap / labor
		var q := {}
		for pid in D.PRODUCT_ORDER:
			var want: int = (s.plan.get(pid, 0) if Market.carries(self, s, pid) else 0) + cq.get(pid, 0)
			q[pid] = int(floor(want * scale))
			if own and q[pid] > 0:
				var city := city_of(s)
				if not city_needs.has(city):
					city_needs[city] = {}
				for ing in D.PRODUCTS[pid].recipe:
					city_needs[city][ing] = city_needs[city].get(ing, 0.0) + q[pid] * D.PRODUCTS[pid].recipe[ing]
		produced[s.id] = q

	var ing_cost := {}
	var unit_ing := {}           # ville -> {ingrédient: coût moyen du kg consommé}
	for city in city_needs:
		Supply.restock(self, city, city_needs[city])
		var costs: Dictionary = Supply.consume(self, city, city_needs[city])
		unit_ing[city] = {}
		for ing in costs:
			unit_ing[city][ing] = costs[ing] / maxf(city_needs[city][ing], 0.0001)
	for s in shops:
		var cost := 0.0
		var own: bool = s.firm == PLAYER and not s.franchise
		for pid in D.PRODUCT_ORDER:
			var n: int = produced[s.id][pid]
			if n <= 0:
				continue
			for ing in D.PRODUCTS[pid].recipe:
				var price: float = unit_ing.get(city_of(s), {}).get(ing, market[ing]) if own else market[ing]
				cost += n * D.PRODUCTS[pid].recipe[ing] * price
		var pos_mult: float = D.POSITIONS[s.position].ingredient_cost
		if own and pos_mult != 1.0:
			var extra: float = cost * (pos_mult - 1.0)
			firms[PLAYER].cash -= extra
			pending_purchases += extra
		ing_cost[s.id] = cost * pos_mult

	# Livraisons aux clients pros, prioritaires.
	var b2b := {}
	for s in own_shops():
		var delivered := {}
		for pid in contract_q[s.id]:
			delivered[pid] = mini(contract_q[s.id][pid], produced[s.id][pid])
			produced[s.id][pid] -= delivered[pid]
		var res: Dictionary = Contracts.settle(self, s, delivered)
		res.delivered = delivered
		b2b[s.id] = res

	# 2. Demande et ventes, quartier par quartier.
	district_stats = {}
	city_stats = {}
	var rep_acc := {}
	for f in firms:
		rep_acc[f.id] = [0.0, 0.0, 0.0]
	for dist in district_order:
		district_stats[dist] = {"value": 0.0, "by_firm": {}}
		var here := shops_in(dist)
		if here.is_empty():
			continue
		var res := Market.compute_district(self, dist, func(s, pid): return produced[s.id].get(pid, 0) > 0, day)
		var noise := rng.randf_range(0.9, 1.1)
		var city: String = districts[dist].city
		if not city_stats.has(city):
			city_stats[city] = {"value": 0.0, "by_firm": {}}
		for s in here:
			var r: Dictionary = res[s.id]
			var demand := {}
			var units := 0.0
			for pid in r.demand:
				var dm: float = r.demand[pid] * noise * rng.randf_range(0.94, 1.06)
				demand[pid] = int(round(dm))
				units += dm
			var service := service_capacity(s)
			var service_scale := 1.0 if units <= service else service / units
			s.service_ratio = clampf(service / maxf(units, 1.0), 0.7, 1.15)
			var sold := {}
			var retail := 0.0
			var fair_acc := 0.0
			var fair_w := 0.0
			for pid in demand:
				sold[pid] = mini(int(round(demand[pid] * service_scale)), produced[s.id].get(pid, 0))
				retail += sold[pid] * Market.effective_price(self, s, pid)
				var base: float = D.PRODUCTS[pid].base_price
				rep_acc[s.firm][0] += demand[pid] * base
				rep_acc[s.firm][1] += sold[pid] * base
				var ratio: float = s.prices[pid] / Market.anchored_ref(self, s, pid)
				rep_acc[s.firm][2] += ratio * demand[pid] * base
				fair_acc += ratio * demand[pid] * base
				fair_w += demand[pid] * base
			if s.firm == PLAYER and loyalty_card:
				retail *= 1.0 - D.LOYALTY_CARD_COST
			var fixed: float = shop_fixed_costs(s) * (1.0 if s.firm == PLAYER else diff.ai_overhead)
			var costs: float = fixed + ing_cost[s.id]
			var pro: Dictionary = b2b.get(s.id, {"revenue": 0.0, "penalty": 0.0, "delivered": {}})
			var revenue: float = retail + pro.revenue - pro.penalty
			var profit: float = revenue - costs
			s.last = {"demand": demand, "produced": produced[s.id], "sold": sold, "revenue": revenue,
				"retail": retail, "b2b": pro.revenue, "penalty": pro.penalty, "delivered": pro.delivered,
				"costs": costs, "profit": profit, "segments": r.segments,
				"service_lost": int(maxf(0.0, units - service))}
			s.profit_hist.append(profit)
			if s.profit_hist.size() > 28:
				s.profit_hist.pop_front()
			_update_loyalty(s, demand, sold, fair_acc / maxf(fair_w, 1.0))
			Staff.daily(self, s, labor_need[s.id] / maxf(capacity(s), 1.0), units / maxf(service, 1.0))
			var st: Dictionary = district_stats[dist]
			st.value += retail
			st.by_firm[s.firm] = st.by_firm.get(s.firm, 0.0) + retail
			var cs: Dictionary = city_stats[city]
			cs.value += retail
			cs.by_firm[s.firm] = cs.by_firm.get(s.firm, 0.0) + retail

	# 3. Comptes.
	var p_revenue := 0.0
	var p_salaries := 0.0
	var p_rent := 0.0
	var royalties := 0.0
	for s in player_shops():
		if s.franchise:
			royalties += s.last.get("revenue", 0.0) * D.FRANCHISE_ROYALTY
			continue
		p_revenue += s.last.get("revenue", 0.0)
		p_rent += shop_rent(s)
		p_salaries += shop_fixed_costs(s) - shop_rent(s)
	var interest := loan * D.LOAN_DAILY_RATE
	var hq := _hq_cost(PLAYER)
	var lab_cost := labs.size() * D.LAB_DAILY
	firms[PLAYER].cash += p_revenue + royalties - p_salaries - p_rent - marketing - interest - hq - lab_cost
	# Résultat d'exploitation : marge des boutiques (ingrédients consommés, pas achetés) et redevances,
	# moins les frais de structure. Les achats de stock et les investissements n'en font pas partie.
	var shop_result := 0.0
	for s in own_shops():
		shop_result += s.last.get("profit", 0.0)
	var p_profit := shop_result + royalties - marketing - interest - hq - lab_cost
	var cashflow := p_revenue + royalties - p_salaries - p_rent - marketing - interest - hq - lab_cost \
		- pending_purchases - pending_fees
	if not royalty.is_empty() and day <= royalty.until and p_profit > 0.0:
		var share_paid: float = p_profit * royalty.rate
		firms[PLAYER].cash -= share_paid
		p_profit -= share_paid
	stats.total_revenue = stats.get("total_revenue", 0.0) + p_revenue + royalties
	for f in rivals():
		var fp := -_hq_cost(f.id)
		for s in shops_of(f.id):
			fp += s.last.get("profit", 0.0)
		f.profit_hist.append(fp)
		if f.profit_hist.size() > 28:
			f.profit_hist.pop_front()
		if fp > 0.0:
			fp *= 1.0 - D.AI_DIVIDENDS
		f.cash += fp
	firms[PLAYER].profit_hist.append(p_profit)
	if firms[PLAYER].profit_hist.size() > 28:
		firms[PLAYER].profit_hist.pop_front()

	# 4. Réputation des enseignes.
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
			# Des franchisés médiocres abîment la marque, au prorata de leur poids dans le réseau.
			var outlets := player_shops()
			var bad := 0.0
			for s in outlets:
				if s.franchise:
					bad += maxf(0.0, 0.9 - s.franchise_q)
			delta -= 2.0 * bad / maxf(1.0, outlets.size())
			stats.rep_unmet = unmet
			stats.rep_fair = fairness
			for ev in active_events:
				if ev.days_left == ev.def.days:
					delta += ev.def.get("reputation", 0.0)
			p_rep_delta = delta
		else:
			delta = clampf(delta, -1.0, 0.6) + 0.02 * (55.0 - f.reputation) / 10.0
		f.reputation = clampf(f.reputation + delta, 0.0, 100.0)

	# 5. Parts de marché.
	var hs: Dictionary = city_stats.get(D.HOME_CITY, {"value": 0.0, "by_firm": {}})
	city_share = hs.by_firm.get(PLAYER, 0.0) / hs.value if hs.value > 0.0 else 0.0
	var wv := 0.0
	var wp := 0.0
	var nv := 0.0
	var np := 0.0
	var home_country: String = D.CITIES[D.HOME_CITY].country
	for c in city_stats:
		wv += city_stats[c].value
		wp += city_stats[c].by_firm.get(PLAYER, 0.0)
		if D.CITIES[c].country == home_country:
			nv += city_stats[c].value
			np += city_stats[c].by_firm.get(PLAYER, 0.0)
	world_share = wp / wv if wv > 0.0 else 0.0
	country_share = np / nv if nv > 0.0 else 0.0

	last_report = {"day": day, "revenue": p_revenue + royalties, "royalties": royalties, "salaries": p_salaries,
		"rent": p_rent, "marketing": marketing, "interest": interest, "hq": hq + lab_cost,
		"ingredients": pending_purchases, "fees": pending_fees, "profit": p_profit, "cashflow": cashflow, "rep_delta": p_rep_delta,
		"share": city_share}
	pending_purchases = 0.0
	pending_fees = 0.0
	emergency_last = emergency_today.duplicate()

	# 6. Régulation, faillites, progression.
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
	Expansion.update_tier(self)
	_check_end()
	stats.max_share = maxf(stats.get("max_share", 0.0), city_share)
	stats.max_value = maxf(stats.get("max_value", 0.0), company_value())
	stats.max_shops = maxi(stats.get("max_shops", 0), player_shops().size())
	Progress.update_missions(self)
	Progress.update_ui(self)
	day += 1
	return last_report


func _update_loyalty(s: Dictionary, demand: Dictionary, sold: Dictionary, fairness: float) -> void:
	var want := 0.0
	var got := 0.0
	for pid in demand:
		want += demand[pid] * D.PRODUCTS[pid].base_price
		got += sold.get(pid, 0) * D.PRODUCTS[pid].base_price
	var fulfil := got / want if want > 0.0 else 1.0
	var q := Market.shop_quality(self, s)
	var delta := 0.003 * (fulfil - 0.8) / 0.2 + 0.002 * (q - 1.0) - 0.005 * maxf(0.0, fairness - 1.15)
	if s.firm == PLAYER and loyalty_card:
		delta = delta * 1.6 if delta > 0.0 else delta * 0.6
	s.loyalty = clampf(s.loyalty + delta - 0.0015 * s.loyalty, 0.0, 0.6)


func _bankrupt(f: Dictionary) -> void:
	f.alive = false
	var relevant: bool = shops_of(f.id).any(func(x): return city_of(x) in player_cities())
	if relevant:
		_stat("rivals_bankrupt")
		notify("Faillite d'un concurrent", f.name, "event")
	var gone := shops_of(f.id)
	for s in gone:
		shops.erase(s)
	if relevant:
		_say("Faillite de %s : %d boutique(s) ferment." % [f.name, gone.size()], "event")


func _regulator_check() -> void:
	for city in city_stats:
		var cs: Dictionary = city_stats[city]
		if cs.value <= 0.0:
			continue
		var share: float = cs.by_firm.get(PLAYER, 0.0) / cs.value
		if share < 0.45 or rng.randf() > (share - 0.45) * 1.6:
			continue
		var acc := 0.0
		var weight := 0.0
		var revenue28 := 0.0
		for s in player_shops():
			if city_of(s) != city:
				continue
			revenue28 += s.last.get("retail", 0.0) * 28.0
			for pid in s.last.get("sold", {}):
				var w: float = s.last.sold[pid] * D.PRODUCTS[pid].base_price
				acc += s.prices[pid] / Market.anchored_ref(self, s, pid) * w
				weight += w
		var ratio := acc / maxf(weight, 1.0)
		if ratio > 1.2:
			var fine := revenue28 * 0.08 * (share / 0.5)
			firms[PLAYER].cash -= fine
			pending_fees += fine
			firms[PLAYER].reputation = maxf(0.0, firms[PLAYER].reputation - 6.0)
			_say("Autorité de la concurrence (%s) : abus de position dominante. Amende : %s, −6 réputation." \
				% [D.CITIES[city].name, format_money(fine)], "bad")
			notify("Amende de l'Autorité", "%s · %s" % [D.CITIES[city].name, format_money(fine)], "bad")
		else:
			_say("Enquête de l'Autorité de la concurrence à %s close sans suite." % D.CITIES[city].name, "info")


func _maybe_spawn_entrant() -> void:
	## De nouveaux concurrents arrivent là où le joueur est seul et cher, ou dans les quartiers vides
	## des villes où il est présent.
	for dist in district_order:
		var city: String = districts[dist].city
		if not city in player_cities():
			continue
		var here := shops_in(dist)
		var mine: Array = here.filter(func(s): return s.firm == PLAYER)
		var theirs := here.size() - mine.size()
		var tempting := false
		if here.is_empty():
			tempting = true
		elif not mine.is_empty() and theirs == 0:
			var ratio := 0.0
			for pid in ["baguette", "croissant"]:
				ratio += mine[0].prices[pid] / Market.anchored_ref(self, mine[0], pid) / 2.0
			tempting = ratio > 1.1 or firms[PLAYER].reputation < 40.0
		entrant_watch[dist] = entrant_watch.get(dist, 0) + 1 if tempting else 0
		var site := free_site(dist)
		if entrant_watch[dist] >= 3 and site >= 0 and rng.randf() < 0.3:
			entrant_watch[dist] = 0
			var name := _entrant_name()
			var f := _add_firm(name, "independant", 15000.0, 45.0,
				D.ENTRANT_LEADERS[rng.randi() % D.ENTRANT_LEADERS.size()], D.CITIES[city].country)
			var s := _open_shop_for(f.id, dist, site)
			AI.plan_production(self, s)
			AI.staff(self, s)
			_say("Nouvel entrant : %s ouvre dans le quartier %s." % [name, district_label(dist)], "event")
			return


func _entrant_name() -> String:
	var free: Array = D.ENTRANT_NAMES.filter(func(n): return not n in used_entrant_names)
	var name: String = free[rng.randi() % free.size()] if free.size() > 0 else "Nouvelle fournée %d" % day
	used_entrant_names.append(name)
	return name


# --- Événements -------------------------------------------------------------
func _tick_events() -> void:
	var still: Array = []
	for ev in active_events:
		ev.days_left -= 1
		if ev.days_left > 0:
			still.append(ev)
	active_events = still


func _maybe_start_event() -> void:
	if day < 5 or active_events.size() >= 4 or rng.randf() > 0.18:
		return
	var total := 0
	for def in D.EVENTS:
		total += def.weight
	var pick := rng.randi_range(1, total)
	for def in D.EVENTS:
		pick -= def.weight
		if pick > 0:
			continue
		for ev in active_events:
			if ev.def.id == def.id:
				return
		start_event(def)
		return


func start_event(def: Dictionary) -> void:
	var ev := {"def": def, "days_left": def.days, "district": "", "city": "", "shop": -1}
	var where := ""
	var cities := player_cities()
	match def.scope:
		"district":
			var pool: Array = district_order.filter(func(d): return districts[d].city in cities)
			ev.district = pool[rng.randi() % pool.size()]
			ev.city = districts[ev.district].city
			where = district_label(ev.district)
		"city":
			ev.city = cities[rng.randi() % cities.size()]
			where = D.CITIES[ev.city].name
		"player":
			var mine := own_shops()
			if mine.is_empty():
				return
			var s: Dictionary = mine[rng.randi() % mine.size()]
			ev.shop = s.id
			ev.district = s.district
			where = shop_label(s)
			if def.has("loyalty"):
				s.loyalty = minf(0.6, s.loyalty + def.loyalty)
			if def.id == "critique":
				_stat("critiques")
	active_events.append(ev)
	_say(def.text % where if "%s" in def.text else def.text, def.kind)
	if def.id == "inspection":
		if rng.randf() < 0.5 + firms[PLAYER].reputation / 200.0:
			firms[PLAYER].reputation = minf(100.0, firms[PLAYER].reputation + 3.0)
			_say("Inspection réussie : +3 réputation.", "good")
		else:
			firms[PLAYER].cash -= 400.0
			pending_fees += 400.0
			firms[PLAYER].reputation = maxf(0.0, firms[PLAYER].reputation - 5.0)
			_say("Inspection ratée : amende de 400 € et −5 réputation.", "bad")


func active_event_labels() -> Array:
	var out: Array = []
	for ev in active_events:
		var label: String = ev.def.name
		if ev.district != "":
			label += " · " + districts[ev.district].name
		elif ev.city != "":
			label += " · " + D.CITIES[ev.city].name
		out.append("%s (%dj)" % [label, ev.days_left])
	return out


func _update_market() -> void:
	var m := modifiers("")
	for ing in D.INGREDIENT_ORDER:
		var def: Dictionary = D.INGREDIENTS[ing]
		var target: float = def.base * m.ingredient.get(ing, 1.0)
		var p: float = market[ing]
		p += (target - p) * 0.15 + def.base * def.vol * rng.randfn(0.0, 1.0)
		market[ing] = clampf(p, def.base * 0.5, def.base * 3.0)


func _estimate_shares() -> void:
	## Estimation des parts de marché (avant le premier jour et après un rachat).
	district_stats = {}
	city_stats = {}
	for dist in district_order:
		district_stats[dist] = {"value": 0.0, "by_firm": {}}
		if shops_in(dist).is_empty():
			continue
		var res := Market.compute_district(self, dist, func(s, pid): return Market.carries(self, s, pid), day)
		var city: String = districts[dist].city
		if not city_stats.has(city):
			city_stats[city] = {"value": 0.0, "by_firm": {}}
		for s in shops_in(dist):
			var v := 0.0
			for pid in res[s.id].demand:
				v += res[s.id].demand[pid] * s.prices[pid]
			district_stats[dist].value += v
			district_stats[dist].by_firm[s.firm] = district_stats[dist].by_firm.get(s.firm, 0.0) + v
			city_stats[city].value += v
			city_stats[city].by_firm[s.firm] = city_stats[city].by_firm.get(s.firm, 0.0) + v
	var hs: Dictionary = city_stats.get(D.HOME_CITY, {"value": 0.0, "by_firm": {}})
	city_share = hs.by_firm.get(PLAYER, 0.0) / hs.value if hs.value > 0.0 else 0.0
	var nv := 0.0
	var np := 0.0
	for c in city_stats:
		if D.CITIES[c].country == D.CITIES[D.HOME_CITY].country:
			nv += city_stats[c].value
			np += city_stats[c].by_firm.get(PLAYER, 0.0)
	country_share = np / nv if nv > 0.0 else 0.0


func share_in_city(city: String, firm_id: int = PLAYER) -> float:
	var cs: Dictionary = city_stats.get(city, {})
	var v: float = cs.get("value", 0.0)
	return cs.get("by_firm", {}).get(firm_id, 0.0) / v if v > 0.0 else 0.0


func share_in_district(dist: String, firm_id: int = PLAYER) -> float:
	var st: Dictionary = district_stats.get(dist, {})
	var v: float = st.get("value", 0.0)
	return st.get("by_firm", {}).get(firm_id, 0.0) / v if v > 0.0 else 0.0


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
	share_days = share_days + 1 if country_share >= D.GOAL_SHARE else 0
	var had: bool = victories.values().has(true)
	if not victories.fortune and company_value() >= D.GOAL_VALUE:
		victories.fortune = true
		_say("Victoire « Fortune » : votre entreprise vaut plus de %s !" % format_money(D.GOAL_VALUE), "good")
	if not victories.domination and share_days >= D.GOAL_SHARE_DAYS:
		victories.domination = true
		_say("Victoire « Domination » : %d %% du marché national pendant %d jours !" \
			% [int(D.GOAL_SHARE * 100), D.GOAL_SHARE_DAYS], "good")
	if not victories.monopole and not shops_in_city(D.HOME_CITY).any(func(s): return s.firm != PLAYER):
		victories.monopole = true
		_say("Victoire « Monopole » : plus aucun concurrent à %s." % D.CITIES[D.HOME_CITY].name, "good")
	if not victories.empire and tier >= D.TIERS.size() - 1:
		victories.empire = true
		_say("Victoire « Empire » : %s est devenu un empire mondial de la boulangerie !" % company_name, "good")
	if not had and victories.values().has(true):
		stats.first_victory_day = day


# ============================================================================
# Fabrication
# ============================================================================
func _add_firm(name: String, personality: String, money: float, rep: float, leader: String = "", country: String = "france") -> Dictionary:
	var f := {"id": firms.size(), "name": name, "leader": leader, "personality": personality, "cash": money,
		"reputation": rep, "alive": true, "color": FIRM_COLORS[firms.size() % FIRM_COLORS.size()],
		"profit_hist": [], "country": country, "rivalry": 0.0, "intent": {}, "cooldown": 0}
	firms.append(f)
	return f


func _open_shop_for(firm_id: int, dist_id: String, site: int) -> Dictionary:
	var pers: Dictionary = D.PERSONALITIES.get(firms[firm_id].personality, {})
	var s := {"id": next_shop_id, "firm": firm_id, "district": dist_id, "site": site, "level": 0, "oven": 0,
		"position": pers.get("position", "traditionnel"), "catalog": [], "prices": {}, "plan": {},
		"staff": [], "ai_staff": {"bakers": 1, "sellers": 1}, "loyalty": 0.1 if firm_id != PLAYER else 0.0,
		"lease_end": day + D.LEASE_DAYS, "rent_factor": 1.0, "franchise": false, "franchise_q": 1.0,
		"service_ratio": 1.0, "last": {}, "profit_hist": [], "opened": day}
	next_shop_id += 1
	for pid in D.PRODUCT_ORDER:
		s.prices[pid] = D.PRODUCTS[pid].base_price
		s.plan[pid] = 0
	if firm_id == PLAYER:
		s.catalog = brand_catalog.filter(func(p): return unlocked[p]).slice(0, D.SHOP_LEVELS[0].slots)
		s.position = brand_position
		for pid in D.PRODUCT_ORDER:
			s.prices[pid] = snappedf(Market.anchored_ref(self, s, pid), 0.05 if D.PRODUCTS[pid].base_price < 5 else 0.5)
	else:
		s.catalog = pers.catalog.slice(0, D.SHOP_LEVELS[0].slots + 1)
		AI.set_prices(self, s, true)
	shops.append(s)
	return s


func _say(text: String, kind: String) -> void:
	message.emit(text, kind)


func notify(title: String, text: String, kind: String) -> void:
	notified.emit(title, text, kind)


func say_about(dist_or_city: String, text: String, kind: String) -> void:
	## Journalise un fait concernant un concurrent seulement s'il touche une ville où vous êtes.
	var city: String = districts[dist_or_city].city if districts.has(dist_or_city) else dist_or_city
	if city in player_cities():
		_say(text, kind)


func _stat(key: String, amount: int = 1) -> void:
	stats[key] = stats.get(key, 0) + amount


func queue_decision(dec: Dictionary) -> void:
	decision_queue.append(dec)


func queue_decision_lease(shop: Dictionary) -> void:
	Decisions.lease_outbid(self, shop)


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
	var wins: int = victories.values().filter(func(v): return v).size()
	var base: float = maxf(0.0, company_value()) / 2000.0 + stats.get("max_share", city_share) * 800.0 \
		+ firms[PLAYER].reputation * 3.0 + wins * 600.0 + tier * 500.0 + stats.get("contracts", 0) * 15.0
	var speed := clampf(1.5 - day / 1500.0, 0.6, 1.5)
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
const SAVE_FIELDS := ["day", "firms", "shops", "next_shop_id", "next_employee_id", "market", "district_stats",
	"city_stats", "city_share", "world_share", "country_share", "entrant_watch", "used_entrant_names", "company_name",
	"difficulty", "tier", "training", "marketing", "loan", "unlocked", "loyalty_card", "labs", "brand_position",
	"brand_catalog", "warehouses", "supplier_choice", "supplier_blocked", "auto_buy", "cover_days", "candidates",
	"study_until", "share_days", "victories", "negative_days", "game_over", "history_cash", "history_profit",
	"history_share", "last_report", "mission_index", "stats", "contracts", "contract_offers", "next_contract_id",
	"pending_decision", "decision_queue", "next_decision_day", "last_decision", "salary_mult", "flour_fixed",
	"strike_until", "apprentices_until", "boost", "royalty", "cartel", "ui_unlocked"]


func to_dict() -> Dictionary:
	var d := {"version": 4}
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
	if d.get("version", 0) != 4:
		return false
	if not d.has("ui_unlocked"):
		for k in ui_unlocked:
			ui_unlocked[k] = true
	for f in SAVE_FIELDS:
		if d.has(f):
			set(f, d[f])
	diff = C.DIFFICULTIES.get(difficulty, C.DIFFICULTIES.normal)
	active_events = []
	for e in d.get("events", []):
		var defs: Array = D.EVENTS.filter(func(x): return x.id == e.def)
		if defs.size() > 0:
			var ev: Dictionary = e.duplicate()
			ev.def = defs[0]
			active_events.append(ev)
	return true
