class_name VitalArcs
extends Control
## Your health, acid, water and soil as thin arcs hugging the crosshair (like a stamina wheel),
## in place of bars in the corner. Your eyes never have to leave the action.
##   left arc            health (red), fills from the bottom up. Dots above it: shell plates you wear.
##   right arc           water (blue), fills from the bottom up
##   small arc, upper left   acid (green)
##   small arc, upper right  soil (brown)
##   outer arc, top        warmth (frost blue), in the tundra's cold (cold.gd). Pulses white when you freeze.
##   arc across the top    fullness (amber), fills left to right. Shows once you are getting hungry
##                         or just ate; pulses when you are hungry, and turns red-orange when you starve.
## Each arc only shows while it matters and fades away otherwise: health and acid while they are not
## full, water and soil for a few seconds after they change. Low health pulses so you notice.
## How an arc is drawn (arc()): a dark, rimmed groove with faint quarter marks; the filled share shaded from deep at its
## start to bright at its end, with a glossy line along its inner edge; and what you just lost stays in pale for a
## moment and then drains away (the trail).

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
const HIT_MARK_TIME := 0.2
const DEFEAT_MARK_TIME := 0.45
const DAMAGE_MARK_TIME := 1.2
const DAMAGE_MARK_LIMIT := 6
const DODGE_COLOR := Color("78e2df")
const REFILL_COLOR := Color("7ee04a")   # the acid refill arcs (green)

var ant: Ant
var main: Main     # the ant is made after the HUD, so it is picked up from here once it exists
var vals := {}       # name -> share full, 0..1
var trail := {}      # name -> the share it was at a moment ago, draining down to vals after a loss
var trail_hold := {} # name -> seconds before the trail starts to drain
const TRAIL_HOLD := 0.45
const TRAIL_DRAIN := 0.6             # shares a second
var last := {}       # name -> value last frame, to notice changes
var since := {}      # name -> seconds since it last changed
var shown := {}      # name -> current opacity
var clock := 0.0
var hit_mark := 0.0
var defeat_mark := 0.0
var damage_marks: Array = []
var bite_warning := 0
var bite_remaining := 0.0
var bite_kind := ""
var seed_kind := ""      # the seeds in your hand while planting, shown in the middle of the arcs
var seed_shown := 0.0    # how visible the seed picture is (fades in when you take your seeds out)
var seed_since := 99.0   # seconds since you last changed seeds, so the name shows briefly
var last_crop := -1      # the garden bed seed picked with [,] (farm.gd), to notice when it changes
var crop_since := 99.0   # seconds since it changed: its picture shows for a moment
const AMMO_SHOW := 1.6
var ammo_since := AMMO_SHOW
var last_ammo := -1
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
	if not ant.attack_landed.is_connected(show_hit):
		ant.attack_landed.connect(show_hit)
	if not ant.damage_from.is_connected(show_damage):
		ant.damage_from.connect(show_damage)
	if not ant.died.is_connected(clear_damage):
		ant.died.connect(clear_damage)
	clock += delta
	update_ammo(delta)
	hit_mark = maxf(0.0, hit_mark - delta)
	defeat_mark = maxf(0.0, defeat_mark - delta)
	for i in range(damage_marks.size() - 1, -1, -1):
		damage_marks[i]["time"] -= delta
		if damage_marks[i]["time"] <= 0.0:
			damage_marks.remove_at(i)
	bite_warning = 0
	bite_remaining = 0.0
	bite_kind = ""
	var next_bite := INF
	for node in Registry.of("creatures"):
		var creature := node as Creature
		if creature == null or creature.ant != ant or not creature.active or not creature.can_process():
			continue
		var remaining := INF
		var duration := 0.0
		var cue := 0.0
		var kind := ""
		if creature is Centipede:
			var centipede := creature as Centipede
			if not centipede.dead and centipede.state == Centipede.State.BITE_WINDUP and centipede.global_position.distance_to(ant.global_position) <= Centipede.BITE_RANGE * centipede.size * 1.5:
				remaining = centipede.bite_windup
				duration = Centipede.BITE_WINDUP_TIME
				cue = Centipede.BITE_DODGE_CUE
				kind = "CENTIPEDE"
		elif creature is Spider:
			var spider := creature as Spider
			if not spider.dead and spider.state == Spider.State.BITE_WINDUP and spider.global_position.distance_to(ant.global_position) <= Spider.BITE_RANGE * spider.size * 1.5:
				remaining = spider.bite_windup
				duration = Spider.BITE_WINDUP_TIME
				cue = Spider.BITE_DODGE_CUE
				kind = "SPIDER"
		elif creature is BiomeHunter:
			var hunter := creature as BiomeHunter
			if not hunter.dead and hunter.attack_left() >= 0.0 and hunter.global_position.distance_to(ant.global_position) <= hunter.reach() * 1.5:
				remaining = hunter.attack_left()
				duration = hunter.windup_time()
				cue = BiomeHunter.DODGE_CUE
				kind = "MANTIS" if hunter.kind == BiomeHunter.Kind.MANTIS else "PINCER"
		elif creature is Antlion:
			var antlion := creature as Antlion
			if antlion.dying < 0.0 and antlion.state == Antlion.State.WINDUP and antlion.global_position.distance_to(ant.global_position) <= Antlion.ATTACK_RANGE * 1.5:
				remaining = antlion.windup
				duration = Antlion.WINDUP_TIME
				cue = Antlion.DODGE_CUE
				kind = "ANTLION"
		elif creature.has_method("dodge_countdown"):
			# Creatures that time their own blows (the Orchid Empress): [seconds left, whole warning, cue, name].
			var countdown: Array = creature.call("dodge_countdown")
			if not countdown.is_empty():
				remaining = countdown[0]
				duration = countdown[1]
				cue = countdown[2]
				kind = countdown[3]
		if remaining < next_bite:
			next_bite = remaining
			bite_remaining = clampf(remaining / duration, 0.0, 1.0)
			bite_warning = 2 if remaining <= cue else 1
			bite_kind = kind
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
		# The trail: a loss leaves a pale stretch behind that holds a moment, then drains down to the new value.
		var tr := float(trail.get(k, v))
		if v >= tr:
			trail[k] = v
		else:
			if v < float(last.get(k, v)) - 0.0005:
				trail_hold[k] = TRAIL_HOLD
			trail_hold[k] = float(trail_hold.get(k, 0.0)) - delta
			if float(trail_hold[k]) <= 0.0:
				trail[k] = maxf(v, tr - TRAIL_DRAIN * delta)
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

