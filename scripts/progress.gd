extends RefCounted
## Évaluation des conditions (missions, succès) et avancement de la campagne.

const D := preload("res://scripts/data.gd")
const C := preload("res://scripts/content.gd")


static func check(sim, cond: String) -> bool:
	var parts := cond.split(":")
	var kind: String = parts[0]
	var arg: String = parts[1] if parts.size() > 1 else ""
	var won: bool = sim.victories.values().has(true)
	match kind:
		"plan_ok":
			for s in sim.player_shops():
				for pid in ["baguette", "croissant"]:
					if s.plan[pid] < sim.forecast(s, pid) * 0.9:
						return false
			return true
		"unlocked":
			return sim.unlocked.get(arg, false)
		"rep":
			return sim.firms[0].reputation >= float(arg)
		"study":
			return sim.study_until > 0
		"shops":
			return sim.player_shops().size() >= int(arg)
		"share":
			return sim.city_share >= float(arg)
		"value":
			return sim.company_value() >= float(arg)
		"training":
			return sim.training >= int(arg)
		"level":
			return sim.player_shops().any(func(s): return s.level >= int(arg))
		"victory":
			return sim.victories.get(arg, false)
		"victory_before":
			return won and sim.stats.get("first_victory_day", 99999) <= int(arg)
		"victory_noloan":
			return won and sim.stats.get("loans_taken", 0) == 0
		"victory_diff":
			return won and sim.difficulty == arg
		_:
			# Compteurs de statistiques : contracts, acquisitions, firms_bought, rivals_bankrupt…
			return sim.stats.get(kind, 0) >= int(arg)


static func current_mission(sim) -> Dictionary:
	if sim.mission_index >= C.MISSIONS.size():
		return {}
	return C.MISSIONS[sim.mission_index]


static func update_missions(sim) -> void:
	## Valide la mission en cours (et les suivantes si elles sont déjà remplies).
	var guard := 0
	while guard < 5:
		guard += 1
		var m := current_mission(sim)
		if m.is_empty() or not check(sim, m.cond):
			return
		sim.firms[0].cash += m.reward
		sim.mission_index += 1
		sim.notify("Objectif atteint : %s" % m.title, "Récompense : %s" % sim.format_money(m.reward), "good")
		sim._say("Objectif « %s » atteint : +%s." % [m.title, sim.format_money(m.reward)], "good")
