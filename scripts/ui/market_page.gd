extends "res://scripts/ui/page.gd"
## Marché d'une ville : quartiers, clientèle, emplacements (libres ou occupés), parts de marché,
## ouvertures, franchises et rachats.

const ShareBar := preload("res://scripts/ui/share_bar.gd")
const Market := preload("res://scripts/market.gd")
const Expansion := preload("res://scripts/expansion.gd")

const SEG_COLORS := {"presses": Color("7fb2e5"), "familles": Color("e0a458"), "gourmets": Color("c98bdb"),
	"touristes": Color("6cc08b")}

var city := D.HOME_CITY
var potentials := {}           # cache : "quartier/emplacement" -> chiffre d'affaires estimé


func structure_key() -> String:
	var parts: Array = []
	for sh in sim().shops_in_city(city):
		parts.append("%d-%d" % [sh.id, sh.firm])
	return "%s|%s|%s|%d|%s" % [city, ",".join(parts), sim().study_active(), sim().tier, sim().day / 7]


func build() -> void:
	var s = sim()
	potentials.clear()

	# --- Ville ---
	var head := K.hbox(10)
	content.add_child(head)
	var picker := OptionButton.new()
	for i in range(D.CITY_ORDER.size()):
		var c: String = D.CITY_ORDER[i]
		var present: bool = c in s.player_cities()
		picker.add_item("%s%s (%s)" % ["● " if present else "", D.CITIES[c].name, D.COUNTRIES[D.CITIES[c].country].name])
		if c == city:
			picker.select(i)
	picker.item_selected.connect(func(i):
		city = D.CITY_ORDER[i]
		main.refresh())
	head.add_child(picker)
	var why: String = Expansion.can_enter(s, s.district_order.filter(func(d): return s.districts[d].city == city)[0])
	var info := K.note("", K.MUTED, 13)
	head.add_child(info)
	bind(func():
		var present: bool = city in s.player_cities()
		var t := "Vous détenez %d %% du marché de %s." % [int(s.share_in_city(city) * 100), D.CITIES[city].name] if present \
			else "Implantation : %s." % (why if why != "" else "possible (coût d'entrée inclus dans la première ouverture)")
		if present and s.share_in_city(city) >= s.ANTITRUST_SHARE:
			t += " L'Autorité de la concurrence bloque désormais vos rachats ici."
		info.text = t
		info.add_theme_color_override("font_color", K.BAD if why != "" and not present else K.MUTED))

	var top := K.panel("Parts de marché à %s" % D.CITIES[city].name)
	content.add_child(top)
	var bar = ShareBar.new()
	bar.custom_minimum_size.y = 16
	K.body(top).add_child(bar)
	var legend := K.hbox(12)
	K.body(top).add_child(legend)
	var firms_here: Array = []
	for sh in s.shops_in_city(city):
		if not sh.firm in firms_here:
			firms_here.append(sh.firm)
	for fid in firms_here:
		legend.add_child(K.dot(Color(s.firms[fid].color)))
		legend.add_child(K.label("Vous" if fid == 0 else s.firms[fid].name, K.MUTED, 12))
	bind(func():
		var segs: Array = []
		for fid in firms_here:
			var sh: float = s.share_in_city(city, fid)
			if fid == 0 or s.study_active():
				segs.append({"value": sh, "color": Color(s.firms[fid].color), "label": "Vous" if fid == 0 else s.firms[fid].name})
		if not s.study_active():
			segs.append({"value": 1.0 - s.share_in_city(city), "color": Color("4a4d57"), "label": "Concurrents (étude requise)"})
		bar.set_segments(segs))

	# --- Quartiers ---
	var grid := GridContainer.new()
	grid.columns = 1
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	content.add_child(grid)
	for dist in s.district_order:
		if s.districts[dist].city == city:
			grid.add_child(_district_card(dist))


