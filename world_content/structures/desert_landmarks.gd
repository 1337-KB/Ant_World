class_name DesertLandmarks
extends RefCounted

# Two rare finds out in the desert, big enough to walk into:
#   Bleached skull  the skull of a big bird, sun-bleached and half sunk in the sand, its lower jaw lying
#                   nearby. Climb in through an eye socket (or the hole at the back) into the hollow braincase:
#                   shade, shelter from a sandstorm, a shaft of light through a broken patch in the roof, and a
#                   stash something left in there long ago.
#   Rusty tin can   an old food tin lying on its side, its lid torn open and bent back, rusting through, a
#                   scrap of faded label still on it. Sand has drifted in at the open end, so you can walk
#                   straight in; at the back is a crust of dried-up syrup (sugar).
# Both are solid inside and out (their own meshes as collision), so the ant walks on and inside them, and they
# count as a roof for the rain and the sandstorm (atmosphere.gd casts rays up).
# The skull's shape is a distance field meshed once (build_skull), saved as bird_skull.res so the game only
# loads it; the tin is built in code when first needed.
# content.gd calls region() for every region as it is made.

const CHANCE := 0.012          # per region in the desert: about one every 290 units
const SKULL_SHARE := 0.45      # of those, how many are skulls (the rest are tins)
const SKULL_SCALE := 0.4      # the skull is modelled about 30 long; shown at this size (about 12)
const CAN_SCALE := 0.35       # the tin is modelled 22 long; shown at this size (about 8)
const SKULL_RES := "res://world_content/structures/meshes/bird_skull.res"
const CLEAR := 80.0            # none right by the start

static var skull_mesh: ArrayMesh
static var skull_shape: ConcavePolygonShape3D
static var can_mesh: ArrayMesh
static var can_shape: ConcavePolygonShape3D
static var bone_mat: ShaderMaterial
static var tin_mat: ShaderMaterial
static var looted := {}        # stashes already emptied this session (by position), so they do not refill

static func region(c: Content, job: Dictionary) -> void:
	var site := site_at(c, job["key"])
	if site.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(site["seed"])
	if site["kind"] == "skull":
		place_skull(c, site["x"], site["z"], site["yaw"], rng)
	else:
		place_can(c, site["x"], site["z"], site["yaw"], rng)

# Whether this region holds one, and where. It depends only on the region and the land, not on what else
# has been built, so the debug test spots (debug_tools.gd) can find the nearest without building anything.
# The region builds it before its rocks and plants (content.gd), and they keep clear of it.
static func site_at(c: Content, key: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 4471))   # its own dice, so the rest of the region is unchanged
	if rng.randf() > CHANCE:
		return {}
	var rect: Rect2 = Rect2(Vector2(key) * Main.REGION_SIZE, Vector2(Main.REGION_SIZE, Main.REGION_SIZE))
	var x := rect.get_center().x + rng.randf_range(-6.0, 6.0)
	var z := rect.get_center().y + rng.randf_range(-6.0, 6.0)
	var kind := "skull" if rng.randf() < SKULL_SHARE else "can"
	var yaw := rng.randf() * TAU
	if c.terrain.biome_weights(x, z)[0] < 0.7:
		return {}   # deep desert only (the weights start at the desert)
	if Vector2(x, z).distance_to(Main.STORAGE_XZ) < CLEAR:
		return {}
	if not c.inland(x, z) or c.terrain.near_pool(x, z, 10.0):
		return {}
	return {"kind": kind, "x": x, "z": z, "yaw": yaw, "seed": rng.randi()}

# The nearest of a kind ("skull" or "can") to a point, searching outward square by square. Debug use.
static func find_nearest(c: Content, kind: String, from: Vector2, max_dist := 12000.0) -> Dictionary:
	var k0 := Vector2i(floori(from.x / Main.REGION_SIZE), floori(from.y / Main.REGION_SIZE))
	var rings := int(max_dist / Main.REGION_SIZE)
	for r in rings + 1:
		var best := {}
		var best_d := INF
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var site := site_at(c, k0 + Vector2i(dx, dz))
				if site.is_empty() or site["kind"] != kind:
					continue
				var d := Vector2(site["x"], site["z"]).distance_to(from)
				if d < best_d:
					best_d = d
					best = site
		if not best.is_empty():
			return best
	return {}

# Where to stand to look at one: beside the skull's eye socket, or in front of the tin's open end.
static func viewpoint(site: Dictionary) -> Vector2:
	var b := Basis(Vector3.UP, float(site["yaw"]))
	var off: Vector3 = b * (Vector3(-13.0, 0, 0.5) * SKULL_SCALE if site["kind"] == "skull" else Vector3(0, 0, -CAN_L * 0.5 - 10.0) * CAN_SCALE)
	return Vector2(float(site["x"]) + off.x, float(site["z"]) + off.z)

