class_name FurnitureModel
extends RefCounted

# The looks of the colony's storage and garden, built in code. An ant builds them from leaf fiber and
# pebbles, so everything is tied with twisted plant-fibre rope rather than nails and iron.
#
#   barrel      a coopered water barrel: curved staves that bulge at the middle (the bilge), the
#               ends standing proud of the flat bottom (the chime), held by twisted fibre hoops at the
#               heads and quarters, a wooden tap, and set on a footing of pebbles. It is open at the
#               top, and the water inside rises and falls with what is stored.
#   box         a slatted wooden crate: four corner posts with side slats and small gaps between them,
#               corners lashed with fibre rope, rope handles, and its lid leaning against one side. The
#               heap inside grows with what is stored and takes the colour of what there is most of.
#   garden_bed  a log raised bed: four logs notched over each other at the corners like a log cabin,
#               with bark on and rings on the cut ends, filled with a mound of dark tilled soil in
#               furrows, with pebbles set along the edges.
#
# Each item is one or two shared meshes with the colours in the vertices; wood gets its grain from
# the wood shader below. The meshes are made once and shared by every item of that type.

const ROPE := Color(0.62, 0.55, 0.32)
const ROPE_DARK := Color(0.42, 0.36, 0.2)
const STAVE := Color(0.62, 0.43, 0.25)
const CRATE := Color(0.72, 0.57, 0.38)
const BARK := Color(0.33, 0.25, 0.18)
const LOG_END := Color(0.82, 0.66, 0.44)
const PEBBLES := [Color(0.62, 0.6, 0.56), Color(0.52, 0.5, 0.48), Color(0.7, 0.66, 0.58)]

static var meshes := {}
static var wood_mat: ShaderMaterial
static var plain_mat: StandardMaterial3D
static var water_mat: StandardMaterial3D

# ---------- Materials ----------

const WOOD_SHADER := """
shader_type spatial;

// COLOR.rgb: the wood's colour. COLOR.a says which surface this is:
//   1 = sawn wood along the grain (UV.x along the grain, UV.y across it, in world units)
//   0.5 = bark (UV as above)
//   0 = a cut end showing the growth rings (UV = position on the end, from the pith)

float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / vec3(1.055), vec3(2.4)), c / vec3(12.92), lessThan(c, vec3(0.04045)));
}

void fragment() {
	vec3 base = to_linear(COLOR.rgb);
	float kind = COLOR.a;
	vec2 uv = UV;
	float h;
	vec3 col;
	if (kind < 0.25) {
		// End grain: growth rings round the pith, a little wobbly, with radial cracks.
		float r = length(uv) * 22.0 + vnoise(uv * 6.0) * 1.5;
		float ring = smoothstep(0.55, 0.95, fract(r));
		float crack = smoothstep(0.96, 1.0, vnoise(vec2(atan(uv.y, uv.x) * 3.0, 0.5)));
		h = 1.0 - ring * 0.5 - crack * 0.6;
		col = base * mix(0.62, 1.05, h);
	} else if (kind < 0.75) {
		// Bark: rough plates broken by furrows running along the log.
		float f = vnoise(vec2(uv.x * 1.8, uv.y * 7.0)) * 0.6 + vnoise(vec2(uv.x * 6.0, uv.y * 22.0)) * 0.4;
		h = smoothstep(0.25, 0.75, f);
		col = base * mix(0.45, 1.1, h);
	} else {
		// Sawn wood: long streaks of grain, fine fibres and the odd darker band.
		float streak = vnoise(vec2(uv.x * 0.5, uv.y * 9.0));
		float fibre = vnoise(vec2(uv.x * 2.0, uv.y * 30.0));
		h = streak * 0.65 + fibre * 0.35;
		col = base * mix(0.86, 1.06, h);
	}
	ALBEDO = col;
	ROUGHNESS = kind < 0.75 && kind > 0.25 ? 0.95 : 0.78;
	// A small bump from the same pattern, fading with distance.
	float amt = 0.12 * (1.0 - smoothstep(6.0, 30.0, length(VERTEX)));
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	if (abs(det) > 0.000001) {
		vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
		NORMAL = normalize(abs(det) * NORMAL - amt * grad);
	}
}
"""

