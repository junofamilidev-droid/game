extends "res://scripts/ui/page.gd"
## Tableau de bord : indicateurs clés, graphiques, liste des boutiques et objectifs.

const Chart := preload("res://scripts/ui/charts.gd")
const C := preload("res://scripts/content.gd")


func structure_key() -> String:
	var parts: Array = []
	for s in sim().player_shops():
		parts.append("%d" % s.id)
	return ",".join(parts)


func build() -> void:
	var s = sim()

	# --- Indicateurs ---
	var kpis := K.hbox(10)
	content.add_child(kpis)
	_kpi(kpis, "Chiffre d'affaires d'hier", func(): return money(s.last_report.get("revenue", 0.0)), func(): return K.TEXT)
	_kpi(kpis, "Résultat d'hier", func(): return money(s.last_report.get("profit", 0.0)),
		func(): return K.GOOD if s.last_report.get("profit", 0.0) >= 0 else K.BAD)
	_kpi(kpis, "Part de marché (ville)", func(): return "%d %%" % int(round(s.city_share * 100)), func(): return K.ACCENT)
	_kpi(kpis, "Valeur de l'entreprise", func(): return money(s.company_value()), func(): return K.TEXT)

	# --- Graphiques ---
	var charts := K.hbox(10)
	content.add_child(charts)
	var cash_chart = _chart(charts, "Trésorerie et résultat journalier", false)
	var share_chart = _chart(charts, "Part de marché de la ville", true)
	share_chart.line_color = K.GOOD
	bind(func():
		cash_chart.set_data(s.history_cash, s.history_profit)
		share_chart.set_data(s.history_share))

	# --- Boutiques ---
	var p := K.panel("Vos boutiques")
	content.add_child(p)
	var box := K.body(p)
	var widths := [150, 150, 80, 90, 90, 90, 90]
	var head := K.hbox(0)
	for i in range(7):
		head.add_child(K.cell(["Quartier", "Taille", "Équipe", "CA hier", "Résultat", "Moy. 28 j", "Part quart."][i],
			widths[i], K.MUTED, 12))
	box.add_child(head)
	box.add_child(HSeparator.new())
	for shop in s.player_shops():
		var row := K.hbox(0)
		row.add_child(K.cell(D.DISTRICTS[shop.district].name, widths[0]))
		var size_l := K.cell("", widths[1], K.MUTED)
		row.add_child(size_l)
		var staff_l := K.cell("", widths[2], K.MUTED)
		row.add_child(staff_l)
		var rev := K.cell("", widths[3])
		row.add_child(rev)
		var prof := K.cell("", widths[4])
		row.add_child(prof)
		var avg := K.cell("", widths[5])
		row.add_child(avg)
		var share := K.cell("", widths[6], K.ACCENT)
		row.add_child(share)
		row.add_child(K.button("Gérer ›", func(): main.select_shop(shop.id)))
		box.add_child(row)
		bind(func():
			size_l.text = D.SHOP_LEVELS[shop.level].name + (" · gérant" if shop.manager else "")
			staff_l.text = "%d B · %d V" % [shop.bakers, shop.sellers]
			var last: Dictionary = shop.last
			rev.text = money(last.get("revenue", 0.0))
			prof.text = money(last.get("profit", 0.0))
			prof.add_theme_color_override("font_color", K.GOOD if last.get("profit", 0.0) >= 0 else K.BAD)
			var a: float = Sim._avg(shop.profit_hist)
			avg.text = money(a)
			avg.add_theme_color_override("font_color", K.GOOD if a >= 0 else K.BAD)
			var st: Dictionary = s.district_stats.get(shop.district, {})
			var v: float = st.get("value", 0.0)
			share.text = "%d %%" % int(round(st.get("by_firm", {}).get(0, 0.0) / v * 100)) if v > 0 else "—")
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
	_goal(gb, "Fortune", "Valeur de l'entreprise ≥ %s" % money(D.GOAL_VALUE),
		func(): return clampf(s.company_value() / D.GOAL_VALUE, 0.0, 1.0),
		func(): return money(maxf(0.0, s.company_value())), func(): return s.victories.fortune)
	_goal(gb, "Domination", "≥ %d %% du marché de la ville pendant %d jours" % [int(D.GOAL_SHARE * 100), D.GOAL_SHARE_DAYS],
		func(): return clampf(s.city_share / D.GOAL_SHARE, 0.0, 1.0) if s.share_days == 0 else float(s.share_days) / D.GOAL_SHARE_DAYS,
		func(): return "%d %% · %d / %d jours" % [int(s.city_share * 100), s.share_days, D.GOAL_SHARE_DAYS],
		func(): return s.victories.domination)
	_goal(gb, "Monopole", "Plus aucun concurrent en ville (faillite ou rachat)",
		func(): return 1.0 - clampf(s.rivals().size() / 3.0, 0.0, 1.0),
		func(): return "%d concurrent(s) restant(s)" % s.rivals().size(), func(): return s.victories.monopole)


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
