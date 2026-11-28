extends Control
## Interface de Fournil, construite entièrement en code (aucune scène à maintenir).

const Sim := preload("res://scripts/simulation.gd")
const LineChart := preload("res://scripts/line_chart.gd")
const SAVE_PATH := "user://fournil_save.json"

const C_BG := Color("16171b")
const C_PANEL := Color("1f2026")
const C_BORDER := Color("2c2e36")
const C_TEXT := Color("e6e6e6")
const C_MUTED := Color("8a8f9c")
const C_ACCENT := Color("e0a458")
const C_GOOD := Color("6cc08b")
const C_BAD := Color("e06c6c")

const SPEEDS := [0.0, 1.0, 2.0, 4.0, 8.0]
const SECONDS_PER_DAY := 2.0

var sim
var speed_index := 1
var clock := 0.0

# Références vers les widgets à rafraîchir.
var top := {}
var rows := {}
var ing_rows := {}
var report_labels := {}
var staff := {}
var invest := {}
var finance := {}
var speed_buttons: Array = []
var chart
var journal: RichTextLabel
var labor_bar: ProgressBar
var labor_label: Label
var dialog: AcceptDialog


func _ready() -> void:
	theme = _make_theme()
	_build_ui()
	_new_game()


# ============================================================================
# Partie
# ============================================================================
func _new_game() -> void:
	sim = Sim.new()
	sim.message.connect(_log)
	journal.clear()
	_log("Bienvenue dans votre fournil ! Fixez vos prix et vos quantités, puis lancez le temps.", "info")
	_log("Objectif : %s de trésorerie. Attention : %d jours dans le rouge et c'est la faillite." \
		% [Sim.format_money(Sim.GOAL_CASH), Sim.BANKRUPTCY_DAYS], "info")
	_set_speed(0)
	_sync_inputs()
	_refresh()


func _process(delta: float) -> void:
	if sim == null or sim.game_over or SPEEDS[speed_index] == 0.0:
		return
	clock += delta * SPEEDS[speed_index]
	if clock >= SECONDS_PER_DAY:
		clock = 0.0
		_next_day()


func _next_day() -> void:
	var was_victory: bool = sim.victory
	sim.advance_day()
	_refresh()
	if sim.game_over:
		_set_speed(0)
		_show_dialog("Faillite", "Votre fournil a mis la clé sous la porte au jour %d.\nMeilleure chance la prochaine fois !" % sim.day, true)
	elif sim.victory and not was_victory:
		_set_speed(0)
		_show_dialog("Victoire !", "Vous avez atteint %s en %d jours.\nVous pouvez continuer à faire grandir votre enseigne." % [Sim.format_money(Sim.GOAL_CASH), sim.day - 1], false)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				_set_speed(1 if speed_index == 0 else 0)
			KEY_1, KEY_2, KEY_3, KEY_4:
				_set_speed(event.keycode - KEY_0)
			KEY_N:
				if speed_index == 0 and not sim.game_over:
					_next_day()


func _set_speed(i: int) -> void:
	speed_index = i
	for j in range(speed_buttons.size()):
		speed_buttons[j].button_pressed = j == i


func _save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		_log("Impossible de sauvegarder.", "bad")
		return
	f.store_string(JSON.stringify(sim.to_dict()))
	_log("Partie sauvegardée.", "info")


func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		_log("Aucune sauvegarde trouvée.", "bad")
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(data) != TYPE_DICTIONARY:
		_log("Sauvegarde illisible.", "bad")
		return
	sim.from_dict(data)
	_set_speed(0)
	_sync_inputs()
	_refresh()
	_log("Partie chargée (jour %d)." % sim.day, "info")


func _log(text: String, kind: String = "info") -> void:
	var col := C_MUTED
	match kind:
		"good": col = C_GOOD
		"bad": col = C_BAD
		"event": col = C_ACCENT
	var d: int = sim.day if sim else 1
	journal.append_text("[color=#%s]J%d[/color]  [color=#%s]%s[/color]\n" % [C_MUTED.to_html(false), d, col.to_html(false), text])


