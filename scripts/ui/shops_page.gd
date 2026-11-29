extends "res://scripts/ui/page.gd"

const Contracts := preload("res://scripts/contracts.gd")
## Gestion détaillée d'une boutique : prix, production, équipe, agrandissements.

var selected_id := -1


func shop() -> Dictionary:
	var s: Dictionary = sim().shop_by_id(selected_id)
	if s.is_empty() or s.firm != 0:
		var mine: Array = sim().player_shops()
		s = mine[0]
		selected_id = s.id
	return s


func structure_key() -> String:
	var sh := shop()
	var ids: Array = sim().player_shops().map(func(x): return str(x.id))
	return "%d|%s|%s|%s" % [sh.id, ",".join(ids), sim().unlocked.values(), sh.manager]


func build() -> void:
	var s = sim()
	var sh := shop()
	var dist: Dictionary = D.DISTRICTS[sh.district]

	# --- En-tête ---
	var head := K.hbox(10)
	content.add_child(head)
	var picker := OptionButton.new()
	var mine: Array = s.player_shops()
	for i in range(mine.size()):
		picker.add_item(D.DISTRICTS[mine[i].district].name, mine[i].id)
		if mine[i].id == sh.id:
			picker.select(i)
	picker.item_selected.connect(func(i): selected_id = picker.get_item_id(i); main.refresh())
	head.add_child(picker)
	head.add_child(K.note(dist.blurb, K.MUTED, 13))
	head.add_child(K.button("Appliquer ces prix partout", act(func(): s.apply_prices_everywhere(sh)),
		"Copie la grille de prix de cette boutique dans toutes vos boutiques"))
	var sell := K.button("", act(func(): s.close_shop(sh)), "Revendre la boutique (40 % de sa valeur)")
	head.add_child(sell)
	bind(func():
		sell.text = "Céder · %s" % money(s.shop_value(sh) * 0.4)
		sell.disabled = mine.size() <= 1)

	# --- Produits ---
	var p := K.panel("Production & prix · %s" % dist.name)
	content.add_child(p)
	var box := K.body(p)
	var w := [150, 110, 80, 110, 80, 110, 90, 80]
	var header := K.hbox(0)
	var titles := ["Produit", "Prix", "Réf.", "Concurrence", "Demande", "À produire", "Vendus", "Marge/u"]
	for i in range(titles.size()):
		header.add_child(K.cell(titles[i], w[i], K.MUTED, 12))
	box.add_child(header)
	box.add_child(HSeparator.new())
	for pid in D.PRODUCT_ORDER:
		var def: Dictionary = D.PRODUCTS[pid]
		var row := K.hbox(0)
		box.add_child(row)
		row.add_child(K.cell(def.name, w[0]))
		if not s.unlocked[pid]:
			row.add_child(K.label("Recette à débloquer dans l'onglet « Entreprise » (%s)" % money(def.unlock), K.MUTED, 13))
			continue
		var price := SpinBox.new()
		price.step = 0.05 if def.base_price < 5 else 0.5
		price.min_value = price.step
		price.max_value = def.base_price * 5.0
		price.suffix = "€"
		price.custom_minimum_size.x = w[1] - 8
		price.set_value_no_signal(sh.prices[pid])
		price.value_changed.connect(func(v): s.set_price(sh, pid, v); main.refresh())
		row.add_child(price)
		row.add_child(K.gap(8))
		var ref := K.cell("%.2f €" % s.ref_price(pid, sh.district), w[2], K.MUTED)
		ref.tooltip_text = "Prix de référence du quartier (pouvoir d'achat). Au-delà de +%d %%, la réputation souffre." \
			% int((D.FAIR_PRICE - 1.0) * 100)
		row.add_child(ref)
		var comp := K.cell("", w[3], K.MUTED)
		comp.tooltip_text = "Prix le plus bas pratiqué par un concurrent dans le quartier"
		row.add_child(comp)
		var fc := K.cell("", w[4])
		fc.tooltip_text = "Demande prévue demain pour votre boutique (hors aléas)"
		row.add_child(fc)
		var plan := SpinBox.new()
		plan.max_value = 20000
		plan.custom_minimum_size.x = w[5] - 8
		plan.set_value_no_signal(sh.plan[pid])
		plan.editable = not sh.manager
		plan.tooltip_text = "Piloté par le gérant" if sh.manager else "Quantité produite chaque jour. Les invendus sont perdus."
		plan.value_changed.connect(func(v): s.set_plan(sh, pid, int(v)); main.refresh())
		row.add_child(plan)
		row.add_child(K.gap(8))
		var sold := K.cell("", w[6], K.MUTED)
		sold.tooltip_text = "Vendus / produits hier"
		row.add_child(sold)
		var marg := K.cell("", w[7])
		marg.tooltip_text = "Marge unitaire (prix − ingrédients − main d'œuvre)"
		row.add_child(marg)
		bind(func():
			var best := INF
			for other in s.shops_in(sh.district):
				if other.firm != 0 and s.sells(other, pid):
					best = minf(best, other.prices[pid])
			comp.text = "aucune" if best == INF else "%.2f €" % best
			comp.add_theme_color_override("font_color", K.MUTED if best == INF or sh.prices[pid] <= best else K.BAD)
			fc.text = str(int(round(s.forecast(sh, pid))))
			if sh.manager:
				plan.set_value_no_signal(sh.plan[pid])
			var last: Dictionary = sh.last
			sold.text = "%d / %d" % [last.sold[pid], last.produced[pid]] if last.has("sold") else "—"
			var m: float = s.unit_margin(sh, pid)
			marg.text = "%+.2f €" % m
			marg.add_theme_color_override("font_color", K.GOOD if m > 0 else K.BAD))
	box.add_child(HSeparator.new())
	var labor_l := K.label("", K.MUTED, 13)
	box.add_child(labor_l)
	var labor_bar := K.progress()
	box.add_child(labor_bar)
	bind(func():
		var cap: float = s.capacity(sh)
		var pro: float = Contracts.contract_labor(s, sh.id)
		var need: float = s.planned_labor(sh) + pro
		labor_bar.max_value = maxf(cap, 1.0)
		labor_bar.value = minf(need, cap)
		labor_l.text = "Travail planifié : %d / %d pts%s%s" % [need, cap,
			" (dont %d pour les contrats)" % pro if pro > 0 else "",
			"  — au-delà, la production est réduite" if need > cap else ""]
		labor_l.add_theme_color_override("font_color", K.BAD if need > cap else K.MUTED))

	# --- Équipe / agrandissement / rapport ---
	var cols := K.hbox(10)
	content.add_child(cols)

	var team := K.panel("Équipe")
	team.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(team)
	var tb := K.body(team)
	_staff_row(tb, "Boulangers", "baker", "bakers", "%d pts/j · %d €/j" % [D.BAKER_POINTS, D.BAKER_SALARY])
	_staff_row(tb, "Vendeurs", "seller", "sellers", "%d articles/j · %d €/j" % [D.SELLER_CAPACITY, D.SELLER_SALARY])
	var service := K.note("")
	tb.add_child(service)
	var mgr := CheckButton.new()
	mgr.text = "Gérant (%d €/j)" % D.MANAGER_SALARY
	mgr.tooltip_text = "Le gérant ajuste chaque jour la production à la demande prévue (+8 %)."
	mgr.set_pressed_no_signal(sh.manager)
	mgr.toggled.connect(func(on): s.set_manager(sh, on); main.refresh())
	tb.add_child(mgr)
	tb.add_child(K.label("Recrutement : %d € de frais." % D.HIRE_FEE, K.MUTED, 12))
	bind(func():
		var units := 0
		for pid in D.PRODUCT_ORDER:
			units += sh.plan[pid]
		service.text = "Articles planifiés : %d · capacité de vente : %d" % [units, s.service_capacity(sh)]
		service.add_theme_color_override("font_color", K.BAD if units > s.service_capacity(sh) else K.MUTED))

	var up := K.panel("Agrandir")
	up.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(up)
	var ub := K.body(up)
	_upgrade(ub, "Boutique", func(): return D.SHOP_LEVELS, func(): return sh.level,
		func(l): return "attractivité ×%.2f · loyer %s/j" % [l.attract, money(l.rent * dist.rent)],
		func(): s.upgrade_shop(sh))
	_upgrade(ub, "Four", func(): return D.OVEN_LEVELS, func(): return sh.oven,
		func(l): return "capacité ×%.1f" % l.mult, func(): s.upgrade_oven(sh))

	var rep := K.panel("Rapport d'hier")
	rep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(rep)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 20)
	K.body(rep).add_child(grid)
	var vals := {}
	for k in [["revenue", "Chiffre d'affaires"], ["costs", "Coûts (équipe, loyer, ingr.)"], ["profit", "Résultat"],
			["avg", "Moyenne 28 jours"], ["lost", "Articles non servis"]]:
		grid.add_child(K.label(k[1], K.MUTED, 13))
		var v := K.label("—", K.TEXT, 13)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(v)
		vals[k[0]] = v
	bind(func():
		var last: Dictionary = sh.last
		if not last.has("revenue"):
			return
		vals.revenue.text = money(last.revenue)
		vals.costs.text = "−" + money(last.costs)
		vals.profit.text = money(last.profit)
		vals.profit.add_theme_color_override("font_color", K.GOOD if last.profit >= 0 else K.BAD)
		vals.avg.text = money(Sim._avg(sh.profit_hist))
		vals.lost.text = str(last.service_lost))


