extends RefCounted
## Personnel nommé : recrutement, compétences, salaires, moral, fatigue, départs.
## Seules les boutiques du joueur ont des employés nommés ; les concurrents et franchisés
## raisonnent en effectifs (ai_staff).

const D := preload("res://scripts/data.gd")


# --- Création ---------------------------------------------------------------
static func expected_salary(role: String, skill: float) -> float:
	return D.ROLES[role].base_salary * pow(skill, 1.3)


static func make(sim, role: String, skill: float, city: String) -> Dictionary:
	var e := {"id": sim.next_employee_id, "role": role, "skill": snappedf(skill, 0.01),
		"name": "%s %s" % [D.FIRST_NAMES[sim.rng.randi() % D.FIRST_NAMES.size()],
			D.LAST_NAMES[sim.rng.randi() % D.LAST_NAMES.size()]],
		"salary": snappedf(expected_salary(role, skill) * sim.rng.randf_range(0.95, 1.12) * _city_wage(city), 1.0),
		"morale": 70.0, "fatigue": 0.0, "hired": sim.day, "city": city}
	sim.next_employee_id += 1
	return e


static func _city_wage(city: String) -> float:
	return 1.0 + (D.CITIES[city].wealth - 1.0) * 0.7


static func refresh_candidates(sim) -> void:
	## Chaque semaine, de nouveaux candidats se présentent dans chaque ville où vous êtes présent.
	sim.candidates = sim.candidates.filter(func(c): return c.expires >= sim.day)
	for city in sim.player_cities():
		var here: Array = sim.candidates.filter(func(c): return c.city == city)
		var own: int = sim.own_shops().filter(func(x): return sim.city_of(x) == city).size()
		var n: int = mini(10, 4 + own / 2) - here.size()
		for i in range(maxi(0, n)):
			var r = sim.rng.randf()
			var role := "boulanger" if r < 0.42 else ("vendeur" if r < 0.78 else ("chef" if r < 0.9 else "gerant"))
			var skill = clampf(sim.rng.randfn(1.0, 0.18), 0.6, 1.55)
			var c = make(sim, role, skill, city)
			c.expires = sim.day + 14
			sim.candidates.append(c)


# --- Capacités --------------------------------------------------------------
static func efficiency(e: Dictionary) -> float:
	return 1.0 - e.fatigue / 250.0


static func production(sim, shop: Dictionary) -> float:
	## Points de travail disponibles par jour (avant four, laboratoire et événements).
	if shop.firm != 0 or shop.franchise:
		return shop.ai_staff.bakers * D.ROLES.boulanger.output
	var total := 0.0
	for e in shop.staff:
		if e.role == "boulanger" or e.role == "chef":
			total += D.ROLES[e.role].output * e.skill * efficiency(e)
	return total


static func service(sim, shop: Dictionary) -> float:
	if shop.firm != 0 or shop.franchise:
		return shop.ai_staff.sellers * D.ROLES.vendeur.output
	var total := 0.0
	for e in shop.staff:
		if e.role == "vendeur":
			total += D.ROLES.vendeur.output * e.skill * efficiency(e)
	return total


static func quality_bonus(shop: Dictionary) -> float:
	## Multiplicateur de qualité apporté par l'équipe (chef et habileté moyenne).
	if shop.firm != 0 or shop.franchise:
		return 1.0
	var bonus := 1.0
	var skills := 0.0
	var n := 0
	for e in shop.staff:
		if e.role == "chef":
			bonus += 0.12 + 0.2 * (e.skill - 1.0)
		if e.role == "boulanger" or e.role == "chef":
			skills += e.skill
			n += 1
	if n > 0:
		bonus *= 0.9 + 0.1 * (skills / n)
	return bonus


static func has_role(shop: Dictionary, role: String) -> bool:
	return shop.get("staff", []).any(func(e): return e.role == role)


static func count(shop: Dictionary, role: String) -> int:
	return shop.get("staff", []).filter(func(e): return e.role == role).size()


static func wages(sim, shop: Dictionary) -> float:
	var pos: Dictionary = D.POSITIONS[shop.position]
	if shop.firm != 0 or shop.franchise:
		return (shop.ai_staff.bakers * D.ROLES.boulanger.base_salary + shop.ai_staff.sellers * D.ROLES.vendeur.base_salary) * pos.wage
	var total := 0.0
	for e in shop.staff:
		total += e.salary
	return total * pos.wage * sim.salary_mult


