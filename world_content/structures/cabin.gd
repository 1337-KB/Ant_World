class_name Cabin
extends RefCounted

# A log cabin in a forest clearing: stacked logs, a slate roof with moss, a stone chimney that
# smokes, glowing windows, a porch and steps, with a hearth, table and bed inside. It is a huge
# landmark for an ant, and the door stands open so you can walk in.
#
# Everything solid is drawn as one mesh (colours baked into the vertices) so the cabin costs a few
# draw calls, and it has real collision, so you can climb its walls and walk on the roof.
# Local frame: x across the front, z toward the door (front is +z), y up. y = 0 is the floor.

const W := 26.0            # width, side to side
const D := 20.0            # depth, front to back
const WALL_H := 9.0
const RISE := 8.0          # height of the roof above the walls
const R := 0.5             # log radius
const DOOR_HALF := 2.4
const DOOR_H := 6.0


# Procedural surface for the whole cabin. Each part says what it is in its vertex colour's alpha (see the
# K_ constants), so the shader never has to guess from the colour:
#   logs        straight grain running along the log, long drying cracks, the odd knot, sawn ends paler,
#               weathered silver-grey on the upper side and damp-dark underneath
#   boards      planks with dark seams, each its own tone, grain along the board
#   paint       painted wood, worn through to bare grey wood in places
#   stone       one rock: granular, speckled, with pale lichen
#   masonry     a dry-stone wall: irregular stones with sunken mortar between, each stone its own colour
#   slate       overlapping rows of slates, each its own shade, a shadow under every row, lichen and moss
#   chinking    the pale lime mortar packed between the logs
# A bump from the same patterns lets the light catch the detail close up; it fades out with distance.
const K_LOG_X := 1.0
const K_LOG_Z := 0.92
const K_LOG_Y := 0.84
const K_BOARD_V := 0.76
const K_BOARD_H := 0.68
const K_PAINT := 0.6
const K_STONE := 0.52
const K_MASONRY := 0.44
const K_SLATE := 0.36
const K_CHINK := 0.28
const K_PLAIN := 0.2