# A copy of a mesh with every point scaled (shown smaller than it is modelled). Its UVs stay as they were,
# so patterns keep their look.
static func scaled(src: ArrayMesh, k: float) -> ArrayMesh:
	var arrays := src.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in v.size():
		v[i] *= k
	arrays[Mesh.ARRAY_VERTEX] = v
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m

# Lowest ground under a footprint, so nothing hangs over a dip.
static func low_ground(c: Content, x: float, z: float, basis: Basis, half: Vector2) -> float:
	var g := c.terrain.ground_height(x, z)
	for p in [Vector3(-half.x, 0, -half.y), Vector3(half.x, 0, -half.y), Vector3(-half.x, 0, half.y), Vector3(half.x, 0, half.y)]:
		var w: Vector3 = basis * p
		g = minf(g, c.terrain.ground_height(x + w.x, z + w.z))
	return g

static func make_body(c: Content, x: float, z: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("climbable", true)
	c.m.stream.region_node(c.m.stream.region_key(x, z)).add_child(body)
	return body

# A stash of loot inside, unless it was taken already this session.
static func stash(c: Content, body: Node3D, local: Vector3, kind: String, amount: int) -> void:
	var pos := body.global_transform * local
	var id := Vector3i(roundi(pos.x), roundi(pos.y), roundi(pos.z))
	if looted.has(id):
		return
	var p := Pickup.new()
	p.kind = kind
	p.amount = amount
	p.home = pos
	p.freeze = true
	p.depleted.connect(func(): looted[id] = true)
	c.m.stream.region_node(c.m.stream.region_key(pos.x, pos.z)).add_child(p)
	p.global_position = pos

# ---------- The skull ----------

static func place_skull(c: Content, x: float, z: float, yaw: float, rng: RandomNumberGenerator) -> void:
	load_skull()
	var body := make_body(c, x, z)
	# Settled a little nose-down and onto one side, as it would have come to rest.
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, rng.randf_range(-0.12, 0.12)) * Basis(Vector3.RIGHT, rng.randf_range(0.02, 0.08))
	var gy := low_ground(c, x, z, Basis(Vector3.UP, yaw), Vector2(5.0, 9.0) * SKULL_SCALE)
	body.global_transform = Transform3D(basis, Vector3(x, gy - 0.7 * SKULL_SCALE, z))
	var mi := MeshInstance3D.new()
	mi.mesh = skull_mesh
	mi.material_override = bone_material()
	c.fade_far(mi)
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = skull_shape
	body.add_child(cs)
	c.add_obstacle({"pos": Vector3(x, gy, z), "radius": 7.0 * SKULL_SCALE})
	c.add_obstacle({"pos": body.global_transform * (Vector3(0, 0, -11.0) * SKULL_SCALE), "radius": 3.0 * SKULL_SCALE})
	c.add_obstacle({"pos": body.global_transform * (Vector3(7.0, 0, -5.0) * SKULL_SCALE), "radius": 3.5 * SKULL_SCALE})
	# The stash, on the braincase floor.
	stash(c, body, Vector3(-1.2, 2.1, 5.2) * SKULL_SCALE, "sugar", rng.randi_range(8, 12))
	stash(c, body, Vector3(1.3, 2.1, 6.3) * SKULL_SCALE, "ochre", rng.randi_range(3, 5))
	if rng.randf() < 0.5:
		stash(c, body, Vector3(0.2, 2.1, 7.4) * SKULL_SCALE, "crystal", rng.randi_range(1, 3))
	# Light through the broken patch in the roof.
	var shaft := SpotLight3D.new()
	shaft.light_color = Color(1.0, 0.9, 0.72)
	shaft.light_energy = 2.5
	shaft.spot_range = 9.0 * SKULL_SCALE
	shaft.spot_angle = 22.0
	shaft.shadow_enabled = false
	shaft.position = Vector3(1.4, 11.2, 5.8) * SKULL_SCALE
	shaft.rotation = Vector3(-PI * 0.5, 0, 0)
	body.add_child(shaft)

static func load_skull() -> void:
	if skull_mesh != null:
		return
	if ResourceLoader.exists(SKULL_RES):
		skull_mesh = scaled(load(SKULL_RES), SKULL_SCALE)
	else:
		skull_mesh = scaled(build_skull(), SKULL_SCALE)   # the saved mesh is missing: make it now (slow, a few seconds)
	skull_shape = skull_mesh.create_trimesh_shape()
	skull_shape.backface_collision = true   # solid from both sides: walked on outside and inside

static func bone_material() -> ShaderMaterial:
	if bone_mat == null:
		var sh := Shader.new()
		sh.code = BONE_SHADER
		bone_mat = ShaderMaterial.new()
		bone_mat.shader = sh
		bone_mat.set_shader_parameter("model_scale", SKULL_SCALE)
	return bone_mat

