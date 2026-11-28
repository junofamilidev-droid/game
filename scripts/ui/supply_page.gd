extends "res://scripts/ui/page.gd"
## Approvisionnement : entrepôt central, marché des ingrédients, gamme premium.


func build() -> void:
	var s = sim()
	var p := K.panel("Entrepôt central (toutes boutiques)")
	content.add_child(p)
	var b := K.body(p)
	b.add_child(K.note("Les prix fluctuent chaque jour. Achetez en gros quand le marché est bas (vert).", K.MUTED, 13))
	var w := [100, 90, 110, 130]
	var head := K.hbox(0)
	for i in range(4):
		head.add_child(K.cell(["Ingrédient", "Stock", "Marché", "Besoin quotidien"][i], w[i], K.MUTED, 12))
	b.add_child(head)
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
		for kg in [50, 200, 1000]:
			row.add_child(K.button("+%d kg" % kg, act(func(): s.buy_ingredient(ing, kg))))
		b.add_child(row)
		bind(func():
			var base: float = D.INGREDIENTS[ing].base
			var price: float = s.market[ing]
			st.text = "%d kg" % int(s.stock[ing])
			pr.text = "%.2f €/kg" % price
			pr.add_theme_color_override("font_color", K.GOOD if price < base * 0.95 else (K.BAD if price > base * 1.1 else K.TEXT))
			var total := 0.0
			for sh in s.player_shops():
				for pid in D.PRODUCT_ORDER:
					if s.unlocked[pid]:
						total += sh.plan[pid] * D.PRODUCTS[pid].recipe.get(ing, 0.0)
			need.text = "%.0f kg/j" % total)

	var opts := K.panel("Options")
	content.add_child(opts)
	var ob := K.body(opts)
	var auto := CheckButton.new()
	auto.text = "Achat automatique : complète le stock chaque matin (+%d %%)" % int((D.AUTO_BUY_PREMIUM - 1.0) * 100)
	auto.set_pressed_no_signal(s.auto_buy)
	auto.toggled.connect(func(on): s.auto_buy = on)
	ob.add_child(auto)
	var prem := CheckButton.new()
	prem.text = "Ingrédients premium : +%d %% de coût, +%.1f de qualité (attire plus de clients)" \
		% [int((D.PREMIUM_COST - 1.0) * 100), D.PREMIUM_QUALITY]
	prem.set_pressed_no_signal(s.premium)
	prem.toggled.connect(func(on): s.premium = on; main.refresh())
	ob.add_child(prem)
	bind(func():
		auto.set_pressed_no_signal(s.auto_buy)
		prem.set_pressed_no_signal(s.premium))
