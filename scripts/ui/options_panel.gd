extends VBoxContainer
## Réglages : volumes et plein écran (enregistrés dans le profil).

const K := preload("res://scripts/ui/kit.gd")
const Profile := preload("res://scripts/profile.gd")

var app


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	_slider("Musique", "music", 0.5)
	_slider("Effets sonores", "sfx", 0.7)
	var fs := CheckButton.new()
	fs.text = "Plein écran"
	fs.set_pressed_no_signal(Profile.get_option("fullscreen", false))
	fs.toggled.connect(func(on):
		Profile.set_option("fullscreen", on)
		if app:
			app.apply_display())
	add_child(fs)


func _slider(title: String, key: String, default: float) -> void:
	var row := K.hbox(10)
	row.add_child(K.cell(title, 130, K.TEXT, 14))
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.set_value_no_signal(Profile.get_option(key, default))
	var v := K.cell("%d %%" % int(s.value * 100), 50, K.MUTED, 13)
	s.value_changed.connect(func(x):
		Profile.set_option(key, x)
		v.text = "%d %%" % int(x * 100)
		var tree := get_tree()
		if tree.root.has_node("Sfx"):
			tree.root.get_node("Sfx").apply_volumes())
	s.drag_ended.connect(func(_c): K.sfx("coin"))
	row.add_child(s)
	row.add_child(v)
	add_child(row)
