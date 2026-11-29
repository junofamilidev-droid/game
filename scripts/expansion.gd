extends RefCounted
## Croissance : statut de l'entreprise, ouvertures, franchises, laboratoires, baux.

const D := preload("res://scripts/data.gd")
const Staff := preload("res://scripts/staff.gd")
const Supply := preload("res://scripts/supply.gd")
const Market := preload("res://scripts/market.gd")


# --- Statut -----------------------------------------------------------------
static func footprint(sim) -> Dictionary:
	var shops := 0
	var outlets := 0
	var cities := {}
	var countries := {}
	for s in sim.player_shops():
		outlets += 1
		if not s.franchise:
			shops += 1
		var c: String = sim.districts[s.district].city
		cities[c] = true
		countries[D.CITIES[c].country] = true
	return {"shops": shops, "outlets": outlets, "cities": cities.size(), "countries": countries.size()}


static func meets(fp: Dictionary, req: Dictionary) -> bool:
	for k in req:
		if fp.get(k, 0) < req[k]:
			return false
	return true


static func compute_tier(sim) -> int:
	## Le statut ne redescend jamais (la notoriété acquise reste).
	var fp = footprint(sim)
	var t: int = sim.tier
	while t + 1 < D.TIERS.size() and meets(fp, D.TIERS[t + 1].req):
		t += 1
	return t


static func update_tier(sim) -> void:
	var t = compute_tier(sim)
	while sim.tier < t:
		sim.tier += 1
		var tier: Dictionary = D.TIERS[sim.tier]
		sim._say("Nouveau statut : %s ! %s" % [tier.name, tier.perks], "good")
		sim.notify("Nouveau statut : %s" % tier.name, tier.perks, "good")


static func has_unlock(sim, key: String) -> bool:
	for i in range(sim.tier + 1):
		if key in D.TIERS[i].unlocks:
			return true
	return false


# --- Ouvertures -------------------------------------------------------------
static func site_rent(sim, dist_id: String, site: int) -> float:
	var d: Dictionary = sim.districts[dist_id]
	return d.rent * d.sites[site].rent


static func open_cost(sim, dist_id: String, site: int, franchise: bool = false) -> float:
	## Coût d'une ouverture (aménagement + implantation dans une nouvelle ville / un nouveau pays).
	var city: String = sim.districts[dist_id].city
	var cost := 0.0 if franchise else D.OPEN_COST * site_rent(sim, dist_id, site)
	if not city in sim.player_cities():
		cost += D.CITIES[city].entry
		var country: String = D.CITIES[city].country
		if not country in sim.player_countries():
			cost += D.COUNTRIES[country].entry
	return cost


static func can_enter(sim, dist_id: String) -> String:
	## Renvoie "" si l'implantation est permise, sinon la raison.
	var city: String = sim.districts[dist_id].city
	if city == D.HOME_CITY or city in sim.player_cities():
		return ""
	var country: String = D.CITIES[city].country
	if country == D.CITIES[D.HOME_CITY].country:
		return "" if has_unlock(sim, "other_cities") else "Statut « Chaîne locale » requis (3 boutiques)"
	if country in sim.player_countries():
		return ""
	return "" if has_unlock(sim, "international") else "Statut « Enseigne nationale » requis"


static func open_shop(sim, dist_id: String, site: int) -> Dictionary:
	if sim.site_owner(dist_id, site) != null:
		sim._say("Cet emplacement est déjà occupé.", "bad")
		return {}
	var why = can_enter(sim, dist_id)
	if why != "":
		sim._say(why + ".", "bad")
		return {}
	if not sim._spend(open_cost(sim, dist_id, site)):
		return {}
	var s: Dictionary = sim._open_shop_for(0, dist_id, site)
	Staff.starter_team(sim, s)
	Supply.ensure(sim, sim.districts[dist_id].city)
	_apply_brand(sim, s)
	sim._stat("shops_opened")
	sim._say("Nouvelle boutique : %s." % sim.shop_label(s), "good")
	update_tier(sim)
	return s


