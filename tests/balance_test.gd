extends SceneTree
## Test d'équilibrage headless :
##   godot --headless --path . --script res://tests/balance_test.gd
## Fait jouer une stratégie passive et une stratégie d'expansion sur plusieurs graines.

const Sim := preload("res://scripts/simulation.gd")
const D := preload("res://scripts/data.gd")
const Bot := preload("res://tests/bot.gd")

var verbose := OS.get_cmdline_user_args().has("--verbose")


func _init() -> void:
	var ok := true
	for difficulty in ["facile", "normal", "difficile"]:
		for strategy in ["passive", "active"]:
			var lines: Array = []
			var wins := 0
			for seed_value in range(5):
				var r := _play(strategy, seed_value, 700, difficulty)
				lines.append(r.text)
				wins += 1 if r.won else 0
			# La stratégie active doit gagner (presque) toujours en facile/normal, souvent en difficile.
			if strategy == "active" and wins < (3 if difficulty == "difficile" else 5):
				ok = false
			print("%s / %s : %d/5 victoires\n  %s" % [difficulty, strategy, wins, "\n  ".join(lines)])
	ok = _test_save_roundtrip() and ok
	print("OK" if ok else "ÉCHEC")
	quit(0 if ok else 1)


func _play(strategy: String, seed_value: int, max_days: int, difficulty: String = "normal") -> Dictionary:
	var sim := Sim.new(seed_value, difficulty)
	var first_win := 0
	for i in range(max_days):
		if strategy == "active":
			Bot.turn(sim)
		sim.advance_day()
		if verbose and seed_value == 0 and strategy == "active" and i % 25 == 0:
			_dump(sim)
		if sim.game_over:
			return {"won": false, "text": "faillite j%d" % sim.day}
		if first_win == 0 and (sim.victories.fortune or sim.victories.domination or sim.victories.monopole):
			first_win = sim.day
	var wins: Array = sim.victories.keys().filter(func(k): return sim.victories[k])
	var alive: Array = sim.rivals().map(func(f): return "%s:%d" % [f.name.left(6), sim.shops_of(f.id).size()])
	return {"won": first_win > 0, "text": "1re victoire j%d %s | valeur %s | part %d%% | %d boutiques | mission %d | score %d | rivaux %s" % [
		first_win, wins, Sim.format_money(sim.company_value()), sim.city_share * 100,
		sim.player_shops().size(), sim.mission_index, sim.score(), alive]}


func _dump(sim) -> void:
	print("   j%d cash %s val %s part %d%% rep %d boutiques %d formation %d | %s" % [sim.day,
		Sim.format_money(sim.cash()), Sim.format_money(sim.company_value()), sim.city_share * 100,
		sim.firms[0].reputation, sim.player_shops().size(), sim.training,
		sim.rivals().map(func(f): return "%s %d %s" % [f.name.left(6), sim.shops_of(f.id).size(), Sim.format_money(f.cash)])])


func _test_save_roundtrip() -> bool:
	var a := Sim.new(42)
	for i in range(40):
		a.advance_day()
	var path := "user://test_save.bin"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_var(a.to_dict())
	f.close()
	var b := Sim.new(1, "facile")
	var ok: bool = b.from_dict(FileAccess.open(path, FileAccess.READ).get_var())
	ok = ok and b.day == a.day and is_equal_approx(b.cash(), a.cash()) and b.shops.size() == a.shops.size()
	ok = ok and typeof(b.shops[0].bakers) == TYPE_INT and b.difficulty == a.difficulty and b.diff.score == a.diff.score
	b.advance_day()
	print("sauvegarde : %s (jour %d, %d boutiques)" % ["OK" if ok else "ÉCHEC", b.day, b.shops.size()])
	return ok
