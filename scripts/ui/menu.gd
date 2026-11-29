extends Control
## Menu principal : nouvelle partie, reprise, chargement, succès, scores, options.

const K := preload("res://scripts/ui/kit.gd")
const C := preload("res://scripts/content.gd")
const Sim := preload("res://scripts/simulation.gd")
const Profile := preload("res://scripts/profile.gd")
const OptionsPanel := preload("res://scripts/ui/options_panel.gd")

var app
var right: VBoxContainer
var chosen_difficulty := "normal"


func setup(app_node) -> void:
	app = app_node
	var bg := ColorRect.new()
	bg.color = K.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 60)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	add_child(margin)
	var cols := K.hbox(40)
	margin.add_child(cols)

	# Colonne de gauche : titre et boutons
	var left := K.vbox(10)
	left.custom_minimum_size.x = 320
	cols.add_child(left)
	left.add_child(K.label("FOURNIL", K.ACCENT, 56))
	left.add_child(K.label("Bâtissez l'empire de la boulangerie", K.MUTED, 16))
	left.add_child(K.gap(0))
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 24
	left.add_child(spacer)

	var latest := Profile.latest_slot()
	var cont := K.button("Continuer", func(): app.load_slot(latest))
	cont.disabled = latest == ""
	if latest != "":
		var m := Profile.slot_meta(latest)
		cont.tooltip_text = "%s · jour %d · %s" % [m.company, m.day, Sim.format_money(m.value)]
	for b in [cont, K.button("Nouvelle partie", _show_new_game), K.button("Charger une partie", _show_load),
			K.button("Succès (%d/%d)" % [Profile.achievement_count(), C.ACHIEVEMENTS.size()], _show_achievements),
			K.button("Meilleurs scores", _show_scores), K.button("Options", _show_options),
			K.button("Quitter", func(): get_tree().quit())]:
		b.custom_minimum_size.y = 40
		b.add_theme_font_size_override("font_size", 17)
		left.add_child(b)
	var filler := Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(filler)
	left.add_child(K.label("Un jeu de gestion et de stratégie · Godot 4", K.MUTED, 12))

	# Colonne de droite : contenu
	var panel := K.panel()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	K.body(panel).add_child(scroll)
	right = K.vbox(12)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(right)
	_show_welcome()


func _clear(title: String) -> void:
	for c in right.get_children():
		c.queue_free()
	right.add_child(K.title(title, 24))


func _show_welcome() -> void:
	_clear("Bienvenue")
	right.add_child(K.note("Artisan indépendant avec une échoppe dans le Faubourg de Valmont, saurez-vous bâtir un empire mondial de la boulangerie ?", K.TEXT, 16))
	for line in [
		"Quatre types de clients par quartier : pressés, familles, gourmets, touristes. Choisissez votre positionnement et composez votre vitrine pour eux.",
		"Recrutez boulangers, vendeurs, chefs et gérants : chacun a sa compétence, son salaire, son moral et sa fatigue.",
		"Choisissez vos fournisseurs, gérez des stocks qui se périment, construisez des laboratoires centraux.",
		"Affrontez des rivaux qui ont un visage : guerres des prix, débauchages, exclusivités, baux disputés…",
		"Indépendant, chaîne locale, enseigne régionale, nationale, multinationale : 7 villes, 4 pays, franchises et rachats.",
	]:
		right.add_child(K.note("•  " + line, K.MUTED, 15))
	right.add_child(K.button("Commencer une nouvelle partie", _show_new_game))