static func open_franchise(sim, dist_id: String, site: int) -> Dictionary:
	if not has_unlock(sim, "franchise"):
		sim._say("La franchise nécessite le statut « Enseigne régionale ».", "bad")
		return {}
	if sim.site_owner(dist_id, site) != null:
		return {}
	var n_fr: int = sim.player_shops().filter(func(x): return x.franchise).size()
	if n_fr >= sim.own_shops().size() * D.FRANCHISES_PER_SHOP:
		sim._say("Votre réseau ne peut encadrer que %d franchisés par boutique en propre." % D.FRANCHISES_PER_SHOP, "bad")
		return {}
	var why = can_enter(sim, dist_id)
	if why != "":
		sim._say(why + ".", "bad")
		return {}
	var entry = open_cost(sim, dist_id, site, true)
	if not sim._spend(entry):
		return {}
	var s: Dictionary = sim._open_shop_for(0, dist_id, site)
	s.franchise = true
	s.franchise_q = snappedf(sim.rng.randf_range(0.82, 1.08), 0.01)
	s.ai_staff = {"bakers": 1, "sellers": 1}
	_apply_brand(sim, s)
	sim.firms[0].cash += D.FRANCHISE_FEE
	sim._stat("franchises")
	sim._say("Franchise ouverte : %s (droit d'entrée encaissé : %s, qualité du franchisé %d %%)." \
		% [sim.shop_label(s), sim.format_money(D.FRANCHISE_FEE), int(s.franchise_q * 100)], "good")
	update_tier(sim)
	return s


static func _apply_brand(sim, s: Dictionary) -> void:
	s.position = sim.brand_position
	s.catalog = sim.brand_catalog.filter(func(p): return sim.unlocked[p]).slice(0, D.SHOP_LEVELS[s.level].slots)
	for pid in D.PRODUCT_ORDER:
		s.prices[pid] = snappedf(Market.anchored_ref(sim, s, pid), 0.05 if D.PRODUCTS[pid].base_price < 5 else 0.5)
	for pid in s.catalog:
		s.plan[pid] = int(round(Market.forecast(sim, s, pid)))


static func close_shop(sim, shop: Dictionary) -> bool:
	if sim.player_shops().filter(func(x): return not x.franchise).size() <= 1 and not shop.franchise:
		sim._say("Impossible de fermer votre dernière boutique.", "bad")
		return false
	var refund := 0.0
	if shop.franchise:
		var fee: float = D.FRANCHISE_FEE * 0.5
		sim.firms[0].cash -= fee
		sim.pending_fees += fee
		sim._say("Franchise %s résiliée : indemnité de %s." % [sim.shop_label(shop), sim.format_money(fee)], "info")
	else:
		refund = sim.shop_value(shop) * 0.4
		sim.firms[0].cash += refund
		sim._say("Boutique %s cédée pour %s." % [sim.shop_label(shop), sim.format_money(refund)], "info")
	sim.shops.erase(shop)
	return true


# --- Laboratoires centraux --------------------------------------------------
static func can_build_lab(sim, city: String) -> String:
	if sim.labs.get(city, false):
		return "Déjà construit"
	if not has_unlock(sim, "lab"):
		return "Statut « Chaîne locale » requis"
	var n: int = sim.player_shops().filter(func(s): return not s.franchise and sim.districts[s.district].city == city).size()
	if n < 3:
		return "3 boutiques en propre dans la ville requises"
	return ""


static func build_lab(sim, city: String) -> bool:
	var why = can_build_lab(sim, city)
	if why != "":
		sim._say(why + ".", "bad")
		return false
	if not sim._spend(D.LAB_COST):
		return false
	sim.labs[city] = true
	sim._stat("labs")
	sim._say("Laboratoire central inauguré à %s : production +%d %%, ingrédients −%d %%." \
		% [D.CITIES[city].name, int((D.LAB_EFFICIENCY - 1.0) * 100), int((1.0 - D.LAB_INGREDIENTS) * 100)], "good")
	return true


# --- Baux -------------------------------------------------------------------
static func leases(sim) -> void:
	for s in sim.player_shops():
		if s.franchise or s.lease_end != sim.day:
			continue
		if s.get("outbid_by", -1) >= 0:
			sim.queue_decision_lease(s)
			continue
		var inc = sim.rng.randf_range(1.0, 1.15)
		s.rent_factor *= inc
		s.lease_end = sim.day + D.LEASE_DAYS
		sim._say("Bail renouvelé pour la boutique %s (loyer %+d %%)." % [sim.shop_label(s), int((inc - 1.0) * 100)], "info")
