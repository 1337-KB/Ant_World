class_name RiverLife
extends RefCounted

# What sits in and along the rivers (terrain/streams.gd), made one region at a time like the rest
# of the world's content (content.gd calls region()):
#   - boulders in the channel, thick in the rapids above each dip and in the plunge pool below it
#   - a waterfall at every dip
#   - leaf rafts waiting at the water's edge (ride them with E, see managers/rafting.gd)
#   - dandelion seed clocks on the banks, so you can glide the raft over the drops

const ROCK_CHANCE := 0.12         # per path point (one every 6 units) on calm water
const RAPIDS_ROCK_CHANCE := 0.9   # in the rapids just above a dip (tried twice per point)
const POOL_ROCK_CHANCE := 0.6     # in the plunge pool just below a dip
const POOL_LENGTH := 26.0
const LIP_CLEAR := 6.0            # no rocks this close above a lip, so the waterfall stays clean
const RAFT_EVERY := 14            # path points between leaf rafts (about 84 units)
const RAFT_CHANCE := 0.75
const CLOCK_CHANCE := 0.55

static func region(c: Content, job: Dictionary) -> void:
	var st: Streams = c.terrain.streams
	if st == null:
		return
	var key: Vector2i = job["key"]
	var rect: Rect2 = c.m.stream.region_rect(key)
	var node: Node3D = c.m.stream.region_node(key)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 7177))   # its own dice, so the rest of the region is unchanged

	# The river points inside this region.
	var seen := {}
	var lo := Vector2i(floori(rect.position.x / Streams.CELL), floori(rect.position.y / Streams.CELL))
	var hi := Vector2i(floori(rect.end.x / Streams.CELL), floori(rect.end.y / Streams.CELL))
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			for e: Vector2i in st.grid.get(Vector2i(cx, cz), []):
				var pts: PackedVector3Array = st.paths[e.x]
				if rect.has_point(Vector2(pts[e.y].x, pts[e.y].y)):
					seen[e] = true
	for e: Vector2i in seen:
		point_content(c, st, node, rng, e.x, e.y)

	# Waterfalls at the dips in this region.
	for dp in st.dips:
		var p: Vector3 = dp["pos"]
		if rect.has_point(Vector2(p.x, p.z)):
			var wf := Waterfall.new()
			wf.width = float(dp["width"])
			wf.drop = float(dp["top"]) - float(dp["bottom"])
			node.add_child(wf)
			var dir: Vector3 = dp["dir"]
			wf.global_transform = Transform3D(Basis(Vector3(dir.z, 0, -dir.x), Vector3.UP, dir), Vector3(p.x, float(dp["top"]), p.z))

