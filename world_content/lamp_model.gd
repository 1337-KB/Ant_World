class_name LampModel
extends RefCounted

# The colony's lamps, built in code from things an ant would find:
#
#   lamp          a lace lantern: the skeleton of a Chinese lantern husk (Physalis), its papery skin rotted away
#                 to a net of veins, hung by fibre rope from a bent twig planted in pebbles. A bead of firefly
#                 glow sits inside where the berry was, and lights the net from within.
#   crystal_lamp  a cluster of violet quartz points growing out of a stone cup, lashed round with fibre rope.
#                 Each point glows brightest at its tip.
#   shell_lamp    an open scallop propped on pebbles, with a glowing pearl in its hollow lighting the pink
#                 nacre of both shells.
#
# Each lamp's meshes are made once and shared. The glow in each material breathes slowly, each lamp a little
# out of step with the next, like living light.

static var meshes := {}
static var husk_mat: ShaderMaterial
static var crystal_mat: ShaderMaterial
static var nacre_mat: ShaderMaterial
static var shell_mat: StandardMaterial3D
static var stone_mat: StandardMaterial3D
static var glow_mats := {}

const HUSK_SHADER := """
shader_type spatial;
render_mode cull_disabled;

// A skeleton lantern husk. UV runs round (x, one unit per lobe) and down (y) the husk. The skin between the veins
// has rotted away; what is left is a net of veins, thicker along the five ribs. COLOR.a is how much light from
// the bead inside reaches this part of the net.
uniform vec3 glow : source_color = vec3(0.75, 1.0, 0.3);
uniform float energy = 2.2;

vec2 h22(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Distance to the nearest border between cells (the veins of the net).
float vein(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = 0.5 + 0.38 * sin(6.2831 * h22(i + g));
			float d = length(g + o - f);
			if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
		}
	}
	return d2 - d1;
}

void fragment() {
	float lobe = fract(UV.x);
	float rib = 1.0 - smoothstep(0.0, 0.07, min(lobe, 1.0 - lobe));   // the five ribs run top to bottom
	vec2 q = vec2(UV.x * 3.0, UV.y * 7.0);
	float net = 1.0 - smoothstep(0.05, 0.13, vein(q));
	float fine = 1.0 - smoothstep(0.03, 0.07, vein(q * 2.3 + 3.1));
	float keep = max(max(net, fine * 0.8), rib);
	// The top and the tip stay whole, as on a real skeleton husk.
	keep = max(keep, 1.0 - smoothstep(0.02, 0.08, UV.y));
	keep = max(keep, smoothstep(0.93, 0.99, UV.y));
	if (keep < 0.5) {
		discard;
	}
	float pulse = 0.88 + 0.12 * sin(TIME * 1.3 + dot(NODE_POSITION_WORLD, vec3(1.7, 0.9, 2.3)));
	ALBEDO = COLOR.rgb * mix(0.8, 1.0, rib);
	ROUGHNESS = 0.8;
	BACKLIGHT = glow * 0.6;
	EMISSION = glow * COLOR.a * energy * pulse * mix(1.0, 0.55, rib);
}
"""

const CRYSTAL_SHADER := """
shader_type spatial;

// Quartz points. COLOR.a runs from 0 at the base of a point to 1 at its tip, where it glows brightest.
uniform vec3 glow : source_color = vec3(0.55, 0.42, 1.0);
uniform float energy = 2.6;

void fragment() {
	float t = COLOR.a;
	float pulse = 0.85 + 0.15 * sin(TIME * 0.9 + dot(NODE_POSITION_WORLD, vec3(1.3, 0.7, 2.1)));
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.08;
	SPECULAR = 0.9;
	EMISSION = glow * energy * pulse * (0.12 + 0.95 * t * t) + glow * rim * 0.6 * pulse;
}
"""

