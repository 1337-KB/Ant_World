extends RefCounted

const ATLAS := preload("res://terrain/map_engraving.svg")
const KINDS := ["player", "spawn", "queen", "mound", "rival", "lake", "waterfall", "pigment", "cabin", "farm", "boss", "relic", "outpost", "raft", "trees", "mountains"]

static func draw_icon(canvas: CanvasItem, kind: String, at: Vector2, radius: float, rotation: float = 0.0, tint: Color = Color.WHITE) -> void:
	var index := KINDS.find(kind)
	assert(index >= 0, "Unknown atlas illustration: " + kind)
	canvas.draw_set_transform(at, rotation)
	canvas.draw_texture_rect_region(ATLAS, Rect2(-Vector2.ONE * radius * 1.65, Vector2.ONE * radius * 3.3), Rect2(Vector2(index * 128, 0), Vector2(128, 128)), tint)
	canvas.draw_set_transform(Vector2.ZERO)

static func compass(canvas: CanvasItem, at: Vector2, radius: float, font: Font) -> void:
	var ink := Color(0.39, 0.28, 0.16, 0.85)
	canvas.draw_arc(at, radius, 0, TAU, 64, Color(ink, 0.5), 0.7, true)
	canvas.draw_arc(at, radius * 0.85, 0, TAU, 48, Color(ink, 0.35), 0.7, true)
	for i in 8:
		var direction := Vector2.UP.rotated(float(i) * TAU / 8.0)
		var length := radius * (1.2 if i % 2 == 0 else 0.85)
		var points := PackedVector2Array([at, at + direction * length, at + direction.rotated(PI * 0.5) * radius * 0.16, at])
		canvas.draw_colored_polygon(points, Color(0.56, 0.42, 0.23, 0.35))
		canvas.draw_polyline(points, ink, 0.8, true)
	canvas.draw_circle(at, 2.5, Color(0.80, 0.70, 0.51))
	canvas.draw_string(font, at + Vector2(-5, -radius * 1.45), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)

static func cartouche(canvas: CanvasItem, top_mid: Vector2, font: Font) -> void:
	var text := "THE COLONY ATLAS"
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var rect := Rect2(top_mid - Vector2(width * 0.5 + 15, 0), Vector2(width + 30, 32))
	canvas.draw_rect(rect, Color(0.89, 0.81, 0.63, 0.8))
	canvas.draw_rect(rect, Color(0.45, 0.32, 0.18, 0.8), false, 0.9)
	canvas.draw_rect(rect.grow(-3), Color(0.45, 0.32, 0.18, 0.5), false, 0.7)
	canvas.draw_string(font, top_mid + Vector2(-width * 0.5, 23), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.31, 0.22, 0.13))