func show_hit(defeated: bool) -> void:
	if defeated:
		defeat_mark = DEFEAT_MARK_TIME
	else:
		hit_mark = HIT_MARK_TIME
	queue_redraw()

func show_damage(direction: Vector3) -> void:
	for mark in damage_marks:
		if (mark["direction"] as Vector3).dot(direction) > 0.94:
			mark["direction"] = direction
			mark["time"] = DAMAGE_MARK_TIME
			queue_redraw()
			return
	if damage_marks.size() >= DAMAGE_MARK_LIMIT:
		damage_marks.pop_front()
	damage_marks.append({"direction": direction, "time": DAMAGE_MARK_TIME})
	queue_redraw()

func clear_damage() -> void:
	damage_marks.clear()
	queue_redraw()

func dodge_protection() -> float:
	return clampf(ant.invuln / Ant.EVADE_TIME, 0.0, 1.0) if ant != null else 0.0

func update_ammo(delta: float) -> void:
	if last_ammo != -1 and last_ammo != ant.selected_ammo:
		ammo_since = 0.0
	else:
		ammo_since += delta
	last_ammo = ant.selected_ammo

func ammo_opacity() -> float:
	return clampf((AMMO_SHOW - ammo_since) / 0.45, 0.0, 1.0)

func damage_screen_direction(direction: Vector3) -> Vector2:
	if ant == null or not is_instance_valid(ant.camera):
		return Vector2.ZERO
	var up := ant.global_transform.basis.y.normalized()
	var camera_basis := ant.camera.global_transform.basis.orthonormalized()
	var forward := -camera_basis.z
	forward -= up * forward.dot(up)
	if forward.length_squared() < 0.0001:
		forward = camera_basis.y - up * camera_basis.y.dot(up)
	if forward.length_squared() < 0.0001:
		return Vector2.ZERO
	forward = forward.normalized()
	var right := forward.cross(up).normalized()
	var result := Vector2(direction.dot(right), -direction.dot(forward))
	return result.normalized() if result.length_squared() > 0.0001 else Vector2.ZERO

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
	if ammo_opacity() > 0.01:
		draw_ammo(c, r)
	else:
		draw_seed(c, r)
	if bite_warning > 0:
		var font := get_theme_default_font()
		var attack := " STRIKE" if bite_kind in ["PINCER", "MANTIS"] else " BITE"
		var text := bite_kind + attack
		if bite_warning == 2:
			var left := Settings.pretty(Settings.bound.get(KEY_A, KEY_A))
			var right := Settings.pretty(Settings.bound.get(KEY_D, KEY_D))
			var back := Settings.pretty(Settings.bound.get(KEY_S, KEY_S))
			var dash := Settings.pretty(Settings.bound.get(Ant.DASH_KEY, Ant.DASH_KEY))
			text = "%s/%s/%s + %s TO DODGE!" % [left, right, back, dash]
		var font_size := 24
		var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var pos := c + Vector2(-text_width * 0.5, r * 1.8 + 32.0)
		var colour := Color("ff5948") if bite_warning == 2 else Color("ffd25c")
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color.BLACK)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)
		var bar := Rect2(c.x - 90.0, pos.y + 9.0, 180.0, 8.0)
		draw_rect(bar.grow(2.0), Color.BLACK)
		draw_rect(bar, Color(0.18, 0.14, 0.12, 0.95))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * bite_remaining, bar.size.y)), colour)
	var dodge := dodge_protection()
	if dodge > 0.0:
		var radius := r * 0.68
		var span := deg_to_rad(20.0 + 40.0 * dodge)
		var colour := Color(DODGE_COLOR, 0.6 + 0.35 * dodge)
		for angle in [0.0, PI]:
			draw_arc(c, radius, angle - span, angle + span, 24, Color(0.0, 0.0, 0.0, 0.75), 5.0, true)
			draw_arc(c, radius, angle - span, angle + span, 24, colour, 2.5, true)
	# Acid refilling, like the dodge arcs but green, above and below the dot: while the acid bomb reloads, and while
	# the spray waits to refill after running dry. They shrink away as it gets ready.
	var refill := acid_refill_left()
	if refill > 0.0:
		var radius := r * 0.68
		var span := deg_to_rad(6.0 + 44.0 * refill)
		var colour := Color(REFILL_COLOR, 0.55 + 0.4 * refill)
		for angle in [-PI * 0.5, PI * 0.5]:
			draw_arc(c, radius, angle - span, angle + span, 24, Color(0.0, 0.0, 0.0, 0.75), 5.0, true)
			draw_arc(c, radius, angle - span, angle + span, 24, colour, 2.5, true)
	# The crosshair itself: a small dot with a dark rim, exactly at the middle of the arcs.
	draw_circle(c, 3.5, Color(0, 0, 0, 0.6))
	draw_circle(c, 2.2, Color(1, 1, 1, 0.95))
	if main != null and main.dig != null and main.dig.chamber_feedback != "":
		var box := Rect2(c - Vector2(17, 17), Vector2(34, 34))
		draw_rect(box, Color(0, 0, 0, 0.9), false, 5.0, true)
		draw_rect(box, Color(1.0, 0.18, 0.14), false, 2.5, true)
		var font := get_theme_default_font()
		var at := Vector2(0, c.y + r * 1.34 + 30.0)
		draw_string_outline(font, at, main.dig.chamber_feedback, HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, 4, Color.BLACK)
		draw_string(font, at, main.dig.chamber_feedback, HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, Color(1.0, 0.7, 0.66))
	if hit_mark > 0.0 or defeat_mark > 0.0:
		var defeated := defeat_mark > 0.0
		var alpha := defeat_mark / DEFEAT_MARK_TIME if defeated else hit_mark / HIT_MARK_TIME
		var colour := Color(1.0, 0.4, 0.2, alpha) if defeated else Color(1.0, 0.96, 0.8, alpha)
		for x in [-1.0, 1.0]:
			for y in [-1.0, 1.0]:
				var direction := Vector2(x, y).normalized()
				var start := c + direction * 8.0
				var end := c + direction * (20.0 if defeated else 16.0)
				draw_line(start, end, Color(0.0, 0.0, 0.0, alpha * 0.8), 5.0, true)
				draw_line(start, end, colour, 2.5, true)
	for mark in damage_marks:
		var direction := damage_screen_direction(mark["direction"])
		if direction == Vector2.ZERO:
			continue
		var side := Vector2(-direction.y, direction.x)
		var center := c + direction * r * 1.65
		var alpha := clampf(float(mark["time"]) / DAMAGE_MARK_TIME * 2.0, 0.0, 1.0)
		var points := PackedVector2Array([center + direction * 11.0, center - direction * 6.0 + side * 8.0, center - direction * 6.0 - side * 8.0])
		draw_colored_polygon(points, Color(0.18, 0.0, 0.0, alpha * 0.85))
		var inner := PackedVector2Array([center + direction * 7.0, center - direction * 4.0 + side * 5.0, center - direction * 4.0 - side * 5.0])
		draw_colored_polygon(inner, Color(1.0, 0.23, 0.16, alpha))
	var pulse := 1.0
	var h: float = vals.get("health", 1.0)
	if h < LOW:
		pulse = 0.65 + 0.35 * sin(clock * 7.0)
	# Health: the left arc, from its bottom end (PI - SPAN/2) up toward the top.
	arc(c, r, w, PI - SPAN * 0.5, -1.0, SPAN, h, HEALTH, float(shown["health"]), pulse, false, "health")
	# Water: the right arc, from bottom-right up.
	arc(c, r, w, SPAN * 0.5, 1.0, SPAN, float(vals.get("water", 0.0)), WATER, float(shown["water"]), 1.0, false, "water")
	# Acid and soil sit above the ant, filling from the sides toward the top.
	arc(c, r2, w2, -PI + 0.17, -1.0, SMALL_SPAN, float(vals.get("acid", 1.0)), ACID, float(shown["acid"]), 1.0, ant.selected_ammo == Ant.Ammo.ACID_BOMB, "acid")
	arc(c, r2, w2, -0.17, 1.0, SMALL_SPAN, float(vals.get("soil", 0.0)), SOIL, float(shown["soil"]), 1.0, ant.selected_ammo == Ant.Ammo.ROCK, "soil")
	# Fullness: across the top, filling left to right. Hungry, it pulses; empty, it turns red-orange.
	var food := float(vals.get("food", 1.0))
	var fpulse := 1.0
	if food <= Ant.HUNGRY_AT / Ant.FULL_MAX:
		fpulse = 0.6 + 0.4 * sin(clock * (9.0 if food <= 0.0 else 5.0))
	var fcol := STARVING if food <= 0.0 else FOOD
	arc(c, r2, w2, -PI * 0.5 - TOP_SPAN * 0.5, -1.0, TOP_SPAN, food, fcol, maxf(float(shown["food"]), 1.0 if food <= 0.0 else 0.0), fpulse, false, "food")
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
		arc(c, r3, w2 * 0.8, -PI * 0.5 - TOP_SPAN * 0.5, -1.0, TOP_SPAN, warm, wcol, ws, wpulse, false, "warmth")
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