static func setup_materials() -> void:
	if wood_mat != null:
		return
	var sh := Shader.new()
	sh.code = WOOD_SHADER
	wood_mat = ShaderMaterial.new()
	wood_mat.shader = sh
	plain_mat = StandardMaterial3D.new()
	plain_mat.vertex_color_use_as_albedo = true
	plain_mat.vertex_color_is_srgb = true
	plain_mat.roughness = 0.85
	water_mat = StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.14, 0.3, 0.34, 0.72)
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.roughness = 0.04
	water_mat.metallic_specular = 0.9
	water_mat.emission_enabled = true
	water_mat.emission = Color(0.05, 0.12, 0.15)

# ---------- Building blocks (SurfaceTool) ----------

static func vert(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2, c: Color) -> void:
	st.set_normal(n)
	st.set_uv(uv)
	st.set_color(c)
	st.add_vertex(p)

# A flat four-cornered face, wound so its front faces along n.
static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, uva: Vector2, uvb: Vector2, uvc: Vector2, uvd: Vector2, col: Color) -> void:
	var flip := (b - a).cross(c - a).dot(n) > 0.0
	var pts := [a, b, c, a, c, d]
	var uvs := [uva, uvb, uvc, uva, uvc, uvd]
	if flip:
		pts = [a, c, b, a, d, c]
		uvs = [uva, uvc, uvb, uva, uvd, uvc]
	for i in 6:
		vert(st, pts[i], n, uvs[i], col)

# A plank (a box) centred at c, with its grain along axis u (half lengths hu, hv, hw along u, v, w).
static func plank(st: SurfaceTool, c: Vector3, u: Vector3, v: Vector3, hu: float, hv: float, hw: float, col: Color, end_grain: bool = true) -> void:
	u = u.normalized()
	v = v.normalized()
	var w := u.cross(v).normalized()
	var off := c.x * 3.1 + c.z * 1.7 + c.y * 2.3   # so planks do not share the same grain
	var sides := [[v, w, hv, hw], [-v, w, hv, hw], [w, v, hw, hv], [-w, v, hw, hv]]
	for s in sides:
		var n: Vector3 = s[0]
		var t: Vector3 = s[1]
		var hn: float = s[2]
		var ht: float = s[3]
		var o := c + n * hn
		quad(st, o - u * hu - t * ht, o + u * hu - t * ht, o + u * hu + t * ht, o - u * hu + t * ht, n,
			Vector2(off - hu, -ht), Vector2(off + hu, -ht), Vector2(off + hu, ht), Vector2(off - hu, ht), col)
	var ec := Color(col.r * 1.08, col.g * 1.05, col.b * 1.0, 0.0 if end_grain else 1.0)
	for sgn in [-1.0, 1.0]:
		var n2: Vector3 = u * sgn
		var o2 := c + n2 * hu
		quad(st, o2 - v * hv - w * hw, o2 + v * hv - w * hw, o2 + v * hv + w * hw, o2 - v * hv + w * hw, n2,
			Vector2(-hv, -hw) + Vector2(0.3, 0.2), Vector2(hv, -hw) + Vector2(0.3, 0.2), Vector2(hv, hw) + Vector2(0.3, 0.2), Vector2(-hv, hw) + Vector2(0.3, 0.2), ec)