# --- Vie quotidienne --------------------------------------------------------
static func daily(sim, shop: Dictionary, prod_load: float, sales_load: float) -> void:
	## Met à jour fatigue et moral selon la charge de travail ; gère les démissions.
	if shop.firm != 0 or shop.franchise:
		return
	var profitable: bool = sim._avg(shop.profit_hist) > 0.0
	var manager = has_role(shop, "gerant")
	for e in shop.staff.duplicate():
		var load = sales_load if e.role == "vendeur" else (prod_load if e.role != "gerant" else 0.8)
		if load > 0.95:
			e.fatigue = clampf(e.fatigue + (load - 0.9) * 30.0, 0.0, 100.0)
		else:
			e.fatigue = maxf(0.0, e.fatigue - 6.0)
		var pay: float = e.salary / expected_salary(e.role, e.skill)
		var target: float = 62.0 + (pay - 1.0) * 90.0 - e.fatigue * 0.45 + (6.0 if profitable else -6.0) \
			+ (5.0 if manager and e.role != "gerant" else 0.0)
		if sim.day <= sim.strike_until:
			target -= 10.0
		e.morale = clampf(e.morale + (target - e.morale) * 0.08, 0.0, 100.0)
		if e.morale < 25.0 and sim.rng.randf() < 0.04:
			shop.staff.erase(e)
			sim._say("%s (%s) démissionne de la boutique %s : moral au plus bas." \
				% [e.name, D.ROLES[e.role].name.to_lower(), sim.shop_label(shop)], "bad")
			sim.notify("Démission", "%s quitte la boutique %s" % [e.name, sim.shop_label(shop)], "bad")


# --- Actions du joueur ------------------------------------------------------
static func hire(sim, cand_id: int, shop: Dictionary) -> bool:
	for c in sim.candidates:
		if c.id != cand_id:
			continue
		if c.role == "chef" and has_role(shop, "chef"):
			sim._say("Cette boutique a déjà un chef boulanger.", "bad")
			return false
		if c.role == "gerant" and has_role(shop, "gerant"):
			sim._say("Cette boutique a déjà un gérant.", "bad")
			return false
		if not sim._spend(D.HIRE_FEE):
			return false
		sim.candidates.erase(c)
		var e: Dictionary = c.duplicate()
		e.erase("expires")
		e.hired = sim.day
		e.morale = 72.0
		shop.staff.append(e)
		sim._say("%s rejoint la boutique %s comme %s." % [e.name, sim.shop_label(shop), D.ROLES[e.role].name.to_lower()], "good")
		return true
	return false


static func find(sim, emp_id: int) -> Array:
	## Renvoie [boutique, employé] ou [] si introuvable.
	for s in sim.player_shops():
		for e in s.staff:
			if e.id == emp_id:
				return [s, e]
	return []


static func fire(sim, emp_id: int) -> bool:
	var f = find(sim, emp_id)
	if f.is_empty():
		return false
	var shop: Dictionary = f[0]
	var e: Dictionary = f[1]
	if (e.role == "boulanger" or e.role == "vendeur") and count(shop, e.role) <= 1 \
			and not (e.role == "boulanger" and has_role(shop, "chef")):
		sim._say("Il faut garder au moins une personne à ce poste.", "bad")
		return false
	var fee: float = e.salary * D.SEVERANCE_DAYS
	sim.firms[0].cash -= fee
	sim.pending_fees += fee
	shop.staff.erase(e)
	for other in shop.staff:
		other.morale = maxf(0.0, other.morale - 4.0)
	sim._say("%s est licencié·e (indemnité %s)." % [e.name, sim.format_money(fee)], "info")
	return true


static func give_raise(sim, emp_id: int) -> bool:
	var f = find(sim, emp_id)
	if f.is_empty():
		return false
	var e: Dictionary = f[1]
	e.salary = snappedf(e.salary * 1.1, 1.0)
	e.morale = minf(100.0, e.morale + 18.0)
	sim._say("Augmentation pour %s : %s/jour." % [e.name, sim.format_money(e.salary)], "good")
	return true


static func train(sim, emp_id: int) -> bool:
	var f = find(sim, emp_id)
	if f.is_empty():
		return false
	var e: Dictionary = f[1]
	if e.skill >= 1.6:
		sim._say("%s a atteint le sommet de son art." % e.name, "info")
		return false
	var cost: float = D.TRAIN_COST * (2.0 if e.role == "chef" else 1.0)
	if not sim._spend(cost):
		return false
	e.skill = minf(1.6, e.skill + 0.08)
	e.morale = minf(100.0, e.morale + 6.0)
	e.fatigue = minf(100.0, e.fatigue + 10.0)
	sim._say("%s suit une formation : compétence %.2f." % [e.name, e.skill], "good")
	return true


static func transfer(sim, emp_id: int, target: Dictionary) -> bool:
	var f = find(sim, emp_id)
	if f.is_empty() or f[0].id == target.id:
		return false
	var e: Dictionary = f[1]
	if (e.role == "chef" or e.role == "gerant") and has_role(target, e.role):
		sim._say("La boutique cible a déjà un %s." % D.ROLES[e.role].name.to_lower(), "bad")
		return false
	if count(f[0], e.role) <= 1 and (e.role == "boulanger" or e.role == "vendeur"):
		sim._say("La boutique d'origine ne peut pas se passer de son dernier %s." % D.ROLES[e.role].name.to_lower(), "bad")
		return false
	f[0].staff.erase(e)
	target.staff.append(e)
	e.morale = maxf(0.0, e.morale - 5.0)
	sim._say("%s est muté·e à la boutique %s." % [e.name, sim.shop_label(target)], "info")
	return true


static func starter_team(sim, shop: Dictionary) -> void:
	var city: String = sim.districts[shop.district].city
	for role in ["boulanger", "vendeur"]:
		var e = make(sim, role, sim.rng.randf_range(0.9, 1.05), city)
		shop.staff.append(e)
