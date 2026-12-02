class_name MapIcons
extends RefCounted
## Map tokens for the Spawn Point colony map: carved calabash stamps with Adinkra symbols.
## Every token is the same chewed-leaf shape (a mandible bite on one side), dyed by what it marks,
## with a stamped dashed border and the symbol cut into it. Icons never move.

# The token outline, one unit across from the centre. Sampled from the approved sketch path.
static var SHELL := PackedVector2Array([Vector2(-0.926, -0.185), Vector2(-0.903, -0.381), Vector2(-0.836, -0.552), Vector2(-0.733, -0.697), Vector2(-0.597, -0.815), Vector2(-0.436, -0.905), Vector2(-0.254, -0.966), Vector2(-0.058, -0.998), Vector2(0.148, -1.000), Vector2(0.346, -0.966), Vector2(0.521, -0.895), Vector2(0.672, -0.790), Vector2(0.796, -0.657), Vector2(0.893, -0.500), Vector2(0.961, -0.323), Vector2(0.997, -0.130), Vector2(1.000, 0.074), Vector2(0.940, 0.310), Vector2(0.838, 0.505), Vector2(0.704, 0.667), Vector2(0.630, 0.556), Vector2(0.556, 0.741), Vector2(0.481, 0.667), Vector2(0.322, 0.826), Vector2(0.147, 0.927), Vector2(-0.037, 0.963), Vector2(-0.199, 0.927), Vector2(-0.320, 0.826), Vector2(-0.407, 0.667), Vector2(-0.436, 0.557), Vector2(-0.500, 0.463), Vector2(-0.592, 0.396), Vector2(-0.701, 0.364), Vector2(-0.815, 0.370), Vector2(-0.877, 0.193), Vector2(-0.914, 0.016)])

# Dyes: [fill, rim, symbol ink].
static var WINE := [Color("72243E"), Color("4B1528"), Color("FBEAF0")]
static var TERRACOTTA := [Color("993C1D"), Color("4A1B0C"), Color("FCE9DF")]
static var GOLD := [Color("BA7517"), Color("633806"), Color("412402")]
static var INDIGO := [Color("0C447C"), Color("042C53"), Color("E6F1FB")]
static var LEAF := [Color("3B6D11"), Color("1E3A08"), Color("EAF3DE")]
static var STONE := [Color("5F5E5A"), Color("2C2C2A"), Color("F1EFE8")]
static var SEAL := Color("F4C0D1")

## A slight, fixed tilt for each place, so the stamps look pressed by hand.
static func tilt_for(p: Vector2) -> float:
	var h := absi(int(p.x * 0.37) * 73856093 ^ int(p.y * 0.37) * 19349663) % 13
	return deg_to_rad(float(h) - 6.0)

static func _xf(pts: PackedVector2Array, at: Vector2, r: float, rot: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(at + p.rotated(rot) * r)
	return out

static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	out.append(pts[0])
	return out

## The stamped token itself: dark rim, dyed face, dashed stamp border.
static func token(ci: CanvasItem, at: Vector2, r: float, dye: Array, rot: float) -> void:
	ci.draw_colored_polygon(_xf(SHELL, at, r * 1.12, rot), dye[1])
	ci.draw_colored_polygon(_xf(SHELL, at, r, rot), dye[0])
	var inner := _closed(_xf(SHELL, at, r * 0.8, rot))
	var ink: Color = dye[2]
	ink.a = 0.45
	for i in range(0, inner.size() - 1, 2):
		ci.draw_line(inner[i], inner[i + 1], ink, maxf(1.0, r * 0.06))

## A spiral from the centre outward, used by Sankofa and the ram's horns.
static func _spiral(c: Vector2, r0: float, turns: float, dir: float, start: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := int(18 * turns) + 2
	for i in n:
		var t := float(i) / float(n - 1)
		var a := start + dir * t * turns * TAU
		out.append(c + Vector2(cos(a), sin(a)) * r0 * (0.15 + 0.85 * t))
	return out

static func _line(ci: CanvasItem, pts: PackedVector2Array, at: Vector2, r: float, rot: float, ink: Color, w: float) -> void:
	ci.draw_polyline(_xf(pts, at, r, rot), ink, maxf(1.2, r * w), true)

# ---- Symbols. Each draws in unit space inside a token of radius r. ----

## Sankofa (heart form): go back and fetch it. The Spawn Point.
static func sankofa(ci: CanvasItem, at: Vector2, r: float, rot: float, ink: Color) -> void:
	var heart := PackedVector2Array()
	for i in 41:
		var t := PI + float(i) / 40.0 * TAU
		var x := pow(sin(t), 3.0)
		var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)) / 16.0
		heart.append(Vector2(x * 0.5, y * 0.5 + 0.06))
	_line(ci, heart, at, r, rot, ink, 0.09)
	_line(ci, _spiral(Vector2(-0.17, -0.12), 0.17, 1.2, 1.0, 0.0), at, r, rot, ink, 0.07)
	_line(ci, _spiral(Vector2(0.17, -0.12), 0.17, 1.2, -1.0, PI), at, r, rot, ink, 0.07)

