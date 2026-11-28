extends "res://scripts/ui/page.gd"
## Marché & concurrence : quartiers, parts de marché, ouverture, rachats, étude de marché.

const ShareBar := preload("res://scripts/ui/share_bar.gd")


func structure_key() -> String:
	var parts: Array = []
	for sh in sim().shops:
		parts.append("%d-%d-%s" % [sh.id, sh.firm, sh.district])
	for f in sim().rivals():
		parts.append(f.name)
	return "%s|%s" % [",".join(parts), sim().study_active()]


func build() -> void:
	var s = sim()
	var study: bool = s.study_active()

	# --- Vue d'ensemble ---
	var top := K.panel("Marché de la ville")
	content.add_child(top)
	var tb := K.body(top)
	var bar = ShareBar.new()
	bar.custom_minimum_size.y = 18
	tb.add_child(bar)
	var legend := K.hbox(14)
	tb.add_child(legend)
	var row := K.hbox(10)
	tb.add_child(row)
	var study_l := K.note("", K.MUTED, 13)
	row.add_child(study_l)
	row.add_child(K.spacer())
	var study_b := K.button("Étude de marché · %s" % money(D.STUDY_COST), act(func(): s.commission_study()),
		"Révèle pendant %d jours les parts de marché détaillées et la santé financière des concurrents." % D.STUDY_DAYS)
	row.add_child(study_b)
	var reg := K.note("")
	tb.add_child(reg)
	_legend(legend, study)
	bind(func():
		bar.set_segments(_city_segments(study))
		study_l.text = ("Étude active jusqu'au jour %d" % s.study_until) if study \
			else "Sans étude, seules vos propres parts sont connues."
		study_b.disabled = s.cash() < D.STUDY_COST
		var heat := "Autorité de la concurrence : vous détenez %d %% du marché." % int(round(s.city_share * 100))
		if s.city_share >= 0.45:
			heat += " Au-delà de 45 %, des enquêtes ont lieu : des prix nettement au-dessus de la référence seront sanctionnés."
		else:
			heat += " Elle enquête au-delà de 45 %."
		reg.text = heat
		reg.add_theme_color_override("font_color", K.BAD if s.city_share >= 0.45 else K.MUTED))

	# --- Quartiers ---
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	content.add_child(grid)
	for dist in D.DISTRICT_ORDER:
		grid.add_child(_district_card(dist, study))

	# --- Concurrents ---
	var cp := K.panel("Concurrents")
	content.add_child(cp)
	var cb := K.body(cp)
	var w := [165, 105, 70, 80, 55, 60, 100, 95, 50]
	var head := K.hbox(0)
	var titles := ["Enseigne", "Stratégie", "Boutiques", "Qualité", "Réput.", "Prix", "Trésorerie", "Résultat/j", "Part"]
	for i in range(titles.size()):
		head.add_child(K.cell(titles[i], w[i], K.MUTED, 12))
	cb.add_child(head)
	cb.add_child(HSeparator.new())
	if s.rivals().is_empty():
		cb.add_child(K.note("Aucun concurrent : vous êtes en situation de monopole. Gare aux nouveaux entrants si vos prix montent…", K.GOOD, 13))
	for f in s.rivals():
		var r := K.hbox(0)
		cb.add_child(r)
		var name_box := K.hbox(6)
		name_box.custom_minimum_size.x = w[0]
		name_box.add_child(K.dot(Color(f.color)))
		name_box.add_child(K.label(f.name, K.TEXT, 14))
		r.add_child(name_box)
		r.add_child(K.cell(D.PERSONALITIES[f.personality].label, w[1], K.MUTED))
		var n := K.cell("", w[2])
		r.add_child(n)
		r.add_child(K.cell(K.stars(s.quality(f.id)), w[3], K.ACCENT))
		var rep := K.cell("", w[4])
		r.add_child(rep)
		var pr := K.cell("", w[5])
		pr.tooltip_text = "Prix moyen par rapport à la référence des quartiers"
		r.add_child(pr)
		var cash_l := K.cell("?", w[6], K.MUTED)
		r.add_child(cash_l)
		var prof_l := K.cell("?", w[7], K.MUTED)
		r.add_child(prof_l)
		var share_l := K.cell("?", w[8], K.MUTED)
		r.add_child(share_l)
		var r2 := K.hbox(8)
		cb.add_child(r2)
		r2.add_child(K.gap(w[0]))
		var state := K.label("", K.MUTED, 12)
		r2.add_child(state)
		r2.add_child(K.spacer())
		var buy := K.button("", act(func(): s.buy_firm(f.id)), "Racheter l'enseigne entière : toutes ses boutiques passent sous votre nom (les doublons sont revendus).")
		r2.add_child(buy)
		cb.add_child(HSeparator.new())
		bind(func():
			n.text = str(s.shops_of(f.id).size())
			rep.text = str(int(f.reputation))
			pr.text = "%+d %%" % int(round((_price_index(f.id) - 1.0) * 100))
			if study:
				cash_l.text = money(f.cash)
				cash_l.add_theme_color_override("font_color", K.BAD if f.cash < 5000 else K.TEXT)
				var a: float = Sim._avg(f.profit_hist)
				prof_l.text = money(a)
				prof_l.add_theme_color_override("font_color", K.GOOD if a >= 0 else K.BAD)
				share_l.text = "%d %%" % int(round(_firm_share(f.id) * 100))
				share_l.add_theme_color_override("font_color", K.TEXT)
			var price: float = s.firm_price(f.id)
			buy.text = "Racheter l'enseigne · %s" % money(price)
			if study:
				state.text = "En difficulté : prix de rachat réduit" if s.distressed(f.id) else "Situation solide"
				state.add_theme_color_override("font_color", K.BAD if s.distressed(f.id) else K.MUTED)
			else:
				state.text = "Santé financière inconnue (étude requise)"
			buy.disabled = s.cash() < price)


