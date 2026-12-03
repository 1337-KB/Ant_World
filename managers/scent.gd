class_name Scent
extends Node

# Scent sense. Press Z to taste the air with your antennae: for a few seconds, streaks of coloured mist
# rise from things nearby and drift toward you, so you can follow them back to their source. The world
# goes a little dim and purple while you smell, so the streaks stand out.
#
# How the mist is drawn (the way games draw smoke trails): each scent is one continuous ribbon from its
# source to you, made of two strands that weave round each other. The ribbon always turns to face the
# camera, and a shader scrolls two layers of noise along it toward you, so the mist visibly flows. The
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

const RANGE := 80.0
const DURATION := 8.0
const COOLDOWN := 4.0
const PER_KIND := 6           # the nearest few of each kind
const PLUME := 22.0           # how far a streak reaches toward you
const POINTS := 28            # points along each strand
const STRANDS := 2            # strands in each streak, weaving round each other
const WIDTH_START := 0.3     # half-width at the source...
const WIDTH_END := 0.95        # ...spreading to this near you

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
uniform float flow_speed = 0.55;
varying float along;
varying float view_z;
varying float head;

void vertex() {
	// NORMAL carries the direction the strand runs. Widen it sideways to that and to the camera.
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 tang = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 side = cross(tang, to_cam);
	float l = length(side);
	side = l > 0.001 ? side / l : vec3(0.0, 1.0, 0.0);
	// Keep the side pointing the same way all along the strand (no flips into a bow-tie twist).
	if (dot(side, vec3(0.0, 1.0, 0.0)) < 0.0) {
		side = -side;
	}
	// Where the strand points nearly at the camera it gets narrow on screen, so fade it a little there.
	head = 1.0 - 0.4 * smoothstep(0.85, 0.98, abs(dot(tang, to_cam)));
	wp += side * (UV.x * 2.0 - 1.0) * UV2.x;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
	along = UV.y;
	view_z = -(VIEW_MATRIX * vec4(wp, 1.0)).z;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	float t = UV.y;
	float across = UV.x * 2.0 - 1.0;
	float len = UV2.y;                      // strand length, so the noise is not stretched on long strands
	float s = t * len * 0.35;               // distance along, in noise units
	float seed = COLOR.a * 0.0 + UV2.y * 0.13;
	// Two layers of noise flowing toward you at different speeds and sizes, one warping the other.
	vec2 q = vec2(across * 0.9, s - TIME * flow_speed);
	float warp = fbm(q * 1.3 + vec2(seed, 0.0));
	float n = fbm(vec2(across * 1.4 + warp * 1.2, s * 1.6 - TIME * flow_speed * 1.6) + vec2(seed * 3.0, 0.0));
	float n2 = fbm(vec2(across * 2.6, s * 3.2 - TIME * flow_speed * 2.4) + 4.0);
	float mist = n * 0.75 + n2 * 0.35;
	// Soft across the width; the noise erodes the edges more and more along the strand.
	float body = 1.0 - across * across;
	body *= body;
	float erode = mix(0.3, 0.5, t);
	float shape = smoothstep(erode, erode + 0.3, mist * (0.55 + body * 0.8));
	// Gaps open up in the mist as it drifts, so it reads as wisps, not a tube.
	shape *= mix(1.0, smoothstep(0.3, 0.6, n2 + 0.15), 0.35 + 0.3 * t);
	// Thin in at the source, fade out near you.
	float ends = smoothstep(0.02, 0.14, t) * (1.0 - smoothstep(0.72, 1.0, t));
	// Soft where it meets the ground (depth fade).
	float scene_d = texture(depth_tex, SCREEN_UV).r;
	vec4 sv = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_d, 1.0);
	float scene_z = -sv.z / sv.w;
	float soft = clamp((scene_z - view_z) / 0.8, 0.0, 1.0);
	float a = shape * ends * soft * head * mix(0.7, 0.45, t);
	// A brighter, whiter core where the mist is dense.
	ALBEDO = mix(COLOR.rgb, vec3(1.0), 0.12 * (1.0 - t));
	ALPHA = clamp(a * COLOR.a, 0.0, 1.0);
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
var im: ImmediateMesh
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
	mi.visible = true
	if not told:
		told = true
		m.show_message("You taste the air. Yellow: food. Blue: water. Pale teal: resources. Dye pigments: their own colour. Gold: relic. Red: danger. Violet: home. Follow a streak back to its source.")
	elif sources.is_empty():
		m.show_message("You smell nothing interesting nearby.")

