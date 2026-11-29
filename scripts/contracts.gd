extends RefCounted
## Contrats professionnels : livraisons quotidiennes à prix négocié, pénalités en cas de manque.

const D := preload("res://scripts/data.gd")
const C := preload("res://scripts/content.gd")


static func refresh_offers(sim) -> void:
	sim.contract_offers = sim.contract_offers.filter(func(o): return o.expires >= sim.day)
	var busy: Array = sim.contracts.map(func(c): return c.client) + sim.contract_offers.map(func(o): return o.client)
	var n_shops: int = sim.player_shops().size()
	var tries := 0
	while sim.contract_offers.size() < C.MAX_OFFERS and tries < 12:
		tries += 1
		var client: Dictionary = C.CLIENTS[sim.rng.randi() % C.CLIENTS.size()]
		if client.name in busy:
			continue
		var products: Array = client.products.filter(func(p): return sim.unlocked[p])
		if products.is_empty():
			continue
		var pid: String = products[sim.rng.randi() % products.size()]
		var r: Array = C.CONTRACT_QTY[pid]
		var qty := maxi(1, int(sim.rng.randi_range(r[0], r[1]) * (0.6 + 0.2 * mini(n_shops, 5))))
		var step := 0.05 if D.PRODUCTS[pid].base_price < 5.0 else 0.5
		var price := snappedf(sim.ref_price(pid, client.district) * sim.rng.randf_range(0.8, 0.95), step)
		sim.contract_offers.append({"id": sim.next_contract_id, "client": client.name, "district": client.district,
			"pid": pid, "qty": qty, "days": sim.rng.randi_range(2, 6) * 7, "price": price,
			"penalty": snappedf(price * 1.5, 0.05), "expires": sim.day + 10})
		sim.next_contract_id += 1
		busy.append(client.name)


static func contract_labor(sim, shop_id: int) -> float:
	var total := 0.0
	for c in sim.contracts:
		if c.shop == shop_id:
			total += c.qty * D.PRODUCTS[c.pid].labor
	return total


static func spare_capacity(sim, shop: Dictionary) -> float:
	return sim.capacity(shop) - sim.planned_labor(shop) - contract_labor(sim, shop.id)


static func best_shop(sim, offer: Dictionary) -> Dictionary:
	var local: Dictionary = sim.player_shop_in(offer.district)
	if not local.is_empty():
		return local
	var best: Dictionary = {}
	for s in sim.player_shops():
		if best.is_empty() or spare_capacity(sim, s) > spare_capacity(sim, best):
			best = s
	return best


static func delivery_price(sim, offer: Dictionary, shop: Dictionary) -> float:
	## Livrer depuis un autre quartier coûte 10 % du prix (transport).
	return offer.price * (1.0 if shop.district == offer.district else 0.9)


static func accept(sim, offer_id: int) -> bool:
	if sim.contracts.size() >= C.MAX_CONTRACTS:
		sim._say("Vous honorez déjà %d contrats : c'est le maximum." % C.MAX_CONTRACTS, "bad")
		return false
	for o in sim.contract_offers:
		if o.id != offer_id:
			continue
		var shop := best_shop(sim, o)
		var c: Dictionary = o.duplicate()
		c.shop = shop.id
		c.price = delivery_price(sim, o, shop)
		c.days_left = o.days
		c.delivered = 0
		c.required = 0
		sim.contracts.append(c)
		sim.contract_offers.erase(o)
		sim._say("Contrat signé avec %s : %d %s/jour pendant %d jours (livré par la boutique du %s)." \
			% [c.client, c.qty, D.PRODUCTS[c.pid].name.to_lower(), c.days, D.DISTRICTS[shop.district].name], "good")
		return true
	return false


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
	var left := delivered.duplicate()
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
	for c in sim.contracts:
		if sim.shop_by_id(c.shop).is_empty() or sim.shop_by_id(c.shop).firm != 0:
			c.shop = best_shop(sim, c).id