func _show_dialog(title: String, text: String, restart: bool) -> void:
	dialog.title = title
	dialog.dialog_text = text
	dialog.ok_button_text = "Nouvelle partie" if restart else "Continuer"
	for c in dialog.confirmed.get_connections():
		dialog.confirmed.disconnect(c.callable)
	if restart:
		dialog.confirmed.connect(_new_game)
	dialog.popup_centered()


# ============================================================================
# Rafraîchissement
# ============================================================================
func _sync_inputs() -> void:
	## Recopie l'état dans les champs éditables (nouvelle partie / chargement).
	for id in Sim.PRODUCT_ORDER:
		rows[id].price.set_value_no_signal(sim.prices[id])
		rows[id].plan.set_value_no_signal(sim.plan[id])
	invest.marketing.set_value_no_signal(sim.marketing)
	ing_rows.auto.set_pressed_no_signal(sim.auto_buy)


func _refresh() -> void:
	top.day.text = "Jour %d · %s · %s" % [sim.day, sim.weekday_name(), sim.season_name()]
	top.cash.text = Sim.format_money(sim.cash)
	top.cash.add_theme_color_override("font_color", C_BAD if sim.cash < 0 else C_TEXT)
	top.rep.text = "%d / 100" % int(sim.reputation)
	var evs: Array = []
	for ev in sim.active_events:
		evs.append("%s (%dj)" % [ev.def.name, ev.days_left])
	top.events.text = "  ·  ".join(evs) if evs.size() > 0 else "Aucun événement en cours"

	# Produits
	var rep: Dictionary = sim.last_report
	for id in Sim.PRODUCT_ORDER:
		var r: Dictionary = rows[id]
		var unlocked: bool = sim.unlocked[id]
		r.locked.visible = not unlocked
		r.active.visible = unlocked
		if not unlocked:
			r.unlock.text = "Débloquer · %s" % Sim.format_money(Sim.PRODUCTS[id].unlock)
			r.unlock.disabled = sim.cash < Sim.PRODUCTS[id].unlock
			continue
		r.comp.text = "%.2f €" % sim.competitor[id]
		r.comp.add_theme_color_override("font_color",
			C_GOOD if sim.prices[id] <= sim.competitor[id] else C_MUTED)
		r.forecast.text = str(int(round(sim.expected_demand(id))))
		if rep.has("sold"):
			r.sold.text = "%d / %d" % [rep.sold[id], rep.produced[id]]
		else:
			r.sold.text = "—"
		var labor_cost: float = Sim.PRODUCTS[id].labor * Sim.BAKER_SALARY / Sim.BAKER_POINTS
		var margin: float = sim.prices[id] - sim.unit_cost(id) - labor_cost
		r.margin.text = "%+.2f €" % margin
		r.margin.add_theme_color_override("font_color", C_GOOD if margin > 0 else C_BAD)

	var cap: float = sim.capacity()
	var need: float = sim.planned_labor()
	labor_bar.max_value = maxf(cap, 1.0)
	labor_bar.value = minf(need, cap)
	labor_label.text = "Travail planifié : %d / %d pts%s" % [need, cap,
		"  — au-delà, la production est réduite" if need > cap else ""]
	labor_label.add_theme_color_override("font_color", C_BAD if need > cap else C_MUTED)

	# Rapport
	if rep.has("revenue"):
		report_labels.customers.text = "%d%s" % [rep.customers,
			"  (%d non servis)" % rep.service_lost if rep.service_lost > 0 else ""]
		report_labels.revenue.text = Sim.format_money(rep.revenue)
		report_labels.salaries.text = "−" + Sim.format_money(rep.salaries)
		report_labels.rent.text = "−" + Sim.format_money(rep.rent)
		report_labels.ingredients.text = "−" + Sim.format_money(rep.ingredients)
		report_labels.other.text = "−" + Sim.format_money(rep.marketing + rep.interest + rep.fees)
		report_labels.profit.text = Sim.format_money(rep.profit)
		report_labels.profit.add_theme_color_override("font_color", C_GOOD if rep.profit >= 0 else C_BAD)
		report_labels.rep.text = "%+.1f" % rep.rep_delta

	# Ingrédients
	var needs := {}
	for ing in Sim.INGREDIENT_ORDER:
		needs[ing] = 0.0
	for id in Sim.PRODUCT_ORDER:
		if sim.unlocked[id]:
			for ing in Sim.PRODUCTS[id].recipe:
				needs[ing] += sim.plan[id] * Sim.PRODUCTS[id].recipe[ing]
	for ing in Sim.INGREDIENT_ORDER:
		var row: Dictionary = ing_rows[ing]
		var base: float = Sim.INGREDIENTS[ing].base
		var p: float = sim.market[ing]
		row.stock.text = "%d kg" % int(sim.stock[ing])
		row.need.text = "besoin %.0f kg/j" % needs[ing]
		row.price.text = "%.2f €/kg" % p
		row.price.add_theme_color_override("font_color",
			C_GOOD if p < base * 0.95 else (C_BAD if p > base * 1.1 else C_TEXT))

	# Équipe
	staff.bakers.text = str(sim.bakers)
	staff.sellers.text = str(sim.sellers)
	var cust: float = sim.expected_customers()
	staff.service.text = "Clients attendus : %d · capacité de service : %d" % [cust, sim.service_capacity()]
	staff.service.add_theme_color_override("font_color", C_BAD if cust > sim.service_capacity() else C_MUTED)

	# Investissements
	_refresh_upgrade(invest.oven, Sim.OVEN_LEVELS, sim.oven_level, "capacité ×%.1f", "mult")
	_refresh_upgrade(invest.shop, Sim.SHOP_LEVELS, sim.shop_level, "clientèle ×%.1f", "mult")
	invest.marketing_label.text = "%d €/jour  →  +%d %% de clients" % [sim.marketing, sim.marketing_effect() * 100]

	# Finance
	finance.loan.text = Sim.format_money(sim.loan)
	finance.interest.text = "Intérêts : %s / jour" % Sim.format_money(sim.loan * Sim.LOAN_DAILY_RATE)
	finance.borrow.disabled = sim.loan + Sim.LOAN_CHUNK > Sim.LOAN_MAX
	finance.repay.disabled = sim.loan <= 0.0 or sim.cash < minf(Sim.LOAN_CHUNK, sim.loan)
	finance.fixed.text = "Charges fixes : %s / jour" % Sim.format_money(sim.daily_fixed_costs())
	finance.goal.value = clampf(sim.cash / Sim.GOAL_CASH * 100.0, 0.0, 100.0)
	finance.goal_label.text = "Objectif : %s / %s" % [Sim.format_money(maxf(sim.cash, 0.0)), Sim.format_money(Sim.GOAL_CASH)]

	chart.set_data(sim.history_cash, sim.history_profit)