func gather() -> void:
	sources.clear()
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
	draw(list, ant_pos, fade)

func make_mesh() -> void:
	im = ImmediateMesh.new()
	mi = MeshInstance3D.new()
	mi.mesh = im
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	mat.shader = sh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 200.0
	mi.visible = false
	add_child(mi)

# Draws every streak: [source position, colour] each, flowing toward `to`.
func draw(list: Array, to: Vector3, fade: float) -> void:
	im.clear_surfaces()
	if list.is_empty():
		return
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for item in list:
		var src: Vector3 = item[0]
		var col: Color = item[1]
		var off := to - src
		var dist := off.length()
		if dist < 1.5:
			continue
		var dir := off / dist
		var side := dir.cross(Vector3.UP)
		if side.length() < 0.01:
			side = Vector3.RIGHT
		side = side.normalized()
		var lift := side.cross(dir).normalized()
		if lift.y < 0.0:
			lift = -lift
		var length := minf(dist - 4.0, PLUME)   # stops a few steps short of you, so it never fills your view
		if length < 1.5:
			continue
		var phase := src.x * 0.37 + src.z * 0.21
		for k in STRANDS:
			var ko := float(k) * PI   # the strands weave on opposite sides
			var pts := PackedVector3Array()
			for i in POINTS:
				var t := float(i) / float(POINTS - 1)
				# Rises off the source, then drifts toward you in a slow, wind-blown S, the two strands winding round each other.
				var curl := sin(t * 4.5 - clock * 0.55 + phase) * (0.2 + 1.0 * t)
				var twist := t * 4.0 - clock * 0.8 + phase + ko
				var weave := 0.12 + 0.35 * t
				var p := src + dir * length * t
				p += side * (curl + cos(twist) * weave)
				p += lift * (sin(twist) * weave * 0.6)
				p.y += 0.3 + 0.9 * smoothstep(0.0, 0.5, t) + 0.35 * sin(t * 4.0 + clock * 0.7 + phase) * t
				pts.append(p)
			var w0 := WIDTH_START * (1.0 if k == 0 else 0.7)
			var w1 := WIDTH_END * (1.0 if k == 0 else 0.65)
			var c := Color(col.r, col.g, col.b, fade * (1.0 if k == 0 else 0.7))
			for i in POINTS - 1:
				var t0 := float(i) / float(POINTS - 1)
				var t1 := float(i + 1) / float(POINTS - 1)
				var tan0 := (pts[mini(i + 1, POINTS - 1)] - pts[maxi(i - 1, 0)]).normalized()
				var tan1 := (pts[mini(i + 2, POINTS - 1)] - pts[i]).normalized()
				var wa := lerpf(w0, w1, sqrt(t0))
				var wb := lerpf(w0, w1, sqrt(t1))
				var lid := length + float(k) * 3.1   # UV2.y: length, also a per-strand seed
				vtx(pts[i], tan0, Vector2(0, t0), Vector2(wa, lid), c)
				vtx(pts[i], tan0, Vector2(1, t0), Vector2(wa, lid), c)
				vtx(pts[i + 1], tan1, Vector2(1, t1), Vector2(wb, lid), c)
				vtx(pts[i], tan0, Vector2(0, t0), Vector2(wa, lid), c)
				vtx(pts[i + 1], tan1, Vector2(1, t1), Vector2(wb, lid), c)
				vtx(pts[i + 1], tan1, Vector2(0, t1), Vector2(wb, lid), c)
	im.surface_end()

func vtx(p: Vector3, tang: Vector3, uv: Vector2, uv2: Vector2, c: Color) -> void:
	im.surface_set_normal(tang)
	im.surface_set_uv(uv)
	im.surface_set_uv2(uv2)
	im.surface_set_color(c)
	im.surface_add_vertex(p)