func _show_new_game() -> void:
	_clear("Nouvelle partie")
	right.add_child(K.label("Nom de votre enseigne", K.MUTED, 13))
	var name_edit := LineEdit.new()
	name_edit.placeholder_text = "Fournil & Fils"
	name_edit.max_length = 28
	name_edit.custom_minimum_size.x = 320
	right.add_child(name_edit)
	right.add_child(K.label("Difficulté", K.MUTED, 13))
	var group := ButtonGroup.new()
	for id in C.DIFFICULTY_ORDER:
		var d: Dictionary = C.DIFFICULTIES[id]
		var row := K.hbox(12)
		var b := Button.new()
		b.text = d.name
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size.x = 180
		b.button_pressed = id == chosen_difficulty
		b.pressed.connect(func():
			K.sfx("click")
			chosen_difficulty = id)
		row.add_child(b)
		row.add_child(K.note("%s Départ : %s." % [d.desc, Sim.format_money(d.start_cash)], K.MUTED, 13))
		right.add_child(row)
	var go := K.button("Ouvrir boutique  ›", func():
		var n := name_edit.text.strip_edges()
		app.start_new(chosen_difficulty, n if n != "" else "Fournil & Fils"))
	go.custom_minimum_size = Vector2(220, 42)
	go.add_theme_font_size_override("font_size", 17)
	right.add_child(go)
	name_edit.text_submitted.connect(func(_t): go.pressed.emit())
	name_edit.grab_focus.call_deferred()


func _show_load() -> void:
	_clear("Charger une partie")
	var any := false
	for slot in Profile.SLOTS:
		var m := Profile.slot_meta(slot)
		if m.is_empty():
			continue
		any = true
		var row := K.hbox(12)
		var label := "Sauvegarde automatique" if slot == "auto" else "Emplacement %s" % slot.right(1)
		var col := K.vbox(2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(K.label(label, K.ACCENT, 15))
		col.add_child(K.label("%s · %s · jour %d · valeur %s" % [m.company, C.DIFFICULTIES.get(m.difficulty, {}).get("name", "?"),
			m.day, Sim.format_money(m.value)], K.TEXT, 14))
		col.add_child(K.label(m.date, K.MUTED, 12))
		row.add_child(col)
		row.add_child(K.button("Charger", func(): app.load_slot(slot)))
		right.add_child(row)
		right.add_child(HSeparator.new())
	if not any:
		right.add_child(K.note("Aucune sauvegarde pour l'instant. Les parties sont sauvegardées automatiquement chaque semaine de jeu.", K.MUTED, 14))


func _show_achievements() -> void:
	_clear("Succès  (%d/%d)" % [Profile.achievement_count(), C.ACHIEVEMENTS.size()])
	for a in C.ACHIEVEMENTS:
		var got := Profile.has_achievement(a.id)
		var row := K.hbox(12)
		row.add_child(K.cell("★" if got else "☆", 24, K.ACCENT if got else K.MUTED, 18))
		var col := K.vbox(0)
		col.add_child(K.label(a.name, K.TEXT if got else K.MUTED, 15))
		col.add_child(K.label(a.desc, K.MUTED, 12))
		row.add_child(col)
		right.add_child(row)


func _show_scores() -> void:
	_clear("Meilleurs scores")
	for id in C.DIFFICULTY_ORDER:
		right.add_child(K.label(C.DIFFICULTIES[id].name, K.ACCENT, 16))
		var list := Profile.scores(id)
		if list.is_empty():
			right.add_child(K.label("Aucun score enregistré.", K.MUTED, 13))
			continue
		for i in range(list.size()):
			var e: Dictionary = list[i]
			var row := K.hbox(0)
			row.add_child(K.cell("%d." % (i + 1), 34, K.MUTED, 14))
			row.add_child(K.cell(e.name, 200, K.TEXT, 14))
			row.add_child(K.cell(str(e.score), 80, K.ACCENT, 14))
			row.add_child(K.cell("%d jours" % e.day, 90, K.MUTED, 13))
			row.add_child(K.cell(e.get("victories", ""), 190, K.GOOD, 13))
			row.add_child(K.cell(e.get("date", ""), 100, K.MUTED, 12))
			right.add_child(row)


func _show_options() -> void:
	_clear("Options")
	var o = OptionsPanel.new()
	o.app = app
	right.add_child(o)
