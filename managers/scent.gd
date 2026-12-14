class_name Scent
extends Node

# Scent sense. Press Z to taste the air with your antennae: for a few seconds, streaks of coloured mist
# rise from things nearby and drift toward you, so you can follow them back to their source. The world
# goes a little dim and purple while you smell, so the streaks stand out.
#
# How the mist is drawn (the way games draw smoke trails): each scent is one continuous ribbon from its
# source to you, made of two strands that weave round each other. The ribbon always turns to face the
# camera (turning smoothly along its length, so bends never fold or twist), and a shader scrolls two layers of noise along it toward you, so the mist visibly flows. The
# same noise eats away at its edges more and more along its length (alpha erosion), so it starts as a
# thin, dense thread at the source and frays into wisps and fades as it spreads out near you. Where it
# touches the ground it fades softly instead of cutting a hard line (a depth fade).
#
#   yellow   food: sugar, crumbs, aphids
#   blue     water: dew drops, pools and lakes
#   pale teal  resources: pebbles, fiber, silk, resin, crystals, glow, shells (not green: that is your own trail)
#   gold     a biome relic
#   red      danger: creatures that are not friendly
#   violet   home: your queen
# At a termite mound two more follow the tunnels instead of a straight line (mound_raid.gd), so you can
# walk them: amber to the queen, and cream to the nearest nursery that is not spoiled yet.

const RANGE := 80.0
const DURATION := 8.0
const COOLDOWN := 4.0
const PER_KIND := 6           # the nearest few of each kind
const PLUME := 22.0           # how far a streak reaches toward you
const POINTS := 48            # points along each strand (more points: rounder bends)
const STRANDS := 2            # strands in each streak, weaving round each other
const WIDTH_START := 0.3     # half-width at the source...
const WIDTH_END := 0.95        # ...spreading to this near you
const PUFFS := 44             # puffs along each strand, shown only where it runs toward the camera
const DRIFT := 0.55           # how fast the puffs travel along (gaps between puffs per second)
const TRAIL_EVERY := 0.6      # seconds between working out a mound trail's way again as you move

const SHADER := """
shader_type spatial;
const float END_ON_A = 0.55;
const float END_ON_B = 0.85;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
uniform float flow_speed = 0.55;
varying float along;
varying float view_z;
varying float head;

void vertex() {
	// The ribbon is already turned to face the camera (draw() in the script does it, keeping the turn
	// smooth from one point to the next). NORMAL carries the direction the strand runs.
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 tang = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - wp);
	// Where the strand points at the camera it would fold into slivers, so it fades out there.
	head = 1.0 - smoothstep(END_ON_A, END_ON_B, abs(dot(tang, to_cam)));   // end-on: the puffs take over here
	along = UV.y;
	view_z = -(VIEW_MATRIX * vec4(wp, 1.0)).z;
}

// A hash that stays smooth for big inputs. (The old sin() hash broke into flat squares once the game had
// been running a while, because sin() of a big number loses its precision on graphics cards.)
float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);   // smooth fade: no square cell edges
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.03 + vec2(1.7, 9.2);   // each layer turned, so no grid lines up
		a *= 0.5;
	}
	return v;
}

void fragment() {
	float t = UV.y;
	float across = UV.x * 2.0 - 1.0;
	float len = UV2.y;                      // strand length, so the noise is not stretched on long strands
	float s = t * len * 0.35;               // distance along, in noise units
	float seed = UV2.y * 0.13;
	float time = mod(TIME, 2000.0);         // kept small, for the same reason as the hash
	// Two layers of noise flowing toward you at different speeds and sizes, one warping the other.
	vec2 q = vec2(across * 0.9, s - time * flow_speed);
	float warp = fbm(q * 1.3 + vec2(seed, 0.0));
	float n = fbm(vec2(across * 1.4 + warp * 1.2, s * 1.6 - time * flow_speed * 1.6) + vec2(seed * 3.0, 0.0));
	float n2 = fbm(vec2(across * 2.6, s * 3.2 - time * flow_speed * 2.4) + 4.0);
	float mist = n * 0.75 + n2 * 0.35;
	// Thickest along the middle, fading smoothly to nothing at both edges (no flat strip with hard sides).
	float body = (exp(-across * across * 3.2) - exp(-3.2)) / (1.0 - exp(-3.2));
	// Wisps, not blobs: the noise thins the mist out over a wide soft range, more and more along the strand.
	float thin = mix(0.2, 0.42, t);
	float shape = body * smoothstep(thin, thin + 0.55, mist * (0.7 + body * 0.5));
	shape *= mix(1.0, smoothstep(0.15, 0.75, n2 + 0.15), 0.3 + 0.3 * t);
	// Thin in at the source, fade out near you.
	float ends = smoothstep(0.02, 0.14, t) * (1.0 - smoothstep(0.72, 1.0, t));
	// Soft where it meets the ground (depth fade).
	float scene_d = texture(depth_tex, SCREEN_UV).r;
	vec4 sv = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_d, 1.0);
	float scene_z = -sv.z / sv.w;
	float soft = clamp((scene_z - view_z) / 0.8, 0.0, 1.0);
	float a = shape * ends * soft * head * mix(0.7, 0.45, t);
	// A brighter, whiter core where the mist is dense.
	ALBEDO = mix(COLOR.rgb, vec3(1.0), 0.2 * shape * (1.0 - t));   // paler where it's thick, like light in fog
	ALPHA = clamp(a * COLOR.a, 0.0, 1.0);
}
"""

