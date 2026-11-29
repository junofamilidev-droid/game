extends Control
## Racine du jeu : alterne entre le menu principal et une partie.

const K := preload("res://scripts/ui/kit.gd")
const Sim := preload("res://scripts/simulation.gd")
const Profile := preload("res://scripts/profile.gd")
const Menu := preload("res://scripts/ui/menu.gd")
const Game := preload("res://scripts/game.gd")

var screen: Control


func _ready() -> void:
	theme = K.make_theme()
	apply_display()
	show_menu()


func show_menu() -> void:
	var m = Menu.new()
	_swap(m)
	m.setup(self)


func start_new(difficulty: String, company: String) -> void:
	_start(Sim.new(-1, difficulty, company), true)


func load_slot(slot: String) -> void:
	var data := Profile.load_data(slot)
	var sim = Sim.new()
	if data.is_empty() or not sim.from_dict(data):
		push_warning("Sauvegarde illisible : %s" % slot)
		return
	_start(sim, false)


func _start(sim, fresh: bool) -> void:
	var g = Game.new()
	_swap(g)
	g.setup(self, sim, fresh)


func _swap(node: Control) -> void:
	if screen:
		screen.queue_free()
	screen = node
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(node)


func apply_display() -> void:
	var fs: bool = Profile.get_option("fullscreen", false)
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fs else DisplayServer.WINDOW_MODE_WINDOWED)


func _notification(what: int) -> void:
	# Sauvegarde automatique si l'on ferme la fenêtre en pleine partie.
	if what == NOTIFICATION_WM_CLOSE_REQUEST and screen is Game and not screen.finished:
		Profile.save_game("auto", screen.sim)