# The skull as a distance field (negative inside the bone). Beak toward -Z, up +Y, the ground at y = 0.
# A raven-like skull: a rounded, hollow braincase; huge eye sockets either side with a thin wall between,
# each opening into the braincase; a long, slightly hooked beak with slit nostrils; the thin jugal bar under
# each socket; the hole at the back where the spine went; a broken patch in the roof. Its lower jaw lies
# beside it in the sand.
static func skull_sdf(p: Vector3) -> float:
	var ax := absf(p.x)
	var pj := Vector3(ax, p.y, p.z)
	# The braincase: round, behind and a little above the eyes.
	var cran := ell(p - Vector3(0, 5.2, 5.5), Vector3(4.4, 4.4, 4.6))
	# Between the eyes and the beak: a narrower block the sockets are carved from.
	var face := ell(p - Vector3(0, 5.0, 0.6), Vector3(3.5, 3.5, 3.4))
	var outer := smin(cran, face, 1.4)
	# The beak: long, deep at the base, flattened side to side, the top line falling straight to a slight hook.
	var q := Vector3(p.x * 1.18, p.y, p.z)
	var beak := round_cone(q, Vector3(0, 4.9, -2.2), Vector3(0, 3.8, -11.0), 2.45, 1.05)
	beak = smin(beak, round_cone(q, Vector3(0, 3.8, -11.0), Vector3(0, 2.4, -17.0), 1.05, 0.14), 0.5)
	beak = smin(beak, round_cone(q, Vector3(0, 2.6, -16.6), Vector3(0, 1.9, -17.1), 0.22, 0.1), 0.2)   # the hook
	# Hollow underneath (the palate), open toward the throat.
	beak = maxf(beak, -ell(q - Vector3(0, 2.6, -7.0), Vector3(1.5, 1.4, 6.8)))
	outer = smin(outer, beak, 1.2)
	# Jugal bars: thin struts under the eye sockets, from the beak's base back to the jaw joint.
	outer = smin(outer, capsule(pj, Vector3(1.7, 3.0, -3.6), Vector3(3.3, 2.5, 3.2), 0.3), 0.35)
	# Hollow inside: the braincase, with a wall about 0.6 thick.
	var inner := ell(p - Vector3(0, 5.3, 5.6), Vector3(3.8, 3.8, 4.0))
	var d := maxf(outer, -inner)
	# The eye sockets: great round bowls from each side, a thin wall left between them.
	var orbit := (pj - Vector3(3.35, 5.0, 0.4)).length() - 3.0
	d = maxf(d, -orbit)
	# At the back of each socket, a way through into the braincase.
	d = maxf(d, -capsule(pj, Vector3(2.0, 5.0, 1.0), Vector3(1.1, 5.1, 3.9), 1.2))
	# Nostrils: long slits either side of the beak.
	d = maxf(d, -ell(pj - Vector3(0.85, 4.45, -6.8), Vector3(0.45, 0.32, 1.6)))
	# The hole at the back where the spine joined (a second way in).
	d = maxf(d, -((p - Vector3(0, 2.5, 9.7)).length() - 1.45))
	# A broken patch in the roof, its edge ragged.
	var brk := ell(p - Vector3(1.4, 9.4, 5.8), Vector3(1.7, 1.3, 1.5)) + 0.25 * sin(p.x * 5.1 + p.z * 3.3) * sin(p.z * 4.7 - p.y * 2.0)
	d = maxf(d, -brk)
	# The lower jaw, lying apart in the sand: two long thin bones joined at the tip.
	var jp := Basis(Vector3.UP, 0.45) * (p - Vector3(6.8, 0.35, -5.0))
	var jaw := round_cone(Vector3(absf(jp.x), jp.y, jp.z), Vector3(0.15, 0.0, -8.5), Vector3(2.4, 0.15, 4.5), 0.28, 0.5)
	d = minf(d, jaw)
	return d

static func ell(p: Vector3, r: Vector3) -> float:
	var k0 := (p / r).length()
	var k1 := (p / (r * r)).length()
	return k0 * (k0 - 1.0) / maxf(k1, 0.0001)

static func smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)

static func capsule(p: Vector3, a: Vector3, b: Vector3, r: float) -> float:
	var pa := p - a
	var ba := b - a
	var h := clampf(pa.dot(ba) / ba.dot(ba), 0.0, 1.0)
	return (pa - ba * h).length() - r

static func round_cone(p: Vector3, a: Vector3, b: Vector3, ra: float, rb: float) -> float:
	var pa := p - a
	var ba := b - a
	var h := clampf(pa.dot(ba) / ba.dot(ba), 0.0, 1.0)
	return (pa - ba * h).length() - lerpf(ra, rb, h)

