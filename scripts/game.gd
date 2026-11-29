extends Control
## Écran de partie : barre du haut, bandeau d'objectif, onglets, journal, temps,
## décisions, notifications, menu pause, sauvegardes et bilan de fin.

const Sim := preload("res://scripts/simulation.gd")
const D := preload("res://scripts/data.gd")
const C := preload("res://scripts/content.gd")
const K := preload("res://scripts/ui/kit.gd")
const Profile := preload("res://scripts/profile.gd")
const OptionsPanel := preload("res://scripts/ui/options_panel.gd")

const Alerts := preload("res://scripts/alerts.gd")
const Board := preload("res://scripts/ui/board.gd")
const ShopCard := preload("res://scripts/ui/shop_card.gd")
const Market := preload("res://scripts/market.gd")
const Expansion := preload("res://scripts/expansion.gd")
# Fenêtres ouvertes depuis la barre des leviers (clé, libellé, titre, script).
const PAGES := {
	"dashboard": ["Bilan", "Bilan de l'entreprise", preload("res://scripts/ui/dashboard_page.gd")],
	"company": ["Recettes & marque", "Recettes, marque et finances", preload("res://scripts/ui/company_page.gd")],
	"staff": ["Équipes", "Équipes", preload("res://scripts/ui/staff_page.gd")],
	"market": ["Marché", "Marché et emplacements", preload("res://scripts/ui/market_page.gd")],
	"rivals": ["Rivaux", "Rivaux", preload("res://scripts/ui/rivals_page.gd")],
	"contracts": ["Contrats", "Contrats professionnels", preload("res://scripts/ui/contracts_page.gd")],
	"supply": ["Achats", "Fournisseurs et entrepôts", preload("res://scripts/ui/supply_page.gd")],
	"expansion": ["Expansion", "Expansion", preload("res://scripts/ui/expansion_page.gd")],
	"shops": ["Boutiques", "Gestion détaillée des boutiques", preload("res://scripts/ui/shops_page.gd")],
}
const LEVERS := ["dashboard", "company", "staff", "market", "rivals", "contracts", "supply", "expansion"]
const SPEEDS := [0.0, 1.0, 2.0, 4.0, 8.0]
const SECONDS_PER_DAY := 2.0

var app
var sim
var speed_index := 0
var clock := 0.0
var board
var levers := {}
var window_content = null
var journal: RichTextLabel
var speed_buttons: Array = []
var top := {}
var toasts: VBoxContainer
var modal: Control = null
var todo_box: VBoxContainer
var todo_title: Label
var todo_key := ""
var journal_entries: Array = []
var journal_all := false
var finished := false


func setup(app_node, simulation, fresh: bool) -> void:
	app = app_node
	sim = simulation
	_build()
	sim.message.connect(log_line)
	sim.notified.connect(toast)
	if fresh:
		log_line("Bienvenue chez %s ! Votre échoppe du Faubourg de Valmont ouvre ses portes." % sim.company_name, "info")
		log_line("Suivez les objectifs du bandeau : ils vous guident pas à pas. Le jeu démarre en pause.", "info")
	else:
		log_line("Partie reprise au jour %d." % sim.day, "info")
	_set_speed(0)
	refresh()
	if fresh:
		_show_intro()
	elif not sim.pending_decision.is_empty():
		_show_decision()


# ============================================================================
# Temps
# ============================================================================
func _process(delta: float) -> void:
	if sim == null or finished or modal != null or SPEEDS[speed_index] == 0.0:
		return
	clock += delta * SPEEDS[speed_index]
	if clock >= SECONDS_PER_DAY:
		clock = 0.0
		next_day()


func next_day() -> void:
	if sim.game_over or finished or modal != null:
		return
	var before: Dictionary = sim.victories.duplicate()
	sim.advance_day()
	_check_achievements()
	if (sim.day - 1) % 7 == 0:
		Profile.save_game("auto", sim)
	refresh()
	if sim.game_over:
		_set_speed(0)
		K.sfx("alert")
		_show_summary(false)
		return
	for k in sim.victories:
		if sim.victories[k] and not before[k]:
			_set_speed(0)
			K.sfx("success")
			_show_victory(k)
			return
	if not sim.pending_decision.is_empty():
		K.sfx("event")
		_show_decision()


