class_name Campfire
extends Node3D

# A campfire you craft and place (resin and leaf fiber): a ring of pebbles round a little tent of twigs and dry
# leaves. It is lit when you place it and burns for CAMPFIRE_START seconds; press E beside it to feed it a leaf fiber
# (more time). One that has burnt out can be relit the same way, at any time: it catches from the coals, a puff of
# sparks, and the flames build back up over a couple of seconds. A label beside it says what E will do. The stones keep it from spreading and it never burns you unless you
# stand in it.
#   - Light: it lights the ground round it, warm and flickering.
#   - Safety: no creature comes within FEAR of a lit campfire (creature.gd), so it is a safe spot at night.
#   - Updraft: hot air rises above it. Glide over it on a dandelion seed and you are lifted (travel.gd).
# Placeable.gd builds one of these for a placed campfire and keeps its fuel in stock["fuel"], so it is saved.

const START_FUEL := 300.0      # seconds it burns when placed
const FUEL_PER_FIBER := 90.0
const MAX_FUEL := 600.0
const FEAR := 9.0              # creatures keep this far away from a lit campfire
const LIFT_RADIUS := 3.0       # the column of rising air
const LIFT := 16.0             # how hard it lifts you while gliding over it
const LIFT_HEIGHT := 40.0
const BURN_RADIUS := 0.8

var owner_p: Placeable
var flames: Node3D
var light: OmniLight3D
var embers: CPUParticles3D
var glow: MeshInstance3D
var t := randf() * 10.0
static var player: Node3D       # your ant (main.gd), for the "[E]" label
const FEED_RANGE := 3.2         # main.gd uses the same distance for E
const IGNITE_TIME := 2.2        # seconds for the flames to build back up after relighting
var ignite := 1.0               # 0 just relit, 1 burning fully
var prompt: Label3D

func _notification(what: int) -> void:
	Registry.track_transform(self, "campfires", what)

# ---------- How it looks ----------
# Rough fieldstones of mixed sizes, sooted black on the side facing the fire, with moss on the outside;
# split logs and twigs with ridged bark, stacked in a teepee over two crossed logs, charred toward the
# fire with cracks that glow and breathe; a bed of pale ash with lumps of coal pulsing orange; flames,
# small flames on the logs, sparks that crackle up now and then, smoke; scattered charcoal, and a few
# spare twigs set beside it. All the glowing parts follow `power`, so it dies down to red coals.

const WOOD_SHADER := """
shader_type spatial;
uniform float power = 1.0;
uniform float time_off = 0.0;
varying float charv;
varying vec3 lp;
float h3(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float n3(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() { charv = COLOR.a; lp = VERTEX; }
void fragment() {
	vec3 bark = COLOR.rgb * 0.62;
	float grain = n3(lp * vec3(6.0, 1.2, 6.0)) * 0.5 + n3(lp * 18.0) * 0.5;
	bark *= 0.75 + 0.45 * grain;
	// Charred toward the fire: black, crazed into blocks like burnt wood.
	float blocks = n3(lp * vec3(9.0, 4.0, 9.0));
	float crack = 1.0 - smoothstep(0.03, 0.09, abs(blocks - 0.5));
	vec3 coal = vec3(0.035, 0.03, 0.028) * (0.7 + 0.6 * grain);
	float c = smoothstep(0.15, 0.85, charv);
	ALBEDO = mix(bark, coal, c);
	ROUGHNESS = mix(0.85, 0.6, c);
	float pulse = 0.65 + 0.35 * sin(TIME * 2.3 + time_off + lp.x * 3.0 + lp.z * 2.0) * n3(lp * 3.0 + TIME * 0.4);
	float glow = c * c * (crack * 0.9 + 0.12) * pulse * power;
	EMISSION = vec3(1.0, 0.32, 0.06) * glow * 3.5;
}
"""

const COAL_SHADER := """
shader_type spatial;
uniform float power = 1.0;
varying vec3 lp;
float h3(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float n3(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() { lp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float n = n3(lp * 7.0);
	float crack = 1.0 - smoothstep(0.02, 0.1, abs(n - 0.5));
	float breathe = 0.55 + 0.45 * n3(lp * 2.0 + vec3(0.0, TIME * 0.7, 0.0));
	ALBEDO = mix(vec3(0.04, 0.035, 0.03), vec3(0.42, 0.4, 0.37), smoothstep(0.65, 0.9, n3(lp * 13.0)) * 0.6);   // grey ash on the tops
	ROUGHNESS = 0.9;
	EMISSION = vec3(1.0, 0.28, 0.05) * (crack * 2.6 + 0.25) * breathe * power * 2.2;
}
"""

