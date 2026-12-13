extends RefCounted
## The world map's place symbols: one flat shape per kind of place, in its group's colour (wine for your
## colony, red and terracotta for danger, gold for riches, indigo for water, grey for the rest) and outlined
## in parchment so it reads on any land. Shapes are in unit space (y down, about 0.6 out from the centre)
## and scaled to the marker; markers too small for a clear shape become plain dots.

const PAPER := Color(0.93, 0.87, 0.70)
const WINE := Color("72243E")
const RED := Color("8E1F14")
const TERRACOTTA := Color("993C1D")
const GOLD := Color("BA7517")
const INDIGO := Color("0C447C")
const LEAF := Color("3B6D11")
const STONE := Color("5F5E5A")
const STONE_DARK := Color("2C2C2A")
const EYE := Color(0.06, 0.05, 0.05)
const COLOURS := {
	"player": WINE, "spawn": WINE, "queen": WINE, "outpost": WINE, "rival": RED, "mound": TERRACOTTA,
	"boss": TERRACOTTA, "relic": GOLD, "farm": GOLD, "cabin": STONE, "lake": INDIGO, "waterfall": INDIGO, "raft": LEAF,
}
const SCALE := 1.45      # a symbol's size relative to its marker's radius
const HALO := 1.6        # width of the parchment outline, in pixels
const DOT_BELOW := 7.5   # markers with a smaller radius are drawn as plain dots
const CORNER := 0.45     # turns sharper than this (radians) get rounded off

# kind -> shapes, built on first use. Each shape is one of:
# ["fill", points, corners, colour] (a clear colour means the symbol's own), ["line", points, corners, width],
# and "cut" and "cutline" versions of those, which are cut back out in parchment.
static var _shapes := {}

## Draws the symbol for a place of `kind` on a marker of radius `r`, turned by `turn` (the player's arrow).
## A defeated colony is greyed and struck through.
static func draw(ci: CanvasItem, kind: String, at: Vector2, r: float, turn := 0.0, dead := false) -> void:
	var colour: Color = STONE.lerp(PAPER, 0.35) if dead else COLOURS.get(kind, STONE)
	var shapes := _shapes_for(kind)
	if kind == "player":
		ci.draw_circle(at, r * 1.7, Color(WINE, 0.2), true, -1.0, true)
	elif r < DOT_BELOW or shapes.is_empty():
		dot(ci, at, r, colour)
		return
	var width := maxf(1.6, r * 0.1725)
	_paint(ci, shapes, at, r * SCALE, turn, width, colour, true)
	if dead:
		_paint(ci, _shapes_for("slash"), at, r * SCALE * 0.85, 0.0, width, STONE_DARK, true)

## A dye stone: a drop of its dye. `parts` lists [colour, count] pairs, most common first; a group of mixed
## dyes is ringed with a slice of each colour.
static func draw_dye(ci: CanvasItem, at: Vector2, r: float, parts: Array) -> void:
	var main: Color = parts[0][0]
	var edge := main.darkened(0.6)
	var small := r < DOT_BELOW
	if parts.size() == 1:
		if small:
			dot(ci, at, r, main, edge)
		else:
			_paint(ci, _shapes_for("dye"), at, r * SCALE, 0.0, 1.0, main, true, edge)
		return
	var ring := r * 0.62 + 2.6 if small else r
	ci.draw_circle(at, ring + HALO, PAPER, true, -1.0, true)
	var total := 0.0
	for part: Array in parts:
		total += float(part[1])
	var start := -PI * 0.5
	for part: Array in parts:
		var sweep := TAU * float(part[1]) / total
		ci.draw_arc(at, ring - 1.1, start, start + sweep, maxi(3, ceili(sweep * 6.0)), part[0], 2.2, true)
		start += sweep
	if small:
		ci.draw_circle(at, r * 0.62, main, true, -1.0, true)
		ci.draw_arc(at, r * 0.62, 0.0, TAU, 24, edge, 1.0, true)
	else:
		_paint(ci, _shapes_for("dye"), at, (ring - 2.6) / 0.6, 0.0, 1.0, main, false, edge)

## A plain dot in `colour`, for markers too small for a symbol.
static func dot(ci: CanvasItem, at: Vector2, r: float, colour: Color, edge := Color(0, 0, 0, 0)) -> void:
	ci.draw_circle(at, r * 0.62 + HALO, PAPER, true, -1.0, true)
	ci.draw_circle(at, r * 0.62, colour, true, -1.0, true)
	if edge.a > 0.0:
		ci.draw_arc(at, r * 0.62, 0.0, TAU, 24, edge, 1.0, true)

