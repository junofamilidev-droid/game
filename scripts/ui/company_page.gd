extends "res://scripts/ui/page.gd"
## Entreprise : recettes, marque (modèle, fidélité), savoir-faire, marketing, financement, charges.

const Market := preload("res://scripts/market.gd")


func structure_key() -> String:
	var s = sim()
	return "%s|%s|%d|%s" % [s.unlocked.values(), s.loyalty_card, s.tier, s.brand_catalog]


func build() -> void:
	var s = sim()
	var cols := K.hbox(10)
	content.add_child(cols)
	var left := K.vbox(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.3
	cols.add_child(left)
	var right := K.vbox(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)

	# --- Recettes ---
	var r := K.panel("Recettes (%d / %d maîtrisées)" % [s.unlocked.values().filter(func(v): return v).size(), D.PRODUCT_ORDER.size()])
	left.add_child(r)
	var rb := K.body(r)
	rb.add_child(K.note("Chaque recette plaît à certains clients plus qu'à d'autres. Une recette maîtrisée peut être mise en vitrine dans n'importe quelle boutique.", K.MUTED, 12))
	var cat := ""
	for pid in D.PRODUCT_ORDER:
		var def: Dictionary = D.PRODUCTS[pid]
		if def.cat != cat:
			cat = def.cat
			rb.add_child(K.label(cat, K.ACCENT, 13))
		var row := K.hbox(8)
		row.add_child(K.cell(def.name, 150, K.TEXT, 13))
		var fans: Array = []
		for seg in D.SEGMENT_ORDER:
			if def.appeal.get(seg, 1.0) >= 1.3:
				fans.append(D.SEGMENTS[seg].name.to_lower())
		var desc := "%.2f € · %s" % [def.base_price, ("plaît aux " + ", ".join(fans)) if fans.size() > 0 else "grand public"]
		if def.season >= 0:
			desc += " · %s uniquement" % D.SEASONS[def.season].to_lower()
		row.add_child(K.note(desc, K.MUTED, 12))
		if s.unlocked[pid]:
			row.add_child(K.label("Maîtrisée", K.GOOD, 12))
		else:
			var b := K.button("Mettre au point · %s" % money(def.unlock), act(func(): s.unlock_product(pid)))
			row.add_child(b)
			bind(func(): b.disabled = s.cash() < def.unlock)
		rb.add_child(row)

	# --- Marque ---
	var bp := K.panel("Marque")
	right.add_child(bp)
	var bb := K.body(bp)
	bb.add_child(K.note("Modèle de l'enseigne (nouvelles boutiques et franchises) : %s · %s." % [D.POSITIONS[s.brand_position].name,
		", ".join(s.brand_catalog.map(func(p): return D.PRODUCTS[p].name))], K.TEXT, 13))
	bb.add_child(K.note("Pour changer de modèle : onglet Boutiques → « Modèle de l'enseigne ».", K.MUTED, 12))
	var card := CheckButton.new()
	card.text = "Carte de fidélité (remise de %d %% aux clients)" % int(D.LOYALTY_CARD_COST * 100)
	card.set_pressed_no_signal(s.loyalty_card)
	card.disabled = not s.has_unlock("loyalty")
	card.tooltip_text = "La fidélité se gagne 60 % plus vite et se perd moins vite." if s.has_unlock("loyalty") else "Débloquée au statut « Chaîne locale »."
	card.toggled.connect(func(on):
		s.set_loyalty_card(on)
		main.refresh())
	bb.add_child(card)

	var q := K.panel("Savoir-faire de l'enseigne")
	right.add_child(q)
	var qb := K.body(q)
	var q_now := K.label("", K.TEXT, 14)
	qb.add_child(q_now)
	var q_btn := K.button("", act(func(): s.upgrade_training()))
	qb.add_child(q_btn)
	qb.add_child(K.note("Améliore la qualité dans toutes vos boutiques, en plus des chefs, du positionnement et des fournisseurs.", K.MUTED, 12))
	bind(func():
		var lvl: int = s.training
		q_now.text = "%s (qualité +%d %%)" % [D.TRAINING_LEVELS[lvl].name, int(D.TRAINING_LEVELS[lvl].quality * 100)]
		if lvl + 1 >= D.TRAINING_LEVELS.size():
			q_btn.text = "Niveau maximum"
			q_btn.disabled = true
		else:
			var nxt: Dictionary = D.TRAINING_LEVELS[lvl + 1]
			q_btn.text = "→ %s · %s" % [nxt.name, money(nxt.cost)]
			q_btn.disabled = s.cash() < nxt.cost)

	var m := K.panel("Marketing (tout le réseau)")
	right.add_child(m)
	var mb := K.body(m)
	var slider := HSlider.new()
	slider.max_value = 5000
	slider.step = 10
	slider.set_value_no_signal(s.marketing)
	slider.value_changed.connect(func(v): s.set_marketing(v); main.refresh())
	mb.add_child(slider)
	var ml := K.note("", K.MUTED, 13)
	mb.add_child(ml)
	bind(func():
		ml.text = "%s/jour → attractivité +%d %% (rendement décroissant, à proportionner au réseau)" \
			% [money(s.marketing), int(round((s.marketing_mult(0) - 1.0) * 100))])

	var f := K.panel("Financement")
	right.add_child(f)
	var fb := K.body(f)
	var loan_l := K.label("", K.TEXT, 16)
	fb.add_child(loan_l)
	var loan_info := K.note("")
	fb.add_child(loan_info)
	var lrow := K.hbox(8)
	var borrow := K.button("Emprunter %s" % money(D.LOAN_CHUNK), act(func(): s.borrow()))
	lrow.add_child(borrow)
	var repay := K.button("Rembourser", act(func(): s.repay()))
	lrow.add_child(repay)
	fb.add_child(lrow)
	bind(func():
		loan_l.text = "Emprunt : %s" % money(s.loan)
		loan_info.text = "Plafond %s (%s par boutique en propre) · intérêts %s/jour" \
			% [money(s.loan_limit()), money(D.LOAN_PER_SHOP), money(s.loan * D.LOAN_DAILY_RATE)]
		borrow.disabled = s.loan + D.LOAN_CHUNK > s.loan_limit()
		repay.disabled = s.loan <= 0.0 or s.cash() < minf(D.LOAN_CHUNK, s.loan))

	var c := K.panel("Charges quotidiennes")
	right.add_child(c)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	K.body(c).add_child(grid)
	var labels := {}
	for k in [["staff", "Salaires"], ["rent", "Loyers"], ["hq", "Siège (croît avec la taille)"], ["labs", "Laboratoires"],
			["marketing", "Marketing"], ["interest", "Intérêts"], ["total", "Total (hors ingrédients)"], ["value", "Valeur de l'entreprise"]]:
		grid.add_child(K.label(k[1], K.MUTED, 13))
		var v := K.label("", K.TEXT, 13)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(v)
		labels[k[0]] = v
	bind(func():
		var staff := 0.0
		var rent := 0.0
		for sh in s.own_shops():
			rent += s.shop_rent(sh)
			staff += s.shop_fixed_costs(sh) - s.shop_rent(sh)
		labels.staff.text = money(staff)
		labels.rent.text = money(rent)
		labels.hq.text = money(s._hq_cost(0))
		labels.labs.text = money(s.labs.size() * D.LAB_DAILY)
		labels.marketing.text = money(s.marketing)
		labels.interest.text = money(s.loan * D.LOAN_DAILY_RATE)
		labels.total.text = money(s.daily_fixed_costs())
		labels.value.text = money(s.company_value()))