func _set_speed(i: int) -> void:
	speed_index = i
	for j in range(speed_buttons.size()):
		speed_buttons[j].set_pressed_no_signal(j == i)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_ESCAPE:
		if modal == null:
			_show_pause()
		elif modal.get_meta("closable", false):
			_close_modal()
		get_viewport().set_input_as_handled()
		return
	if modal != null:
		return
	match event.keycode:
		KEY_SPACE:
			_set_speed(1 if speed_index == 0 else 0)
		KEY_1, KEY_2, KEY_3, KEY_4:
			_set_speed(event.keycode - KEY_0)
		KEY_N:
			if speed_index == 0:
				next_day()


# ============================================================================
# Rafraîchissement
# ============================================================================
func refresh() -> void:
	var s = sim
	top.company.text = s.company_name
	top.day.text = "Jour %d · %s · %s" % [s.day, s.weekday_name(), s.season_name()]
	top.cash.text = Sim.format_money(s.cash())
	top.cash.add_theme_color_override("font_color", K.BAD if s.cash() < 0 else K.TEXT)
	top.value.text = Sim.format_money(s.company_value())
	top.share.text = "%d %% · %d %%" % [int(round(s.city_share * 100)), int(round(s.country_share * 100))]
	top.tier.text = s.tier_name().to_upper()
	top.rep.text = "%d" % int(s.firms[0].reputation)
	var evs: Array = s.active_event_labels()
	top.events.text = "  ·  ".join(evs) if evs.size() > 0 else "Aucun événement en cours"
	var m: Dictionary = s.current_mission()
	if m.is_empty():
		top.mission.text = "Campagne terminée ! Visez maintenant les victoires : Fortune, Domination ou Monopole."
		top.hint.visible = false
	else:
		top.mission.text = "Objectif %d/%d · %s — %s  (récompense %s)" % [s.mission_index + 1, C.MISSIONS.size(),
			m.title, m.desc, Sim.format_money(m.reward)]
		top.hint.visible = true
		top.hint.tooltip_text = "Conseil : " + m.hint
	top.go.visible = not m.is_empty() and m.has("tab")
	for key in levers:
		levers[key].visible = not s.ui_unlocked.has(key) or s.ui_unlocked[key]
	_refresh_todo()
	board.refresh()
	if window_content != null and is_instance_valid(window_content) and window_content.has_method("refresh"):
		window_content.refresh()


func goto(tab_key: String, shop_id: int = -1, city: String = "") -> void:
	## Ouvre l'endroit où agir : la fiche d'une boutique ou la fenêtre d'un levier.
	if tab_key == "shops":
		open_shop(shop_id if shop_id >= 0 else sim.own_shops()[0].id)
	elif tab_key == "help":
		_open_window("Aide", _help_page(), 820)
	else:
		open_page(tab_key, shop_id, city)


func open_page(key: String, shop_id: int = -1, city: String = "") -> void:
	if not PAGES.has(key):
		return
	if sim.ui_unlocked.has(key):
		sim.ui_unlocked[key] = true
	var page = PAGES[key][2].new()
	page.setup(self)
	if shop_id >= 0 and "selected_id" in page:
		page.selected_id = shop_id
	if city != "" and "city" in page:
		page.city = city
	page.custom_minimum_size.x = 900
	_open_window(PAGES[key][1], page, 920)
	refresh()


func open_shop(id: int) -> void:
	var card = ShopCard.new()
	card.setup(self, id)
	_open_window(sim.shop_label(sim.shop_by_id(id)), card, 800)
	refresh()


