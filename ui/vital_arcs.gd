class_name VitalArcs
extends Control
## Your health, acid, water and soil as thin arcs hugging the crosshair (like a stamina wheel),
## in place of bars in the corner. Your eyes never have to leave the action.
##   left arc            health (red), fills from the bottom up. Dots above it: shell plates you wear.
##   right arc           acid (green), fills from the bottom up
##   small arc, low left   water (blue)
##   small arc, low right  soil (brown)
##   outer arc, top        warmth (frost blue), in the tundra's cold (cold.gd). Pulses white when you freeze.
##   arc across the top    fullness (amber), fills left to right. Shows once you are getting hungry
##                         or just ate; pulses when you are hungry, and turns red-orange when you starve.
## Each arc only shows while it matters and fades away otherwise: health and acid while they are not
## full, water and soil for a few seconds after they change. Low health pulses so you notice.

const HEALTH := Color("c23b4e")
const ACID := Color("9bd14a")
const WATER := Color("4a9be0")
const SOIL := Color("a0743f")
const SHELL := Color("c9ced6")   # steel, like the armour on the ant
const FOOD := Color("d9a441")
const STARVING := Color("d0532c")
const WARMTH := Color("8fc4ec")     # frost blue
const FROZEN := Color("e8f4ff")
const TOP_SPAN := deg_to_rad(52.0)
const SPAN := deg_to_rad(84.0)       # how far round each main arc reaches
const SMALL_SPAN := deg_to_rad(34.0)
const SHOW_AFTER_CHANGE := 3.0       # seconds an arc stays after its value changes
const FADE := 3.5                    # how fast arcs fade in and out (per second)
const LOW := 0.3                     # below this share of health the arc pulses
const IDLE := 0.3                    # how visible an arc stays when it has nothing to tell you (0 hides it)

var ant: Ant
var main: Main     # the ant is made after the HUD, so it is picked up from here once it exists
var vals := {}       # name -> share full, 0..1
var last := {}       # name -> value last frame, to notice changes
var since := {}      # name -> seconds since it last changed
var shown := {}      # name -> current opacity
var clock := 0.0
var seed_kind := ""      # the seeds in your hand while planting, shown in the middle of the arcs
var seed_shown := 0.0    # how visible the seed picture is (fades in when you take your seeds out)
var seed_since := 99.0   # seconds since you last changed seeds, so the name shows briefly
var last_crop := -1      # the garden bed seed picked with [,] (farm.gd), to notice when it changes
var crop_since := 99.0   # seconds since it changed: its picture shows for a moment
const CROP_SHOW := 2.5

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in ["health", "acid", "water", "soil", "food", "warmth"]:
		since[k] = 99.0
		shown[k] = 0.0

func _process(delta: float) -> void:
	if ant == null and main != null:
		ant = main.ant
	if ant == null:
		return
	clock += delta
	vals["health"] = clampf(ant.health / maxf(ant.max_health, 1.0), 0.0, 1.0)
	vals["acid"] = clampf(ant.acid / maxf(ant.acid_max, 1.0), 0.0, 1.0)
	vals["water"] = clampf(ant.water / maxf(ant.water_cap(), 1.0), 0.0, 1.0)
	vals["soil"] = clampf(ant.soil / maxf(ant.soil_cap(), 1.0), 0.0, 1.0)
	vals["food"] = clampf(ant.fullness / Ant.FULL_MAX, 0.0, 1.0)
	vals["warmth"] = main.cold.share() if main != null and main.cold != null else 1.0
	for k in vals:
		var v: float = vals[k]
		if absf(v - float(last.get(k, v))) > 0.0005:
			since[k] = 0.0
		else:
			since[k] = float(since[k]) + delta
		last[k] = v
		var want := float(since[k]) < SHOW_AFTER_CHANGE
		if k == "health" or k == "acid":
			want = want or v < 0.995
		elif k == "food":
			want = v < 0.5 or ant.eating > 0.0   # it drains all the time, so it shows from half empty, and while you eat
		elif k == "warmth":
			want = v < 0.995   # only while you are cold
		if k == "warmth" and not want:
			shown[k] = move_toward(float(shown[k]), 0.0, FADE * delta)   # gone entirely once you are warm
			continue
		shown[k] = move_toward(float(shown[k]), 1.0 if want else IDLE, FADE * delta)
	var kind := ""
	if Farm.chosen != last_crop:
		if last_crop != -1:
			crop_since = 0.0
		last_crop = Farm.chosen
	crop_since += delta
	if main != null and main.mould != null and main.mould.on:
		kind = "mould:%d" % main.mould.tool   # the mould tool in your hand (molding.gd)
	elif main != null and main.planting != null and main.planting.on:
		kind = main.planting.current()
	elif crop_since < CROP_SHOW:
		kind = "crop:" + String(Farm.ORDER[Farm.chosen])   # a garden bed seed, just picked with [,]
	if kind != seed_kind:
		if kind != "":
			seed_since = 0.0
		if kind != "" or seed_shown <= 0.0:
			seed_kind = kind
	seed_since += delta
	seed_shown = move_toward(seed_shown, 1.0 if kind != "" else 0.0, FADE * 2.0 * delta)
	queue_redraw()