func _refresh_upgrade(w: Dictionary, levels: Array, level: int, fmt: String, key: String) -> void:
	w.current.text = "%s  (%s)" % [levels[level].name, fmt % levels[level][key]]
	if level + 1 >= levels.size():
		w.button.text = "Niveau maximum"
		w.button.disabled = true
	else:
		var nxt: Dictionary = levels[level + 1]
		w.button.text = "%s · %s" % [nxt.name, Sim.format_money(nxt.cost)]
		w.button.disabled = sim.cash < nxt.cost


# ============================================================================
# Construction de l'interface
# ============================================================================
func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = C_BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	root.add_child(_build_top_bar())

	var events := Label.new()
	events.add_theme_color_override("font_color", C_ACCENT)
	events.add_theme_font_size_override("font_size", 13)
	top.events = events
	root.add_child(events)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 10)
	root.add_child(cols)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.6
	left.add_theme_constant_override("separation", 10)
	cols.add_child(left)
	left.add_child(_build_products())
	var bottom := HBoxContainer.new()
	bottom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom.add_theme_constant_override("separation", 10)
	left.add_child(bottom)
	var report := _build_report()
	report.custom_minimum_size.x = 300
	bottom.add_child(report)
	var chart_panel := _build_chart()
	chart_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(chart_panel)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	cols.add_child(right)
	var tabs := _build_tabs()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.size_flags_stretch_ratio = 1.4
	right.add_child(tabs)
	right.add_child(_build_journal())

	dialog = AcceptDialog.new()
	add_child(dialog)


