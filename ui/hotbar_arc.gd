extends Control

# The hotbar as a wheel along the bottom of the screen: only its top half shows, the rest is hidden
# below the edge. Your crafted things sit round it, and whatever stops at the top, under the little
# pointer, is what you hold. Shift + mouse wheel turns it one slot at a time (it glides, then settles);
# the number keys still jump straight to a slot. One gap on the wheel is "empty hands", so you can always
# turn to nothing. Slots fade and shrink toward the sides; the middle one is big, ringed, and named.
#
# While you are painting (Shift+P, painting.gd) the same wheel holds your dye colours instead: every colour
# you can mix, each pigment alone and then every pair, as a swatch of that colour. Turn it with Shift +
# wheel and the colour that settles at the top is the one in your pot. The number keys still put pigments
# in the mix or take them out, and the wheel turns to follow. Colours you lack a pigment for are dimmed.
# Taking the dye out puts your hands empty, and putting it away brings the item wheel back as it was.

const Art := preload("res://ui/parchment_art.gd")
const R := 360.0          # radius of the wheel
const STEP := 13.5        # degrees between slots
const LIFT := 100.0       # how far the top of the wheel rises above the bottom of the screen
const SETTLE := 0.04      # within this much of a slot it counts as settled

var crafting               # ui/crafting.gd
var paint                  # managers/painting.gd, set by main.gd: while it is on, the wheel shows colours
var p_pos := 0.0           # the same, for the colour wheel (ring index = colour number, 0 = no dye)
var p_target := 0
var swatch_names := {}     # colour number -> "purple + yellow"
var pos := 0.0             # the slot at the top, fractional while it turns (ring index: 0 = empty hands, 1.. = slots)
var target := 0            # the ring index it is turning to
var leaf_tex: Array = []
var font: Font

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	for i in 10:
		leaf_tex.append(Art.leaf(128, i))
	font = Art.font(Art.CAVEAT, 700)

func ring_size() -> int:
	return crafting.SLOT_COUNT + 1

# Ring index of a hotbar slot, and back.
static func ring_of(slot: int) -> int:
	return slot + 1

func slot_of(ring: int) -> int:
	return posmod(ring, ring_size()) - 1   # -1 is the empty-hands gap

func painting() -> bool:
	return paint != null and paint.on

func spin(dir: int) -> void:
	if painting():
		p_target += dir
	else:
		target += dir

func go_to_slot(slot: int) -> void:
	# The shortest way round to that slot.
	var n := ring_size()
	var want := ring_of(slot)
	var cur := posmod(target, n)
	var d := want - cur
	if d > n / 2:
		d -= n
	elif d < -n / 2:
		d += n
	target += d

func settled() -> bool:
	return absf(pos - float(target)) < SETTLE

func _process(delta: float) -> void:
	if crafting == null:
		return
	var k := 1.0 - exp(-14.0 * delta)
	pos = lerpf(pos, float(target), k)
	if absf(pos - float(target)) < 0.002:
		pos = float(target)
	p_pos = lerpf(p_pos, float(p_target), k)
	if absf(p_pos - float(p_target)) < 0.002:
		p_pos = float(p_target)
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

