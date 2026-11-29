extends RefCounted
## Modèle de demande : chaque quartier compte quatre types de clients. Pour chaque produit,
## chaque type de clients répartit ses achats entre les boutiques qui le proposent selon leur
## attractivité (prix ancré sur le positionnement, qualité, cadre, choix, fidélité, emplacement…).

const D := preload("res://scripts/data.gd")
const Staff := preload("res://scripts/staff.gd")
const Supply := preload("res://scripts/supply.gd")


static func ref_price(sim, pid: String, dist_id: String) -> float:
	return D.PRODUCTS[pid].base_price * pow(sim.districts[dist_id].wealth, 0.6)


static func anchored_ref(sim, shop: Dictionary, pid: String) -> float:
	return ref_price(sim, pid, shop.district) * D.POSITIONS[shop.position].price_anchor


static func available(sim, pid: String) -> bool:
	var s: int = D.PRODUCTS[pid].season
	return s < 0 or s == sim.season_index()


static func carries(sim, shop: Dictionary, pid: String) -> bool:
	return pid in shop.catalog and available(sim, pid)


static func firm_quality(sim, firm_id: int) -> float:
	if firm_id == 0:
		return 1.0 + D.TRAINING_LEVELS[sim.training].quality
	return D.PERSONALITIES[sim.firms[firm_id].personality].quality


static func quality(sim, shop: Dictionary, pid: String) -> float:
	var q: float = firm_quality(sim, shop.firm) * D.POSITIONS[shop.position].quality * Staff.quality_bonus(shop)
	if shop.firm == 0:
		q *= Supply.product_quality(sim, pid)
		if shop.franchise:
			q *= shop.franchise_q
	return q


static func shop_quality(sim, shop: Dictionary) -> float:
	## Qualité moyenne de la vitrine (pour l'affichage).
	var list: Array = shop.catalog.filter(func(p): return available(sim, p))
	if list.is_empty():
		return quality(sim, shop, "baguette")
	var t := 0.0
	for pid in list:
		t += quality(sim, shop, pid)
	return t / list.size()


static func time_factor(sim, dist_id: String, d: int) -> float:
	var arch: Dictionary = D.ARCHETYPES[sim.districts[dist_id].archetype]
	var f: float = D.SEASON_FACTOR[sim.season_index(d)] * D.WEEKDAY_FACTOR[(d - 1) % 7]
	if (d - 1) % 7 >= 5:
		f *= arch.weekend
	if sim.season_index(d) == 1:
		f *= arch.summer
	return f


static func pool(sim, dist_id: String, seg: String, pid: String, d: int, mods: Dictionary) -> float:
	## Demande potentielle d'un type de clients pour un produit, avant partage entre boutiques.
	if not available(sim, pid):
		return 0.0
	var dist: Dictionary = sim.districts[dist_id]
	var p: Dictionary = D.PRODUCTS[pid]
	return dist.pop * D.ARCHETYPES[dist.archetype].mix.get(seg, 0.0) * p.rate * p.appeal.get(seg, 1.0) \
		* time_factor(sim, dist_id, d) * mods.demand * mods.product.get(pid, 1.0)


static func base_attr(sim, shop: Dictionary, seg: String, mkt: float = -1.0) -> float:
	## Attractivité d'une boutique pour un type de clients, hors prix et qualité du produit.
	var sg: Dictionary = D.SEGMENTS[seg]
	var f: Dictionary = sim.firms[shop.firm]
	var site: Dictionary = sim.districts[shop.district].sites[shop.site]
	var n := 0
	for pid in shop.catalog:
		if available(sim, pid):
			n += 1
	var variety := clampf(n / 6.0, 0.5, 2.0)
	if mkt < 0.0:
		mkt = sim.marketing_mult(shop.firm)
	var a: float = (0.5 + f.reputation / 100.0) * pow(D.SHOP_LEVELS[shop.level].attract, sg.ambience_w) \
		* sg.fit[shop.position] * pow(variety, sg.variety_w) * (1.0 + shop.loyalty) * site.traffic \
		* mkt * pow(shop.get("service_ratio", 1.0), sg.service_w)
	if shop.firm == 0 and sim.has_unlock("halo"):
		a *= 1.05
	return a


static func effective_price(sim, shop: Dictionary, pid: String) -> float:
	var p: float = shop.prices.get(pid, D.PRODUCTS[pid].base_price)
	if shop.get("price_cut_until", 0) >= sim.day:
		p *= 0.8
	return p


static func product_attr(sim, shop: Dictionary, seg: String, pid: String, base: float, q: float = -1.0) -> float:
	var sg: Dictionary = D.SEGMENTS[seg]
	if q < 0.0:
		q = quality(sim, shop, pid)
	var ratio: float = effective_price(sim, shop, pid) / anchored_ref(sim, shop, pid)
	var price_term := clampf(pow(ratio, -D.PRODUCTS[pid].elasticity * sg.price_sens), 0.02, 3.0)
	return base * pow(q, sg.quality_w) * price_term