# Meshes the skull's distance field (surface nets) and bakes a little ambient occlusion into the vertex colour
# (alpha), so the inside of the braincase and the eye sockets are darker. Slow: run once and saved.
static func build_skull() -> ArrayMesh:
	return SurfaceNets.mesh(DesertLandmarks.skull_sdf, Vector3(-6.0, -0.8, -18.2), Vector3(11.5, 11.0, 10.8), 0.25)

class SurfaceNets:
	static func mesh(f: Callable, lo: Vector3, hi: Vector3, cell: float) -> ArrayMesh:
		var nx := int(ceilf((hi.x - lo.x) / cell)) + 1
		var ny := int(ceilf((hi.y - lo.y) / cell)) + 1
		var nz := int(ceilf((hi.z - lo.z) / cell)) + 1
		var vals := PackedFloat32Array()
		vals.resize(nx * ny * nz)
		for k in nz:
			for j in ny:
				for i in nx:
					vals[i + nx * (j + ny * k)] = f.call(lo + Vector3(i, j, k) * cell)
		var vid := PackedInt32Array()
		vid.resize((nx - 1) * (ny - 1) * (nz - 1))
		vid.fill(-1)
		var verts := PackedVector3Array()
		var corners := [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(1, 1, 0), Vector3i(0, 0, 1), Vector3i(1, 0, 1), Vector3i(0, 1, 1), Vector3i(1, 1, 1)]
		var edges := [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]
		for k in nz - 1:
			for j in ny - 1:
				for i in nx - 1:
					var v := []
					var inside := 0
					for cc: Vector3i in corners:
						var s := vals[(i + cc.x) + nx * ((j + cc.y) + ny * (k + cc.z))]
						v.append(s)
						if s < 0.0:
							inside += 1
					if inside == 0 or inside == 8:
						continue
					var sum := Vector3.ZERO
					var cnt := 0
					for e in edges:
						var a: float = v[e[0]]
						var b: float = v[e[1]]
						if (a < 0.0) != (b < 0.0):
							var t := a / (a - b)
							var ca: Vector3i = corners[e[0]]
							var cb: Vector3i = corners[e[1]]
							sum += Vector3(ca).lerp(Vector3(cb), t)
							cnt += 1
					vid[i + (nx - 1) * (j + (ny - 1) * k)] = verts.size()
					verts.append(lo + (Vector3(i, j, k) + sum / float(cnt)) * cell)
		var idx := PackedInt32Array()
		var cid := func(i: int, j: int, k: int) -> int:
			if i < 0 or j < 0 or k < 0 or i >= nx - 1 or j >= ny - 1 or k >= nz - 1:
				return -1
			return vid[i + (nx - 1) * (j + (ny - 1) * k)]
		for k in range(1, nz - 1):
			for j in range(1, ny - 1):
				for i in range(1, nx - 1):
					var s0 := vals[i + nx * (j + ny * k)]
					# Edge along x from (i,j,k): cells sharing it are (i, j-1..j, k-1..k).
					var sx := vals[(i + 1) + nx * (j + ny * k)] if i + 1 < nx else s0
					var sy := vals[i + nx * ((j + 1) + ny * k)] if j + 1 < ny else s0
					var sz := vals[i + nx * (j + ny * (k + 1))] if k + 1 < nz else s0
					if (s0 < 0.0) != (sx < 0.0):
						quad(idx, cid.call(i, j - 1, k - 1), cid.call(i, j, k - 1), cid.call(i, j, k), cid.call(i, j - 1, k), s0 < 0.0)
					if (s0 < 0.0) != (sy < 0.0):
						quad(idx, cid.call(i - 1, j, k - 1), cid.call(i - 1, j, k), cid.call(i, j, k), cid.call(i, j, k - 1), s0 < 0.0)
					if (s0 < 0.0) != (sz < 0.0):
						quad(idx, cid.call(i - 1, j - 1, k), cid.call(i, j - 1, k), cid.call(i, j, k), cid.call(i - 1, j, k), s0 < 0.0)
		# Normals from the field's slope; occlusion from how much bone there is around each point.
		var norms := PackedVector3Array()
		var cols := PackedColorArray()
		var e := cell * 0.5
		for p in verts:
			var g := Vector3(f.call(p + Vector3(e, 0, 0)) - f.call(p - Vector3(e, 0, 0)),
				f.call(p + Vector3(0, e, 0)) - f.call(p - Vector3(0, e, 0)),
				f.call(p + Vector3(0, 0, e)) - f.call(p - Vector3(0, 0, e)))
			var n := g.normalized() if g.length() > 0.0 else Vector3.UP
			norms.append(n)
			var ao := 0.0
			for s in 4:
				var dist := 0.35 * float(s + 1)
				ao += clampf((dist - float(f.call(p + n * dist))) / dist, 0.0, 1.0) / float(s + 1)
			cols.append(Color(1, 1, 1, clampf(1.0 - ao * 0.75, 0.0, 1.0)))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_COLOR] = cols
		arrays[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return m

	static func quad(idx: PackedInt32Array, a: int, b: int, c: int, d: int, flip: bool) -> void:
		if a < 0 or b < 0 or c < 0 or d < 0:
			return
		if flip:
			idx.append_array([a, c, b, a, d, c])
		else:
			idx.append_array([a, b, c, a, c, d])

const BONE_SHADER := """
shader_type spatial;
render_mode cull_disabled;
// Sun-bleached bone. COLOR.a: baked occlusion (dark in the sockets and the braincase).
uniform float model_scale = 1.0;   // the patterns are laid out at the modelled size
varying vec3 lp;
varying vec3 ln;

float h31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float vn(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

void vertex() {
	lp = VERTEX / model_scale;
	ln = NORMAL;
}

void fragment() {
	// Chalky off-white, warmer and greyer in patches, with fine pores and pits, hairline cracks that wander,
	// sand dusted into the lower parts and the hollows, and darker where the light hardly reaches.
	float big = vn(lp * 0.35);
	float mid = vn(lp * 1.6);
	float pores = vn(lp * 14.0) * 0.6 + vn(lp * 34.0) * 0.4;
	vec3 bone = mix(vec3(0.86, 0.83, 0.75), vec3(0.78, 0.74, 0.65), big);
	bone *= 0.93 + 0.1 * mid;
	float pit = smoothstep(0.78, 0.86, pores);
	bone *= 1.0 - pit * 0.18;
	// Hairline cracks and the fine wavy sutures where the skull's plates met.
	float crack = smoothstep(0.012, 0.003, abs(vn(lp * vec3(0.9, 1.7, 0.6) + 3.0) - 0.5)) * smoothstep(0.5, 0.7, vn(lp * 0.5 + 9.0));
	bone *= 1.0 - crack * 0.4;
	float low = smoothstep(2.2, 0.4, lp.y);
	float sand = max(low, (1.0 - COLOR.a) * 0.6) * (0.6 + 0.4 * vn(lp * 4.0));
	bone = mix(bone, vec3(0.78, 0.64, 0.44), sand * 0.55);
	// Bleached brightest on top where the sun beats down.
	bone = mix(bone, vec3(0.93, 0.91, 0.86), smoothstep(0.3, 0.9, ln.y) * 0.25);
	bone *= mix(0.35, 1.0, COLOR.a);
	if (!FRONT_FACING) {
		bone *= 0.5;
	}
	ALBEDO = pow(bone, vec3(2.2));
	ROUGHNESS = 0.82 - pit * 0.1;
	SPECULAR = 0.35;
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.5;
	float h = pores * 0.25 - pit * 0.35 - crack * 0.6;
	float bump = 0.07 * (1.0 - smoothstep(10.0, 40.0, length(VERTEX)));
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	if (abs(det) > 0.000001) {
		vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
		NORMAL = normalize(abs(det) * NORMAL - bump * grad);
	}
}
"""

# ---------- The tin can ----------

const CAN_R := 7.6          # radius
const CAN_L := 22.0         # length
const WALL := 0.22

static func place_can(c: Content, x: float, z: float, yaw: float, rng: RandomNumberGenerator) -> void:
	load_can()
	var body := make_body(c, x, z)
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, rng.randf_range(-0.05, 0.05)) * Basis(Vector3.RIGHT, rng.randf_range(-0.04, 0.02))
	var gy := low_ground(c, x, z, Basis(Vector3.UP, yaw), Vector2(CAN_R, CAN_L * 0.5) * CAN_SCALE)
	# Sunk a fair way into the sand, so the floor inside is flat-ish and you can walk in.
	body.global_transform = Transform3D(basis, Vector3(x, gy - CAN_R * 0.3 * CAN_SCALE, z))
	var mi := MeshInstance3D.new()
	mi.mesh = can_mesh
	mi.material_override = tin_material()
	c.fade_far(mi)
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = can_shape
	body.add_child(cs)
	c.add_obstacle({"pos": Vector3(x, gy, z), "radius": (CAN_R + 1.0) * CAN_SCALE})
	c.add_obstacle({"pos": body.global_transform * Vector3(0, 0, CAN_L * 0.35 * CAN_SCALE), "radius": CAN_R * CAN_SCALE})
	c.add_obstacle({"pos": body.global_transform * Vector3(0, 0, -CAN_L * 0.35 * CAN_SCALE), "radius": CAN_R * CAN_SCALE})
	# The dried syrup at the closed end.
	stash(c, body, Vector3(rng.randf_range(-1.5, 1.5), CAN_R * 0.3 + 0.6, CAN_L * 0.5 - 2.5) * CAN_SCALE, "sugar", rng.randi_range(10, 16))

