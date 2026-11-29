extends RefCounted
## Pilotage automatique d'une boutique : il gère le quotidien (production, équipe, prix,
## entretien de la vitrine) pour que le joueur se concentre sur la stratégie.
## Il est volontairement « correct sans plus » : il ne choisit ni le positionnement,
## ni les recettes, ni les ouvertures, et ne recompose pas une vitrine qui fonctionne.

const D := preload("res://scripts/data.gd")
const Market := preload("res://scripts/market.gd")
const Staff := preload("res://scripts/staff.gd")
const Contracts := preload("res://scripts/contracts.gd")

const DEFAULT := {"production": true, "staff": true, "prices": true, "vitrine": true}


static func flags(shop: Dictionary) -> Dictionary:
	if not shop.has("auto"):
		shop.auto = DEFAULT.duplicate()
	return shop.auto


static func run(sim, shop: Dictionary) -> void:
	if shop.firm != 0 or shop.franchise:
		return
	var a := flags(shop)
	if a.vitrine:
		_vitrine(sim, shop)
	if a.prices:
		_prices(sim, shop)
	if a.production:
		var fc: Dictionary = Market.forecast_shop(sim, shop, true).demand
		var margin: float = 1.08 if Staff.has_role(shop, "gerant") else 1.1
		for pid in D.PRODUCT_ORDER:
			shop.plan[pid] = int(round(fc.get(pid, 0.0) * margin)) if Market.carries(sim, shop, pid) else 0
	if a.staff and (sim.day % 3 == 0):
		_staff(sim, shop)


static func _prices(sim, shop: Dictionary) -> void:
	run_prices(sim, shop)


static func run_prices(sim, shop: Dictionary) -> void:
	## Prix = prix jugé normal pour le positionnement × (1 + politique de prix de la boutique).
	var policy: float = shop.get("price_policy", 0.0)
	for pid in D.PRODUCT_ORDER:
		var step := 0.05 if D.PRODUCTS[pid].base_price < 5 else 0.5
		shop.prices[pid] = snappedf(Market.anchored_ref(sim, shop, pid) * (1.0 + policy), step)


static func _vitrine(sim, shop: Dictionary) -> void:
	## Retire les produits hors saison et comble les places libres avec les recettes les plus
	## populaires auprès de la clientèle du quartier.
	for pid in shop.catalog.duplicate():
		if not Market.available(sim, pid):
			shop.catalog.erase(pid)
			shop.plan[pid] = 0
	if shop.catalog.size() >= sim.slots(shop):
		return
	var mix: Dictionary = D.ARCHETYPES[sim.districts[shop.district].archetype].mix
	var options: Array = D.PRODUCT_ORDER.filter(func(p): return sim.unlocked[p] and Market.available(sim, p) and not p in shop.catalog)
	options.sort_custom(func(x, y): return _appeal(mix, x) > _appeal(mix, y))
	for pid in options:
		if shop.catalog.size() >= sim.slots(shop):
			break
		shop.catalog.append(pid)


static func _appeal(mix: Dictionary, pid: String) -> float:
	var p: Dictionary = D.PRODUCTS[pid]
	var a := 0.0
	for seg in mix:
		a += mix[seg] * p.appeal.get(seg, 1.0)
	return a * p.rate * p.base_price


static func _staff(sim, shop: Dictionary) -> void:
	## Effectifs calés sur la charge MOYENNE (moyenne glissante), pas sur les pics du week-end.
	var city: String = sim.city_of(shop)
	var need_prod: float = sim.planned_labor(shop) + Contracts.contract_labor(sim, shop.id)
	var units := 0.0
	for pid in shop.catalog:
		units += shop.plan.get(pid, 0)
	shop.need_prod_avg = lerpf(shop.get("need_prod_avg", need_prod), need_prod, 0.25)
	shop.need_units_avg = lerpf(shop.get("need_units_avg", units), units, 0.25)
	var np: float = shop.need_prod_avg
	var nu: float = shop.need_units_avg
	var roles: Array = []
	if sim.capacity(shop) < np * 1.02:
		roles.append("boulanger")
	if sim.service_capacity(shop) < nu * 1.02:
		roles.append("vendeur")
	for role in roles:
		var best: Dictionary = {}
		for c in sim.candidates:
			if c.city == city and c.role == role and (best.is_empty() or c.skill / c.salary > best.skill / best.salary):
				best = c
		if not best.is_empty() and sim.cash() > 1500.0:
			Staff.hire(sim, best.id, shop)
	# Sureffectif durable : on se sépare du moins efficace (boulangers comme vendeurs).
	var lab: float = 1.3 if sim.labs.get(city, false) else 1.0
	var per_baker: float = D.ROLES.boulanger.output * D.OVEN_LEVELS[shop.oven].mult * lab
	if sim.capacity(shop) - per_baker > np * 1.2 and Staff.count(shop, "boulanger") > 1:
		_fire_worst(sim, shop, "boulanger")
	elif sim.service_capacity(shop) - D.ROLES.vendeur.output > nu * 1.2 and Staff.count(shop, "vendeur") > 1:
		_fire_worst(sim, shop, "vendeur")
	# Moral : augmentation de ceux qui sont au bord du départ.
	for e in shop.staff:
		var pay: float = e.salary / Staff.expected_salary(e.role, e.skill)
		if e.morale < 32.0 and pay < 1.2 and e.fatigue < 50.0 and sim.cash() > 3000.0:
			Staff.give_raise(sim, e.id)


static func _fire_worst(sim, shop: Dictionary, role: String) -> void:
	var worst: Dictionary = {}
	for e in shop.staff:
		if e.role == role and (worst.is_empty() or e.skill / e.salary < worst.skill / worst.salary):
			worst = e
	if not worst.is_empty():
		Staff.fire(sim, worst.id)
