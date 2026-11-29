extends "res://scripts/ui/page.gd"
## Rivaux : profils des enseignes, rivalité, intentions (avec étude), finances, ripostes, rachats.

const AI := preload("res://scripts/ai.gd")


func structure_key() -> String:
	var s = sim()
	return "%s|%s" % [",".join(s.rivals().map(func(f): return str(f.id))), s.study_active()]


func build() -> void:
	var s = sim()
	var study: bool = s.study_active()

	var top := K.panel("Renseignement")
	content.add_child(top)
	var tb := K.body(top)
	var row := K.hbox(10)
	tb.add_child(row)
	var st := K.note("", K.MUTED, 13)
	row.add_child(st)
	var sb := K.button("", act(func(): s.commission_study()))
	row.add_child(sb)
	tb.add_child(K.note("L'étude de marché révèle pendant %d jours la trésorerie, la rentabilité, les parts de marché et surtout les intentions des rivaux, une semaine avant qu'ils passent à l'acte." % D.STUDY_DAYS, K.MUTED, 12))
	bind(func():
		st.text = ("Étude active jusqu'au jour %d." % s.study_until) if study else "Aucune étude en cours : les rivaux avancent masqués."
		sb.text = "Commander une étude · %s" % money(s.study_cost())
		sb.disabled = s.cash() < s.study_cost())

	# Rivaux triés par rivalité puis par taille.
	var list: Array = s.rivals()
	list.sort_custom(func(a, b): return a.rivalry * 1000 + s.shops_of(a.id).size() > b.rivalry * 1000 + s.shops_of(b.id).size())
	for f in list:
		content.add_child(_rival_card(f, study))


func _rival_card(f: Dictionary, study: bool) -> Control:
	var s = sim()
	var pers: Dictionary = D.PERSONALITIES[f.personality]
	var p := K.panel()
	var b := K.body(p)
	var title := K.hbox(8)
	title.add_child(K.dot(Color(f.color)))
	title.add_child(K.label(f.name, K.TEXT, 16))
	title.add_child(K.label("dirigée par %s · %s · %s" % [f.leader, pers.label.to_lower(), D.COUNTRIES[f.country].name], K.MUTED, 12))
	title.add_child(K.spacer())
	var riv_l := K.label("", K.MUTED, 12)
	title.add_child(riv_l)
	var riv := K.progress(8)
	riv.custom_minimum_size.x = 120
	riv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.add_child(riv)
	b.add_child(title)
	var facts := K.note("", K.MUTED, 13)
	b.add_child(facts)
	var intent := K.note("", K.BAD, 13)
	b.add_child(intent)
	var actions := K.hbox(8)
	b.add_child(actions)
	var truce := K.button("Trêve · 3 000 €", act(func(): s.propose_truce(f.id)), "Rivalité −40, plus d'attaque pendant un mois")
	actions.add_child(truce)
	actions.add_child(K.button("Campagne comparative · 2 500 €", act(func(): s.comparative_campaign(f.id)),
		"Sa réputation −6, la vôtre −1, rivalité +15"))
	var complaint := K.button("Plainte · 1 000 €", act(func(): s.file_complaint(f.id)),
		"Plainte pour prix prédateurs : possible pendant une guerre des prix, avec une étude de marché en cours")
	actions.add_child(complaint)
	var actions2 := K.hbox(8)
	b.add_child(actions2)
	actions2.add_child(K.spacer())
	var buy := K.button("", act(func(): s.buy_firm(f.id)))
	actions2.add_child(buy)
	bind(func():
		riv.value = f.rivalry
		riv.add_theme_stylebox_override("fill", _fill(K.BAD if f.rivalry >= 45 else (K.ACCENT if f.rivalry >= 20 else K.GOOD)))
		riv_l.text = "Rivalité %d" % int(f.rivalry)
		var shops: Array = s.shops_of(f.id)
		var cities := {}
		for sh in shops:
			cities[D.CITIES[s.city_of(sh)].name] = true
		var shared: Array = AI.shared_districts(s, f)
		var t := "%d boutique(s) à %s · qualité %s · réputation %d · %d quartier(s) en commun avec vous" % [shops.size(),
			", ".join(cities.keys()), K.stars(D.PERSONALITIES[f.personality].quality * D.POSITIONS[pers.position].quality),
			int(f.reputation), shared.size()]
		if study:
			t += "\nTrésorerie %s · résultat moyen %s/jour · %s" % [money(f.cash), money(Sim._avg(f.profit_hist)),
				"EN DIFFICULTÉ" if s.distressed(f.id) else "situation saine"]
		if shops.any(func(sh): return sh.get("price_cut_until", 0) >= s.day):
			t += "\nGuerre des prix en cours !"
		facts.text = t
		if study and not f.intent.is_empty():
			intent.text = "Intention détectée : %s %s (vers le jour %d)." % [f.leader, f.intent.text, f.intent.day]
		elif study:
			intent.text = "Aucune intention hostile détectée." if f.rivalry < 45 else "Hostile, mais aucun plan arrêté pour l'instant."
		else:
			intent.text = ""
		intent.add_theme_color_override("font_color", K.BAD if study and not f.intent.is_empty() else K.MUTED)
		truce.disabled = f.rivalry < 20 or s.cash() < 3000
		complaint.disabled = not shops.any(func(sh): return sh.get("price_cut_until", 0) >= s.day)
		var price: float = s.firm_price(f.id)
		buy.text = "Racheter l'enseigne · %s" % money(price)
		buy.disabled = s.cash() < price)
	return p


func _fill(c: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(4)
	return sb