# A smooth surface from a grid of points (u along rows, v around/across), with normals from neighbours.
# out_ref: a point the normals should point away from (for closed shapes); null for sheets (normals up).
static func grid(st: SurfaceTool, nu: int, nv: int, wrap: bool, pos: Callable, col: Callable, uvf: Callable, out_ref: Variant = null) -> void:
	var cn := nv if wrap else nv + 1
	var P: Array[Vector3] = []
	var C: Array[Color] = []
	var U: Array[Vector2] = []
	for i in nu + 1:
		for j in cn:
			var u := float(i) / float(nu)
			var v := float(j) / float(nv)
			P.append(pos.call(u, v))
			C.append(col.call(u, v))
			U.append(uvf.call(u, v))
	var N: Array[Vector3] = []
	for i in nu + 1:
		for j in cn:
			var ip := mini(i + 1, nu)
			var im := maxi(i - 1, 0)
			var jp := (j + 1) % cn if wrap else mini(j + 1, cn - 1)
			var jm := (j - 1 + cn) % cn if wrap else maxi(j - 1, 0)
			var n := (P[ip * cn + j] - P[im * cn + j]).cross(P[i * cn + jp] - P[i * cn + jm])
			var p := P[i * cn + j]
			var ref := Vector3.UP
			if out_ref is Callable:
				ref = p - (out_ref as Callable).call(i, nu)
			if n.length_squared() < 1e-12:
				n = ref
			n = n.normalized()
			if n.dot(ref) < 0.0:
				n = -n
			N.append(n)
	for i in nu:
		for j in nv:
			var a := i * cn + j
			var b := i * cn + (j + 1) % cn
			var c := a + cn
			var d := b + cn
			for t in [[a, b, c], [b, d, c]]:
				var g := (P[t[1]] - P[t[0]]).cross(P[t[2]] - P[t[0]])
				var order: Array = [t[0], t[2], t[1]] if g.dot(N[t[0]] + N[t[1]] + N[t[2]]) > 0.0 else t
				for k: int in order:
					vert(st, P[k], N[k], U[k], C[k])

# A twisted fibre rope along a closed or open path of points.
static func rope(st: SurfaceTool, path: Array, r: float, closed: bool) -> void:
	var n := path.size()
	var rows := n if closed else n - 1
	grid(st, rows, 6, true,
		func(u: float, v: float) -> Vector3:
			var i := roundi(u * float(rows)) % n if closed else roundi(u * float(rows))
			var p: Vector3 = path[i]
			var nxt: Vector3 = path[(i + 1) % n] if (closed or i < n - 1) else p + (p - path[i - 1])
			var prv: Vector3 = path[(i - 1 + n) % n] if (closed or i > 0) else p - (nxt - p)
			var t := (nxt - prv).normalized()
			var s := t.cross(Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT).normalized()
			var w := t.cross(s)
			var a := v * TAU
			return p + (s * cos(a) + w * sin(a)) * r,
		func(u: float, v: float) -> Color:
			# The strands twist round the rope.
			var twist := fposmod(v * 3.0 + u * float(rows) * 0.9, 1.0)
			return ROPE.lerp(ROPE_DARK, smoothstep(0.55, 0.95, twist)),
		func(_u: float, _v: float) -> Vector2: return Vector2.ZERO,
		func(i: int, nu: int) -> Vector3: return path[(i % n) if closed else mini(i, n - 1)])

# A pebble: a squashed, lumpy ball.
static func pebble(st: SurfaceTool, c: Vector3, r: Vector3, col: Color, seed_v: float) -> void:
	grid(st, 5, 8, true,
		func(u: float, v: float) -> Vector3:
			var t := PI * u
			var a := TAU * v
			var k := 1.0 + 0.1 * sin(a * 3.0 + seed_v) * sin(t * 2.0) + 0.06 * sin(a * 5.0 + seed_v * 2.0)
			return c + Vector3(sin(t) * cos(a) * r.x, -cos(t) * r.y, sin(t) * sin(a) * r.z) * k,
		func(u: float, v: float) -> Color: return col * (0.9 + 0.12 * sin(u * 9.0 + v * 17.0 + seed_v)),
		func(_u: float, _v: float) -> Vector2: return Vector2.ZERO,
		func(_i: int, _nu: int) -> Vector3: return c)

static func commit(st: SurfaceTool) -> ArrayMesh:
	return st.commit()

# ---------- Barrel ----------

const STAVES := 18

