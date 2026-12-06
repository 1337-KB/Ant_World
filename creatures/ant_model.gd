class_name AntModel
extends Node3D

# An ant's body, built in code and modelled on carpenter ants (Camponotus). Three castes:
#   WORKER   (minor worker) the player's normal ant: a modest head, long slender legs and antennae
#   SOLDIER  (major worker) a huge, broad, squarish head with heavy toothed jaws, shorter and thicker
#            legs and antennae, a slightly bigger body
#   QUEEN    a big, tall mesosoma that once held flight muscles (with the scars where her wings broke
#            off), three small ocelli on top of the head, larger eyes, and a swollen gaster whose plates
#            are pushed apart so the pale skin between them shows
#
# Anatomy, front to back (the ant faces -Z, the ground is at y = GROUND):
#   head      heart-shaped from above, with compound eyes, a clypeus, curved mandibles and two elbowed
#             antennae (a long scape, then 11 bead-like funiculus segments)
#   mesosoma  the "chest". All six legs attach under it.
#   petiole   the thin upright scale that forms the waist
#   gaster    the rear. Four overlapping plates with pale amber edges and a few golden hairs.
# Each leg is coxa, trochanter, femur, tibia (with a spur) and a five-part tarsus ending in claws.
#
# Every part is a smooth mesh lofted from cross-sections (see loft()). The legs are placed every frame
# by inverse kinematics: each foot has a spot on the ground, and the femur and tibia bend to reach it,
# with the knee pushed up and out like a real ant's. The feet step in a tripod gait.
#
# Set `caste` before adding the model to the scene, or call set_caste() later to rebuild it.
# ant.gd uses body_mat and thorax_mat (it recolours them for classes and armour), set_caste() and
# animate(). placeable.gd uses a QUEEN model for the colony's queen.

enum { WORKER, SOLDIER, QUEEN }

const GROUND := -0.4          # where the feet rest, in model space (the ant's collision sphere touches here)
const BASE_COLOR := Color(0.3, 0.158, 0.075)    # dark brown, multiplied by each part's vertex colour
const STRIDE := 0.36          # how far a foot travels in one step
const DUTY := 0.56            # share of a step a foot spends on the ground
const STEP_HEIGHT := 0.1
const STEP_RATE := 30.0       # gait speed in radians per second at full walking speed
const REACH := 0.8            # rest pose: hip to ankle distance as a share of femur + tibia (lower = higher knees)
const QUEEN_LENGTH := 2.8     # a queen model's length from jaw tips to gaster tip, in model units

# Colour multipliers for parts of the body (vertex colours).
const C_HEAD := Color(0.82, 0.8, 0.8)
const C_MESO := Color(1.0, 1.0, 1.0)
const C_GASTER := Color(1.08, 1.0, 0.92)
const C_MARGIN := Color(2.1, 1.65, 1.15)    # the thin, see-through back edge of each gaster plate
const C_MEMBRANE := Color(2.6, 2.2, 1.65)   # a queen's stretched pale skin between gaster plates
const C_LEG := Color(1.3, 1.12, 1.0)
const C_JOINT := Color(1.75, 1.4, 1.15)
const C_TARSUS := Color(1.45, 1.22, 1.05)
const C_JAW := Color(1.15, 0.85, 0.7)
const C_JAW_EDGE := Color(0.45, 0.32, 0.28)
const C_ANTENNA := Color(1.35, 1.15, 1.0)
const C_SCAR := Color(0.6, 0.45, 0.4)

# The shape of each caste. Lengths are in model units, the rest are multipliers on the worker.
const CASTES := {
	WORKER: {
		"head_len": 0.49, "head_w": 1.25, "head_h": 1.25, "head_box": 2.5, "eye": 1.12, "ocelli": false,
		"jaw_len": 0.21, "jaw_w": 1.12, "teeth": 0, "scape": 0.45, "funiculus": 1.0, "antenna_thick": 1.12,
		"leg_len": 1.0, "leg_thick": 1.0, "meso_len": 1.0, "meso_h": 1.0, "meso_w": 1.0, "wing_scars": false,
		"gaster_len": 1.0, "gaster_w": 1.0, "membranes": false, "hairs": 70,
	},
	SOLDIER: {
		"head_len": 0.6, "head_w": 2.1, "head_h": 1.85, "head_box": 2.45, "eye": 1.05, "ocelli": false,
		"jaw_len": 0.36, "jaw_w": 1.7, "teeth": 5, "scape": 0.4, "funiculus": 0.85, "antenna_thick": 1.25,
		"leg_len": 0.92, "leg_thick": 1.3, "meso_len": 1.06, "meso_h": 1.08, "meso_w": 1.15, "wing_scars": false,
		"gaster_len": 1.08, "gaster_w": 1.12, "membranes": false, "hairs": 80,
	},
	QUEEN: {
		"head_len": 0.6, "head_w": 1.5, "head_h": 1.42, "head_box": 2.5, "eye": 1.45, "ocelli": true,
		"jaw_len": 0.22, "jaw_w": 1.15, "teeth": 4, "scape": 0.48, "funiculus": 1.0, "antenna_thick": 1.15,
		"leg_len": 1.08, "leg_thick": 1.25, "meso_len": 1.3, "meso_h": 1.5, "meso_w": 1.35, "wing_scars": true,
		"gaster_len": 1.65, "gaster_w": 1.5, "membranes": true, "hairs": 160,
	},
}

@export var caste := WORKER
var P: Dictionary                    # the shape of the current caste (from CASTES)

var body_mat: StandardMaterial3D     # gaster, legs, antennae, jaws
var head_mat: StandardMaterial3D     # the head capsule: like body_mat, but a little translucent
var thorax_mat: StandardMaterial3D   # the mesosoma, so armour can tint it alone
var sleeve_mat: StandardMaterial3D   # the femur and tibia of each leg, which armour covers like sleeves
var eye_mat: StandardMaterial3D
var hair_mat: StandardMaterial3D

var parts: Node3D                    # everything built for the current caste (cleared on rebuild)
var head_pivot: Node3D
var gaster_pivot: Node3D
var body_root: Node3D
var mandibles: Array = []            # Node3D pivots
var antennae: Array = []             # {side, root, scape, segs: Array[MeshInstance3D], lens: Array[float]}
var legs: Array = []                 # see build_leg()
var walk_phase := 0.0
var head_z0 := 0.0
var dig_pulse := 0.0               # set to 1 when the ant bites into the ground (digging.gd); runs down to 0
var time := 0.0

