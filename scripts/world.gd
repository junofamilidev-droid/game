extends RefCounted
## Construction du monde : villes, quartiers, emplacements et enseignes de départ.

const D := preload("res://scripts/data.gd")


static func build(sim) -> void:
	sim.districts = {}
	sim.district_order = []
	for city_id in D.CITY_ORDER:
		var city: Dictionary = D.CITIES[city_id]
		for entry in city.districts:
			var id: String = "%s/%s" % [city_id, entry[0]]
			var arch: Dictionary = D.ARCHETYPES[entry[2]]
			var sites: Array = []
			for t in entry[4]:
				var st: Dictionary = D.SITE_TYPES[t]
				sites.append({"type": t, "name": st.name, "traffic": st.traffic, "rent": st.rent})
			sim.districts[id] = {"id": id, "city": city_id, "key": entry[0], "name": entry[1],
				"archetype": entry[2], "pop": float(entry[3]), "sites": sites,
				"wealth": arch.wealth * city.wealth, "rent": arch.rent * city.rent}
			sim.district_order.append(id)


static func spawn_competitors(sim) -> void:
	for c in D.START_COMPETITORS:
		var f: Dictionary = sim._add_firm(c.name, c.personality, c.cash, c.reputation, c.leader, c.country)
		for loc in c.shops:
			var dist: String = "%s/%s" % [loc[0], loc[1]]
			var site: int = sim.free_site(dist)
			if site >= 0:
				sim._open_shop_for(f.id, dist, site)


static func district_label(sim, dist_id: String) -> String:
	var d: Dictionary = sim.districts[dist_id]
	return "%s (%s)" % [d.name, D.CITIES[d.city].name]
