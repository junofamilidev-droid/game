extends RefCounted
## Intelligence des enseignes concurrentes : prix, production, effectifs, investissements,
## expansion dans leur pays, fusions — et rivalité envers le joueur, avec des coups bas
## planifiés une semaine à l'avance (visibles grâce à l'étude de marché).

const D := preload("res://scripts/data.gd")
const Market := preload("res://scripts/market.gd")
const Staff := preload("res://scripts/staff.gd")
const Supply := preload("res://scripts/supply.gd")

const ACTION_LABELS := {
	"price_war": "prépare une guerre des prix à %s",
	"encroach": "prévoit d'ouvrir à côté de votre boutique %s",
	"poach": "cherche à débaucher %s",
	"supplier_lock": "négocie une exclusivité avec votre fournisseur %s",
	"smear": "prépare une campagne de dénigrement",
	"outbid": "convoite l'emplacement de votre boutique %s",
}


static func daily(sim, f: Dictionary) -> void:
	for s in sim.shops_of(f.id):
		plan_production(sim, s)
		staff(sim, s)


static func weekly(sim, f: Dictionary) -> void:
	var pers: Dictionary = D.PERSONALITIES[f.personality]
	for s in sim.shops_of(f.id):
		set_prices(sim, s, false)
	_invest(sim, f, pers)
	_prune(sim, f)
	if f.alive and sim.rng.randf() < pers.expand * 0.22 * sim.diff.ai_expand:
		_expand(sim, f, pers)


static func plan_production(sim, s: Dictionary) -> void:
	var fc: Dictionary = Market.forecast_shop(sim, s, true).demand
	for pid in D.PRODUCT_ORDER:
		s.plan[pid] = int(round(fc.get(pid, 0.0) * 1.05)) if Market.carries(sim, s, pid) else 0


static func staff(sim, s: Dictionary) -> void:
	var per_baker: float = D.ROLES.boulanger.output * D.OVEN_LEVELS[s.oven].mult
	s.ai_staff.bakers = maxi(1, int(ceil(sim.planned_labor(s) / per_baker)))
	var units := 0
	for pid in s.catalog:
		units += s.plan.get(pid, 0)
	s.ai_staff.sellers = maxi(1, int(ceil(units / D.ROLES.vendeur.output)))


static func set_prices(sim, s: Dictionary, initial: bool) -> void:
	var f: Dictionary = sim.firms[s.firm]
	var pers: Dictionary = D.PERSONALITIES[f.personality]
	var mine_here: Array = sim.shops_in(s.district).filter(func(x): return x.firm == 0)
	var alone: bool = sim.shops_in(s.district).size() == 1
	var in_cartel: bool = not sim.cartel.is_empty() and sim.cartel.firm == s.firm and sim.day <= sim.cartel.until
	for pid in D.PRODUCT_ORDER:
		var target: float = Market.anchored_ref(sim, s, pid) * (1.15 if in_cartel else 1.0)
		var labor: float = D.PRODUCTS[pid].labor * D.ROLES.boulanger.base_salary / D.ROLES.boulanger.output
		var floor_price: float = maxf((_cost(sim, s, pid) + labor) * 1.15, target * D.AI_PRICE_FLOOR)
		var p: float = s.prices[pid]
		var cheapest := INF
		for m in mine_here:
			if pid in m.catalog:
				cheapest = minf(cheapest, m.prices[pid])
		if initial or in_cartel:
			p = target
		elif cheapest < p * 0.95 and sim.rng.randf() < pers.react * sim.diff.ai_react:
			p = lerpf(p, cheapest * 0.98, 0.6)
		elif alone:
			p = lerpf(p, target * 1.12, 0.3)
		else:
			p = lerpf(p, target, 0.35)
		var step := 0.05 if D.PRODUCTS[pid].base_price < 5.0 else 0.5
		s.prices[pid] = maxf(floor_price, snappedf(p, step))


static func _cost(sim, s: Dictionary, pid: String) -> float:
	var t := 0.0
	for ing in D.PRODUCTS[pid].recipe:
		t += D.PRODUCTS[pid].recipe[ing] * sim.market[ing]
	return t * D.POSITIONS[s.position].ingredient_cost


static func _invest(sim, f: Dictionary, pers: Dictionary) -> void:
	for s in sim.shops_of(f.id):
		var avg: float = sim._avg(s.profit_hist)
		if s.level + 1 < D.SHOP_LEVELS.size() and avg > 60.0 and f.cash > D.SHOP_LEVELS[s.level + 1].cost * 2.5:
			f.cash -= D.SHOP_LEVELS[s.level + 1].cost
			s.level += 1
			s.catalog = pers.catalog.slice(0, D.SHOP_LEVELS[s.level].slots + 1)
			sim.say_about(s.district, "%s agrandit sa boutique %s." % [f.name, sim.shop_label(s)], "event")
		if s.oven + 1 < D.OVEN_LEVELS.size() and s.ai_staff.bakers >= 3 and f.cash > D.OVEN_LEVELS[s.oven + 1].cost * 2.0:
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
			sim.say_about(s.district, "%s ferme sa boutique %s, pas assez rentable." % [f.name, sim.shop_label(s)], "event")
			if sim.shops_of(f.id).is_empty():
				f.alive = false
				sim._say("%s quitte le marché." % f.name, "event")
			return


