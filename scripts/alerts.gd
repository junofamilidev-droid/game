extends RefCounted
## Liste « À faire » : analyse l'état de la partie et remonte ce qui mérite l'attention du
## joueur, du plus urgent au moins urgent, avec l'endroit où agir.
## Chaque alerte : {sev (0 critique … 3 conseil), title, detail, tab, shop, city}.

const D := preload("res://scripts/data.gd")
const Market := preload("res://scripts/market.gd")
const Staff := preload("res://scripts/staff.gd")
const Supply := preload("res://scripts/supply.gd")
const Contracts := preload("res://scripts/contracts.gd")

const SEV_ICONS := ["✖", "⚠", "●", "○"]


static func collect(sim) -> Array:
	var out: Array = []
	var fixed: float = sim.daily_fixed_costs()

	# --- Trésorerie ---
	if sim.cash() < 0.0:
		out.append(_a(0, "Trésorerie négative", "Faillite dans %d jour(s) : empruntez ou cédez une boutique." \
			% (D.BANKRUPTCY_DAYS - sim.negative_days), "company"))
	elif sim.cash() < fixed * 4.0 and sim.day > 3:
		out.append(_a(1, "Trésorerie tendue", "Moins de 4 jours de charges fixes en caisse (%s/jour)." % sim.format_money(fixed), "company"))

	# --- Boutiques ---
	for s in sim.own_shops():
		var label: String = sim.shop_label(s)
		var last: Dictionary = s.last
		if s.profit_hist.size() >= 14 and sim._avg(s.profit_hist) < 0.0:
			out.append(_a(1, "Boutique déficitaire", "%s perd %s/jour en moyenne. Revoyez positionnement et vitrine." \
				% [label, sim.format_money(-sim._avg(s.profit_hist))], "shops", s.id))
		var need: float = sim.planned_labor(s) + Contracts.contract_labor(sim, s.id)
		if need > sim.capacity(s) * 1.03:
			out.append(_a(1, "Boulangers débordés", "%s : %d pts de travail requis pour %d disponibles." % [label, need, sim.capacity(s)],
				"staff", s.id))
		var units := 0
		for pid in s.catalog:
			units += s.plan.get(pid, 0)
		if units > sim.service_capacity(s) * 1.05:
			out.append(_a(1, "Vendeurs débordés", "%s : %d articles à vendre pour une capacité de %d." % [label, units, sim.service_capacity(s)],
				"staff", s.id))
		if last.has("sold"):
			var want := 0.0
			var got := 0.0
			var made := 0.0
			for pid in last.demand:
				want += last.demand[pid] * D.PRODUCTS[pid].base_price
				got += last.sold.get(pid, 0) * D.PRODUCTS[pid].base_price
			for pid in last.produced:
				made += last.produced[pid] * D.PRODUCTS[pid].base_price
			if want > 0.0 and got / want < 0.85:
				out.append(_a(1, "Clients repartis les mains vides", "%s n'a servi que %d %% de la demande hier." % [label, int(got / want * 100)],
					"shops", s.id))
			if made > 0.0 and got / made < 0.75 and not Autopilot_on(s, "production"):
				out.append(_a(2, "Beaucoup d'invendus", "%s a jeté %d %% de sa production hier." % [label, int((1.0 - got / made) * 100)],
					"shops", s.id))
		for e in s.staff:
			if e.morale < 30.0:
				out.append(_a(1, "%s risque de démissionner" % e.name, "%s, moral %d/100 (%s)." % [label, int(e.morale),
					"surmené" if e.fatigue > 60 else "salaire jugé insuffisant"], "staff", s.id))
		if s.get("outbid_by", -1) >= 0:
			out.append(_a(1, "Bail disputé", "%s convoite l'emplacement de %s (échéance jour %d)." % [sim.firms[s.outbid_by].name, label, s.lease_end],
				"shops", s.id))
		elif s.lease_end - sim.day <= 14:
			out.append(_a(3, "Bail bientôt renouvelé", "%s : renouvellement le jour %d (hausse de loyer possible)." % [label, s.lease_end],
				"shops", s.id))
		for other in sim.shops_in(s.district):
			if other.firm != 0 and other.get("price_cut_until", 0) >= sim.day:
				out.append(_a(1, "Guerre des prix", "%s casse ses prix dans le quartier de %s jusqu'au jour %d." \
					% [sim.firms[other.firm].name, label, other.price_cut_until], "rivals"))
				break
		if s.catalog.filter(func(p): return Market.available(sim, p)).size() < sim.slots(s):
			out.append(_a(3, "Vitrine incomplète", "%s a des places libres en vitrine." % label, "shops", s.id))
		var fit := _position_fit(sim, s)
		if fit < 0.82:
			out.append(_a(2, "Positionnement peu adapté", "%s : la clientèle du quartier préfèrerait un autre positionnement." % label,
				"shops", s.id))

	# --- Approvisionnement ---
	for city in sim.emergency_last:
		if sim.emergency_last[city] > 50.0:
			out.append(_a(2, "Achats d'urgence à %s" % D.CITIES[city].name,
				"%s payés +40 %% hier : agrandissez l'entrepôt ou visez un stock plus élevé." % sim.format_money(sim.emergency_last[city]),
				"supply", -1, city))

	# --- Rivaux ---
	for f in sim.rivals():
		if sim.study_active() and not f.intent.is_empty():
			out.append(_a(1, "%s prépare un coup" % f.name, "%s %s (vers le jour %d)." % [f.leader, f.intent.text, f.intent.day], "rivals"))
		elif f.rivalry >= 45.0 and not sim.study_active():
			out.append(_a(2, "%s vous a dans le collimateur" % f.name, "Rivalité %d : une attaque se prépare peut-être (étude de marché pour savoir)." % int(f.rivalry),
				"rivals"))

	# --- Opportunités ---
	if sim.ui_unlocked.get("contracts", true) and not sim.contract_offers.is_empty() and sim.contracts.size() < Contracts.max_contracts(sim):
		out.append(_a(3, "%d offre(s) de contrat" % sim.contract_offers.size(), "Des clients professionnels attendent une réponse.", "contracts"))
	for c in sim.contracts:
		if c.required > 0 and float(c.delivered) / c.required < 0.9:
			out.append(_a(1, "Contrat en danger", "%s : seulement %d %% livré." % [c.client, int(float(c.delivered) / c.required * 100)], "contracts"))
	for c in sim.candidates:
		if c.role == "chef" and c.skill >= 1.2 and sim.ui_unlocked.get("staff", true):
			out.append(_a(3, "Chef talentueux disponible", "%s (compétence %.2f) à %s." % [c.name, c.skill, D.CITIES[c.city].name], "staff"))
			break

	out.sort_custom(func(x, y): return x.sev < y.sev)
	return out


static func Autopilot_on(shop: Dictionary, key: String) -> bool:
	return shop.get("auto", {}).get(key, true)


static func _position_fit(sim, s: Dictionary) -> float:
	## Rapport entre l'affinité du positionnement actuel et celle du meilleur positionnement.
	var mix: Dictionary = D.ARCHETYPES[sim.districts[s.district].archetype].mix
	var best := 0.0
	var cur := 0.0
	for pos in D.POSITION_ORDER:
		var v := 0.0
		for seg in mix:
			v += mix[seg] * D.SEGMENTS[seg].fit[pos]
		best = maxf(best, v)
		if pos == s.position:
			cur = v
	return cur / best if best > 0.0 else 1.0


static func _a(sev: int, title: String, detail: String, tab: String, shop: int = -1, city: String = "") -> Dictionary:
	return {"sev": sev, "title": title, "detail": detail, "tab": tab, "shop": shop, "city": city}
