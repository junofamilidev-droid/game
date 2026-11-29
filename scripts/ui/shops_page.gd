extends "res://scripts/ui/page.gd"
## Gestion d'une boutique : positionnement, clientèle, vitrine, prix, production, agrandissements.

const Contracts := preload("res://scripts/contracts.gd")
const Market := preload("res://scripts/market.gd")
const Staff := preload("res://scripts/staff.gd")
const Expansion := preload("res://scripts/expansion.gd")
const ShareBar := preload("res://scripts/ui/share_bar.gd")
const Autopilot := preload("res://scripts/autopilot.gd")

const SEG_COLORS := {"presses": Color("7fb2e5"), "familles": Color("e0a458"), "gourmets": Color("c98bdb"),
	"touristes": Color("6cc08b")}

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
	return "%d|%s|%s|%s|%s|%d|%d|%s" % [sh.id, ",".join(ids), sh.catalog, sh.position, sim().unlocked.values(),
		sh.level, sim().season_index(), Autopilot.flags(sh).values() if not sh.franchise else []]


func build() -> void:
	var s = sim()
	var sh := shop()
	var dist: Dictionary = s.districts[sh.district]
	var site: Dictionary = dist.sites[sh.site]

	# --- Sélecteur ---
	var head := K.hbox(10)
	content.add_child(head)
	var picker := OptionButton.new()
	var mine: Array = s.player_shops()
	mine.sort_custom(func(a, b): return s.shop_label(a) < s.shop_label(b))
	for i in range(mine.size()):
		picker.add_item(("◇ " if mine[i].franchise else "") + s.shop_label(mine[i]), mine[i].id)
		if mine[i].id == sh.id:
			picker.select(i)
	picker.item_selected.connect(func(i): selected_id = picker.get_item_id(i); main.refresh())
	head.add_child(picker)
	head.add_child(K.spacer())
	if not sh.franchise:
		head.add_child(K.button("Modèle de l'enseigne", act(func(): s.set_as_brand_model(sh)),
			"Les nouvelles boutiques et franchises reprendront ce positionnement et cette vitrine"))
		head.add_child(K.button("Prix partout", act(func(): s.apply_prices_everywhere(sh)),
			"Applique cette politique de prix (relative à la référence locale) à toutes vos boutiques"))
	var sell := K.button("", act(func(): s.close_shop(sh)))
	head.add_child(sell)
	bind(func(): sell.text = ("Résilier la franchise" if sh.franchise else "Céder · %s" % money(s.shop_value(sh) * 0.4)))

	if sh.franchise:
		_franchise_view(sh)
		return

	# --- Pilotage automatique ---
	var ap := K.panel("Pilotage automatique")
	content.add_child(ap)
	var apb := K.body(ap)
	var aprow := K.hbox(16)
	apb.add_child(aprow)
	var flags: Dictionary = Autopilot.flags(sh)
	var labels := {"production": ["Production", "Produit chaque jour la demande prévue + 10 %."],
		"staff": ["Équipe", "Recrute quand l'équipe est débordée, se sépare des sureffectifs, augmente les employés démotivés."],
		"prices": ["Prix", "Aligne les prix sur le prix jugé normal pour votre positionnement."],
		"vitrine": ["Entretien de la vitrine", "Retire les produits hors saison et comble les places libres avec les recettes populaires du quartier. Ne touche pas à vos choix."]}
	for key in ["production", "staff", "prices", "vitrine"]:
		var cb := CheckButton.new()
		cb.text = labels[key][0]
		cb.tooltip_text = labels[key][1]
		cb.set_pressed_no_signal(flags[key])
		cb.add_theme_font_size_override("font_size", 13)
		cb.toggled.connect(func(on):
			flags[key] = on
			main.refresh())
		aprow.add_child(cb)
	apb.add_child(K.note("Désactivez une case pour reprendre la main (survolez pour le détail).", K.MUTED, 12))

	# --- Identité de la boutique ---
	var top := K.hbox(10)
	content.add_child(top)
	var idp := K.panel("Emplacement & positionnement")
	idp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(idp)
	var ib := K.body(idp)
	ib.add_child(K.note("%s — %s (%s). Passage ×%.2f." % [site.name, dist.name, D.ARCHETYPES[dist.archetype].name.to_lower(), site.traffic], K.TEXT, 13))
	var pos_row := K.hbox(8)
	pos_row.add_child(K.label("Positionnement", K.MUTED, 13))
	var pos := OptionButton.new()
	for i in range(D.POSITION_ORDER.size()):
		pos.add_item(D.POSITIONS[D.POSITION_ORDER[i]].name)
		if D.POSITION_ORDER[i] == sh.position:
			pos.select(i)
	pos.tooltip_text = "Changer de positionnement coûte %s (travaux) et déroute les habitués." % money(s.reposition_cost(sh))
	pos.item_selected.connect(func(i):
		if not s.set_position(sh, D.POSITION_ORDER[i]):
			invalidate()
		main.refresh())
	pos_row.add_child(pos)
	ib.add_child(pos_row)
	ib.add_child(K.note(D.POSITIONS[sh.position].desc, K.MUTED, 12))
	var lease := K.note("", K.MUTED, 12)
	ib.add_child(lease)
	var loy_row := K.hbox(8)
	loy_row.add_child(K.label("Fidélité", K.MUTED, 13))
	var loy := K.progress(8)
	loy.max_value = 0.6
	loy.step = 0.001
	loy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	loy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	loy_row.add_child(loy)
	var loy_l := K.cell("", 50, K.TEXT, 13)
	loy_row.add_child(loy_l)
	ib.add_child(loy_row)
	bind(func():
		lease.text = "Loyer %s/jour · bail jusqu'au jour %d%s" % [money(s.shop_rent(sh)), sh.lease_end,
			" — un rival convoite l'emplacement !" if sh.get("outbid_by", -1) >= 0 else ""]
		lease.add_theme_color_override("font_color", K.BAD if sh.get("outbid_by", -1) >= 0 else K.MUTED)
		loy.value = sh.loyalty
		loy_l.text = "%d %%" % int(sh.loyalty * 100))

	var cp := K.panel("Clientèle (prévision de demain)")
	cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(cp)
	var cb := K.body(cp)
	var segbars := {}
	for seg in D.SEGMENT_ORDER:
		var row := K.hbox(8)
		var lab := K.cell(D.SEGMENTS[seg].name, 80, K.TEXT, 13)
		lab.tooltip_text = D.SEGMENTS[seg].desc
		row.add_child(lab)
		var bar := K.progress(8)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("fill", _fill(SEG_COLORS[seg]))
		row.add_child(bar)
		var v := K.cell("", 120, K.MUTED, 12)
		row.add_child(v)
		cb.add_child(row)
		segbars[seg] = [bar, v]
	var mix: Dictionary = D.ARCHETYPES[dist.archetype].mix
	cb.add_child(K.note("Quartier : " + ", ".join(D.SEGMENT_ORDER.map(func(g): return "%s %d %%" % [D.SEGMENTS[g].name.to_lower(), int(mix[g] * 100)])), K.MUTED, 12))
	var fc_cache := {}
	bind(func():
		fc_cache.clear()
		fc_cache.merge(Market.forecast_shop(s, sh))
		var segs: Dictionary = fc_cache.get("segments", {})
		var tot := 0.0
		for g in segs:
			tot += segs[g]
		for g in D.SEGMENT_ORDER:
			var u: float = segs.get(g, 0.0)
			segbars[g][0].max_value = maxf(tot, 1.0)
			segbars[g][0].value = u
			segbars[g][1].text = "%d achats · %d %%" % [u, int(u / tot * 100) if tot > 0 else 0])

	# --- Vitrine ---
	var vp := K.panel("Vitrine (%d / %d produits) · %s" % [sh.catalog.size(), s.slots(sh), D.SHOP_LEVELS[sh.level].name])
	content.add_child(vp)
	var vb := K.body(vp)
	var w := [150, 104, 70, 90, 66, 104, 78, 70, 30]
	var header := K.hbox(0)
	var titles := ["Produit", "Prix", "Réf.", "Concurrence", "Demande", "À produire", "Vendus", "Marge/u", ""]
	for i in range(titles.size()):
		header.add_child(K.cell(titles[i], w[i], K.MUTED, 12))
	vb.add_child(header)
	vb.add_child(HSeparator.new())
	var manager: bool = Staff.has_role(sh, "gerant")
	for pid in sh.catalog:
		var def: Dictionary = D.PRODUCTS[pid]
		var row := K.hbox(0)
		vb.add_child(row)
		var name_l := K.cell(def.name, w[0])
		name_l.tooltip_text = _appeal_text(pid)
		name_l.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(name_l)
		if not Market.available(s, pid):
			row.add_child(K.label("Hors saison (%s)" % D.SEASONS[def.season], K.MUTED, 13))
			row.add_child(K.spacer())
			row.add_child(K.button("✕", act(func(): s.remove_product(sh, pid)), "Retirer de la vitrine"))
			continue
		var price := SpinBox.new()
		price.step = 0.05 if def.base_price < 5 else 0.5
		price.min_value = price.step
		price.max_value = def.base_price * 6.0
		price.suffix = "€"
		price.custom_minimum_size.x = w[1] - 8
		price.set_value_no_signal(sh.prices[pid])
		price.editable = not flags.prices
		if flags.prices:
			price.tooltip_text = "Prix gérés par le pilote automatique"
		price.value_changed.connect(func(v): s.set_price(sh, pid, v); main.refresh())
		row.add_child(price)
		row.add_child(K.gap(8))
		var ref := K.cell("%.2f €" % Market.anchored_ref(s, sh, pid), w[2], K.MUTED)
		ref.tooltip_text = "Prix jugé normal pour une boutique %s dans ce quartier. Au-delà de +%d %%, réputation et fidélité souffrent." \
			% [D.POSITIONS[sh.position].name.to_lower(), int((D.FAIR_PRICE - 1.0) * 100)]
		row.add_child(ref)
		var comp := K.cell("", w[3], K.MUTED)
		comp.tooltip_text = "Prix le plus bas d'un concurrent dans le quartier"
		row.add_child(comp)
		var fc := K.cell("", w[4])
		row.add_child(fc)
		var plan := SpinBox.new()
		plan.max_value = 20000
		plan.custom_minimum_size.x = w[5] - 8
		plan.set_value_no_signal(sh.plan.get(pid, 0))
		plan.editable = not flags.production
		plan.tooltip_text = "Production gérée par le pilote automatique" if flags.production else "Quantité produite chaque jour (les invendus sont perdus)"
		plan.value_changed.connect(func(v): s.set_plan(sh, pid, int(v)); main.refresh())
		row.add_child(plan)
		row.add_child(K.gap(8))
		var sold := K.cell("", w[6], K.MUTED)
		row.add_child(sold)
		var marg := K.cell("", w[7])
		row.add_child(marg)
		row.add_child(K.button("✕", act(func(): s.remove_product(sh, pid)), "Retirer de la vitrine"))
		bind(func():
			var best := INF
			for other in s.shops_in(sh.district):
				if other.firm != 0 and pid in other.catalog:
					best = minf(best, Market.effective_price(s, other, pid))
			comp.text = "—" if best == INF else "%.2f €" % best
			comp.add_theme_color_override("font_color", K.MUTED if best == INF or sh.prices[pid] <= best else K.BAD)
			fc.text = str(int(round(fc_cache.get("demand", {}).get(pid, 0.0))))
			if flags.production:
				plan.set_value_no_signal(sh.plan.get(pid, 0))
			if flags.prices:
				price.set_value_no_signal(sh.prices[pid])
			var last: Dictionary = sh.last
			sold.text = "%d / %d" % [last.sold.get(pid, 0), last.produced.get(pid, 0)] if last.has("sold") else "—"
			var m: float = s.unit_margin(sh, pid)
			marg.text = "%+.2f €" % m
			marg.add_theme_color_override("font_color", K.GOOD if m > 0 else K.BAD))
	# Ajout d'un produit
	var add_row := K.hbox(8)
	vb.add_child(add_row)
	var choice := OptionButton.new()
	var options: Array = D.PRODUCT_ORDER.filter(func(p): return s.unlocked[p] and not p in sh.catalog)
	for pid in options:
		var d: Dictionary = D.PRODUCTS[pid]
		choice.add_item("%s%s" % [d.name, "" if Market.available(s, pid) else " (hors saison)"])
	add_row.add_child(choice)
	var add_b := K.button("Ajouter en vitrine", act(func():
		if choice.selected >= 0:
			s.add_product(sh, options[choice.selected])))
	add_b.disabled = options.is_empty() or sh.catalog.size() >= s.slots(sh)
	add_row.add_child(add_b)
	add_row.add_child(K.note("Survolez un produit pour voir à quels clients il plaît. D'autres recettes : onglet Entreprise.", K.MUTED, 12))
	vb.add_child(HSeparator.new())
	var labor_l := K.label("", K.MUTED, 13)
	vb.add_child(labor_l)
	var labor_bar := K.progress()
	vb.add_child(labor_bar)
	bind(func():
		var cap: float = s.capacity(sh)
		var pro: float = Contracts.contract_labor(s, sh.id)
		var need: float = s.planned_labor(sh) + pro
		labor_bar.max_value = maxf(cap, 1.0)
		labor_bar.value = minf(need, cap)
		labor_l.text = "Travail planifié : %d / %d pts%s%s" % [need, cap,
			" (dont %d pour les contrats)" % pro if pro > 0 else "",
			"  — au-delà, la production est réduite : recrutez (onglet Équipes)" if need > cap else ""]
		labor_l.add_theme_color_override("font_color", K.BAD if need > cap else K.MUTED))

	# --- Équipe / agrandissement / rapport ---
	var cols := K.hbox(10)
	content.add_child(cols)
	var team := K.panel("Équipe")
	team.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(team)
	var tb := K.body(team)
	var team_l := K.note("", K.TEXT, 13)
	tb.add_child(team_l)
	var serv_l := K.note("", K.MUTED, 12)
	tb.add_child(serv_l)
	tb.add_child(K.button("Gérer l'équipe ›", func(): main.show_staff(sh.id)))
	bind(func():
		var parts: Array = []
		for role in D.ROLE_ORDER:
			var n: int = Staff.count(sh, role)
			if n > 0:
				parts.append("%d %s" % [n, D.ROLES[role].name.to_lower()])
		var morale := 0.0
		for e in sh.staff:
			morale += e.morale
		team_l.text = ", ".join(parts) + " · moral moyen %d" % int(morale / maxf(1.0, sh.staff.size()))
		var units := 0
		for pid in sh.catalog:
			units += sh.plan.get(pid, 0)
		serv_l.text = "Articles planifiés %d · capacité de vente %d · qualité %.2f" % [units, s.service_capacity(sh), Market.shop_quality(s, sh)]
		serv_l.add_theme_color_override("font_color", K.BAD if units > s.service_capacity(sh) else K.MUTED))

	var up := K.panel("Agrandir")
	up.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(up)
	var ub := K.body(up)
	_upgrade(ub, "Boutique", func(): return D.SHOP_LEVELS, func(): return sh.level,
		func(l): return "%d produits · cadre ×%.2f" % [l.slots, l.attract], func(): s.upgrade_shop(sh))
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
	for k in [["revenue", "Chiffre d'affaires"], ["costs", "Coûts"], ["profit", "Résultat"],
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


func _franchise_view(sh: Dictionary) -> void:
	var s = sim()
	var p := K.panel("Boutique franchisée")
	content.add_child(p)
	var b := K.body(p)
	b.add_child(K.note("Cette boutique appartient à un franchisé qui exploite votre marque. Il applique le modèle de l'enseigne et vous verse %d %% de son chiffre d'affaires." % int(D.FRANCHISE_ROYALTY * 100), K.TEXT, 14))
	var info := K.note("", K.MUTED, 13)
	b.add_child(info)
	bind(func():
		var last: Dictionary = sh.last
		info.text = "Qualité du franchisé : %d %% · positionnement %s · %d produits · chiffre d'affaires d'hier %s · redevance %s/jour%s" \
			% [int(sh.franchise_q * 100), D.POSITIONS[sh.position].name.to_lower(), sh.catalog.size(), money(last.get("revenue", 0.0)),
			money(last.get("revenue", 0.0) * D.FRANCHISE_ROYALTY),
			"\nUn franchisé en dessous de 90 % abîme la réputation de la marque." if sh.franchise_q < 0.9 else ""])


func _appeal_text(pid: String) -> String:
	var p: Dictionary = D.PRODUCTS[pid]
	var parts: Array = []
	for seg in D.SEGMENT_ORDER:
		var a: float = p.appeal.get(seg, 1.0)
		parts.append("%s %s" % [D.SEGMENTS[seg].name, "★★★" if a >= 2.0 else ("★★" if a >= 1.2 else ("★" if a >= 0.7 else "–"))])
	return "%s (%s)\n%s" % [p.name, p.cat, " · ".join(parts)]


func _fill(c: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(4)
	return sb


func _upgrade(parent: Control, title: String, levels_fn: Callable, level_fn: Callable, desc_fn: Callable, action: Callable) -> void:
	parent.add_child(K.label(title, K.ACCENT, 14))
	var cur := K.note("", K.TEXT, 13)
	parent.add_child(cur)
	var b := K.button("", act(action))
	b.clip_text = true
	b.custom_minimum_size.x = 120
	parent.add_child(b)
	bind(func():
		var levels: Array = levels_fn.call()
		var lvl: int = level_fn.call()
		cur.text = "%s · %s" % [levels[lvl].name, desc_fn.call(levels[lvl])]
		if lvl + 1 >= levels.size():
			b.text = "Niveau maximum"
			b.disabled = true
		else:
			b.text = "%s → %s" % [money(levels[lvl + 1].cost), levels[lvl + 1].name]
			b.tooltip_text = b.text
			b.disabled = sim().cash() < levels[lvl + 1].cost)
