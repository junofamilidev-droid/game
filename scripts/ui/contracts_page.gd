extends "res://scripts/ui/page.gd"
## Contrats professionnels : offres à accepter, contrats en cours.

const Contracts := preload("res://scripts/contracts.gd")
const Market := preload("res://scripts/market.gd")
const C := preload("res://scripts/content.gd")


func structure_key() -> String:
	var s = sim()
	var ids: Array = s.contracts.map(func(c): return "c%d" % c.id) + s.contract_offers.map(func(o): return "o%d" % o.id)
	return ",".join(ids) + "|%d" % s.player_shops().size()


func build() -> void:
	var s = sim()

	# --- En cours ---
	var p := K.panel("Contrats en cours (%d/%d)" % [s.contracts.size(), Contracts.max_contracts(s)])
	content.add_child(p)
	var b := K.body(p)
	if s.contracts.is_empty():
		b.add_child(K.note("Aucun contrat en cours. Les clients professionnels assurent un volume régulier, livré en priorité chaque matin.", K.MUTED, 13))
	for c in s.contracts:
		var shop: Dictionary = s.shop_by_id(c.shop)
		var row := K.hbox(10)
		var col := K.vbox(2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(K.label("%s · %s" % [c.client, sim().districts[c.district].name], K.TEXT, 15))
		col.add_child(K.label("%d %s/jour à %.2f € · pénalité %.2f €/unité manquante · livré par %s" \
			% [c.qty, D.PRODUCTS[c.pid].name.to_lower(), c.price, c.penalty,
			"la boutique " + sim().shop_label(shop) if not shop.is_empty() else "?"], K.MUTED, 12))
		var prog := K.progress(6)
		col.add_child(prog)
		var stat := K.label("", K.MUTED, 12)
		col.add_child(stat)
		row.add_child(col)
		var brk := K.button("Rompre · %s" % money(c.qty * c.price * 5.0), act(func(): s.cancel_contract(c.id)),
			"Indemnité de 5 jours de livraison et −3 réputation")
		brk.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(brk)
		b.add_child(row)
		b.add_child(HSeparator.new())
		bind(func():
			prog.max_value = c.days
			prog.value = c.days - c.days_left
			var ratio: float = float(c.delivered) / maxf(1.0, c.required)
			stat.text = "%d jours restants · livré %d %% (%d/%d)" % [c.days_left, int(ratio * 100) if c.required > 0 else 100,
				c.delivered, c.required]
			stat.add_theme_color_override("font_color", K.BAD if c.required > 0 and ratio < 0.9 else K.MUTED))

	# --- Offres ---
	var o := K.panel("Offres de la semaine")
	content.add_child(o)
	var ob := K.body(o)
	ob.add_child(K.note("Nouvelles offres chaque lundi dans les villes où vous avez des boutiques en propre. Une offre expire au bout de 10 jours. Livrer hors du quartier du client coûte 10 % du prix.", K.MUTED, 12))
	if s.contract_offers.is_empty():
		ob.add_child(K.label("Aucune offre pour le moment.", K.MUTED, 13))
	for offer in s.contract_offers:
		var row := K.hbox(10)
		var col := K.vbox(2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(K.label("%s · %s" % [offer.client, sim().districts[offer.district].name], K.ACCENT, 15))
		col.add_child(K.label("%d %s/jour pendant %d jours · %.2f €/unité (réf. %.2f €) · pénalité %.2f €" \
			% [offer.qty, D.PRODUCTS[offer.pid].name.to_lower(), offer.days, offer.price,
			Market.ref_price(s, offer.pid, offer.district), offer.penalty], K.TEXT, 13))
		var info := K.note("")
		col.add_child(info)
		row.add_child(col)
		var accept := K.button("Accepter", act(func(): s.accept_contract(offer.id)))
		accept.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(accept)
		var refuse := K.button("Refuser", act(func(): s.decline_contract(offer.id)))
		refuse.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(refuse)
		ob.add_child(row)
		ob.add_child(HSeparator.new())
		bind(func():
			var shop: Dictionary = Contracts.best_shop(s, offer)
			var need: float = offer.qty * D.PRODUCTS[offer.pid].labor
			var spare: float = Contracts.spare_capacity(s, shop)
			var price: float = Contracts.delivery_price(s, offer, shop)
			if shop.is_empty():
				info.text = "Aucune boutique en propre dans cette ville pour livrer ce client."
				accept.disabled = true
				return
			info.text = "Livré par la boutique %s à %.2f € · chiffre d'affaires total %s · travail requis %d pts/j (disponible : %d) · expire dans %d j" \
				% [s.shop_label(shop), price, money(offer.qty * offer.days * price), need, maxf(spare, 0.0),
				offer.expires - s.day]
			info.add_theme_color_override("font_color", K.BAD if spare < need else K.MUTED)
			accept.disabled = s.contracts.size() >= Contracts.max_contracts(s))