static func _site_score(sim, f: Dictionary, pers: Dictionary, dist_id: String) -> float:
	var d: Dictionary = sim.districts[dist_id]
	var mix: Dictionary = D.ARCHETYPES[d.archetype].mix
	var fit := 0.0
	for seg in mix:
		fit += mix[seg] * D.SEGMENTS[seg].fit[pers.position]
	var here: int = sim.shops_in(dist_id).size()
	return d.pop * pow(d.wealth, pers.wealth_pref) * fit / (1.0 + here) / sqrt(d.rent)


static func _expand(sim, f: Dictionary, pers: Dictionary) -> void:
	var best := ""
	var best_score := 0.0
	for dist in sim.district_order:
		var d: Dictionary = sim.districts[dist]
		if D.CITIES[d.city].country != f.country or sim.free_site(dist) < 0:
			continue
		if sim.shops_in(dist).any(func(s): return s.firm == f.id):
			continue
		var cost: float = D.OPEN_COST * d.rent
		if f.cash < cost * 1.8:
			continue
		var sc = _site_score(sim, f, pers, dist)
		if sc > best_score:
			best_score = sc
			best = dist
	if best == "" or best_score < 140.0:
		return
	_open(sim, f, best, sim.free_site(best))


static func _open(sim, f: Dictionary, dist: String, site: int) -> void:
	f.cash -= D.OPEN_COST * sim.districts[dist].rent
	var s: Dictionary = sim._open_shop_for(f.id, dist, site)
	plan_production(sim, s)
	staff(sim, s)
	sim.say_about(dist, "%s ouvre une boutique : %s." % [f.name, sim.district_label(dist)], "event")


# --- Rivalité ---------------------------------------------------------------
static func shared_districts(sim, f: Dictionary) -> Array:
	var mine: Array = sim.player_shops().map(func(s): return s.district)
	var out: Array = []
	for s in sim.shops_of(f.id):
		if s.district in mine and not s.district in out:
			out.append(s.district)
	return out


static func rivalry(sim) -> void:
	for f in sim.rivals():
		var pers: Dictionary = D.PERSONALITIES[f.personality]
		var gain := 0.0
		for dist in shared_districts(sim, f):
			gain += 7.0 * sim.share_in_district(dist, 0)
		f.rivalry = clampf(f.rivalry + gain * (0.6 + pers.aggression) - 4.0, 0.0, 100.0)
		if sim.day < f.cooldown:
			continue
		if not f.intent.is_empty():
			if sim.day >= f.intent.day:
				_execute(sim, f)
			continue
		if f.rivalry >= 45.0 and sim.rng.randf() < pers.aggression * 0.6:
			_plan(sim, f)


static func _plan(sim, f: Dictionary) -> void:
	var options: Array = []
	var shared = shared_districts(sim, f)
	if not shared.is_empty():
		options.append({"type": "price_war", "target": shared[sim.rng.randi() % shared.size()]})
	var best: Dictionary = {}
	for s in sim.own_shops():
		if D.CITIES[sim.city_of(s)].country == f.country and sim.free_site(s.district) >= 0 \
				and (best.is_empty() or s.last.get("revenue", 0.0) > best.last.get("revenue", 0.0)):
			best = s
	if not best.is_empty() and f.cash > D.OPEN_COST * 3.0:
		options.append({"type": "encroach", "target": best.id})
	var star: Dictionary = {}
	for s in sim.own_shops():
		for e in s.staff:
			if e.skill >= 1.15 and (star.is_empty() or e.skill > star.skill):
				star = e
	if not star.is_empty():
		options.append({"type": "poach", "target": star.id})
	for ing in ["farine", "beurre"]:
		options.append({"type": "supplier_lock", "target": Supply.supplier(sim, ing).id, "ing": ing})
	options.append({"type": "smear", "target": ""})
	for s in sim.own_shops():
		if s.lease_end - sim.day <= 45 and s.lease_end > sim.day + 7 and s.district in shared:
			options.append({"type": "outbid", "target": s.id})
	var o: Dictionary = options[sim.rng.randi() % options.size()]
	o.day = sim.day + 7
	o.text = _intent_text(sim, o)
	f.intent = o


static func _intent_text(sim, o: Dictionary) -> String:
	var arg := ""
	match o.type:
		"price_war":
			arg = sim.district_label(o.target)
		"encroach", "outbid":
			var s: Dictionary = sim.shop_by_id(o.target)
			arg = sim.shop_label(s) if not s.is_empty() else "?"
		"poach":
			var found: Array = Staff.find(sim, o.target)
			arg = found[1].name if not found.is_empty() else "un de vos employés"
		"supplier_lock":
			arg = _supplier_name(o.ing, o.target)
	return ACTION_LABELS[o.type] % arg if "%s" in ACTION_LABELS[o.type] else ACTION_LABELS[o.type]


