extends RefCounted
## Contrats professionnels : livraisons quotidiennes à prix négocié, pénalités en cas de manque.
## Les clients apparaissent dans les quartiers des villes où le joueur a des boutiques en propre.

const D := preload("res://scripts/data.gd")
const C := preload("res://scripts/content.gd")
const Market := preload("res://scripts/market.gd")


static func refresh_offers(sim) -> void:
	sim.contract_offers = sim.contract_offers.filter(func(o): return o.expires >= sim.day)
	var busy: Array = sim.contracts.map(func(c): return c.client) + sim.contract_offers.map(func(o): return o.client)
	var cities: Array = []
	for s in sim.own_shops():
		var c: String = sim.city_of(s)
		if not c in cities:
			cities.append(c)
	if cities.is_empty():
		return
	var n_shops: int = sim.own_shops().size()
	var tries := 0
	while sim.contract_offers.size() < C.MAX_OFFERS + mini(3, cities.size() - 1) and tries < 20:
		tries += 1
		var city: String = cities[sim.rng.randi() % cities.size()]
		var dists: Array = sim.district_order.filter(func(d): return sim.districts[d].city == city)
		var dist: String = dists[sim.rng.randi() % dists.size()]
		var arch: String = sim.districts[dist].archetype
		var templates: Array = C.CLIENTS.filter(func(t): return arch in t.archetypes)
		if templates.is_empty():
			continue
		var t: Dictionary = templates[sim.rng.randi() % templates.size()]
		var client: String = "%s (%s)" % [t.name, D.CITIES[city].name]
		if client in busy:
			continue
		var products: Array = t.products.filter(func(p): return sim.unlocked[p] and Market.available(sim, p))
		if products.is_empty():
			continue
		var pid: String = products[sim.rng.randi() % products.size()]
		var r: Array = C.CONTRACT_QTY[pid]
		var qty = maxi(1, int(sim.rng.randi_range(r[0], r[1]) * (0.6 + 0.15 * mini(n_shops, 8))))
		var step := 0.05 if D.PRODUCTS[pid].base_price < 5.0 else 0.5
		var price = snappedf(Market.ref_price(sim, pid, dist) * sim.rng.randf_range(0.8, 0.95), step)
		sim.contract_offers.append({"id": sim.next_contract_id, "client": client, "district": dist,
			"pid": pid, "qty": qty, "days": sim.rng.randi_range(2, 6) * 7, "price": price,
			"penalty": snappedf(price * 1.5, 0.05), "expires": sim.day + 10})
		sim.next_contract_id += 1
		busy.append(client)


static func contract_labor(sim, shop_id: int) -> float:
	var total := 0.0
	for c in sim.contracts:
		if c.shop == shop_id:
			total += c.qty * D.PRODUCTS[c.pid].labor
	return total


static func spare_capacity(sim, shop: Dictionary) -> float:
	return sim.capacity(shop) - sim.planned_labor(shop) - contract_labor(sim, shop.id)


static func best_shop(sim, offer: Dictionary) -> Dictionary:
	## Boutique en propre la plus disponible, de préférence dans le quartier puis la ville du client.
	var city: String = sim.districts[offer.district].city
	var best: Dictionary = {}
	var best_score = -INF
	for s in sim.own_shops():
		if sim.city_of(s) != city:
			continue
		var score: float = spare_capacity(sim, s) + (10000.0 if s.district == offer.district else 0.0)
		if score > best_score:
			best_score = score
			best = s
	return best


static func delivery_price(sim, offer: Dictionary, shop: Dictionary) -> float:
	## Livrer depuis un autre quartier coûte 10 % du prix (transport).
	if shop.is_empty():
		return offer.price
	return offer.price * (1.0 if shop.district == offer.district else 0.9)


