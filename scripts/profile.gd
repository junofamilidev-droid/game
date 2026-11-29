extends RefCounted
## Profil du joueur, partagé entre les parties : options, succès, meilleurs scores, sauvegardes.

const C := preload("res://scripts/content.gd")
const PROFILE_PATH := "user://profile.cfg"
const SAVE_DIR := "user://saves"
const SLOTS := ["auto", "slot1", "slot2", "slot3"]

static var _cfg: ConfigFile


static func cfg() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(PROFILE_PATH)
	return _cfg


static func flush() -> void:
	cfg().save(PROFILE_PATH)


# --- Options ----------------------------------------------------------------
static func get_option(key: String, default):
	return cfg().get_value("options", key, default)


static func set_option(key: String, value) -> void:
	cfg().set_value("options", key, value)
	flush()


# --- Succès -----------------------------------------------------------------
static func has_achievement(id: String) -> bool:
	return cfg().has_section_key("achievements", id)


static func unlock_achievement(id: String) -> bool:
	if has_achievement(id):
		return false
	cfg().set_value("achievements", id, Time.get_date_string_from_system())
	flush()
	return true


static func achievement_count() -> int:
	return C.ACHIEVEMENTS.filter(func(a): return has_achievement(a.id)).size()


# --- Meilleurs scores -------------------------------------------------------
static func scores(difficulty: String) -> Array:
	return cfg().get_value("scores", difficulty, [])


static func add_score(difficulty: String, entry: Dictionary) -> int:
	## Ajoute un score et renvoie son rang (1 = meilleur), ou 0 s'il n'entre pas dans le top 10.
	var list: Array = scores(difficulty)
	list.append(entry)
	list.sort_custom(func(a, b): return a.score > b.score)
	list = list.slice(0, 10)
	cfg().set_value("scores", difficulty, list)
	flush()
	var rank := list.find(entry)
	return rank + 1 if rank >= 0 else 0


# --- Sauvegardes ------------------------------------------------------------
static func slot_path(slot: String) -> String:
	return "%s/%s.save" % [SAVE_DIR, slot]


static func save_game(slot: String, sim) -> bool:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var f := FileAccess.open(slot_path(slot), FileAccess.WRITE)
	if f == null:
		return false
	var meta := {"company": sim.company_name, "difficulty": sim.difficulty, "day": sim.day,
		"value": sim.company_value(), "date": Time.get_datetime_string_from_system(false, true)}
	f.store_var({"meta": meta, "data": sim.to_dict()})
	return true


static func slot_meta(slot: String) -> Dictionary:
	if not FileAccess.file_exists(slot_path(slot)):
		return {}
	var f := FileAccess.open(slot_path(slot), FileAccess.READ)
	var content = f.get_var() if f else null
	if typeof(content) != TYPE_DICTIONARY or not content.has("meta"):
		return {}
	return content.meta


static func load_data(slot: String) -> Dictionary:
	if not FileAccess.file_exists(slot_path(slot)):
		return {}
	var f := FileAccess.open(slot_path(slot), FileAccess.READ)
	var content = f.get_var() if f else null
	if typeof(content) != TYPE_DICTIONARY or not content.has("data"):
		return {}
	return content.data


static func latest_slot() -> String:
	var best := ""
	var best_date := ""
	for s in SLOTS:
		var m := slot_meta(s)
		if not m.is_empty() and m.date > best_date:
			best_date = m.date
			best = s
	return best
