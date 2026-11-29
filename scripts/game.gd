extends Control
## Écran de partie : barre du haut, bandeau d'objectif, onglets, journal, temps,
## décisions, notifications, menu pause, sauvegardes et bilan de fin.

const Sim := preload("res://scripts/simulation.gd")
const D := preload("res://scripts/data.gd")
const C := preload("res://scripts/content.gd")
const K := preload("res://scripts/ui/kit.gd")
const Profile := preload("res://scripts/profile.gd")
const OptionsPanel := preload("res://scripts/ui/options_panel.gd")

const PAGES := [
	["Tableau", preload("res://scripts/ui/dashboard_page.gd")],
	["Boutiques", preload("res://scripts/ui/shops_page.gd")],
	["Équipes", preload("res://scripts/ui/staff_page.gd")],
	["Marché", preload("res://scripts/ui/market_page.gd")],
	["Rivaux", preload("res://scripts/ui/rivals_page.gd")],
	["Expansion", preload("res://scripts/ui/expansion_page.gd")],
	["Achats", preload("res://scripts/ui/supply_page.gd")],
	["Contrats", preload("res://scripts/ui/contracts_page.gd")],
	["Entreprise", preload("res://scripts/ui/company_page.gd")],
]
const SPEEDS := [0.0, 1.0, 2.0, 4.0, 8.0]
const SECONDS_PER_DAY := 2.0

var app
var sim
var speed_index := 0
var clock := 0.0
var tabs: TabContainer
var pages: Array = []
var journal: RichTextLabel
var speed_buttons: Array = []
var top := {}
var toasts: VBoxContainer
var modal: Control = null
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
		top.hint.tooltip_text = m.hint
	var page = pages[tabs.current_tab] if tabs.current_tab < pages.size() else null
	if page:
		page.refresh()


func select_shop(id: int) -> void:
	pages[1].selected_id = id
	pages[2].selected_id = id
	tabs.current_tab = 1
	refresh()


func show_staff(id: int) -> void:
	pages[2].selected_id = id
	tabs.current_tab = 2
	refresh()


func show_city(city: String) -> void:
	pages[3].city = city
	tabs.current_tab = 3
	refresh()


func log_line(text: String, kind: String = "info") -> void:
	var col := K.MUTED
	match kind:
		"good": col = K.GOOD
		"bad": col = K.BAD
		"event": col = K.ACCENT
	journal.append_text("[color=#%s]J%d[/color]  [color=#%s]%s[/color]\n" % [K.MUTED.to_html(false), sim.day, col.to_html(false), text])


func toast(title: String, text: String, kind: String = "info") -> void:
	var p := K.panel()
	p.custom_minimum_size.x = 300
	var b := K.body(p)
	var col: Color = {"good": K.GOOD, "bad": K.BAD, "event": K.ACCENT}.get(kind, K.TEXT)
	b.add_child(K.label(title, col, 15))
	if text != "":
		b.add_child(K.note(text, K.MUTED, 13))
	toasts.add_child(p)
	while toasts.get_child_count() > 4:
		var old := toasts.get_child(0)
		toasts.remove_child(old)
		old.queue_free()
	K.sfx({"good": "success", "bad": "alert", "event": "event"}.get(kind, "coin"))
	var tw := p.create_tween()
	tw.tween_interval(4.0)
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
	b.add_child(K.note("• Le Faubourg est familial : regardez la répartition des clients (onglet Boutiques) et composez votre vitrine en conséquence.\n• Le bandeau orange vous guide pas à pas ; survolez « Conseil ».\n• Recrutez avec soin (onglet Équipes) et surveillez vos rivaux : ils n'hésiteront pas à vous attaquer.", K.MUTED, 14))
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

	# Corps : onglets + journal
	var body := K.hbox(10)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	tabs = TabContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(tabs)
	for entry in PAGES:
		var page = entry[1].new()
		page.name = entry[0]
		page.setup(self)
		tabs.add_child(page)
		pages.append(page)
	tabs.add_child(_help_page())
	tabs.tab_changed.connect(func(_i):
		K.sfx("page")
		refresh())

	var jp := K.panel("Journal")
	jp.custom_minimum_size.x = 280
	body.add_child(jp)
	journal = RichTextLabel.new()
	journal.bbcode_enabled = true
	journal.scroll_following = true
	journal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	journal.add_theme_font_size_override("normal_font_size", 13)
	K.body(jp).add_child(journal)

	# Notifications (coin supérieur droit, au-dessus de tout)
	toasts = K.vbox(8)
	toasts.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	toasts.position = Vector2(-320, 90)
	toasts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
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
	txt.text = """[color=#e0a458][b]Les clients[/b][/color]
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
• [b]Empire[/b] : 4 pays et 50 points de vente · [b]Fortune[/b] : valeur ≥ %s · [b]Domination[/b] : ≥ %d %% du marché national pendant %d jours · [b]Monopole[/b] : plus aucun concurrent dans votre ville d'origine.
• Prenez votre retraite (menu) pour enregistrer votre score. Cinq jours de trésorerie négative : faillite.

[color=#8a8f9c]Raccourcis : Espace pause · 1-4 vitesse · N jour suivant · Échap menu[/color]""" \
		% [Sim.format_money(D.GOAL_VALUE), int(D.GOAL_SHARE * 100), D.GOAL_SHARE_DAYS]
	scroll.add_child(txt)
	return scroll
