extends "res://scripts/ui/page.gd"
## Tableau de bord : indicateurs clés, graphiques, liste des boutiques et objectifs.

const Chart := preload("res://scripts/ui/charts.gd")
const C := preload("res://scripts/content.gd")
const Expansion := preload("res://scripts/expansion.gd")
const Alerts := preload("res://scripts/alerts.gd")


func structure_key() -> String:
	var parts: Array = []
	for s in sim().player_shops():
		parts.append("%d-%s" % [s.id, s.position])
	return ",".join(parts)


func build() -> void:
	var s = sim()

	# --- Indicateurs ---
	var kpis := K.hbox(10)
	content.add_child(kpis)
	_kpi(kpis, "Chiffre d'affaires d'hier", func(): return money(s.last_report.get("revenue", 0.0)), func(): return K.TEXT)
	_kpi(kpis, "Résultat d'exploitation d'hier", func(): return money(s.last_report.get("profit", 0.0)),
		func(): return K.GOOD if s.last_report.get("profit", 0.0) >= 0 else K.BAD)
	_kpi(kpis, "Part de marché (pays)", func(): return "%d %%" % int(round(s.country_share * 100)), func(): return K.ACCENT)
	_kpi(kpis, "Valeur de l'entreprise", func(): return money(s.company_value()), func(): return K.TEXT)

	# --- Graphiques ---
	var charts := K.hbox(10)
	content.add_child(charts)
	var cash_chart = _chart(charts, "Trésorerie et résultat d'exploitation", false)
	var share_chart = _chart(charts, "Part de marché à %s" % D.CITIES[D.HOME_CITY].name, true)
	share_chart.line_color = K.GOOD
	bind(func():
		cash_chart.set_data(s.history_cash, s.history_profit)
		share_chart.set_data(s.history_share))

	# --- Statut ---
	var tp := K.panel("Statut : prochain palier")
	content.add_child(tp)
	var tl := K.note("", K.TEXT, 14)
	K.body(tp).add_child(tl)
	bind(func():
		if s.tier + 1 >= D.TIERS.size():
			tl.text = "%s — vous êtes au sommet." % s.tier_name()
			return
		var nxt: Dictionary = D.TIERS[s.tier + 1]
		var fp: Dictionary = Expansion.footprint(s)
		var labels := {"shops": "boutiques en propre", "outlets": "points de vente", "cities": "villes", "countries": "pays"}
		var parts: Array = []
		for k in nxt.req:
			parts.append("%d/%d %s" % [mini(fp.get(k, 0), nxt.req[k]), nxt.req[k], labels[k]])
		tl.text = "%s → %s : %s. Débloque : %s" % [s.tier_name(), nxt.name, " · ".join(parts), nxt.perks])

	# --- Boutiques ---
	var p := K.panel("Vos points de vente")
	content.add_child(p)
	var box := K.body(p)
	var widths := [180, 110, 64, 86, 86, 86, 60, 56]
	var head := K.hbox(0)
	for i in range(8):
		head.add_child(K.cell(["Boutique", "Positionnement", "Équipe", "CA hier", "Résultat", "Moy. 28 j", "Fidélité", "État"][i],
			widths[i], K.MUTED, 12))
	var by_shop := {}
	bind(func():
		by_shop.clear()
		for a in Alerts.collect(s):
			if a.shop >= 0:
				if not by_shop.has(a.shop):
					by_shop[a.shop] = []
				by_shop[a.shop].append(a))
	box.add_child(head)
	box.add_child(HSeparator.new())
	var mine: Array = s.player_shops()
	mine.sort_custom(func(a, b): return s.shop_label(a).split(" · ")[1] + s.shop_label(a) < s.shop_label(b).split(" · ")[1] + s.shop_label(b))
	var last_city := ""
	for shop in mine:
		var city: String = s.city_of(shop)
		if city != last_city:
			last_city = city
			box.add_child(K.label(D.CITIES[city].name, K.ACCENT, 13))
		var row := K.hbox(0)
		row.add_child(K.cell(("◇ " if shop.franchise else "") + s.districts[shop.district].name, widths[0]))
		row.add_child(K.cell(D.POSITIONS[shop.position].name, widths[1], K.MUTED))
		var staff_l := K.cell("", widths[2], K.MUTED)
		row.add_child(staff_l)
		var rev := K.cell("", widths[3])
		row.add_child(rev)
		var prof := K.cell("", widths[4])
		row.add_child(prof)
		var avg := K.cell("", widths[5])
		row.add_child(avg)
		var loy := K.cell("", widths[6], K.ACCENT)
		row.add_child(loy)
		var state := K.cell("", widths[7], K.GOOD, 14)
		state.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(state)
		row.add_child(K.button("Gérer ›", func(): main.select_shop(shop.id)))
		box.add_child(row)
		bind(func():
			staff_l.text = "franchisé" if shop.franchise else "%d pers." % shop.staff.size()
			var last: Dictionary = shop.last
			rev.text = money(last.get("revenue", 0.0))
			if shop.franchise:
				prof.text = "+" + money(last.get("revenue", 0.0) * D.FRANCHISE_ROYALTY)
				prof.add_theme_color_override("font_color", K.GOOD)
				avg.text = "redevance"
			else:
				prof.text = money(last.get("profit", 0.0))
				prof.add_theme_color_override("font_color", K.GOOD if last.get("profit", 0.0) >= 0 else K.BAD)
				var a: float = Sim._avg(shop.profit_hist)
				avg.text = money(a)
				avg.add_theme_color_override("font_color", K.GOOD if a >= 0 else K.BAD)
			loy.text = "%d %%" % int(shop.loyalty * 100)
			var al: Array = by_shop.get(shop.id, [])
			if al.is_empty():
				state.text = "✔"
				state.tooltip_text = "Rien à signaler"
				state.add_theme_color_override("font_color", K.GOOD)
			else:
				var worst: int = al.map(func(a): return a.sev).min()
				state.text = "⚠ %d" % al.size()
				state.tooltip_text = "\n".join(al.map(func(a): return "• " + a.title))
				state.add_theme_color_override("font_color", K.BAD if worst <= 1 else K.ACCENT))
	box.add_child(K.label("Ouvrez de nouvelles boutiques depuis l'onglet « Marché ».", K.MUTED, 12))

	# --- Campagne ---
	var cp := K.panel("Campagne")
	content.add_child(cp)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	K.body(cp).add_child(grid)
	for i in range(C.MISSIONS.size()):
		var m: Dictionary = C.MISSIONS[i]
		var l := K.label("", K.MUTED, 13)
		l.tooltip_text = "%s\nConseil : %s\nRécompense : %s" % [m.desc, m.hint, money(m.reward)]
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		grid.add_child(l)
		bind(func():
			var done: bool = s.mission_index > i
			var current: bool = s.mission_index == i
			l.text = ("✔ " if done else ("➜ " if current else "· ")) + m.title
			l.add_theme_color_override("font_color", K.GOOD if done else (K.ACCENT if current else K.MUTED)))

	# --- Objectifs ---
	var g := K.panel("Objectifs de victoire (un seul suffit)")
	content.add_child(g)
	var gb := K.body(g)
	_goal(gb, "Empire", "Statut « Empire mondial » (4 pays, 45 points de vente)",
		func(): return float(s.tier) / (D.TIERS.size() - 1),
		func(): return s.tier_name(), func(): return s.victories.empire)
	_goal(gb, "Fortune", "Valeur de l'entreprise ≥ %s" % money(D.GOAL_VALUE),
		func(): return clampf(s.company_value() / D.GOAL_VALUE, 0.0, 1.0),
		func(): return money(maxf(0.0, s.company_value())), func(): return s.victories.fortune)
	_goal(gb, "Domination", "≥ %d %% du marché national pendant %d jours" % [int(D.GOAL_SHARE * 100), D.GOAL_SHARE_DAYS],
		func(): return clampf(s.country_share / D.GOAL_SHARE, 0.0, 1.0) if s.share_days == 0 else float(s.share_days) / D.GOAL_SHARE_DAYS,
		func(): return "%d %% · %d / %d jours" % [int(s.country_share * 100), s.share_days, D.GOAL_SHARE_DAYS],
		func(): return s.victories.domination)
	_goal(gb, "Monopole", "Plus aucun concurrent à %s" % D.CITIES[D.HOME_CITY].name,
		func(): return s.city_share,
		func(): return "%d concurrent(s) en ville" % s.shops_in_city(D.HOME_CITY).filter(func(x): return x.firm != 0).size(),
		func(): return s.victories.monopole)