static func compute_district(sim, dist_id: String, carriers_fn: Callable, d: int, extra: Array = []) -> Dictionary:
	## Calcule la demande de chaque boutique du quartier.
	## carriers_fn(shop, pid) -> bool indique si la boutique vend ce produit ce jour-là.
	## `extra` : boutiques hypothétiques à inclure (prévisions d'ouverture).
	## Renvoie {shop_id: {"demand": {pid: unités}, "segments": {seg: unités}}}.
	var mods: Dictionary = sim.modifiers(dist_id)
	var here: Array = sim.shops_in(dist_id) + extra
	var bases := {}
	var quals := {}
	var out := {}
	var mkt_cache := {}
	var tf: float = time_factor(sim, dist_id, d)
	var dist: Dictionary = sim.districts[dist_id]
	var mix: Dictionary = D.ARCHETYPES[dist.archetype].mix
	for s in here:
		if not mkt_cache.has(s.firm):
			mkt_cache[s.firm] = sim.marketing_mult(s.firm)
		var b := {}
		for seg in D.SEGMENT_ORDER:
			b[seg] = base_attr(sim, s, seg, mkt_cache[s.firm])
		bases[s.id] = b
		# Qualité de base de la boutique (hors ingrédients), calculée une seule fois.
		var q0: float = firm_quality(sim, s.firm) * D.POSITIONS[s.position].quality * Staff.quality_bonus(s)
		if s.firm == 0 and s.franchise:
			q0 *= s.franchise_q
		quals[s.id] = q0
		out[s.id] = {"demand": {}, "segments": {}}
		for seg in D.SEGMENT_ORDER:
			out[s.id].segments[seg] = 0.0
	for pid in D.PRODUCT_ORDER:
		if not available(sim, pid):
			continue
		var sellers: Array = here.filter(func(s): return carriers_fn.call(s, pid))
		if sellers.is_empty():
			continue
		var p: Dictionary = D.PRODUCTS[pid]
		var ing_q: float = Supply.product_quality(sim, pid)
		for seg in D.SEGMENT_ORDER:
			var pl: float = dist.pop * mix.get(seg, 0.0) * p.rate * p.appeal.get(seg, 1.0) * tf * mods.demand \
				* mods.product.get(pid, 1.0)
			if pl <= 0.0:
				continue
			var attrs := {}
			var total: float = D.OUTSIDE_OPTION
			for s in sellers:
				var q: float = quals[s.id] * (ing_q if s.firm == 0 else 1.0)
				var u := product_attr(sim, s, seg, pid, bases[s.id][seg], q)
				attrs[s.id] = u
				total += u
			for s in sellers:
				var units: float = pl * attrs[s.id] / total
				out[s.id].demand[pid] = out[s.id].demand.get(pid, 0.0) + units
				out[s.id].segments[seg] += units
	return out


static func forecast_shop(sim, shop: Dictionary, cached: bool = false) -> Dictionary:
	## Demande attendue demain pour chaque produit de la boutique (sans aléa).
	## `cached` : réutilise le calcul du quartier fait plus tôt dans la même journée.
	var res
	if cached and sim.fc_cache_day == sim.day and sim.fc_cache.has(shop.district):
		res = sim.fc_cache[shop.district]
	else:
		res = compute_district(sim, shop.district, func(s, pid): return carries(sim, s, pid), sim.day)
		if sim.fc_cache_day != sim.day:
			sim.fc_cache = {}
			sim.fc_cache_day = sim.day
		sim.fc_cache[shop.district] = res
	return res.get(shop.id, {"demand": {}, "segments": {}})


static func forecast(sim, shop: Dictionary, pid: String) -> float:
	return forecast_shop(sim, shop).demand.get(pid, 0.0)


static func potential(sim, dist_id: String, site: int, position: String, catalog: Array, prices: Dictionary) -> Dictionary:
	## Chiffre d'affaires et clientèle estimés pour une nouvelle boutique du joueur.
	var fake := {"id": -1, "firm": 0, "district": dist_id, "site": site, "level": 0, "oven": 0,
		"position": position, "catalog": catalog, "prices": prices, "loyalty": 0.0, "franchise": false,
		"staff": [], "service_ratio": 1.0}
	var res = compute_district(sim, dist_id, func(s, pid): return carries(sim, s, pid), sim.day, [fake])
	var r: Dictionary = res[-1]
	var revenue := 0.0
	for pid in r.demand:
		revenue += r.demand[pid] * prices.get(pid, ref_price(sim, pid, dist_id))
	return {"revenue": revenue, "segments": r.segments}