func open_site(dist: String, i: int) -> void:
	## Fiche d'un emplacement libre : potentiel estimé, coût, ouverture ou franchise.
	var d: Dictionary = sim.districts[dist]
	var site: Dictionary = d.sites[i]
	var box := K.vbox(10)
	box.custom_minimum_size.x = 520
	box.add_child(K.note("%s, quartier %s (%s). Passage ×%.2f, loyer ×%.2f." % [site.name, d.name,
		D.ARCHETYPES[d.archetype].name.to_lower(), site.traffic, site.rent * d.rent], K.TEXT, 14))
	var mix: Dictionary = D.ARCHETYPES[d.archetype].mix
	box.add_child(K.note("Clientèle : " + ", ".join(D.SEGMENT_ORDER.map(func(g): return "%s %d %%" % [D.SEGMENTS[g].name.to_lower(), int(mix[g] * 100)])), K.MUTED, 13))
	var prices := {}
	for pid in D.PRODUCT_ORDER:
		prices[pid] = Market.ref_price(sim, pid, dist) * D.POSITIONS[sim.brand_position].price_anchor
	var cat: Array = sim.brand_catalog.filter(func(p): return sim.unlocked[p]).slice(0, D.SHOP_LEVELS[0].slots)
	var pot: float = Market.potential(sim, dist, i, sim.brand_position, cat, prices).revenue
	box.add_child(K.label("Chiffre d'affaires estimé : %s/jour" % Sim.format_money(pot), K.ACCENT, 16))
	var others: Array = sim.shops_in(dist).filter(func(x): return x.firm != 0)
	box.add_child(K.note(("Concurrents dans le quartier : " + ", ".join(others.map(func(x): return sim.firms[x.firm].name))) if others.size() > 0 else "Aucun concurrent dans ce quartier.", K.MUTED, 13))
	var why: String = Expansion.can_enter(sim, dist)
	var cost: float = Expansion.open_cost(sim, dist, i)
	var row := K.hbox(8)
	box.add_child(row)
	var open := K.button("Ouvrir une boutique · %s" % Sim.format_money(cost), func():
		var sh: Dictionary = sim.open_shop(dist, i)
		if not sh.is_empty():
			open_shop(sh.id)
		else:
			refresh())
	open.disabled = why != "" or sim.cash() < cost
	row.add_child(open)
	if sim.has_unlock("franchise"):
		var fr := K.button("Confier à un franchisé", func():
			sim.open_franchise(dist, i)
			close_window()
			refresh(), "Il vous verse %s puis %d %% de son chiffre d'affaires" % [Sim.format_money(D.FRANCHISE_FEE), int(D.FRANCHISE_ROYALTY * 100)])
		fr.disabled = why != ""
		row.add_child(fr)
	if why != "":
		box.add_child(K.note(why + ".", K.BAD, 13))
	box.add_child(K.note("La boutique reprendra le modèle de votre enseigne (%s) ; vous pourrez ensuite l'adapter au quartier." % D.POSITIONS[sim.brand_position].name.to_lower(), K.MUTED, 12))
	_open_window("Emplacement libre", box, 560)


func open_rival_shop(id: int) -> void:
	var sh: Dictionary = sim.shop_by_id(id)
	var f: Dictionary = sim.firms[sh.firm]
	var box := K.vbox(10)
	box.custom_minimum_size.x = 520
	box.add_child(K.note("%s, dirigée par %s (%s)." % [f.name, f.leader, D.PERSONALITIES[f.personality].label.to_lower()], K.TEXT, 14))
	box.add_child(K.note("%s · %s · %d produits en vitrine." % [D.POSITIONS[sh.position].name, D.SHOP_LEVELS[sh.level].name, sh.catalog.size()], K.MUTED, 13))
	box.add_child(K.note("Rivalité envers vous : %d/100%s" % [int(f.rivalry), " — hostile !" if f.rivalry >= 45 else ""], K.BAD if f.rivalry >= 45 else K.MUTED, 13))
	var price: float = sim.shop_price(sh)
	var why: String = Expansion.can_enter(sim, sh.district)
	if why == "":
		why = sim.antitrust_block(sh.district)
	var row := K.hbox(8)
	box.add_child(row)
	var buy := K.button("Racheter cette boutique · %s" % Sim.format_money(price), func():
		if sim.buy_shop(sh):
			open_shop(sh.id)
		else:
			refresh())
	buy.disabled = why != "" or sim.cash() < price
	row.add_child(buy)
	row.add_child(K.button("Voir le rival ›", func(): open_page("rivals")))
	if why != "":
		box.add_child(K.note(why + ".", K.BAD, 13))
	_open_window(f.name, box, 560)


func _open_window(title: String, content: Control, width: int) -> void:
	_close_modal()
	modal = K.overlay()
	modal.set_meta("closable", true)
	var p := K.panel()
	p.custom_minimum_size.x = width
	var b := K.body(p)
	var head := K.hbox(8)
	head.add_child(K.title(title, 20))
	head.add_child(K.spacer())
	head.add_child(K.button("✕", close_window, "Fermer (Échap)"))
	b.add_child(head)
	# Les pages défilent d'elles-mêmes ; les fiches courtes prennent juste la place nécessaire.
	if content is ScrollContainer:
		content.custom_minimum_size.y = mini(600, int(get_viewport_rect().size.y) - 150)
	b.add_child(content)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal.get_meta("center").add_child(p)
	add_child(modal)
	window_content = content


