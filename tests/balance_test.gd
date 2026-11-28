extends SceneTree
## Test d'équilibrage headless :
##   godot --headless --path . --script res://tests/balance_test.gd
## Fait jouer une stratégie « passive » et une stratégie « active » sur plusieurs graines.

const Sim := preload("res://scripts/simulation.gd")


func _init() -> void:
	var ok := true
	for strategy in ["passive", "active"]:
		var results: Array = []
		for seed_value in range(8):
			results.append(_play(strategy, seed_value, 600))
		print("%-8s %s" % [strategy, results])
		if strategy == "active":
			for r in results:
				ok = ok and r.begins_with("victoire")
	_test_save_roundtrip()
	print("OK" if ok else "ÉCHEC : la stratégie active devrait gagner")
	quit(0 if ok else 1)


func _play(strategy: String, seed_value: int, max_days: int) -> String:
	var sim := Sim.new(seed_value)
	for i in range(max_days):
		if strategy == "active":
			_active_turn(sim)
		sim.advance_day()
		if sim.game_over:
			return "faillite j%d" % sim.day
		if sim.victory:
			return "victoire j%d" % sim.day
	return "j%d %s rep %d" % [sim.day, Sim.format_money(sim.cash), sim.reputation]


func _active_turn(sim) -> void:
	for id in Sim.PRODUCT_ORDER:
		if not sim.unlocked[id] and sim.cash > Sim.PRODUCTS[id].unlock * 2.0:
			sim.unlock_product(id)
		sim.set_plan(id, int(ceil(sim.expected_demand(id) * 1.08)))
	sim.set_marketing(clampf(sim.cash / 100.0, 0.0, 250.0))
	while sim.planned_labor() > sim.capacity() and sim.cash > 2000.0:
		sim.hire("baker")
	while sim.expected_customers() * 1.1 > sim.service_capacity() and sim.cash > 2000.0:
		sim.hire("seller")
	if sim.oven_level + 1 < Sim.OVEN_LEVELS.size() and sim.cash > Sim.OVEN_LEVELS[sim.oven_level + 1].cost * 1.5 \
			and sim.planned_labor() > sim.capacity() * 0.8:
		sim.upgrade_oven()
	if sim.shop_level + 1 < Sim.SHOP_LEVELS.size() and sim.cash > Sim.SHOP_LEVELS[sim.shop_level + 1].cost * 1.4:
		sim.upgrade_shop()


func _test_save_roundtrip() -> void:
	var a := Sim.new(42)
	for i in range(30):
		a.advance_day()
	var json := JSON.stringify(a.to_dict())
	var b := Sim.new(1)
	b.from_dict(JSON.parse_string(json))
	assert(b.day == a.day and is_equal_approx(b.cash, a.cash) and b.plan.baguette == a.plan.baguette)
	print("sauvegarde : OK (jour %d)" % b.day)