func _build_top_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 18)

	var title := Label.new()
	title.text = "FOURNIL"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", C_ACCENT)
	bar.add_child(title)

	top.day = _label("", C_TEXT)
	bar.add_child(top.day)
	bar.add_child(_spacer())

	bar.add_child(_stat("Trésorerie", "cash"))
	bar.add_child(_stat("Réputation", "rep"))
	bar.add_child(_spacer())

	var group := ButtonGroup.new()
	var names := ["II", "1×", "2×", "4×", "8×"]
	for i in range(names.size()):
		var b := Button.new()
		b.text = names[i]
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(42, 0)
		b.tooltip_text = "Pause (Espace)" if i == 0 else "Vitesse %s (touche %d)" % [names[i], i]
		b.pressed.connect(_set_speed.bind(i))
		speed_buttons.append(b)
		bar.add_child(b)

	var next := Button.new()
	next.text = "Jour suivant ›"
	next.tooltip_text = "Avancer d'un jour (N, en pause)"
	next.pressed.connect(func():
		if not sim.game_over:
			_next_day())
	bar.add_child(next)

	var menu := MenuButton.new()
	menu.text = "Partie ▾"
	menu.flat = false
	var popup := menu.get_popup()
	popup.add_item("Sauvegarder", 0)
	popup.add_item("Charger", 1)
	popup.add_separator()
	popup.add_item("Nouvelle partie", 2)
	popup.id_pressed.connect(_on_menu)
	bar.add_child(menu)
	return bar


func _on_menu(id: int) -> void:
	match id:
		0: _save()
		1: _load()
		2: _new_game()


func _stat(caption: String, key: String) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.add_child(_label(caption, C_MUTED, 13))
	var v := _label("", C_TEXT, 18)
	top[key] = v
	box.add_child(v)
	return box


func _build_products() -> Control:
	var panel := _panel("Production & prix")
	var box: VBoxContainer = panel.get_meta("body")

	var widths := [150, 104, 78, 70, 96, 78, 70]
	var header := HBoxContainer.new()
	var heads := ["Produit", "Prix", "Concurrent", "Demande", "À produire", "Vendus", "Marge/u"]
	for i in range(heads.size()):
		var h := _label(heads[i], C_MUTED, 12)
		h.custom_minimum_size.x = widths[i]
		header.add_child(h)
	box.add_child(header)
	box.add_child(HSeparator.new())

	for id in Sim.PRODUCT_ORDER:
		var def: Dictionary = Sim.PRODUCTS[id]
		var row := HBoxContainer.new()
		var lbl := _label(def.name, C_TEXT)
		lbl.custom_minimum_size.x = widths[0]
		row.add_child(lbl)

		var active := HBoxContainer.new()
		row.add_child(active)
		var price := SpinBox.new()
		price.step = 0.05 if def.base_price < 5 else 0.5
		price.min_value = price.step
		price.max_value = def.base_price * 5.0
		price.suffix = "€"
		price.custom_minimum_size.x = widths[1] - 6
		price.tooltip_text = "Prix de vente. Prix de référence : %.2f €" % def.base_price
		price.value_changed.connect(func(v): sim.set_price(id, v); _refresh())
		active.add_child(price)
		active.add_child(_gap(6))

		var comp := _label("", C_MUTED)
		comp.custom_minimum_size.x = widths[2]
		comp.tooltip_text = "Prix pratiqué par %s" % Sim.COMPETITOR_NAME
		active.add_child(comp)
		var forecast := _label("", C_TEXT)
		forecast.custom_minimum_size.x = widths[3]
		forecast.tooltip_text = "Demande estimée pour demain (hors aléas)"
		active.add_child(forecast)

		var plan := SpinBox.new()
		plan.min_value = 0
		plan.max_value = 5000
		plan.step = 1
		plan.custom_minimum_size.x = widths[4] - 6
		plan.tooltip_text = "Quantité à produire chaque jour. Les invendus sont perdus."
		plan.value_changed.connect(func(v): sim.set_plan(id, int(v)); _refresh())
		active.add_child(plan)
		active.add_child(_gap(6))

		var sold := _label("", C_MUTED)
		sold.custom_minimum_size.x = widths[5]
		sold.tooltip_text = "Vendus / produits hier"
		active.add_child(sold)
		var marg := _label("", C_TEXT)
		marg.custom_minimum_size.x = widths[6]
		marg.tooltip_text = "Marge unitaire (prix − ingrédients − main d'œuvre)"
		active.add_child(marg)

		var locked := HBoxContainer.new()
		row.add_child(locked)
		var unlock := Button.new()
		unlock.pressed.connect(func(): sim.unlock_product(id); _sync_inputs(); _refresh())
		locked.add_child(unlock)
		locked.add_child(_label("  Nouvelle recette à fort panier", C_MUTED, 13))

		rows[id] = {"price": price, "comp": comp, "forecast": forecast, "plan": plan,
			"sold": sold, "margin": marg, "unlock": unlock, "active": active, "locked": locked}
		box.add_child(row)

	box.add_child(HSeparator.new())
	labor_label = _label("", C_MUTED, 13)
	box.add_child(labor_label)
	labor_bar = ProgressBar.new()
	labor_bar.show_percentage = false
	labor_bar.custom_minimum_size.y = 8
	box.add_child(labor_bar)
	return panel


