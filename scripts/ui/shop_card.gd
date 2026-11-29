extends VBoxContainer
## Fiche boutique : tout ce qui compte sur un seul écran, sans tableau à remplir.
## Positionnement (3 boutons), vitrine (étiquettes à cocher), politique de prix (un curseur),
## équipe (pilotée automatiquement), agrandissements.

const K := preload("res://scripts/ui/kit.gd")
const D := preload("res://scripts/data.gd")
const Sim := preload("res://scripts/simulation.gd")
const Market := preload("res://scripts/market.gd")
const Staff := preload("res://scripts/staff.gd")
const Autopilot := preload("res://scripts/autopilot.gd")
const Alerts := preload("res://scripts/alerts.gd")

const SEG_COLORS := {"presses": Color("7fb2e5"), "familles": Color("e0a458"), "gourmets": Color("c98bdb"),
	"touristes": Color("6cc08b")}

var main
var shop_id := -1
var _key := ""
var _binds: Array = []


func setup(main_node, id: int) -> void:
	main = main_node
	shop_id = id
	add_theme_constant_override("separation", 12)
	custom_minimum_size.x = 760


func refresh() -> void:
	var s = main.sim
	var sh: Dictionary = s.shop_by_id(shop_id)
	if sh.is_empty() or sh.firm != 0:
		main.close_window()
		return
	var key := "%s|%s|%d|%s|%d" % [sh.position, sh.catalog, sh.level, s.unlocked.values(), s.season_index()]
	if key != _key:
		_key = key
		for c in get_children():
			c.queue_free()
		_binds.clear()
		_build(sh)
	for fn in _binds:
		fn.call()


