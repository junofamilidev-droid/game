extends RefCounted
## Stratégie automatique simple utilisée par les tests : prix à la référence,
## production calée sur la demande, expansion et rachats opportunistes.

const D := preload("res://scripts/data.gd")
const Contracts := preload("res://scripts/contracts.gd")


static func turn(sim) -> void:
	if not sim.pending_decision.is_empty():
		sim.resolve_decision(sim.rng.randi() % sim.pending_decision.options.size())
	for o in sim.contract_offers.duplicate():
		var shop: Dictionary = Contracts.best_shop(sim, o)
		if sim.contracts.size() < 3 and Contracts.spare_capacity(sim, shop) > o.qty * D.PRODUCTS[o.pid].labor * 1.2:
			sim.accept_contract(o.id)
	if sim.study_until == 0 and sim.cash() > 4000.0:
		sim.commission_study()
	for pid in D.PRODUCT_ORDER:
		if not sim.unlocked[pid] and sim.cash() > D.PRODUCTS[pid].unlock * 2.0:
			sim.unlock_product(pid)
	for s in sim.player_shops():
		for pid in D.PRODUCT_ORDER:
			# Prix légèrement sous la référence du quartier.
			sim.set_price(s, pid, snappedf(sim.ref_price(pid, s.district) * 1.0, 0.05))
			sim.set_plan(s, pid, int(ceil(sim.forecast(s, pid) * 1.08)))
		var per_baker: float = D.BAKER_POINTS * D.OVEN_LEVELS[s.oven].mult
		var need_bakers := maxi(1, int(ceil(sim.planned_labor(s) / per_baker - 0.25)))
		while s.bakers < need_bakers and sim.cash() > 3000.0:
			sim.hire(s, "baker")
		if s.bakers > need_bakers + 1:
			sim.fire(s, "baker")
		var units := 0
		for pid in D.PRODUCT_ORDER:
			units += s.plan[pid]
		var need_sellers := maxi(1, int(ceil(units / D.SELLER_CAPACITY - 0.25)))
		while s.sellers < need_sellers and sim.cash() > 3000.0:
			sim.hire(s, "seller")
		if s.sellers > need_sellers + 1:
			sim.fire(s, "seller")
		if s.bakers >= 3 and s.oven + 1 < D.OVEN_LEVELS.size() and sim.cash() > D.OVEN_LEVELS[s.oven + 1].cost * 2:
			sim.upgrade_oven(s)
		if s.level + 1 < D.SHOP_LEVELS.size() and sim.cash() > D.SHOP_LEVELS[s.level + 1].cost * 2.5:
			sim.upgrade_shop(s)
	sim.set_marketing(clampf(sim.cash() / 200.0, 0.0, 100.0 * sim.player_shops().size()))
	if sim.training + 1 < D.TRAINING_LEVELS.size() and sim.cash() > D.TRAINING_LEVELS[sim.training + 1].cost * 2.5:
		sim.upgrade_training()
	# Expansion : quartier le plus peuplé encore libre pour nous.
	for dist in D.DISTRICT_ORDER:
		if sim.player_shop_in(dist).is_empty() and sim.cash() > sim.open_cost(dist) * 2.0:
			sim.open_shop(dist)
			break
	# Rachat opportuniste des concurrents en difficulté.
	for f in sim.rivals():
		if sim.distressed(f.id) and sim.cash() > sim.firm_price(f.id) * 1.5:
			sim.buy_firm(f.id)
			break
