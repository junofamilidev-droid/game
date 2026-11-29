extends RefCounted
## Stratégies automatiques utilisées par les tests d'équilibrage.
##  - "naive"  : l'ancienne recette gagnante (prix de référence, catalogue par défaut,
##               positionnement traditionnel partout, embauches au plus juste).
##  - "expert" : adapte vitrine et positionnement à la clientèle de chaque quartier, recrute
##               des chefs, construit des laboratoires, franchise et s'étend à l'international.

const D := preload("res://scripts/data.gd")
const Market := preload("res://scripts/market.gd")
const Staff := preload("res://scripts/staff.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Expansion := preload("res://scripts/expansion.gd")


static func turn(sim, strategy: String = "expert") -> void:
	var expert := strategy == "expert"
	if not sim.pending_decision.is_empty():
		var opts: Array = sim.pending_decision.options
		sim.resolve_decision(1 if sim.pending_decision.id == "entente" else 0)
	_recipes(sim, expert)
	for s in sim.own_shops():
		s.auto = {"production": false, "staff": false, "prices": false, "vitrine": false}
		if expert:
			_tune_shop(sim, s)
		else:
			for pid in sim.unlocked:
				if sim.unlocked[pid] and Market.available(sim, pid) and s.catalog.size() < sim.slots(s):
					sim.add_product(s, pid)
		var fc: Dictionary = Market.forecast_shop(sim, s).demand
		for pid in D.PRODUCT_ORDER:
			var step := 0.05 if D.PRODUCTS[pid].base_price < 5 else 0.5
			sim.set_price(s, pid, snappedf(Market.anchored_ref(sim, s, pid), step))
			if pid in s.catalog:
				sim.set_plan(s, pid, int(ceil(fc.get(pid, 0.0) * 1.08)))
		_staff(sim, s, expert)
		if s.level + 1 < D.SHOP_LEVELS.size() and sim._avg(s.profit_hist) > 120.0 and sim.cash() > D.SHOP_LEVELS[s.level + 1].cost * 2.5:
			sim.upgrade_shop(s)
		if s.oven + 1 < D.OVEN_LEVELS.size() and Staff.count(s, "boulanger") >= 3 and sim.cash() > D.OVEN_LEVELS[s.oven + 1].cost * 2.0:
			sim.upgrade_oven(s)
	for o in sim.contract_offers.duplicate():
		var shop: Dictionary = Contracts.best_shop(sim, o)
		if not shop.is_empty() and sim.contracts.size() < Contracts.max_contracts(sim) \
				and Contracts.spare_capacity(sim, shop) > o.qty * D.PRODUCTS[o.pid].labor * 1.2:
			sim.accept_contract(o.id)
	sim.set_marketing(clampf(sim.cash() / 300.0, 0.0, 60.0 * sim.player_shops().size()))
	if expert:
		_company(sim)
	_expand(sim, expert)


# --- Boutique ---------------------------------------------------------------
static func _product_score(sim, dist: String, position: String, pid: String) -> float:
	var mix: Dictionary = D.ARCHETYPES[sim.districts[dist].archetype].mix
	var p: Dictionary = D.PRODUCTS[pid]
	var appeal := 0.0
	for seg in mix:
		appeal += mix[seg] * p.appeal.get(seg, 1.0) * D.SEGMENTS[seg].fit[position]
	var price: float = p.base_price * D.POSITIONS[position].price_anchor
	var margin: float = price - p.labor * 0.35 - price * 0.2
	return appeal * p.rate * maxf(margin, 0.05)


static func best_catalog(sim, dist: String, position: String, n: int) -> Array:
	var list: Array = D.PRODUCT_ORDER.filter(func(p): return sim.unlocked[p] and Market.available(sim, p))
	list.sort_custom(func(a, b): return _product_score(sim, dist, position, a) > _product_score(sim, dist, position, b))
	return list.slice(0, n)


static func best_position(sim, dist: String) -> String:
	var mix: Dictionary = D.ARCHETYPES[sim.districts[dist].archetype].mix
	var best := "traditionnel"
	var best_v := 0.0
	for pos in D.POSITION_ORDER:
		var v := 0.0
		for seg in mix:
			v += mix[seg] * D.SEGMENTS[seg].fit[pos] * D.POSITIONS[pos].price_anchor * pow(D.POSITIONS[pos].quality, D.SEGMENTS[seg].quality_w) \
				/ pow(D.POSITIONS[pos].price_anchor, D.SEGMENTS[seg].price_sens * 0.5)
		if v > best_v:
			best_v = v
			best = pos
	return best


static func _tune_shop(sim, s: Dictionary) -> void:
	var pos := best_position(sim, s.district)
	if pos != s.position and sim.cash() > sim.reposition_cost(s) * 3.0:
		sim.set_position(s, pos)
	var want := best_catalog(sim, s.district, s.position, sim.slots(s))
	for pid in s.catalog.duplicate():
		if not pid in want:
			sim.remove_product(s, pid)
	for pid in want:
		sim.add_product(s, pid)


static func _staff(sim, s: Dictionary, expert: bool) -> void:
	var city: String = sim.city_of(s)
	var lab: float = D.LAB_EFFICIENCY if sim.labs.get(city, false) else 1.0
	var need_prod: float = sim.planned_labor(s) + Contracts.contract_labor(sim, s.id)
	var have_prod: float = sim.capacity(s)
	var units := 0
	for pid in s.catalog:
		units += s.plan.get(pid, 0)
	var roles: Array = []
	if have_prod < need_prod * 0.95:
		roles.append("boulanger")
	if sim.service_capacity(s) < units * 0.95:
		roles.append("vendeur")
	if expert and not Staff.has_role(s, "chef") and sim.cash() > 15000.0:
		roles.append("chef")
	if expert and not Staff.has_role(s, "gerant") and sim.own_shops().size() >= 4 and sim.cash() > 20000.0:
		roles.append("gerant")
	for role in roles:
		var best: Dictionary = {}
		for c in sim.candidates:
			if c.city == city and c.role == role and (best.is_empty() or c.skill > best.skill):
				best = c
		if not best.is_empty() and sim.cash() > 2000.0:
			Staff.hire(sim, best.id, s)
	# Effectifs en trop
	var per_baker: float = D.ROLES.boulanger.output * D.OVEN_LEVELS[s.oven].mult * lab
	if have_prod - per_baker > need_prod * 1.3 and Staff.count(s, "boulanger") > 1:
		var worst: Dictionary = {}
		for e in s.staff:
			if e.role == "boulanger" and (worst.is_empty() or e.skill < worst.skill):
				worst = e
		Staff.fire(sim, worst.id)
	if expert:
		for e in s.staff:
			if e.morale < 40.0 and sim.cash() > 5000.0:
				Staff.give_raise(sim, e.id)


# --- Entreprise -------------------------------------------------------------
static func _recipes(sim, expert: bool) -> void:
	for pid in D.PRODUCT_ORDER:
		if not sim.unlocked[pid] and sim.cash() > D.PRODUCTS[pid].unlock * 2.5:
			if expert or D.PRODUCTS[pid].season < 0:
				sim.unlock_product(pid)
				return


static func _company(sim) -> void:
	if sim.has_unlock("loyalty") and not sim.loyalty_card:
		sim.set_loyalty_card(true)
	if sim.training + 1 < D.TRAINING_LEVELS.size() and sim.cash() > D.TRAINING_LEVELS[sim.training + 1].cost * 3.0:
		sim.upgrade_training()
	for city in sim.player_cities():
		if Expansion.can_build_lab(sim, city) == "" and sim.cash() > D.LAB_COST * 1.6:
			sim.build_lab(city)
	if sim.study_until < sim.day and sim.cash() > 30000.0 and sim.day % 56 == 0:
		sim.commission_study()
	for f in sim.rivals():
		if f.rivalry > 70.0 and sim.cash() > 15000.0:
			sim.propose_truce(f.id)


static func _expand(sim, expert: bool) -> void:
	if sim.day % 7 != 3:
		return
	var best_d := ""
	var best_site := -1
	var best_v := 0.0
	var best_cost := 0.0
	var ref: Dictionary = sim.own_shops()[0]
	for dist in sim.district_order:
		if Expansion.can_enter(sim, dist) != "":
			continue
		var site: int = sim.free_site(dist)
		if site < 0:
			continue
		if not expert and sim.districts[dist].city != D.HOME_CITY and sim.own_shops().size() < 6:
			continue
		var pos: String = best_position(sim, dist) if expert else "traditionnel"
		var cat: Array = best_catalog(sim, dist, pos, 4) if expert else sim.brand_catalog
		var prices := {}
		for pid in D.PRODUCT_ORDER:
			prices[pid] = Market.ref_price(sim, pid, dist) * D.POSITIONS[pos].price_anchor
		var pot: Dictionary = Market.potential(sim, dist, site, pos, cat, prices)
		var cost: float = Expansion.open_cost(sim, dist, site)
		var v: float = pot.revenue / maxf(cost, 1.0)
		if v > best_v:
			best_v = v
			best_d = dist
			best_site = site
			best_cost = cost
	if best_d != "" and sim.cash() > best_cost * 2.2 + 5000.0:
		var s: Dictionary = sim.open_shop(best_d, best_site)
		if expert and not s.is_empty():
			_tune_shop(sim, s)
	elif expert and sim.cash() > 60000.0:
		# Plus d'emplacement libre : racheter une boutique, de préférence dans une ville nouvelle.
		var target: Dictionary = {}
		var tv := INF
		for sh in sim.shops:
			if sh.firm == 0 or Expansion.can_enter(sim, sh.district) != "" or sim.antitrust_block(sh.district) != "":
				continue
			var price: float = sim.shop_price(sh)
			if sim.city_of(sh) in sim.player_cities():
				price *= 2.0
			if price < tv and price * 1.5 < sim.cash():
				tv = price
				target = sh
		if not target.is_empty() and sim.buy_shop(target):
			_tune_shop(sim, target)
	# Franchises (experte uniquement)
	if expert and sim.has_unlock("franchise"):
		for dist in sim.district_order:
			if Expansion.can_enter(sim, dist) != "":
				continue
			var site: int = sim.free_site(dist)
			if site < 0:
				continue
			var cost: float = Expansion.open_cost(sim, dist, site, true)
			if sim.cash() > cost * 1.5 + 10000.0:
				if not sim.open_franchise(dist, site).is_empty():
					return