func _draw() -> void:
	if crafting == null:
		return
	var view := get_viewport_rect().size
	var c := Vector2(view.x * 0.5, view.y + R - LIFT)
	# The wheel's rim: a soft dark band with a faint pale edge on each side. Only its top half shows.
	draw_arc(c, R, deg_to_rad(-180.0), 0.0, 128, Color(0, 0, 0, 0.2), 50.0, true)
	draw_arc(c, R + 25.0, deg_to_rad(-180.0), 0.0, 128, Color(0.96, 0.9, 0.75, 0.35), 1.5, true)
	draw_arc(c, R - 25.0, deg_to_rad(-180.0), 0.0, 128, Color(0.96, 0.9, 0.75, 0.2), 1.0, true)
	var paint_on := painting()
	var n := COLOURS if paint_on else ring_size()
	var cur := p_pos if paint_on else pos
	var base := floori(cur)
	var frac := cur - float(base)
	for k in range(-6, 7):
		var a := deg_to_rad(-90.0 + (float(k) + 0.5 - frac) * STEP)
		draw_circle(c + Vector2(cos(a), sin(a)) * R, 1.6, Color(0.96, 0.9, 0.75, 0.35))
	# Slots: the far ones first, so the middle one sits on top.
	var order: Array = []
	for k in range(-5, 6):
		order.append(k)
	order.sort_custom(func(a, b): return absi(a) > absi(b))
	for k in order:
		var ring_i := base + int(k)
		var off := float(k) - frac
		var ang := deg_to_rad(-90.0 + off * STEP)
		var p := c + Vector2(cos(ang), sin(ang)) * R
		var mid := clampf(1.0 - absf(off), 0.0, 1.0)
		var size := lerpf(46.0, 72.0, mid)
		var fade := clampf(1.0 - (absf(off) - 4.0), 0.0, 1.0) * lerpf(0.75, 1.0, mid)
		if fade <= 0.0:
			continue
		var rect := Rect2(p - Vector2(size, size) * 0.5, Vector2(size, size))
		if paint_on:
			draw_swatch(p, size, ang, posmod(ring_i, COLOURS), mid, fade, rect)
			continue
		var slot := slot_of(ring_i)
		var t: String = crafting.slots[slot] if slot >= 0 else ""
		if slot < 0:
			# The empty-hands gap: a small open ring, no leaf.
			var gap := hexagon(p, size * 0.3, ang + PI * 0.5)
			gap.append(gap[0])
			draw_polyline(gap, Color(0.96, 0.9, 0.75, (0.3 + 0.5 * mid) * fade), 1.5, true)
			continue
		# A hexagon, turned so a flat side faces along the rim.
		var hexp := hexagon(p, size * 0.5, ang + PI * 0.5)
		draw_colored_polygon(hexp, Color(0.08, 0.07, 0.04, 0.55 * fade))
		var leaf_a := fade * (0.55 + 0.45 * mid) * (1.0 if t != "" else 0.45) * 0.6
		draw_texture_rect(leaf_tex[slot % leaf_tex.size()], rect.grow(-size * 0.14), false, Color(1, 1, 1, leaf_a))
		var ring := hexp.duplicate()
		ring.append(hexp[0])
		draw_polyline(ring, Color(0.96, 0.9, 0.75, (0.25 + 0.6 * mid) * fade), lerpf(1.2, 2.5, mid), true)
		if t != "":
			var ic: Texture2D = crafting.icons.icon(t)
			if ic != null:
				draw_texture_rect(ic, rect.grow(-size * 0.14), false, Color(1, 1, 1, fade))
			var cnt := int(crafting.items.get(t, 0))
			if cnt > 1 or mid > 0.5:
				var s := "x%d" % cnt
				var fs := int(lerpf(15.0, 20.0, mid))
				var at := rect.end - Vector2(size * 0.34, 4)
				draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.6 * fade))
				draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.98, 0.94, 0.82, fade))
		# The slot's number key, small, top left, so you can still jump to it.
		if mid > 0.0 or absf(off) < 2.5:
			var ks := str(slot + 1)
			var kat := rect.position + Vector2(size * 0.08, size * 0.26)
			draw_string(font, kat, ks, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.98, 0.94, 0.82, 0.55 * fade))
	# The pointer over the middle, and the name of what is there.
	var top := c + Vector2(0, -R - 48)
	draw_colored_polygon(PackedVector2Array([top + Vector2(-8, -4), top + Vector2(8, -4), top + Vector2(0, 7)]), Color(0.98, 0.94, 0.82, 0.95))
	var name: String
	var sel := ""
	if paint_on:
		var id := posmod(roundi(p_pos), COLOURS)
		name = swatch_name(id)
		sel = "x" if id > 0 else ""
	else:
		var slot_mid := slot_of(roundi(pos))
		sel = crafting.slots[slot_mid] if slot_mid >= 0 else ""
		name = "Empty hands" if slot_mid < 0 else (str(crafting.RECIPES[sel]["label"]) if sel != "" else "Empty")
	var w := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	var tp := top + Vector2(-w * 0.5, -12)
	var alpha := 1.0 if sel != "" else 0.6
	draw_string_outline(font, tp, name, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 6, Color(0, 0, 0, 0.55 * alpha))
	draw_string(font, tp, name, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(0.98, 0.94, 0.82, alpha))

# The corners of a hexagon of radius r round p, with one flat side square to `turn`.
static func hexagon(p: Vector2, r: float, turn: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 6:
		var a := turn + PI / 6.0 + TAU * float(i) / 6.0
		pts.append(p + Vector2(cos(a), sin(a)) * r)
	return pts

# One colour on the wheel: a hexagon filled with the colour, dimmed if you lack a pigment for it, with how
# many pots of it you could mix.
func draw_swatch(p: Vector2, size: float, ang: float, id: int, mid: float, fade: float, rect: Rect2) -> void:
	if id == 0:
		var gap := hexagon(p, size * 0.3, ang + PI * 0.5)
		gap.append(gap[0])
		draw_polyline(gap, Color(0.96, 0.9, 0.75, (0.3 + 0.5 * mid) * fade), 1.5, true)
		return
	var have := pigment_count(id)
	var hexp := hexagon(p, size * 0.5, ang + PI * 0.5)
	draw_colored_polygon(hexp, Color(0.08, 0.07, 0.04, 0.6 * fade))
	var col: Color = Pigments.colour(id)
	if have <= 0:
		col = col.lerp(Color(0.25, 0.24, 0.22), 0.65)
	var inner := hexagon(p, size * 0.38, ang + PI * 0.5)
	draw_colored_polygon(inner, Color(col.r, col.g, col.b, fade))
	if mix_of(id).size() == 2:
		# Two small dots under a mixed colour show the two pigments in it.
		var parts := mix_of(id)
		var a: Color = Pigments.colour(Pigments.KINDS.find(parts[0]) + 1)
		var b: Color = Pigments.colour(Pigments.KINDS.find(parts[1]) + 1)
		draw_circle(p + Vector2(-size * 0.13, size * 0.27), size * 0.055, Color(a.r, a.g, a.b, fade))
		draw_circle(p + Vector2(size * 0.13, size * 0.27), size * 0.055, Color(b.r, b.g, b.b, fade))
	var ring := hexp.duplicate()
	ring.append(hexp[0])
	draw_polyline(ring, Color(0.96, 0.9, 0.75, (0.25 + 0.6 * mid) * fade), lerpf(1.2, 2.5, mid), true)
	if mid > 0.5 or have <= 0:
		var s := "x%d" % have
		var fs := int(lerpf(15.0, 20.0, mid))
		var at := rect.end - Vector2(size * 0.34, 4)
		draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.6 * fade))
		draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.98, 0.94, 0.82, fade))