const NACRE_SHADER := """
shader_type spatial;

// The inside of a scallop: pearly nacre that shifts colour with the angle you see it at. COLOR.a is how close
// this part is to the glowing pearl.
uniform vec3 glow : source_color = vec3(1.0, 0.6, 0.75);
uniform float energy = 0.7;

void fragment() {
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 sheen = 0.5 + 0.5 * cos(6.2831 * (f * 0.9 + vec3(0.0, 0.33, 0.67)));
	float pulse = 0.88 + 0.12 * sin(TIME * 1.1 + dot(NODE_POSITION_WORLD, vec3(2.1, 0.5, 1.3)));
	ALBEDO = mix(COLOR.rgb, sheen, 0.22 * f + 0.05);
	ROUGHNESS = 0.18;
	SPECULAR = 0.8;
	EMISSION = glow * energy * pulse * COLOR.a * COLOR.a;
}
"""

static func setup_materials() -> void:
	if husk_mat != null:
		return
	FurnitureModel.setup_materials()
	husk_mat = _shader_mat(HUSK_SHADER)
	crystal_mat = _shader_mat(CRYSTAL_SHADER)
	nacre_mat = _shader_mat(NACRE_SHADER)
	shell_mat = StandardMaterial3D.new()
	shell_mat.vertex_color_use_as_albedo = true
	shell_mat.vertex_color_is_srgb = true
	shell_mat.roughness = 0.45
	stone_mat = StandardMaterial3D.new()
	stone_mat.vertex_color_use_as_albedo = true
	stone_mat.vertex_color_is_srgb = true
	stone_mat.roughness = 0.9