# Where the main sections sit along the body (set by layout()).
var meso_z0 := -0.47
var meso_z1 := 0.13
var neck_z := -0.5
var petiole_z0 := 0.1
var petiole_z1 := 0.235
var gaster_z0 := 0.215
var gaster_z1 := 0.87

func _ready() -> void:
	make_materials()
	build()

func build() -> void:
	P = CASTES[caste]
	mandibles.clear()
	antennae.clear()
	legs.clear()
	parts = Node3D.new()
	add_child(parts)
	BugParts.begin("ant%d" % caste)   # every ant of a caste shares its meshes
	body_root = Node3D.new()
	parts.add_child(body_root)
	layout()
	build_mesosoma()
	build_petiole()
	build_head()
	build_gaster()
	# Legs: 0 right-front, 1 left-front, 2 right-mid, 3 left-mid, 4 right-hind, 5 left-hind.
	for i in 6:
		build_leg(i)
	BugParts.end()
	animate(0.0, 0.0, 0.0, true, false)

# Rebuilds the body as another caste. Materials are kept, so anything holding them stays valid.
func set_caste(c: int) -> void:
	if c == caste and parts != null:
		return
	caste = c
	if body_mat == null:
		return   # not in the scene yet: _ready builds it as this caste
	if parts != null:
		parts.free()
	build()

# Kept for older callers: soldier or worker.
func set_soldier(on: bool) -> void:
	set_caste(SOLDIER if on else WORKER)

func layout() -> void:
	var ml: float = P["meso_len"]
	meso_z0 = -0.47 * ml
	meso_z1 = 0.13 * ml
	neck_z = meso_z0 - 0.03
	petiole_z0 = meso_z1 - 0.03
	petiole_z1 = petiole_z0 + 0.135
	gaster_z0 = petiole_z1 - 0.02
	gaster_z1 = gaster_z0 + 0.655 * float(P["gaster_len"])

# Multiplies the values of a [t, v, t, v...] key list.
static func scale_keys(k: Array, s: float) -> Array:
	var out := k.duplicate()
	for i in range(1, out.size(), 2):
		out[i] = float(out[i]) * s
	return out

# ---------- Materials ----------

func make_materials() -> void:
	# The cuticle, so it reads as shell and not as plastic:
	#   - microsculpture: fine, irregular pits and ridges (a normal map), wrapped round the body
	#   - mottling: the brown is not one flat colour, it is patchy and a little streaky (albedo texture)
	#   - a matte base under a thin, sharp waxy layer, with the shine broken up in patches (roughness)
	# The head and thorax are a little translucent: light comes through their thin shell as a warm amber
	# glow at the edges and on the side away from the light (subsurface scattering, see translucent()).
	var pits := FastNoiseLite.new()
	pits.noise_type = FastNoiseLite.TYPE_CELLULAR
	pits.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	pits.frequency = 0.06
	pits.fractal_type = FastNoiseLite.FRACTAL_FBM
	pits.fractal_octaves = 3
	pits.fractal_gain = 0.45
	pits.domain_warp_enabled = true      # bends the pits out of a regular honeycomb
	pits.domain_warp_amplitude = 12.0
	pits.domain_warp_frequency = 0.03
	var pit_tex := NoiseTexture2D.new()
	pit_tex.noise = pits
	pit_tex.seamless = true
	pit_tex.as_normal_map = true
	pit_tex.bump_strength = 5.0
	pit_tex.width = 512
	pit_tex.height = 512

	var mottle := FastNoiseLite.new()
	mottle.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	mottle.frequency = 0.0035
	mottle.fractal_octaves = 5
	mottle.fractal_lacunarity = 2.3
	var tone := Gradient.new()       # dark patches to the base colour, never brighter than it
	tone.set_color(0, Color(0.56, 0.53, 0.5))
	tone.set_color(1, Color(1.0, 1.0, 1.0))
	tone.add_point(0.5, Color(0.84, 0.82, 0.8))
	var mottle_tex := NoiseTexture2D.new()
	mottle_tex.noise = mottle
	mottle_tex.seamless = true
	mottle_tex.color_ramp = tone
	mottle_tex.width = 512
	mottle_tex.height = 512

	var sheen := FastNoiseLite.new()
	sheen.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	sheen.frequency = 0.03
	sheen.fractal_octaves = 4
	var rough_ramp := Gradient.new()
	rough_ramp.set_color(0, Color(0.55, 0.55, 0.55))
	rough_ramp.set_color(1, Color(1.0, 1.0, 1.0))
	var rough_tex := NoiseTexture2D.new()
	rough_tex.noise = sheen
	rough_tex.seamless = true
	rough_tex.color_ramp = rough_ramp
	rough_tex.width = 256
	rough_tex.height = 256

	body_mat = StandardMaterial3D.new()
	body_mat.albedo_color = BASE_COLOR
	body_mat.albedo_texture = mottle_tex
	body_mat.vertex_color_use_as_albedo = true
	body_mat.roughness = 0.82
	body_mat.roughness_texture = rough_tex
	body_mat.metallic_specular = 0.35
	body_mat.metallic = 0.0
	# A thin waxy layer on top of the shell: the small, sharp highlight real ants have.
	body_mat.clearcoat_enabled = true
	body_mat.clearcoat = 0.45
	body_mat.clearcoat_roughness = 0.18
	body_mat.normal_enabled = true
	body_mat.normal_texture = pit_tex
	body_mat.normal_scale = 0.55
	body_mat.uv1_triplanar = true
	body_mat.uv1_triplanar_sharpness = 2.0
	body_mat.uv1_scale = Vector3(9, 9, 9)
	# Light shining through thin parts (legs, antennae, plate edges) turns them warm amber.
	body_mat.backlight_enabled = true
	body_mat.backlight = Color(0.16, 0.06, 0.02)
	# A soft edge light so the dark body does not vanish against dark ground.
	body_mat.rim_enabled = true
	body_mat.rim = 0.18
	body_mat.rim_tint = 0.5
	head_mat = body_mat.duplicate() as StandardMaterial3D
	translucent(head_mat, true)
	thorax_mat = body_mat.duplicate() as StandardMaterial3D
	translucent(thorax_mat, true)
	sleeve_mat = body_mat.duplicate() as StandardMaterial3D

	var facets := FastNoiseLite.new()
	facets.noise_type = FastNoiseLite.TYPE_CELLULAR
	facets.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	facets.frequency = 0.09
	var facet_tex := NoiseTexture2D.new()
	facet_tex.noise = facets
	facet_tex.seamless = true
	facet_tex.as_normal_map = true
	facet_tex.bump_strength = 6.0
	eye_mat = StandardMaterial3D.new()
	eye_mat.albedo_color = Color(0.05, 0.04, 0.035)
	eye_mat.roughness = 0.2
	eye_mat.clearcoat_enabled = true
	eye_mat.clearcoat = 1.0
	eye_mat.clearcoat_roughness = 0.08
	eye_mat.normal_enabled = true
	eye_mat.normal_texture = facet_tex
	eye_mat.normal_scale = 0.5
	eye_mat.uv1_triplanar = true
	eye_mat.uv1_scale = Vector3(14, 14, 14)
	eye_mat.rim_enabled = true
	eye_mat.rim = 0.2

	hair_mat = StandardMaterial3D.new()
	hair_mat.albedo_color = Color(0.62, 0.48, 0.28)
	hair_mat.roughness = 0.5
	hair_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	hair_mat.backlight_enabled = true
	hair_mat.backlight = Color(0.5, 0.38, 0.2)