static func accept(sim, offer_id: int) -> bool:
	if sim.contracts.size() >= max_contracts(sim):
		sim._say("Vous honorez déjà %d contrats : c'est le maximum pour votre taille." % max_contracts(sim), "bad")
		return false
	for o in sim.contract_offers:
		if o.id != offer_id:
			continue
		var shop = best_shop(sim, o)
		if shop.is_empty():
			sim._say("Aucune boutique en propre dans cette ville pour livrer ce client.", "bad")
			return false
		var c: Dictionary = o.duplicate()
		c.shop = shop.id
		c.price = delivery_price(sim, o, shop)
		c.days_left = o.days
		c.delivered = 0
		c.required = 0
		sim.contracts.append(c)
		sim.contract_offers.erase(o)
		sim._say("Contrat signé avec %s : %d %s/jour pendant %d jours (livré par la boutique %s)." \
			% [c.client, c.qty, D.PRODUCTS[c.pid].name.to_lower(), c.days, sim.shop_label(shop)], "good")
		return true
	return false


static func max_contracts(sim) -> int:
	return C.MAX_CONTRACTS + sim.own_shops().size() / 3


static func decline(sim, offer_id: int) -> void:
	sim.contract_offers = sim.contract_offers.filter(func(o): return o.id != offer_id)


static func cancel(sim, contract_id: int) -> void:
	for c in sim.contracts:
		if c.id == contract_id:
			var fee: float = c.qty * c.price * 5.0
			sim.firms[0].cash -= fee
			sim.pending_fees += fee
			sim.firms[0].reputation = maxf(0.0, sim.firms[0].reputation - 3.0)
			sim.contracts.erase(c)
			sim._say("Contrat avec %s rompu : indemnité de %s, −3 réputation." % [c.client, sim.format_money(fee)], "bad")
			return


static func qty_for(sim, shop_id: int) -> Dictionary:
	_reassign_orphans(sim)
	var out := {}
	for c in sim.contracts:
		if c.shop == shop_id:
			out[c.pid] = out.get(c.pid, 0) + c.qty
	return out


static func settle(sim, shop: Dictionary, delivered: Dictionary) -> Dictionary:
	## Répartit les unités livrées entre les contrats de la boutique et facture.
	var revenue := 0.0
	var penalty := 0.0
	var left = delivered.duplicate()
	for c in sim.contracts.duplicate():
		if c.shop != shop.id:
			continue
		var got: int = mini(c.qty, left.get(c.pid, 0))
		left[c.pid] = left.get(c.pid, 0) - got
		revenue += got * c.price
		penalty += (c.qty - got) * c.penalty
		c.delivered += got
		c.required += c.qty
		c.days_left -= 1
		if c.days_left <= 0:
			sim.contracts.erase(c)
			var ratio: float = float(c.delivered) / maxf(1.0, c.required)
			if ratio >= 0.9:
				sim.stats.contracts = sim.stats.get("contracts", 0) + 1
				sim.firms[0].reputation = minf(100.0, sim.firms[0].reputation + 2.0)
				sim._say("Contrat avec %s honoré (%d %% livré) : +2 réputation." % [c.client, int(ratio * 100)], "good")
				sim.notify("Contrat honoré", c.client, "good")
			else:
				sim.firms[0].reputation = maxf(0.0, sim.firms[0].reputation - 3.0)
				sim._say("Contrat avec %s mal exécuté (%d %% livré) : −3 réputation." % [c.client, int(ratio * 100)], "bad")
	return {"revenue": revenue, "penalty": penalty}


static func _reassign_orphans(sim) -> void:
	for c in sim.contracts.duplicate():
		var s: Dictionary = sim.shop_by_id(c.shop)
		if s.is_empty() or s.firm != 0 or s.franchise:
			var alt = best_shop(sim, c)
			if alt.is_empty():
				sim.contracts.erase(c)
				sim._say("Contrat avec %s annulé : plus de boutique pour le livrer." % c.client, "bad")
			else:
				c.shop = alt.id