# The barrel's outer radius at height y (from -h/2 to h/2): widest at the middle, the bilge.
static func barrel_r(y: float, h: float, rh: float, rb: float) -> float:
	var t := 2.0 * y / h
	return rh + (rb - rh) * (1.0 - t * t)

static func build_barrel(p: Node3D, size: Vector3) -> Dictionary:
	setup_materials()
	var h := size.y * 0.9
	var rb := size.x * 0.48       # at the bilge
	var rh := size.x * 0.41       # at the heads
	var th := 0.07                # stave thickness
	var y0 := -size.y * 0.5 + size.y * 0.1   # the barrel stands on its pebble footing
	var key := "barrel"
	if not meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var gap := 0.004
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		for k in STAVES:
			var a0 := TAU * float(k) / float(STAVES) + gap
			var a1 := TAU * float(k + 1) / float(STAVES) - gap
			var tone := STAVE * rng.randf_range(0.86, 1.1)
			tone.a = 1.0
			var rows := 10
			var ring := func(i: int, out: bool, j: int) -> Vector3:
				var y := lerpf(-h * 0.5, h * 0.5, float(i) / float(rows))
				var a := lerpf(a0, a1, float(j) / 2.0)
				var r := barrel_r(y, h, rh, rb) - (0.0 if out else th)
				return Vector3(cos(a) * r, y + y0 + h * 0.5, sin(a) * r)
			# Outer face, inner face.
			for out in [true, false]:
				for i in rows:
					for j in 2:
						var a := ring.call(i, out, j) as Vector3
						var b := ring.call(i, out, j + 1) as Vector3
						var c := ring.call(i + 1, out, j + 1) as Vector3
						var d := ring.call(i + 1, out, j) as Vector3
						var mid := (a + c) * 0.5
						var nrm := Vector3(mid.x, 0, mid.z).normalized() * (1.0 if out else -1.0)
						var ua := Vector2(a.y * 1.0 + float(k) * 3.0, float(j) * 0.1)
						var shade := tone if out else tone.darkened(0.25)
						quad(st, a, b, c, d, nrm, ua, ua + Vector2(0, 0.1), ua + Vector2(h / float(rows), 0.1), ua + Vector2(h / float(rows), 0), shade)
			# The stave's two edges and its two end faces (end grain at the chime).
			for i in rows:
				for j in [0, 2]:
					var a := ring.call(i, true, j) as Vector3
					var b := ring.call(i, false, j) as Vector3
					var c := ring.call(i + 1, false, j) as Vector3
					var d := ring.call(i + 1, true, j) as Vector3
					var ang := a0 if j == 0 else a1
					var side := Vector3(-sin(ang), 0, cos(ang)) * (-1.0 if j == 0 else 1.0)
					quad(st, a, b, c, d, side, Vector2.ZERO, Vector2(0, 0.07), Vector2(0.2, 0.07), Vector2(0.2, 0), tone.darkened(0.3))
			for i in [0, rows]:
				var a := ring.call(i, true, 0) as Vector3
				var b := ring.call(i, true, 2) as Vector3
				var c := ring.call(i, false, 2) as Vector3
				var d := ring.call(i, false, 0) as Vector3
				var en := Vector3.UP if i == rows else Vector3.DOWN
				var ec := tone.lightened(0.1)
				ec.a = 0.0
				quad(st, a, b, c, d, en, Vector2(0.05, 0.05), Vector2(0.08, 0.05), Vector2(0.08, 0.08), Vector2(0.05, 0.08), ec)
		# The bottom head, set in the croze a little above the chime: boards across.
		var hy := y0 + 0.12
		var hr := barrel_r(-h * 0.5 + 0.12, h, rh, rb) - th
		for b in 5:
			var z := lerpf(-hr, hr, (float(b) + 0.5) / 5.0)
			var half_len := sqrt(maxf(hr * hr - z * z, 0.01))
			var tone2 := STAVE.darkened(0.15) * rng.randf_range(0.9, 1.08)
			tone2.a = 1.0
			plank(st, Vector3(0, hy, z), Vector3.RIGHT, Vector3.UP, half_len, 0.03, hr / 5.0 - 0.006, tone2)
		# The tap: a short spout near the bottom, with a little handle.
		var ty := y0 + h * 0.2
		var tr := barrel_r(ty - y0 - h * 0.5, h, rh, rb)
		var tap := STAVE.darkened(0.3)
		tap.a = 1.0
		plank(st, Vector3(tr + 0.1, ty, 0), Vector3.RIGHT, Vector3.UP, 0.12, 0.045, 0.045, tap)
		plank(st, Vector3(tr + 0.16, ty + 0.07, 0), Vector3.UP, Vector3.RIGHT, 0.05, 0.02, 0.05, tap)
		var wood_mesh := st.commit()
		# Hoops of twisted fibre at the heads and the quarters, and the pebble footing.
		var st2 := SurfaceTool.new()
		st2.begin(Mesh.PRIMITIVE_TRIANGLES)
		for hy2 in [0.06, 0.25, 0.75, 0.94]:
			var yy: float = lerpf(-h * 0.5, h * 0.5, hy2)
			var rr := barrel_r(yy, h, rh, rb) + 0.03
			for twin in [-1.0, 1.0]:
				var path := []
				for s in 40:
					var a := TAU * float(s) / 40.0
					path.append(Vector3(cos(a) * rr, yy + y0 + h * 0.5 + twin * 0.03, sin(a) * rr))
				rope(st2, path, 0.034, true)
		for k in 7:
			var a := TAU * float(k) / 7.0 + 0.2
			var col: Color = PEBBLES[k % 3]
			pebble(st2, Vector3(cos(a) * rh * 0.8, y0 - 0.02, sin(a) * rh * 0.8), Vector3(0.2, 0.11, 0.17), col, float(k))
		meshes[key] = [wood_mesh, st2.commit()]
	var m: Array = meshes[key]
	add_mesh(p, m[0], wood_mat)
	add_mesh(p, m[1], plain_mat)
	# The water inside: a disc that rises with what is stored.
	var water := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 1.0
	dm.bottom_radius = 1.0
	dm.height = 0.02
	dm.radial_segments = STAVES * 2
	dm.rings = 1
	water.mesh = dm
	water.material_override = water_mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(water)
	return {"water": water, "y0": y0, "h": h, "rh": rh, "rb": rb, "th": th}

