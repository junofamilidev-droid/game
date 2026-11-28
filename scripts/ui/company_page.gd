extends "res://scripts/ui/page.gd"
## Entreprise : qualité, recettes, marketing, financement, charges.


func structure_key() -> String:
	return str(sim().unlocked.values())


func build() -> void:
	var s = sim()
	var cols := K.hbox(10)
	content.add_child(cols)
	var left := K.vbox(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	var right := K.vbox(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)

	# --- Qualité ---
	var q := K.panel("Qualité de la marque")
	left.add_child(q)
	var qb := K.body(q)
	var q_now := K.label("", K.TEXT, 14)
	qb.add_child(q_now)
	var q_btn := K.button("", act(func(): s.upgrade_training()))
	qb.add_child(q_btn)
	qb.add_child(K.note("La qualité augmente l'attractivité de toutes vos boutiques. Voir aussi les ingrédients premium."))
	bind(func():
		var lvl: int = s.training
		q_now.text = "%s · qualité %.2f %s" % [D.TRAINING_LEVELS[lvl].name, s.quality(0), K.stars(s.quality(0))]
		if lvl + 1 >= D.TRAINING_LEVELS.size():
			q_btn.text = "Niveau maximum"
			q_btn.disabled = true
		else:
			var nxt: Dictionary = D.TRAINING_LEVELS[lvl + 1]
			q_btn.text = "→ %s · %s" % [nxt.name, money(nxt.cost)]
			q_btn.disabled = s.cash() < nxt.cost)

	# --- Recettes ---
	var r := K.panel("Recettes")
	left.add_child(r)
	var rb := K.body(r)
	for pid in D.PRODUCT_ORDER:
		var def: Dictionary = D.PRODUCTS[pid]
		var row := K.hbox(8)
		row.add_child(K.cell(def.name, 160))
		if s.unlocked[pid]:
			row.add_child(K.label("Au menu", K.GOOD, 13))
		else:
			var b := K.button("Débloquer · %s" % money(def.unlock), act(func(): s.unlock_product(pid)))
			row.add_child(b)
			bind(func(): b.disabled = s.cash() < def.unlock)
		rb.add_child(row)

	# --- Marketing ---
	var m := K.panel("Marketing (toutes boutiques)")
	left.add_child(m)
	var mb := K.body(m)
	var slider := HSlider.new()
	slider.max_value = 2000
	slider.step = 10
	slider.set_value_no_signal(s.marketing)
	slider.value_changed.connect(func(v): s.set_marketing(v); main.refresh())
	mb.add_child(slider)
	var ml := K.note("", K.MUTED, 13)
	mb.add_child(ml)
	bind(func():
		ml.text = "%s/jour → attractivité +%d %% (rendement décroissant, à adapter au nombre de boutiques)" \
			% [money(s.marketing), int(round((s.marketing_mult(0) - 1.0) * 100))])

	# --- Finance ---
	var f := K.panel("Financement")
	right.add_child(f)
	var fb := K.body(f)
	var loan_l := K.label("", K.TEXT, 18)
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
		loan_info.text = "Plafond : %s (%s par boutique) · intérêts : %s/jour" \
			% [money(s.loan_limit()), money(D.LOAN_PER_SHOP), money(s.loan * D.LOAN_DAILY_RATE)]
		borrow.disabled = s.loan + D.LOAN_CHUNK > s.loan_limit()
		repay.disabled = s.loan <= 0.0 or s.cash() < minf(D.LOAN_CHUNK, s.loan))

	# --- Charges ---
	var c := K.panel("Charges quotidiennes")
	right.add_child(c)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	K.body(c).add_child(grid)
	var labels := {}
	for k in [["staff", "Équipes et gérants"], ["rent", "Loyers"], ["hq", "Frais de siège"], ["marketing", "Marketing"],
			["interest", "Intérêts"], ["total", "Total (hors ingrédients)"]]:
		grid.add_child(K.label(k[1], K.MUTED, 13))
		var v := K.label("", K.TEXT, 13)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(v)
		labels[k[0]] = v
	bind(func():
		var staff := 0.0
		var rent := 0.0
		for sh in s.player_shops():
			rent += s.shop_rent(sh)
			staff += s.shop_fixed_costs(sh) - s.shop_rent(sh)
		labels.staff.text = money(staff)
		labels.rent.text = money(rent)
		labels.hq.text = money(s._hq_cost(0))
		labels.marketing.text = money(s.marketing)
		labels.interest.text = money(s.loan * D.LOAN_DAILY_RATE)
		labels.total.text = money(s.daily_fixed_costs()))

	var v := K.panel("Valeur de l'entreprise")
	right.add_child(v)
	var vl := K.label("", K.ACCENT, 20)
	K.body(v).add_child(vl)
	K.body(v).add_child(K.note("Trésorerie − emprunts + valeur des boutiques (aménagements, fours, rentabilité) + savoir-faire."))
	bind(func(): vl.text = money(s.company_value()))