func _build_report() -> Control:
	var panel := _panel("Rapport d'hier")
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 4)
	panel.get_meta("body").add_child(grid)
	var lines := [["customers", "Clients"], ["revenue", "Chiffre d'affaires"], ["salaries", "Salaires"],
		["rent", "Loyer"], ["ingredients", "Ingrédients"], ["other", "Marketing, intérêts, frais"],
		["profit", "Résultat"], ["rep", "Réputation"]]
	for l in lines:
		grid.add_child(_label(l[1], C_MUTED, 14))
		var v := _label("—", C_TEXT, 14)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		report_labels[l[0]] = v
		grid.add_child(v)
	return panel


func _build_chart() -> Control:
	var panel := _panel("Trésorerie")
	chart = LineChart.new()
	chart.custom_minimum_size = Vector2(0, 180)
	chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.get_meta("body").add_child(chart)
	return panel


func _build_journal() -> Control:
	var panel := _panel("Journal")
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	journal = RichTextLabel.new()
	journal.bbcode_enabled = true
	journal.scroll_following = true
	journal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	journal.add_theme_font_size_override("normal_font_size", 13)
	panel.get_meta("body").add_child(journal)
	return panel


func _build_tabs() -> Control:
	var tabs := TabContainer.new()

	# --- Ingrédients ---
	var ing := _tab_page(tabs, "Ingrédients")
	ing.add_child(_label("Achetez quand le marché est bas (vert) pour économiser.", C_MUTED, 13))
	for id in Sim.INGREDIENT_ORDER:
		var block := VBoxContainer.new()
		var line := HBoxContainer.new()
		var n := _label(Sim.INGREDIENTS[id].name, C_TEXT)
		n.custom_minimum_size.x = 70
		line.add_child(n)
		var stock := _label("", C_TEXT)
		stock.custom_minimum_size.x = 70
		line.add_child(stock)
		var price := _label("", C_TEXT)
		line.add_child(price)
		block.add_child(line)
		var line2 := HBoxContainer.new()
		var need := _label("", C_MUTED, 12)
		need.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line2.add_child(need)
		for kg in [10, 50, 200]:
			var b := Button.new()
			b.text = "+%d" % kg
			b.tooltip_text = "Acheter %d kg au prix du marché" % kg
			b.pressed.connect(func(): sim.buy_ingredient(id, kg); _refresh())
			line2.add_child(b)
		block.add_child(line2)
		ing.add_child(block)
		ing.add_child(HSeparator.new())
		ing_rows[id] = {"stock": stock, "price": price, "need": need}
	var auto := CheckButton.new()
	auto.text = "Achat automatique (+15 %)"
	auto.tooltip_text = "Complète le stock manquant chaque matin, au prix du marché majoré."
	auto.toggled.connect(func(on): sim.auto_buy = on)
	ing.add_child(auto)
	ing_rows.auto = auto

	# --- Équipe ---
	var team := _tab_page(tabs, "Équipe")
	staff.bakers = _staff_row(team, "Boulangers", "baker",
		"%d pts de travail/j · %d €/j" % [Sim.BAKER_POINTS, Sim.BAKER_SALARY])
	staff.sellers = _staff_row(team, "Vendeurs", "seller",
		"%d clients servis/j · %d €/j" % [Sim.SELLER_CAPACITY, Sim.SELLER_SALARY])
	staff.service = _label("", C_MUTED, 13)
	staff.service.autowrap_mode = TextServer.AUTOWRAP_WORD
	team.add_child(staff.service)
	team.add_child(_label("Recrutement : %d € de frais." % Sim.HIRE_FEE, C_MUTED, 12))

	# --- Investir ---
	var inv := _tab_page(tabs, "Investir")
	invest.oven = _upgrade_block(inv, "Four", func(): sim.upgrade_oven(); _refresh())
	invest.shop = _upgrade_block(inv, "Boutique", func(): sim.upgrade_shop(); _refresh())
	inv.add_child(_label("Marketing", C_ACCENT, 15))
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 500
	slider.step = 10
	slider.value_changed.connect(func(v): sim.set_marketing(v); _refresh())
	inv.add_child(slider)
	invest.marketing = slider
	invest.marketing_label = _label("", C_MUTED, 13)
	inv.add_child(invest.marketing_label)

	# --- Finance ---
	var fin := _tab_page(tabs, "Finance")
	fin.add_child(_label("Emprunt en cours", C_MUTED, 13))
	finance.loan = _label("", C_TEXT, 20)
	fin.add_child(finance.loan)
	finance.interest = _label("", C_MUTED, 13)
	fin.add_child(finance.interest)
	var lb := HBoxContainer.new()
	finance.borrow = Button.new()
	finance.borrow.text = "Emprunter %s" % Sim.format_money(Sim.LOAN_CHUNK)
	finance.borrow.pressed.connect(func(): sim.borrow(); _refresh())
	lb.add_child(finance.borrow)
	finance.repay = Button.new()
	finance.repay.text = "Rembourser"
	finance.repay.pressed.connect(func(): sim.repay(); _refresh())
	lb.add_child(finance.repay)
	fin.add_child(lb)
	fin.add_child(HSeparator.new())
	finance.fixed = _label("", C_MUTED, 13)
	fin.add_child(finance.fixed)
	fin.add_child(HSeparator.new())
	finance.goal_label = _label("", C_TEXT, 14)
	fin.add_child(finance.goal_label)
	finance.goal = ProgressBar.new()
	finance.goal.custom_minimum_size.y = 10
	finance.goal.show_percentage = false
	fin.add_child(finance.goal)

	# --- Aide ---
	var help := _tab_page(tabs, "Aide")
	var txt := RichTextLabel.new()
	txt.bbcode_enabled = true
	txt.fit_content = true
	txt.add_theme_font_size_override("normal_font_size", 13)
	txt.text = """[color=#e0a458]Chaque jour[/color] vos boulangers produisent ce que vous avez planifié (dans la limite de leur temps et des ingrédients), puis les clients achètent.

• Les invendus sont jetés : visez la [b]demande estimée[/b].
• Rupture de stock ou clients non servis → la réputation baisse.
• Prix trop élevé face à %s → les clients partent… et la réputation aussi.
• Le week-end et l'hiver attirent plus de monde.
• Baisser vos prix déclenche une guerre des prix.

[color=#8a8f9c]Raccourcis : Espace pause · 1-4 vitesse · N jour suivant[/color]""" % Sim.COMPETITOR_NAME
	help.add_child(txt)
	return tabs