## Adinkrahene: the chief of the symbols. Your queen.
static func adinkrahene(ci: CanvasItem, at: Vector2, r: float, rot: float, ink: Color) -> void:
	var w := maxf(1.2, r * 0.08)
	ci.draw_arc(at, r * 0.56, 0, TAU, 32, ink, w, true)
	ci.draw_arc(at, r * 0.36, 0, TAU, 28, ink, w, true)
	ci.draw_circle(at, r * 0.16, ink)

## Fihankra: the stepped walls of a compound. The colony home.
static func fihankra(ci: CanvasItem, at: Vector2, r: float, rot: float, ink: Color) -> void:
	var a := 0.55
	var b := 0.3
	var pts := PackedVector2Array([Vector2(-b, -a), Vector2(b, -a), Vector2(b, -b), Vector2(a, -b), Vector2(a, b), Vector2(b, b), Vector2(b, a), Vector2(-b, a), Vector2(-b, b), Vector2(-a, b), Vector2(-a, -b), Vector2(-b, -b), Vector2(-b, -a)])
	_line(ci, pts, at, r, rot, ink, 0.08)
	_line(ci, _closed(PackedVector2Array([Vector2(-0.14, -0.14), Vector2(0.14, -0.14), Vector2(0.14, 0.14), Vector2(-0.14, 0.14)])), at, r, rot, ink, 0.07)

## Dwennimmen: ram's horns, here as antennae pointing where you face. You.
static func dwennimmen(ci: CanvasItem, at: Vector2, r: float, face: Vector2, ink: Color) -> void:
	var rot := face.angle() + PI * 0.5   # unit space points up (-y) as "forward"
	var body := PackedVector2Array([Vector2(0, -0.2), Vector2(0.16, 0.05), Vector2(0.1, 0.42), Vector2(-0.1, 0.42), Vector2(-0.16, 0.05)])
	ci.draw_colored_polygon(_xf(body, at, r, rot), ink)
	# Each horn sweeps forward and out from the head, then curls back in.
	for s in [-1.0, 1.0]:
		var horn := PackedVector2Array([Vector2(0.05 * s, -0.2), Vector2(0.15 * s, -0.48), Vector2(0.36 * s, -0.62)])
		var curl := _spiral(Vector2(0.42 * s, -0.48), 0.16, 0.85, s, -PI * 0.6 if s > 0 else -PI * 0.4)
		curl.reverse()
		horn.append_array(curl)
		_line(ci, horn, at, r, rot, ink, 0.08)

## Akoben: the war horn. Termite mounds.
static func akoben(ci: CanvasItem, at: Vector2, r: float, rot: float, ink: Color) -> void:
	for k in 3:
		var e := PackedVector2Array()
		var rx := 0.58 - 0.17 * k
		var ry := 0.36 - 0.11 * k
		for i in 33:
			var a := float(i) / 32.0 * TAU
			e.append(Vector2(cos(a) * rx, sin(a) * ry + 0.08))
		if k == 2:
			ci.draw_colored_polygon(_xf(e, at, r, rot), ink)
		else:
			_line(ci, e, at, r, rot, ink, 0.07)
	# The mouthpiece.
	_line(ci, PackedVector2Array([Vector2(-0.16, -0.38), Vector2(0.16, -0.38), Vector2(0.16, -0.56), Vector2(-0.16, -0.56), Vector2(-0.16, -0.38)]), at, r, rot, ink, 0.07)