static func load_can() -> void:
	if can_mesh != null:
		return
	can_mesh = scaled(build_can(), CAN_SCALE)
	can_shape = can_mesh.create_trimesh_shape()
	can_shape.backface_collision = true

static func tin_material() -> ShaderMaterial:
	if tin_mat == null:
		var sh := Shader.new()
		sh.code = TIN_SHADER
		tin_mat = ShaderMaterial.new()
		tin_mat.shader = sh
		tin_mat.set_shader_parameter("model_scale", CAN_SCALE)
	return tin_mat

# The can lies along Z, its axis at y = CAN_R (so its side touches y = 0), the open end at -Z.
# COLOR: r = 1 on the outside of the body (where the label was), g = sand, b = 0 tin / 1 syrup crust.
# UV: (distance along, distance round).
static func build_can() -> ArrayMesh:
	var P := Parts.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var axis_y := CAN_R
	var seg := 64
	var rows := 44
	# Dents: a couple of soft dents in the side.
	var dents := [[Vector3(0.8, 0.6, 0.0).normalized(), 3.0, 0.55], [Vector3(-0.5, -0.2, 0.85).normalized(), -6.0, 0.4]]
	var rad_at := func(a: float, zz: float) -> float:
		var r := CAN_R
		# The ribs pressed round the body.
		var t := (zz + CAN_L * 0.5) / CAN_L
		if t > 0.08 and t < 0.92:
			r -= 0.09 * (0.5 + 0.5 * cos(t * TAU * 11.0))
		for dn in dents:
			var dir: Vector3 = dn[0]
			var ang := atan2(dir.y, dir.x)
			var da := angle_difference(a, ang)
			r -= float(dn[2]) * exp(-(da * da) * 4.0 - pow((zz - float(dn[1])) / 2.6, 2.0))
		return r
	# Outer and inner walls.
	for side in [0, 1]:
		var start := P.v.size()
		for i in rows + 1:
			var zz := lerpf(-CAN_L * 0.5, CAN_L * 0.5, float(i) / float(rows))
			for j in seg + 1:
				var a := TAU * float(j) / float(seg)
				var r: float = rad_at.call(a, zz) - (WALL if side == 1 else 0.0)
				P.v.append(Vector3(cos(a) * r, axis_y + sin(a) * r, zz))
				P.c.append(Color(1.0 if side == 0 else 0.0, 0.0, 0.0, 1.0))
				P.uv.append(Vector2(zz, a * CAN_R))
		for i in rows:
			for j in seg:
				var a0 := start + i * (seg + 1) + j
				var b0 := a0 + seg + 1
				if side == 0:
					P.idx.append_array([a0, b0, a0 + 1, a0 + 1, b0, b0 + 1])
				else:
					P.idx.append_array([a0, a0 + 1, b0, a0 + 1, b0 + 1, b0])
	# Rolled rims at both ends.
	for zend in [-CAN_L * 0.5, CAN_L * 0.5]:
		var path := []
		var radii := []
		for j in seg + 1:
			var a := TAU * float(j) / float(seg)
			var r: float = rad_at.call(a, zend) + 0.05
			path.append(Vector3(cos(a) * r, axis_y + sin(a) * r, zend))
			radii.append(0.32)
		ring_tube(P, path, radii, 8, Color(0.0, 0.0, 0.0, 1.0))
	# The closed end: a disc with pressed rings, a little domed.
	var bz := CAN_L * 0.5 - 0.35
	var start2 := P.v.size()
	var rr := 14
	for i in rr + 1:
		var f := float(i) / float(rr)
		for j in seg + 1:
			var a := TAU * float(j) / float(seg)
			var r := f * (CAN_R - 0.15)
			var dz := 0.12 * sin(f * PI * 5.0) * (1.0 - f) - 0.2 * (1.0 - f * f)
			P.v.append(Vector3(cos(a) * r, axis_y + sin(a) * r, bz + dz))
			P.c.append(Color(0.0, 0.0, 0.0, 1.0))
			P.uv.append(Vector2(r, a * r))
	for i in rr:
		for j in seg:
			var a0 := start2 + i * (seg + 1) + j
			var b0 := a0 + seg + 1
			P.idx.append_array([a0, a0 + 1, b0, a0 + 1, b0 + 1, b0])
	# The lid: torn round most of its edge with a jagged lip, still joined at the top, bent up and back.
	var hinge_a := PI * 0.5   # joined at the top
	var lid_start := P.v.size()
	var lr := 10
	var tear_len := 1.0
	var lid_open := -1.75   # swung up and back over the top of the can
	var hinge := Vector3(0, axis_y + CAN_R - 0.3, -CAN_L * 0.5)
	for i in lr + 1:
		var f := float(i) / float(lr)
		for j in seg + 1:
			var a := TAU * float(j) / float(seg)
			var jag := 0.0
			if i == lr:
				jag = 0.22 * absf(sin(a * 17.0 + 1.7)) * (0.5 + rng.randf()) + 0.1 * rng.randf()
			var r := f * (CAN_R - 0.45) - jag
			var p := Vector3(cos(a) * r, axis_y + sin(a) * r, -CAN_L * 0.5 + 0.2)
			# Rotate about the hinge line (along X at the top), and bow it a little as it was bent.
			var rel := p - hinge
			var rot := Basis(Vector3.RIGHT, lid_open)
			var q := hinge + rot * rel
			q.y += 0.5 * sin(f * PI) * (1.0 - absf(cos(a)))   # bowed where it was levered up
			P.v.append(q)
			P.c.append(Color(0.0, 0.0, 0.0, 1.0))
			P.uv.append(Vector2(r, a * r))
	for i in lr:
		for j in seg:
			var a0 := lid_start + i * (seg + 1) + j
			var b0 := a0 + seg + 1
			P.idx.append_array([a0, b0, a0 + 1, a0 + 1, b0, b0 + 1])
	# Sand drifted in at the open end: a tongue of sand from the ground outside up over the rim, and a level
	# floor inside that meets the curve of the walls.
	var sand_start := P.v.size()
	var sx := 22
	var szn := 34
	var r_in := CAN_R - WALL - 0.04
	var mouth := -CAN_L * 0.5
	for i in szn + 1:
		var zz := lerpf(mouth - 7.0, CAN_L * 0.5 - 0.5, float(i) / float(szn))
		for j in sx + 1:
			var u := lerpf(-1.0, 1.0, float(j) / float(sx))
			var floor_y := CAN_R * 0.3 + 0.35 + 0.08 * sin(zz * 0.9 + u * 2.0)
			var y := floor_y + 0.9 * smoothstep(mouth + 7.0, mouth, zz)   # heaped up toward the mouth
			var hw := sqrt(maxf(0.0, r_in * r_in - pow(axis_y - y, 2.0)))
			var x := u * hw
			if zz < mouth:
				# Outside: falling to the ground, spreading a little, its sides sinking into the ground.
				var t := clampf((mouth - zz) / 7.0, 0.0, 1.0)
				y = lerpf(floor_y + 0.9, CAN_R * 0.3 - 0.5, smoothstep(0.0, 1.0, t))
				x = u * hw * (1.0 + 0.5 * t)
				y -= 1.4 * pow(absf(u), 3.0) * (0.4 + 0.6 * t)
			else:
				y -= 0.15 * pow(absf(u), 4.0)   # meeting the wall
			var syrup := 1.0 if zz > CAN_L * 0.5 - 4.5 and absf(x) < 2.6 + 1.2 * sin(zz * 1.3) else 0.0
			P.v.append(Vector3(x, y, zz))
			P.c.append(Color(0.0, 1.0, syrup, 1.0))
			P.uv.append(Vector2(zz, x))
	for i in szn:
		for j in sx:
			var a0 := sand_start + i * (sx + 1) + j
			var b0 := a0 + sx + 1
			P.idx.append_array([a0, a0 + 1, b0, a0 + 1, b0 + 1, b0])
	return finish(P)