# A little see-through, like thin amber shell: light scatters inside it and shows through where it is
# thin, warm and reddish. Armour (ant.gd) turns it off on the thorax and back on when taken off.
static func translucent(mat: StandardMaterial3D, on: bool) -> void:
	mat.subsurf_scatter_enabled = on
	mat.subsurf_scatter_strength = 0.8
	mat.subsurf_scatter_skin_mode = false
	mat.subsurf_scatter_transmittance_enabled = on
	mat.subsurf_scatter_transmittance_color = Color(1.0, 0.45, 0.12)
	mat.subsurf_scatter_transmittance_depth = 0.9
	mat.subsurf_scatter_transmittance_boost = 0.6
	mat.backlight = Color(0.34, 0.13, 0.04) if on else Color(0.16, 0.06, 0.02)

# ---------- Mesh building ----------

# Smooth interpolation through keys given as a flat array [t0, v0, t1, v1, ...] (Catmull-Rom).
static func curve(k: Array, t: float) -> float:
	var n := k.size() / 2
	if t <= float(k[0]):
		return float(k[1])
	if t >= float(k[(n - 1) * 2]):
		return float(k[(n - 1) * 2 + 1])
	var i := 0
	while i < n - 2 and t > float(k[(i + 1) * 2]):
		i += 1
	var t0 := float(k[i * 2])
	var t1 := float(k[(i + 1) * 2])
	var p1 := float(k[i * 2 + 1])
	var p2 := float(k[(i + 1) * 2 + 1])
	var p0 := float(k[maxi(i - 1, 0) * 2 + 1])
	var p3 := float(k[mini(i + 2, n - 1) * 2 + 1])
	var u := (t - t0) / (t1 - t0)
	return 0.5 * (2.0 * p1 + (p2 - p0) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u * u + (3.0 * p1 - p0 - 3.0 * p2 + p3) * u * u * u)

# Builds a closed, smooth tube through a list of cross-sections.
# Each ring: {"c": centre Vector3, "rx": half width, "ry": half height, "col": Color}. Rings lie
# across the Z axis. power > 2 makes the cross-section boxier (a superellipse), < 2 more pinched.
static func loft(rings: Array, around: int, power: float = 2.0) -> ArrayMesh:
	# Inside a BugParts.begin()/end() block the mesh is built once and shared (see bug_parts.gd).
	var key := BugParts._key()
	if key != "" and BugParts._cache.has(key):
		return BugParts._cache[key]
	var mesh := _loft(rings, around, power)
	if key != "":
		BugParts._cache[key] = mesh
	return mesh