# Parchment under every part first, then the ink, with any cuts taken back out of it in order.
# `edge`, if set, outlines filled shapes (light dyes would vanish on the parchment without it).
static func _paint(ci: CanvasItem, shapes: Array, at: Vector2, s: float, turn: float, width: float, colour: Color, halo: bool, edge := Color(0, 0, 0, 0)) -> void:
	if halo:
		for shape: Array in shapes:
			match shape[0]:
				"fill":
					var points := _place(shape[1], at, s, turn)
					ci.draw_colored_polygon(points, PAPER)
					_round_line(ci, _loop(points), _place(shape[2], at, s, turn), PAPER, HALO * 2.0)
				"line":
					_round_line(ci, _place(shape[1], at, s, turn), _place(shape[2], at, s, turn), PAPER, width * float(shape[3]) + HALO * 2.0)
	for shape: Array in shapes:
		var type: String = shape[0]
		var ink := PAPER if type.begins_with("cut") else colour
		if type == "fill" and Color(shape[3]).a > 0.0:
			ink = shape[3]
		match type:
			"fill", "cut":
				var points := _place(shape[1], at, s, turn)
				ci.draw_colored_polygon(points, ink)
				# A thin line round the edge smooths the polygon's stepped outline.
				ci.draw_polyline(_loop(points), edge if type == "fill" and edge.a > 0.0 else ink, 1.0, true)
			"line", "cutline":
				_round_line(ci, _place(shape[1], at, s, turn), _place(shape[2], at, s, turn), ink, width * float(shape[3]))

# The canvas draws flat line ends and pinched corners, so round discs are added at both.
static func _round_line(ci: CanvasItem, points: PackedVector2Array, corners: PackedVector2Array, colour: Color, width: float) -> void:
	ci.draw_polyline(points, colour, width, true)
	for corner in corners:
		ci.draw_circle(corner, width * 0.5, colour, true, -1.0, true)