func close_window() -> void:
	window_content = null
	_close_modal()
	refresh()


func _refresh_todo() -> void:
	var list: Array = Alerts.collect(sim)
	var key := ""
	for a in list:
		key += a.title + a.detail + "|"
	if key == todo_key:
		return
	todo_key = key
	for c in todo_box.get_children():
		c.queue_free()
	var urgent: int = list.filter(func(a): return a.sev <= 1).size()
	todo_title.text = "À FAIRE" + (" · %d urgent(s)" % urgent if urgent > 0 else "")
	if list.is_empty():
		todo_box.add_child(K.note("Rien d'urgent : tout tourne. Profitez-en pour préparer la suite (objectif du bandeau).", K.GOOD, 13))
		return
	var colors := [K.BAD, K.BAD.lerp(K.ACCENT, 0.5), K.ACCENT, K.MUTED]
	for a in list.slice(0, 12):
		var row := K.hbox(6)
		var icon := K.label(Alerts.SEV_ICONS[a.sev], colors[a.sev], 13)
		icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(icon)
		var col := K.vbox(0)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(K.note(a.title, K.TEXT if a.sev <= 2 else K.MUTED, 13))
		col.add_child(K.note(a.detail, K.MUTED, 11))
		row.add_child(col)
		var go := K.button("›", func(): goto(a.tab, a.shop, a.city), "Y aller")
		go.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(go)
		todo_box.add_child(row)
	if list.size() > 12:
		todo_box.add_child(K.label("… et %d autre(s)" % (list.size() - 12), K.MUTED, 12))


func select_shop(id: int) -> void:
	open_shop(id)


func show_staff(id: int) -> void:
	open_page("staff", id)


func show_city(city: String) -> void:
	open_page("market", -1, city)


func log_line(text: String, kind: String = "info") -> void:
	journal_entries.append([sim.day, text, kind])
	if journal_entries.size() > 400:
		journal_entries.pop_front()
	if journal_all or kind != "info":
		_append_journal(journal_entries[-1])


func _append_journal(e: Array) -> void:
	var col := K.MUTED
	match e[2]:
		"good": col = K.GOOD
		"bad": col = K.BAD
		"event": col = K.ACCENT
	journal.append_text("[color=#%s]J%d[/color]  [color=#%s]%s[/color]\n" % [K.MUTED.to_html(false), e[0], col.to_html(false), e[1]])


func _rebuild_journal() -> void:
	journal.clear()
	for e in journal_entries:
		if journal_all or e[2] != "info":
			_append_journal(e)


func toast(title: String, text: String, kind: String = "info") -> void:
	var p := K.panel()
	p.custom_minimum_size.x = 280
	var b := K.body(p)
	var col: Color = {"good": K.GOOD, "bad": K.BAD, "event": K.ACCENT}.get(kind, K.TEXT)
	b.add_child(K.label(title, col, 14))
	if text != "":
		b.add_child(K.note(text, K.MUTED, 12))
	toasts.add_child(p)
	while toasts.get_child_count() > 3:
		var old := toasts.get_child(0)
		toasts.remove_child(old)
		old.queue_free()
	K.sfx({"good": "success", "bad": "alert", "event": "event"}.get(kind, "coin"))
	var tw := p.create_tween()
	tw.tween_interval(3.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)


func _check_achievements() -> void:
	for a in C.ACHIEVEMENTS:
		if not Profile.has_achievement(a.id) and sim.check(a.cond):
			Profile.unlock_achievement(a.id)
			toast("Succès débloqué : %s" % a.name, a.desc, "good")
			log_line("Succès débloqué : %s." % a.name, "good")


# ============================================================================
# Fenêtres modales
# ============================================================================
func _open_modal(content: Control, closable: bool) -> void:
	_close_modal()
	modal = K.overlay()
	modal.set_meta("closable", closable)
	modal.get_meta("center").add_child(content)
	add_child(modal)


func _close_modal() -> void:
	window_content = null
	if modal:
		modal.queue_free()
		modal = null


func _dialog_panel(title: String, width: int = 560) -> PanelContainer:
	var p := K.panel()
	p.custom_minimum_size.x = width
	K.body(p).add_theme_constant_override("separation", 12)
	K.body(p).add_child(K.title(title, 22))
	return p


