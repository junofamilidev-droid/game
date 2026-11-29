extends RefCounted
## Intelligence des enseignes concurrentes. Chaque enseigne suit sa « personnalité »
## (data.gd → PERSONALITIES) : prix visé, réaction aux baisses de prix, appétit d'expansion.

const D := preload("res://scripts/data.gd")


static func daily(sim, f: Dictionary) -> void:
	for s in sim.shops_of(f.id):
		plan_production(sim, s)
		staff(sim, s)


static func weekly(sim, f: Dictionary) -> void:
	var pers: Dictionary = D.PERSONALITIES[f.personality]
	for s in sim.shops_of(f.id):
		set_prices(sim, s, false)
	_invest(sim, f)
	_prune(sim, f)
	if f.alive and sim.rng.randf() < pers.expand * 0.2 * sim.diff.ai_expand:
		_expand(sim, f, pers)


static func plan_production(sim, s: Dictionary) -> void:
	for pid in D.PRODUCT_ORDER:
		s.plan[pid] = int(round(sim.forecast(s, pid) * 1.05)) if sim.sells(s, pid) else 0


static func staff(sim, s: Dictionary) -> void:
	var per_baker: float = D.BAKER_POINTS * D.OVEN_LEVELS[s.oven].mult
	s.bakers = maxi(1, int(ceil(sim.planned_labor(s) / per_baker)))
	var units := 0
	for pid in D.PRODUCT_ORDER:
		units += s.plan[pid]
	s.sellers = maxi(1, int(ceil(units / D.SELLER_CAPACITY)))


static func set_prices(sim, s: Dictionary, initial: bool) -> void:
	var f: Dictionary = sim.firms[s.firm]
	var pers: Dictionary = D.PERSONALITIES[f.personality]
	var rival: Dictionary = sim.player_shop_in(s.district)
	var alone: bool = sim.shops_in(s.district).size() == 1
	var in_cartel: bool = not sim.cartel.is_empty() and sim.cartel.firm == s.firm and sim.day <= sim.cartel.until
	for pid in D.PRODUCT_ORDER:
		var target: float = sim.ref_price(pid, s.district) * pers.price * (1.15 if in_cartel else 1.0)
		var labor: float = D.PRODUCTS[pid].labor * D.BAKER_SALARY / D.BAKER_POINTS
		var floor_price: float = maxf((sim.ingredient_cost(pid, s.firm) + labor) * 1.15, target * D.AI_PRICE_FLOOR)
		var p: float = s.prices[pid]
		if initial or in_cartel:
			p = target
		elif not rival.is_empty() and sim.sells(rival, pid) and rival.prices[pid] < p * 0.95 \
				and sim.rng.randf() < pers.react * sim.diff.ai_react:
			p = lerpf(p, rival.prices[pid] * 0.98, 0.6)
		elif alone:
			p = lerpf(p, target * 1.12, 0.3)
		else:
			p = lerpf(p, target, 0.35)
		var step := 0.05 if D.PRODUCTS[pid].base_price < 5.0 else 0.5
		s.prices[pid] = maxf(floor_price, snappedf(p, step))


static func _invest(sim, f: Dictionary) -> void:
	for s in sim.shops_of(f.id):
		var avg: float = sim._avg(s.profit_hist)
		if s.level + 1 < D.SHOP_LEVELS.size() and avg > 60.0 \
				and f.cash > D.SHOP_LEVELS[s.level + 1].cost * 2.5:
			f.cash -= D.SHOP_LEVELS[s.level + 1].cost
			s.level += 1
			sim._say("%s agrandit sa boutique du %s." % [f.name, D.DISTRICTS[s.district].name], "event")
		if s.oven + 1 < D.OVEN_LEVELS.size() and s.bakers >= 3 \
				and f.cash > D.OVEN_LEVELS[s.oven + 1].cost * 2.0:
			f.cash -= D.OVEN_LEVELS[s.oven + 1].cost
			s.oven += 1


static func _prune(sim, f: Dictionary) -> void:
	var mine: Array = sim.shops_of(f.id)
	for s in mine:
		if s.profit_hist.size() < 28 or sim._avg(s.profit_hist) > -40.0:
			continue
		if mine.size() > 1 or f.cash < 8000.0:
			f.cash += sim.shop_value(s) * 0.4
			sim.shops.erase(s)
			sim._say("%s ferme sa boutique du %s, pas assez rentable." % [f.name, D.DISTRICTS[s.district].name], "event")
			if sim.shops_of(f.id).is_empty():
				f.alive = false
				sim._say("%s quitte le marché." % f.name, "event")
			return


static func _expand(sim, f: Dictionary, pers: Dictionary) -> void:
	var best := ""
	var best_score := 0.0
	for dist in D.DISTRICT_ORDER:
		var here: Array = sim.shops_in(dist)
		if here.any(func(s): return s.firm == f.id):
			continue
		var cost: float = sim.open_cost(dist)
		if f.cash < cost * 1.8:
			continue
		var d: Dictionary = D.DISTRICTS[dist]
		var score: float = d.pop * pow(d.wealth, pers.wealth_pref) / (1.0 + here.size()) / sqrt(d.rent)
		if score > best_score:
			best_score = score
			best = dist
	if best == "" or best_score < 140.0:
		return
	f.cash -= sim.open_cost(best)
	var s: Dictionary = sim._open_shop_for(f.id, best, true)
	plan_production(sim, s)
	staff(sim, s)
	sim._say("%s ouvre une boutique au %s." % [f.name, D.DISTRICTS[best].name], "event")


static func mergers(sim) -> void:
	## Une enseigne riche peut absorber une concurrente en difficulté.
	var alive: Array = sim.rivals()
	for buyer in alive:
		if sim.rng.randf() > 0.15:
			continue
		for target in alive:
			if target.id == buyer.id or not target.alive or not sim.distressed(target.id):
				continue
			var price: float = maxf(5000.0, sim.company_value(target.id)) * 0.8
			if buyer.cash < price * 2.0:
				continue
			buyer.cash -= price
			var kept := 0
			for s in sim.shops_of(target.id):
				if sim.shops_of(buyer.id).any(func(x): return x.district == s.district):
					sim.shops.erase(s)
				else:
					s.firm = buyer.id
					s.profit_hist = []
					set_prices(sim, s, true)
					kept += 1
			target.alive = false
			sim._say("%s absorbe %s (%d boutique(s) reprise(s))." % [buyer.name, target.name, kept], "event")
			sim.notify("Fusion chez les concurrents", "%s rachète %s" % [buyer.name, target.name], "event")
			return
