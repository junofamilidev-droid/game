extends "res://scripts/ui/page.gd"
## Achats : choix des fournisseurs, entrepôts par ville (stocks périssables), réapprovisionnement.

const Supply := preload("res://scripts/supply.gd")

var city := D.HOME_CITY


func structure_key() -> String:
	var s = sim()
	return "%s|%s|%s|%s" % [city, s.player_cities(), s.supplier_choice.values(), s.supplier_blocked.keys()]


func build() -> void:
	var s = sim()
	if not city in s.player_cities():
		city = s.player_cities()[0]

	# --- Fournisseurs ---
	var sp := K.panel("Fournisseurs (toute l'enseigne)")
	content.add_child(sp)
	var sb := K.body(sp)
	sb.add_child(K.note("Un fournisseur moins cher dégrade la qualité perçue des produits qui utilisent ses ingrédients ; un fournisseur peu fiable oblige parfois à acheter en urgence au comptant (+40 %).", K.MUTED, 12))
	for ing in D.INGREDIENT_ORDER:
		var row := K.hbox(8)
		row.add_child(K.cell(D.INGREDIENTS[ing].name, 100, K.TEXT, 14))
		var opt := OptionButton.new()
		opt.custom_minimum_size.x = 260
		var sups: Array = D.SUPPLIERS[ing]
		for i in range(sups.size()):
			var sup: Dictionary = sups[i]
			opt.add_item(sup.name + (" (exclusivité rivale)" if Supply.blocked(s, sup.id) else ""))
			opt.set_item_disabled(i, Supply.blocked(s, sup.id))
			if s.supplier_choice.get(ing, "") == sup.id:
				opt.select(i)
		var det := K.note("", K.MUTED, 12)
		opt.item_selected.connect(func(i):
			Supply.choose(s, ing, sups[i].id)
			main.refresh())
		row.add_child(opt)
		row.add_child(det)
		sb.add_child(row)
		bind(func():
			var sup: Dictionary = Supply.supplier(s, ing)
			det.text = "prix ×%.2f · qualité %.2f · fiabilité %d %%" % [sup.price, sup.quality, int(sup.reliability * 100)])

	# --- Entrepôt ---
	var head := K.hbox(10)
	content.add_child(head)
	var picker := OptionButton.new()
	var cities: Array = s.player_cities()
	for i in range(cities.size()):
		picker.add_item("Entrepôt de %s" % D.CITIES[cities[i]].name)
		if cities[i] == city:
			picker.select(i)
	picker.item_selected.connect(func(i):
		city = cities[i]
		main.refresh())
	head.add_child(picker)
	var cap_l := K.label("", K.MUTED, 13)
	head.add_child(cap_l)
	var cap_bar := K.progress(8)
	cap_bar.custom_minimum_size.x = 160
	cap_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(cap_bar)
	head.add_child(K.spacer())
	var up := K.button("", act(func(): Supply.upgrade_warehouse(s, city)))
	head.add_child(up)
	bind(func():
		var used: float = Supply.total(s, city)
		var cap: float = Supply.capacity(s, city)
		cap_l.text = "%d / %d kg" % [used, cap]
		cap_bar.max_value = cap
		cap_bar.value = used
		var w: Dictionary = Supply.ensure(s, city)
		if w.level + 1 < D.WAREHOUSE_LEVELS.size():
			var nxt: Dictionary = D.WAREHOUSE_LEVELS[w.level + 1]
			up.text = "%s · %s" % [nxt.name, money(nxt.cost)]
			up.disabled = s.cash() < nxt.cost
		else:
			up.text = "Capacité maximale"
			up.disabled = true)

	var warn := K.note("", K.BAD, 13)
	content.add_child(warn)
	bind(func():
		var em: float = s.emergency_last.get(city, 0.0)
		warn.text = "Achats d'urgence hier à %s : %s (+40 %%). Agrandissez l'entrepôt, augmentez le stock visé ou changez de fournisseur." \
			% [D.CITIES[city].name, money(em)] if em > 1.0 else ""
		warn.visible = em > 1.0)
	var p := K.panel()
	content.add_child(p)
	var b := K.body(p)
	var w := [100, 90, 110, 110, 130]
	var hdr := K.hbox(0)
	for i in range(5):
		hdr.add_child(K.cell(["Ingrédient", "Stock", "Prix d'achat", "Besoin/jour", "Périme sous 3 j"][i], w[i], K.MUTED, 12))
	b.add_child(hdr)
	b.add_child(HSeparator.new())
	for ing in D.INGREDIENT_ORDER:
		var row := K.hbox(0)
		row.add_child(K.cell(D.INGREDIENTS[ing].name, w[0]))
		var st := K.cell("", w[1])
		row.add_child(st)
		var pr := K.cell("", w[2])
		row.add_child(pr)
		var need := K.cell("", w[3], K.MUTED)
		row.add_child(need)
		var exp := K.cell("", w[4], K.MUTED)
		row.add_child(exp)
		for kg in [50, 200, 1000]:
			row.add_child(K.button("+%d kg" % kg, act(func(): Supply.buy(s, city, ing, kg, true))))
		b.add_child(row)
		bind(func():
			var base: float = D.INGREDIENTS[ing].base
			var price: float = Supply.unit_price(s, ing, city)
			st.text = "%d kg" % int(Supply.stock(s, city, ing))
			pr.text = "%.2f €/kg" % price
			pr.add_theme_color_override("font_color", K.GOOD if s.market[ing] < base * 0.95 else (K.BAD if s.market[ing] > base * 1.1 else K.TEXT))
			var total := 0.0
			for sh in s.own_shops():
				if s.city_of(sh) != city:
					continue
				for pid in sh.catalog:
					total += sh.plan.get(pid, 0) * D.PRODUCTS[pid].recipe.get(ing, 0.0)
			need.text = "%.0f kg" % total
			var e: float = Supply.expiring(s, city, ing, 3)
			exp.text = "%d kg" % int(e) if e > 0.5 else "—"
			exp.add_theme_color_override("font_color", K.BAD if e > 0.5 else K.MUTED))
	b.add_child(K.note("Durées de conservation : " + ", ".join(D.INGREDIENT_ORDER.map(func(i): return "%s %d j" % [D.INGREDIENTS[i].name.to_lower(), D.INGREDIENTS[i].shelf])) + ". Achetez en gros quand les cours sont bas (vert)… sans laisser périmer.", K.MUTED, 12))

	var opts := K.panel("Réapprovisionnement automatique")
	content.add_child(opts)
	var ob := K.body(opts)
	var auto := CheckButton.new()
	auto.text = "Commander chaque matin auprès des fournisseurs (+5 % de frais de commande)"
	auto.set_pressed_no_signal(s.auto_buy)
	auto.toggled.connect(func(on): s.auto_buy = on)
	ob.add_child(auto)
	var row2 := K.hbox(10)
	row2.add_child(K.label("Stock visé", K.MUTED, 13))
	var cover := HSlider.new()
	cover.min_value = 1
	cover.max_value = 7
	cover.step = 1
	cover.custom_minimum_size.x = 200
	cover.set_value_no_signal(s.cover_days)
	var cv := K.label("", K.TEXT, 13)
	cover.value_changed.connect(func(v):
		s.cover_days = int(v)
		cv.text = "%d jour(s) de besoins" % int(v))
	cv.text = "%d jour(s) de besoins" % s.cover_days
	row2.add_child(cover)
	row2.add_child(cv)
	ob.add_child(row2)
	ob.add_child(K.note("Un stock plus élevé protège des livraisons manquées mais augmente le risque de pertes sur les produits frais.", K.MUTED, 12))