## A crack across a token, for a mound whose colony is finished.
static func crack(ci: CanvasItem, at: Vector2, r: float, rot: float, ink: Color) -> void:
	_line(ci, PackedVector2Array([Vector2(-0.7, -0.5), Vector2(-0.25, -0.1), Vector2(-0.35, 0.1), Vector2(0.15, 0.35), Vector2(0.1, 0.5), Vector2(0.6, 0.75)]), at, r, rot, ink, 0.09)

## Akofena: the crossed swords of courage. Bosses.
static func akofena(ci: CanvasItem, at: Vector2, r: float, rot: float, ink: Color) -> void:
	for s in [-1.0, 1.0]:
		_line(ci, PackedVector2Array([Vector2(-0.5 * s, 0.5), Vector2(0.42 * s, -0.42)]), at, r, rot, ink, 0.1)
		# Curled pommel at the hilt end, and the guard across the blade.
		_line(ci, _spiral(Vector2(-0.5 * s, 0.5), 0.14, 1.0, s, PI * 0.25), at, r, rot, ink, 0.06)
		var g := Vector2(-0.28 * s, 0.28)
		_line(ci, PackedVector2Array([g + Vector2(-0.12, -0.12 * s), g + Vector2(0.12, 0.12 * s)]), at, r, rot, ink, 0.08)

## Nyansapo: the wisdom knot. Biome relics.
static func nyansapo(ci: CanvasItem, at: Vector2, r: float, rot: float, ink: Color) -> void:
	var w := maxf(1.2, r * 0.07)
	for k in 4:
		var o := Vector2(0.22, 0).rotated(rot + float(k) * PI * 0.5)
		ci.draw_arc(at + o * r, r * 0.24, 0, TAU, 20, ink, w, true)
	ci.draw_circle(at, r * 0.07, ink)

## Bese saka: a bunch of cola nuts, plenty. Corn fields.
static func bese_saka(ci: CanvasItem, at: Vector2, r: float, rot: float, ink: Color) -> void:
	for k in 4:
		var e := PackedVector2Array()
		for i in 21:
			var a := float(i) / 20.0 * TAU
			e.append(Vector2(0.38 + cos(a) * 0.17, sin(a) * 0.12))
		var turned := PackedVector2Array()
		for p in e:
			turned.append(p.rotated(float(k) * PI * 0.5))
		ci.draw_colored_polygon(_xf(turned, at, r, rot), ink)
	ci.draw_arc(at, r * 0.13, 0, TAU, 16, ink, maxf(1.2, r * 0.07), true)

## Aya: the fern, endurance. Leaf rafts.
static func aya(ci: CanvasItem, at: Vector2, r: float, rot: float, ink: Color) -> void:
	_line(ci, PackedVector2Array([Vector2(0, 0.6), Vector2(0, -0.6)]), at, r, rot, ink, 0.08)
	for k in 4:
		var y := 0.42 - float(k) * 0.28
		var span := 0.46 - float(k) * 0.08
		_line(ci, PackedVector2Array([Vector2(-span, y - 0.18), Vector2(0, y), Vector2(span, y - 0.18)]), at, r, rot, ink, 0.07)

## Mframadan: the wind-resistant house. Cabins.
static func mframadan(ci: CanvasItem, at: Vector2, r: float, rot: float, ink: Color) -> void:
	_line(ci, PackedVector2Array([Vector2(-0.5, 0.5), Vector2(-0.5, -0.1), Vector2(0, -0.55), Vector2(0.5, -0.1), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]), at, r, rot, ink, 0.08)
	_line(ci, PackedVector2Array([Vector2(-0.3, 0.5), Vector2(-0.3, 0.1), Vector2(-0.1, 0.1), Vector2(-0.1, -0.08), Vector2(0.1, -0.08), Vector2(0.1, 0.1), Vector2(0.3, 0.1), Vector2(0.3, 0.5)]), at, r, rot, ink, 0.06)

## Carved ripples. Lakes.
static func ripples(ci: CanvasItem, at: Vector2, r: float, rot: float, ink: Color) -> void:
	for k in 3:
		var y := -0.32 + float(k) * 0.32
		var wave := PackedVector2Array()
		for i in 17:
			var x := -0.55 + float(i) / 16.0 * 1.1
			wave.append(Vector2(x, y + sin(x * 9.0) * 0.08))
		_line(ci, wave, at, r, rot, ink, 0.08)