# Sets the barrel's water to `fill` (0 to 1).
static func set_barrel_fill(look: Dictionary, fill: float) -> void:
	var water: MeshInstance3D = look["water"]
	water.visible = fill > 0.01
	var h: float = look["h"]
	var lo: float = -h * 0.5 + 0.16
	var hi: float = h * 0.5 - 0.12
	var y := lerpf(lo, hi, clampf(fill, 0.0, 1.0))
	var r := barrel_r(y, h, look["rh"], look["rb"]) - float(look["th"]) - 0.005
	water.position.y = float(look["y0"]) + h * 0.5 + y
	water.scale = Vector3(r, 1.0, r)

# ---------- Box (crate) ----------

static func build_box(p: Node3D, size: Vector3) -> Dictionary:
	setup_materials()
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var post := 0.09
	var key := "box"
	if not meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rng := RandomNumberGenerator.new()
		rng.seed = 23
		var tone := func() -> Color:
			var c := CRATE * rng.randf_range(0.85, 1.08)
			c.a = 1.0
			return c
		# Corner posts.
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				plank(st, Vector3(sx * (hx - post), 0.0, sz * (hz - post)), Vector3.UP, Vector3.RIGHT, hy, post, post, tone.call())
		# Side slats: three a side, with gaps, fixed outside the posts.
		var slats := 3
		var slat_h := (size.y - 0.12) / float(slats) - 0.06
		for i in slats:
			var y := -hy + 0.06 + (float(i) + 0.5) * (size.y - 0.12) / float(slats)
			for sz in [-1.0, 1.0]:
				plank(st, Vector3(0, y, sz * (hz - 0.02)), Vector3.RIGHT, Vector3.UP, hx - 0.01, slat_h * 0.5, 0.035, tone.call())
			for sx in [-1.0, 1.0]:
				plank(st, Vector3(sx * (hx - 0.02), y, 0), Vector3.BACK, Vector3.UP, hz - 0.08, slat_h * 0.5, 0.035, tone.call())
		# The floor: boards across.
		for i in 5:
			var z := lerpf(-hz + 0.1, hz - 0.1, (float(i) + 0.5) / 5.0)
			plank(st, Vector3(0, -hy + 0.05, z), Vector3.RIGHT, Vector3.UP, hx - 0.06, 0.035, (size.z - 0.2) / 10.0 - 0.01, tone.call())
		# The lid: four boards on two battens, leaning against the back of the crate.
		var lid_basis := Basis(Vector3.RIGHT, -1.25)
		var lid_pos := Vector3(0, -hy + size.z * 0.5 * sin(1.25) + 0.02, -hz - 0.28)
		for i in 4:
			var z := lerpf(-hz, hz, (float(i) + 0.5) / 4.0)
			plank(st, lid_pos + lid_basis * Vector3(0, 0, z * 0.96), lid_basis * Vector3.RIGHT, lid_basis * Vector3.UP, hx * 0.98, 0.035, size.z / 8.0 - 0.012, tone.call())
		for sx in [-0.6, 0.6]:
			plank(st, lid_pos + lid_basis * Vector3(sx * hx, -0.06, 0), lid_basis * Vector3.BACK, lid_basis * Vector3.UP, hz * 0.85, 0.03, 0.06, tone.call())
		var wood_mesh := st.commit()
		# Rope: lashings wound round each corner, and a loop handle on each side.
		var st2 := SurfaceTool.new()
		st2.begin(Mesh.PRIMITIVE_TRIANGLES)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				for yy in [hy - 0.12, -hy + 0.14]:
					for turn in 3:
						var path := []
						var cx: float = sx * (hx - post)
						var cz: float = sz * (hz - post)
						var rr := post * 1.75
						for s in 12:
							var a := TAU * float(s) / 12.0
							path.append(Vector3(cx + cos(a) * rr, yy + float(turn) * 0.05 - 0.05, cz + sin(a) * rr))
						rope(st2, path, 0.022, true)
		for sx in [-1.0, 1.0]:
			var path := []
			for s in 9:
				var a := PI * float(s) / 8.0
				path.append(Vector3(sx * (hx + 0.02 + sin(a) * 0.14), hy * 0.45 - cos(a) * 0.0 + 0.0, -0.22 + 0.44 * float(s) / 8.0) + Vector3(0, -sin(a) * 0.06, 0))
			rope(st2, path, 0.03, false)
		meshes[key] = [wood_mesh, st2.commit()]
	var m: Array = meshes[key]
	add_mesh(p, m[0], wood_mat)
	add_mesh(p, m[1], plain_mat)
	# The heap of what is stored, inside.
	var heap := MeshInstance3D.new()
	heap.mesh = heap_mesh(hx - 0.12, hz - 0.12)
	var hm := StandardMaterial3D.new()
	hm.vertex_color_use_as_albedo = true
	hm.vertex_color_is_srgb = true
	hm.roughness = 0.8
	heap.material_override = hm
	heap.position.y = -hy + 0.09
	p.add_child(heap)
	return {"heap": heap, "heap_mat": hm, "max_h": size.y - 0.3}

