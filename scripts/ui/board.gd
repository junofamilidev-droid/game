extends VBoxContainer
## Plateau : la vue principale du jeu. Une ville, ses quartiers, et dans chaque quartier ses
## emplacements sous forme de pastilles cliquables (vos boutiques, celles des rivaux, les places libres).

const K := preload("res://scripts/ui/kit.gd")
const D := preload("res://scripts/data.gd")
const Sim := preload("res://scripts/simulation.gd")
const Market := preload("res://scripts/market.gd")
const Alerts := preload("res://scripts/alerts.gd")
const Expansion := preload("res://scripts/expansion.gd")

const SEG_COLORS := {"presses": Color("7fb2e5"), "familles": Color("e0a458"), "gourmets": Color("c98bdb"),
	"touristes": Color("6cc08b")}

var main
var city := D.HOME_CITY
var city_bar: HBoxContainer
var grid: GridContainer
var _key := ""
var _binds: Array = []


func setup(main_node) -> void:
	main = main_node
	add_theme_constant_override("separation", 8)
	city_bar = K.hbox(6)
	add_child(city_bar)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	grid = GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)


func refresh() -> void:
	var s = main.sim
	var parts: Array = [city, str(s.player_cities())]
	for sh in s.shops_in_city(city):
		parts.append("%d-%d-%d-%s" % [sh.id, sh.firm, sh.site, sh.position])
	var key := "|".join(parts)
	if key != _key:
		_key = key
		_build()
	var by_shop := {}
	for a in Alerts.collect(s):
		if a.shop >= 0:
			by_shop[a.shop] = mini(by_shop.get(a.shop, 9), a.sev)
	for fn in _binds:
		fn.call(by_shop)


func _build() -> void:
	var s = main.sim
	_binds.clear()
	for c in city_bar.get_children():
		c.queue_free()
	for c in grid.get_children():
		c.queue_free()
	# Villes : celles où vous êtes, plus votre ville d'origine.
	var cities: Array = s.player_cities()
	if not D.HOME_CITY in cities:
		cities.push_front(D.HOME_CITY)
	if not city in cities:
		city = cities[0]
	for c in cities:
		var b := Button.new()
		b.text = D.CITIES[c].name
		b.toggle_mode = true
		b.button_pressed = c == city
		b.pressed.connect(func():
			K.sfx("page")
			city = c
			_key = ""
			main.refresh())
		city_bar.add_child(b)
	city_bar.add_child(K.spacer())
	var share := K.label("", K.MUTED, 13)
	city_bar.add_child(share)
	_binds.append(func(_a): share.text = "Votre part de marché à %s : %d %%" % [D.CITIES[city].name, int(s.share_in_city(city) * 100)])
	var dists: Array = s.district_order.filter(func(d): return s.districts[d].city == city)
	grid.columns = 3 if dists.size() > 4 else 2
	for dist in dists:
		grid.add_child(_tile(dist))
	# Légende
	var legend := K.note("● vos boutiques — anneau vert : tout va bien, orange : à surveiller, rouge : urgent   ·   lettre : un concurrent   ·   + : emplacement libre   ·   barre colorée : clientèle (pressés, familles, gourmets, touristes). Cliquez sur une pastille.", K.MUTED, 11)
	legend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var holder := grid.get_parent().get_parent()
	if holder.get_child_count() > 2:
		holder.get_child(2).queue_free()
	holder.add_child(legend)