const SURFACE_SHADER := """
shader_type spatial;

varying vec3 op;
varying vec3 on;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i + vec3(0,0,0)), hash(i + vec3(1,0,0)), f.x),
	               mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
	           mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x),
	               mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += vnoise(p) * a;
		p = p * 2.03 + vec3(11.7, 3.1, 7.3);
		a *= 0.5;
	}
	return s;
}

// Distances to the nearest and second nearest cell point, and the nearest cell's id.
vec2 voronoi(vec3 p, out vec3 cell) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	cell = i;
	for (int x = -1; x <= 1; x++)
	for (int y = -1; y <= 1; y++)
	for (int z = -1; z <= 1; z++) {
		vec3 g = vec3(float(x), float(y), float(z));
		vec3 o = vec3(hash(i + g), hash(i + g + 17.1), hash(i + g + 31.7)) * 0.85 + 0.075;
		vec3 r = g + o - f;
		float d = dot(r, r);
		if (d < d1) { d2 = d1; d1 = d; cell = i + g; }
		else if (d < d2) { d2 = d; }
	}
	return vec2(sqrt(d1), sqrt(d2));
}

vec3 lin(vec3 c) {
	return pow(c, vec3(2.2));
}

int kind_of(float a) {
	if (a > 0.96) return 0;   // log along x
	if (a > 0.88) return 1;   // log along z
	if (a > 0.8) return 2;    // log or post along y
	if (a > 0.72) return 3;   // vertical boards
	if (a > 0.64) return 4;   // boards along x
	if (a > 0.56) return 5;   // paint
	if (a > 0.48) return 6;   // stone
	if (a > 0.4) return 7;    // masonry
	if (a > 0.32) return 8;   // slate
	if (a > 0.24) return 9;   // chinking
	return 10;                // plain
}

vec3 axis_of(int k) {
	if (k == 0 || k == 4) return vec3(1.0, 0.0, 0.0);
	if (k == 1) return vec3(0.0, 0.0, 1.0);
	return vec3(0.0, 1.0, 0.0);
}

// Wood grain: fine streaks along the axis, slowly wandering. Returns 0..1.
float grain(vec3 p, vec3 ax) {
	float along = dot(p, ax);
	vec3 q = p - ax * along;
	float wander = vnoise(vec3(along * 0.08, 3.0, 1.0) + q * 0.6) * 1.5;
	vec3 g = q * 9.0 + vec3(wander);
	return vnoise(g + ax * along * 0.25) * 0.6 + vnoise(g * 2.3 + ax * along * 0.5 + 9.0) * 0.4;
}

// Long drying cracks running along a log.
float checks(vec3 p, vec3 ax) {
	float along = dot(p, ax);
	vec3 q = p - ax * along;
	float c = abs(vnoise(q * 3.4 + ax * along * 0.05 + 4.0) - 0.5);
	float runs = smoothstep(0.35, 0.55, vnoise(q * 0.8 + ax * along * 0.15 + 21.0));
	return smoothstep(0.022, 0.006, c) * runs;
}

// The slate rows: returns (u in row, v in row, tile id, row id) for the roof plane at p with normal n.
vec4 slate_uv(vec3 p, vec3 n) {
	vec3 across = cross(vec3(0.0, 1.0, 0.0), n);
	if (length(across) < 0.05) across = vec3(1.0, 0.0, 0.0);
	across = normalize(across);
	vec3 down = cross(n, across);
	float u = dot(p, across);
	float v = dot(p, down) / 0.62;
	float row = floor(v);
	float uu = u / 0.95 + row * 0.5 + (hash(vec3(row, 1.0, 2.0)) - 0.5) * 0.3;
	return vec4(fract(uu), fract(v), floor(uu), row);
}

// The surface height, for the bump.
float height_of(vec3 p, vec3 n, int k) {
	if (k <= 2) {
		vec3 ax = axis_of(k);
		return grain(p, ax) * 0.35 - checks(p, ax) * 0.8;
	}
	if (k == 3 || k == 4) {
		vec3 ax = axis_of(k);
		float seam_c = k == 3 ? dot(p, normalize(cross(vec3(0.0, 1.0, 0.0), n) + vec3(1e-4))) / 0.9 : p.z / 1.1;
		float f = fract(seam_c);
		float seam = 1.0 - smoothstep(0.0, 0.04, f) * smoothstep(1.0, 0.96, f);
		return grain(p, ax) * 0.25 - seam * 0.8;
	}
	if (k == 6) return fbm(p * 2.2) * 0.8 + vnoise(p * 12.0) * 0.15;
	if (k == 7) {
		vec3 cell;
		vec2 d = voronoi(p * vec3(0.85, 1.35, 0.85), cell);
		float edge = d.y - d.x;
		return smoothstep(0.0, 0.22, edge) * 0.9 + vnoise(p * 6.0) * 0.12;
	}
	if (k == 8) {
		vec4 s = slate_uv(p, n);
		float lip = smoothstep(0.0, 0.08, s.y);             // the shadowed lower edge of the row above
		float gap = smoothstep(0.0, 0.035, s.x) * smoothstep(1.0, 0.965, s.x);
		return (0.4 + s.y * 0.5) * lip * gap + vnoise(p * 7.0) * 0.08;
	}
	if (k == 9) return vnoise(p * 8.0) * 0.4;
	return vnoise(p * 4.0) * 0.1;
}

void vertex() {
	op = VERTEX;
	on = NORMAL;
}

void fragment() {
	int k = kind_of(COLOR.a);
	vec3 base = pow(COLOR.rgb, vec3(2.2));   // the colours are written as normal (sRGB) colours: turn them into linear light
	vec3 n = normalize(on);

	float h = height_of(op, n, k);
	float e = 0.03;
	vec3 grad = vec3(height_of(op + vec3(e, 0.0, 0.0), n, k) - h,
	                 height_of(op + vec3(0.0, e, 0.0), n, k) - h,
	                 height_of(op + vec3(0.0, 0.0, e), n, k) - h) / e;
	grad -= n * dot(grad, n);
	float bump = 0.045;
	if (k == 7) bump = 0.12;
	if (k == 8) bump = 0.08;
	if (k == 6) bump = 0.08;
	bump *= 1.0 - smoothstep(18.0, 60.0, length(VERTEX));
	vec3 view_grad = (VIEW_MATRIX * MODEL_MATRIX * vec4(grad, 0.0)).xyz;
	NORMAL = normalize(NORMAL - view_grad * bump);

	vec3 col = base;
	float rough = 0.85;
	float big = fbm(op * 0.3);                 // large slow variation shared by everything
	if (k <= 2) {
		vec3 ax = axis_of(k);
		float g = grain(op, ax);
		vec3 qa = op - ax * dot(op, ax);
		float fine = vnoise(qa * 34.0 + ax * dot(op, ax) * 0.9) * 0.6 + vnoise(qa * 70.0 + ax * dot(op, ax) * 2.0) * 0.4;
		col *= 0.66 + 0.5 * g + 0.3 * (fine - 0.5);
		// Darker streaks where the bark was stripped by hand.
		float strip = smoothstep(0.55, 0.75, vnoise((op - ax * dot(op, ax)) * 1.8 + ax * dot(op, ax) * 0.12 + 13.0));
		col *= 1.0 - strip * 0.28;
		// Sun and rain bleach the upper side toward grey; the underside stays darker and damp.
		float lum = dot(col, vec3(0.3, 0.55, 0.15));
		vec3 grey = vec3(lum) * vec3(1.04, 1.0, 0.94);
		float weather = smoothstep(0.35, 0.75, big) * (0.25 + 0.35 * clamp(n.y, 0.0, 1.0));
		col = mix(col, grey, weather);
		col *= mix(0.68, 1.0, smoothstep(-0.9, 0.1, n.y));
		col *= 1.0 - checks(op, ax) * 0.65;
		float knot = smoothstep(0.84, 0.9, vnoise(op * vec3(0.9, 1.4, 0.9) + 5.0));
		col = mix(col, base * 0.4, knot * 0.8);
		// Sawn ends: paler, with faint rings and radial splits.
		float endf = smoothstep(0.75, 0.9, abs(dot(n, ax)));
		vec3 q = op - ax * dot(op, ax);
		float rings = 0.5 + 0.5 * sin(length(fract(q + 0.5) - 0.5) * 70.0 + vnoise(q * 3.0) * 4.0);
		col = mix(col, base * vec3(1.55, 1.42, 1.2) * (0.8 + 0.2 * rings), endf * 0.85);
		rough = 0.82;
	} else if (k == 3 || k == 4) {
		vec3 ax = axis_of(k);
		float seam_c = k == 3 ? dot(op, normalize(cross(vec3(0.0, 1.0, 0.0), n) + vec3(1e-4))) / 0.9 : op.z / 1.1;
		float f = fract(seam_c);
		float seam = 1.0 - smoothstep(0.0, 0.04, f) * smoothstep(1.0, 0.96, f);
		float tone = 0.84 + 0.3 * hash(vec3(floor(seam_c), 3.0, 7.0));
		col *= tone * (0.8 + 0.35 * grain(op, ax));
		col *= mix(1.0, 0.35, seam);
		if (k == 4 && n.y > 0.9) col *= 0.92 + 0.1 * smoothstep(0.3, 0.7, big);   // worn paths on the floor
		rough = 0.8;
	} else if (k == 5) {
		float worn = smoothstep(0.66, 0.74, fbm(op * 2.6 + 4.0));
		vec3 bare = lin(vec3(0.32, 0.28, 0.24)) * (0.8 + 0.35 * grain(op, vec3(0.0, 1.0, 0.0)));
		col *= 0.92 + 0.1 * vnoise(op * vec3(1.0, 14.0, 1.0));             // brush strokes
		col = mix(col, bare, worn);
		rough = mix(0.6, 0.85, worn);
	} else if (k == 6) {
		col *= 0.72 + 0.45 * fbm(op * 2.2);
		col *= 0.9 + 0.2 * vnoise(op * 12.0);
		float lichen = smoothstep(0.76, 0.82, vnoise(op * 1.6 + 8.0) * 0.7 + vnoise(op * 6.0) * 0.3);
		col = mix(col, lin(vec3(0.56, 0.57, 0.48)), lichen * 0.35);
		rough = 0.92;
	} else if (k == 7) {
		vec3 cell;
		vec2 d = voronoi(op * vec3(0.85, 1.35, 0.85), cell);
		float edge = d.y - d.x;
		float mortar = 1.0 - smoothstep(0.03, 0.09, edge);
		float c1 = hash(cell + 3.3);
		vec3 stone = base * (0.72 + 0.5 * c1);
		if (hash(cell + 9.1) > 0.8) stone *= vec3(1.12, 0.98, 0.82);      // the odd rusty stone
		if (hash(cell + 5.7) < 0.15) stone *= vec3(0.9, 0.95, 1.05);      // and a cool blue-grey one
		stone *= 0.82 + 0.3 * fbm(op * 3.0) ;
		stone *= 0.85 + 0.15 * smoothstep(0.0, 0.25, edge);               // rounded: darker toward the joints
		vec3 mortar_c = lin(vec3(0.46, 0.44, 0.4)) * (0.8 + 0.3 * vnoise(op * 9.0));
		col = mix(stone, mortar_c * 0.7, mortar);
		float lichen = smoothstep(0.78, 0.84, vnoise(op * 1.4 + 2.0) * 0.7 + vnoise(op * 6.0) * 0.3) * (1.0 - mortar);
		col = mix(col, lin(vec3(0.56, 0.57, 0.48)), lichen * 0.35);
		rough = 0.93;
	} else if (k == 8) {
		vec4 s = slate_uv(op, n);
		float t = hash(vec3(s.z, s.w, 5.0));
		vec3 slate = base * (0.78 + 0.4 * t);
		slate *= mix(vec3(1.0), vec3(0.96, 0.98, 1.06), step(0.5, hash(vec3(s.z, s.w, 9.0))));
		slate *= mix(vec3(1.0), vec3(1.04, 0.98, 1.02), step(0.75, hash(vec3(s.z, s.w, 13.0))));   // a purple-ish one
		slate *= 0.9 + 0.15 * vnoise(op * vec3(6.0, 1.0, 6.0));
		float lip = smoothstep(0.0, 0.1, s.y);
		float gap = smoothstep(0.0, 0.035, s.x) * smoothstep(1.0, 0.965, s.x);
		col = slate * mix(0.35, 1.0, lip * gap);
		// Lichen rosettes and moss, more of them low on the roof where it stays damp.
		float lichen = smoothstep(0.8, 0.86, vnoise(op * 2.3 + 6.0) * 0.7 + vnoise(op * 7.0) * 0.3);
		col = mix(col, lin(vec3(0.5, 0.5, 0.36)), lichen * 0.35);
		float moss = smoothstep(0.66, 0.78, fbm(op * 0.5 + 1.0)) * (0.3 + 0.7 * (1.0 - lip));
		col = mix(col, lin(vec3(0.2, 0.26, 0.1)) * (0.8 + 0.4 * vnoise(op * 5.0)), moss * 0.8);
		rough = mix(0.5, 0.95, moss + lichen * 0.5);
	} else if (k == 9) {
		col *= 0.85 + 0.25 * vnoise(op * 8.0);
		col *= 0.95 + 0.1 * vnoise(op * 30.0);
		rough = 0.95;
	} else {
		col *= 0.92 + 0.12 * vnoise(op * 4.0);
	}

	// Dirt, damp and moss at the foot of the walls and on the foundation.
	float low = 1.0 - smoothstep(-0.4, 2.2, op.y + 0.6);
	if (k != 10) {
		float moss_n = fbm(op * vec3(1.6, 2.4, 1.6));
		float moss = low * smoothstep(0.45, 0.7, moss_n + low * 0.2) * (k <= 4 ? 0.35 : 0.9);
		col = mix(col, lin(vec3(0.19, 0.25, 0.1)) * (0.7 + moss_n * 0.6), moss * 0.7);
		col *= mix(1.0, 0.7, low * 0.5);
		rough = mix(rough, 1.0, moss);
	}

	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.3, 1.0);
	SPECULAR = 0.3;
}
"""