# How much of the acid refill is still to go (0 ready, 1 just started): the acid bomb's reload, or the spray's
# wait after running dry until it has refilled enough to spray again (abilities.gd), whichever has further to go.
func acid_refill_left() -> float:
	if main == null or main.abilities == null:
		return 0.0
	var left := clampf(main.abilities.bomb_cd / AcidBomb.RELOAD, 0.0, 1.0)
	if ant.acid_locked:
		left = maxf(left, clampf(1.0 - ant.acid / Abilities.ACID_RESTART, 0.0, 1.0))
	return left

func draw_ammo(c: Vector2, r: float) -> void:
	var alpha := ammo_opacity()
	if alpha <= 0.01 or main == null or main.crafting == null:
		return
	var bomb := ant.selected_ammo == Ant.Ammo.ACID_BOMB
	var color := ACID if bomb else SHELL
	var pic := main.crafting.icons.ammo_icon(ant.selected_ammo)
	draw_circle(c, r * 0.48, Color(0, 0, 0, 0.32 * alpha))
	if pic != null:
		var s := r * (1.0 + 0.12 * clampf(1.0 - ammo_since / 0.18, 0.0, 1.0))
		draw_texture_rect(pic, Rect2(c - Vector2.ONE * s * 0.5, Vector2.ONE * s), false, Color(1, 1, 1, alpha))
	var font := get_theme_default_font()
	var count := "%d/%d" % [ant.acid_bombs, ant.acid_bomb_cap()] if bomb else "%d/%d" % [ant.rocks, ant.rock_cap()]
	var label := ("Acid bombs  " if bomb else "Rocks  ") + count
	# The acid bomb reloading: a dark sweep over the icon that shrinks as it gets ready, and the seconds left.
	var reload: float = main.abilities.bomb_cd if main.abilities != null else 0.0
	if bomb and reload > 0.0:
		var left := reload / AcidBomb.RELOAD
		draw_arc(c, r * 0.3, -PI * 0.5, -PI * 0.5 + TAU * left, 32, Color(0, 0, 0, 0.55 * alpha), r * 0.36)
		label += "   %.1f s" % reload
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var at := c + Vector2(-width * 0.5, r * 1.34 + 26.0)
	draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0, 0, 0, alpha * 0.8))
	draw_string(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(color, alpha))