func _tile(dist: String) -> Control:
	var s = main.sim
	var d: Dictionary = s.districts[dist]
	var arch: Dictionary = D.ARCHETYPES[d.archetype]
	var p := K.panel()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b := K.body(p)
	var head := K.hbox(6)
	head.add_child(K.label(d.name, K.TEXT, 15))
	head.add_child(K.spacer())
	var info := K.label(arch.name, K.MUTED, 11)
	head.add_child(info)
	b.add_child(head)
	_binds.append(func(_a):
		var mine: bool = s.shops_in(dist).any(func(x): return x.firm == 0)
		info.text = ("%s · vous : %d %%" % [arch.name, int(s.share_in_district(dist) * 100)]) if mine else arch.name)
	# Clientèle en une barre colorée.
	var mix := HBoxContainer.new()
	mix.add_theme_constant_override("separation", 0)
	mix.custom_minimum_size.y = 6
	var tip: Array = []
	for seg in D.SEGMENT_ORDER:
		var r := ColorRect.new()
		r.color = SEG_COLORS[seg]
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.size_flags_stretch_ratio = maxf(arch.mix[seg], 0.01)
		mix.add_child(r)
		tip.append("%s %d %%" % [D.SEGMENTS[seg].name, int(arch.mix[seg] * 100)])
	mix.tooltip_text = "Clientèle : " + ", ".join(tip)
	b.add_child(mix)
	# Emplacements
	var row := K.hbox(8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	b.add_child(row)
	for i in range(d.sites.size()):
		row.add_child(_site(dist, i))
	return p


func _site(dist: String, i: int) -> Control:
	var s = main.sim
	var site: Dictionary = s.districts[dist].sites[i]
	var owner = s.site_owner(dist, i)
	var box := K.vbox(2)
	box.custom_minimum_size.x = 78
	var b := Button.new()
	b.custom_minimum_size = Vector2(60, 60)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 18)
	var cap := K.label("", K.MUTED, 11)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.clip_text = true
	cap.custom_minimum_size.x = 78
	box.add_child(b)
	box.add_child(cap)
	if owner == null:
		b.text = "+"
		_style(b, Color("2a2c34"), Color("4a4d57"), 2)
		b.tooltip_text = "%s — emplacement libre (passage ×%.2f)" % [site.name, site.traffic]
		cap.text = "libre"
		b.pressed.connect(func():
			K.sfx("click")
			main.open_site(dist, i))
	elif owner.firm == 0:
		b.text = "◇" if owner.franchise else "●"
		cap.add_theme_color_override("font_color", K.TEXT)
		b.pressed.connect(func():
			K.sfx("click")
			main.open_shop(owner.id))
		_binds.append(func(by_shop):
			var sev: int = by_shop.get(owner.id, 9)
			var ring: Color = K.GOOD if sev > 2 else (K.ACCENT if sev == 2 else K.BAD)
			_style(b, K.ACCENT.darkened(0.25), ring, 3)
			cap.text = "%s/j" % _short(owner.last.get("revenue", 0.0))
			b.tooltip_text = "Votre boutique %s%s · %s\nCA d'hier %s · fidélité %d %%%s" % [site.name,
				" (franchise)" if owner.franchise else "", D.POSITIONS[owner.position].name,
				Sim.format_money(owner.last.get("revenue", 0.0)), int(owner.loyalty * 100),
				"\nPoints à surveiller : voir « À faire »" if sev <= 2 else ""])
	else:
		var f: Dictionary = s.firms[owner.firm]
		b.text = f.name.substr(0, 1)
		_style(b, Color(f.color).darkened(0.45), Color(f.color), 2)
		b.add_theme_color_override("font_color", Color(f.color).lightened(0.3))
		cap.text = f.name
		b.tooltip_text = "%s (%s) — %s, %s" % [f.name, f.leader, D.POSITIONS[owner.position].name, D.SHOP_LEVELS[owner.level].name]
		b.pressed.connect(func():
			K.sfx("click")
			main.open_rival_shop(owner.id))
	return box


func _style(b: Button, bg: Color, border: Color, width: int) -> void:
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg.lightened(0.12) if state == "hover" else bg
		sb.border_color = border
		sb.set_border_width_all(width)
		sb.set_corner_radius_all(30)
		b.add_theme_stylebox_override(state, sb)


func _short(v: float) -> String:
	if v >= 1000.0:
		return "%.1fk€" % (v / 1000.0)
	return "%d€" % int(v)