static func point_content(c: Content, st: Streams, node: Node3D, rng: RandomNumberGenerator, r: int, i: int) -> void:
	if st.is_tributary(r):
		return   # main-river boulders and rafts would block these small channels
	var pts: PackedVector3Array = st.paths[r]
	if i + 1 >= pts.size():
		return
	var w: float = (st.widths[r] as PackedFloat32Array)[i]
	var s: float = pts[i].z
	var here := Vector2(pts[i].x, pts[i].y)
	var tangent := Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].y - pts[i].y).normalized()
	var side := Vector2(-tangent.y, tangent.x)
	var level := st.level_at(r, s)

	# How close to a dip: upstream (rapids) or downstream (plunge pool)?
	var ahead := INF
	var behind := INF
	for dp in st.dips:
		if int(dp["river"]) != r:
			continue
		var ds := float(dp["s"]) - s
		if ds >= 0.0:
			ahead = minf(ahead, ds)
		else:
			behind = minf(behind, -ds)
	var chance := ROCK_CHANCE
	var rough := st.rapids_at(r, s)
	if rough > 0.3 and ahead > LIP_CLEAR:
		chance = RAPIDS_ROCK_CHANCE
	elif behind > 4.0 and behind < POOL_LENGTH:
		chance = POOL_ROCK_CHANCE
	elif ahead <= LIP_CLEAR or behind <= 4.0:
		chance = 0.0
	for k in (2 if chance >= RAPIDS_ROCK_CHANCE else 1):
		if rng.randf() < chance:
			var at := here + side * rng.randf_range(-w + 1.5, w - 1.5) + tangent * rng.randf_range(-2.5, 2.5)
			add_river_rock(c, node, rng, at, rng.randf_range(1.6, 3.2), level, tangent)
	# A gravel bar in a riffle: a long low spit of stones breaking the water, like a shingle island.
	if rough > 0.3 and ahead > Streams.RAPIDS and rng.randf() < 0.18:
		var off := rng.randf_range(-w * 0.5, w * 0.5)
		var n := rng.randi_range(6, 11)
		for k in n:
			var at := here + side * (off + rng.randf_range(-1.2, 1.2)) + tangent * (float(k) - n * 0.5) * 1.5
			add_river_rock(c, node, rng, at, rng.randf_range(0.7, 1.2), level, tangent, true)

	# A leaf raft at the edge of calm water, with seed clocks on the bank nearby.
	if i % RAFT_EVERY == 0 and ahead > Streams.RAPIDS + 20.0 and behind > POOL_LENGTH and rough < 0.05 and rng.randf() < RAFT_CHANCE:
		var sgn := 1.0 if rng.randf() < 0.5 else -1.0
		var at := here + side * sgn * (w - 1.4)
		var raft := LeafRaft.new()
		node.add_child(raft)
		Registry.add(raft, "rafts")
		raft.global_position = Vector3(at.x, level + 0.06, at.y)
		raft.rotation.y = atan2(-tangent.x, -tangent.y)   # its tip points downstream
	if i % RAFT_EVERY == RAFT_EVERY / 2 and rng.randf() < CLOCK_CHANCE:
		var sgn := 1.0 if rng.randf() < 0.5 else -1.0
		var at := here + side * sgn * (w + rng.randf_range(3.0, 6.0))
		if not c.near_obstacle(at.x, at.y, 1.5):
			var sc := SeedClock.new()
			node.add_child(sc)
			sc.global_position = Vector3(at.x, c.terrain.ground_height(at.x, at.y) - 0.1, at.y)
			sc.rotation.y = rng.randf() * TAU

# A boulder sitting on the river bed and poking out of the water.
static func add_river_rock(c: Content, node: Node3D, rng: RandomNumberGenerator, at: Vector2, r: float, level: float, flow := Vector2(0, 1), pebble := false) -> void:
	for other in Registry.of("river_rocks"):
		var op: Vector3 = (other as Node3D).global_position
		if Vector2(op.x, op.z).distance_to(at) < r + float(other.get_meta("r")) + (0.1 if pebble else 0.8):
			return   # leave a gap you can steer through
	var rock := RockMaker.pick(r, rng)
	var g := rng.randf_range(0.42, 0.55)   # wet stone is darker
	var mat: Material = c.make_grain_material(Color(g, g * 1.02, g * 0.97), Vector3(0.5, 0.5, 0.5), 3.0)
	(mat as StandardMaterial3D).vertex_color_use_as_albedo = true
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	node.add_child(body)
	var bed := c.terrain.ground_height(at.x, at.y)
	# A deep channel can submerge the whole rock. Keep its base in the bed.
	var y := clampf(level - r * (0.75 if pebble else 0.55), bed + r * 0.45, bed + r * 0.6)
	body.global_position = Vector3(at.x, y, at.y)
	body.rotation = Vector3(rng.randf_range(-0.15, 0.15), rng.randf_range(0.0, TAU), rng.randf_range(-0.15, 0.15))
	body.set_meta("r", r * 0.85)
	body.set_meta("top", y + r * 0.8)
	var mi := MeshInstance3D.new()
	mi.mesh = rock["mesh"]
	mi.material_override = mat
	c.fade_far(mi)
	body.add_child(mi)
	var col := CollisionShape3D.new()
	col.shape = rock["shape"]
	body.add_child(col)
	Registry.add(body, "river_rocks")
	if y + r * 0.8 < level:
		return
	# White water breaking round the stone, trailing off downstream.
	var foam := MeshInstance3D.new()
	foam.mesh = foam_mesh()
	foam.material_override = foam_mat()
	foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	foam.visibility_range_end = 160.0
	node.add_child(foam)
	# The disc (radius 0.5) is stretched well past the stone: about 1.5 radii to each side and a long trail
	# downstream, so the white water shows round the stone, not hidden under it.
	var fr := r * (2.6 if pebble else 3.0)
	var fwd := Vector3(flow.x, 0.0, flow.y).normalized()
	foam.global_transform = Transform3D(Basis(Vector3(fwd.z, 0, -fwd.x) * fr, Vector3.UP, fwd * fr * 2.4), Vector3(at.x, level + 0.14, at.y) + fwd * fr * 0.55)