class Parts:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()

static func ring_tube(P: Parts, path: Array, radii: Array, sides: int, col: Color) -> void:
	var n := path.size()
	var centre := Vector3.ZERO
	for p in path:
		centre += p
	centre /= float(n)
	var start := P.v.size()
	for i in n:
		var p: Vector3 = path[i]
		var t: Vector3 = (path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]).normalized()
		var out := (p - Vector3(centre.x, centre.y, p.z)).normalized()
		var side := t.cross(out).normalized()
		for j in sides + 1:
			var a := TAU * float(j) / float(sides)
			P.v.append(p + (out * cos(a) + side * sin(a)) * float(radii[i]))
			P.c.append(col)
			P.uv.append(Vector2(float(i) * 0.3, a))
	for i in n - 1:
		for j in sides:
			var a0 := start + i * (sides + 1) + j
			var b0 := a0 + sides + 1
			P.idx.append_array([a0, b0, a0 + 1, a0 + 1, b0, b0 + 1])

static func finish(P: Parts) -> ArrayMesh:
	var nrm := PackedVector3Array()
	nrm.resize(P.v.size())
	for t in range(0, P.idx.size(), 3):
		var fn := (P.v[P.idx[t + 1]] - P.v[P.idx[t]]).cross(P.v[P.idx[t + 2]] - P.v[P.idx[t]])
		for q in 3:
			nrm[P.idx[t + q]] += fn
	for i in nrm.size():
		nrm[i] = -nrm[i].normalized() if nrm[i].length() > 0.0 else Vector3.UP
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = P.v
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_COLOR] = P.c
	arrays[Mesh.ARRAY_TEX_UV] = P.uv
	arrays[Mesh.ARRAY_INDEX] = P.idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m

