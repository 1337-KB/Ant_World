class_name Butterflies
extends Node3D

# Butterflies over the plains by day: a handful drifting about you, each on its own, fluttering low over the grass and flowers,
# now and then settling to rest with their wings slowly opening and closing, and lifting away if you come too
# close. Four kinds: cabbage whites, brimstones (yellow), painted ladies (orange with dark tips) and common blues.
#
# Pure scenery, cheap to run: one shared mesh drawn once for all of them (a MultiMesh), the wing beat done on the
# graphics card. They live only around you, and only where the land is plains: as you walk, the ones left behind
# are moved to new spots of plains around you. At dusk and in the rain they go down into the grass (hidden), and
# come out again in the morning. main.gd makes one; it runs itself.

const MAX := 10               # at most this many at once
const NEAR := 12.0            # they appear between NEAR and FAR from you (out of sight at first, mostly)
const FAR := 55.0
const APART := 14.0           # a new one appears at least this far from every other (each is on its own)
const LEAVE := 60.0           # one farther than this from you is moved to a new spot
const WING := 1.3             # half the wingspan, in ant lengths (as big, to an ant, as a dragonfly)
const SPEED := 3.2
const FLEE := 4.0             # closer than this, they lift away from you
const DAY_START := 0.04       # day_time when they come out (just after sunrise), and when they go in
const DAY_END := 0.46

