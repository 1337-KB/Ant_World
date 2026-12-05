extends Control

# The hotbar as a radial menu. Hold Alt and a ring of your 9 slots opens round the middle of the screen;
# the game keeps running and you can still walk, only the camera holds still. Move the mouse toward a
# slot and let go of Alt to hold it. The middle of the ring is empty hands. Shift + mouse wheel still steps through the slots and the number keys still jump
# straight to one; either way the ring shows for a moment so you can see where you are. The rest of the
# time nothing is on screen.
#
# While you are painting (Shift+P, painting.gd) the same ring holds your dye colours instead: the middle is
# no dye, the inner ring is each pigment alone, and the outer ring is every pair, each pair sitting between
# the two pigments it is made from. The number keys still put pigments in the mix or take them out.
# Colours you lack a pigment for are dimmed.

const Art := preload("res://ui/parchment_art.gd")
const SETTLE := 0.04      # within this much of a slot it counts as settled
const PEEK_TIME := 1.1    # how long the ring shows after a scroll or number key
const OPEN_KEY := KEY_ALT

const LIGHT := Color(0.96, 0.93, 0.86)
const PICKED := Color(0.96, 0.88, 0.7)

var crafting               # ui/crafting.gd
var paint                  # managers/painting.gd, set by main.gd: while it is on, the ring shows colours
var p_pos := 0.0           # colour number in the pot (ring index = colour number, 0 = no dye)
var p_target := 0
var swatch_names := {}     # colour number -> "purple + yellow"
var pos := 0.0             # ring index held: 0 = empty hands, 1.. = slots
var target := 0
var font: Font
var small_font: Font

var open := false          # held open with Alt
var peek := 0.0            # seconds left of the short look after a scroll or number key
var shown := 0.0           # 0..1, eased toward open or peek
var aim := Vector2.ZERO    # where the mouse points inside the ring, in pixels from its centre
var aimed := false         # the mouse moved since the ring opened or the choice last changed another way
var outer_ids: Array = []  # the colour pairs round the outer paint ring, in order
var outer_start := 0.0     # the angle the first pair's wedge starts at

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	font = Art.font(Art.CAVEAT, 700)
	small_font = Art.font(Art.LORA)
	place_pairs()

func ring_size() -> int:
	return crafting.SLOT_COUNT + 1

static func ring_of(slot: int) -> int:
	return slot + 1

func slot_of(ring: int) -> int:
	return posmod(ring, ring_size()) - 1   # -1 is empty hands

func painting() -> bool:
	return paint != null and paint.on

# Shift + wheel: one slot along.
func spin(dir: int) -> void:
	if painting():
		p_target += dir
		p_pos = float(p_target)
	else:
		target += dir
		pos = float(target)
	changed_elsewhere()

func go_to_slot(slot: int) -> void:
	target = ring_of(slot)
	pos = float(target)
	changed_elsewhere()

func changed_elsewhere() -> void:
	aimed = false
	aim = Vector2.ZERO
	if not open:
		peek = PEEK_TIME

func settled() -> bool:
	return absf(pos - float(target)) < SETTLE

# ---------- Opening and choosing ----------

func open_ring() -> void:
	if open or not visible or crafting == null or crafting.is_open:
		return
	open = true
	aim = Vector2.ZERO
	aimed = false
	peek = 0.0
	if crafting.ant != null:
		crafting.ant.look_locked = true

func close_ring(choose: bool) -> void:
	if not open:
		return
	open = false
	if crafting.ant != null:
		crafting.ant.look_locked = false
	if choose and aimed:
		var pick := aimed_index()
		if painting():
			p_target = pick
			p_pos = float(pick)
		else:
			target = pick
			pos = float(pick)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_EXIT_TREE:
		close_ring(false)

func _input(event: InputEvent) -> void:
	if not open:
		return
	if event is InputEventMouseMotion:
		aim += event.relative * 0.8
		var lim: float = radii()[2] * 1.05
		if aim.length() > lim:
			aim = aim.normalized() * lim
		if aim.length() > radii()[0] * 0.5:
			aimed = true
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.keycode == OPEN_KEY and not event.pressed:
		close_ring(true)