# A heap filling a rectangle: rounded, lumpy, highest in the middle. Height 1 (scaled by the fill).
static func heap_mesh(ax: float, az: float) -> ArrayMesh:
	var key := "heap"
	if meshes.has(key):
		return meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	grid(st, 12, 12, false,
		func(u: float, v: float) -> Vector3:
			var x := lerpf(-ax, ax, u)
			var z := lerpf(-az, az, v)
			var e := (1.0 - pow(absf(2.0 * u - 1.0), 3.0)) * (1.0 - pow(absf(2.0 * v - 1.0), 3.0))
			var lump := 0.08 * sin(u * 23.0 + v * 7.0) * sin(v * 19.0 - u * 5.0)
			return Vector3(x, maxf(e * (0.85 + lump), 0.02), z),
		func(u: float, v: float) -> Color: return Color.WHITE * (0.82 + 0.18 * absf(sin(u * 31.0 + v * 13.0) * sin(v * 29.0))),
		func(_u: float, _v: float) -> Vector2: return Vector2.ZERO)
	meshes[key] = st.commit()
	return meshes[key]

const HEAP_COLOURS := {
	"sugar": Color(0.96, 0.9, 0.7), "pebble": Color(0.6, 0.58, 0.55), "fiber": Color(0.4, 0.58, 0.25),
	"soil": Color(0.36, 0.25, 0.15), "silk": Color(0.95, 0.95, 0.95), "resin": Color(0.85, 0.5, 0.12),
	"crystal": Color(0.7, 0.62, 1.0), "glow": Color(0.8, 1.0, 0.4), "shell": Color(0.95, 0.85, 0.85),
	"berry": Color(0.42, 0.06, 0.46), "petal": Color(1.0, 0.86, 0.0), "ochre": Color(0.86, 0.22, 0.06), "woad": Color(0.14, 0.3, 0.72),
	"chalk": Color(0.96, 0.96, 0.94), "charcoal": Color(0.12, 0.11, 0.11), "henna": Color(0.95, 0.5, 0.08),
	"ash": Color(0.55, 0.53, 0.5), "relic": Color(1.0, 0.8, 0.35), "scent": Color(0.93, 0.83, 0.58),
}

