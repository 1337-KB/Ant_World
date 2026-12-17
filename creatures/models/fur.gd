class_name Fur
extends RefCounted

# Fur by shells: the body is drawn again a few times, each a little further out along its surface, and
# each shell keeps only the spots where a hair reaches that far. Close up it reads as thousands of hairs,
# darker at the roots and lighter at the tips, without a mesh for each one. The hairs lean a little
# backward along the body (comb), so the coat lies down instead of standing straight out like a brush.
# Used by the woolly bear caterpillar (tundra).

const SHADER := """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
uniform float shell = 0.0;          // 0 at the skin, 1 at the tips
uniform float length = 0.2;         // how long the hairs are
uniform float density = 40.0;       // hairs per unit
uniform float thin = 0.75;          // how much thinner a hair is at its tip than at its root
uniform vec3 comb = vec3(0.0, 0.0, 1.0);   // the way the coat lies (model space)
uniform float tip_light = 1.35;     // tips catch the light
uniform float crawl = 0.0;          // caterpillar: height of the humps that roll along the body
uniform float crawl_phase = 0.0;
uniform float crawl_k = 2.0;        // humps per unit of length (in radians)
uniform float curl = 0.0;           // caterpillar: 0 straight, 1 rolled into a ball around its belly
uniform float body_len = 6.0;
uniform float bend = 0.0;           // caterpillar: how far the body curves sideways, head to tail (radians; + bends the tail to the right)
varying vec3 lp;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void vertex() {
	lp = VERTEX;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	if (crawl > 0.0) {
		float w = sin(v.z * crawl_k + crawl_phase);
		v.y += crawl * max(w, 0.0) * (v.y + 0.6);   // the back arches up where a hump passes, the feet stay down
	}
	if (abs(bend) > 0.001) {
		// Curved along an arc that starts at the head (which keeps facing ahead) and swings the tail out.
		float kap = bend / body_len;
		float zh = -body_len * 0.5;
		float ph = kap * (v.z - zh);
		float c = cos(ph);
		float s = sin(ph);
		v = vec3((1.0 - c) / kap + v.x * c, v.y, zh + s / kap - v.x * s);
		n = vec3(n.x * c + n.z * s, n.y, -n.x * s + n.z * c);
	}
	if (curl > 0.001) {
		float th = curl * 5.4;                       // up to about 310 degrees: head tucked to tail
		float rho = body_len / th;
		float a = -v.z / rho;
		float ry = rho + v.y;
		v = vec3(v.x, ry * cos(a) - rho, -ry * sin(a));
		n = vec3(n.x, n.y * cos(a) + n.z * sin(a), -n.y * sin(a) + n.z * cos(a));
	}
	VERTEX = v + (n + comb * 0.35 * shell) * length * shell;
	NORMAL = n;
}

void fragment() {
	// A tilted grid with each hair nudged off its cell's middle, so no rows or diamonds show.
	vec3 q = mat3(vec3(0.80, 0.36, -0.48), vec3(-0.6, 0.48, -0.64), vec3(0.0, 0.8, 0.6)) * lp * density;
	vec3 cell = floor(q);
	float h = hash(cell);
	vec3 f = fract(q) - 0.5 - (vec3(hash(cell + 1.3), hash(cell + 2.7), hash(cell + 4.1)) - 0.5) * 0.3;
	float reach = 0.35 + 0.65 * h;                     // each hair its own length
	float r = mix(0.36, 0.36 * (1.0 - thin), shell);     // and thinner toward its tip
	if (shell > 0.001 && (shell > reach || length(f) > r)) {
		discard;
	}
	float shade = mix(0.35, tip_light, shell) * (0.85 + 0.3 * hash(cell + 7.0));
	ALBEDO = COLOR.rgb * shade;
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
}
"""

static var shader: Shader

# Adds `shells` fur layers over `mesh` (vertex colours give the coat's colours) under `parent`.
static func coat(parent: Node3D, mesh: Mesh, shells: int, hair_len: float, density: float, comb: Vector3) -> Array:
	if shader == null:
		shader = Shader.new()
		shader.code = SHADER
	var out := []
	for i in shells + 1:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("shell", float(i) / float(shells))
		mat.set_shader_parameter("length", hair_len)
		mat.set_shader_parameter("density", density)
		mat.set_shader_parameter("comb", comb)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if i == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		out.append(mi)
	return out

# A smooth ellipsoid-ish lump as a mesh (for building bodies out of a few lumps), coloured by `col`.
# `col` is a Color, or a Callable (position, normal) -> Color for patterned coats.
static func lump(center: Vector3, radii: Vector3, col, rings: int = 10, segs: int = 16) -> Array:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	for i in rings + 1:
		var v := float(i) / float(rings) * PI
		for j in segs + 1:
			var u := float(j) / float(segs) * TAU
			var n := Vector3(sin(v) * cos(u), cos(v), sin(v) * sin(u))
			var pos := center + n * radii
			var nn := (n / radii).normalized()
			verts.append(pos)
			norms.append(nn)
			cols.append(col.call(pos, nn) if col is Callable else col)
	var idx := PackedInt32Array()
	for i in rings:
		for j in segs:
			var a := i * (segs + 1) + j
			var b := a + segs + 1
			idx.append_array([a, b, a + 1, a + 1, b, b + 1])
	return [verts, norms, cols, idx]

# Joins lumps made by lump() into one mesh.
static func join(parts: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for p in parts:
		var base := verts.size()
		verts.append_array(p[0])
		norms.append_array(p[1])
		cols.append_array(p[2])
		for k in (p[3] as PackedInt32Array):
			idx.append(base + k)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