func _staff_row(parent: Control, title: String, role: String, info: String) -> Label:
	parent.add_child(_label(title, C_ACCENT, 15))
	var row := HBoxContainer.new()
	var minus := Button.new()
	minus.text = "−"
	minus.custom_minimum_size.x = 36
	minus.pressed.connect(func(): sim.fire(role); _refresh())
	row.add_child(minus)
	var count := _label("", C_TEXT, 20)
	count.custom_minimum_size.x = 44
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(count)
	var plus := Button.new()
	plus.text = "+"
	plus.custom_minimum_size.x = 36
	plus.pressed.connect(func(): sim.hire(role); _refresh())
	row.add_child(plus)
	row.add_child(_gap(10))
	row.add_child(_label(info, C_MUTED, 12))
	parent.add_child(row)
	parent.add_child(HSeparator.new())
	return count


func _upgrade_block(parent: Control, title: String, action: Callable) -> Dictionary:
	parent.add_child(_label(title, C_ACCENT, 15))
	var current := _label("", C_TEXT, 13)
	parent.add_child(current)
	var button := Button.new()
	button.pressed.connect(action)
	parent.add_child(button)
	parent.add_child(HSeparator.new())
	return {"current": current, "button": button}


# --- Petits utilitaires d'interface ----------------------------------------
func _panel(title: String) -> PanelContainer:
	var panel := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	box.add_child(_label(title.to_upper(), C_MUTED, 12))
	panel.set_meta("body", box)
	return panel