func _kpi(parent: Control, caption: String, value_fn: Callable, color_fn: Callable) -> void:
	var p := K.panel()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	K.body(p).add_child(K.label(caption, K.MUTED, 12))
	var v := K.label("", K.TEXT, 22)
	K.body(p).add_child(v)
	bind(func():
		v.text = value_fn.call()
		v.add_theme_color_override("font_color", color_fn.call()))


func _chart(parent: Control, caption: String, percent: bool):
	var p := K.panel()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	var c = Chart.new()
	c.caption = caption
	c.percent = percent
	c.custom_minimum_size = Vector2(0, 190)
	K.body(p).add_child(c)
	return c


func _goal(parent: Control, title: String, desc: String, ratio_fn: Callable, text_fn: Callable, done_fn: Callable) -> void:
	var row := K.hbox(12)
	var t := K.cell(title, 110, K.ACCENT, 15)
	row.add_child(t)
	var col := K.vbox(2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(K.label(desc, K.MUTED, 12))
	var bar := K.progress(8)
	bar.max_value = 1.0
	bar.step = 0.001
	col.add_child(bar)
	row.add_child(col)
	var v := K.cell("", 190, K.TEXT, 13)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v)
	parent.add_child(row)
	bind(func():
		bar.value = ratio_fn.call()
		var done: bool = done_fn.call()
		v.text = "✔ Atteint" if done else text_fn.call()
		v.add_theme_color_override("font_color", K.GOOD if done else K.TEXT))
