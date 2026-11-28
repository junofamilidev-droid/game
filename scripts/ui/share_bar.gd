extends Control
## Barre empilée de parts de marché : segments [{value, color, label}].

var segments: Array = []


func _init() -> void:
	custom_minimum_size = Vector2(80, 14)
	mouse_filter = Control.MOUSE_FILTER_PASS


func set_segments(segs: Array) -> void:
	segments = segs
	var parts: Array = []
	for s in segs:
		if s.get("label", "") != "":
			parts.append("%s : %d %%" % [s.label, int(round(s.value * 100))])
	tooltip_text = "\n".join(parts)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("2a2c34"))
	var x := 0.0
	for s in segments:
		var w: float = clampf(s.value, 0.0, 1.0) * size.x
		if w > 0.5:
			draw_rect(Rect2(x, 0, w, size.y), s.color)
			x += w