static func _execute(sim, f: Dictionary) -> void:
	var o: Dictionary = f.intent
	f.intent = {}
	f.cooldown = sim.day + 21
	f.rivalry = maxf(0.0, f.rivalry - 10.0)
	match o.type:
		"price_war":
			var n := 0
			for s in sim.shops_of(f.id):
				if s.district == o.target:
					s.price_cut_until = sim.day + 21
					n += 1
			if n > 0:
				sim._say("Guerre des prix : %s (%s) baisse ses prix de 20 %% à %s pour 3 semaines." \
					% [f.name, f.leader, sim.district_label(o.target)], "bad")
				sim.notify("Guerre des prix", "%s attaque à %s" % [f.name, sim.district_label(o.target)], "bad")
		"encroach":
			var s: Dictionary = sim.shop_by_id(o.target)
			if s.is_empty() or s.firm != 0:
				return
			var site: int = sim.free_site(s.district)
			if site >= 0 and f.cash > D.OPEN_COST * sim.districts[s.district].rent:
				_open(sim, f, s.district, site)
				sim.notify("Ouverture agressive", "%s s'installe à côté de vous (%s)" % [f.name, sim.district_label(s.district)], "bad")
		"poach":
			var found: Array = Staff.find(sim, o.target)
			if found.is_empty():
				return
			var e: Dictionary = found[1]
			if e.morale >= 80.0:
				sim._say("%s refuse l'offre de %s par attachement à votre maison." % [e.name, f.name], "good")
				return
			sim.queue_decision({"id": "poach", "title": "Tentative de débauchage",
				"text": "%s (%s) propose un pont d'or à %s (%s, compétence %.2f). Sans contre-offre, cette personne vous quittera." \
					% [f.leader, f.name, e.name, D.ROLES[e.role].name.to_lower(), e.skill],
				"options": [
					{"label": "Contre-offre", "desc": "Salaire +25 %, moral au beau fixe", "effects": {"poach_keep": e.id}},
					{"label": "Laisser partir", "desc": "%s rejoint %s" % [e.name, f.name], "effects": {"poach_let": e.id}}],
				"ctx": {"rival_id": f.id}})
		"supplier_lock":
			sim.supplier_blocked[o.target] = sim.day + 60
			var ing: String = o.ing
			sim._say("%s signe une exclusivité de 60 jours avec %s." % [f.name, _supplier_name(ing, o.target)], "bad")
			if sim.supplier_choice.get(ing, "") == o.target:
				for alt in D.SUPPLIERS[ing]:
					if not Supply.blocked(sim, alt.id):
						sim.supplier_choice[ing] = alt.id
						sim._say("Vous basculez en urgence sur %s." % alt.name, "bad")
						break
				sim.notify("Fournisseur perdu", "%s vous prive de %s" % [f.name, _supplier_name(ing, o.target)], "bad")
		"smear":
			sim.queue_decision({"id": "smear", "title": "Campagne de dénigrement",
				"text": "Des avis assassins et des rumeurs d'hygiène douteuse circulent sur vos boutiques. Tout porte la marque de %s." % f.name,
				"options": [
					{"label": "Riposter", "desc": "Communiqué et portes ouvertes : −2 000 €, −1 réputation", "effects": {"cash": -2000.0, "rep": -1.0}},
					{"label": "Laisser couler", "desc": "−6 réputation", "effects": {"rep": -6.0}}],
				"ctx": {"rival_id": f.id}})
		"outbid":
			var s: Dictionary = sim.shop_by_id(o.target)
			if not s.is_empty() and s.firm == 0:
				s.outbid_by = f.id
				sim._say("%s fait une offre au propriétaire de votre boutique %s : le renouvellement du bail sera disputé." \
					% [f.name, sim.shop_label(s)], "bad")


static func _supplier_name(ing: String, id: String) -> String:
	for s in D.SUPPLIERS[ing]:
		if s.id == id:
			return s.name
	return id


static func mergers(sim) -> void:
	## Une enseigne riche peut absorber une concurrente en difficulté de son pays.
	var alive: Array = sim.rivals()
	for buyer in alive:
		if sim.rng.randf() > 0.12:
			continue
		for target in alive:
			if target.id == buyer.id or not target.alive or target.country != buyer.country or not sim.distressed(target.id):
				continue
			var price: float = maxf(5000.0, sim.company_value(target.id)) * 0.8
			if buyer.cash < price * 2.0:
				continue
			buyer.cash -= price
			var bpers: Dictionary = D.PERSONALITIES[buyer.personality]
			var kept := 0
			for s in sim.shops_of(target.id):
				s.firm = buyer.id
				s.profit_hist = []
				s.position = bpers.position
				s.catalog = bpers.catalog.slice(0, D.SHOP_LEVELS[s.level].slots + 1)
				set_prices(sim, s, true)
				kept += 1
			target.alive = false
			if buyer.country in sim.player_countries():
				sim._say("%s absorbe %s (%d boutique(s))." % [buyer.name, target.name, kept], "event")
				sim.notify("Fusion chez les concurrents", "%s rachète %s" % [buyer.name, target.name], "event")
			return