static func _shader_mat(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var mat := ShaderMaterial.new()
	mat.shader = sh
	return mat

# A bright, unshaded bead of glow (firefly gel or a pearl).
static func glow_mat(col: Color, energy: float) -> StandardMaterial3D:
	var key := "%s/%s" % [col, energy]
	if not glow_mats.has(key):
		var g := StandardMaterial3D.new()
		g.albedo_color = col
		g.emission_enabled = true
		g.emission = col
		g.emission_energy_multiplier = energy
		g.roughness = 0.25
		glow_mats[key] = g
	return glow_mats[key]

static func add_light(p: Node3D, pos: Vector3, col: Color, energy: float, reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = energy
	light.omni_range = reach
	light.omni_attenuation = 1.4
	light.shadow_enabled = false   # many lamps with shadows gets slow
	light.position = pos
	p.add_child(light)
	return light

static func sphere(p: Node3D, pos: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 16
	sm.rings = 8
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(mi)
	return mi

# A tube along a path of points, its radius going from r0 to r1, with bark (for the wood shader).
static func twig(st: SurfaceTool, path: Array[Vector3], r0: float, r1: float, col: Color) -> void:
	var n := path.size()
	var lens: Array[float] = [0.0]
	for i in range(1, n):
		lens.append(lens[i - 1] + path[i].distance_to(path[i - 1]))
	var total := lens[n - 1]
	FurnitureModel.grid(st, n - 1, 8, true,
		func(u: float, v: float) -> Vector3:
			var i := roundi(u * float(n - 1))
			var p: Vector3 = path[i]
			var nxt: Vector3 = path[mini(i + 1, n - 1)]
			var prv: Vector3 = path[maxi(i - 1, 0)]
			var t := (nxt - prv).normalized()
			var s := t.cross(Vector3.FORWARD if absf(t.z) < 0.9 else Vector3.RIGHT).normalized()
			var w := t.cross(s)
			var a := v * TAU
			var r := lerpf(r0, r1, lens[i] / total) * (1.0 + 0.08 * sin(a * 3.0 + float(i)))
			return p + (s * cos(a) + w * sin(a)) * r,
		func(_u: float, _v: float) -> Color: return Color(col.r, col.g, col.b, 0.5),
		func(u: float, v: float) -> Vector2: return Vector2(u * total * 4.0, v * TAU * r0 * 4.0),
		func(i: int, _nu: int) -> Vector3: return path[mini(i, n - 1)])
	# Cap the cut end at the top.
	var e := path[n - 1]
	var d := (path[n - 1] - path[n - 2]).normalized()
	var cap := Color(FurnitureModel.LOG_END.r, FurnitureModel.LOG_END.g, FurnitureModel.LOG_END.b, 0.0)
	var s2 := d.cross(Vector3.FORWARD if absf(d.z) < 0.9 else Vector3.RIGHT).normalized()
	var w2 := d.cross(s2)
	for k in 8:
		var a0 := TAU * k / 8.0
		var a1 := TAU * (k + 1) / 8.0
		var p0 := e + (s2 * cos(a0) + w2 * sin(a0)) * r1
		var p1 := e + (s2 * cos(a1) + w2 * sin(a1)) * r1
		var tri := [e, p1, p0] if (p0 - e).cross(p1 - e).dot(d) > 0.0 else [e, p0, p1]
		for q in tri:
			FurnitureModel.vert(st, q, d, Vector2((q - e).dot(s2), (q - e).dot(w2)), cap)

# ---------- Glow lamp: a lace lantern on a twig ----------

const HUSK_TOP := 0.2      # where the husk hangs from (y)
const HUSK_H := 0.5
const HUSK_R := 0.17
const HUSK_X := 0.08

# The husk's radius at t (0 at the top, 1 at the tip): a rounded top, widest a third of the way down, tapering
# to a point, like a real lantern husk.
static func husk_r(t: float) -> float:
	return HUSK_R * pow(sin(PI * pow(t, 0.8)), 0.75) * (1.0 - 0.25 * t)

static func build_glow(p: Node3D, size: Vector3) -> void:
	setup_materials()
	var y0 := -size.y * 0.5
	var key := "glow"
	if not meshes.has(key):
		# The twig: planted in pebbles, rising and bending over like a shepherd's crook.
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var path: Array[Vector3] = []
		var bx := -0.2
		for i in 7:
			var t := float(i) / 6.0
			path.append(Vector3(bx + 0.015 * sin(t * 5.0), lerpf(y0 + 0.02, 0.3, t), 0.01 * sin(t * 7.0)))
		var arc_c := Vector3((bx + HUSK_X) * 0.5, 0.3, 0.0)
		var arc_r := (HUSK_X - bx) * 0.5
		for i in range(1, 9):
			var a := PI * (1.0 - float(i) / 8.0)
			path.append(arc_c + Vector3(cos(a) * arc_r, sin(a) * arc_r, 0.0))
		path.append(Vector3(HUSK_X + 0.01, 0.27, 0.0))
		twig(st, path, 0.034, 0.02, FurnitureModel.BARK * 1.15)
		# A side nub where a leaf once grew.
		var nub: Array[Vector3] = [Vector3(bx, 0.0, 0.0), Vector3(bx - 0.05, 0.06, 0.02), Vector3(bx - 0.08, 0.09, 0.03)]
		twig(st, nub, 0.016, 0.01, FurnitureModel.BARK * 1.15)
		var wood := st.commit()
		# Pebbles round the foot, rope at the crook and the husk's stalk.
		var st2 := SurfaceTool.new()
		st2.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in 6:
			var a := TAU * k / 6.0 + 0.3
			var col: Color = FurnitureModel.PEBBLES[k % 3]
			FurnitureModel.pebble(st2, Vector3(bx + cos(a) * 0.09, y0 + 0.035, sin(a) * 0.09), Vector3(0.06, 0.04, 0.05), col, float(k) * 1.7)
		var hang: Array = []
		for i in 6:
			var t := float(i) / 5.0
			hang.append(Vector3(HUSK_X + 0.008 * sin(t * 9.0), lerpf(0.29, HUSK_TOP + 0.02, t), 0.008 * cos(t * 9.0)))
		FurnitureModel.rope(st2, hang, 0.009, false)
		var wrap: Array = []
		for i in 10:
			var a := TAU * i / 10.0
			wrap.append(Vector3(HUSK_X + cos(a) * 0.026, 0.285 + 0.012 * sin(a * 2.0), sin(a) * 0.026))
		FurnitureModel.rope(st2, wrap, 0.008, true)
		# The calyx stalk on top of the husk.
		FurnitureModel.pebble(st2, Vector3(HUSK_X, HUSK_TOP + 0.01, 0.0), Vector3(0.025, 0.03, 0.025), Color(0.4, 0.33, 0.18), 3.0)
		var bits := st2.commit()
		# The husk: five lobes, creased in along the ribs.
		var st3 := SurfaceTool.new()
		st3.begin(Mesh.PRIMITIVE_TRIANGLES)
		var lobes := 5.0
		FurnitureModel.grid(st3, 18, 40, true,
			func(u: float, v: float) -> Vector3:
				var a := v * TAU
				var lobe := absf(sin(a * lobes * 0.5))
				var r := husk_r(u) * (0.84 + 0.16 * lobe)
				return Vector3(HUSK_X + cos(a) * r, HUSK_TOP - u * HUSK_H, sin(a) * r),
			func(u: float, v: float) -> Color:
				var lobe := absf(sin(v * TAU * lobes * 0.5))
				var light := clampf(sin(PI * u) * (0.45 + 0.55 * lobe), 0.0, 1.0)
				var c := Color(0.86, 0.8, 0.58).lerp(Color(0.95, 0.72, 0.38), u * 0.6)
				return Color(c.r, c.g, c.b, light),
			func(u: float, v: float) -> Vector2: return Vector2(v * lobes + 0.5, u),
			func(i: int, nu: int) -> Vector3: return Vector3(HUSK_X, HUSK_TOP - float(i) / nu * HUSK_H, 0.0))
		meshes[key] = [wood, bits, st3.commit()]
	var m: Array = meshes[key]
	FurnitureModel.add_mesh(p, m[0], FurnitureModel.wood_mat)
	FurnitureModel.add_mesh(p, m[1], FurnitureModel.plain_mat)
	var husk := FurnitureModel.add_mesh(p, m[2], husk_mat)
	husk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mid := Vector3(HUSK_X, HUSK_TOP - HUSK_H * 0.42, 0.0)
	sphere(p, mid, 0.075, glow_mat(Color(0.85, 1.0, 0.35), 4.0))
	add_light(p, mid, Color(0.8, 1.0, 0.4), 1.9, 13.0)

# ---------- Crystal lamp: quartz points in a stone cup ----------

# One six-sided quartz point from base b along d: a prism of radius r and length l with a pointed tip.
static func quartz(st: SurfaceTool, b: Vector3, d: Vector3, r: float, l: float, col: Color, twist: float) -> void:
	d = d.normalized()
	var s := d.cross(Vector3.FORWARD if absf(d.z) < 0.9 else Vector3.RIGHT).normalized()
	var w := d.cross(s)
	var tip_len := r * 1.7
	var top := b + d * l
	var apex := top + d * tip_len
	var ring := func(c: Vector3, k: int) -> Vector3:
		var a := TAU * k / 6.0 + twist
		return c + (s * cos(a) + w * sin(a)) * r
	var tb := 0.0
	var tt := l / (l + tip_len)
	for k in 6:
		var p0: Vector3 = ring.call(b, k)
		var p1: Vector3 = ring.call(b, k + 1)
		var p2: Vector3 = ring.call(top, k + 1)
		var p3: Vector3 = ring.call(top, k)
		var n := (p1 - p0).cross(p3 - p0).normalized()
		if n.dot((p0 + p1) * 0.5 - b) < 0.0:
			n = -n
		var cb := Color(col.r, col.g, col.b, tb)
		var ct := Color(col.r, col.g, col.b, tt)
		var face := [[p0, cb], [p1, cb], [p2, ct], [p0, cb], [p2, ct], [p3, ct]]
		if (p1 - p0).cross(p2 - p0).dot(n) > 0.0:
			face = [[p0, cb], [p2, ct], [p1, cb], [p0, cb], [p3, ct], [p2, ct]]
		for e in face:
			FurnitureModel.vert(st, e[0], n, Vector2.ZERO, e[1])
		# The tip facet.
		var n2 := (p2 - p3).cross(apex - p3).normalized()
		if n2.dot((p2 + p3) * 0.5 - top) < 0.0:
			n2 = -n2
		var ca := Color(col.r * 1.15, col.g * 1.15, col.b * 1.1, 1.0)
		var tri := [[p3, ct], [p2, ct], [apex, ca]]
		if (p2 - p3).cross(apex - p3).dot(n2) > 0.0:
			tri = [[p3, ct], [apex, ca], [p2, ct]]
		for e in tri:
			FurnitureModel.vert(st, e[0], n2, Vector2.ZERO, e[1])

static func build_crystal(p: Node3D, size: Vector3) -> void:
	setup_materials()
	var y0 := -size.y * 0.5
	var cup_top := y0 + 0.24
	var key := "crystal"
	if not meshes.has(key):
		# The stone cup: a rough bowl, thick-walled, its rim a little uneven.
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var prof := [Vector2(0.0, 0.0), Vector2(0.17, 0.01), Vector2(0.25, 0.08), Vector2(0.27, 0.17), Vector2(0.25, 0.24),
				Vector2(0.205, 0.255)]
		FurnitureModel.grid(st, prof.size() - 1, 24, true,
			func(u: float, v: float) -> Vector3:
				var i := roundi(u * float(prof.size() - 1))
				var q: Vector2 = prof[i]
				var a := v * TAU
				var bump := 1.0 + 0.05 * sin(a * 5.0 + 1.0) + 0.03 * sin(a * 11.0)
				var lip := 0.012 * sin(a * 3.0) if i >= 4 else 0.0
				return Vector3(cos(a) * q.x * bump, y0 + q.y + lip, sin(a) * q.x * bump),
			func(u: float, v: float) -> Color:
				var g := 0.5 + 0.08 * sin(v * 47.0 + u * 13.0) + 0.05 * sin(v * 113.0)
				return Color(g, g * 0.97, g * 0.92),
			func(_u: float, _v: float) -> Vector2: return Vector2.ZERO,
			func(_i: int, _nu: int) -> Vector3: return Vector3(0, y0 + 0.12, 0))
		# A bed of crushed crystal and grit filling the cup.
		FurnitureModel.grid(st, 3, 24, true,
			func(u: float, v: float) -> Vector3:
				var a := v * TAU
				var r := 0.21 * u
				return Vector3(cos(a) * r, cup_top - 0.005 + 0.025 * (1.0 - u * u) + 0.008 * sin(a * 7.0 + u * 5.0) * u, sin(a) * r),
			func(u: float, v: float) -> Color: return Color(0.42, 0.38, 0.48) * (0.9 + 0.15 * sin(u * 17.0 + v * 61.0)),
			func(_u: float, _v: float) -> Vector2: return Vector2.ZERO)
		var stone := st.commit()
		var st2 := SurfaceTool.new()
		st2.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Fibre rope lashed twice round the cup.
		for ring_y in [0.1, 0.16]:
			var loop: Array = []
			for i in 24:
				var a := TAU * i / 24.0
				var r := 0.268 * (1.0 + 0.05 * sin(a * 5.0 + 1.0))   # follows the cup's own bumps
				loop.append(Vector3(cos(a) * (r + 0.008), y0 + ring_y + 0.006 * sin(a * 2.0), sin(a) * (r + 0.008)))
			FurnitureModel.rope(st2, loop, 0.012, true)
		for k in 4:
			var a := TAU * k / 4.0 + 0.6
			var col: Color = FurnitureModel.PEBBLES[k % 3]
			FurnitureModel.pebble(st2, Vector3(cos(a) * 0.29, y0 + 0.03, sin(a) * 0.29), Vector3(0.06, 0.035, 0.05), col, float(k) * 2.3)
		var bits := st2.commit()
		# The quartz points: a tall one in the middle and a ring of shorter ones leaning out.
		var st3 := SurfaceTool.new()
		st3.begin(Mesh.PRIMITIVE_TRIANGLES)
		var violet := Color(0.6, 0.45, 0.95)
		quartz(st3, Vector3(0.0, cup_top - 0.06, 0.0), Vector3(0.05, 1.0, 0.02), 0.07, 0.5, violet, 0.1)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for k in 7:
			var a := TAU * k / 7.0 + rng.randf_range(-0.2, 0.2)
			var lean := rng.randf_range(0.35, 0.7)
			var d := Vector3(cos(a) * lean, 1.0, sin(a) * lean)
			var r := rng.randf_range(0.035, 0.055)
			var l := rng.randf_range(0.14, 0.32)
			var b := Vector3(cos(a) * 0.08, cup_top - 0.05, sin(a) * 0.08)
			var tone := violet.lerp(Color(0.85, 0.75, 1.0), rng.randf_range(0.0, 0.5))
			quartz(st3, b, d, r, l, tone, rng.randf() * TAU)
		meshes[key] = [stone, bits, st3.commit()]
	var m: Array = meshes[key]
	FurnitureModel.add_mesh(p, m[0], stone_mat)
	FurnitureModel.add_mesh(p, m[1], FurnitureModel.plain_mat)
	FurnitureModel.add_mesh(p, m[2], crystal_mat)
	add_light(p, Vector3(0.0, cup_top + 0.25, 0.0), Color(0.6, 0.5, 1.0), 2.4, 22.0)

# ---------- Shell lamp: an open scallop with a glowing pearl ----------

const SHELL_R := 0.58      # the scallop's length from the hinge
const SHELL_SPREAD := 1.3  # half the fan's angle (radians): wide, so the outline comes out nearly round
const SHELL_DEPTH := 0.12
const RIBS := 14.0

# A point on a scallop valve. rn: 0 at the hinge to 1 at the edge; a: -1 to 1 across the fan. side: -1 for the
# lower valve (cupped down), 1 for the upper. out: the ribbed outside rather than the smooth inside.
static func valve_point(rn: float, a: float, side: float, out: bool) -> Vector3:
	var phi := a * SHELL_SPREAD
	var r := rn * SHELL_R * pow(cos(phi), 0.55)   # a round outline through the hinge
	var depth := SHELL_DEPTH * sin(PI * pow(rn, 0.7)) * cos(phi * 0.9)
	var rib := 0.012 * rn * pow(absf(sin(a * RIBS * PI * 0.5)), 0.6)
	if out:
		depth += 0.012 + rib
	else:
		depth += rib * 0.4   # the ribs show faintly through on the inside too
	return Vector3(sin(phi) * r, depth * side, cos(phi) * r)

static func build_valve(side: float, pearl: Vector3) -> Array:
	var outside := SurfaceTool.new()
	outside.begin(Mesh.PRIMITIVE_TRIANGLES)
	FurnitureModel.grid(outside, 14, 40, false,
		func(u: float, v: float) -> Vector3: return valve_point(u, v * 2.0 - 1.0, side, true),
		func(u: float, v: float) -> Color:
			# Growth bands in warm cream, coral and rose.
			var band := 0.5 + 0.5 * sin(u * 34.0 + sin(v * 9.0) * 0.6)
			var c := Color(0.96, 0.86, 0.74).lerp(Color(0.9, 0.55, 0.45), band * 0.55 * u)
			return c.lerp(Color(1.0, 0.95, 0.9), 0.25 * (1.0 - u)),
		func(_u: float, _v: float) -> Vector2: return Vector2.ZERO,
		func(_i: int, _nu: int) -> Vector3: return Vector3(0.0, SHELL_DEPTH * 3.0 * -side, SHELL_R * 0.4))
	# The rim: closes the gap between the outside and the inside along the edge.
	FurnitureModel.grid(outside, 1, 40, false,
		func(u: float, v: float) -> Vector3: return valve_point(1.0, v * 2.0 - 1.0, side, u > 0.5),
		func(_u: float, _v: float) -> Color: return Color(0.98, 0.9, 0.84),
		func(_u: float, _v: float) -> Vector2: return Vector2.ZERO,
		func(_i: int, _nu: int) -> Vector3: return Vector3(0.0, 0.0, 0.0))
	# The two ears either side of the hinge.
	for sx in [-1.0, 1.0]:
		var e0 := Vector3(0.0, 0.0, -0.005)
		var e1 := Vector3(sx * 0.16, 0.004 * side, -0.005)
		var e2 := Vector3(sx * 0.14, 0.008 * side, 0.09)
		var e3 := Vector3(sx * 0.03, 0.012 * side, 0.12)
		FurnitureModel.quad(outside, e0, e1, e2, e3, Vector3(0, -side, 0), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Color(0.94, 0.84, 0.72))
		FurnitureModel.quad(outside, e0 + Vector3(0, 0.006 * side, 0), e1 + Vector3(0, 0.006 * side, 0), e2 + Vector3(0, 0.006 * side, 0), e3 + Vector3(0, 0.006 * side, 0), Vector3(0, side, 0), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Color(0.97, 0.88, 0.86))
	var inside := SurfaceTool.new()
	inside.begin(Mesh.PRIMITIVE_TRIANGLES)
	FurnitureModel.grid(inside, 14, 40, false,
		func(u: float, v: float) -> Vector3: return valve_point(u, v * 2.0 - 1.0, side, false),
		func(u: float, v: float) -> Color:
			var q := valve_point(u, v * 2.0 - 1.0, side, false)
			var near := clampf(1.0 - q.distance_to(pearl) / (SHELL_R * 0.7), 0.0, 1.0)
			var c := Color(0.86, 0.6, 0.7).lerp(Color(0.95, 0.85, 0.88), 0.5 * (1.0 - u))
			return Color(c.r, c.g, c.b, near),
		func(_u: float, _v: float) -> Vector2: return Vector2.ZERO,
		func(_i: int, _nu: int) -> Vector3: return Vector3(0.0, SHELL_DEPTH * 3.0 * side, SHELL_R * 0.4))
	return [outside.commit(), inside.commit()]

const SHELL_OPEN := 0.85   # how far the top shell is opened (radians)

static func build_shell(p: Node3D, size: Vector3) -> void:
	setup_materials()
	var y0 := -size.y * 0.5
	var hinge := Vector3(0.0, y0 + 0.16, -SHELL_R * 0.5)
	# The pearl resting in the hollow of the lower shell, in the shell's own space.
	var pearl_local := Vector3(0.0, -SHELL_DEPTH + 0.07, SHELL_R * 0.42)
	var key := "shell"
	if not meshes.has(key):
		var lower := build_valve(-1.0, pearl_local)
		# The upper shell is opened about its hinge, so the pearl sits further off it in its own space.
		var up_basis := Basis(Vector3.RIGHT, -SHELL_OPEN)
		var upper := build_valve(1.0, up_basis.inverse() * pearl_local)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in 4:
			var a := TAU * k / 4.0 + 0.8
			var col: Color = FurnitureModel.PEBBLES[k % 3]
			FurnitureModel.pebble(st, Vector3(cos(a) * 0.22, y0 + 0.015, sin(a) * 0.17), Vector3(0.07, 0.03, 0.06), col, float(k) * 3.1)
		meshes[key] = [lower, upper, st.commit()]
	var m: Array = meshes[key]
	FurnitureModel.add_mesh(p, m[2], FurnitureModel.plain_mat)
	var lower_node := Node3D.new()
	lower_node.position = hinge
	p.add_child(lower_node)
	FurnitureModel.add_mesh(lower_node, m[0][0], shell_mat)
	FurnitureModel.add_mesh(lower_node, m[0][1], nacre_mat)
	var upper_node := Node3D.new()
	upper_node.position = hinge
	upper_node.rotation.x = -SHELL_OPEN
	p.add_child(upper_node)
	FurnitureModel.add_mesh(upper_node, m[1][0], shell_mat)
	FurnitureModel.add_mesh(upper_node, m[1][1], nacre_mat)
	var pearl := hinge + pearl_local
	sphere(p, pearl, 0.07, glow_mat(Color(1.0, 0.9, 0.95), 3.0))
	# The light sits out in front of the opening: right next to the shells it would burn them white. The pearl's
	# own glow and the nacre's light the inside.
	add_light(p, pearl + Vector3(0, 0.45, 0.35), Color(1.0, 0.65, 0.8), 1.1, 14.0)
