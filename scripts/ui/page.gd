extends ScrollContainer
## Base des pages : reconstruit son contenu quand la « structure » change
## (boutiques ouvertes, rachats…) et se contente sinon de rafraîchir les valeurs liées.

const K := preload("res://scripts/ui/kit.gd")
const D := preload("res://scripts/data.gd")
const Sim := preload("res://scripts/simulation.gd")

var main
var content: VBoxContainer
var _binds: Array = []
var _key := "<invalide>"


func setup(main_node) -> void:
	main = main_node
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 6)
	add_child(m)
	content = K.vbox(10)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_child(content)


func sim():
	return main.sim


func bind(fn: Callable) -> void:
	## Enregistre une fonction appelée à chaque rafraîchissement.
	_binds.append(fn)


func refresh(force: bool = false) -> void:
	var key := structure_key()
	if force or key != _key:
		_key = key
		for c in content.get_children():
			c.queue_free()
		_binds.clear()
		build()
	for fn in _binds:
		fn.call()


func invalidate() -> void:
	_key = "<invalide>"


# --- À surcharger -----------------------------------------------------------
func structure_key() -> String:
	return ""


func build() -> void:
	pass


# --- Utilitaires ------------------------------------------------------------
func money(v: float) -> String:
	return Sim.format_money(v)


func act(fn: Callable) -> Callable:
	## Enveloppe une action du joueur : l'exécute puis rafraîchit toute l'interface.
	return func():
		fn.call()
		main.refresh()