# A flat disc, its UVs running from the stone (0) out to the rim (1), longer downstream.
static var foam_mesh_cache: ArrayMesh
static func foam_mesh() -> ArrayMesh:
	if foam_mesh_cache != null:
		return foam_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEG := 20
	for k in SEG:
		var a0 := TAU * float(k) / SEG
		var a1 := TAU * float(k + 1) / SEG
		for v in [[Vector3.ZERO, Vector2(0.0, 0.0)], [Vector3(sin(a1), 0, cos(a1)) * 0.5, Vector2(1.0, a1)], [Vector3(sin(a0), 0, cos(a0)) * 0.5, Vector2(1.0, a0)]]:
			st.set_normal(Vector3.UP)
			st.set_uv(v[1])
			st.add_vertex(v[0])
	foam_mesh_cache = st.commit()
	return foam_mesh_cache

static var foam_mat_cache: ShaderMaterial
static func foam_mat() -> ShaderMaterial:
	if foam_mat_cache != null:
		return foam_mat_cache
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
// Soft white water: fluffy, see-through at its edges, tinted by the river and lit by the sun, so it melts
// into the water instead of sitting on it as white patches. It drifts downstream (the disc's +z).
render_mode blend_mix, cull_disabled, depth_draw_never, specular_disabled;
varying vec3 wpos;
// Hash that stays smooth for big inputs (the old sin() one turned into squares once the game had run a while).
float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
// Several layers, each turned to its own angle so no grid shows through.
float fluff(vec2 p) {
	float v = 0.0;
	v += noise(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p) * 0.5;
	v += noise(mat2(vec2(0.28, -0.96), vec2(0.96, 0.28)) * p * 2.1 + 3.7) * 0.3;
	v += noise(mat2(vec2(-0.7, 0.71), vec2(-0.71, -0.7)) * p * 4.3 + 9.1) * 0.2;
	return v;
}
void vertex() { wpos = vec3(VERTEX.x * 4.0, 0.0, VERTEX.z * 9.0) + vec3(mod(MODEL_MATRIX[3].x, 37.0), 0.0, mod(MODEL_MATRIX[3].z, 37.0)); }   // small numbers: far from the middle of the world, big ones break the noise
void fragment() {
	float r = UV.x;
	float t = mod(TIME, 600.0);
	// Two copies drifting downstream at different speeds, warped a little, so the foam churns as it goes.
	vec2 p = wpos.xz;
	vec2 warp = vec2(noise(p * 0.7 + vec2(0.0, -t * 0.8)), noise(p * 0.7 + vec2(5.2, -t * 0.8))) - 0.5;
	float n = fluff(p * 1.3 + warp * 1.2 + vec2(0.0, -t * 1.6)) * 0.6 + fluff(p * 2.4 - warp + vec2(2.0, -t * 2.6)) * 0.4;
	float body = 1.0 - smoothstep(0.15, 1.0, r);           // thick by the stone, thinning out to nothing at the rim
	float fine = fluff(vec2(p.x * 7.0, p.y * 3.5) + warp * 2.0 + vec2(0.0, -t * 4.0));   // small bubbles and streaks in it
	float a = smoothstep(0.4, 0.75, n + 0.3 * body) * body * body * mix(0.55, 1.0, smoothstep(0.3, 0.7, fine));
	ALBEDO = vec3(0.86, 0.92, 0.93);                       // a touch of the river's colour in it
	ROUGHNESS = 0.9;
	ALPHA = clamp(a * 0.75, 0.0, 0.7);
}
"""
	foam_mat_cache = ShaderMaterial.new()
	foam_mat_cache.shader = sh
	foam_mat_cache.render_priority = 2   # drawn over the river water
	return foam_mat_cache