const GLASS_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;

varying vec3 op;

void vertex() {
	op = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// A warm glow that wavers a little like lamplight, with a hint of uneven old glass.
	float t = TIME;
	float flick = 0.88 + 0.08 * sin(t * 7.3 + op.x) + 0.05 * sin(t * 13.1 + op.z * 1.7);
	float swirl = 0.5 + 0.5 * sin(op.y * 3.0 + op.x * 1.3 + t * 0.6);
	vec3 warm = mix(vec3(1.0, 0.62, 0.25), vec3(1.0, 0.8, 0.45), swirl * 0.5);
	ALBEDO = warm * flick;
}
"""

static var surface_shader: Shader
static var glass_shader: Shader

static func surface_material() -> ShaderMaterial:
	if surface_shader == null:
		surface_shader = Shader.new()
		surface_shader.code = SURFACE_SHADER
	var m := ShaderMaterial.new()
	m.shader = surface_shader
	return m

static func glass_material() -> ShaderMaterial:
	if glass_shader == null:
		glass_shader = Shader.new()
		glass_shader.code = GLASS_SHADER
	var m := ShaderMaterial.new()
	m.shader = glass_shader
	return m

# A colour tagged with what the surface is (one of the K_ constants), for the shader.
static func kc(c: Color, kind: float) -> Color:
	return Color(c.r, c.g, c.b, kind)

static func wood(rng: RandomNumberGenerator, base: Color = Color(0.33, 0.23, 0.15)) -> Color:
	var k := rng.randf_range(0.85, 1.12)
	return Color(base.r * k, base.g * k * rng.randf_range(0.97, 1.03), base.b * k)

static func box(b: Flora.Builder, size: Vector3, pos: Vector3, color: Color, rot: Basis = Basis.IDENTITY) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	b.add(bm, Transform3D(rot, pos), color)

static func box_xf(b: Flora.Builder, size: Vector3, xf: Transform3D, color: Color) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	b.add(bm, xf, color)

# A log lying along x.
static func log_x(b: Flora.Builder, length: float, pos: Vector3, color: Color) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = R
	cm.bottom_radius = R
	cm.height = length
	cm.radial_segments = 14
	cm.rings = 1
	b.add(cm, Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), pos), kc(color, K_LOG_X))

# A log lying along z.
static func log_z(b: Flora.Builder, length: float, pos: Vector3, color: Color) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = R
	cm.bottom_radius = R
	cm.height = length
	cm.radial_segments = 14
	cm.rings = 1
	b.add(cm, Transform3D(Basis(Vector3(1, 0, 0), PI * 0.5), pos), kc(color, K_LOG_Z))

static func ball(b: Flora.Builder, r: float, pos: Vector3, scale: Vector3, color: Color) -> void:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 8
	sm.rings = 4
	b.add(sm, Transform3D(Basis.from_scale(scale), pos), color)

static func col(body: StaticBody3D, size: Vector3, pos: Vector3, rot: Basis = Basis.IDENTITY) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = Transform3D(rot, pos)
	body.add_child(cs)

# Where a point in the cabin's frame is in the world.
static func to_world(site: Dictionary, lx: float, lz: float) -> Vector2:
	var yaw: float = site["yaw"]
	return Vector2(float(site["x"]) + lx * cos(yaw) + lz * sin(yaw), float(site["z"]) - lx * sin(yaw) + lz * cos(yaw))

static func build(c: Content, site: Dictionary) -> void:
	var terrain: Terrain = c.terrain
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(int(site["x"]), int(site["z"])))
	var cx: float = site["x"]
	var cz: float = site["z"]
	var yaw: float = site["yaw"]

	# The floor sits just above the highest ground under the footprint; the foundation reaches down to meet the rest.
	var gy := -1000.0
	for lx: float in [-14.0, -7.0, 0.0, 7.0, 14.0]:
		for lz: float in [-11.0, -4.0, 4.0, 11.0, 17.0]:
			var wp := to_world(site, lx, lz)
			gy = maxf(gy, terrain.ground_height(wp.x, wp.y))
	gy += 0.5

	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	c.m.stream.region_node(c.m.stream.region_key(cx, cz)).add_child(body)
	body.global_position = Vector3(cx, gy, cz)
	body.rotation.y = yaw
	body.set_meta("climbable", true)

	make(body, site, gy, rng, func(x: float, z: float) -> float: return terrain.ground_height(x, z))
	for mi in body.get_children():
		if mi is MeshInstance3D and mi.has_meta("fade"):
			c.fade_far(mi)

	# A ring of bushes at the edge of the yard, so the cabin sits in the trees.
	for i in 16:
		var a := TAU * float(i) / 16.0 + rng.randf_range(-0.15, 0.15)
		var lx4 := cos(a) * (W * 0.5 + 8.0 + rng.randf_range(0.0, 4.0))
		var lz4 := sin(a) * (D * 0.5 + 8.0 + rng.randf_range(0.0, 4.0)) + 2.0
		var wp3 := to_world(site, lx4, lz4)
		c.add_shrub(wp3.x, wp3.y, rng)

static func _flat_sphere() -> SphereMesh:
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 8
	sm.rings = 4
	return sm

# Everything but the bushes round the yard, built onto `body` (whose origin is the middle of the floor).
# ground(x, z) gives the ground height at a world position, for the stepping stones.
static func make(body: StaticBody3D, site: Dictionary, gy: float, rng: RandomNumberGenerator, ground: Callable) -> void:
	var b := Flora.Builder.new()   # the solid wood and stone
	var g := Flora.Builder.new()   # glowing window glass

	var slate := kc(Color(0.25, 0.27, 0.3), K_SLATE)
	var slate_dark := kc(Color(0.18, 0.19, 0.22), K_SLATE)
	var trim := kc(Color(0.3, 0.14, 0.1), K_PAINT)             # barn-red paint, weathered
	var shutter := kc(Color(0.26, 0.32, 0.27), K_PAINT)        # faded green paint
	var plank_v := kc(Color(0.34, 0.23, 0.14), K_BOARD_V)
	var plank_h := kc(Color(0.36, 0.25, 0.15), K_BOARD_H)
	var dark_v := kc(Color(0.24, 0.16, 0.1), K_BOARD_V)
	var dark_h := kc(Color(0.24, 0.16, 0.1), K_BOARD_H)
	var chink := kc(Color(0.52, 0.49, 0.43), K_CHINK)

	# ---------- Foundation and floor ----------
	box(b, Vector3(W + 2.4, 9.0, D + 2.4), Vector3(0, -4.9, 0), kc(Color(0.44, 0.42, 0.39), K_MASONRY))
	for i in 22:
		var t := float(i) / 22.0 * 4.0
		var side := int(t)
		var u := (t - float(side)) * 2.0 - 1.0
		var pos := Vector3.ZERO
		match side:
			0: pos = Vector3(u * (W * 0.5 + 1.2), 0.0, D * 0.5 + 1.2)
			1: pos = Vector3(W * 0.5 + 1.2, 0.0, u * (D * 0.5 + 1.2))
			2: pos = Vector3(-u * (W * 0.5 + 1.2), 0.0, -(D * 0.5 + 1.2))
			_: pos = Vector3(-(W * 0.5 + 1.2), 0.0, -u * (D * 0.5 + 1.2))
		var gray := rng.randf_range(0.38, 0.55)
		ball(b, 1.0, pos + Vector3(rng.randf_range(-0.3, 0.3), -0.4, rng.randf_range(-0.3, 0.3)), Vector3(rng.randf_range(1.2, 1.9), rng.randf_range(0.7, 1.1), rng.randf_range(1.0, 1.6)), kc(Color(gray, gray * 0.97, gray * 0.92), K_STONE))
	box(b, Vector3(W - 0.2, 0.5, D - 0.2), Vector3(0, -0.25, 0), kc(Color(0.38, 0.27, 0.17), K_BOARD_H))
	col(body, Vector3(W + 2.4, 9.0, D + 2.4), Vector3(0, -4.9, 0))
	col(body, Vector3(W + 1.0, 1.4, D + 1.0), Vector3(0, -0.7, 0))

	# ---------- Log walls ----------
	var rows := int(WALL_H)
	for i in rows:
		var y := R + float(i)
		var long_fb := i % 2 == 0   # the corners lock together: the logs take turns reaching past the corner
		var fb_len := W + 1.6 if long_fb else W - 1.0
		var side_len := D - 1.0 if long_fb else D + 1.6
		var cw := wood(rng)
		log_x(b, fb_len, Vector3(0, y, -D * 0.5), cw)                       # back
		if y + R <= DOOR_H + 0.01:
			var seg := fb_len * 0.5 - DOOR_HALF
			log_x(b, seg, Vector3(-(DOOR_HALF + seg * 0.5), y, D * 0.5), wood(rng))
			log_x(b, seg, Vector3(DOOR_HALF + seg * 0.5, y, D * 0.5), wood(rng))
		else:
			log_x(b, fb_len, Vector3(0, y, D * 0.5), wood(rng))
		log_z(b, side_len, Vector3(-W * 0.5, y, 0), wood(rng))
		log_z(b, side_len, Vector3(W * 0.5, y, 0), wood(rng))
		# Chinking: the pale mortar packed into the groove above each log.
		if i < rows - 1:
			var cy := y + R
			box(b, Vector3(W - 0.6, 0.34, 0.62), Vector3(0, cy, -D * 0.5), chink)
			box(b, Vector3(0.62, 0.34, D - 0.6), Vector3(-W * 0.5, cy, 0), chink)
			box(b, Vector3(0.62, 0.34, D - 0.6), Vector3(W * 0.5, cy, 0), chink)
			if cy > DOOR_H + 0.01:
				box(b, Vector3(W - 0.6, 0.34, 0.62), Vector3(0, cy, D * 0.5), chink)
			else:
				var cseg := (W - 0.6) * 0.5 - DOOR_HALF - 0.3
				box(b, Vector3(cseg, 0.34, 0.62), Vector3(-(DOOR_HALF + 0.3 + cseg * 0.5), cy, D * 0.5), chink)
				box(b, Vector3(cseg, 0.34, 0.62), Vector3(DOOR_HALF + 0.3 + cseg * 0.5, cy, D * 0.5), chink)
	col(body, Vector3(W + 2.0, WALL_H + 1.0, 2.0), Vector3(0, WALL_H * 0.5 + 0.5, -D * 0.5))
	col(body, Vector3(2.0, WALL_H + 1.0, D + 2.0), Vector3(-W * 0.5, WALL_H * 0.5 + 0.5, 0))
	col(body, Vector3(2.0, WALL_H + 1.0, D + 2.0), Vector3(W * 0.5, WALL_H * 0.5 + 0.5, 0))
	var front_seg := (W + 1.6) * 0.5 - DOOR_HALF
	col(body, Vector3(front_seg, WALL_H + 1.0, 2.0), Vector3(-(DOOR_HALF + front_seg * 0.5), WALL_H * 0.5 + 0.5, D * 0.5))
	col(body, Vector3(front_seg, WALL_H + 1.0, 2.0), Vector3(DOOR_HALF + front_seg * 0.5, WALL_H * 0.5 + 0.5, D * 0.5))
	col(body, Vector3(DOOR_HALF * 2.0 + 1.0, WALL_H - DOOR_H + 1.0, 2.0), Vector3(0, (WALL_H + DOOR_H) * 0.5 + 0.5, D * 0.5))
	# Solid gable ends, built as stacked blocks that follow the triangle, so nothing is hollow up there.
	for gi2 in 4:
		var gk := float(gi2)
		var gw := (W + 0.8) * (1.0 - (gk + 0.5) / 4.0)
		for gz: float in [-1.0, 1.0]:
			col(body, Vector3(gw, RISE / 4.0 + 0.2, 1.6), Vector3(0, WALL_H + RISE * (gk + 0.5) / 4.0, gz * D * 0.5))

	# Door frame and an open door.
	box(b, Vector3(0.55, DOOR_H + 0.4, 0.9), Vector3(-DOOR_HALF - 0.2, (DOOR_H + 0.4) * 0.5, D * 0.5 + 0.15), dark_v)
	box(b, Vector3(0.55, DOOR_H + 0.4, 0.9), Vector3(DOOR_HALF + 0.2, (DOOR_H + 0.4) * 0.5, D * 0.5 + 0.15), dark_v)
	box(b, Vector3(DOOR_HALF * 2.0 + 1.2, 0.6, 0.9), Vector3(0, DOOR_H + 0.2, D * 0.5 + 0.15), dark_h)
	var hinge := Transform3D(Basis(Vector3.UP, -1.3), Vector3(-DOOR_HALF + 0.1, 0.0, D * 0.5 + 0.5))
	box_xf(b, Vector3(DOOR_HALF - 0.2, DOOR_H - 0.2, 0.35), hinge * Transform3D(Basis.IDENTITY, Vector3(DOOR_HALF * 0.5, DOOR_H * 0.5, 0)), plank_v)
	box_xf(b, Vector3(DOOR_HALF - 0.2, 0.3, 0.45), hinge * Transform3D(Basis.IDENTITY, Vector3(DOOR_HALF * 0.5, 1.6, 0)), dark_v)
	box_xf(b, Vector3(DOOR_HALF - 0.2, 0.3, 0.45), hinge * Transform3D(Basis.IDENTITY, Vector3(DOOR_HALF * 0.5, 4.6, 0)), dark_v)

	# ---------- Windows (glass glows, frames and shutters are wood) ----------
	var panes: Array = [
		[Vector3(-7.6, 4.2, D * 0.5 + R + 0.05), Vector2(3.0, 3.4), 0.0],
		[Vector3(7.6, 4.2, D * 0.5 + R + 0.05), Vector2(3.0, 3.4), 0.0],
		[Vector3(0, WALL_H + 3.2, D * 0.5 + 0.55), Vector2(2.0, 2.8), 0.0],       # the little upper window in the gable
		[Vector3(-W * 0.5 - R - 0.05, 4.2, 1.5), Vector2(3.0, 3.4), PI * 0.5],
		[Vector3(0, 4.2, -D * 0.5 - R - 0.05), Vector2(3.0, 3.4), 0.0],
	]
	for p in panes:
		var pos: Vector3 = p[0]
		var sz: Vector2 = p[1]
		var rot := Basis(Vector3.UP, float(p[2]))
		box(g, Vector3(sz.x, sz.y, 0.12), pos, Color(1.0, 0.72, 0.33), rot)
		var fwd := rot * Vector3(0, 0, 0.1)
		box(b, Vector3(sz.x + 0.7, sz.y + 0.7, 0.2), pos - fwd * 1.0, dark_v, rot)
		box(b, Vector3(0.18, sz.y, 0.2), pos + fwd * 1.2, dark_v, rot)           # the bars across the glass
		box(b, Vector3(sz.x, 0.18, 0.2), pos + fwd * 1.2, dark_v, rot)
		box(b, Vector3(sz.x + 1.0, 0.3, 0.5), pos + Vector3(0, -sz.y * 0.5 - 0.35, 0) + fwd * 1.5, trim, rot)   # the sill
	for sx: float in [-1.0, 1.0]:
		var shutter_x := 7.6 * sx
		box(b, Vector3(1.2, 3.6, 0.25), Vector3(shutter_x - 2.4, 4.2, D * 0.5 + R + 0.15), shutter)
		box(b, Vector3(1.2, 3.6, 0.25), Vector3(shutter_x + 2.4, 4.2, D * 0.5 + R + 0.15), shutter)

	# ---------- Gables and roof ----------
	var wall_top := WALL_H
	for sz: float in [-1.0, 1.0]:
		var pm := PrismMesh.new()
		pm.size = Vector3(W + 0.8, RISE, 0.9)
		pm.left_to_right = 0.5
		b.add(pm, Transform3D(Basis.IDENTITY, Vector3(0, wall_top + RISE * 0.5, sz * D * 0.5)), plank_v)
	var th := atan(RISE / (W * 0.5))
	var yr := wall_top + RISE + 0.45
	var slab_len := (W * 0.5) / cos(th) + 1.9
	var slab_w := D + 3.4
	for side: float in [-1.0, 1.0]:
		var down := Vector3(side * cos(th), -sin(th), 0)
		var center := Vector3(0, yr, 0) + down * (slab_len * 0.5 - 0.4)
		var rb := Basis(Vector3(0, 0, 1), -side * th)
		var xf := Transform3D(rb, center)
		box_xf(b, Vector3(slab_len, 0.8, slab_w), xf, slate)
		# The slates, their rows and the moss on them are drawn by the shader. Painted barge boards on the gable edges.
		for sz2: float in [-1.0, 1.0]:
			box_xf(b, Vector3(slab_len + 0.2, 0.95, 0.4), xf * Transform3D(Basis.IDENTITY, Vector3(0, -0.1, sz2 * (slab_w * 0.5))), trim)
		col(body, Vector3(slab_len, 1.6, slab_w), center + rb * Vector3(0, -0.4, 0), rb)
	box(b, Vector3(1.3, 0.55, slab_w + 0.2), Vector3(0, yr + 0.55, 0), slate_dark)

	# ---------- Stone chimney ----------
	var ch_top := yr + 3.6
	var ch_pos := Vector3(W * 0.5 + 1.7, 0, -4.0)
	# Fieldstone: a broad base up to the eaves, then a narrower stack, with a sloped shoulder between.
	var fieldstone := kc(Color(0.44, 0.42, 0.39), K_MASONRY)
	var shoulder := WALL_H - 1.0
	box(b, Vector3(3.8, shoulder + 0.5, 3.6), ch_pos + Vector3(0, (shoulder - 0.5) * 0.5, 0), fieldstone)
	box(b, Vector3(3.3, 1.2, 3.2), ch_pos + Vector3(0, shoulder + 0.5, 0), fieldstone, Basis(Vector3(0, 0, 1), 0.0))
	box(b, Vector3(3.0, ch_top - shoulder, 2.9), ch_pos + Vector3(0, shoulder + (ch_top - shoulder) * 0.5, 0), fieldstone)
	box(b, Vector3(4.1, 0.5, 3.8), ch_pos + Vector3(0, ch_top + 0.3, 0), kc(Color(0.34, 0.33, 0.32), K_STONE))
	col(body, Vector3(3.4, ch_top + 0.5, 3.2), ch_pos + Vector3(0, (ch_top - 0.5) * 0.5, 0))

	# ---------- Porch ----------
	box(b, Vector3(9.0, 0.5, 5.0), Vector3(0, -0.25, D * 0.5 + 2.6), kc(Color(0.4, 0.29, 0.18), K_BOARD_H))
	box(b, Vector3(8.6, 7.0, 4.6), Vector3(0, -4.0, D * 0.5 + 2.6), kc(Color(0.42, 0.4, 0.37), K_MASONRY))
	box(b, Vector3(5.2, 4.0, 1.5), Vector3(0, -2.6, D * 0.5 + 5.9), kc(Color(0.44, 0.42, 0.39), K_MASONRY))
	box(b, Vector3(5.2, 0.5, 1.5), Vector3(0, -0.8, D * 0.5 + 5.9), kc(Color(0.42, 0.3, 0.19), K_BOARD_H))
	col(body, Vector3(9.0, 0.5, 5.0), Vector3(0, -0.25, D * 0.5 + 2.6))
	col(body, Vector3(8.6, 7.0, 4.6), Vector3(0, -4.0, D * 0.5 + 2.6))
	col(body, Vector3(5.2, 4.8, 1.5), Vector3(0, -2.9, D * 0.5 + 5.9))
	for sx3: float in [-1.0, 1.0]:
		var post := CylinderMesh.new()
		post.top_radius = 0.3
		post.bottom_radius = 0.34
		post.height = 7.2
		post.radial_segments = 14
		b.add(post, Transform3D(Basis.IDENTITY, Vector3(sx3 * 4.0, 3.6, D * 0.5 + 4.8)), kc(wood(rng, Color(0.38, 0.27, 0.17)), K_LOG_Y))
	box(b, Vector3(8.8, 0.6, 0.7), Vector3(0, 7.2, D * 0.5 + 4.8), kc(Color(0.3, 0.21, 0.13), K_LOG_X))
	var porch_roof := Basis(Vector3(1, 0, 0), 0.14)
	box(b, Vector3(10.4, 0.5, 6.6), Vector3(0, 7.9, D * 0.5 + 2.5), slate, porch_roof)
	col(body, Vector3(10.4, 1.2, 6.6), Vector3(0, 7.6, D * 0.5 + 2.5), porch_roof)
	for sx4: float in [-1.0, 1.0]:
		col(body, Vector3(0.8, 7.4, 0.8), Vector3(sx4 * 4.0, 3.7, D * 0.5 + 4.8))

	# ---------- Inside: hearth, table, bed ----------
	box(b, Vector3(2.6, 4.8, 5.6), Vector3(W * 0.5 - 1.7, 2.4, -4.0), kc(Color(0.47, 0.45, 0.42), K_MASONRY))
	box(b, Vector3(0.9, 2.6, 3.2), Vector3(W * 0.5 - 3.05, 1.5, -4.0), kc(Color(0.05, 0.04, 0.04), K_PLAIN))
	box(g, Vector3(0.5, 0.9, 2.2), Vector3(W * 0.5 - 3.0, 0.6, -4.0), Color(1.0, 0.45, 0.12))
	col(body, Vector3(2.6, 4.8, 5.6), Vector3(W * 0.5 - 1.7, 2.4, -4.0))
	box(b, Vector3(5.6, 0.4, 3.4), Vector3(-3.0, 3.0, 3.0), plank_h)
	for lx2: float in [-1.0, 1.0]:
		for lz2: float in [-1.0, 1.0]:
			box(b, Vector3(0.45, 2.8, 0.45), Vector3(-3.0 + lx2 * 2.4, 1.4, 3.0 + lz2 * 1.4), dark_v)
	col(body, Vector3(5.6, 3.0, 3.4), Vector3(-3.0, 1.5, 3.0))
	box(b, Vector3(7.0, 1.0, 3.8), Vector3(-W * 0.5 + 4.3, 0.5, -D * 0.5 + 2.4), dark_h)
	box(b, Vector3(6.6, 0.7, 3.4), Vector3(-W * 0.5 + 4.3, 1.35, -D * 0.5 + 2.4), kc(Color(0.8, 0.76, 0.66), K_PLAIN))
	box(b, Vector3(4.2, 0.8, 3.5), Vector3(-W * 0.5 + 5.6, 1.6, -D * 0.5 + 2.4), kc(Color(0.45, 0.18, 0.13), K_PLAIN))
	box(b, Vector3(1.6, 0.6, 2.4), Vector3(-W * 0.5 + 1.6, 1.9, -D * 0.5 + 2.4), kc(Color(0.86, 0.82, 0.72), K_PLAIN))
	col(body, Vector3(7.0, 1.9, 3.8), Vector3(-W * 0.5 + 4.3, 0.95, -D * 0.5 + 2.4))
	for i in 2:
		var stool := CylinderMesh.new()
		stool.top_radius = 0.9
		stool.bottom_radius = 0.8
		stool.height = 1.7
		stool.radial_segments = 14
		b.add(stool, Transform3D(Basis.IDENTITY, Vector3(-5.5 + float(i) * 5.5, 0.85, 5.8)), kc(Color(0.42, 0.3, 0.19), K_LOG_Y))
		col(body, Vector3(1.7, 1.7, 1.7), Vector3(-5.5 + float(i) * 5.5, 0.85, 5.8))

	# ---------- Outside: woodpile and a path of stepping stones ----------
	var pile_x := -W * 0.5 - 3.6
	box(b, Vector3(5.2, 6.0, 4.4), Vector3(pile_x, -3.0, 4.0), kc(Color(0.42, 0.4, 0.37), K_MASONRY))
	for row in 4:
		var n := 5 - (row % 2)
		for k in n:
			log_z(b, 3.8, Vector3(pile_x + (float(k) - float(n - 1) * 0.5) * 0.95, 0.4 + float(row) * 0.8, 4.0), wood(rng, Color(0.48, 0.34, 0.21)))
	col(body, Vector3(5.2, 3.8, 4.4), Vector3(pile_x, 1.2, 4.0))
	for i in 9:
		var lz3 := D * 0.5 + 8.5 + float(i) * 2.6
		var lx3 := rng.randf_range(-0.9, 0.9) + sin(float(i) * 0.7) * 1.2
		var wp2 := to_world(site, lx3, lz3)
		var gh: float = ground.call(wp2.x, wp2.y)
		var stone := CylinderMesh.new()
		stone.top_radius = 1.1
		stone.bottom_radius = 1.3
		stone.height = 0.6
		stone.radial_segments = 7
		var sg := rng.randf_range(0.42, 0.55)
		b.add(stone, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(lx3, gh - gy + 0.05, lz3)), kc(Color(sg, sg * 0.98, sg * 0.92), K_STONE))
		col(body, Vector3(2.0, 1.2, 2.0), Vector3(lx3, gh - gy + 0.05, lz3))

	# ---------- Build the meshes ----------
	var mi := MeshInstance3D.new()
	mi.mesh = b.build()
	mi.material_override = surface_material()
	mi.set_meta("fade", true)
	body.add_child(mi)

	var gi := MeshInstance3D.new()
	gi.mesh = g.build()
	gi.material_override = glass_material()
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi.set_meta("fade", true)
	body.add_child(gi)

	# ---------- Light and smoke ----------
	var room := OmniLight3D.new()
	room.light_color = Color(1.0, 0.68, 0.38)
	room.light_energy = 2.2
	room.omni_range = 22.0
	room.position = Vector3(0, 6.0, 1.0)
	# The walls must block this light. Without shadows it shines straight through them and tints the outside walls and chimney orange.
	room.shadow_enabled = true
	room.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	room.shadow_normal_bias = 2.0
	body.add_child(room)
	var porch_light := OmniLight3D.new()
	porch_light.light_color = Color(1.0, 0.72, 0.4)
	porch_light.light_energy = 1.6
	porch_light.omni_range = 18.0
	porch_light.position = Vector3(0, 5.5, D * 0.5 + 6.0)
	body.add_child(porch_light)
	var lantern := MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.35
	lm.height = 0.7
	lantern.mesh = lm
	var lantern_mat := StandardMaterial3D.new()
	lantern_mat.albedo_color = Color(1.0, 0.8, 0.45)
	lantern_mat.emission_enabled = true
	lantern_mat.emission = Color(1.0, 0.6, 0.2)
	lantern_mat.emission_energy_multiplier = 3.0
	lantern.material_override = lantern_mat
	lantern.position = Vector3(4.0, 5.9, D * 0.5 + 5.4)
	body.add_child(lantern)
	var hearth_light := OmniLight3D.new()
	hearth_light.light_color = Color(1.0, 0.5, 0.2)
	hearth_light.light_energy = 2.0
	hearth_light.omni_range = 11.0
	hearth_light.position = Vector3(W * 0.5 - 3.5, 1.8, -4.0)
	hearth_light.shadow_enabled = true   # keeps the fire's light inside, off the outside of the chimney and walls
	hearth_light.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	hearth_light.shadow_normal_bias = 2.0
	body.add_child(hearth_light)
	var flicker := hearth_light.create_tween().set_loops()
	flicker.tween_property(hearth_light, "light_energy", 2.7, 0.32).set_trans(Tween.TRANS_SINE)
	flicker.tween_property(hearth_light, "light_energy", 1.5, 0.41).set_trans(Tween.TRANS_SINE)
	flicker.tween_property(hearth_light, "light_energy", 2.3, 0.27).set_trans(Tween.TRANS_SINE)

	# Smoke curling out of the chimney and drifting with the wind.
	var smoke := Effects.make(64, 8.0, 3.6, false,
		[Color(0.88, 0.88, 0.88, 0.0), Color(0.88, 0.88, 0.88, 0.6), Color(0.82, 0.82, 0.84, 0.0)], [0.5, 1.2, 2.6])
	# Ragged, drifting wisps (effects.gd) rather than round puffs, lit by the sky around them.
	(smoke.mesh as QuadMesh).material = Effects.wisp_material(Color(1, 1, 1, 1), 1.0, 0.05, 0.6, Vector2(0.3, 2.0))
	smoke.direction = Vector3.UP
	smoke.spread = 7.0
	smoke.initial_velocity_min = 2.4
	smoke.initial_velocity_max = 3.4
	smoke.gravity = Vector3(0.45, 0.5, 0.3)
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.7
	smoke.emitting = true
	body.add_child(smoke)
	smoke.position = ch_pos + Vector3(0, ch_top + 0.6, 0)