const TIN_SHADER := """
shader_type spatial;
render_mode cull_disabled;
// Old tinplate rusting through. COLOR.r: the outside of the body (the label was here), COLOR.g: drifted sand,
// COLOR.b: the dried syrup crust. UV: (along, round).
uniform float model_scale = 1.0;
varying vec3 lp;

float h31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float vn(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}
float fbm(vec3 p) {
	return vn(p) * 0.5 + vn(p * 2.1) * 0.3 + vn(p * 4.3) * 0.2;
}

void vertex() {
	lp = VERTEX / model_scale;
}

void fragment() {
	float outside = COLOR.r;
	float sandy = COLOR.g;
	float syrup = COLOR.b;
	vec2 uv = UV;
	// Tinplate: a dull silver with fine brushed streaks.
	vec3 tin = vec3(0.72, 0.71, 0.68) * (0.95 + 0.05 * vn(vec3(uv.x * 0.6, uv.y * 60.0, 0.0))) * (0.9 + 0.12 * vn(lp * 0.4));
	// Rust: spreading from the bottom (where it sits in the sand), the edges and the dents, in blotches with
	// darker pitted centres and orange edges, running in streaks down the sides.
	float edge = max(smoothstep(9.5, 11.2, abs(lp.z)), 0.0);
	float bottom = smoothstep(6.0, 0.5, lp.y);
	float blot = fbm(lp * 0.45);
	float streak = vn(vec3(lp.x * 2.0, lp.y * 0.25, lp.z * 2.0));
	float rust_amt = clamp(blot * 1.1 - 0.5 + bottom * 0.45 + edge * 0.4 + streak * 0.15 - outside * 0.05, 0.0, 1.0);
	float rust = smoothstep(0.2, 0.45, rust_amt);
	float deep = smoothstep(0.55, 0.85, rust_amt);
	vec3 rust_col = mix(vec3(0.66, 0.36, 0.16), vec3(0.42, 0.21, 0.1), deep);
	rust_col *= 0.8 + 0.35 * vn(lp * 6.0);
	vec3 col = mix(tin, rust_col, rust);
	// What is left of the paper label on the outside: faded, torn, peaches on a pale ground (just colour bands).
	float label_zone = outside * step(abs(lp.z), 6.0) * step(4.0, lp.y);
	float torn = smoothstep(0.52, 0.56, fbm(lp * 0.35 + 11.0) + (lp.y - 9.0) * 0.04);
	float lab = label_zone * torn;
	float band = step(0.5, fract(uv.y * 0.07 + 0.25));
	vec3 paper = mix(vec3(0.78, 0.68, 0.5), vec3(0.72, 0.45, 0.3), band * smoothstep(-3.0, 3.0, lp.z) * 0.7);
	paper *= 0.85 + 0.2 * vn(lp * 3.0);
	paper = mix(paper, vec3(0.6, 0.5, 0.38), smoothstep(0.4, 0.8, vn(lp * 1.2)) * 0.5);   // water stained
	col = mix(col, paper, lab);
	// Sand: the drift at the mouth and the floor inside, rippled.
	vec3 sand = vec3(0.8, 0.66, 0.45) * (0.85 + 0.2 * vn(lp * 5.0)) * (0.92 + 0.1 * sin(lp.z * 3.0 + vn(lp) * 3.0));
	col = mix(col, sand, sandy);
	// The syrup crust: dark amber, glossy, cracked.
	vec3 crust = vec3(0.45, 0.22, 0.06) * (0.8 + 0.3 * vn(lp * 4.0));
	float ck = smoothstep(0.03, 0.01, abs(vn(lp * 2.5) - 0.5));
	crust *= 1.0 - ck * 0.5;
	col = mix(col, crust, syrup);
	float shade = FRONT_FACING ? 1.0 : 0.6;
	ALBEDO = pow(col * shade, vec3(2.2));
	float metal = (1.0 - rust) * (1.0 - lab) * (1.0 - sandy);
	METALLIC = metal * 0.55;
	ROUGHNESS = mix(mix(0.9, 0.42, metal), 0.25, syrup);
	SPECULAR = mix(0.4, 0.7, syrup);
	float h = rust * (0.4 + 0.6 * vn(lp * 9.0)) + sandy * vn(lp * 4.0) * 0.4;
	float bump = 0.2 * (1.0 - smoothstep(10.0, 40.0, length(VERTEX)));
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	if (abs(det) > 0.000001) {
		vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
		NORMAL = normalize(abs(det) * NORMAL - bump * grad);
	}
}
"""