# While planting: a picture of the plant your seeds grow into, in the middle of the arcs, with how
# many you have. Its name shows underneath for a moment after you change seeds.
func draw_seed(c: Vector2, r: float) -> void:
	if seed_shown <= 0.01 or seed_kind == "" or main == null or main.crafting == null:
		return
	var crop := seed_kind.begins_with("crop:")
	var mould := seed_kind.begins_with("mould:")
	var pic: Texture2D
	var count: String
	if mould:
		pic = main.crafting.icons.mould_icon(int(seed_kind.substr(6)))
		count = ""
	elif crop:
		var crop_id := seed_kind.substr(5)
		pic = main.crafting.icons.crop_icon(crop_id)
		count = ""   # its cost goes with its name underneath
	else:
		pic = main.crafting.icons.plant_icon(seed_kind)
		count = "x%d" % int(main.planting.seeds.get(seed_kind, 0))
	var a := seed_shown
	draw_circle(c, r * 0.68, Color(0, 0, 0, 0.32 * a))
	if pic != null:
		var s := r * 1.3
		draw_texture_rect(pic, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(1, 1, 1, a))
	var font := get_theme_default_font()
	var fs := 15
	if count == "":
		count = " "
	var cw := font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := c + Vector2(r * 0.42 - cw * 0.5, r * 0.62)
	draw_string_outline(font, at, count, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.8 * a))
	draw_string(font, at, count, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))
	var name_a := a * clampf(2.0 - seed_since, 0.0, 1.0)   # 1.5 s, then fades over half a second
	if crop:
		name_a = a   # a garden seed's picture only shows briefly anyway, so its name stays with it
	if name_a > 0.01:
		var label: String = String(Molding.TOOL_NAMES[int(seed_kind.substr(6))]) if mould else Planting.label(seed_kind)
		if crop:
			var info: Dictionary = Farm.CROPS[seed_kind.substr(5)]
			label = "%s   %s" % [info["label"], Farm.cost_text(info["seed"])]
		var nw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var np := c + Vector2(-nw * 0.5, r * 1.34 + 30.0)
		draw_string_outline(font, np, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0, 0, 0, 0.8 * name_a))
		draw_string(font, np, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, name_a))

