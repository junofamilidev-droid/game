extends Control
## Graphique minimaliste : trésorerie (ligne) et résultat journalier (barres).

var cash: Array = []
var profit: Array = []
var window := 90

const LINE := Color("e0a458")
const GOOD := Color(0.42, 0.75, 0.55, 0.55)
const BAD := Color(0.88, 0.42, 0.42, 0.55)
const GRID := Color(1, 1, 1, 0.07)
const TEXT := Color("8a8f9c")


func set_data(cash_hist: Array, profit_hist: Array) -> void:
	cash = cash_hist.slice(maxi(0, cash_hist.size() - window))
	profit = profit_hist.slice(maxi(0, profit_hist.size() - window))
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var r := Rect2(Vector2(54, 8), size - Vector2(62, 26))
	if r.size.x <= 10 or r.size.y <= 10:
		return
	for i in range(5):
		var y := r.position.y + r.size.y * i / 4.0
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), GRID)
	if cash.size() < 2:
		draw_string(font, r.position + Vector2(8, r.size.y / 2), "Les données apparaîtront au fil des jours",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, TEXT)
		return

	var lo: float = cash.min()
	var hi: float = cash.max()
	lo = minf(lo, 0.0)
	if hi - lo < 1000.0:
		hi = lo + 1000.0
	var span := hi - lo
	var step := r.size.x / float(maxi(1, window - 1))

	# Barres de résultat (échelle propre, ancrées en bas).
	var pmax := 1.0
	for p in profit:
		pmax = maxf(pmax, absf(p))
	var base_y := r.end.y
	var bar_h := r.size.y * 0.25
	for i in range(profit.size()):
		var x := r.position.x + (i + (window - profit.size())) * step
		var h: float = profit[i] / pmax * bar_h
		var col := GOOD if profit[i] >= 0 else BAD
		draw_rect(Rect2(x - step * 0.35, base_y - absf(h), maxf(1.0, step * 0.7), absf(h)), col)

	# Ligne zéro.
	if lo < 0.0:
		var zy := r.end.y - (0.0 - lo) / span * r.size.y
		draw_line(Vector2(r.position.x, zy), Vector2(r.end.x, zy), Color(0.88, 0.42, 0.42, 0.5), 1.0)

	var pts := PackedVector2Array()
	var offset := window - cash.size()
	for i in range(cash.size()):
		var x := r.position.x + (i + offset) * step
		var y: float = r.end.y - (cash[i] - lo) / span * r.size.y
		pts.append(Vector2(x, y))
	draw_polyline(pts, LINE, 2.0, true)
	draw_circle(pts[pts.size() - 1], 3.5, LINE)

	draw_string(font, Vector2(0, r.position.y + 10), _short(hi), HORIZONTAL_ALIGNMENT_RIGHT, 48, 12, TEXT)
	draw_string(font, Vector2(0, r.end.y), _short(lo), HORIZONTAL_ALIGNMENT_RIGHT, 48, 12, TEXT)
	draw_string(font, Vector2(r.position.x, size.y - 2), "%d derniers jours" % window,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)


func _short(v: float) -> String:
	if absf(v) >= 1000.0:
		return "%.1fk" % (v / 1000.0)
	return str(int(v))
