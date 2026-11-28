extends Control
## Graphique minimaliste : une série en ligne et, en option, des barres positives/négatives.

var line: Array = []
var bars: Array = []
var window := 120
var percent := false
var line_color := Color("e0a458")
var caption := ""

const GOOD := Color(0.42, 0.75, 0.55, 0.5)
const BAD := Color(0.88, 0.42, 0.42, 0.5)
const GRID := Color(1, 1, 1, 0.07)
const TEXT := Color("8a8f9c")


func set_data(line_data: Array, bar_data: Array = []) -> void:
	line = line_data.slice(maxi(0, line_data.size() - window))
	bars = bar_data.slice(maxi(0, bar_data.size() - window))
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var r := Rect2(Vector2(50, 18), size - Vector2(58, 34))
	if r.size.x <= 10 or r.size.y <= 10:
		return
	draw_string(font, Vector2(r.position.x, 12), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
	for i in range(5):
		var y := r.position.y + r.size.y * i / 4.0
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), GRID)
	if line.size() < 2:
		draw_string(font, r.position + Vector2(8, r.size.y / 2), "Les données apparaîtront au fil des jours",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, TEXT)
		return

	var lo: float = minf(line.min(), 0.0)
	var hi: float = line.max()
	if percent:
		lo = 0.0
		hi = maxf(hi * 1.15, 0.1)
	elif hi - lo < 1000.0:
		hi = lo + 1000.0
	var span := hi - lo
	var step := r.size.x / float(maxi(1, window - 1))

	if bars.size() > 0:
		var pmax := 1.0
		for p in bars:
			pmax = maxf(pmax, absf(p))
		for i in range(bars.size()):
			var x := r.position.x + (i + window - bars.size()) * step
			var h: float = bars[i] / pmax * r.size.y * 0.25
			draw_rect(Rect2(x - step * 0.35, r.end.y - absf(h), maxf(1.0, step * 0.7), absf(h)),
				GOOD if bars[i] >= 0 else BAD)

	if lo < 0.0:
		var zy := r.end.y - (0.0 - lo) / span * r.size.y
		draw_line(Vector2(r.position.x, zy), Vector2(r.end.x, zy), Color(0.88, 0.42, 0.42, 0.5))

	var pts := PackedVector2Array()
	var offset := window - line.size()
	for i in range(line.size()):
		var x := r.position.x + (i + offset) * step
		var y: float = r.end.y - (line[i] - lo) / span * r.size.y
		pts.append(Vector2(x, y))
	draw_polyline(pts, line_color, 2.0, true)
	draw_circle(pts[pts.size() - 1], 3.5, line_color)

	draw_string(font, Vector2(0, r.position.y + 10), _fmt(hi), HORIZONTAL_ALIGNMENT_RIGHT, 44, 12, TEXT)
	draw_string(font, Vector2(0, r.end.y), _fmt(lo), HORIZONTAL_ALIGNMENT_RIGHT, 44, 12, TEXT)
	draw_string(font, Vector2(r.position.x, size.y - 2), "%d derniers jours" % window,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)


func _fmt(v: float) -> String:
	if percent:
		return "%d %%" % int(round(v * 100))
	if absf(v) >= 1000000.0:
		return "%.1fM" % (v / 1000000.0)
	if absf(v) >= 1000.0:
		return "%.0fk" % (v / 1000.0)
	return str(int(v))
