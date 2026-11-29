extends RefCounted
## Évaluation des conditions (missions, succès) et avancement de la campagne.

const D := preload("res://scripts/data.gd")
const C := preload("res://scripts/content.gd")
const Market := preload("res://scripts/market.gd")


static func check(sim, cond: String) -> bool:
	var parts = cond.split(":")
	var kind: String = parts[0]
	var arg: String = parts[1] if parts.size() > 1 else ""
	var won: bool = sim.victories.values().has(true)
	match kind:
		"plan_ok":
			for s in sim.own_shops():
				var fc: Dictionary = Market.forecast_shop(sim, s).demand
				for pid in s.catalog:
					if fc.has(pid) and s.plan.get(pid, 0) < fc[pid] * 0.9:
						return false
			return true
		"recipes":
			return sim.unlocked.values().filter(func(v): return v).size() >= int(arg)
		"chefs":
			var n := 0
			for s in sim.own_shops():
				n += s.staff.filter(func(e): return e.role == "chef").size()
			return n >= int(arg)
		"tier":
			return sim.tier >= int(arg)
		"loyalty_card":
			return sim.loyalty_card
		"loyalty":
			return sim.player_shops().any(func(s): return s.loyalty >= float(arg))
		"labs":
			return sim.labs.size() >= int(arg)
		"cities":
			return sim.player_cities().size() >= int(arg)
		"countries":
			return sim.player_countries().size() >= int(arg)
		"unlocked":
			return sim.unlocked.get(arg, false)
		"rep":
			return sim.firms[0].reputation >= float(arg)
		"study":
			return sim.study_until > 0
		"shops":
			return sim.own_shops().size() >= int(arg)
		"share":
			return sim.city_share >= float(arg)
		"value":
			return sim.company_value() >= float(arg)
		"training":
			return sim.training >= int(arg)
		"level":
			return sim.own_shops().any(func(s): return s.level >= int(arg))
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
		var m = current_mission(sim)
		if m.is_empty() or not check(sim, m.cond):
			return
		sim.firms[0].cash += m.reward
		sim.mission_index += 1
		sim.notify("Objectif atteint : %s" % m.title, "Récompense : %s" % sim.format_money(m.reward), "good")
		sim._say("Objectif « %s » atteint : +%s." % [m.title, sim.format_money(m.reward)], "good")


const UI_TABS := {
	"staff": ["Équipes", "Recrutez, formez et motivez vos employés. Le pilotage automatique s'occupe du nécessaire, mais un chef boulanger fait toute la différence."],
	"market": ["Marché", "Explorez les quartiers : leur clientèle, les emplacements libres et le chiffre d'affaires que pourrait y faire une nouvelle boutique."],
	"rivals": ["Rivaux", "Vos concurrents ont un patron et une rancune. Surveillez leur rivalité et, avec une étude de marché, leurs intentions."],
	"contracts": ["Contrats", "Hôtels, cantines et bureaux proposent des livraisons quotidiennes : un volume régulier, mais des pénalités en cas de manque."],
	"supply": ["Achats", "Choisissez vos fournisseurs (prix, qualité, fiabilité) et surveillez l'entrepôt : les ingrédients se périment."],
	"expansion": ["Expansion", "Votre chemin vers l'empire : statuts, villes, pays, laboratoires centraux et franchises."],
}


static func update_ui(sim) -> void:
	var m: int = sim.mission_index
	var want := {
		"staff": m >= 3 or sim.day >= 10,
		"market": m >= 4 or sim.day >= 25,
		"rivals": m >= 5 or sim.day >= 40 or sim.rivals().any(func(f): return f.rivalry >= 30.0),
		"contracts": m >= 6 or sim.day >= 50,
		"supply": m >= 7 or sim.day >= 35 or not sim.emergency_last.is_empty(),
		"expansion": sim.tier >= 1 or m >= 7,
	}
	for k in want:
		if want[k] and not sim.ui_unlocked.get(k, false):
			sim.ui_unlocked[k] = true
			sim.notify("Nouvel onglet : %s" % UI_TABS[k][0], UI_TABS[k][1], "event")
			sim._say("Nouvel onglet disponible : %s. %s" % UI_TABS[k], "event")