# One arc. Angles are in screen terms (0 = right, PI/2 = down); dir +1 fills toward smaller angles. `key` names the
# value (for its trail).
#   groove   a dark rim, then a deep, faintly lit track over the whole span, with quarter marks across it
#   trail    what was just lost, pale, from the value up to where it was a moment ago
#   fill     shaded along its length from deep at the start to full colour toward its end, with a glossy line along
#            the inner edge
func arc(c: Vector2, r: float, w: float, start: float, dir: float, span: float, share: float, col: Color, alpha: float, pulse: float, selected: bool = false, key: String = "") -> void:
	if selected:
		alpha = maxf(alpha, 0.65)
	if alpha <= 0.01:
		return
	var a0 := start
	var a1 := start - dir * span
	var lo := minf(a0, a1)
	var hi := maxf(a0, a1)
	# The groove.
	if selected:
		cap_arc(c + Vector2(0, 1.0), r, lo, hi, w + 4.0, Color(0, 0, 0, 0.35))
		cap_arc(c, r, lo, hi, w + 3.0, Color(col.lightened(0.25), 0.9))   # a bright ring round the one in hand
	cap_arc(c + Vector2(0, 1.2), r, lo, hi, w + 2.6, Color(0, 0, 0, 0.35 * alpha))   # a soft shadow under it
	cap_arc(c, r, lo, hi, w + 2.0, Color(0.02, 0.02, 0.03, 0.7 * alpha))
	cap_arc(c, r, lo, hi, w, Color(col.darkened(0.78), 0.82 * alpha))
	draw_arc(c, r + w * 0.28, lo, hi, maxi(6, int((hi - lo) * 40.0)), Color(col.darkened(0.55), 0.35 * alpha), w * 0.2, true)
	for q: float in [0.25, 0.5, 0.75]:
		var at := start - dir * span * q
		var n := Vector2(cos(at), sin(at))
		draw_line(c + n * (r - w * 0.42), c + n * (r + w * 0.42), Color(0, 0, 0, 0.45 * alpha), 1.2, true)
	# The trail.
	var tr := clampf(float(trail.get(key, share)), share, 1.0)
	if tr - share > 0.003:
		var t0 := start - dir * span * share
		var t1 := start - dir * span * tr
		cap_arc(c, r, minf(t0, t1), maxf(t0, t1), w * 0.9, Color(col.lerp(Color.WHITE, 0.55), 0.7 * alpha))
	if share > 0.002:
		var f1 := start - dir * span * share
		var bright := col.lightened(0.3 * (1.0 - pulse)) if pulse < 1.0 else col
		var a := alpha * (0.75 + 0.25 * pulse)
		# The fill, shaded along its length.
		var steps := maxi(4, int(span * share * 30.0))
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		for k in steps + 1:
			var t := float(k) / float(steps)
			var ang := lerpf(a0, f1, t)
			pts.append(c + Vector2(cos(ang), sin(ang)) * r)
			var along := t * share   # how far along the whole arc this point is
			cols.append(Color(bright.darkened(0.35 * (1.0 - along)).lerp(bright.lightened(0.12), smoothstep(0.7, 1.0, t)), a))
		draw_polyline_colors(pts, cols, w, true)
		half_cap(pts[0], (pts[0] - pts[1]).normalized(), w * 0.5, cols[0])
		half_cap(pts[steps], (pts[steps] - pts[steps - 1]).normalized(), w * 0.5, cols[steps])
		# The gloss along its inner edge.
		var gl := maxf(1.0, w * 0.22)
		draw_arc(c, r - w * 0.24, minf(a0, f1), maxf(a0, f1), maxi(4, steps), Color(1, 1, 1, 0.28 * a), gl, true)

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