func _build(sh: Dictionary) -> void:
	var s = main.sim
	var dist: Dictionary = s.districts[sh.district]
	var site: Dictionary = dist.sites[sh.site]

	# --- Résumé ---
	var sum := K.hbox(18)
	add_child(sum)
	for item in [["Chiffre d'affaires", "rev"], ["Résultat", "profit"], ["Fidélité", "loy"], ["Qualité", "q"]]:
		var col := K.vbox(0)
		col.add_child(K.label(item[0], K.MUTED, 11))
		var v := K.label("", K.TEXT, 18)
		col.add_child(v)
		sum.add_child(col)
		var k: String = item[1]
		_binds.append(func():
			var last: Dictionary = sh.last
			if k == "rev":
				v.text = Sim.format_money(last.get("revenue", 0.0)) + "/j"
			elif k == "profit":
				var avg: float = Sim._avg(sh.profit_hist)
				v.text = Sim.format_money(avg) + "/j"
				v.add_theme_color_override("font_color", K.GOOD if avg >= 0 else K.BAD)
			elif k == "loy":
				v.text = "%d %%" % int(sh.loyalty * 100)
			else:
				v.text = "%.2f" % Market.shop_quality(s, sh))
	sum.add_child(K.spacer())
	var issues := K.note("", K.ACCENT, 12)
	issues.custom_minimum_size.x = 260
	sum.add_child(issues)
	_binds.append(func():
		var mine: Array = Alerts.collect(s).filter(func(a): return a.shop == sh.id)
		issues.text = "✔ Rien à signaler" if mine.is_empty() else "\n".join(mine.map(func(a): return "⚠ " + a.title))
		issues.add_theme_color_override("font_color", K.GOOD if mine.is_empty() else K.ACCENT))

	if sh.franchise:
		add_child(K.note("Boutique franchisée : le franchisé applique le modèle de votre enseigne et vous verse %d %% de son chiffre d'affaires. Qualité du franchisé : %d %%." \
			% [int(D.FRANCHISE_ROYALTY * 100), int(sh.franchise_q * 100)], K.TEXT, 14))
		add_child(K.button("Résilier la franchise", func():
			s.close_shop(sh)
			main.close_window()))
		return

	# --- Clientèle et positionnement ---
	var cols := K.hbox(14)
	add_child(cols)
	var left := K.vbox(6)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	left.add_child(K.label("CLIENTÈLE ATTIRÉE", K.MUTED, 11))
	var bars := {}
	for seg in D.SEGMENT_ORDER:
		var r := K.hbox(6)
		var l := K.cell(D.SEGMENTS[seg].name, 76, K.TEXT, 12)
		l.tooltip_text = D.SEGMENTS[seg].desc
		r.add_child(l)
		var pb := K.progress(8)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var fill := StyleBoxFlat.new()
		fill.bg_color = SEG_COLORS[seg]
		fill.set_corner_radius_all(4)
		pb.add_theme_stylebox_override("fill", fill)
		r.add_child(pb)
		var pct := K.cell("", 70, K.MUTED, 11)
		r.add_child(pct)
		left.add_child(r)
		bars[seg] = [pb, pct]
	var mix: Dictionary = D.ARCHETYPES[dist.archetype].mix
	left.add_child(K.note("Le quartier compte " + ", ".join(D.SEGMENT_ORDER.map(func(g): return "%d %% de %s" % [int(mix[g] * 100), D.SEGMENTS[g].name.to_lower()])) + ".", K.MUTED, 11))
	var fc := {}
	_binds.append(func():
		fc.clear()
		fc.merge(Market.forecast_shop(s, sh))
		var segs: Dictionary = fc.get("segments", {})
		var tot := 0.0
		for g in segs:
			tot += segs[g]
		for g in D.SEGMENT_ORDER:
			bars[g][0].max_value = maxf(tot, 1.0)
			bars[g][0].value = segs.get(g, 0.0)
			bars[g][1].text = "%d %%" % int(segs.get(g, 0.0) / tot * 100) if tot > 0 else "—")

	var right := K.vbox(6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	right.add_child(K.label("POSITIONNEMENT", K.MUTED, 11))
	var prow := K.hbox(6)
	right.add_child(prow)
	var group := ButtonGroup.new()
	for pos in D.POSITION_ORDER:
		var b := Button.new()
		b.text = D.POSITIONS[pos].name
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = sh.position == pos
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = "%s\nChanger coûte %s et déroute les habitués." % [D.POSITIONS[pos].desc, Sim.format_money(s.reposition_cost(sh))]
		b.pressed.connect(func():
			K.sfx("click")
			if pos != sh.position and not s.set_position(sh, pos):
				_key = ""
			main.refresh())
		prow.add_child(b)
	right.add_child(K.note(D.POSITIONS[sh.position].desc, K.MUTED, 11))
	# Politique de prix
	right.add_child(K.label("PRIX", K.MUTED, 11))
	var price_row := K.hbox(8)
	right.add_child(price_row)
	var slider := HSlider.new()
	slider.min_value = -0.2
	slider.max_value = 0.3
	slider.step = 0.05
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.set_value_no_signal(sh.get("price_policy", 0.0))
	var pv := K.cell("", 150, K.TEXT, 12)
	slider.value_changed.connect(func(v):
		sh.price_policy = v
		Autopilot.flags(sh).prices = true
		Autopilot.run_prices(s, sh)
		main.refresh())
	price_row.add_child(slider)
	price_row.add_child(pv)
	_binds.append(func():
		var v: float = sh.get("price_policy", 0.0)
		pv.text = "prix normal" if absf(v) < 0.01 else ("%+d %% (%s)" % [int(round(v * 100)), "volumes" if v < 0 else "marge"])
		pv.add_theme_color_override("font_color", K.BAD if v > 0.24 else K.TEXT))
	right.add_child(K.note("Moins cher : plus de clients et de fidélité. Plus cher : plus de marge, mais au-delà de +25 % la réputation souffre.", K.MUTED, 11))

	# --- Vitrine ---
	var vit_head := K.hbox(8)
	add_child(vit_head)
	vit_head.add_child(K.label("VITRINE  %d / %d" % [sh.catalog.size(), s.slots(sh)], K.MUTED, 11))
	vit_head.add_child(K.note("Cliquez pour ajouter ou retirer un produit. Les étoiles indiquent l'attrait pour la clientèle de ce quartier.", K.MUTED, 11))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	add_child(flow)
	for pid in D.PRODUCT_ORDER:
		if not s.unlocked[pid]:
			continue
		var p: Dictionary = D.PRODUCTS[pid]
		var on: bool = pid in sh.catalog
		var avail: bool = Market.available(s, pid)
		var stars := _stars(mix, sh.position, pid)
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = on
		b.text = "%s  %s" % [p.name, "★".repeat(stars) + "☆".repeat(3 - stars)]
		b.add_theme_font_size_override("font_size", 12)
		b.disabled = not avail and not on
		b.tooltip_text = ("Hors saison (%s)" % D.SEASONS[p.season]) if not avail else "%s · %.2f € · %s" % [p.cat, p.base_price, _fans(pid)]
		b.toggled.connect(func(pressed):
			K.sfx("click")
			if pressed:
				if not s.add_product(sh, pid):
					_key = ""
			else:
				s.remove_product(sh, pid)
			main.refresh())
		flow.add_child(b)
	var more: int = D.PRODUCT_ORDER.filter(func(x): return not s.unlocked[x]).size()
	if more > 0:
		flow.add_child(K.button("+ %d recette(s) à découvrir" % more, func(): main.open_page("company")))

	# --- Équipe et agrandissements ---
	var bottom := K.hbox(14)
	add_child(bottom)
	var team := K.vbox(4)
	team.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(team)
	team.add_child(K.label("ÉQUIPE", K.MUTED, 11))
	var tl := K.note("", K.TEXT, 13)
	team.add_child(tl)
	var trow := K.hbox(8)
	team.add_child(trow)
	var auto := CheckButton.new()
	auto.text = "Gestion automatique"
	auto.add_theme_font_size_override("font_size", 12)
	auto.tooltip_text = "Production calée sur la demande, recrutements et augmentations au besoin."
	var fl: Dictionary = Autopilot.flags(sh)
	auto.set_pressed_no_signal(fl.production and fl.staff)
	auto.toggled.connect(func(on):
		fl.production = on
		fl.staff = on
		main.refresh())
	trow.add_child(auto)
	trow.add_child(K.button("Détails ›", func(): main.open_page("staff", sh.id)))
	_binds.append(func():
		var parts: Array = []
		for role in D.ROLE_ORDER:
			var n: int = Staff.count(sh, role)
			if n > 0:
				parts.append("%d %s" % [n, D.ROLES[role].name.to_lower()])
		var morale := 0.0
		for e in sh.staff:
			morale += e.morale
		tl.text = ", ".join(parts) + " · moral %d/100" % int(morale / maxf(1.0, sh.staff.size())))

	var up := K.vbox(4)
	up.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(up)
	up.add_child(K.label("AGRANDIR", K.MUTED, 11))
	var b1 := K.button("", func():
		s.upgrade_shop(sh)
		main.refresh())
	up.add_child(b1)
	var b2 := K.button("", func():
		s.upgrade_oven(sh)
		main.refresh())
	up.add_child(b2)
	_binds.append(func():
		if sh.level + 1 < D.SHOP_LEVELS.size():
			var n: Dictionary = D.SHOP_LEVELS[sh.level + 1]
			b1.text = "%s (%d produits) · %s" % [n.name, n.slots, Sim.format_money(n.cost)]
			b1.disabled = s.cash() < n.cost
		else:
			b1.text = "Taille maximale"
			b1.disabled = true
		if sh.oven + 1 < D.OVEN_LEVELS.size():
			var o: Dictionary = D.OVEN_LEVELS[sh.oven + 1]
			b2.text = "%s · %s" % [o.name, Sim.format_money(o.cost)]
			b2.disabled = s.cash() < o.cost
		else:
			b2.text = "Four au maximum"
			b2.disabled = true)

	var foot := K.hbox(8)
	add_child(foot)
	foot.add_child(K.label("%s · %s · loyer %s/j · bail jusqu'au jour %d" % [site.name, D.SHOP_LEVELS[sh.level].name,
		Sim.format_money(s.shop_rent(sh)), sh.lease_end], K.MUTED, 11))
	foot.add_child(K.spacer())
	foot.add_child(K.button("Gestion détaillée", func(): main.open_page("shops", sh.id), "Prix et production produit par produit"))
	foot.add_child(K.button("Céder · %s" % Sim.format_money(s.shop_value(sh) * 0.4), func():
		if s.close_shop(sh):
			main.close_window()
		main.refresh()))


func _stars(mix: Dictionary, position: String, pid: String) -> int:
	var p: Dictionary = D.PRODUCTS[pid]
	var a := 0.0
	for seg in mix:
		a += mix[seg] * p.appeal.get(seg, 1.0) * D.SEGMENTS[seg].fit[position]
	return 3 if a >= 1.25 else (2 if a >= 0.95 else 1)


func _fans(pid: String) -> String:
	var fans: Array = []
	for seg in D.SEGMENT_ORDER:
		if D.PRODUCTS[pid].appeal.get(seg, 1.0) >= 1.3:
			fans.append(D.SEGMENTS[seg].name.to_lower())
	return ("apprécié des " + ", ".join(fans)) if fans.size() > 0 else "grand public"