# Where a strand runs toward (or away from) the camera, a flat ribbon would be seen end-on and fold into a
# fan of slivers. There it fades out and soft round puffs of mist, which always face the camera, take over.
const PUFF_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
varying float along;
varying float seed;
varying float view_z;

void vertex() {
	// VERTEX is the puff's centre and UV the corner. UV2.x holds its radius in hundredths with a random seed
	// in the fraction, UV2.y how far along the stream it is (0 at the source, 1 near you).
	// Spread the corners out to face the camera.
	along = UV2.y;
	seed = fract(UV2.x);
	float radius = floor(UV2.x) / 100.0;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 c = UV * 2.0 - 1.0;
	float ang = seed * 6.2832;
	c = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang))) * c;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	wp += (right * c.x + up * c.y) * radius;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
	view_z = -(VIEW_MATRIX * vec4(wp, 1.0)).z;
}

// A hash that stays smooth for big inputs (sin() of a big number breaks into squares on graphics cards).
float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r2 = dot(c, c);
	// Round and soft, fading to nothing at the edge of the square.
	float body = clamp((exp(-r2 * 2.6) - exp(-2.6)) / (1.0 - exp(-2.6)), 0.0, 1.0);
	// Swirling wisps inside each puff, turning slowly, different in every puff.
	float time = mod(TIME, 2000.0);
	float sw = time * (0.25 + 0.2 * seed);
	vec2 q = mat2(vec2(cos(sw), sin(sw)), vec2(-sin(sw), cos(sw))) * c;
	float n = fbm(q * 1.6 + seed * 37.0 + vec2(0.0, time * 0.15));
	float shape = body * smoothstep(0.3, 0.85, n + body * 0.2);
	// Thin in at the source, fade out near you.
	float ends = smoothstep(0.0, 0.12, along) * (1.0 - smoothstep(0.7, 1.0, along));
	// Soft where it meets the ground (depth fade).
	float scene_d = texture(depth_tex, SCREEN_UV).r;
	vec4 sv = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_d, 1.0);
	float scene_z = -sv.z / sv.w;
	float soft = clamp((scene_z - view_z) / 0.8, 0.0, 1.0);
	ALBEDO = mix(COLOR.rgb, vec3(1.0), 0.2 * shape * (1.0 - along));
	ALPHA = clamp(shape * ends * soft * mix(0.32, 0.16, along) * COLOR.a, 0.0, 1.0);   // faint each: the overlapping puffs build up the mist
}
"""

const COLOURS := {
	"food": Color(1.0, 0.82, 0.25), "water": Color(0.35, 0.7, 1.0), "resource": Color(0.72, 0.95, 0.92),
	"relic": Color(1.0, 0.92, 0.55), "danger": Color(1.0, 0.25, 0.2), "home": Color(0.75, 0.55, 1.0),
}

var m: Main
var time_left := 0.0
var cool := 0.0
var sources: Array = []        # [Node3D or null, fixed position, colour]
var trails: Array = []         # at a termite mound: [place, colour], each drawn along the way there through the tunnels
var trail_paths: Array = []    # [way (far end first), colour], worked out again every TRAIL_EVERY
var trail_t := 0.0
var told_mound := false
var im: ImmediateMesh
var ribbon_mat: ShaderMaterial
var puff_mat: ShaderMaterial
var mi: MeshInstance3D
var tint: ColorRect
var told := false
var clock := 0.0

func setup(main: Main) -> void:
	m = main
	make_mesh()
	var layer := CanvasLayer.new()
	layer.layer = -1   # under the HUD
	add_child(layer)
	tint = ColorRect.new()
	tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tint.color = Color(0.25, 0.1, 0.35, 0.0)
	layer.add_child(tint)

# Z was pressed.
func smell() -> void:
	if time_left > 0.0:
		return
	if cool > 0.0:
		m.show_message("Your antennae need a moment before you can smell again.")
		return
	gather()
	time_left = DURATION
	trail_t = 0.0
	mi.visible = true
	if not told:
		told = true
		m.show_message("You taste the air. Yellow: food. Blue: water. Pale teal: resources. Dye pigments: their own colour. Gold: relic. Red: danger. Violet: home. Follow a streak back to its source.")
	elif not trails.is_empty() and not told_mound:
		told_mound = true
		m.show_message("In a termite mound the scent follows the tunnels: amber leads to the queen, cream to the nearest nursery that is not spoiled yet.")
	elif sources.is_empty() and trails.is_empty():
		m.show_message("You smell nothing interesting nearby.")

func gather() -> void:
	sources.clear()
	trails = m.mound_raid.trails() if m.mound_raid != null else []
	var here := m.ant.global_position
	var found := {}
	for k in COLOURS:
		found[k] = []
	var dyes: Array = []
	for node in Registry.of("pickups"):
		var p := node as Pickup
		if p == null or p.amount <= 0:
			continue
		if Pigments.KINDS.has(p.kind):
			dyes.append(p)   # dye pigments smell of their own colour
			continue
		var kind := "food" if p.kind == "sugar" else ("relic" if p.kind == "relic" else "resource")
		found[kind].append(p)
	dyes = dyes.filter(func(n: Node3D) -> bool: return n.global_position.distance_to(here) < RANGE)
	dyes.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(here) < b.global_position.distance_squared_to(here))
	for i in mini(dyes.size(), PER_KIND):
		sources.append([dyes[i], dyes[i].global_position, Pickup.KINDS[dyes[i].kind]["color"]])
	for node in Registry.of("finds"):
		var f := node as Find
		if f == null or not f.ready_to_give():
			continue
		found["water" if f.kind == "dew" else "food"].append(f)
	for node in Registry.of("creatures"):
		var c := node as Creature
		if c == null or c.health <= 0.0 or c is Firefly:
			continue
		found["danger"].append(c)
	if is_instance_valid(m.queen):
		found["home"].append(m.queen)
	for k in found:
		var list: Array = found[k].filter(func(n: Node3D) -> bool: return is_instance_valid(n) and n.global_position.distance_to(here) < RANGE)
		list.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(here) < b.global_position.distance_squared_to(here))
		for i in mini(list.size(), PER_KIND):
			sources.append([list[i], list[i].global_position, COLOURS[k]])
	# Pools and lakes.
	var pools := 0
	for p in m.water.built_water:
		if not (p is Dictionary and p.has("x") and p.has("z")):
			continue   # rivers have no single middle
		var pos := Vector3(float(p["x"]), 0.0, float(p["z"]))
		pos.y = m.terrain.ground_height(pos.x, pos.z) + 1.0
		if pos.distance_to(here) < RANGE and pools < 3:
			pools += 1
			sources.append([null, pos, COLOURS["water"]])

func _process(delta: float) -> void:
	clock += delta
	cool -= delta
	if time_left <= 0.0:
		tint.color.a = move_toward(tint.color.a, 0.0, delta * 0.6)
		return
	time_left -= delta
	var fade := clampf(minf(time_left, DURATION - time_left) / 0.8, 0.0, 1.0)
	tint.color.a = 0.24 * fade
	if time_left <= 0.0:
		mi.visible = false
		cool = COOLDOWN
		return
	var ant_pos := m.ant.global_position + Vector3(0, 0.5, 0)
	var list: Array = []
	for src_info in sources:
		var node = src_info[0]
		var src: Vector3 = src_info[1]
		if node != null and is_instance_valid(node):
			src = (node as Node3D).global_position
		list.append([src, src_info[2]])
	trail_t -= delta
	if trail_t <= 0.0:
		trail_t = TRAIL_EVERY
		trail_paths.clear()
		for tr in trails:
			var way := rounded(m.mound_raid.trail(tr[0]))
			if way.size() >= 2:
				trail_paths.append([way, tr[1]])
	for tp in trail_paths:
		var way: PackedVector3Array = tp[0]
		list.append([way[0], tp[1], way])
	draw(list, ant_pos, fade)

func make_mesh() -> void:
	im = ImmediateMesh.new()
	mi = MeshInstance3D.new()
	mi.mesh = im
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	mat.shader = sh
	ribbon_mat = mat
	puff_mat = ShaderMaterial.new()
	var psh := Shader.new()
	psh.code = PUFF_SHADER
	puff_mat.shader = psh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 200.0
	mi.visible = false
	add_child(mi)

# Draws every streak, flowing toward `to`: [source position, colour] each, or [source, colour, way] for one
# that follows a way (points from the source toward you) instead of a straight line.
func draw(list: Array, to: Vector3, fade: float) -> void:
	im.clear_surfaces()
	if list.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	var cam_pos := cam.global_position if cam != null else to + Vector3(0, 3, 6)
	var puffs: Array = []   # [centre, radius, along, seed, colour], drawn after the ribbons
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, ribbon_mat)
	for item in list:
		var src: Vector3 = item[0]
		var col: Color = item[1]
		var way: PackedVector3Array = item[2] if item.size() > 2 else PackedVector3Array()
		var routed := way.size() >= 2
		var cum := PackedFloat32Array()
		var dir := Vector3.ZERO
		var length := 0.0
		var near := 1.0
		if routed:
			cum.append(0.0)
			for i in range(1, way.size()):
				cum.append(cum[i - 1] + way[i - 1].distance_to(way[i]))
			length = cum[cum.size() - 1]
			if length < 1.5:
				continue
		else:
			var off := to - src
			var dist := off.length()
			if dist < 1.5:
				continue
			dir = off / dist
			length = maxf(minf(dist - 4.0, PLUME), 1.5)   # stops a few steps short of you, so it never fills your view
			# As you close in on the source the streak thins away gently instead of snapping off.
			near = smoothstep(4.0, 10.0, dist)
			if near < 0.001:
				continue
		var amp := 0.3 if routed else 1.0   # along a tunnel the mist keeps close to the way
		var side0 := Vector3.RIGHT
		var phase := src.x * 0.37 + src.z * 0.21
		for k in STRANDS:
			var ko := float(k) * PI   # the strands weave on opposite sides
			var pts := PackedVector3Array()
			for i in POINTS:
				var t := float(i) / float(POINTS - 1)
				var base := src + dir * length * t
				var d := dir
				if routed:
					var at := along(way, cum, length * t)
					base = at[0]
					d = at[1]
				var side := d.cross(Vector3.UP)
				side = side.normalized() if side.length() >= 0.01 else Vector3.RIGHT
				if i == 0:
					side0 = side
				var lift := side.cross(d).normalized()
				if lift.y < 0.0:
					lift = -lift
				# Rises off the source, then drifts toward you in a slow, wind-blown S, the two strands winding round each other.
				var curl := sin(t * 4.5 - clock * 0.55 + phase) * (0.2 + 1.0 * t) * amp
				var twist := t * 4.0 - clock * 0.8 + phase + ko
				var weave := (0.12 + 0.35 * t) * amp
				var p := base + side * (curl + cos(twist) * weave)
				p += lift * (sin(twist) * weave * 0.6)
				if routed:
					p.y += 0.15 * sin(t * 4.0 + clock * 0.7 + phase)
				else:
					p.y += 0.3 + 0.9 * smoothstep(0.0, 0.5, t) + 0.35 * sin(t * 4.0 + clock * 0.7 + phase) * t
				pts.append(p)
			var wk := 0.6 if routed else 1.0
			var w0 := WIDTH_START * wk * (1.0 if k == 0 else 0.7)
			var w1 := WIDTH_END * wk * (1.0 if k == 0 else 0.65)
			var c := Color(col.r, col.g, col.b, fade * near * (1.0 if k == 0 else 0.7))
			var lid := length + float(k) * 3.1   # UV2.y: length, also a per-strand seed
			# Turn the ribbon to face the camera point by point. Each point's sideways direction is kept on
			# the same side as the one before (no sudden flip), and where the strand points at the camera
			# (no clear sideways) it keeps the previous one, so the ribbon bends round smoothly.
			var lefts := PackedVector3Array()
			var widths := PackedFloat32Array()
			var tans := PackedVector3Array()
			var prev := Vector3.ZERO
			for i in POINTS:
				var tan := (pts[mini(i + 1, POINTS - 1)] - pts[maxi(i - 1, 0)]).normalized()
				var to_cam := (cam_pos - pts[i]).normalized()
				var sd := tan.cross(to_cam)
				var l := sd.length()
				if prev == Vector3.ZERO:
					prev = side0 if l < 0.05 else sd / l
				if l < 0.05:
					sd = prev
				else:
					sd /= l
					if sd.dot(prev) < 0.0:
						sd = -sd
					sd = prev.lerp(sd, clampf(l * 4.0, 0.0, 1.0)).normalized()   # nearly end-on: lean on the last direction
				prev = sd
				lefts.append(sd)
				tans.append(tan)
				var t := float(i) / float(POINTS - 1)
				var w := lerpf(w0, w1, sqrt(t))
				# On a tight bend the inner edge would cross over itself: keep the ribbon narrower than the bend.
				if i > 0 and i < POINTS - 1:
					var a0 := (pts[i] - pts[i - 1])
					var a1 := (pts[i + 1] - pts[i])
					var ang := a0.angle_to(a1)
					if ang > 0.001:
						w = minf(w, 0.9 * (a0.length() + a1.length()) * 0.5 / ang)
				widths.append(w)
			# Puffs where the strand runs toward or away from the camera (the ribbon fades out there).
			var shift := fposmod(clock * DRIFT + float(k) * 0.5, 1.0)
			for j in PUFFS:
				var tp := (float(j) + shift) / float(PUFFS)
				var f := tp * float(POINTS - 1)
				var i0 := mini(int(f), POINTS - 2)
				var fr := f - float(i0)
				var pp := pts[i0].lerp(pts[i0 + 1], fr)
				var tn := tans[i0].lerp(tans[i0 + 1], fr).normalized()
				var endon := smoothstep(0.5, 0.85, absf(tn.dot((cam_pos - pp).normalized())))
				if endon < 0.01:
					continue
				var sdp := fposmod((float(j) - floor(clock * DRIFT + float(k) * 0.5)) * 0.6180339 + float(k) * 0.37 + phase * 0.11, 1.0)
				var rad := lerpf(w0, w1, sqrt(tp)) * 0.9
				puffs.append([pp, rad, tp, sdp, Color(c.r, c.g, c.b, c.a * endon * 0.4)])   # faint: seen end-on, many puffs stack up
			# Smooth the widths a little so a narrowed bend eases in and out.
			for pass_ in 2:
				for i in range(1, POINTS - 1):
					widths[i] = minf(widths[i], (widths[i - 1] + widths[i] * 2.0 + widths[i + 1]) * 0.25 + 0.02)
			for i in POINTS - 1:
				var t0 := float(i) / float(POINTS - 1)
				var t1 := float(i + 1) / float(POINTS - 1)
				var la := pts[i] - lefts[i] * widths[i]
				var ra := pts[i] + lefts[i] * widths[i]
				var lb := pts[i + 1] - lefts[i + 1] * widths[i + 1]
				var rb := pts[i + 1] + lefts[i + 1] * widths[i + 1]
				vtx(la, tans[i], Vector2(0, t0), Vector2(widths[i], lid), c)
				vtx(ra, tans[i], Vector2(1, t0), Vector2(widths[i], lid), c)
				vtx(rb, tans[i + 1], Vector2(1, t1), Vector2(widths[i + 1], lid), c)
				vtx(la, tans[i], Vector2(0, t0), Vector2(widths[i], lid), c)
				vtx(rb, tans[i + 1], Vector2(1, t1), Vector2(widths[i + 1], lid), c)
				vtx(lb, tans[i + 1], Vector2(0, t1), Vector2(widths[i + 1], lid), c)
	im.surface_end()
	if not puffs.is_empty():
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, puff_mat)
		for pf in puffs:
			puff(pf[0], pf[1], pf[2], pf[3], pf[4])
		im.surface_end()

# One camera-facing puff: a square whose corners the shader spreads out to face you.
func puff(p: Vector3, size: float, t: float, sd: float, c: Color) -> void:
	for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		# UV2: x packs the radius (in hundredths) with the seed in its fraction, y is how far along it is.
		vtx(p, Vector3.UP, corner, Vector2(floorf(size * 100.0) + minf(sd, 0.999), t), c)

# The point `s` along a way (cum: the length up to each of its points), and the direction it runs there.
static func along(way: PackedVector3Array, cum: PackedFloat32Array, s: float) -> Array:
	var i := 1
	while i < way.size() - 1 and cum[i] < s:
		i += 1
	var seg := maxf(cum[i] - cum[i - 1], 0.0001)
	var f := clampf((s - cum[i - 1]) / seg, 0.0, 1.0)
	return [way[i - 1].lerp(way[i], f), (way[i] - way[i - 1]).normalized()]

# A way with its corners rounded off (two passes of cutting each corner), keeping both ends.
static func rounded(way: PackedVector3Array) -> PackedVector3Array:
	var cur := way
	for _pass in 2:
		if cur.size() < 3:
			return cur
		var out := PackedVector3Array([cur[0]])
		for i in cur.size() - 1:
			if i > 0:
				out.append(cur[i].lerp(cur[i + 1], 0.25))
			if i < cur.size() - 2:
				out.append(cur[i].lerp(cur[i + 1], 0.75))
		out.append(cur[cur.size() - 1])
		cur = out
	return cur

func vtx(p: Vector3, tang: Vector3, uv: Vector2, uv2: Vector2, c: Color) -> void:
	im.surface_set_normal(tang)
	im.surface_set_uv(uv)
	im.surface_set_uv2(uv2)
	im.surface_set_color(c)
	im.surface_add_vertex(p)