# Sets the crate's heap: fill 0 to 1, coloured like what there is most of.
static func set_box_fill(look: Dictionary, fill: float, main_kind: String) -> void:
	var heap: MeshInstance3D = look["heap"]
	heap.visible = fill > 0.01
	heap.scale = Vector3(1.0, maxf(fill, 0.02) * float(look["max_h"]), 1.0)
	(look["heap_mat"] as StandardMaterial3D).albedo_color = HEAP_COLOURS.get(main_kind, Color(0.7, 0.6, 0.45))

# ---------- Garden bed ----------

static func build_bed(p: Node3D, size: Vector3, soil_mat: StandardMaterial3D) -> float:
	setup_materials()
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var lr := size.y / 6.1       # log radius: four tiers of logs make the wall
	var ground := -size.y * 0.5
	var key := "bed"
	if not meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Logs notched over each other at the corners, log-cabin style: the tiers run along x and z in turn.
		for tier in 4:
			for s in [-1.0, 1.0]:
				var along_x := tier % 2 == 0
				var c := Vector3(0, ground + lr * (0.9 + 1.4 * float(tier)), 0)
				if along_x:
					c.z = s * (hz - lr)
				else:
					c.x = s * (hx - lr)
				var axis := Vector3.RIGHT if along_x else Vector3.BACK
				var half := (hx if along_x else hz) + lr * 0.7
				log_piece(st, c, axis, half, lr * (1.0 + 0.06 * s), float(tier) * 2.0 + s)
		var wood_mesh := st.commit()
		meshes[key] = wood_mesh
		# The soil: a flat-topped mound of tilled earth in furrows, and pebbles along the edges.
		var st2 := SurfaceTool.new()
		st2.begin(Mesh.PRIMITIVE_TRIANGLES)
		var ax := hx - lr * 1.6
		var az := hz - lr * 1.6
		grid(st2, 16, 16, false,
			func(u: float, v: float) -> Vector3:
				var x := lerpf(-ax, ax, u)
				var z := lerpf(-az, az, v)
				return Vector3(x, soil_height(x, z, ax, az, ground, lr), z),
			func(u: float, v: float) -> Color:
				var furrow := 0.5 + 0.5 * sin(v * 6.0 * TAU)
				return Color.WHITE * (0.72 + 0.2 * furrow + 0.08 * sin(u * 37.0 + v * 23.0)),
			func(_u: float, _v: float) -> Vector2: return Vector2.ZERO)
		meshes["bed_soil"] = st2.commit()
		var st3 := SurfaceTool.new()
		st3.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in 4:
			var a := PI * 0.25 + PI * 0.5 * float(k)
			var pp := Vector3(cos(a) * ax * 1.15, 0, sin(a) * az * 1.15)
			pp.y = soil_height(pp.x * 0.9, pp.z * 0.9, ax, az, ground, lr)
			pebble(st3, pp, Vector3(0.17, 0.1, 0.14), PEBBLES[k % 3], float(k) * 2.0)
		meshes["bed_stones"] = st3.commit()
	add_mesh(p, meshes[key], wood_mat)
	var soil := MeshInstance3D.new()
	soil.mesh = meshes["bed_soil"]
	soil.material_override = soil_mat
	p.add_child(soil)
	add_mesh(p, meshes["bed_stones"], plain_mat)
	return soil_height(0, 0, hx - lr * 1.6, hz - lr * 1.6, ground, lr)

