extends Control
## Coque de l'interface : barre du haut, onglets, journal, gestion du temps et des sauvegardes.

const Sim := preload("res://scripts/simulation.gd")
const D := preload("res://scripts/data.gd")
const K := preload("res://scripts/ui/kit.gd")
const SAVE_PATH := "user://fournil_save_v2.bin"

const PAGES := [
	["Tableau de bord", preload("res://scripts/ui/dashboard_page.gd")],
	["Boutiques", preload("res://scripts/ui/shops_page.gd")],
	["Marché & concurrence", preload("res://scripts/ui/market_page.gd")],
	["Approvisionnement", preload("res://scripts/ui/supply_page.gd")],
	["Entreprise", preload("res://scripts/ui/company_page.gd")],
]
const SPEEDS := [0.0, 1.0, 2.0, 4.0, 8.0]
const SECONDS_PER_DAY := 2.0

var sim
var speed_index := 0
var clock := 0.0
var tabs: TabContainer
var pages: Array = []
var journal: RichTextLabel
var dialog: AcceptDialog
var speed_buttons: Array = []
var top := {}


func _ready() -> void:
	theme = K.make_theme()
	_build()
	new_game()


# ============================================================================
# Partie
# ============================================================================
func new_game() -> void:
	sim = Sim.new()
	sim.message.connect(log_line)
	journal.clear()
	log_line("Bienvenue ! Votre petite échoppe du Faubourg fait face à La Mie Dorée. Trois enseignes se partagent la ville.", "info")
	log_line("Gagnez par la Fortune (valeur %s), la Domination (%d %% du marché) ou le Monopole." \
		% [Sim.format_money(D.GOAL_VALUE), int(D.GOAL_SHARE * 100)], "info")
	log_line("Astuce : l'onglet « Marché » montre le potentiel de chaque quartier. Le jeu démarre en pause.", "info")
	_set_speed(0)
	for p in pages:
		p.invalidate()
	tabs.current_tab = 0
	refresh()


func _process(delta: float) -> void:
	if sim == null or sim.game_over or SPEEDS[speed_index] == 0.0:
		return
	clock += delta * SPEEDS[speed_index]
	if clock >= SECONDS_PER_DAY:
		clock = 0.0
		next_day()


func next_day() -> void:
	if sim.game_over:
		return
	var before: Dictionary = sim.victories.duplicate()
	sim.advance_day()
	refresh()
	if sim.game_over:
		_set_speed(0)
		_show_dialog("Faillite", "Votre entreprise a mis la clé sous la porte au jour %d." % sim.day, true)
		return
	for k in sim.victories:
		if sim.victories[k] and not before[k]:
			_set_speed(0)
			var names := {"fortune": "Fortune", "domination": "Domination", "monopole": "Monopole"}
			_show_dialog("Victoire : %s !" % names[k],
				"Objectif « %s » atteint au jour %d.\nVous pouvez continuer à bâtir votre empire." % [names[k], sim.day - 1], false)
			return


func refresh() -> void:
	var s = sim
	top.day.text = "Jour %d · %s · %s" % [s.day, s.weekday_name(), s.season_name()]
	top.cash.text = Sim.format_money(s.cash())
	top.cash.add_theme_color_override("font_color", K.BAD if s.cash() < 0 else K.TEXT)
	top.value.text = Sim.format_money(s.company_value())
	top.share.text = "%d %%" % int(round(s.city_share * 100))
	top.rep.text = "%d" % int(s.firms[0].reputation)
	var evs: Array = s.active_event_labels()
	top.events.text = "  ·  ".join(evs) if evs.size() > 0 else "Aucun événement en cours"
	var page = pages[tabs.current_tab] if tabs.current_tab < pages.size() else null
	if page:
		page.refresh()


func select_shop(id: int) -> void:
	pages[1].selected_id = id
	tabs.current_tab = 1
	refresh()


func log_line(text: String, kind: String = "info") -> void:
	var col := K.MUTED
	match kind:
		"good": col = K.GOOD
		"bad": col = K.BAD
		"event": col = K.ACCENT
	var d: int = sim.day if sim else 1
	journal.append_text("[color=#%s]J%d[/color]  [color=#%s]%s[/color]\n" % [K.MUTED.to_html(false), d, col.to_html(false), text])


func _set_speed(i: int) -> void:
	speed_index = i
	for j in range(speed_buttons.size()):
		speed_buttons[j].set_pressed_no_signal(j == i)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				_set_speed(1 if speed_index == 0 else 0)
			KEY_1, KEY_2, KEY_3, KEY_4:
				_set_speed(event.keycode - KEY_0)
			KEY_N:
				if speed_index == 0:
					next_day()


func _save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		log_line("Impossible de sauvegarder.", "bad")
		return
	f.store_var(sim.to_dict())
	log_line("Partie sauvegardée.", "info")


func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		log_line("Aucune sauvegarde trouvée.", "bad")
		return
	var data = FileAccess.open(SAVE_PATH, FileAccess.READ).get_var()
	if typeof(data) != TYPE_DICTIONARY or not sim.from_dict(data):
		log_line("Sauvegarde illisible ou d'une ancienne version.", "bad")
		return
	_set_speed(0)
	for p in pages:
		p.invalidate()
	refresh()
	log_line("Partie chargée (jour %d)." % sim.day, "info")