func _staff_row(parent: Control, title: String, role: String, key: String, info: String) -> void:
	var sh := shop()
	var row := K.hbox(6)
	row.add_child(K.cell(title, 86, K.ACCENT))
	row.add_child(K.button("−", act(func(): sim().fire(sh, role))))
	var count := K.cell("", 34, K.TEXT, 18)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(count)
	row.add_child(K.button("+", act(func(): sim().hire(sh, role))))
	row.add_child(K.note(info))
	parent.add_child(row)
	bind(func(): count.text = str(sh[key]))


func _upgrade(parent: Control, title: String, levels_fn: Callable, level_fn: Callable, desc_fn: Callable, action: Callable) -> void:
	parent.add_child(K.label(title, K.ACCENT, 14))
	var cur := K.note("", K.TEXT, 13)
	parent.add_child(cur)
	var b := K.button("", act(action))
	b.clip_text = true
	b.custom_minimum_size.x = 120
	parent.add_child(b)
	bind(func():
		b.tooltip_text = b.text
		var levels: Array = levels_fn.call()
		var lvl: int = level_fn.call()
		cur.text = "%s · %s" % [levels[lvl].name, desc_fn.call(levels[lvl])]
		if lvl + 1 >= levels.size():
			b.text = "Niveau maximum"
			b.disabled = true
		else:
			b.text = "%s → %s" % [money(levels[lvl + 1].cost), levels[lvl + 1].name]
			b.disabled = sim().cash() < levels[lvl + 1].cost)