func _district_card(dist: String, study: bool) -> Control:
	var s = sim()
	var d: Dictionary = D.DISTRICTS[dist]
	var p := K.panel()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b := K.body(p)
	var title := K.hbox(8)
	title.add_child(K.label(d.name, K.ACCENT, 16))
	b.add_child(title)
	b.add_child(K.note("%s %d clients/j · richesse ×%.2f · loyer ×%.1f" % [d.blurb, d.pop, d.wealth, d.rent]))
	var bar = ShareBar.new()
	b.add_child(bar)
	bind(func(): bar.set_segments(_district_segments(dist, study)))

	var mine: Dictionary = s.player_shop_in(dist)
	for sh in s.shops_in(dist):
		var f: Dictionary = s.firms[sh.firm]
		var r := K.hbox(6)
		r.add_child(K.dot(Color(f.color)))
		var who := K.cell(f.name if sh.firm != 0 else "Vous", 105, K.TEXT, 13)
		who.tooltip_text = "%s · %s" % [f.name, D.SHOP_LEVELS[sh.level].name]
		r.add_child(who)
		r.add_child(K.cell(D.SHOP_LEVELS[sh.level].name, 80, K.MUTED, 12))
		var idx := K.cell("", 44, K.MUTED, 12)
		idx.tooltip_text = "Prix moyen vs référence du quartier"
		r.add_child(idx)
		b.add_child(r)
		var buy: Button = null
		if sh.firm != 0:
			buy = K.button("", act(func(): s.buy_shop(sh)), "Racheter cette boutique (personnel et agrandissements compris)")
			r.add_child(K.spacer())
			r.add_child(buy)
		bind(func():
			idx.text = "%+d %%" % int(round((_shop_price_index(sh) - 1.0) * 100))
			if buy:
				var price: float = s.shop_price(sh)
				buy.text = "Racheter %s" % money(price)
				buy.disabled = not mine.is_empty() or s.cash() < price)
	if s.shops_in(dist).is_empty():
		b.add_child(K.label("Aucune boulangerie : quartier à prendre !", K.GOOD, 13))

	if mine.is_empty():
		var r := K.hbox(8)
		var pot := K.note("")
		r.add_child(pot)
		r.add_child(K.spacer())
		var open := K.button("", act(func(): s.open_shop(dist)))
		r.add_child(open)
		b.add_child(r)
		bind(func():
			pot.text = "Potentiel : ~%s de CA/j" % money(_potential(dist))
			open.text = "Ouvrir · %s" % money(s.open_cost(dist))
			open.disabled = s.cash() < s.open_cost(dist))
	else:
		var r := K.hbox(8)
		r.add_child(K.label("Votre boutique est ici.", K.GOOD, 12))
		r.add_child(K.spacer())
		r.add_child(K.button("Gérer ›", func(): main.select_shop(mine.id)))
		b.add_child(r)
	return p