func _show_intro() -> void:
	var p := _dialog_panel("Bienvenue chez %s" % sim.company_name)
	var b := K.body(p)
	b.add_child(K.note("Vous êtes un artisan indépendant : une échoppe dans le Faubourg de Valmont, un boulanger, une vendeuse. Face à vous, La Mie Dorée, Pains & Cie et Maison Verrier — et au-delà, six autres villes dans quatre pays.", K.TEXT, 15))
	b.add_child(K.note("• Le pilote automatique gère le quotidien de chaque boutique (production, équipe, prix) : vous pouvez lancer le temps tout de suite.\n• Le bandeau orange vous donne un objectif ; « Y aller » vous emmène au bon endroit.\n• La colonne « À faire » signale ce qui mérite votre attention, du plus urgent au moins urgent.\n• De nouveaux onglets apparaîtront au fil de la partie, quand vous en aurez besoin.", K.MUTED, 14))
	b.add_child(K.note("Difficulté : %s. Objectif ultime : devenir un Empire mondial de la boulangerie." % sim.diff.name, K.MUTED, 14))
	var row := K.hbox()
	row.add_child(K.spacer())
	row.add_child(K.button("C'est parti !", func(): _close_modal()))
	b.add_child(row)
	_open_modal(p, true)


func _show_decision() -> void:
	var dec: Dictionary = sim.pending_decision
	_set_speed(0)
	var p := _dialog_panel(dec.title, 600)
	var b := K.body(p)
	b.add_child(K.note(dec.text, K.TEXT, 15))
	for i in range(dec.options.size()):
		var o: Dictionary = dec.options[i]
		var row := K.hbox(12)
		var btn := K.button(o.label, func():
			_close_modal()
			sim.resolve_decision(i)
			refresh())
		btn.custom_minimum_size.x = 190
		row.add_child(btn)
		row.add_child(K.note(o.desc, K.MUTED, 13))
		b.add_child(row)
	_open_modal(p, false)


func _show_pause() -> void:
	_set_speed(0)
	var p := _dialog_panel("Pause", 420)
	var b := K.body(p)
	b.add_child(K.button("Reprendre", func(): _close_modal()))
	b.add_child(K.button("Sauvegarder…", _show_save_slots))
	b.add_child(K.button("Options…", _show_options))
	b.add_child(K.button("Prendre sa retraite (terminer et enregistrer le score)", func(): _show_summary(true)))
	b.add_child(K.button("Retour au menu principal", func():
		Profile.save_game("auto", sim)
		app.show_menu()))
	b.add_child(K.note("La partie est sauvegardée automatiquement chaque semaine et en quittant.", K.MUTED, 12))
	_open_modal(p, true)


func _show_save_slots() -> void:
	var p := _dialog_panel("Sauvegarder", 520)
	var b := K.body(p)
	for slot in ["slot1", "slot2", "slot3"]:
		var meta: Dictionary = Profile.slot_meta(slot)
		var row := K.hbox(10)
		var desc := "Emplacement libre" if meta.is_empty() else "%s · jour %d · %s · %s" \
			% [meta.company, meta.day, Sim.format_money(meta.value), meta.date]
		row.add_child(K.note("Emplacement %s — %s" % [slot.right(1), desc], K.TEXT, 13))
		row.add_child(K.button("Sauvegarder ici", func():
			if Profile.save_game(slot, sim):
				toast("Partie sauvegardée", "Emplacement %s" % slot.right(1), "info")
			_show_pause()))
		b.add_child(row)
	b.add_child(K.button("Retour", _show_pause))
	_open_modal(p, true)


func _show_options() -> void:
	var p := _dialog_panel("Options", 460)
	var opts = OptionsPanel.new()
	opts.app = app
	K.body(p).add_child(opts)
	K.body(p).add_child(K.button("Retour", _show_pause))
	_open_modal(p, true)


func _show_victory(kind: String) -> void:
	var names := {"fortune": "Fortune", "domination": "Domination", "monopole": "Monopole", "empire": "Empire"}
	var p := _dialog_panel("Victoire : %s !" % names[kind])
	var b := K.body(p)
	b.add_child(K.note("Objectif « %s » atteint au jour %d. Vous pouvez continuer pour viser les autres victoires et améliorer votre score, ou prendre votre retraite maintenant." \
		% [names[kind], sim.day - 1], K.TEXT, 15))
	b.add_child(K.label("Score actuel : %d" % sim.score(), K.ACCENT, 18))
	var row := K.hbox()
	row.add_child(K.spacer())
	row.add_child(K.button("Terminer et enregistrer", func(): _show_summary(true)))
	row.add_child(K.button("Continuer à jouer", func(): _close_modal()))
	b.add_child(row)
	_open_modal(p, false)


