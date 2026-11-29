extends RefCounted
## Approvisionnement du joueur : fournisseurs, entrepôt par ville, lots périssables (FIFO),
## réapprovisionnement automatique, achats d'urgence.

const D := preload("res://scripts/data.gd")


static func supplier(sim, ing: String) -> Dictionary:
	var id: String = sim.supplier_choice.get(ing, "")
	for s in D.SUPPLIERS[ing]:
		if s.id == id:
			return s
	return D.SUPPLIERS[ing][0]


static func blocked(sim, supplier_id: String) -> bool:
	return sim.supplier_blocked.get(supplier_id, 0) >= sim.day


static func choose(sim, ing: String, supplier_id: String) -> bool:
	if blocked(sim, supplier_id):
		sim._say("Ce fournisseur est sous contrat d'exclusivité avec un concurrent.", "bad")
		return false
	sim.supplier_choice[ing] = supplier_id
	return true


static func unit_price(sim, ing: String, city: String) -> float:
	var p: float = sim.market[ing] * supplier(sim, ing).price
	if ing == "farine" and not sim.flour_fixed.is_empty() and sim.day <= sim.flour_fixed.until:
		p = sim.flour_fixed.price
	if sim.has_unlock("purchasing"):
		p *= 0.9
	if sim.labs.get(city, false):
		p *= D.LAB_INGREDIENTS
	return p


static func product_quality(sim, pid: String) -> float:
	## Qualité moyenne des ingrédients d'un produit, pondérée par leur coût.
	var recipe: Dictionary = D.PRODUCTS[pid].recipe
	var w := 0.0
	var q := 0.0
	for ing in recipe:
		var c: float = recipe[ing] * D.INGREDIENTS[ing].base
		w += c
		q += c * supplier(sim, ing).quality
	return q / w if w > 0.0 else 1.0


# --- Entrepôts --------------------------------------------------------------
static func ensure(sim, city: String) -> Dictionary:
	if not sim.warehouses.has(city):
		var lots := {}
		for ing in D.INGREDIENT_ORDER:
			lots[ing] = []
		sim.warehouses[city] = {"level": 0, "lots": lots}
	return sim.warehouses[city]


static func capacity(sim, city: String) -> float:
	var w = ensure(sim, city)
	return D.WAREHOUSE_LEVELS[w.level].capacity + (3000.0 if sim.labs.get(city, false) else 0.0)


static func stock(sim, city: String, ing: String) -> float:
	var t := 0.0
	for lot in ensure(sim, city).lots[ing]:
		t += lot[0]
	return t


static func total(sim, city: String) -> float:
	var t := 0.0
	for ing in D.INGREDIENT_ORDER:
		t += stock(sim, city, ing)
	return t


static func expiring(sim, city: String, ing: String, within: int) -> float:
	var t := 0.0
	for lot in ensure(sim, city).lots[ing]:
		if lot[1] - sim.day <= within:
			t += lot[0]
	return t


static func buy(sim, city: String, ing: String, kg: float, manual: bool) -> float:
	## Achète `kg` (limité par la place disponible). Renvoie la quantité achetée.
	var room = capacity(sim, city) - total(sim, city)
	kg = minf(kg, room)
	if kg <= 0.0:
		if manual:
			sim._say("Entrepôt de %s plein." % D.CITIES[city].name, "bad")
		return 0.0
	var price = unit_price(sim, ing, city) * (1.0 if manual else 1.05)
	var cost = kg * price
	if manual and cost > sim.cash():
		sim._say("Trésorerie insuffisante pour cet achat.", "bad")
		return 0.0
	sim.firms[0].cash -= cost
	sim.pending_purchases += cost
	ensure(sim, city).lots[ing].append([kg, sim.day + D.INGREDIENTS[ing].shelf, price])
	return kg


static func upgrade_warehouse(sim, city: String) -> bool:
	var w = ensure(sim, city)
	if w.level + 1 >= D.WAREHOUSE_LEVELS.size():
		return false
	if not sim._spend(D.WAREHOUSE_LEVELS[w.level + 1].cost):
		return false
	w.level += 1
	sim._say("Entrepôt de %s : %s." % [D.CITIES[city].name, D.WAREHOUSE_LEVELS[w.level].name], "good")
	return true


# --- Cycle quotidien --------------------------------------------------------
static func expire(sim) -> void:
	for city in sim.warehouses:
		var waste := 0.0
		for ing in D.INGREDIENT_ORDER:
			var keep: Array = []
			for lot in sim.warehouses[city].lots[ing]:
				if lot[1] < sim.day:
					waste += lot[0] * lot[2]
				else:
					keep.append(lot)
			sim.warehouses[city].lots[ing] = keep
		if waste > 1.0:
			sim.stats.waste = sim.stats.get("waste", 0.0) + waste
			sim._say("Ingrédients périmés à %s : %s jetés." % [D.CITIES[city].name, sim.format_money(waste)], "bad")


static func restock(sim, city: String, needs: Dictionary) -> void:
	## Réapprovisionnement automatique pour couvrir `cover_days` jours de besoins.
	if not sim.auto_buy:
		return
	# La place disponible est partagée entre les ingrédients au prorata des manques.
	var wanted := {}
	var total_missing := 0.0
	for ing in needs:
		var m: float = needs[ing] * sim.cover_days - stock(sim, city, ing)
		if m > 0.0:
			wanted[ing] = m
			total_missing += m
	var room: float = capacity(sim, city) - total(sim, city)
	var ratio: float = 1.0 if total_missing <= room else maxf(0.0, room / total_missing)
	for ing in wanted:
		var missing: float = wanted[ing] * ratio
		if missing <= 0.0:
			continue
		var sup = supplier(sim, ing)
		if sim.rng.randf() > sup.reliability:
			sim._say("%s n'a pas pu livrer %s à %s aujourd'hui." % [sup.name, D.INGREDIENTS[ing].name.to_lower(),
				D.CITIES[city].name], "bad")
			continue
		buy(sim, city, ing, ceilf(missing), false)


static func consume(sim, city: String, needs: Dictionary) -> Dictionary:
	## Prélève les ingrédients (FIFO). Le manque est acheté en urgence au comptant.
	## Renvoie {ing: coût} pour la comptabilité.
	var costs := {}
	var w = ensure(sim, city)
	for ing in needs:
		var want: float = needs[ing]
		var cost := 0.0
		var lots: Array = w.lots[ing]
		while want > 0.0001 and not lots.is_empty():
			var lot: Array = lots[0]
			var take: float = minf(want, lot[0])
			cost += take * lot[2]
			lot[0] -= take
			want -= take
			if lot[0] <= 0.0001:
				lots.pop_front()
		if want > 0.0001:
			var price: float = sim.market[ing] * D.EMERGENCY_PREMIUM
			cost += want * price
			sim.firms[0].cash -= want * price
			sim.pending_purchases += want * price
			sim.stats.emergency = sim.stats.get("emergency", 0.0) + want * price
			sim.emergency_today[city] = sim.emergency_today.get(city, 0.0) + want * price
		costs[ing] = cost
	return costs
