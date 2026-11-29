extends Node
## Son du jeu, entièrement synthétisé au démarrage (aucun fichier audio à fournir).
## Accessible en autoload sous le nom « Sfx ».

const Profile := preload("res://scripts/profile.gd")
const RATE := 22050

var _sounds := {}
var _players: Array = []
var _music: AudioStreamPlayer
var _next := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	_sounds.click = _wav(_tone([[1200.0, 0.03]], 0.25, 30.0))
	_sounds.coin = _wav(_tone([[988.0, 0.07], [1319.0, 0.16]], 0.3, 14.0))
	_sounds.success = _wav(_tone([[523.3, 0.09], [659.3, 0.09], [784.0, 0.09], [1046.5, 0.35]], 0.3, 6.0))
	_sounds.alert = _wav(_tone([[392.0, 0.12], [311.1, 0.25]], 0.3, 7.0, true))
	_sounds.event = _wav(_tone([[880.0, 0.6]], 0.25, 4.0))
	_sounds.page = _wav(_tone([[700.0, 0.025]], 0.15, 40.0))
	for i in range(6):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	_music.stream = _make_music()
	add_child(_music)
	apply_volumes()
	_music.play()


func play(name: String) -> void:
	if not _sounds.has(name):
		return
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _sounds[name]
	p.play()


func apply_volumes() -> void:
	_set_bus("Music", Profile.get_option("music", 0.5))
	_set_bus("SFX", Profile.get_option("sfx", 0.7))


func _set_bus(bus: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(idx, linear <= 0.001)


func _setup_buses() -> void:
	for bus in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")


# --- Synthèse ---------------------------------------------------------------
func _tone(notes: Array, volume: float, decay: float, square := false) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for n in notes:
		var freq: float = n[0]
		var count := int(n[1] * RATE)
		for i in range(count):
			var t := float(i) / RATE
			var v := sin(TAU * freq * t)
			if square:
				v = clampf(v * 3.0, -1.0, 1.0) * 0.6
			var attack := minf(1.0, t * 400.0)
			out.append(v * volume * attack * exp(-decay * t))
	return out


func _make_music() -> AudioStreamWAV:
	## Boucle douce de 16 secondes : arpèges sur une grille I–vi–IV–V et basse feutrée.
	var bpm := 120.0
	var beat := 60.0 / bpm
	var chords := [[261.6, 329.6, 392.0], [220.0, 261.6, 329.6], [174.6, 220.0, 261.6], [196.0, 246.9, 293.7]]
	var total := int(beat * 32 * RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)
	var step := beat / 2.0
	for bar in range(8):
		var chord: Array = chords[bar % 4]
		# Basse
		_add_note(buf, chord[0] / 2.0, bar * 4 * beat, beat * 4, 0.10, 1.2)
		# Arpège en croches
		var pattern := [0, 1, 2, 1, 0, 2, 1, 2]
		for k in range(8):
			var f: float = chord[pattern[k]] * (2.0 if k >= 4 and bar % 2 == 1 else 1.0)
			_add_note(buf, f, bar * 4 * beat + k * step, step * 1.8, 0.07, 5.0)
	return _wav(buf, true)


func _add_note(buf: PackedFloat32Array, freq: float, start: float, length: float, vol: float, decay: float) -> void:
	var s0 := int(start * RATE)
	var n := int(length * RATE)
	for i in range(n):
		var idx := (s0 + i) % buf.size()
		var t := float(i) / RATE
		var env := minf(1.0, t * 60.0) * exp(-decay * t)
		buf[idx] += (sin(TAU * freq * t) + 0.3 * sin(TAU * freq * 2.0 * t)) * vol * env


func _wav(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = samples.size()
	return w