## Carved steps with water falling over them. Waterfalls.
static func falls(ci: CanvasItem, at: Vector2, r: float, rot: float, ink: Color) -> void:
	_line(ci, PackedVector2Array([Vector2(-0.55, -0.45), Vector2(-0.15, -0.45), Vector2(-0.15, 0.0), Vector2(0.25, 0.0), Vector2(0.25, 0.45), Vector2(0.6, 0.45)]), at, r, rot, ink, 0.08)
	for x in [-0.05, 0.08]:
		_line(ci, PackedVector2Array([Vector2(x, -0.4), Vector2(x + 0.05, -0.05)]), at, r, rot, ink, 0.05)
	for x in [0.35, 0.48]:
		_line(ci, PackedVector2Array([Vector2(x, 0.05), Vector2(x + 0.05, 0.4)]), at, r, rot, ink, 0.05)

## The small Sankofa seal pressed into the corner of the colony's own tokens.
static func seal(ci: CanvasItem, at: Vector2, r: float) -> void:
	var c := at + Vector2(r * 0.78, -r * 0.78)
	ci.draw_circle(c, r * 0.3, WINE[1])
	ci.draw_circle(c, r * 0.24, SEAL)
	var heart := PackedVector2Array()
	for i in 21:
		var t := PI + float(i) / 20.0 * TAU
		heart.append(Vector2(pow(sin(t), 3.0), -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)) / 16.0) * 0.13 + Vector2(0, 0.02))
	ci.draw_polyline(_xf(heart, c, r, 0.0), WINE[1], maxf(1.0, r * 0.05), true)

## Nkyinkyim compass: the twisting path, pointing north.
static func compass(ci: CanvasItem, at: Vector2, r: float, font: Font) -> void:
	token(ci, at, r, WINE, 0.0)
	var zig := PackedVector2Array([Vector2(0, 0.62), Vector2(-0.2, 0.42), Vector2(0.2, 0.18), Vector2(-0.2, -0.06), Vector2(0.2, -0.3), Vector2(0, -0.5)])
	_line(ci, zig, at, r, 0.0, WINE[2], 0.07)
	ci.draw_colored_polygon(_xf(PackedVector2Array([Vector2(0, -0.72), Vector2(0.14, -0.46), Vector2(-0.14, -0.46)]), at, r, 0.0), WINE[2])
	ci.draw_string(font, at + Vector2(-r * 0.2, -r * 1.25), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, int(r * 0.7), Color(0.98, 0.92, 0.94))

## The colony's title cartouche: a wine plaque with the name between two Sankofa hearts.
static func cartouche(ci: CanvasItem, top_mid: Vector2, text: String, font: Font, fs: int) -> void:
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w := tw + fs * 3.6
	var h := fs * 1.7
	var r := Rect2(top_mid - Vector2(w * 0.5, 0), Vector2(w, h))
	var cut := h * 0.3
	var plaque := PackedVector2Array([r.position + Vector2(cut, 0), r.position + Vector2(w - cut, 0), r.position + Vector2(w, cut), r.position + Vector2(w, h - cut), r.position + Vector2(w - cut, h), r.position + Vector2(cut, h), r.position + Vector2(0, h - cut), r.position + Vector2(0, cut)])
	ci.draw_colored_polygon(_xf(plaque, Vector2.ZERO, 1.0, 0.0), WINE[1])
	var inner := PackedVector2Array()
	var c := r.get_center()
	for p in plaque:
		inner.append(c + (p - c) * Vector2((w - 6.0) / w, (h - 6.0) / h))
	ci.draw_colored_polygon(inner, WINE[0])
	var dash := _closed(inner)
	var dc: Color = WINE[2]
	dc.a = 0.5
	ci.draw_polyline(dash, dc, 1.0, true)
	ci.draw_string(font, Vector2(c.x - tw * 0.5, r.position.y + h * 0.5 + fs * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, WINE[2])
	for s in [-1.0, 1.0]:
		sankofa(ci, Vector2(c.x + s * (tw * 0.5 + fs * 0.95), c.y), fs * 0.62, 0.0, SEAL)
