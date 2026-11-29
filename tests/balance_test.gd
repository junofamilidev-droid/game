extends SceneTree
## Test d'équilibrage headless :
##   godot --headless --path . --script res://tests/balance_test.gd
## Vérifie que l'ancienne recette « naïve » ne suffit plus à gagner, que la stratégie experte
## (adapter vitrine et positionnement, recruter, s'étendre) mène à l'Empire, et que la
## sauvegarde est fidèle. Ajouter « -- --quick » pour une version courte.

const Sim := preload("res://scripts/simulation.gd")
const Bot := preload("res://tests/bot.gd")

var quick := OS.get_cmdline_user_args().has("--quick")


func _init() -> void:
	var ok := true
	var days := 500 if quick else 800
	var seeds: Array = [1] if quick else [1, 2, 3]
	for strategy in ["auto", "naive", "expert"]:
		var wins := 0
		var empires := 0
		for seed_value in seeds:
			var r := _play(strategy, seed_value, days, "normal")
			print("  %-6s graine %d : %s" % [strategy, seed_value, r.text])
			wins += 1 if r.won else 0
			empires += 1 if r.empire else 0
		if strategy != "expert" and wins > 0:
			ok = false
			print("ÉCHEC : la stratégie %s ne devrait pas gagner" % strategy)
		if strategy == "expert" and not quick and empires < seeds.size() - 1:
			ok = false
			print("ÉCHEC : la stratégie experte devrait atteindre l'Empire")
	ok = _test_save_roundtrip() and ok
	print("OK" if ok else "ÉCHEC")
	quit(0 if ok else 1)


func _play(strategy: String, seed_value: int, max_days: int, difficulty: String) -> Dictionary:
	var sim := Sim.new(seed_value, difficulty)
	var empire_day := 0
	for i in range(max_days):
		if strategy == "auto":
			# Joueur passif : seul le pilotage automatique travaille.
			if not sim.pending_decision.is_empty():
				sim.resolve_decision(0)
		else:
			Bot.turn(sim, strategy)
		sim.advance_day()
		if sim.game_over:
			return {"won": false, "empire": false, "text": "faillite au jour %d" % sim.day}
		if empire_day == 0 and sim.victories.empire:
			empire_day = sim.day
	var wins: Array = sim.victories.keys().filter(func(k): return sim.victories[k])
	return {"won": wins.size() > 0, "empire": empire_day > 0,
		"text": "%s · Empire %s · valeur %s · %d points de vente · %d villes · part nationale %d %% · victoires %s" % [
			sim.tier_name(), ("jour %d" % empire_day) if empire_day > 0 else "non", Sim.format_money(sim.company_value()),
			sim.player_shops().size(), sim.player_cities().size(), sim.country_share * 100, wins]}


func _test_save_roundtrip() -> bool:
	var a := Sim.new(42)
	for i in range(60):
		Bot.turn(a, "expert")
		a.advance_day()
	var path := "user://test_save.bin"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_var(a.to_dict())
	f.close()
	var b := Sim.new(1, "facile")
	var ok: bool = b.from_dict(FileAccess.open(path, FileAccess.READ).get_var())
	ok = ok and b.day == a.day and is_equal_approx(b.cash(), a.cash()) and b.shops.size() == a.shops.size()
	ok = ok and b.own_shops()[0].staff.size() == a.own_shops()[0].staff.size() and b.difficulty == a.difficulty
	ok = ok and b.warehouses.keys() == a.warehouses.keys()
	b.advance_day()
	print("sauvegarde : %s (jour %d, %d boutiques)" % ["OK" if ok else "ÉCHEC", b.day, b.shops.size()])
	return ok