func _district_card(dist: String) -> Control:
	var s = sim()
	var d: Dictionary = s.districts[dist]
	var arch: Dictionary = D.ARCHETYPES[d.archetype]
	var p := K.panel()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b := K.body(p)
	var title := K.hbox(8)
	title.add_child(K.label(d.name, K.ACCENT, 16))
	title.add_child(K.label(arch.name, K.MUTED, 12))
	b.add_child(title)
	b.add_child(K.note("%d clients/j · pouvoir d'achat ×%.2f · loyers ×%.2f" % [d.pop, d.wealth, d.rent], K.MUTED, 12))
	# Clientèle
	var mixbar = ShareBar.new()
	var segs: Array = []
	for seg in D.SEGMENT_ORDER:
		segs.append({"value": arch.mix[seg], "color": SEG_COLORS[seg], "label": D.SEGMENTS[seg].name})
	mixbar.set_segments(segs)
	b.add_child(mixbar)
	# Parts de marché du quartier
	var share_l := K.label("", K.MUTED, 12)
	b.add_child(share_l)
	bind(func():
		var v: float = s.share_in_district(dist)
		share_l.text = "Votre part dans le quartier : %d %%" % int(v * 100) if s.shops_in(dist).any(func(x): return x.firm == 0) else "")
	# Emplacements
	for i in range(d.sites.size()):
		var site: Dictionary = d.sites[i]
		var owner = s.site_owner(dist, i)
		var row := K.hbox(6)
		b.add_child(row)
		var site_l := K.cell(site.name, 130, K.TEXT, 13)
		site_l.tooltip_text = "Passage ×%.2f · loyer ×%.2f" % [site.traffic, site.rent]
		site_l.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(site_l)
		if owner == null:
			var pot := K.cell("", 110, K.MUTED, 12)
			row.add_child(pot)
			row.add_child(K.spacer())
			var open := K.button("", act(func(): s.open_shop(dist, i)))
			row.add_child(open)
			var fr := K.button("Franchiser", act(func(): s.open_franchise(dist, i)),
				"Un franchisé ouvre sous votre marque : il vous verse %s puis %d %% de son CA" % [money(D.FRANCHISE_FEE), int(D.FRANCHISE_ROYALTY * 100)])
			row.add_child(fr)
			bind(func():
				var key := "%s/%d" % [dist, i]
				if not potentials.has(key):
					potentials[key] = _potential(dist, i)
				pot.text = "≈ %s/j" % money(potentials[key])
				pot.tooltip_text = "Chiffre d'affaires estimé d'une échoppe au modèle de votre enseigne"
				var cost: float = Expansion.open_cost(s, dist, i)
				open.text = "Ouvrir · %s" % money(cost)
				var block: String = Expansion.can_enter(s, dist)
				open.disabled = s.cash() < cost or block != ""
				open.tooltip_text = block
				fr.visible = s.has_unlock("franchise")
				fr.disabled = block != "" or s.cash() < Expansion.open_cost(s, dist, i, true))
		else:
			var f: Dictionary = s.firms[owner.firm]
			var who := K.hbox(4)
			who.custom_minimum_size.x = 150
			who.add_child(K.dot(Color(f.color)))
			who.add_child(K.label(("Vous" + (" (franchise)" if owner.franchise else "")) if owner.firm == 0 else f.name, K.TEXT, 13))
			row.add_child(who)
			var pos_l := K.cell(D.POSITIONS[owner.position].name, 90, K.MUTED, 12)
			pos_l.tooltip_text = "%s · %d produits" % [D.SHOP_LEVELS[owner.level].name, owner.catalog.size()]
			row.add_child(pos_l)
			row.add_child(K.spacer())
			if owner.firm == 0:
				row.add_child(K.button("Gérer ›", func(): main.select_shop(owner.id)))
			else:
				var buy := K.button("", act(func(): s.buy_shop(owner)))
				row.add_child(buy)
				bind(func():
					var price: float = s.shop_price(owner)
					buy.text = "Racheter · %s" % money(price)
					var block: String = Expansion.can_enter(s, dist)
					if block == "":
						block = s.antitrust_block(dist)
					buy.disabled = s.cash() < price or block != ""
					buy.tooltip_text = block if block != "" else "Rachat avec son équipe et ses agrandissements")
	return p


func _potential(dist: String, site: int) -> float:
	var s = sim()
	var prices := {}
	for pid in D.PRODUCT_ORDER:
		prices[pid] = Market.ref_price(s, pid, dist) * D.POSITIONS[s.brand_position].price_anchor
	var cat: Array = s.brand_catalog.filter(func(p): return s.unlocked[p]).slice(0, D.SHOP_LEVELS[0].slots)
	return Market.potential(s, dist, site, s.brand_position, cat, prices).revenue