func _show_summary(retired: bool) -> void:
	## Bilan de fin de partie : statistiques, score, classement.
	finished = true
	_set_speed(0)
	var score: int = sim.score()
	var wins: Array = sim.victories.keys().filter(func(k): return sim.victories[k])
	var rank := Profile.add_score(sim.difficulty, {"name": sim.company_name, "score": score, "day": sim.day - 1,
		"victories": ", ".join(wins.map(func(k): return k.capitalize())), "date": Time.get_date_string_from_system()})
	DirAccess.remove_absolute(Profile.slot_path("auto"))
	var title := "Une belle carrière" if retired else "Faillite"
	if wins.size() > 0:
		title = "Un empire de la boulangerie"
	var p := _dialog_panel(title, 620)
	var b := K.body(p)
	b.add_child(K.note("%s · difficulté %s · %d jours" % [sim.company_name, sim.diff.name, sim.day - 1], K.MUTED, 14))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 30)
	b.add_child(grid)
	var st: Dictionary = sim.stats
	var lines := [
		["Statut atteint", sim.tier_name()],
		["Valeur de l'entreprise", Sim.format_money(sim.company_value())],
		["Valeur maximale atteinte", Sim.format_money(st.get("max_value", 0.0))],
		["Part de marché maximale", "%d %%" % int(st.get("max_share", 0.0) * 100)],
		["Points de vente (max.)", str(st.get("max_shops", 1))],
		["Chiffre d'affaires cumulé", Sim.format_money(st.get("total_revenue", 0.0))],
		["Contrats honorés", str(st.get("contracts", 0))],
		["Rachats", str(st.get("acquisitions", 0))],
		["Concurrents disparus", str(st.get("rivals_bankrupt", 0))],
		["Objectifs de campagne", "%d / %d" % [sim.mission_index, C.MISSIONS.size()]],
		["Victoires", ", ".join(wins.map(func(k): return k.capitalize())) if wins.size() > 0 else "aucune"],
	]
	for l in lines:
		grid.add_child(K.label(l[0], K.MUTED, 14))
		grid.add_child(K.label(l[1], K.TEXT, 14))
	b.add_child(K.label("Score : %d" % score, K.ACCENT, 26))
	b.add_child(K.label("Classement %s : %s" % [sim.diff.name, ("%de" % rank if rank > 1 else "1er — nouveau record !") if rank > 0 else "hors top 10"],
		K.GOOD if rank == 1 else K.MUTED, 14))
	var row := K.hbox()
	row.add_child(K.spacer())
	row.add_child(K.button("Menu principal", func(): app.show_menu()))
	b.add_child(row)
	_open_modal(p, false)