func _tab_page(tabs: TabContainer, title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 10)
	scroll.add_child(m)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	m.add_child(box)
	tabs.add_child(scroll)
	return box


func _label(text: String, color: Color, font_size: int = 15) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", font_size)
	return l


func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


func _gap(w: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size.x = w
	return c


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 15

	var panel := StyleBoxFlat.new()
	panel.bg_color = C_PANEL
	panel.border_color = C_BORDER
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(8)
	panel.set_content_margin_all(12)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "TabContainer", panel)

	var btn := StyleBoxFlat.new()
	btn.bg_color = Color("2a2c34")
	btn.set_corner_radius_all(6)
	btn.content_margin_left = 10
	btn.content_margin_right = 10
	btn.content_margin_top = 5
	btn.content_margin_bottom = 5
	var hover := btn.duplicate()
	hover.bg_color = Color("353842")
	var pressed := btn.duplicate()
	pressed.bg_color = C_ACCENT.darkened(0.35)
	var disabled := btn.duplicate()
	disabled.bg_color = Color("1c1d22")
	for type in ["Button", "MenuButton"]:
		t.set_stylebox("normal", type, btn)
		t.set_stylebox("hover", type, hover)
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("hover_pressed", type, pressed)
		t.set_stylebox("disabled", type, disabled)
		t.set_color("font_color", type, C_TEXT)
		t.set_color("font_disabled_color", type, Color("5a5e68"))

	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color("2a2c34")
	bar_bg.set_corner_radius_all(4)
	var bar_fill := bar_bg.duplicate()
	bar_fill.bg_color = C_ACCENT
	t.set_stylebox("background", "ProgressBar", bar_bg)
	t.set_stylebox("fill", "ProgressBar", bar_fill)

	var tab_sel := StyleBoxFlat.new()
	tab_sel.bg_color = C_PANEL
	tab_sel.set_corner_radius_all(6)
	tab_sel.set_content_margin_all(8)
	var tab_un := tab_sel.duplicate()
	tab_un.bg_color = C_BG
	t.set_stylebox("tab_selected", "TabContainer", tab_sel)
	t.set_stylebox("tab_unselected", "TabContainer", tab_un)
	t.set_stylebox("tab_hovered", "TabContainer", tab_un)
	t.set_color("font_selected_color", "TabContainer", C_ACCENT)
	t.set_color("font_unselected_color", "TabContainer", C_MUTED)

	var sep := StyleBoxLine.new()
	sep.color = C_BORDER
	t.set_stylebox("separator", "HSeparator", sep)
	return t