# Inner radius, middle radius (paint only) and outer radius of the ring, from the screen height.
func radii() -> Array:
	var h := get_viewport_rect().size.y
	if painting():
		return [h * 0.085, h * 0.19, h * 0.3]
	return [h * 0.13, h * 0.13, h * 0.3]

# The ring index (items) or colour number (paint) the mouse is pointing at.
func aimed_index() -> int:
	var rr := radii()
	var d := aim.length()
	if d < rr[0]:
		return 0
	var ang := fposmod(rad_to_deg(aim.angle()) + 90.0, 360.0)   # 0 at the top, clockwise
	if not painting():
		return 1 + int(fposmod(ang + 20.0, 360.0) / 40.0) % crafting.SLOT_COUNT
	var n := Pigments.KINDS.size()
	if d < rr[1]:
		var span := 360.0 / n
		return 1 + int(fposmod(ang + span * 0.5, 360.0) / span) % n
	var span2 := 360.0 / outer_ids.size()
	return outer_ids[int(fposmod(ang - outer_start, 360.0) / span2) % outer_ids.size()]

# Where each pigment sits on the inner ring, 0 at the top, clockwise.
static func pigment_angle(i: int) -> float:
	return 360.0 * float(i) / Pigments.KINDS.size()

# Orders the pairs round the outer ring so each sits between its two pigments.
func place_pairs() -> void:
	var n := Pigments.KINDS.size()
	var means := []
	for i in n:
		for j in range(i + 1, n):
			var a := deg_to_rad(pigment_angle(i))
			var b := deg_to_rad(pigment_angle(j))
			var m := fposmod(rad_to_deg(atan2(sin(a) + sin(b), cos(a) + cos(b))), 360.0)
			if j - i == n / 2.0 or absf(sin(a) + sin(b)) + absf(cos(a) + cos(b)) < 0.001:
				m = fposmod(pigment_angle(i) + 90.0, 360.0)
			means.append([m, Pigments.pair_id(i, j)])
	means.sort_custom(func(x, y): return x[0] < y[0])
	outer_ids.clear()
	var span := 360.0 / means.size()
	var sx := 0.0
	var sy := 0.0
	for k in means.size():
		outer_ids.append(means[k][1])
		var off := deg_to_rad(float(means[k][0]) - span * (float(k) + 0.5))
		sx += cos(off)
		sy += sin(off)
	outer_start = fposmod(rad_to_deg(atan2(sy, sx)), 360.0)

func _process(delta: float) -> void:
	if crafting == null:
		return
	if open and (not visible or crafting.is_open or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED):
		close_ring(false)
	elif open and not Settings.held(OPEN_KEY):
		close_ring(true)
	peek = maxf(peek - delta, 0.0)
	var want := 1.0 if open else (0.8 if peek > 0.0 else 0.0)
	shown = move_toward(shown, want, delta * (9.0 if want > shown else 4.0))
	if painting():
		follow_paint()
	queue_redraw()

# ---------- The colour wheel ----------

const COLOURS := 29        # colour numbers 0 (no dye) to 28 (see pigments.gd)

# The pigments in colour number id.
static func mix_of(id: int) -> Array:
	var kinds: Array = Pigments.KINDS
	if id <= 0:
		return []
	if id <= kinds.size():
		return [kinds[id - 1]]
	for i in kinds.size():
		for j in range(i + 1, kinds.size()):
			if Pigments.pair_id(i, j) == id:
				return [kinds[i], kinds[j]]
	return []

# Keeps the pot and the wheel in step: when the wheel settles, its colour goes in the pot; when the number
# keys change the pot, the wheel turns to that colour.
var last_mix_id := -1
func follow_paint() -> void:
	var have := Pigments.mix_id(paint.mix)
	if have != last_mix_id:
		# The mix changed (a number key): turn to it.
		last_mix_id = have
		var cur := posmod(p_target, COLOURS)
		var d := have - cur
		if d > COLOURS / 2:
			d -= COLOURS
		elif d < -COLOURS / 2:
			d += COLOURS
		p_target += d
		p_pos = float(p_target)
		if last_mix_id >= 0:
			changed_elsewhere()
		return
	if absf(p_pos - float(p_target)) < SETTLE:
		var at := posmod(p_target, COLOURS)
		if at != have:
			paint.mix = mix_of(at)
			last_mix_id = at