func _on_menu(id: int) -> void:
	match id:
		0: _save()
		1: _load()
		2: new_game()


func _show_dialog(title: String, text: String, restart: bool) -> void:
	dialog.title = title
	dialog.dialog_text = text
	dialog.ok_button_text = "Nouvelle partie" if restart else "Continuer"
	for c in dialog.confirmed.get_connections():
		dialog.confirmed.disconnect(c.callable)
	if restart:
		dialog.confirmed.connect(new_game)
	dialog.popup_centered()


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
	var root := K.vbox(8)
	margin.add_child(root)

	# Barre du haut
	var bar := K.hbox(16)
	root.add_child(bar)
	bar.add_child(K.label("FOURNIL", K.ACCENT, 22))
	top.day = K.label("", K.TEXT)
	bar.add_child(top.day)
	bar.add_child(K.spacer())
	for item in [["Trésorerie", "cash"], ["Valeur", "value"], ["Part de marché", "share"], ["Réputation", "rep"]]:
		var box := K.hbox(6)
		box.add_child(K.label(item[0], K.MUTED, 12))
		top[item[1]] = K.label("", K.TEXT, 17)
		box.add_child(top[item[1]])
		bar.add_child(box)
	var bar2 := K.hbox(8)
	root.add_child(bar2)
	top.events = K.label("", K.ACCENT, 13)
	top.events.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.events.clip_text = true
	bar2.add_child(top.events)
	bar = bar2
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
		bar.add_child(b)
	bar.add_child(K.button("+1 jour", next_day, "Avancer d'un jour (N, en pause)"))
	var menu := MenuButton.new()
	menu.text = "Partie ▾"
	menu.flat = false
	var popup := menu.get_popup()
	popup.add_item("Sauvegarder", 0)
	popup.add_item("Charger", 1)
	popup.add_separator()
	popup.add_item("Nouvelle partie", 2)
	popup.id_pressed.connect(_on_menu)
	bar.add_child(menu)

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
	tabs.tab_changed.connect(func(_i): refresh())

	var jp := K.panel("Journal")
	jp.custom_minimum_size.x = 290
	body.add_child(jp)
	journal = RichTextLabel.new()
	journal.bbcode_enabled = true
	journal.scroll_following = true
	journal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	journal.add_theme_font_size_override("normal_font_size", 13)
	K.body(jp).add_child(journal)

	dialog = AcceptDialog.new()
	add_child(dialog)


func _help_page() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Aide"
	var txt := RichTextLabel.new()
	txt.bbcode_enabled = true
	txt.fit_content = true
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt.add_theme_font_size_override("normal_font_size", 14)
	txt.text = """[color=#e0a458][b]Le marché[/b][/color]
La ville compte 6 quartiers aux profils très différents (population, pouvoir d'achat, goûts, saisonnalité). Dans chaque quartier, les clients choisissent entre les boulangeries présentes selon le [b]prix[/b] (comparé à la référence du quartier), la [b]qualité[/b], la [b]réputation[/b], la [b]taille[/b] de la boutique et le [b]marketing[/b]. Certains n'achètent rien : plus il y a de boulangeries, plus le quartier consomme au total.

[color=#e0a458][b]Chaque jour[/b][/color]
• Vos boulangers produisent les quantités prévues (limitées par le temps de travail et l'entrepôt).
• Les invendus sont perdus ; les ruptures et les prix abusifs font baisser la réputation.
• Le gérant d'une boutique ajuste automatiquement la production à la demande.

[color=#e0a458][b]Les concurrents[/b][/color]
• [b]La Mie Dorée[/b] (équilibrée), [b]Pains & Cie[/b] (discount, réagit vite aux baisses de prix), [b]Maison Verrier[/b] (haut de gamme, vise les quartiers riches).
• Ils fixent leurs prix, embauchent, s'agrandissent, ouvrent ou ferment des boutiques — et peuvent faire faillite.
• Une boutique seule dans son quartier monte ses prix ; baisser les vôtres déclenche une guerre des prix.
• Une [b]étude de marché[/b] révèle leur trésorerie, leur rentabilité et les parts de marché détaillées.

[color=#e0a458][b]Croissance externe[/b][/color]
• Rachetez une boutique concurrente (une seule boutique par quartier) ou une enseigne entière.
• Les enseignes en difficulté se vendent moins cher.

[color=#e0a458][b]Monopole et régulation[/b][/color]
• Au-delà de 45 %% de part de marché, l'Autorité de la concurrence enquête : si vos prix sont nettement au-dessus de la référence, amende et perte de réputation.
• Un quartier où vous êtes seul et cher attire de [b]nouveaux entrants[/b].

[color=#e0a458][b]Victoire[/b][/color] (une seule suffit, la partie continue ensuite)
• [b]Fortune[/b] : valeur de l'entreprise ≥ %s
• [b]Domination[/b] : ≥ %d %% du marché de la ville pendant %d jours
• [b]Monopole[/b] : plus aucun concurrent
Cinq jours consécutifs avec une trésorerie négative : faillite.

[color=#8a8f9c]Raccourcis : Espace pause · 1-4 vitesse · N jour suivant[/color]""" \
		% [Sim.format_money(D.GOAL_VALUE), int(D.GOAL_SHARE * 100), D.GOAL_SHARE_DAYS]
	scroll.add_child(txt)
	return scroll
