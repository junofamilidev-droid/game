extends "res://scripts/ui/page.gd"
## Expansion : statut de l'entreprise, présence par pays et par ville, laboratoires, franchises.

const Expansion := preload("res://scripts/expansion.gd")


func structure_key() -> String:
	var s = sim()
	return "%d|%d|%s|%s" % [s.tier, s.player_shops().size(), s.player_cities(), s.labs.keys()]


func build() -> void:
	var s = sim()

	# --- Échelle des statuts ---
	var tp := K.panel("Statut de l'entreprise")
	content.add_child(tp)
	var tb := K.body(tp)
	var fp: Dictionary = Expansion.footprint(s)
	tb.add_child(K.note("Aujourd'hui : %d boutique(s) en propre, %d point(s) de vente au total, %d ville(s), %d pays." \
		% [fp.shops, fp.outlets, fp.cities, fp.countries], K.TEXT, 14))
	for i in range(D.TIERS.size()):
		var t: Dictionary = D.TIERS[i]
		var reached: bool = s.tier >= i
		var row := K.hbox(12)
		row.add_child(K.cell(("✔ " if reached else ("➜ " if i == s.tier + 1 else "· ")) + t.name, 190,
			K.GOOD if reached else (K.ACCENT if i == s.tier + 1 else K.MUTED), 15))
		var col := K.vbox(2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(K.note(t.perks, K.TEXT if reached else K.MUTED, 13))
		if not reached and not t.req.is_empty():
			var parts: Array = []
			var labels := {"shops": "boutiques en propre", "outlets": "points de vente", "cities": "villes", "countries": "pays"}
			for k in t.req:
				parts.append("%d/%d %s" % [mini(fp.get(k, 0), t.req[k]), t.req[k], labels[k]])
			col.add_child(K.label("Requis : " + " · ".join(parts), K.MUTED, 12))
		row.add_child(col)
		tb.add_child(row)

	# --- Pays et villes ---
	var wp := K.panel("Le monde")
	content.add_child(wp)
	var wb := K.body(wp)
	for country in D.COUNTRY_ORDER:
		var cdef: Dictionary = D.COUNTRIES[country]
		var present: bool = country in s.player_countries()
		var head := K.hbox(10)
		head.add_child(K.label(cdef.name, K.ACCENT, 16))
		if not present and cdef.entry > 0:
			head.add_child(K.label("création d'une filiale : %s à la première ouverture" % money(cdef.entry), K.MUTED, 12))
		wb.add_child(head)
		for city in D.CITY_ORDER:
			if D.CITIES[city].country != country:
				continue
			wb.add_child(_city_row(city))
		wb.add_child(HSeparator.new())

	# --- Franchises ---
	var frp := K.panel("Réseau de franchisés")
	content.add_child(frp)
	var fb := K.body(frp)
	var frs: Array = s.player_shops().filter(func(x): return x.franchise)
	var cap: int = s.own_shops().size() * D.FRANCHISES_PER_SHOP
	fb.add_child(K.note("%d franchisé(s) sur %d possibles (%d par boutique en propre). Chaque franchisé verse %s à l'ouverture puis %d %% de son chiffre d'affaires. Ouvrez-en depuis l'onglet Marché." \
		% [frs.size(), cap, D.FRANCHISES_PER_SHOP, money(D.FRANCHISE_FEE), int(D.FRANCHISE_ROYALTY * 100)], K.MUTED, 13))
	if not s.has_unlock("franchise"):
		fb.add_child(K.label("Débloqué au statut « Enseigne régionale ».", K.BAD, 13))
	for f in frs:
		var row := K.hbox(10)
		row.add_child(K.cell(s.shop_label(f), 260, K.TEXT, 13))
		var info := K.cell("", 300, K.MUTED, 12)
		row.add_child(info)
		fb.add_child(row)
		bind(func(): info.text = "qualité %d %% · CA %s/j · redevance %s/j" % [int(f.franchise_q * 100),
			money(f.last.get("revenue", 0.0)), money(f.last.get("revenue", 0.0) * D.FRANCHISE_ROYALTY)])


func _city_row(city: String) -> Control:
	var s = sim()
	var row := K.hbox(10)
	var c: Dictionary = D.CITIES[city]
	var present: bool = city in s.player_cities()
	row.add_child(K.cell(("● " if present else "○ ") + c.name, 190, K.TEXT if present else K.MUTED, 14))
	var info := K.cell("", 340, K.MUTED, 12)
	row.add_child(info)
	row.add_child(K.spacer())
	row.add_child(K.button("Voir le marché ›", func(): main.show_city(city)))
	if present:
		var lab := K.button("", act(func(): s.build_lab(city)))
		row.add_child(lab)
		bind(func():
			var why: String = Expansion.can_build_lab(s, city)
			lab.text = "Laboratoire ✔" if s.labs.get(city, false) else "Laboratoire · %s" % money(D.LAB_COST)
			lab.disabled = why != "" or s.cash() < D.LAB_COST
			lab.tooltip_text = why if why != "" else "Productivité des boulangers +%d %%, ingrédients −%d %%, entrepôt +3 000 kg, %s/jour" \
				% [int((D.LAB_EFFICIENCY - 1.0) * 100), int((1.0 - D.LAB_INGREDIENTS) * 100), money(D.LAB_DAILY)])
	bind(func():
		var mine: Array = s.player_shops().filter(func(x): return s.city_of(x) == city)
		var rivals := {}
		for sh in s.shops_in_city(city):
			if sh.firm != 0:
				rivals[sh.firm] = true
		if present:
			info.text = "%d point(s) de vente · %d %% du marché · %d enseigne(s) rivale(s)" % [mine.size(), int(s.share_in_city(city) * 100), rivals.size()]
		else:
			var dist: String = s.district_order.filter(func(d): return s.districts[d].city == city)[0]
			var why: String = Expansion.can_enter(s, dist)
			info.text = why if why != "" else "Implantation possible · entrée %s · %d enseigne(s) en place" % [money(c.entry), rivals.size()])
	return row
