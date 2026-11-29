extends "res://scripts/ui/page.gd"
## Équipes : employés d'une boutique (moral, fatigue, compétence) et candidats de la ville.

const Staff := preload("res://scripts/staff.gd")

var selected_id := -1


func shop() -> Dictionary:
	var s: Dictionary = sim().shop_by_id(selected_id)
	if s.is_empty() or s.firm != 0 or s.franchise:
		s = sim().own_shops()[0]
		selected_id = s.id
	return s


func structure_key() -> String:
	var sh := shop()
	var ids: Array = sim().own_shops().map(func(x): return str(x.id))
	var emp: Array = sh.staff.map(func(e): return str(e.id))
	var cands: Array = sim().candidates.map(func(c): return str(c.id))
	return "%d|%s|%s|%s" % [sh.id, ",".join(ids), ",".join(emp), ",".join(cands)]


func build() -> void:
	var s = sim()
	var sh := shop()
	var city: String = s.city_of(sh)

	var head := K.hbox(10)
	content.add_child(head)
	var picker := OptionButton.new()
	var mine: Array = s.own_shops()
	mine.sort_custom(func(a, b): return s.shop_label(a) < s.shop_label(b))
	for i in range(mine.size()):
		picker.add_item(s.shop_label(mine[i]), mine[i].id)
		if mine[i].id == sh.id:
			picker.select(i)
	picker.item_selected.connect(func(i): selected_id = picker.get_item_id(i); main.refresh())
	head.add_child(picker)
	var load_l := K.note("", K.MUTED, 13)
	head.add_child(load_l)
	bind(func():
		var units := 0
		for pid in sh.catalog:
			units += sh.plan.get(pid, 0)
		load_l.text = "Production : %d / %d pts · vente : %d / %d articles · masse salariale %s/jour" % [
			s.planned_labor(sh), s.capacity(sh), units, s.service_capacity(sh), money(Staff.wages(s, sh))])

	# --- Employés ---
	var p := K.panel("Employés de la boutique")
	content.add_child(p)
	var b := K.body(p)
	var w := [170, 130, 90, 80, 110, 110]
	var hdr := K.hbox(0)
	for i in range(6):
		hdr.add_child(K.cell(["Nom", "Poste", "Compétence", "Salaire", "Moral", "Fatigue"][i], w[i], K.MUTED, 12))
	b.add_child(hdr)
	b.add_child(HSeparator.new())
	var others: Array = s.own_shops().filter(func(x): return x.id != sh.id and s.city_of(x) == city)
	for e in sh.staff:
		var row := K.hbox(0)
		b.add_child(row)
		row.add_child(K.cell(e.name, w[0]))
		row.add_child(K.cell(D.ROLES[e.role].name, w[1], K.MUTED))
		var sk := K.cell("", w[2], K.ACCENT)
		row.add_child(sk)
		var sal := K.cell("", w[3])
		sal.tooltip_text = "Salaire attendu pour cette compétence : %s" % money(Staff.expected_salary(e.role, e.skill))
		row.add_child(sal)
		var mor := K.progress(8)
		mor.custom_minimum_size.x = w[4] - 12
		mor.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(mor)
		row.add_child(K.gap(12))
		var fat := K.progress(8)
		fat.custom_minimum_size.x = w[5] - 12
		fat.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(fat)
		row.add_child(K.gap(12))
		var menu := MenuButton.new()
		menu.text = "Actions ▾"
		menu.flat = false
		var pop := menu.get_popup()
		pop.add_item("Augmenter de 10 %% (+18 moral)", 0)
		pop.add_item("Former : +0,08 compétence (%s)" % money(D.TRAIN_COST * (2.0 if e.role == "chef" else 1.0)), 1)
		pop.add_item("Licencier (indemnité %s)" % money(e.salary * D.SEVERANCE_DAYS), 2)
		if not others.is_empty():
			pop.add_separator()
			for o in others:
				pop.add_item("Muter → %s" % s.districts[o.district].name, 100 + o.id)
		pop.id_pressed.connect(func(id):
			K.sfx("click")
			match id:
				0: Staff.give_raise(s, e.id)
				1: Staff.train(s, e.id)
				2: Staff.fire(s, e.id)
				_: Staff.transfer(s, e.id, s.shop_by_id(id - 100))
			main.refresh())
		row.add_child(menu)
		bind(func():
			sk.text = "%.2f %s" % [e.skill, K.stars(e.skill)]
			sal.text = money(e.salary)
			mor.value = e.morale
			mor.add_theme_stylebox_override("fill", _fill(K.GOOD if e.morale >= 60 else (K.ACCENT if e.morale >= 35 else K.BAD)))
			mor.tooltip_text = "Moral %d/100 — sous 25, risque de démission" % int(e.morale)
			fat.value = e.fatigue
			fat.add_theme_stylebox_override("fill", _fill(K.BAD if e.fatigue >= 60 else K.ACCENT))
			fat.tooltip_text = "Fatigue %d/100 — réduit l'efficacité et le moral" % int(e.fatigue))
	b.add_child(K.note("Le moral dépend du salaire (comparé à la compétence), de la fatigue, de la santé de la boutique et de la présence d'un gérant. La fatigue monte quand la charge dépasse 95 % de la capacité.", K.MUTED, 12))

	# --- Candidats ---
	var cp := K.panel("Candidats à %s (renouvelés chaque semaine)" % D.CITIES[city].name)
	content.add_child(cp)
	var cb := K.body(cp)
	var cands: Array = s.candidates.filter(func(c): return c.city == city)
	if cands.is_empty():
		cb.add_child(K.label("Aucun candidat cette semaine.", K.MUTED, 13))
	for c in cands:
		var row := K.hbox(0)
		cb.add_child(row)
		row.add_child(K.cell(c.name, w[0]))
		row.add_child(K.cell(D.ROLES[c.role].name, w[1], K.MUTED))
		row.add_child(K.cell("%.2f %s" % [c.skill, K.stars(c.skill)], w[2], K.ACCENT))
		row.add_child(K.cell(money(c.salary), w[3]))
		row.add_child(K.cell("dispo. %d j" % maxi(0, c.expires - s.day), 80, K.MUTED, 12))
		var hint := ""
		match c.role:
			"chef": hint = "Qualité +%d %% · %d pts" % [int((0.12 + 0.2 * (c.skill - 1.0)) * 100), int(D.ROLES.chef.output * c.skill)]
			"boulanger": hint = "%d pts de production/j" % int(D.ROLES.boulanger.output * c.skill)
			"vendeur": hint = "%d articles vendus/j" % int(D.ROLES.vendeur.output * c.skill)
			"gerant": hint = "+5 moral, production plus juste"
		row.add_child(K.cell(hint, 140, K.MUTED, 12))
		row.add_child(K.button("Embaucher · %s" % money(D.HIRE_FEE), act(func(): Staff.hire(s, c.id, sh)), "Embaucher dans la boutique sélectionnée"))


func _fill(c: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(4)
	return sb
