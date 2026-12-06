class_name GlowShrooms
extends RefCounted

# The glowing mushrooms that grow on cave walls and ceilings, modelled on real bioluminescent fungi
# (Mycena and the ghost fungus): a cluster of small, thin-fleshed mushrooms of mixed ages, from closed
# young buttons to wide flat caps. The light is yellow-green and comes mostly from the gills underneath
# and the thin edge of each cap; the top of the cap is pale and only faintly lit, and the thin stems
# hardly glow at all. Like real mushrooms they grow so their caps face up and their gills face down,
# whatever they grow from: straight up from the floor, out and then up from a wall, and hanging down
# on short stems from a ceiling.
#
# cluster(node, up, rng) fills `node`, whose +y is the surface normal; `up` is the world's up direction
# in node space. A few cap shapes are made once and shared; stems are bent to fit each mushroom.

const GLOW := Color(0.62, 1.0, 0.38)      # the colour of the light
const GLOW_STRENGTH := 0.5
const LIGHT := Color(0.78, 0.95, 0.62)   # the light thrown on the rock around a cluster: paler than the glow itself
const SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 glow_col : source_color;
uniform float glow = 1.6;
void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2));   // vertex colours are given in sRGB
	ROUGHNESS = 0.6;
	SPECULAR = 0.25;
	EMISSION = glow_col * COLOR.a * COLOR.a * glow;   // vertex alpha says how strongly each part glows
	BACKLIGHT = vec3(0.12, 0.14, 0.08);      // thin flesh lets light through
}
"""

static var mat: ShaderMaterial
static var caps := []          # shared cap meshes, one per shape, radius 1

static func material() -> ShaderMaterial:
	if mat == null:
		var sh := Shader.new()
		sh.code = SHADER
		mat = ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("glow_col", GLOW)
		mat.set_shader_parameter("glow", GLOW_STRENGTH)
	return mat

static func cluster(node: Node3D, up: Vector3, rng: RandomNumberGenerator) -> void:
	if caps.is_empty():
		for shape in 4:
			caps.append(make_cap(shape))
	var n := Vector3.UP
	up = up.normalized()
	var ceiling := n.dot(up) < -0.3
	var count := rng.randi_range(6, 12)
	for i in count:
		var off := Vector3(rng.randf_range(-0.7, 0.7), 0.0, rng.randf_range(-0.7, 0.7)) * (0.5 + 0.5 * rng.randf())
		var age := rng.randf()                                     # 0 a closed button, 1 fully open
		var r := lerpf(0.05, 0.2, age) * rng.randf_range(0.8, 1.25)   # cap radius
		var h := lerpf(0.12, 0.55, age) * rng.randf_range(0.7, 1.2)   # stem length
		if ceiling:
			h *= 0.5
		# The stem leaves the surface along its normal, then bends to bring the cap upright.
		var bend: Vector3 = (up * h * 0.45) if not ceiling else (n * h * 0.25)
		var lean := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * h * 0.12
		var a := off
		var c := off + n * h * 0.6 + lean
		var e := c + bend
		stem(node, a, c, e, lerpf(0.012, 0.03, age) * (r / 0.12 * 0.5 + 0.5))
		var cap := MeshInstance3D.new()
		cap.mesh = caps[mini(int(age * 4.0), 3)]
		cap.material_override = material()
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var cb := basis_up(up).rotated(up, rng.randf() * TAU)
		cb = cb.rotated(cb.x, rng.randf_range(-0.25, 0.25))
		cap.basis = cb.scaled(Vector3(r, r, r))
		cap.position = e
		node.add_child(cap)

static func basis_up(u: Vector3) -> Basis:
	var x := u.cross(Vector3.FORWARD if absf(u.z) < 0.9 else Vector3.RIGHT).normalized()
	return Basis(x, u, x.cross(u).normalized())

# A thin, pale stem along a curve from a (on the surface) through c to e (under the cap).
static func stem(node: Node3D, a: Vector3, c: Vector3, e: Vector3, r: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 8
	var sides := 6
	var rings := []
	for i in steps + 1:
		var t := float(i) / steps
		var p := a.lerp(c, t).lerp(c.lerp(e, t), t)
		var d := (2.0 * (1.0 - t) * (c - a) + 2.0 * t * (e - c)).normalized()
		var x := d.cross(Vector3.FORWARD if absf(d.z) < 0.9 else Vector3.RIGHT).normalized()
		var y := d.cross(x)
		var rr := r * lerpf(1.35, 0.85, t)   # thicker at the foot
		var ring := []
		for k in sides:
			var ang := TAU * float(k) / sides
			ring.append(p + (x * cos(ang) + y * sin(ang)) * rr)
		rings.append(ring)
	for i in steps:
		var col := Color(0.66, 0.64, 0.52, 0.04 + 0.12 * float(i) / steps)
		for k in sides:
			var p0: Vector3 = rings[i][k]
			var p1: Vector3 = rings[i][(k + 1) % sides]
			var p2: Vector3 = rings[i + 1][k]
			var p3: Vector3 = rings[i + 1][(k + 1) % sides]
			for v: Vector3 in [p0, p2, p1, p1, p2, p3]:
				st.set_color(col)
				st.add_vertex(v)
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)

# A cap of radius 1, its underside centre at the origin. Shapes: 0 a closed button, 1 a bell, 2 convex,
# 3 open and nearly flat with an upturned edge. The top is pale and translucent, the gills underneath
# are radial ridges that carry most of the glow.
static func make_cap(shape: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 28
	var rings := 8
	var height: float = [1.1, 0.8, 0.5, 0.28][shape]
	var droop: float = [0.55, 0.35, 0.15, -0.04][shape]   # how far the edge curls down below the gills
	var top_col := Color(0.52, 0.47, 0.36)    # the cap top: a pale greyish brown
	var edge_col := Color(0.7, 0.72, 0.55)
	var gill_col := Color(0.82, 0.88, 0.66)
	var top_pts := []   # [ring][seg]
	for i in rings + 1:
		var t := float(i) / rings          # 0 at the top centre, 1 at the edge
		var row := []
		for k in segs + 1:
			var ang := TAU * float(k) / segs
			var rr := sin(t * PI * 0.5)
			var y := height * cos(t * PI * 0.5) - droop * pow(t, 3.0)
			var wob := 1.0 + 0.04 * sin(ang * 3.0 + float(shape))
			if i == rings:
				rr *= 1.0 + 0.03 * sin(ang * 11.0)   # a slightly ragged edge
			row.append(Vector3(cos(ang) * rr * wob, y, sin(ang) * rr * wob))
		top_pts.append(row)
	for i in rings:
		for k in segs:
			for c: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 0)]:
				var t := float(i + c.x) / rings      # colour by each corner's own ring, so shading stays smooth
				var col := top_col.lerp(edge_col, pow(t, 2.0))
				col.a = lerpf(0.0, 0.45, pow(t, 5.0))
				st.set_color(col)
				st.add_vertex(top_pts[i + c.x][(k + c.y) % segs])
	# Gills: from the edge in to the stem, ridged round the circle.
	var under := 4
	var gills := 22
	var edge: Array = top_pts[rings]
	for i in under:
		for k in segs:
			var quad := []
			for di: int in [0, 1]:
				var t := float(i + di) / under   # 0 at the edge, 1 at the stem
				for dk: int in [0, 1]:
					var ang := TAU * float(k + dk) / segs
					var ep: Vector3 = edge[k + dk]
					var inner := Vector3(cos(ang) * 0.12, 0.0, sin(ang) * 0.12)
					var p := ep.lerp(inner, t)
					p.y = lerpf(ep.y + 0.02, 0.0, t) + 0.07 * height * absf(sin(ang * gills * 0.5)) * sin(t * PI)
					quad.append(p)
			for idx: int in [0, 2, 1, 1, 2, 3]:
				var col := gill_col
				col.a = 0.9 - 0.4 * float(i + idx / 2) / under
				st.set_color(col)
				st.add_vertex(quad[idx])
	st.index()
	st.generate_normals()
	return st.commit()