# ============================================================================
# Construction
# ============================================================================
func _build() -> void:
	var bg := ColorRect.new()
	bg.color = K.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	var root := K.vbox(6)
	margin.add_child(root)

	# Ligne 1 : identité et indicateurs
	var bar := K.hbox(16)
	root.add_child(bar)
	bar.add_child(K.label("FOURNIL", K.ACCENT, 22))
	top.company = K.label("", K.TEXT, 15)
	bar.add_child(top.company)
	var badge := PanelContainer.new()
	var bs := StyleBoxFlat.new()
	bs.bg_color = K.ACCENT.darkened(0.55)
	bs.set_corner_radius_all(10)
	bs.content_margin_left = 8
	bs.content_margin_right = 8
	badge.add_theme_stylebox_override("panel", bs)
	top.tier = K.label("", K.ACCENT.lightened(0.4), 11)
	badge.add_child(top.tier)
	badge.tooltip_text = "Statut de l'entreprise (onglet Expansion)"
	bar.add_child(badge)
	bar.add_child(K.spacer())
	for item in [["Trésorerie", "cash"], ["Valeur", "value"], ["Part ville · pays", "share"], ["Réputation", "rep"]]:
		var box := K.hbox(6)
		box.add_child(K.label(item[0], K.MUTED, 12))
		top[item[1]] = K.label("", K.TEXT, 17)
		box.add_child(top[item[1]])
		bar.add_child(box)

	# Ligne 2 : événements et temps
	var bar2 := K.hbox(8)
	root.add_child(bar2)
	top.day = K.label("", K.TEXT, 14)
	bar2.add_child(top.day)
	bar2.add_child(K.gap(10))
	top.events = K.label("", K.ACCENT, 13)
	top.events.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.events.clip_text = true
	bar2.add_child(top.events)
	var group := ButtonGroup.new()
	var names := ["II", "1×", "2×", "4×", "8×"]
	for i in range(names.size()):
		var b := Button.new()
		b.text = names[i]
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size.x = 36
		b.tooltip_text = "Pause (Espace)" if i == 0 else "Vitesse %s (touche %d)" % [names[i], i]
		b.pressed.connect(_set_speed.bind(i))
		speed_buttons.append(b)
		bar2.add_child(b)
	bar2.add_child(K.button("+1 jour", next_day, "Avancer d'un jour (N, en pause)"))
	bar2.add_child(K.button("Menu", _show_pause, "Pause, sauvegarde, options (Échap)"))

	# Ligne 3 : objectif de campagne
	var mission_panel := PanelContainer.new()
	var ms := StyleBoxFlat.new()
	ms.bg_color = K.ACCENT.darkened(0.7)
	ms.set_corner_radius_all(6)
	ms.content_margin_left = 10
	ms.content_margin_right = 10
	ms.content_margin_top = 4
	ms.content_margin_bottom = 4
	mission_panel.add_theme_stylebox_override("panel", ms)
	root.add_child(mission_panel)
	var mrow := K.hbox(10)
	mission_panel.add_child(mrow)
	top.mission = K.label("", K.ACCENT.lightened(0.3), 13)
	top.mission.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.mission.clip_text = true
	mrow.add_child(top.mission)
	top.hint = K.label("Conseil ⓘ", K.TEXT, 13)
	top.hint.mouse_filter = Control.MOUSE_FILTER_STOP
	mrow.add_child(top.hint)
	top.go = K.button("Y aller ›", func():
		var m: Dictionary = sim.current_mission()
		if m.has("tab"):
			goto(m.tab), "Ouvrir l'onglet où agir")
	mrow.add_child(top.go)

	# Corps : plateau + leviers, colonne « À faire » / journal
	var body := K.hbox(10)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var center := K.vbox(8)
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(center)
	board = Board.new()
	board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board.setup(self)
	center.add_child(board)
	var lever_bar := HFlowContainer.new()
	lever_bar.add_theme_constant_override("h_separation", 6)
	lever_bar.add_theme_constant_override("v_separation", 6)
	center.add_child(lever_bar)
	for key in LEVERS:
		var b := K.button(PAGES[key][0], func(): open_page(key))
		b.custom_minimum_size.y = 34
		levers[key] = b
		lever_bar.add_child(b)
	lever_bar.add_child(K.button("Aide", func(): goto("help")))

	var side := K.vbox(10)
	side.custom_minimum_size.x = 290
	body.add_child(side)
	var tp := K.panel()
	tp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tp.size_flags_stretch_ratio = 1.3
	side.add_child(tp)
	todo_title = K.label("À FAIRE", K.MUTED, 12)
	K.body(tp).add_child(todo_title)
	var tscroll := ScrollContainer.new()
	tscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	K.body(tp).add_child(tscroll)
	todo_box = K.vbox(8)
	todo_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tscroll.add_child(todo_box)

	var jp := K.panel()
	jp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(jp)
	var jh := K.hbox(6)
	jh.add_child(K.label("JOURNAL", K.MUTED, 12))
	jh.add_child(K.spacer())
	var all := CheckBox.new()
	all.text = "Tout"
	all.tooltip_text = "Afficher aussi les messages de routine (embauches, achats…)"
	all.add_theme_font_size_override("font_size", 11)
	all.toggled.connect(func(on):
		journal_all = on
		_rebuild_journal())
	jh.add_child(all)
	K.body(jp).add_child(jh)
	journal = RichTextLabel.new()
	journal.bbcode_enabled = true
	journal.scroll_following = true
	journal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	journal.add_theme_font_size_override("normal_font_size", 12)
	K.body(jp).add_child(journal)

	# Notifications (coin supérieur droit, au-dessus de tout)
	toasts = K.vbox(8)
	toasts.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	toasts.position = Vector2(-296, -20)
	toasts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toasts)