# How high the bed's soil is at (x, z): flat on top, sloping down at the edges, with shallow furrows.
static func soil_height(x: float, z: float, ax: float, az: float, ground: float, lr: float) -> float:
	var ex := 1.0 - pow(clampf(absf(x) / ax, 0.0, 1.0), 4.0)
	var ez := 1.0 - pow(clampf(absf(z) / az, 0.0, 1.0), 4.0)
	var top := ground + lr * 5.4
	var furrow := 0.03 * sin(z / az * 6.0 * PI)
	return lerpf(ground + lr * 4.2, top, ex * ez) + furrow * ex * ez

# A log with bark on and its cut ends showing rings.
static func log_piece(st: SurfaceTool, c: Vector3, axis: Vector3, half: float, r: float, seed_v: float) -> void:
	var side := axis.cross(Vector3.UP).normalized()
	var bark := BARK * (0.9 + 0.1 * sin(seed_v))
	bark.a = 0.5
	var rows := 8
	grid(st, rows, 14, true,
		func(u: float, v: float) -> Vector3:
			var a := v * TAU
			var rr := r * (1.0 + 0.05 * sin(a * 3.0 + seed_v) + 0.03 * sin(u * 9.0 + seed_v))
			return c + axis * lerpf(-half, half, u) + (Vector3.UP * cos(a) + side * sin(a)) * rr,
		func(_u: float, _v: float) -> Color: return bark,
		func(u: float, v: float) -> Vector2: return Vector2(lerpf(-half, half, u) + seed_v * 5.0, v * TAU * r),
		func(i: int, nu: int) -> Vector3: return c + axis * lerpf(-half, half, float(i) / float(nu)))
	# The two cut ends: pale wood with growth rings and a ring of bark.
	for sgn in [-1.0, 1.0]:
		var e: Vector3 = c + axis * half * sgn
		var n: Vector3 = axis * sgn
		var ec := LOG_END * (0.95 + 0.05 * sin(seed_v * 3.0))
		ec.a = 0.0
		for k in 14:
			var a0 := TAU * float(k) / 14.0
			var a1 := TAU * float(k + 1) / 14.0
			var p0 := (Vector3.UP * cos(a0) + side * sin(a0)) * r * 0.95
			var p1 := (Vector3.UP * cos(a1) + side * sin(a1)) * r * 0.95
			var tri := [e, e + p0, e + p1]
			var uvs := [Vector2.ZERO, Vector2(cos(a0), sin(a0)) * r * 0.95, Vector2(cos(a1), sin(a1)) * r * 0.95]
			if (tri[1] - tri[0]).cross(tri[2] - tri[0]).dot(n) > 0.0:
				tri = [tri[0], tri[2], tri[1]]
				uvs = [uvs[0], uvs[2], uvs[1]]
			for q in 3:
				vert(st, tri[q], n, uvs[q], ec)

static func add_mesh(p: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	p.add_child(mi)
	return mi