func swatch_name(id: int) -> String:
	if id <= 0:
		return "No dye"
	if not swatch_names.has(id):
		var names: Array = []
		for k in mix_of(id):
			names.append(Pigments.COLOUR_NAMES[k])
		var t := " + ".join(names)
		swatch_names[id] = t.substr(0, 1).to_upper() + t.substr(1)
	return swatch_names[id]

# How many pots' worth of this colour you could mix: the fewest of any pigment in it.
func pigment_count(id: int) -> int:
	var n := 1 << 30
	for k in mix_of(id):
		n = mini(n, int(crafting.ant.inventory[k]))
	return 0 if n == 1 << 30 else n

# ---------- Drawing ----------

func wedge(c: Vector2, r0: float, r1: float, a0: float, a1: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := maxi(4, int((a1 - a0) / 3.0))
	for i in n + 1:
		var a := deg_to_rad(a0 + (a1 - a0) * float(i) / n - 90.0)
		pts.append(c + Vector2(cos(a), sin(a)) * r1)
	for i in range(n, -1, -1):
		var a := deg_to_rad(a0 + (a1 - a0) * float(i) / n - 90.0)
		pts.append(c + Vector2(cos(a), sin(a)) * r0)
	return pts

func outline(pts: PackedVector2Array, col: Color, w: float) -> void:
	var loop := pts.duplicate()
	loop.append(pts[0])
	draw_polyline(loop, col, w, true)

func at_angle(c: Vector2, deg: float, r: float) -> Vector2:
	var a := deg_to_rad(deg - 90.0)
	return c + Vector2(cos(a), sin(a)) * r

# The choice to show as picked: where the mouse points, or else what you hold.
func shown_choice() -> int:
	if open and aimed:
		return aimed_index()
	return posmod(p_target, COLOURS) if painting() else posmod(target, ring_size())

func _draw() -> void:
	if crafting == null or shown <= 0.01:
		return
	var view := get_viewport_rect().size
	var c := view * 0.5
	var k := ease(shown, 0.6)
	var dim := k if open else 0.0
	if dim > 0.0:
		draw_rect(Rect2(Vector2.ZERO, view), Color(0, 0, 0, 0.32 * dim))
	draw_set_transform(c, 0.0, Vector2.ONE * lerpf(0.92, 1.0, k))
	if painting():
		draw_paint_ring(Vector2.ZERO, k)
	else:
		draw_item_ring(Vector2.ZERO, k)
	if open and aimed:
		draw_circle(aim, 3.0, Color(LIGHT, 0.7 * k))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func draw_name(c: Vector2, r1: float, text: String, k: float, faint: bool) -> void:
	var fs := 30
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := c + Vector2(-w * 0.5, -r1 - 18.0)
	var a := k * (0.6 if faint else 1.0)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0, 0, 0, 0.55 * a))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(LIGHT, a))

func draw_count(p: Vector2, n: int, k: float) -> void:
	var s := "x%d" % n
	draw_string_outline(small_font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0, 0.6 * k))
	draw_string(small_font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(LIGHT, k))