const ASH_SHADER := """
shader_type spatial;
uniform float power = 1.0;
varying vec3 lp;
varying float rim;
float h3(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float n3(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() { lp = VERTEX; rim = COLOR.r; }
void fragment() {
	float n = n3(lp * 5.0) * 0.6 + n3(lp * 17.0) * 0.4;
	vec3 ash = mix(vec3(0.16, 0.15, 0.14), vec3(0.6, 0.58, 0.55), n);
	ash = mix(ash, vec3(0.05, 0.045, 0.04), smoothstep(0.55, 0.0, rim) * 0.6);   // darker charcoal dust in the middle
	ALBEDO = ash;
	ROUGHNESS = 0.95;
	float hot = smoothstep(0.7, 0.0, rim) * smoothstep(0.55, 0.75, n3(lp * 9.0 + vec3(0.0, TIME * 0.3, 0.0)));
	EMISSION = vec3(1.0, 0.3, 0.05) * hot * power * 1.8;
}
"""

var wood_mat: ShaderMaterial
var coal_mat: ShaderMaterial
var ash_mat: ShaderMaterial
var small_flames: Array = []
var crackle: CPUParticles3D
var crackle_t := 1.0

static func shader_mat(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var mt := ShaderMaterial.new()
	mt.shader = sh
	return mt

# A log or twig from a to b with ridged bark, its far end (b) charred. Bark colour in the vertex colour,
# how charred in its alpha.
static func log_mesh(a: Vector3, b: Vector3, r0: float, r1: float, char_from: float, rng: RandomNumberGenerator, bark: Color, middle: bool = false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var axis := (b - a).normalized()
	var side := axis.cross(Vector3.UP if absf(axis.y) < 0.95 else Vector3.RIGHT).normalized()
	var up := side.cross(axis).normalized()
	var segs := 10
	var rows := 8
	var ridges := float(rng.randi_range(6, 10))
	var wob := rng.randf() * 10.0
	var ring := func(t: float, k: int) -> Vector3:
		var ang := TAU * float(k) / segs
		var r := lerpf(r0, r1, t) * (1.0 + 0.12 * sin(ang * ridges + t * 3.0 + wob) + 0.05 * sin(t * 17.0 + wob))
		return a.lerp(b, t) + (side * cos(ang) + up * sin(ang)) * r
	var col := func(t: float) -> Color:
		var c := bark
		if middle:
			c.a = clampf((0.5 - absf(t - 0.5)) * 2.0 * 1.6 - 0.45, 0.0, 1.0)   # burning in the middle, where it lies in the fire
		else:
			c.a = clampf((t - char_from) / maxf(1.0 - char_from, 0.01), 0.0, 1.0)
		return c
	for i in rows:
		var t0 := float(i) / rows
		var t1 := float(i + 1) / rows
		for k in segs:
			var p00: Vector3 = ring.call(t0, k)
			var p01: Vector3 = ring.call(t0, k + 1)
			var p10: Vector3 = ring.call(t1, k)
			var p11: Vector3 = ring.call(t1, k + 1)
			for v in [[p00, t0], [p11, t1], [p10, t1], [p00, t0], [p01, t0], [p11, t1]]:
				st.set_color(col.call(v[1]))
				st.add_vertex(v[0])
	# End caps: the cut face at a, the burnt end at b.
	for e in 2:
		var t := 0.0 if e == 0 else 1.0
		var cpos := a if e == 0 else b
		var cc: Color = col.call(t)
		if e == 0:
			cc = Color(0.62, 0.48, 0.32, 0.0)   # pale cut wood
		for k in segs:
			var q0: Vector3 = ring.call(t, k)
			var q1: Vector3 = ring.call(t, k + 1)
			for v in ([cpos, q0, q1] if e == 0 else [cpos, q1, q0]):
				st.set_color(cc)
				st.add_vertex(v)
	st.index()
	st.generate_normals()
	return st.commit()

func setup(p: Placeable, size: Vector3) -> void:
	owner_p = p
	var base := -size.y * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(p.global_position) if p.is_inside_tree() else 7
	wood_mat = shader_mat(WOOD_SHADER)
	wood_mat.set_shader_parameter("time_off", rng.randf() * 10.0)
	coal_mat = shader_mat(COAL_SHADER)
	ash_mat = shader_mat(ASH_SHADER)
	build_stones(base, rng)
	build_ash(base)
	build_wood(base, rng)
	build_coals(base, rng)
	build_bits(base, rng)
	flames = FlameFX.make(1.3, 2.3, 3)
	flames.position = Vector3(0, base + 0.15, 0)
	add_child(flames)
	# Little flames licking along the logs.
	for i in 3:
		var a := TAU * float(i) / 3.0 + rng.randf_range(-0.3, 0.3)
		var sf := FlameFX.make(0.45, 0.75, 2, false)
		sf.position = Vector3(cos(a) * 0.45, base + 0.12, sin(a) * 0.45)
		add_child(sf)
		small_flames.append(sf)
	embers = Effects.make(10, 1.8, 0.08, true,
		[Color(1.0, 0.85, 0.4, 1.0), Color(1.0, 0.4, 0.08, 0.9), Color(0.8, 0.1, 0.02, 0.0)], [1.0, 0.8, 0.0])
	embers.direction = Vector3.UP
	embers.spread = 25.0
	embers.initial_velocity_min = 2.0
	embers.initial_velocity_max = 4.0
	embers.gravity = Vector3(0.3, 0.6, 0.1)
	embers.position = Vector3(0, base + 0.6, 0)
	add_child(embers)
	# Now and then a log cracks and throws up a little burst of sparks.
	crackle = Effects.make(26, 1.2, 0.05, true,
		[Color(1.0, 0.9, 0.55, 1.0), Color(1.0, 0.45, 0.1, 0.9), Color(0.7, 0.1, 0.02, 0.0)], [1.0, 0.7, 0.0])
	crackle.one_shot = true
	crackle.explosiveness = 0.95
	crackle.emitting = false
	crackle.direction = Vector3.UP
	crackle.spread = 40.0
	crackle.initial_velocity_min = 3.0
	crackle.initial_velocity_max = 6.5
	crackle.gravity = Vector3(0.0, -3.0, 0.0)
	crackle.position = Vector3(0, base + 0.4, 0)
	add_child(crackle)
	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.58, 0.25)
	light.omni_range = 14.0
	light.shadow_enabled = false
	light.position = Vector3(0, base + 1.3, 0)
	add_child(light)
	prompt = Label3D.new()
	prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	prompt.no_depth_test = true
	prompt.font_size = 44
	prompt.pixel_size = 0.006
	prompt.outline_size = 10
	prompt.modulate = Color(1.0, 0.95, 0.85)
	prompt.position = Vector3(0, base + 2.4, 0)
	prompt.visible = false
	add_child(prompt)
	if not p.stock.has("fuel"):
		p.stock["fuel"] = START_FUEL
	Registry.add(self, "campfires")

func build_stones(base: float, rng: RandomNumberGenerator) -> void:
	var n := 12
	var sm := StandardMaterial3D.new()
	sm.vertex_color_use_as_albedo = true
	sm.vertex_color_is_srgb = true
	sm.roughness = 0.92
	for i in n:
		var a := TAU * float(i) / n + rng.randf_range(-0.12, 0.12)
		var r := rng.randf_range(0.2, 0.32)
		var rock: Dictionary = RockMaker.make(rng, r)
		var yaw := rng.randf() * TAU
		var to_fire := Basis(Vector3.UP, -yaw) * -Vector3(cos(a), 0.0, sin(a))   # toward the fire, in the stone's own space
		var g := rng.randf_range(0.55, 0.75)
		var mi := MeshInstance3D.new()
		mi.mesh = stain(rock["mesh"], to_fire, g, rng.randf() < 0.55)
		mi.material_override = sm
		var dist := 1.08 + rng.randf_range(-0.06, 0.08)
		mi.position = Vector3(cos(a) * dist, base + r * 0.35, sin(a) * dist)
		mi.rotation.y = yaw
		add_child(mi)

# Paints a stone: soot on the faces turned to the fire (thickest low down, where the flames lick it) and,
# on some stones, moss on the top of the outer side.
static func stain(mesh: ArrayMesh, to_fire: Vector3, g: float, mossy: bool) -> ArrayMesh:
	var arr := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var top := -INF
	for v in verts:
		top = maxf(top, v.y)
	for k in verts.size():
		var nrm := norms[k]
		var c := cols[k] * g
		c.a = 1.0
		var facing := clampf(nrm.dot(to_fire), 0.0, 1.0)
		var low := 1.0 - clampf(verts[k].y / maxf(top, 0.01), 0.0, 1.0) * 0.5
		c = c.lerp(Color(0.05, 0.04, 0.035), clampf(facing * 1.3 * low, 0.0, 0.92))
		if mossy:
			var away := clampf(-nrm.dot(to_fire), 0.0, 1.0) * clampf(nrm.y, 0.0, 1.0)
			c = c.lerp(Color(0.2, 0.3, 0.11), smoothstep(0.25, 0.6, away) * 0.85)
		cols[k] = c
	arr[Mesh.ARRAY_COLOR] = cols
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out

func build_ash(base: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 8
	var segs := 28
	var pt := func(i: int, k: int) -> Vector3:
		var rr := 0.95 * float(i) / rings
		var a := TAU * float(k) / segs
		var y := 0.09 * (1.0 - pow(float(i) / rings, 2.0)) + 0.015 * sin(a * 5.0 + float(i))
		return Vector3(cos(a) * rr, base + 0.02 + y, sin(a) * rr)
	for i in rings:
		for k in segs:
			var q00: Vector3 = pt.call(i, k)
			var q01: Vector3 = pt.call(i, k + 1)
			var q10: Vector3 = pt.call(i + 1, k)
			var q11: Vector3 = pt.call(i + 1, k + 1)
			for v in [[q00, i], [q11, i + 1], [q10, i + 1], [q00, i], [q01, i], [q11, i + 1]]:
				st.set_color(Color(float(v[1]) / rings, 0, 0))
				st.add_vertex(v[0])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = ash_mat
	add_child(mi)
	glow = mi

func build_wood(base: float, rng: RandomNumberGenerator) -> void:
	var barks := [Color(0.36, 0.26, 0.18), Color(0.42, 0.34, 0.26), Color(0.3, 0.24, 0.2)]
	# Two crossed logs underneath.
	for i in 2:
		var a := rng.randf() * PI + float(i) * PI * 0.5
		var d := Vector3(cos(a), 0.0, sin(a))
		var mi := MeshInstance3D.new()
		var half := rng.randf_range(0.75, 0.9)
		var y := base + 0.12 + float(i) * 0.12
		mi.mesh = log_mesh(Vector3(0, y, 0) - d * half, Vector3(0, y + 0.02, 0) + d * half, 0.12, 0.11, 0.25, rng, barks[i], true)
		mi.material_override = wood_mat
		add_child(mi)
	# The teepee: split sticks leaning in, charred at the top where the flames are.
	var n := 8
	for i in n:
		var a := TAU * float(i) / n + rng.randf_range(-0.2, 0.2)
		var foot := Vector3(cos(a) * rng.randf_range(0.55, 0.7), base + 0.04, sin(a) * rng.randf_range(0.55, 0.7))
		var top := Vector3(rng.randf_range(-0.08, 0.08), base + rng.randf_range(0.95, 1.2), rng.randf_range(-0.08, 0.08))
		var mi2 := MeshInstance3D.new()
		mi2.mesh = log_mesh(foot, top, rng.randf_range(0.05, 0.075), 0.035, 0.35, rng, barks[i % 3])
		mi2.material_override = wood_mat
		add_child(mi2)

func build_coals(base: float, rng: RandomNumberGenerator) -> void:
	for i in 16:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 0.6
		var r := rng.randf_range(0.06, 0.13)
		var rock: Dictionary = RockMaker.make(rng, r)
		var mi := MeshInstance3D.new()
		mi.mesh = rock["mesh"]
		mi.material_override = coal_mat
		mi.position = Vector3(cos(a) * d, base + 0.06 + 0.06 * (1.0 - d / 0.6), sin(a) * d)
		mi.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, 0)
		add_child(mi)

# Charcoal bits kicked out round the ring, and a few spare twigs laid beside it.
func build_bits(base: float, rng: RandomNumberGenerator) -> void:
	var char_mat := StandardMaterial3D.new()
	char_mat.albedo_color = Color(0.05, 0.045, 0.04)
	char_mat.roughness = 0.8
	for i in 9:
		var a := rng.randf() * TAU
		var d := rng.randf_range(1.35, 1.8)
		var r := rng.randf_range(0.03, 0.06)
		var rock: Dictionary = RockMaker.make(rng, r)
		var mi := MeshInstance3D.new()
		mi.mesh = rock["mesh"]
		mi.material_override = char_mat
		mi.position = Vector3(cos(a) * d, base + r * 0.4, sin(a) * d)
		add_child(mi)
	var side := rng.randf() * TAU
	for i in 3:
		var d2 := Vector3(cos(side + 1.4), 0.0, sin(side + 1.4))
		var at := Vector3(cos(side), 0.0, sin(side)) * 1.75 + Vector3(0, base + 0.05 + float(i) * 0.07, 0) + d2 * rng.randf_range(-0.1, 0.1)
		var mi2 := MeshInstance3D.new()
		mi2.mesh = log_mesh(at - d2 * 0.55, at + d2 * 0.55, 0.05, 0.045, 2.0, rng, Color(0.4, 0.31, 0.22))
		mi2.material_override = wood_mat
		add_child(mi2)

func update_prompt() -> void:
	var near := player != null and is_instance_valid(player) and player.global_position.distance_to(global_position) < FEED_RANGE
	prompt.visible = near
	if near:
		prompt.text = "[E] relight  (1 leaf fiber)" if not lit() else "[E] add leaf fiber  (%d s left)" % int(fuel())

func fuel() -> float:
	return float(owner_p.stock.get("fuel", 0.0))

func lit() -> bool:
	return fuel() > 0.0

# E beside it: a leaf fiber for more time, or to relight it once it has burnt out.
func feed(m: Main) -> void:
	if int(m.ant.inventory["fiber"]) <= 0:
		if lit():
			m.show_message("Feed the campfire leaf fiber to keep it burning. You have none.")
		else:
			m.show_message("The campfire is out. Relight it with a leaf fiber: you have none.")
		return
	if not lit():
		m.ant.inventory["fiber"] = int(m.ant.inventory["fiber"]) - 1
		owner_p.stock["fuel"] = FUEL_PER_FIBER
		ignite = 0.0
		crackle.restart()   # it catches from the old coals with a puff of sparks
		Effects.dust(m, global_position, 0.6, Color(0.45, 0.42, 0.4))
		m.show_message("You relit the campfire. It will burn for %d seconds; feed it more fiber to keep it going." % int(fuel()))
		return
	if fuel() > MAX_FUEL - FUEL_PER_FIBER * 0.5:
		m.show_message("The campfire is burning well (%d s left)." % int(fuel()))
		return
	m.ant.inventory["fiber"] = int(m.ant.inventory["fiber"]) - 1
	owner_p.stock["fuel"] = minf(fuel() + FUEL_PER_FIBER, MAX_FUEL)
	m.show_message("You fed the campfire. It will burn for %d more seconds." % int(fuel()))

func _process(delta: float) -> void:
	if owner_p == null:
		return
	t += delta
	var f := fuel()
	if f > 0.0:
		owner_p.stock["fuel"] = maxf(0.0, f - delta)
	ignite = minf(1.0, ignite + delta / IGNITE_TIME)
	var power := clampf(f / 20.0, 0.0, 1.0) * smoothstep(0.0, 1.0, ignite)   # it dies down over its last few seconds, and builds up after relighting
	update_prompt()
	FlameFX.set_power(flames, maxf(power, 0.0))
	flames.visible = power > 0.01
	embers.emitting = power > 0.2
	light.visible = power > 0.01
	light.light_energy = (2.4 + sin(t * 15.0) * 0.3 + sin(t * 23.0 + 1.1) * 0.25 + randf() * 0.2) * maxf(power, 0.15)
	var heat := maxf(power, 0.25 if f > 0.0 else 0.0)   # the coals keep glowing a while as the flames die
	wood_mat.set_shader_parameter("power", heat)
	coal_mat.set_shader_parameter("power", heat)
	ash_mat.set_shader_parameter("power", heat)
	for sf in small_flames:
		FlameFX.set_power(sf, power * (0.6 + 0.4 * sin(t * 1.3 + float(small_flames.find(sf)) * 2.0)))
		(sf as Node3D).visible = power > 0.05
	crackle_t -= delta
	if crackle_t <= 0.0:
		crackle_t = randf_range(1.5, 5.0)
		if power > 0.5:
			crackle.restart()   # a log cracks: a little burst of sparks

# Rising hot air at a point: how hard it pushes up (0 when not over a lit campfire or a big fire).
static func updraft_at(p: Vector3) -> float:
	var up := 0.0
	for c in Registry.of("campfires"):
		if not is_instance_valid(c):
			continue
		var cf := c as Campfire
		if cf == null or not cf.lit():
			continue
		var off := p - cf.global_position
		if off.y < -1.0 or off.y > LIFT_HEIGHT:
			continue
		var d := Vector2(off.x, off.z).length()
		if d < LIFT_RADIUS:
			up = maxf(up, LIFT * (1.0 - d / LIFT_RADIUS) * (1.0 - off.y / LIFT_HEIGHT))
	for f in Registry.of("fires"):
		if not is_instance_valid(f):
			continue
		var fire := f as Fire
		if fire == null or fire.out:
			continue
		var off2 := p - fire.global_position
		if off2.y < -1.0 or off2.y > 25.0:
			continue
		var d2 := Vector2(off2.x, off2.z).length()
		if d2 < 2.5:
			up = maxf(up, 11.0 * (1.0 - d2 / 2.5) * (1.0 - off2.y / 25.0))
	return up

func _exit_tree() -> void:
	Registry.remove(self, "campfires")