# Species: wing colour (multiplied by the pattern painted on the wing) and how common.
const KINDS := [
	[Color(0.97, 0.96, 0.9), 3.0],    # cabbage white
	[Color(1.0, 0.9, 0.35), 2.0],     # brimstone
	[Color(0.98, 0.55, 0.18), 2.0],   # painted lady
	[Color(0.45, 0.62, 1.0), 1.5],    # common blue
]

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
// INSTANCE_CUSTOM: x the wing beat's phase, y how fast it beats, z 1 while resting (slow open and close)
varying vec3 tint;
void vertex() {
	float ph = INSTANCE_CUSTOM.x;
	float sp = INSTANCE_CUSTOM.y;
	float rest = INSTANCE_CUSTOM.z;
	float s = sin(TIME * mix(sp, 1.6, rest) + ph);
	// Flying: the wings beat from a little below level to nearly closed above the back. Resting: they open and
	// close slowly, mostly held up.
	float open = mix(mix(-0.25, 1.35, 0.5 + 0.5 * s), mix(0.9, 1.5, 0.5 + 0.5 * s), rest);
	float side = sign(VERTEX.x);
	float ax = abs(VERTEX.x);
	if (ax > 0.06) {
		VERTEX.x = side * ax * cos(open);
		VERTEX.y += ax * sin(open);
		NORMAL = vec3(-side * sin(open), cos(open), 0.0);   // the wing's face turns with it
	}
	tint = COLOR.rgb;
}
void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;   // lit the same from below as from above
	}
	ALBEDO = tint;
	ROUGHNESS = 0.75;
	BACKLIGHT = tint * 0.5;   // thin wings: the sun shows through them
}
"""

var m: Main
var mm: MultiMesh
var flies: Array = []         # each: {"pos", "vel", "goal", "ground", "ground_t", "rest", "kind", "phase", "beat", "out"}
var rng := RandomNumberGenerator.new()
var shown := 0.0              # 0 to 1: how many of MAX are out (day, no rain, plains around you)
var check_t := 0.0
var plains_share := 0.0

func _ready() -> void:
	rng.randomize()
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = SHADER
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = build_mesh()
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 200.0
	add_child(mi)
	for i in MAX:
		var w := 0.0
		for kd in KINDS:
			w += float(kd[1])
		var roll := rng.randf() * w
		var kind := 0
		for k in KINDS.size():
			roll -= float(KINDS[k][1])
			if roll <= 0.0:
				kind = k
				break
		# Each flutters to its own rhythm (wob: the wobble's speeds), so no two move alike.
		flies.append({"pos": Vector3.ZERO, "vel": Vector3.ZERO, "goal": Vector3.ZERO, "ground": 0.0, "ground_t": 0.0,
			"rest": 0.0, "kind": kind, "phase": rng.randf() * TAU, "beat": rng.randf_range(14.0, 20.0), "out": false,
			"wob": Vector3(rng.randf_range(2.0, 4.2), rng.randf_range(3.0, 5.5), rng.randf_range(1.8, 3.6))})

# A butterfly seen from above, flying towards -Z: a thin dark body and two pairs of wings, each wing a fan of
# triangles so it can bend at the body (the shader). The wing pattern is in the vertex colours: pale (multiplied by
# the species colour) with darker edges and tips and a small spot; the body is dark whatever the species.
func build_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var body := Color(0.08, 0.07, 0.06)
	var edge := Color(0.35, 0.33, 0.3)
	var spot := Color(0.15, 0.13, 0.12)
	# Outline of the right forewing and hindwing (x out from the body, z along it), from the body round to the body.
	var fore := [Vector2(0.05, -0.15), Vector2(0.25, -0.42), Vector2(0.5, -0.64), Vector2(0.8, -0.76), Vector2(1.06, -0.78),
		Vector2(1.25, -0.7), Vector2(1.32, -0.55), Vector2(1.28, -0.36), Vector2(1.12, -0.18), Vector2(0.8, -0.04), Vector2(0.05, 0.02)]
	var hind := [Vector2(0.05, 0.02), Vector2(0.45, 0.0), Vector2(0.8, 0.07), Vector2(0.98, 0.25), Vector2(1.0, 0.45),
		Vector2(0.88, 0.64), Vector2(0.62, 0.78), Vector2(0.38, 0.74), Vector2(0.18, 0.55), Vector2(0.05, 0.3)]
	for wing in [fore, hind]:
		var root := Vector2(0.05, (wing[0].y + wing[wing.size() - 1].y) * 0.5)
		for side in [1.0, -1.0]:
			for i in wing.size() - 1:
				var a: Vector2 = wing[i]
				var b: Vector2 = wing[i + 1]
				for p: Vector2 in [root, a, b]:
					v.append(Vector3(p.x * side * WING, 0.0, p.y * WING))
					var d := p.length()
					var col := Color(1, 1, 1).lerp(edge, smoothstep(0.85, 1.25, d))
					if wing == fore and p.x > 1.1:
						col = edge.darkened(0.3)   # dark tips on the forewings
					if p == root:
						col = Color(0.85, 0.85, 0.8)
					c.append(col)
			# A small dark spot on each forewing.
			if wing == fore:
				var sc := Vector2(0.78, -0.42)
				for k in 6:
					var a0 := TAU * float(k) / 6.0
					var a1 := TAU * float(k + 1) / 6.0
					for p: Vector2 in [sc, sc + Vector2(cos(a0), sin(a0)) * 0.09, sc + Vector2(cos(a1), sin(a1)) * 0.09]:
						v.append(Vector3(p.x * side * WING, 0.004, p.y * WING))
						c.append(spot)
	# The body: a slim diamond, with feelers.
	var body_pts := [Vector3(0, 0.02, -0.5), Vector3(0.05, 0.03, -0.1), Vector3(0, 0.02, 0.55), Vector3(-0.05, 0.03, -0.1)]
	for tri in [[0, 1, 2], [0, 2, 3]]:
		for i in tri:
			v.append((body_pts[i] as Vector3) * Vector3(1.0, 1.0, WING))
			c.append(body)
	for side in [1.0, -1.0]:
		for p in [Vector3(0.0, 0.03, -0.5 * WING), Vector3(0.22 * side, 0.12, -0.95 * WING), Vector3(0.2 * side, 0.12, -0.92 * WING)]:
			v.append(p)
			c.append(body)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	for i in c.size():
		c[i] = c[i].srgb_to_linear()   # (the shader takes linear colours)
	arrays[Mesh.ARRAY_COLOR] = c
	var normals := PackedVector3Array()
	normals.resize(v.size())
	normals.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# ---------- Each frame ----------

func _process(delta: float) -> void:
	if m == null or m.ant == null:
		return
	var a := m.ant.global_position
	check_t -= delta
	if check_t <= 0.0:
		check_t = 1.0
		plains_share = plains_around(a)
	var dt: float = m.atmos.day_time
	var day := DAY_START < dt and dt < DAY_END
	var want := plains_share if day and m.atmos.wet < 0.4 else 0.0
	shown = move_toward(shown, want, delta * 0.15)
	var count := int(round(shown * float(MAX)))
	var t := Time.get_ticks_msec() / 1000.0
	var drawn := 0
	for i in MAX:
		var f: Dictionary = flies[i]
		if i >= count:
			f["out"] = false
			continue
		if not f["out"] or Vector2(f["pos"].x - a.x, f["pos"].z - a.z).length() > LEAVE:
			if not place(f, a):
				continue
		step(f, a, delta, t)
		var vel: Vector3 = f["vel"]
		var yaw := atan2(-vel.x, -vel.z) if Vector2(vel.x, vel.z).length() > 0.05 else float(f.get("yaw", 0.0))
		f["yaw"] = yaw
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, clampf(vel.y * 0.15, -0.4, 0.4))
		mm.set_instance_transform(drawn, Transform3D(basis, f["pos"]))
		mm.set_instance_color(drawn, (KINDS[int(f["kind"])][0] as Color).srgb_to_linear())
		mm.set_instance_custom_data(drawn, Color(float(f["phase"]), float(f["beat"]), 1.0 if float(f["rest"]) > 0.0 else 0.0, 0.0))
		drawn += 1
	mm.visible_instance_count = drawn

# How much of the land around you is plains (0 to 1), from a few spots.
func plains_around(a: Vector3) -> float:
	var n := 0
	var hit := 0
	for r in [0.0, 25.0, 45.0]:
		for k in (1 if r == 0.0 else 6):
			var ang := TAU * float(k) / 6.0
			n += 1
			if m.terrain.biome_at(a.x + cos(ang) * r, a.z + sin(ang) * r) == Main.PLAINS:
				hit += 1
	return float(hit) / float(n)

# Puts a butterfly somewhere on the plains around you, over dry land. False if no spot was found this frame.
func place(f: Dictionary, a: Vector3) -> bool:
	for tries in 4:
		var ang := rng.randf() * TAU
		var d := rng.randf_range(NEAR, FAR)
		var x := a.x + cos(ang) * d
		var z := a.z + sin(ang) * d
		if m.terrain.biome_at(x, z) != Main.PLAINS or wet(x, z):
			continue
		var crowded := false
		for o: Dictionary in flies:
			if o != f and o["out"] and Vector2(o["pos"].x - x, o["pos"].z - z).length() < APART:
				crowded = true
				break
		if crowded:
			continue
		var g := m.terrain.ground_height(x, z)
		f["pos"] = Vector3(x, g + rng.randf_range(1.5, 4.0), z)
		f["ground"] = g
		f["ground_t"] = 0.5
		f["vel"] = Vector3.ZERO
		f["rest"] = 0.0
		f["goal"] = new_goal(f["pos"])
		f["out"] = true
		return true
	return false

## Over water: a lake, a pond or a river (with a margin). Butterflies keep to the grass.
func wet(x: float, z: float) -> bool:
	return m.terrain.near_pool(x, z, 1.3) or (m.terrain.streams != null and m.terrain.streams.near(x, z, 3.0))

func new_goal(p: Vector3) -> Vector3:
	for tries in 6:
		var ang := rng.randf() * TAU
		var d := rng.randf_range(3.0, 10.0)
		var x := p.x + cos(ang) * d
		var z := p.z + sin(ang) * d
		if wet(x, z) or m.terrain.biome_at(x, z) != Main.PLAINS:
			continue
		return Vector3(x, m.terrain.ground_height(x, z) + rng.randf_range(1.0, 4.0), z)
	return Vector3(p.x, m.terrain.ground_height(p.x, p.z) + 2.0, p.z)   # (nowhere dry nearby: hover here)

# A fluttering, wandering flight: towards a goal with a jittery wobble, now and then settling on the grass.
func step(f: Dictionary, a: Vector3, delta: float, t: float) -> void:
	var p: Vector3 = f["pos"]
	f["ground_t"] = float(f["ground_t"]) - delta
	if float(f["ground_t"]) <= 0.0:
		f["ground_t"] = 0.5
		f["ground"] = m.terrain.ground_height(p.x, p.z)
		if wet(p.x, p.z) and float(f["rest"]) <= 0.0:
			f["goal"] = new_goal(p)   # drifted out over water: back to the grass
	var ground: float = f["ground"]
	var away := p - a
	var scared := away.length() < FLEE
	if float(f["rest"]) > 0.0:
		f["rest"] = float(f["rest"]) - delta
		if scared:
			f["rest"] = 0.0
			f["vel"] = (away.normalized() + Vector3.UP).normalized() * SPEED * 1.5
		return
	var to_goal: Vector3 = f["goal"] - p
	if to_goal.length() < 1.0:
		if rng.randf() < 0.18:
			f["rest"] = rng.randf_range(2.5, 7.0)   # settles on the grass for a while
			f["pos"] = Vector3(p.x, ground + 0.7, p.z)
			f["vel"] = Vector3.ZERO
			return
		f["goal"] = new_goal(p)
		to_goal = f["goal"] - p
	var ph: float = f["phase"]
	var wb: Vector3 = f["wob"]
	var wobble := Vector3(sin(t * wb.x + ph), sin(t * wb.y + ph * 1.7) * 0.8, cos(t * wb.z + ph * 0.6)) * 1.6
	var want := to_goal.normalized() * SPEED + wobble
	if scared:
		want = (away.normalized() + Vector3.UP * 0.8).normalized() * SPEED * 1.8
	var vel: Vector3 = f["vel"]
	vel = vel.lerp(want, 1.0 - exp(-3.0 * delta))
	p += vel * delta
	p.y = clampf(p.y, ground + 0.6, ground + 7.0)
	f["vel"] = vel
	f["pos"] = p