func draw_item_ring(c: Vector2, k: float) -> void:
	var rr := radii()
	var r0: float = rr[0]
	var r1: float = rr[2]
	var pick := shown_choice()
	var n: int = crafting.SLOT_COUNT
	for i in n:
		var on := pick == i + 1
		var mid := 40.0 * i
		var wp := wedge(c, r0, r1, mid - 20.0 + 0.8, mid + 20.0 - 0.8)
		draw_colored_polygon(wp, Color(PICKED, 0.2 * k) if on else Color(0.04, 0.03, 0.02, 0.5 * k))
		outline(wp, Color(PICKED, 0.8 * k) if on else Color(LIGHT, 0.12 * k), 1.5 if on else 1.0)
		var t: String = crafting.slots[i]
		var p := at_angle(c, mid, (r0 + r1) * 0.5)
		var size := (r1 - r0) * (0.62 if on else 0.5)
		if t != "":
			var ic: Texture2D = crafting.icons.icon(t)
			if ic != null:
				draw_texture_rect(ic, Rect2(p - Vector2(size, size) * 0.5, Vector2(size, size)), false, Color(1, 1, 1, k * (1.0 if on else 0.85)))
			var cnt := int(crafting.items.get(t, 0))
			if cnt > 1:
				draw_count(p + Vector2(size * 0.2, size * 0.55), cnt, k)
		var kp := at_angle(c, mid - 14.0, r1 - 14.0)
		draw_string(small_font, kp - Vector2(4, -5), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(LIGHT, 0.45 * k))
	# The middle: empty hands.
	var none := pick == 0
	draw_circle(c, r0 - 4.0, Color(PICKED, 0.16 * k) if none else Color(0.04, 0.03, 0.02, 0.35 * k))
	draw_arc(c, r0 - 4.0, 0.0, TAU, 48, Color(PICKED, 0.7 * k) if none else Color(LIGHT, 0.1 * k), 1.5 if none else 1.0, true)
	draw_arc(c, 9.0, 0.0, TAU, 20, Color(LIGHT, (0.7 if none else 0.3) * k), 1.4, true)
	var sel := pick - 1
	var t2: String = crafting.slots[sel] if sel >= 0 else ""
	var name := "Empty hands" if sel < 0 else (str(crafting.RECIPES[t2]["label"]) if t2 != "" else "Empty")
	draw_name(c, r1, name, k, t2 == "")

func draw_paint_ring(c: Vector2, k: float) -> void:
	var rr := radii()
	var pick := shown_choice()
	var n := Pigments.KINDS.size()
	var span := 360.0 / n
	for i in n:
		draw_swatch_wedge(c, rr[0], rr[1], pigment_angle(i) - span * 0.5, pigment_angle(i) + span * 0.5, i + 1, pick, k)
	var span2 := 360.0 / outer_ids.size()
	for j in outer_ids.size():
		var a0 := outer_start + span2 * j
		draw_swatch_wedge(c, rr[1], rr[2], a0, a0 + span2, outer_ids[j], pick, k)
	if pick > 0 and picked_wedge.size() > 0:
		outline(picked_wedge, Color(0, 0, 0, 0.6 * k), 6.0)   # the picked colour, ringed on top of the rest
		outline(picked_wedge, Color(PICKED, k), 3.0)
	picked_wedge = PackedVector2Array()
	var none := pick == 0
	draw_circle(c, rr[0] - 4.0, Color(PICKED, 0.16 * k) if none else Color(0.04, 0.03, 0.02, 0.35 * k))
	draw_arc(c, rr[0] - 4.0, 0.0, TAU, 48, Color(PICKED, 0.7 * k) if none else Color(LIGHT, 0.1 * k), 1.5 if none else 1.0, true)
	var name := swatch_name(pick)
	if pick > 0:
		name += "   x%d" % pigment_count(pick)
	draw_name(c, rr[2], name, k, pick > 0 and pigment_count(pick) <= 0)

var picked_wedge := PackedVector2Array()

func draw_swatch_wedge(c: Vector2, r0: float, r1: float, a0: float, a1: float, id: int, pick: int, k: float) -> void:
	var on := pick == id
	var col: Color = Pigments.colour(id)
	if pigment_count(id) <= 0:
		col = col.lerp(Color(0.25, 0.24, 0.22), 0.65)
	var wp := wedge(c, r0, r1, a0 + 0.6, a1 - 0.6)
	draw_colored_polygon(wp, Color(col.r, col.g, col.b, 0.92 * k))
	outline(wp, Color(0, 0, 0, 0.35 * k), 1.0)
	if on:
		picked_wedge = wp