static func _place(points: PackedVector2Array, at: Vector2, s: float, turn: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(points.size())
	for i in points.size():
		out[i] = at + points[i].rotated(turn) * s
	return out

static func _loop(points: PackedVector2Array) -> PackedVector2Array:
	var out := points.duplicate()
	out.append(points[0])
	return out

static func _shapes_for(kind: String) -> Array:
	if _shapes.is_empty():
		_build()
	return _shapes.get(kind, [])

static func _fill(points: PackedVector2Array, colour := Color(0, 0, 0, 0)) -> Array:
	return ["fill", points, _corners(points, true), colour]

static func _line(points: PackedVector2Array, width := 1.0, cut := false) -> Array:
	return ["cutline" if cut else "line", points, _corners(points, false), width]

# Where a shape turns sharply, plus both ends of an open line: the points that need rounding off.
static func _corners(points: PackedVector2Array, closed: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := points.size()
	for i in n:
		if not closed and (i == 0 or i == n - 1):
			out.append(points[i])
		elif absf((points[i] - points[(i + n - 1) % n]).angle_to(points[(i + 1) % n] - points[i])) > CORNER:
			out.append(points[i])
	return out

# A pointed leaf from `a` to `b`, `half_width` wide at its middle.
static func _leaf(a: Vector2, b: Vector2, half_width: float, steps := 8) -> PackedVector2Array:
	var side := (b - a).orthogonal().normalized() * half_width
	var out := PackedVector2Array()
	for i in steps + 1:
		var t := float(i) / steps
		out.append(a.lerp(b, t) + side * sin(PI * t))
	for i in range(steps - 1, 0, -1):
		var t := float(i) / steps
		out.append(a.lerp(b, t) - side * sin(PI * t))
	return out

static func _mirror(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(Vector2(-p.x, p.y))
	return out

static func _build() -> void:
	# You: an arrow pointing the way you face, with an ant's antennae and black eyes set into the sides of its
	# head, bulging a little past its outline as an ant's do.
	var antenna := PackedVector2Array()
	for i in 7:
		var t := float(i) / 6.0
		antenna.append(Vector2(0.07, -0.44) * (1.0 - t) * (1.0 - t) + Vector2(0.33, -0.56) * 2.0 * (1.0 - t) * t + Vector2(0.37, -0.88) * t * t)
	var edge := Vector2(0.46, 1.12)   # the arrow's right side, from its tip back to its wing
	var along := edge.normalized()
	var eye_at := Vector2(0, -0.62) + edge * 0.39 - along.orthogonal() * 0.03
	var eye := PackedVector2Array()
	for i in 16:
		var a := TAU * float(i) / 16.0
		eye.append(eye_at + along * cos(a) * 0.13 + along.orthogonal() * sin(a) * 0.085)
	_shapes["player"] = [
		_fill(PackedVector2Array([Vector2(0, -0.62), Vector2(0.46, 0.5), Vector2(0, 0.26), Vector2(-0.46, 0.5)])),
		_line(antenna, 0.65), _line(_mirror(antenna), 0.65), _fill(eye, EYE), _fill(_mirror(eye), EYE),
	]
	# Spawn Point: a heart, the Sankofa's.
	var heart := PackedVector2Array()
	for i in 40:
		var t := float(i) / 40.0 * TAU
		heart.append(Vector2(pow(sin(t), 3.0), -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)) / 16.0 - 0.159) * 0.55)
	_shapes["spawn"] = [_fill(heart)]
	_shapes["queen"] = [_fill(PackedVector2Array([Vector2(-0.46, 0.34), Vector2(-0.46, -0.24), Vector2(-0.23, 0), Vector2(0, -0.38), Vector2(0.23, 0), Vector2(0.46, -0.24), Vector2(0.46, 0.34)]))]
	# Your outposts and the red ants' nest: a fort.
	var fort := [
		_fill(PackedVector2Array([Vector2(-0.44, 0.44), Vector2(-0.44, -0.36), Vector2(-0.24, -0.36), Vector2(-0.24, -0.2), Vector2(-0.1, -0.2), Vector2(-0.1, -0.36),
			Vector2(0.1, -0.36), Vector2(0.1, -0.2), Vector2(0.24, -0.2), Vector2(0.24, -0.36), Vector2(0.44, -0.36), Vector2(0.44, 0.44)])),
		["cut", PackedVector2Array([Vector2(-0.1, 0.44), Vector2(-0.1, 0.18), Vector2(0, 0.1), Vector2(0.1, 0.18), Vector2(0.1, 0.44)])],
	]
	_shapes["outpost"] = fort
	_shapes["rival"] = fort
	_shapes["mound"] = [_fill(PackedVector2Array([Vector2(-0.46, 0.44), Vector2(-0.38, 0.2), Vector2(-0.33, 0.06), Vector2(-0.25, -0.1), Vector2(-0.17, -0.34), Vector2(-0.07, -0.5),
		Vector2(0.05, -0.52), Vector2(0.13, -0.42), Vector2(0.19, -0.22), Vector2(0.28, -0.06), Vector2(0.36, 0.14), Vector2(0.46, 0.44)]))]
	# Bosses: crossed swords, the Akofena's.
	_shapes["boss"] = [
		_line(PackedVector2Array([Vector2(-0.44, 0.44), Vector2(0.44, -0.44)])), _line(PackedVector2Array([Vector2(0.44, 0.44), Vector2(-0.44, -0.44)])),
		_line(PackedVector2Array([Vector2(-0.346, 0.134), Vector2(-0.134, 0.346)])), _line(PackedVector2Array([Vector2(0.346, 0.134), Vector2(0.134, 0.346)])),
	]
	var star := PackedVector2Array()
	for k in 8:
		star.append(Vector2.UP.rotated(float(k) * PI / 4.0) * (0.6 if k % 2 == 0 else 0.2))
	_shapes["relic"] = [_fill(star)]
	_shapes["farm"] = [_line(PackedVector2Array([Vector2(0, 0.5), Vector2(0, -0.08)])), _fill(_leaf(Vector2(0, 0.08), Vector2(-0.44, -0.2), 0.13)), _fill(_leaf(Vector2(0, -0.08), Vector2(0.42, -0.5), 0.14))]
	_shapes["cabin"] = [_line(PackedVector2Array([Vector2(-0.4, 0.42), Vector2(-0.4, -0.04), Vector2(0, -0.44), Vector2(0.4, -0.04), Vector2(0.4, 0.42), Vector2(-0.4, 0.42)]))]
	# Water: waves lying down for lakes, falling for waterfalls.
	_shapes["lake"] = []
	for y in [-0.15, 0.17]:
		var wave := PackedVector2Array()
		for i in 13:
			var u := float(i) / 12.0
			wave.append(Vector2(-0.48 + 0.96 * u, y - 0.08 * sin(u * TAU * 1.5)))
		_shapes["lake"].append(_line(wave))
	_shapes["waterfall"] = []
	for x in [-0.24, 0.0, 0.24]:
		var fall := PackedVector2Array()
		for i in 11:
			var u := float(i) / 10.0
			fall.append(Vector2(x + 0.06 * sin(u * TAU * 1.25), -0.45 + 0.9 * u))
		_shapes["waterfall"].append(_line(fall))
	_shapes["raft"] = [_fill(_leaf(Vector2(-0.44, 0.44), Vector2(0.44, -0.44), 0.27)), _line(PackedVector2Array([Vector2(-0.36, 0.36), Vector2(0.34, -0.34)]), 0.55, true)]
	var drop := PackedVector2Array([Vector2(0, -0.58)])
	for i in 13:
		var a := deg_to_rad(-28.0 + 236.0 * float(i) / 12.0)
		drop.append(Vector2(cos(a), sin(a)) * 0.33 + Vector2(0, 0.12))
	_shapes["dye"] = [_fill(drop)]
	_shapes["slash"] = [_line(PackedVector2Array([Vector2(-0.52, 0.52), Vector2(0.52, -0.52)]))]