static func _loft(rings: Array, around: int, power: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var e := 2.0 / power
	for r: Dictionary in rings:
		var c: Vector3 = r["c"]
		var rx := maxf(float(r["rx"]), 0.0004)
		var ry := maxf(float(r["ry"]), 0.0004)
		var col: Color = r["col"]
		for j in around:
			var a := TAU * float(j) / float(around)
			var ca := cos(a)
			var sa := sin(a)
			var x := signf(ca) * pow(absf(ca), e)
			var y := signf(sa) * pow(absf(sa), e)
			st.set_color(col)
			st.add_vertex(c + Vector3(x * rx, y * ry, 0.0))
	# Pole points close the two ends.
	var first: Dictionary = rings[0]
	var last: Dictionary = rings[rings.size() - 1]
	var dz_front := (first["c"] as Vector3).z - (rings[1]["c"] as Vector3).z
	var dz_back := (last["c"] as Vector3).z - (rings[rings.size() - 2]["c"] as Vector3).z
	st.set_color(first["col"])
	st.add_vertex((first["c"] as Vector3) + Vector3(0, 0, dz_front * 0.35))
	st.set_color(last["col"])
	st.add_vertex((last["c"] as Vector3) + Vector3(0, 0, dz_back * 0.35))
	var n := rings.size()
	var pole_a := n * around
	var pole_b := pole_a + 1
	# Triangles must wind the same way seen from outside, whichever way along Z the rings run.
	var flip := (last["c"] as Vector3).z > (first["c"] as Vector3).z
	var tris := PackedInt32Array()
	for i in n - 1:
		for j in around:
			var a := i * around + j
			var b := i * around + (j + 1) % around
			var c := (i + 1) * around + j
			var d := (i + 1) * around + (j + 1) % around
			tris.append_array([a, b, c, b, d, c])
	for j in around:
		var base := (n - 1) * around
		tris.append_array([pole_a, (j + 1) % around, j, pole_b, base + j, base + (j + 1) % around])
	for t in range(0, tris.size(), 3):
		if flip:
			st.add_index(tris[t]); st.add_index(tris[t + 2]); st.add_index(tris[t + 1])
		else:
			st.add_index(tris[t]); st.add_index(tris[t + 1]); st.add_index(tris[t + 2])
	st.generate_normals()
	return st.commit()

func add_mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi

# A straight limb segment of length `length` pointing down -Z from its origin.
# radius_keys: [t, r, ...] along the length. beads > 0 adds that many joint swellings (tarsus, antenna).
static func limb(length: float, radius_keys: Array, col: Color, joint_col: Color, beads: int = 0, rings: int = 14, around: int = 10, flat: float = 1.0, pinch: float = 0.35) -> ArrayMesh:
	var rs: Array = []
	for i in rings + 1:
		var t := float(i) / float(rings)
		var r := curve(radius_keys, t)
		var c := col
		if beads > 0:
			var f := fposmod(t * float(beads), 1.0)
			r *= 0.9 + 0.14 * sin(PI * pow(f, 0.7))   # each bead swells, then narrows into the next joint
			if f > 0.85 or f < 0.05:
				c = joint_col
		# The two ends round off.
		var cap := sqrt(clampf(minf(t, 1.0 - t) * 14.0, 0.0, 1.0))
		r *= lerpf(pinch, 1.0, cap)
		if t > 0.9:
			c = c.lerp(joint_col, (t - 0.9) * 10.0)
		rs.append({"c": Vector3(0, 0, -length * t), "rx": r, "ry": r * flat, "col": c})
	return loft(rs, around)

# ---------- Body parts ----------

func build_mesosoma() -> void:
	var top: Array
	var bottom: Array
	var width: Array
	var sutures: Array
	if caste == QUEEN:
		# Tall and domed: a pronotal collar, the big scutum, a scutellum bump behind it, then the propodeum.
		top = [0.0, -0.01, 0.07, 0.06, 0.16, 0.11, 0.24, 0.135, 0.42, 0.16, 0.58, 0.15, 0.66, 0.138, 0.72, 0.135, 0.8, 0.11, 0.9, 0.06, 1.0, 0.0]
		bottom = [0.0, -0.035, 0.12, -0.07, 0.35, -0.095, 0.6, -0.095, 0.82, -0.07, 1.0, -0.025]
		width = [0.0, 0.03, 0.1, 0.075, 0.25, 0.1, 0.45, 0.104, 0.65, 0.095, 0.82, 0.08, 0.94, 0.055, 1.0, 0.02]
		sutures = [0.17, 0.62, 0.77]
	else:
		# One continuous convex curve in profile (typical of Camponotus), widest at the pronotum.
		top = [0.0, -0.01, 0.07, 0.07, 0.22, 0.145, 0.42, 0.165, 0.62, 0.14, 0.78, 0.1, 0.9, 0.06, 1.0, 0.0]
		bottom = [0.0, -0.04, 0.1, -0.08, 0.3, -0.115, 0.55, -0.12, 0.8, -0.095, 1.0, -0.03]
		width = [0.0, 0.03, 0.08, 0.085, 0.22, 0.13, 0.4, 0.112, 0.58, 0.088, 0.8, 0.082, 0.94, 0.06, 1.0, 0.02]
		sutures = [0.33, 0.72]
	var mh: float = P["meso_h"]
	var mw: float = P["meso_w"]
	var rs: Array = []
	var steps := 50
	for i in steps + 1:
		var t := float(i) / float(steps)
		var d := curve(top, t) * mh
		var v := curve(bottom, t) * mh
		var col := C_MESO
		# The sutures between the plates show as faint grooves.
		var groove := 0.0
		for s in sutures:
			groove = maxf(groove, exp(-pow((t - float(s)) / 0.02, 2.0)))
		d -= groove * 0.01
		col = col.lerp(Color(0.6, 0.55, 0.55), groove * 0.6)
		var end_round := sqrt(clampf(minf(t, 1.0 - t) * 12.0, 0.0, 1.0))
		rs.append({"c": Vector3(0, (d + v) * 0.5, lerpf(meso_z0, meso_z1, t)), "rx": curve(width, t) * mw * end_round, "ry": (d - v) * 0.5 * end_round, "col": col})
	add_mesh(body_root, loft(rs, 30, 2.3), thorax_mat)

	if P["wing_scars"]:
		# A dealate queen tears her wings off after mating. Four small stubs remain on the mesosoma.
		for side in [-1.0, 1.0]:
			for t: float in [0.45, 0.66]:
				var w := curve(width, t) * mw
				var d := curve(top, t) * mh
				var v := curve(bottom, t) * mh
				var c := (d + v) * 0.5
				var ry := (d - v) * 0.5
				var pos := Vector3(side * w * 0.82, c + ry * 0.55, lerpf(meso_z0, meso_z1, t))
				var stub: Array = []
				for k in 7:
					var u := float(k) / 6.0
					var r := sqrt(sin(PI * u))
					stub.append({"c": Vector3(0, 0, -0.05 * u), "rx": 0.03 * r, "ry": 0.016 * r, "col": C_SCAR})
				var m := add_mesh(body_root, loft(stub, 10), thorax_mat, pos)
				m.rotation = Vector3(0.2, side * 1.9, side * 0.5)

func build_petiole() -> void:
	# The waist: a thin upright scale on a short stalk. Taller and thinner front-to-back in queens.
	var hs := 1.25 if caste == QUEEN else (1.1 if caste == SOLDIER else 1.0)
	var top := [0.0, 0.0, 0.3, 0.07, 0.5, 0.135 * hs, 0.7, 0.07, 1.0, 0.01]
	var bottom := [0.0, -0.04, 0.5, -0.055, 1.0, -0.035]
	var width := [0.0, 0.025, 0.5, 0.06 * hs, 1.0, 0.03]
	var rs: Array = []
	for i in 17:
		var t := float(i) / 16.0
		var d := curve(top, t)
		var v := curve(bottom, t)
		rs.append({"c": Vector3(0, (d + v) * 0.5, lerpf(petiole_z0, petiole_z1, t)), "rx": curve(width, t), "ry": (d - v) * 0.5, "col": C_MESO})
	add_mesh(body_root, loft(rs, 18), body_mat)
	# The neck between head and mesosoma.
	var neck := limb(0.09, [0.0, 0.045, 1.0, 0.05], C_JOINT * 0.7, C_JOINT * 0.7, 0, 6, 10)
	add_mesh(body_root, neck, body_mat, Vector3(0, -0.02, meso_z0 + 0.03))

# Head shape along t (0 at the neck, 1 at the front edge of the clypeus).
func head_z(t: float) -> float:
	return neck_z - 0.01 - float(P["head_len"]) * t

func head_y(t: float) -> float:
	return 0.025 - 0.06 * t

const HEAD_WIDTH := [0.0, 0.018, 0.05, 0.107, 0.16, 0.147, 0.4, 0.154, 0.65, 0.141, 0.85, 0.112, 0.96, 0.071, 1.0, 0.018]
const HEAD_HEIGHT := [0.0, 0.018, 0.05, 0.071, 0.18, 0.105, 0.45, 0.112, 0.75, 0.089, 0.92, 0.062, 1.0, 0.018]

func head_w(t: float) -> float:
	var w := curve(HEAD_WIDTH, t) * float(P["head_w"])
	if caste == SOLDIER:
		# A major's head is broad all the way back: squarish, not tapering behind the eyes.
		w = maxf(w, curve(HEAD_WIDTH, 0.4) * float(P["head_w"]) * sqrt(smoothstep(0.0, 0.22, t)) * (1.0 - smoothstep(0.55, 1.0, t) * 0.3))
	return w

func head_h(t: float) -> float:
	return curve(HEAD_HEIGHT, t) * float(P["head_h"])

func build_head() -> void:
	var pivot_pos := Vector3(0, 0.0, neck_z)
	head_pivot = Node3D.new()
	head_pivot.position = pivot_pos
	head_z0 = pivot_pos.z
	parts.add_child(head_pivot)
	var rs: Array = []
	var steps := 44
	for i in steps + 1:
		var t := float(i) / float(steps)
		var col := C_HEAD
		if t > 0.85:
			col = col.lerp(C_HEAD * 1.25, (t - 0.85) / 0.15)   # the clypeus at the front is a little lighter
		rs.append({"c": Vector3(0, head_y(t), head_z(t)) - pivot_pos, "rx": head_w(t), "ry": head_h(t), "col": col})
	add_mesh(head_pivot, loft(rs, 32, float(P["head_box"])), head_mat)

	# The clypeus: a raised plate above the jaws.
	var clyp: Array = []
	for i in 9:
		var t := float(i) / 8.0
		var r := sin(PI * t)
		var ht := lerpf(0.7, 0.985, t)
		clyp.append({"c": Vector3(0, head_y(ht) + head_h(ht) * 0.35, head_z(ht)) - pivot_pos, "rx": head_w(0.8) * 0.55 * sqrt(r), "ry": 0.03 * float(P["head_h"]) * sqrt(r), "col": C_HEAD * 1.15})
	add_mesh(head_pivot, loft(clyp, 16), head_mat)

	# Compound eyes: glossy, finely faceted, set on the sides of the head.
	var et := 0.42 if caste != SOLDIER else 0.48
	var es: float = P["eye"]
	for side in [-1.0, 1.0]:
		var eye: Array = []
		for i in 11:
			var t := float(i) / 10.0
			var r := sqrt(sin(PI * t))
			eye.append({"c": Vector3(0, 0, lerpf(0.06, -0.06, t) * es), "rx": 0.034 * r * es, "ry": 0.046 * r * es, "col": Color.WHITE})
		var inset := 0.93 if caste == SOLDIER else 0.9
		var e := add_mesh(head_pivot, loft(eye, 16), eye_mat, Vector3(side * head_w(et) * inset, head_y(et) + head_h(et) * 0.3, head_z(et)) - pivot_pos)
		e.rotation = Vector3(0.0, side * 0.12, side * -0.25)

	# Ocelli (queens): three tiny glassy domes in a triangle on top of the head.
	if P["ocelli"]:
		for o: Vector3 in [Vector3(0, 0, 0.3), Vector3(-0.04, 0, 0.22), Vector3(0.04, 0, 0.22)]:
			var ot: float = o.z
			var dome: Array = []
			for i in 7:
				var u := float(i) / 6.0
				var r := sqrt(sin(PI * u))
				dome.append({"c": Vector3(0, 0, lerpf(0.012, -0.012, u)), "rx": 0.014 * r, "ry": 0.012 * r, "col": Color.WHITE})
			add_mesh(head_pivot, loft(dome, 10), eye_mat, Vector3(o.x * float(P["head_w"]), head_y(ot) + head_h(ot) * 0.97, head_z(ot)) - pivot_pos)

	# Mandibles: curved triangular blades with a dark inner edge, closed in front of the head.
	var jl: float = P["jaw_len"]
	var jw: float = P["jaw_w"]
	for side in [-1.0, 1.0]:
		var jp := Node3D.new()
		var jt := 0.86
		jp.position = Vector3(side * head_w(jt) * 0.62, head_y(jt) - head_h(jt) * 0.45, head_z(jt)) - pivot_pos
		jp.rotation = Vector3(-0.12, side * 0.28, 0.0)
		head_pivot.add_child(jp)
		var jr: Array = []
		var curl := 0.075 * jw
		for i in 15:
			var t := float(i) / 14.0
			var w := lerpf(0.06, 0.01, pow(t, 0.8)) * jw
			var col := C_JAW.lerp(C_JAW_EDGE, smoothstep(0.55, 1.0, t))
			jr.append({"c": Vector3(-side * curl * pow(t, 1.7), 0.0, -jl * t), "rx": w, "ry": lerpf(0.024, 0.01, t) * jw, "col": col})
		add_mesh(jp, loft(jr, 12, 2.6), body_mat)
		# Teeth along the inner (chewing) edge.
		var teeth: int = P["teeth"]
		for k in teeth:
			var t := lerpf(0.45, 0.95, float(k) / float(maxi(teeth - 1, 1)))
			var w := lerpf(0.06, 0.01, pow(t, 0.8)) * jw
			var base := Vector3(-side * curl * pow(t, 1.7) - side * w * 0.8, 0.0, -jl * t)
			var tooth := add_mesh(jp, limb(0.025 * jw, [0.0, 0.009 * jw, 1.0, 0.001], C_JAW_EDGE, C_JAW_EDGE, 0, 4, 6), body_mat)
			place(tooth, base, base + Vector3(-side * 0.9, 0.0, -0.45).normalized() * 0.025 * jw)
		mandibles.append(jp)

	# Antennae: a long scape from a socket by the frontal ridges, an elbow, then 11 funiculus segments.
	var at := 0.7
	var thick: float = P["antenna_thick"]
	for side in [-1.0, 1.0]:
		var root := Node3D.new()
		root.position = Vector3(side * head_w(at) * 0.4, head_y(at) + head_h(at) * 0.55, head_z(at)) - pivot_pos
		head_pivot.add_child(root)
		var scape_len: float = P["scape"]
		var scape := add_mesh(root, limb(scape_len, scale_keys([0.0, 0.013, 0.5, 0.011, 0.9, 0.015, 1.0, 0.016], thick), C_ANTENNA, C_JOINT, 0, 14, 10, 1.0, 0.6), body_mat)
		var segs: Array = []
		var lens: Array = []
		var fs: float = P["funiculus"]
		for k in 11:
			var l := 0.06 if k == 0 else 0.05 - 0.0012 * float(k)
			if k == 10:
				l = 0.06   # the last segment is longer and pointed
			l *= fs
			var tip := [0.0, 0.0105, 1.0, 0.0105] if k < 10 else [0.0, 0.0105, 0.6, 0.01, 1.0, 0.004]
			segs.append(add_mesh(root, limb(l * 1.06, scale_keys(tip, thick), C_ANTENNA, C_JOINT, 1, 8, 8, 1.0, 0.8), body_mat))
			lens.append(l)
		antennae.append({"side": side, "root": root, "scape": scape, "scape_len": scape_len, "segs": segs, "lens": lens})

func build_gaster() -> void:
	var pivot_pos := Vector3(0, -0.005, gaster_z0 + 0.005)
	gaster_pivot = Node3D.new()
	gaster_pivot.position = pivot_pos
	parts.add_child(gaster_pivot)
	var gw: float = P["gaster_w"]
	var width := scale_keys([0.0, 0.03 / gw, 0.05, 0.1, 0.18, 0.19, 0.4, 0.228, 0.62, 0.218, 0.8, 0.175, 0.93, 0.105, 1.0, 0.0], gw)
	var plates := [0.0, 0.3, 0.5, 0.67, 0.82, 1.01]   # four visible plates, then the tip
	var membranes: bool = P["membranes"]
	var z0 := gaster_z0
	var z1 := gaster_z1
	var lift := 0.02 * gw
	var rs: Array = []
	var steps := 130
	for i in steps + 1:
		var t := float(i) / float(steps)
		# Which plate this ring is on, and how far along it.
		var p := 0
		while p < plates.size() - 2 and t >= float(plates[p + 1]):
			p += 1
		var f := (t - float(plates[p])) / (float(plates[p + 1]) - float(plates[p]))
		# Each plate flares slightly toward its back edge and overlaps the next one.
		var flare := 1.0 + 0.04 * smoothstep(0.0, 1.0, f) if p > 0 else 1.0
		var col := C_GASTER
		if membranes and p > 0 and f < 0.16:
			# A swollen queen: the plates are pushed apart and the pale skin between them shows.
			col = C_MEMBRANE
			flare *= 0.965
		elif p > 0 and f > 0.86:
			col = C_GASTER.lerp(C_MARGIN, smoothstep(0.86, 0.97, f))
		elif p > 1 and f < 0.08:
			col = C_GASTER * 0.55   # in the shadow of the plate in front
		var w := curve(width, t) * flare
		var y := lift + 0.03 * gw * sin(PI * t) - 0.07 * t * t
		rs.append({"c": Vector3(0, y, lerpf(z0, z1, t)) - pivot_pos, "rx": w, "ry": w * 0.86, "col": col})
	add_mesh(gaster_pivot, loft(rs, 36), body_mat)

	# Sparse golden hairs (setae) standing up off the gaster, leaning back.
	var rng := RandomNumberGenerator.new()
	rng.seed = 1773 + caste
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = hair_mesh()
	var count: int = P["hairs"]
	mm.instance_count = count
	for h in count:
		var t := rng.randf_range(0.12, 0.96)
		var ang := rng.randf_range(-0.2, PI + 0.2)   # the upper half and sides
		var rx := curve(width, t)
		var ry := rx * 0.86
		var y := lift + 0.03 * gw * sin(PI * t) - 0.07 * t * t
		var pos := Vector3(cos(ang) * rx, y + sin(ang) * ry, lerpf(z0, z1, t)) - pivot_pos
		var nrm := Vector3(cos(ang) / rx, sin(ang) / ry, 0.0).normalized()
		var dir := (nrm + Vector3(0, 0, 0.9)).normalized()
		var length := rng.randf_range(0.012, 0.028)
		var xb := dir.cross(Vector3.FORWARD).normalized()
		if xb.length() < 0.1:
			xb = Vector3.RIGHT
		var zb := xb.cross(dir).normalized()
		mm.set_instance_transform(h, Transform3D(Basis(xb, dir * length, zb), pos))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = hair_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gaster_pivot.add_child(mmi)

# A single hair: a thin three-sided spike of length 1 along +Y.
static func hair_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := 0.0016
	var base: Array = []
	for k in 3:
		var a := TAU * float(k) / 3.0
		base.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
	var tip := Vector3(0, 1, 0)
	for k in 3:
		st.add_vertex(base[k])
		st.add_vertex(tip)
		st.add_vertex(base[(k + 1) % 3])
	st.generate_normals()
	return st.commit()

# ---------- Legs ----------

func build_leg(i: int) -> void:
	var side := 1.0 if i % 2 == 0 else -1.0
	var row := floori(i / 2.0)   # 0 front, 1 middle, 2 hind
	var ml: float = P["meso_len"]
	var mh: float = P["meso_h"]
	var mw: float = P["meso_w"]
	var ll: float = P["leg_len"]
	var lk: float = P["leg_thick"]
	# Where the coxa joins the underside of the mesosoma, and which way it points.
	var base: Vector3 = [Vector3(0.06, -0.095, -0.36), Vector3(0.07, -0.105, -0.12), Vector3(0.07, -0.1, 0.03)][row]
	base = Vector3(base.x * side * mw, base.y * mh, base.z * ml)
	var coxa_dir: Vector3 = [Vector3(0.45, -0.8, -0.4), Vector3(0.6, -0.8, 0.0), Vector3(0.6, -0.78, 0.25)][row]
	coxa_dir = Vector3(coxa_dir.x * side, coxa_dir.y, coxa_dir.z).normalized()
	var coxa_len: float = [0.11, 0.08, 0.1][row] * lk
	var lf: float = [0.36, 0.37, 0.46][row] * ll      # femur
	var lt: float = [0.32, 0.35, 0.45][row] * ll      # tibia
	var ltar: float = [0.26, 0.29, 0.36][row] * ll   # tarsus
	# Which way the leg reaches across the ground: front legs forward, middle legs out, hind legs back.
	var reach_angle: float = [0.72, -0.1, -0.68][row]
	var out := Vector3(cos(reach_angle) * side, 0.0, -sin(reach_angle)).normalized()

	var coxa := add_mesh(parts, limb(coxa_len, scale_keys([0.0, 0.042, 0.5, 0.04, 1.0, 0.03], lk), C_LEG, C_JOINT, 0, 10, 12, 1.0, 0.55), body_mat)
	place(coxa, base, base + coxa_dir * coxa_len)
	var troch_start: Vector3 = base + coxa_dir * coxa_len
	var hip: Vector3 = troch_start + coxa_dir * 0.035 * lk
	var troch := add_mesh(parts, limb(0.035 * lk, scale_keys([0.0, 0.026, 1.0, 0.024], lk), C_JOINT, C_JOINT, 0, 4, 8), body_mat)
	place(troch, troch_start, hip)

	var femur := add_mesh(parts, limb(lf, scale_keys([0.0, 0.03, 0.25, 0.04, 0.6, 0.037, 1.0, 0.027], lk), C_LEG, C_JOINT, 0, 14, 10, 0.85, 0.6), sleeve_mat)
	var tibia := add_mesh(parts, limb(lt, scale_keys([0.0, 0.025, 0.5, 0.023, 1.0, 0.025], lk), C_LEG, C_JOINT, 0, 12, 10, 1.0, 0.6), sleeve_mat)
	var tarsus := add_mesh(parts, limb(ltar, scale_keys([0.0, 0.017, 0.4, 0.015, 1.0, 0.011], lk), C_TARSUS, C_JOINT, 5, 25, 8, 1.0, 0.7), body_mat)
	# A small spur at the end of the tibia, and the two claws at the end of the tarsus.
	var spur := add_mesh(tibia, limb(0.05, [0.0, 0.007, 1.0, 0.001], C_JOINT, C_JOINT, 0, 4, 6), body_mat, Vector3(0, -0.012, -lt + 0.01))
	spur.rotation = Vector3(-0.5, 0, 0)
	for s2 in [-1.0, 1.0]:
		var claw := add_mesh(tarsus, limb(0.035, [0.0, 0.006, 1.0, 0.001], C_JAW_EDGE, C_JAW_EDGE, 0, 4, 6), body_mat, Vector3(0, 0, -ltar + 0.005))
		claw.rotation = Vector3(0.5, s2 * 0.45, 0)

	# The resting foot spot: as far out along `out` as gives a nicely bent leg.
	var lo := 0.05
	var hi := 1.8
	for it in 24:
		var mid := (lo + hi) * 0.5
		var foot := Vector3(hip.x, GROUND, hip.z) + out * mid
		var ankle := foot - tarsus_dir(hip, foot) * ltar
		if hip.distance_to(ankle) > REACH * (lf + lt):
			hi = mid
		else:
			lo = mid
	var rest := Vector3(hip.x, GROUND, hip.z) + out * lo
	# Tripod gait: right-front, left-middle and right-hind step together, the other three in between.
	var phase := 0.0 if (i == 0 or i == 3 or i == 4) else 0.5
	legs.append({"side": side, "hip": hip, "rest": rest, "lf": lf, "lt": lt, "ltar": ltar, "phase": phase,
		"femur": femur, "tibia": tibia, "tarsus": tarsus, "coxa": coxa, "troch": troch, "foot": rest})

# The tarsus runs from the ankle down and outward to the foot, the way an ant's feet splay.
static func tarsus_dir(hip: Vector3, foot: Vector3) -> Vector3:
	var flat := Vector3(foot.x - hip.x, 0.0, foot.z - hip.z).normalized()
	return (flat * 0.92 + Vector3(0, -0.4, 0)).normalized()

# Points a segment (built along -Z from its origin) from a to b.
static func place(node: Node3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	if d.length() < 0.0001:
		return
	var up := Vector3.UP if absf(d.normalized().dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	node.transform = Transform3D(Basis.looking_at(d, up), a)

# Bends one leg so its foot lands on `foot`: two-bone inverse kinematics for femur and tibia.
func solve_leg(leg: Dictionary, foot: Vector3) -> void:
	var hip: Vector3 = leg["hip"]
	var lf: float = leg["lf"]
	var lt: float = leg["lt"]
	var ltar: float = leg["ltar"]
	var tdir := tarsus_dir(hip, foot)
	var ankle := foot - tdir * ltar
	var to_ankle := ankle - hip
	var d := to_ankle.length()
	var dir := to_ankle / maxf(d, 0.0001)
	d = clampf(d, absf(lf - lt) + 0.02, (lf + lt) * 0.995)
	ankle = hip + dir * d
	# Law of cosines: how far along hip-to-ankle the knee sits, and how far off that line.
	var a := (lf * lf - lt * lt + d * d) / (2.0 * d)
	var h := sqrt(maxf(lf * lf - a * a, 0.0))
	var outward := Vector3(foot.x - hip.x, 0.0, foot.z - hip.z).normalized()
	var pole := Vector3.UP * 0.85 + outward * 1.0   # knees point up and out
	var perp := (pole - dir * pole.dot(dir)).normalized()
	var knee := hip + dir * a + perp * h
	place(leg["femur"], hip, knee)
	place(leg["tibia"], knee, ankle)
	place(leg["tarsus"], ankle, ankle + tdir * ltar)

# ---------- Animation ----------

# speed: signed share of walking speed (negative walks backward, above 1 is a sprint).
# turn: turning speed in radians per second (positive turns left). grounded: feet on a surface.
func animate(delta: float, speed: float, turn: float, grounded: bool, swimming: bool) -> void:
	time += delta
	var drive := maxf(absf(speed), minf(absf(turn) * 0.35, 0.6))
	var dir := signf(speed) if absf(speed) > 0.05 else 1.0
	if swimming:
		drive = 0.8
	walk_phase += delta * STEP_RATE * drive * dir
	var stride := STRIDE * clampf(drive, 0.0, 1.0)
	# Digging: one bite runs over about a quarter of a second (dig_pulse counts down from 1).
	var dig_k := 1.0
	if dig_pulse > 0.0:
		dig_pulse = maxf(0.0, dig_pulse - delta * 4.0)
		dig_k = 1.0 - dig_pulse
	var lunge := sin(dig_k * PI) if dig_k < 1.0 else 0.0

	for leg: Dictionary in legs:
		var rest: Vector3 = leg["rest"]
		var c := fposmod(walk_phase / TAU + float(leg["phase"]), 1.0)
		var foot := rest
		if not grounded and not swimming:
			# In the air: legs draw in a little and hang.
			foot = leg["hip"].lerp(rest, 0.75) + Vector3(0, 0.12, 0)
		elif drive > 0.01:
			var dz := 0.0
			var lift := 0.0
			if c < DUTY:
				dz = lerpf(-0.5, 0.5, c / DUTY)            # on the ground, sliding back under the body
			else:
				var s := (c - DUTY) / (1.0 - DUTY)
				dz = lerpf(0.5, -0.5, smoothstep(0.0, 1.0, s))   # lifted, swinging forward
				lift = sin(PI * s)
			# When turning, each side's feet also sweep sideways around the body.
			var side_sweep := turn * 0.05 * float(leg["side"]) * signf(rest.z) if absf(speed) < 0.3 else 0.0
			foot = rest + Vector3(side_sweep * dz, lift * STEP_HEIGHT * clampf(drive, 0.4, 1.0), dz * stride)
			if swimming:
				foot.y = rest.y + 0.18 + sin(walk_phase + float(leg["phase"]) * TAU) * 0.06
		if lunge > 0.0 and rest.z < -0.15:
			# The front legs rake the soil: reach forward and down, then pull back as the bite ends.
			foot += Vector3(0.0, 0.05 * lunge, -0.14 * sin(dig_k * TAU) - 0.05 * lunge)
		# Ease toward the target so changes of state never snap.
		var cur: Vector3 = leg["foot"]
		cur = cur.lerp(foot, clampf(delta * 30.0, 0.0, 1.0)) if delta > 0.0 else foot
		leg["foot"] = cur
		solve_leg(leg, cur)

	# The body rocks very slightly with the gait; the gaster lags and the head looks about.
	var bob := sin(walk_phase * 2.0) * 0.006 * drive
	body_root.position.y = bob
	head_pivot.position.y = bob * 0.7
	gaster_pivot.rotation.x = sin(walk_phase * 2.0 + 0.6) * 0.025 * drive + sin(time * 0.9) * 0.01
	gaster_pivot.rotation.y = sin(walk_phase + 0.4) * 0.02 * drive
	head_pivot.rotation.y = sin(time * 0.7) * 0.06 + turn * 0.05
	head_pivot.rotation.x = sin(time * 0.53) * 0.03
	if caste == QUEEN:
		# The queen's swollen gaster rises and falls slowly as she breathes.
		var breath := 1.0 + sin(time * 1.2) * 0.018
		gaster_pivot.scale = Vector3(breath, breath, 1.0 + (breath - 1.0) * 0.5)

	# Antennae: the scape swings and the funiculus curls, each side on its own rhythm.
	for an: Dictionary in antennae:
		var side: float = an["side"]
		var busy := 0.6 + 0.4 * minf(drive, 1.0)
		var yaw := 0.95 + sin(time * 1.7 + side * 1.3) * 0.14 * busy
		var pitch := 0.62 + sin(time * 1.1 + side) * 0.1
		var sdir := Vector3(sin(yaw) * cos(pitch) * side, sin(pitch), -cos(yaw) * cos(pitch))
		var root: Node3D = an["root"]
		var scape_len: float = an["scape_len"]
		place(an["scape"], Vector3.ZERO, sdir * scape_len)
		var p := sdir * scape_len
		var fy := -0.05 + sin(time * 2.3 + side * 0.7) * 0.1 * busy
		var fp := -0.3 + sin(time * 1.9 + side * 2.0) * 0.12 * busy
		var segs: Array = an["segs"]
		var lens: Array = an["lens"]
		for k in segs.size():
			var fd := Vector3(sin(fy) * cos(fp) * side, sin(fp), -cos(fy) * cos(fp))
			var q := p + fd * float(lens[k])
			place(segs[k], p, q)
			p = q
			fp -= 0.055   # the funiculus curves gently downward...
			fy -= 0.025 * (1.0 + sin(time * 1.3 + side) * 0.5)   # ...and in

	# Jaws open and close a touch now and then.
	var chew := maxf(0.0, sin(time * 0.8)) * 0.08
	# Digging: the head dips and lunges in, the jaws gape then snap shut on the soil, the body rocks
	# forward behind it and the front legs rake.
	var bite := 0.0
	if lunge > 0.0:
		head_pivot.rotation.x -= 0.55 * lunge     # the head dips down into the soil
		head_pivot.position.z = head_z0 - 0.08 * lunge
		body_root.position.z = -0.07 * lunge      # the whole body leans in behind it
		body_root.rotation.x = -0.14 * lunge
		bite = 0.4 * (1.0 - smoothstep(0.3, 0.6, dig_k)) * smoothstep(0.0, 0.15, dig_k)   # jaws gape, then snap shut
	else:
		head_pivot.position.z = head_z0
		body_root.position.z = 0.0
		body_root.rotation.x = 0.0
	for m: Node3D in mandibles:
		var s := 1.0 if m.position.x > 0.0 else -1.0
		m.rotation.y = s * (0.28 + chew + bite)

# Soldiers have a bigger, broader head and heavier jaws.
