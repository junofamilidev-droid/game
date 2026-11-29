extends RefCounted
## Petite boîte à outils d'interface : couleurs, thème et fabriques de widgets.

const BG := Color("16171b")
const PANEL := Color("1f2026")
const PANEL_2 := Color("26272e")
const BORDER := Color("2c2e36")
const TEXT := Color("e6e6e6")
const MUTED := Color("8a8f9c")
const ACCENT := Color("e0a458")
const GOOD := Color("6cc08b")
const BAD := Color("e06c6c")


static func label(text: String, color: Color = TEXT, font_size: int = 15) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", font_size)
	return l


static func note(text: String, color: Color = MUTED, font_size: int = 12) -> Label:
	## Texte descriptif qui revient à la ligne au lieu d'élargir la mise en page.
	var l := label(text, color, font_size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size.x = 120
	return l


static func cell(text: String, width: int, color: Color = TEXT, font_size: int = 14) -> Label:
	var l := label(text, color, font_size)
	l.custom_minimum_size.x = width
	l.clip_text = true
	return l


static func button(text: String, action: Callable, tooltip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tooltip
	b.pressed.connect(func(): sfx("click"))
	b.pressed.connect(action)
	return b


static func sfx(name: String) -> void:
	## Joue un effet sonore via l'autoload « Sfx » s'il est présent.
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root.has_node("Sfx"):
		tree.root.get_node("Sfx").play(name)


static func overlay() -> Control:
	## Calque modal plein écran (fond assombri) avec un conteneur centré.
	var o := Control.new()
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.add_child(center)
	o.set_meta("center", center)
	return o


static func title(text: String, font_size: int = 20) -> Label:
	return label(text, ACCENT, font_size)


static func panel(title: String = "", stretch: bool = false) -> PanelContainer:
	var p := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	p.add_child(box)
	if title != "":
		box.add_child(label(title.to_upper(), MUTED, 12))
	p.set_meta("body", box)
	if stretch:
		p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return p


static func body(p: PanelContainer) -> VBoxContainer:
	return p.get_meta("body")


static func hbox(sep: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func vbox(sep: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func gap(w: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size.x = w
	return c


static func progress(height: int = 8) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size.y = height
	return b


static func dot(color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(10, 10)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return r


static func stars(q: float) -> String:
	var n := clampi(int(round((q - 0.7) / 0.2)) + 1, 1, 5)
	return "★".repeat(n) + "☆".repeat(5 - n)


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 15

	var panel_box := StyleBoxFlat.new()
	panel_box.bg_color = PANEL
	panel_box.border_color = BORDER
	panel_box.set_border_width_all(1)
	panel_box.set_corner_radius_all(8)
	panel_box.set_content_margin_all(12)
	t.set_stylebox("panel", "PanelContainer", panel_box)
	t.set_stylebox("panel", "TabContainer", panel_box)

	var btn := StyleBoxFlat.new()
	btn.bg_color = Color("2a2c34")
	btn.set_corner_radius_all(6)
	btn.content_margin_left = 10
	btn.content_margin_right = 10
	btn.content_margin_top = 4
	btn.content_margin_bottom = 4
	var hover := btn.duplicate()
	hover.bg_color = Color("353842")
	var pressed := btn.duplicate()
	pressed.bg_color = ACCENT.darkened(0.35)
	var disabled := btn.duplicate()
	disabled.bg_color = Color("1c1d22")
	for type in ["Button", "MenuButton", "OptionButton"]:
		t.set_stylebox("normal", type, btn)
		t.set_stylebox("hover", type, hover)
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("hover_pressed", type, pressed)
		t.set_stylebox("disabled", type, disabled)
		t.set_color("font_color", type, TEXT)
		t.set_color("font_disabled_color", type, Color("5a5e68"))

	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color("2a2c34")
	bar_bg.set_corner_radius_all(4)
	var bar_fill := bar_bg.duplicate()
	bar_fill.bg_color = ACCENT
	t.set_stylebox("background", "ProgressBar", bar_bg)
	t.set_stylebox("fill", "ProgressBar", bar_fill)

	var tab_sel := StyleBoxFlat.new()
	tab_sel.bg_color = PANEL
	tab_sel.set_corner_radius_all(6)
	tab_sel.set_content_margin_all(8)
	var tab_un := tab_sel.duplicate()
	tab_un.bg_color = BG
	t.set_stylebox("tab_selected", "TabContainer", tab_sel)
	t.set_stylebox("tab_unselected", "TabContainer", tab_un)
	t.set_stylebox("tab_hovered", "TabContainer", tab_un)
	t.set_color("font_selected_color", "TabContainer", ACCENT)
	t.set_color("font_unselected_color", "TabContainer", MUTED)

	var edit := StyleBoxFlat.new()
	edit.bg_color = Color("26272e")
	edit.border_color = BORDER
	edit.set_border_width_all(1)
	edit.set_corner_radius_all(6)
	edit.set_content_margin_all(6)
	t.set_stylebox("normal", "LineEdit", edit)
	var focus := edit.duplicate()
	focus.border_color = ACCENT
	t.set_stylebox("focus", "LineEdit", focus)

	var sep := StyleBoxLine.new()
	sep.color = BORDER
	t.set_stylebox("separator", "HSeparator", sep)
	return t