func _draw() -> void:
	if ant == null:
		return
	var c := size * 0.5
	var r := clampf(size.y * 0.06, 44.0, 84.0)
	var w := maxf(6.0, r * 0.15)
	var r2 := r * 1.34
	var w2 := w * 0.85
	draw_seed(c, r)
	# The crosshair itself: a small dot with a dark rim, exactly at the middle of the arcs.
	draw_circle(c, 3.5, Color(0, 0, 0, 0.6))
	draw_circle(c, 2.2, Color(1, 1, 1, 0.95))
	var pulse := 1.0
	var h: float = vals.get("health", 1.0)
	if h < LOW:
		pulse = 0.65 + 0.35 * sin(clock * 7.0)
	# Health: the left arc, from its bottom end (PI - SPAN/2) up toward the top.
	arc(c, r, w, PI - SPAN * 0.5, -1.0, SPAN, h, HEALTH, float(shown["health"]), pulse)
	# Acid: the right arc, from bottom-right up.
	arc(c, r, w, SPAN * 0.5, 1.0, SPAN, float(vals.get("acid", 1.0)), ACID, float(shown["acid"]), 1.0)
	# Water and soil: small arcs underneath, filling outward from the middle.
	arc(c, r2, w2, PI * 0.5 + 0.06, -1.0, SMALL_SPAN, float(vals.get("water", 0.0)), WATER, float(shown["water"]), 1.0)
	arc(c, r2, w2, PI * 0.5 - 0.06, 1.0, SMALL_SPAN, float(vals.get("soil", 0.0)), SOIL, float(shown["soil"]), 1.0)
	# Fullness: across the top, filling left to right. Hungry, it pulses; empty, it turns red-orange.
	var food := float(vals.get("food", 1.0))
	var fpulse := 1.0
	if food <= Ant.HUNGRY_AT / Ant.FULL_MAX:
		fpulse = 0.6 + 0.4 * sin(clock * (9.0 if food <= 0.0 else 5.0))
	var fcol := STARVING if food <= 0.0 else FOOD
	arc(c, r2, w2, -PI * 0.5 - TOP_SPAN * 0.5, -1.0, TOP_SPAN, food, fcol, maxf(float(shown["food"]), 1.0 if food <= 0.0 else 0.0), fpulse)
	if food <= 0.0:
		# Starving: the empty track itself glows, so it reads even with nothing filled in.
		var a0 := -PI * 0.5 - TOP_SPAN * 0.5
		cap_arc(c, r2, a0, a0 + TOP_SPAN, w2 * 0.5, Color(STARVING, 0.35 + 0.35 * fpulse))
	# Warmth: an outer arc across the top, above fullness, filling left to right. Frozen, it pulses white.
	var warm := float(vals.get("warmth", 1.0))
	var ws := float(shown.get("warmth", 0.0))
	if ws > 0.01:
		var r3 := r2 + w2 * 1.6
		var wpulse := 1.0
		var wcol := WARMTH
		if warm <= 0.0:
			wpulse = 0.55 + 0.45 * sin(clock * 8.0)
			wcol = FROZEN
		arc(c, r3, w2 * 0.8, -PI * 0.5 - TOP_SPAN * 0.5, -1.0, TOP_SPAN, warm, wcol, ws, wpulse)
		if warm <= 0.0:
			var b0 := -PI * 0.5 - TOP_SPAN * 0.5
			cap_arc(c, r3, b0, b0 + TOP_SPAN, w2 * 0.4, Color(FROZEN, (0.35 + 0.35 * wpulse) * ws))
	# Shell plates: little steel dots above the health arc.
	var hs := float(shown["health"])
	if ant.armor > 0 and hs > 0.01:
		for i in ant.armor:
			var a := PI + SPAN * 0.5 + 0.12 + float(i) * 0.12
			var p := c + Vector2(cos(a), sin(a)) * r
			# The outermost plate is the one wearing out: it shrinks and fades as it takes damage.
			var life := 1.0 - clampf(ant.armor_wear / Ant.PLATE_LIFE, 0.0, 1.0) if i == ant.armor - 1 else 1.0
			var rad := w * 0.5 * lerpf(0.45, 1.0, life)
			draw_circle(p, rad + 1.0, Color(0, 0, 0, 0.5 * hs))
			draw_circle(p, rad, Color(SHELL, hs * lerpf(0.4, 1.0, life)))

# One arc: a dark outline and track over its whole span, then the coloured share filled from its start,
# with rounded ends. Angles are in screen terms (0 = right, PI/2 = down). dir +1 fills toward smaller angles.
func arc(c: Vector2, r: float, w: float, start: float, dir: float, span: float, share: float, col: Color, alpha: float, pulse: float) -> void:
	if alpha <= 0.01:
		return
	var a0 := start
	var a1 := start - dir * span
	var lo := minf(a0, a1)
	var hi := maxf(a0, a1)
	cap_arc(c, r, lo, hi, w + 4.0, Color(0, 0, 0, 0.55 * alpha))
	cap_arc(c, r, lo, hi, w, Color(col.darkened(0.65), 0.75 * alpha))
	if share <= 0.002:
		return
	var f1 := start - dir * span * share
	var fill := col.lightened(0.3 * (1.0 - pulse)) if pulse < 1.0 else col
	cap_arc(c, r, minf(a0, f1), maxf(a0, f1), w, Color(fill, alpha * (0.7 + 0.3 * pulse)))

func cap_arc(c: Vector2, r: float, lo: float, hi: float, w: float, col: Color) -> void:
	draw_arc(c, r, lo, hi, maxi(6, int((hi - lo) * 40.0)), col, w, true)
	# Half-round caps that only stick out past the ends, so see-through colours do not double up.
	half_cap(c + Vector2(cos(lo), sin(lo)) * r, Vector2(sin(lo), -cos(lo)), w * 0.5, col)
	half_cap(c + Vector2(cos(hi), sin(hi)) * r, Vector2(-sin(hi), cos(hi)), w * 0.5, col)

func half_cap(p: Vector2, out: Vector2, rad: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var base := out.angle()
	for i in 9:
		var a := base - PI * 0.5 + PI * float(i) / 8.0
		pts.append(p + Vector2(cos(a), sin(a)) * rad)
	draw_colored_polygon(pts, col)