func _help_page() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Aide"
	var txt := RichTextLabel.new()
	txt.bbcode_enabled = true
	txt.fit_content = true
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt.add_theme_font_size_override("normal_font_size", 14)
	txt.text = """[color=#e0a458][b]Par où commencer ?[/b][/color]
• Le [b]pilote automatique[/b] de chaque boutique gère le quotidien : production calée sur la demande, recrutements, prix de référence, entretien de la vitrine. Désactivez-le case par case (onglet Boutiques) si vous voulez la main.
• La colonne [b]À faire[/b] liste ce qui demande votre attention ; le bouton › vous y emmène.
• Le [b]bandeau orange[/b] donne l'objectif suivant ; « Y aller » ouvre le bon onglet.
• Vos vraies décisions : le positionnement de chaque boutique, la composition de sa vitrine, les recettes, les ouvertures et rachats, la riposte aux rivaux.

[color=#e0a458][b]Les clients[/b][/color]
Chaque quartier mélange quatre types de clients : [b]pressés[/b] (rapidité, snacking, viennoiseries), [b]familles[/b] (prix, gros volumes de pain), [b]gourmets[/b] (qualité, spécialités, pâtisserie fine) et [b]touristes[/b] (cadre, spécialités, glaces l'été). Pour chaque produit, chaque type de client choisit entre les boutiques qui le proposent selon le prix (comparé au prix jugé normal pour leur positionnement), la qualité, le cadre, le choix en vitrine, la fidélité, l'emplacement et le service.

[color=#e0a458][b]Votre boutique[/b][/color]
• [b]Positionnement[/b] discount, traditionnel ou haut de gamme : il décide des clients que vous attirez et du prix qu'ils jugent normal.
• [b]Vitrine[/b] limitée (4 à 12 produits selon la taille) : composez-la pour votre clientèle. Les produits de saison ne se vendent qu'à leur saison.
• [b]Fidélité[/b] : elle se gagne en servant bien à un prix juste, se perd en cas de ruptures ou de hausses, et se renforce avec la carte de fidélité.
• [b]Emplacement et bail[/b] : chaque emplacement a son passage et son loyer ; les baux se renégocient, parfois sous la pression d'un rival.

[color=#e0a458][b]Vos équipes[/b][/color]
Chaque employé a une compétence, un salaire, un moral et une fatigue. Un chef boulanger améliore la qualité de sa boutique, un gérant pilote la production. Sous-payés ou surmenés, les employés démissionnent — ou cèdent aux offres des rivaux.

[color=#e0a458][b]Achats[/b][/color]
Choisissez vos fournisseurs (prix, qualité, fiabilité). Les ingrédients se périment et l'entrepôt de chaque ville a une capacité limitée.

[color=#e0a458][b]Rivaux[/b][/color]
Chaque enseigne a un patron, une stratégie et une rivalité envers vous. Au-delà de 45, elle passe à l'attaque : guerre des prix, ouverture à côté de vous, débauchage, exclusivité avec votre fournisseur, dénigrement, surenchère sur vos baux. L'étude de marché révèle leurs intentions une semaine à l'avance ; ripostez par une trêve, une campagne comparative ou une plainte.

[color=#e0a458][b]Croissance[/b][/color]
Indépendant → Chaîne locale (laboratoire central, fidélité, autres villes) → Enseigne régionale (franchise) → Enseigne nationale (centrale d'achat, international) → Multinationale → Empire mondial. Les emplacements libres se raréfient : rachetez des boutiques ou des enseignes — sauf là où vous dépassez déjà 40 %% du marché, l'Autorité de la concurrence s'y oppose. Les frais de siège augmentent plus vite que le réseau.

[color=#e0a458][b]Victoire et score[/b][/color]
• [b]Empire[/b] : 4 pays et 45 points de vente · [b]Fortune[/b] : valeur ≥ %s · [b]Domination[/b] : ≥ %d %% du marché national pendant %d jours · [b]Monopole[/b] : plus aucun concurrent dans votre ville d'origine.
• Prenez votre retraite (menu) pour enregistrer votre score. Cinq jours de trésorerie négative : faillite.

[color=#8a8f9c]Raccourcis : Espace pause · 1-4 vitesse · N jour suivant · Échap menu[/color]""" \
		% [Sim.format_money(D.GOAL_VALUE), int(D.GOAL_SHARE * 100), D.GOAL_SHARE_DAYS]
	scroll.add_child(txt)
	return scroll