# --- Calculs d'analyse ------------------------------------------------------
func _potential(dist: String) -> float:
	## Chiffre d'affaires estimé d'une nouvelle échoppe du joueur dans ce quartier.
	var s = sim()
	var ref: Dictionary = s.player_shops()[0]
	var fake := {"id": -1, "firm": 0, "district": dist, "level": 0, "prices": ref.prices}
	var total := 0.0
	for pid in D.PRODUCT_ORDER:
		if s.unlocked[pid]:
			total += s.district_demand(dist, pid) * s.share_of(fake, pid) * ref.prices[pid]
	return total


func _shop_price_index(sh: Dictionary) -> float:
	var t := 0.0
	for pid in ["baguette", "croissant"]:
		t += sh.prices[pid] / sim().ref_price(pid, sh.district)
	return t / 2.0


func _price_index(firm_id: int) -> float:
	var list: Array = sim().shops_of(firm_id)
	if list.is_empty():
		return 1.0
	var t := 0.0
	for sh in list:
		t += _shop_price_index(sh)
	return t / list.size()


func _firm_share(firm_id: int) -> float:
	var total := 0.0
	var mine := 0.0
	for dist in D.DISTRICT_ORDER:
		var st: Dictionary = sim().district_stats.get(dist, {})
		total += st.get("value", 0.0)
		mine += st.get("by_firm", {}).get(firm_id, 0.0)
	return 0.0 if total <= 0.0 else mine / total


func _city_segments(study: bool) -> Array:
	var s = sim()
	var segs: Array = [{"value": s.city_share, "color": Color(s.firms[0].color), "label": "Vous"}]
	if study:
		for f in s.rivals():
			segs.append({"value": _firm_share(f.id), "color": Color(f.color), "label": f.name})
	else:
		segs.append({"value": 1.0 - s.city_share, "color": Color("4a4d57"), "label": "Concurrents"})
	return segs


func _district_segments(dist: String, study: bool) -> Array:
	var s = sim()
	var st: Dictionary = s.district_stats.get(dist, {})
	var total: float = st.get("value", 0.0)
	if total <= 0.0:
		return []
	var by: Dictionary = st.get("by_firm", {})
	var mine: float = by.get(0, 0.0) / total
	var segs: Array = [{"value": mine, "color": Color(s.firms[0].color), "label": "Vous"}]
	if study:
		for fid in by:
			if fid != 0 and s.firms[fid].alive:
				segs.append({"value": by[fid] / total, "color": Color(s.firms[fid].color), "label": s.firms[fid].name})
	else:
		segs.append({"value": 1.0 - mine, "color": Color("4a4d57"), "label": "Concurrents"})
	return segs


func _legend(parent: Control, study: bool) -> void:
	var s = sim()
	var entries: Array = [[s.firms[0].color, "Vous"]]
	if study:
		for f in s.rivals():
			entries.append([f.color, f.name])
	else:
		entries.append(["4a4d57", "Concurrents"])
	for e in entries:
		parent.add_child(K.dot(Color(e[0])))
		parent.add_child(K.label(e[1], K.MUTED, 12))
