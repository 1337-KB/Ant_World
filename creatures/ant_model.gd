class_name AntModel
extends Node3D

# An ant's body, modelled on carpenter ants (Camponotus). Three castes:
#   WORKER   (minor worker) the player's normal ant: a modest head, long slender legs and antennae
#   SOLDIER  (major worker) a huge, broad head cut in behind like a heart, with heavy toothed jaws, shorter
#            and thicker legs and antennae, a slightly bigger body
#   QUEEN    a big, tall mesosoma that once held flight muscles (with the scars where her wings broke
#            off), three small ocelli on top of the head, larger eyes, and a swollen gaster whose plates
#            are pushed apart so the pale skin between them shows
#
# Anatomy, front to back (the ant faces -Z, the ground is at y = GROUND):
#   head      ovoid, with compound eyes, a keeled clypeus, frontal ridges, toothed triangular jaws, palps and
#             two elbowed antennae (a long scape, then 11 bead-like funiculus segments)
#   mesosoma  the "chest". All six legs attach under it.
#   petiole   the thick upright scale that forms the waist
#   gaster    the rear. Four overlapping plates with pale amber edges, golden hairs, the acidopore at the tip.
# Each leg is coxa, trochanter, femur, tibia (with a spur) and a five-part tarsus ending in claws.
#
# The body (head, jaws, mesosoma, petiole and gaster, and where its hairs stand) is sculpted from photographs in
# models/ant/ant_design.gd and baked, one scene per caste; build() loads it. The legs and antennae, which move every
# frame, are smooth meshes lofted from cross-sections here (see loft()). The legs are placed every frame by inverse
# kinematics: each foot has a spot on the ground, and the femur and tibia bend to reach it, with the knee pushed up and
# out like a real ant's. The feet step in a tripod gait.
#
# Set `caste` before adding the model to the scene, or call set_caste() later to rebuild it.
# ant.gd uses body_mat and thorax_mat (it recolours them for classes and armour; colours given to the shell go through
# tint()), set_caste(), animate() and sway(). placeable.gd uses a QUEEN model for the colony's queen.

enum { WORKER, SOLDIER, QUEEN }

const GROUND := -0.4          # where the feet rest, in model space (the ant's collision sphere touches here)
const BASE_COLOR := Color(0.3, 0.158, 0.075)    # dark brown: the body's colour (see tint())
# Vertex colours are stored as tints of the body colour divided by TINT_ROOM, since they cannot go above 1: that leaves
# room for parts lighter than the body (the legs, joints, the gaster plates' pale edges). The materials make up for it.
const TINT_ROOM := 2.0
const STRIDE := 0.44          # how far a foot travels in one step (at walking speed; shorter when slower)
const DUTY := 0.56            # share of a step a foot spends on the ground
const STEP_HEIGHT := 0.1
# How fast the feet step. A foot on the ground stays planted while the body passes over it, so the stepping rate
# follows the speed: speed x share of the step on the ground / stride. At walking pace that is about 12 steps a
# second, the quick patter of a real ant. It is held under MAX_STEP_HZ, and under a third of the frame rate (faster
# than that, steps between frames would flicker at random): past that, as in a sprint, the feet blur and slip a touch.
const REF_SPEED := 6.0 / 0.65 # model units per second at speed 1 (the player's walk, and a red ant's)
const MAX_STEP_HZ := 13.0
const PIVOT_HZ := 5.0         # stepping while turning on the spot
const SWIM_HZ := 3.8          # paddling
# Antennae. Walking, each taps the ground ahead in turn, left then right. Something close (sniff_target, set by the
# ant) and both reach out toward it.
const TAP_HZ := 2.2
const TAP_DIP := 0.8          # how far down a tap points the scape (radians)
const REACH := 0.8            # rest pose: hip to ankle distance as a share of femur + tibia (lower = higher knees)
const QUEEN_LENGTH := 2.8     # a queen model's length from jaw tips to gaster tip, in model units
const SCENES := {
	WORKER: "res://creatures/models/ant/ant_worker.scn",
	SOLDIER: "res://creatures/models/ant/ant_soldier.scn",
	QUEEN: "res://creatures/models/ant/ant_queen.scn",
}

# Tints of the body colour for the legs and antennae built here (the sculpted body has its own: ant_design.gd).
const C_LEG := Color(1.18, 1.04, 0.95)
const C_JOINT := Color(1.5, 1.24, 1.06)
const C_TARSUS := Color(1.3, 1.12, 1.0)
const C_CLAW := Color(0.45, 0.32, 0.28)
const C_ANTENNA := Color(1.24, 1.08, 0.97)

# The shape of each caste. Lengths are in model units, the rest are multipliers on the worker. (The sculpt's own
# details, like the head's width, are in ant_design.gd.)
const CASTES := {
	WORKER: {
		"head_len": 0.49, "eye": 1.12, "ocelli": false,
		"jaw_len": 0.25, "jaw_w": 1.2, "scape": 0.45, "funiculus": 1.0, "antenna_thick": 1.12,
		"leg_len": 1.0, "leg_thick": 1.0, "meso_len": 1.0, "meso_h": 1.0, "meso_w": 1.0, "wing_scars": false,
		"gaster_len": 1.0, "gaster_w": 1.0, "membranes": false, "hairs": 70,
	},
	SOLDIER: {
		"head_len": 0.6, "eye": 1.05, "ocelli": false,
		"jaw_len": 0.36, "jaw_w": 1.7, "scape": 0.4, "funiculus": 0.85, "antenna_thick": 1.25,
		"leg_len": 0.92, "leg_thick": 1.3, "meso_len": 1.06, "meso_h": 1.08, "meso_w": 1.15, "wing_scars": false,
		"gaster_len": 1.08, "gaster_w": 1.12, "membranes": false, "hairs": 80,
	},
	QUEEN: {
		"head_len": 0.6, "eye": 1.45, "ocelli": true,
		"jaw_len": 0.22, "jaw_w": 1.15, "scape": 0.48, "funiculus": 1.0, "antenna_thick": 1.15,
		"leg_len": 1.08, "leg_thick": 1.25, "meso_len": 1.3, "meso_h": 1.5, "meso_w": 1.35, "wing_scars": true,
		"gaster_len": 1.65, "gaster_w": 1.5, "membranes": true, "hairs": 160,
	},
}

@export var caste := WORKER
var P: Dictionary                    # the shape of the current caste (from CASTES)

var body_mat: StandardMaterial3D     # gaster, petiole, legs, antennae, jaws
var head_mat: StandardMaterial3D     # the head capsule: like body_mat, but a little translucent
var thorax_mat: StandardMaterial3D   # the mesosoma, so armour can tint it alone
var sleeve_mat: StandardMaterial3D   # the femur and tibia of each leg, which armour covers like sleeves
var eye_mat: StandardMaterial3D      # the compound eyes and a queen's ocelli
var hair_mat: StandardMaterial3D
static var hair_meshes := {}         # the hairs of each caste's head, body and gaster, shared by every ant of that caste

var parts: Node3D                    # everything built for the current caste (cleared on rebuild)
var torso: Node3D                    # the head, mesosoma, gaster and the legs' roots: what sway() moves over the feet
var hub := Vector3.ZERO              # the middle of the hips, which the body sways around
var head_pivot: Node3D
var gaster_pivot: Node3D
var body_root: Node3D
var mandibles: Array = []            # the jaws, each on its hinge: closed at rest
var antennae: Array = []             # {side, root, scape, segs: Array[MeshInstance3D], lens: Array[float]}
var legs: Array = []                 # see build_leg()
var dodge_side := 0.0
var dodge_phase := 1.0
var socket := Vector3.ZERO           # where the right antenna comes out of the head, from head_pivot (set by the bake)
var walk_phase := 0.0
var dt_avg := 1.0 / 60.0      # the frame time, smoothed (for the stepping cap)
var sniff_target := Vector3.ZERO   # world point the antennae reach toward
var sniff_on := false
var sniff := 0.0              # eased 0..1
var ground_t := 0.0           # how long the feet have been walking on the ground (see the easing below)
var head_z0 := 0.0
var dig_pulse := 0.0               # set to 1 when the ant bites into the ground (digging.gd); runs down to 0
var dig_duration := 0.25
var dig_cycles := 1

func start_dig(duration: float = 0.25, cycles: int = 1) -> void:
	dig_duration = duration
	dig_cycles = cycles
	dig_pulse = 1.0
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
	torso = Node3D.new()
	parts.add_child(torso)
	BugParts.begin("ant%d" % caste)   # every ant of a caste shares its meshes
	body_root = Node3D.new()
	torso.add_child(body_root)
	layout()
	build_body()
	build_antennae()
	# Legs: 0 right-front, 1 left-front, 2 right-mid, 3 left-mid, 4 right-hind, 5 left-hind.
	for i in 6:
		build_leg(i)
	hub = Vector3.ZERO
	for leg: Dictionary in legs:
		hub += (leg["hip"] as Vector3) / float(legs.size())
	BugParts.end()
	lighten_far()
	animate(0.0, 0.0, 0.0, true, false)

# ---------- Lighter far off ----------
# An ant is about eighty parts and eighty thousand triangles (the sculpted head alone is twenty-four thousand), and a
# nest or a raid puts a dozen in view. Far off the legs and antennae are thinner than a pixel and the sculpt's detail
# is lost. So the big body parts get simpler versions that Godot swaps in with distance (made once per mesh and
# shared), and the thin parts are not drawn past THIN_SEE units.
const THIN_SEE := 45.0
const THIN_TRIS := 1500        # parts with fewer triangles than this are the thin ones (legs, antennae, hairs)
static var lodded := {}        # mesh instance id -> the same mesh with levels of detail

func lighten_far() -> void:
	var stack: Array[Node] = [parts]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi := n as MeshInstance3D
		if mi == null or not (mi.mesh is ArrayMesh):
			continue
		var am := mi.mesh as ArrayMesh
		var tris := 0
		for si in am.get_surface_count():
			var il := am.surface_get_array_index_len(si)
			tris += (il if il > 0 else am.surface_get_array_len(si)) / 3
		if tris < THIN_TRIS:
			mi.visibility_range_end = THIN_SEE
			mi.visibility_range_end_margin = 5.0
			continue
		var id := am.get_instance_id()
		if not lodded.has(id):
			lodded[id] = Trees.with_lods(am)
		mi.mesh = lodded[id]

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

# The albedo that shows as `c` on the shell, making up for the vertex colours being stored at 1 / TINT_ROOM. Any colour
# given to body_mat, head_mat, thorax_mat or sleeve_mat goes through this.
static func tint(c: Color) -> Color:
	var l := c.srgb_to_linear()
	return Color(l.r * TINT_ROOM, l.g * TINT_ROOM, l.b * TINT_ROOM, c.a).linear_to_srgb()

# A tint of the body colour as a vertex colour.
static func vertex(c: Color) -> Color:
	return Color(c.r / TINT_ROOM, c.g / TINT_ROOM, c.b / TINT_ROOM)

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
	rough_ramp.set_color(0, Color(0.72, 0.72, 0.72))
	rough_ramp.set_color(1, Color(1.0, 1.0, 1.0))
	var rough_tex := NoiseTexture2D.new()
	rough_tex.noise = sheen
	rough_tex.seamless = true
	rough_tex.color_ramp = rough_ramp
	rough_tex.width = 256
	rough_tex.height = 256

	body_mat = StandardMaterial3D.new()
	body_mat.albedo_color = tint(BASE_COLOR)
	body_mat.albedo_texture = mottle_tex
	body_mat.vertex_color_use_as_albedo = true
	body_mat.roughness = 0.9
	body_mat.roughness_texture = rough_tex
	body_mat.metallic_specular = 0.25
	body_mat.metallic = 0.0
	# A thin waxy layer on top of the shell: the small, sharp highlight real ants have.
	body_mat.clearcoat_enabled = true
	body_mat.clearcoat = 0.22
	body_mat.clearcoat_roughness = 0.35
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
	# Grey-black and finely faceted, with a soft sheen rather than a glassy one.
	eye_mat = StandardMaterial3D.new()
	eye_mat.albedo_color = Color(0.075, 0.07, 0.065)
	eye_mat.roughness = 0.34
	eye_mat.clearcoat_enabled = true
	eye_mat.clearcoat = 0.55
	eye_mat.clearcoat_roughness = 0.2
	eye_mat.normal_enabled = true
	eye_mat.normal_texture = facet_tex
	eye_mat.normal_scale = 0.8
	eye_mat.uv1_triplanar = true
	eye_mat.uv1_scale = Vector3(22, 22, 22)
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
static func limb(length: float, radius_keys: Array, col: Color, joint_col: Color, beads: int = 0, rings: int = 14, around: int = 10, flat: float = 1.0, pinch: float = 0.35, joint_start: bool = false) -> ArrayMesh:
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
		if joint_start and t < 0.1:
			c = c.lerp(joint_col, 1.0 - t * 10.0)
		elif t > 0.9:
			c = c.lerp(joint_col, (t - 0.9) * 10.0)
		rs.append({"c": Vector3(0, 0, -length * t), "rx": r, "ry": r * flat, "col": c})
	return loft(rs, around)

# ---------- The body ----------

# The sculpted body, baked for this caste (models/ant/ant_design.gd): the head with its eyes and palps on head_pivot and
# the jaws on their hinges in front of it, the mesosoma and petiole on body_root, the gaster on gaster_pivot, and the
# hairs on each. The bake puts every part where these pivots are.
func build_body() -> void:
	var body: Node3D = (load(SCENES[caste]) as PackedScene).instantiate()
	head_pivot = Node3D.new()
	head_pivot.position = Vector3(0, 0, neck_z)
	head_z0 = neck_z
	torso.add_child(head_pivot)
	gaster_pivot = Node3D.new()
	gaster_pivot.position = Vector3(0, -0.005, gaster_z0 + 0.005)
	torso.add_child(gaster_pivot)
	var head := adopt(body, "head", head_pivot, head_mat)
	for side in ["R", "L"]:
		var jaw: MeshInstance3D = head.get_node("mandible_" + side)
		dress(jaw, body_mat)
		mandibles.append(jaw)
	adopt(body, "mesosoma", body_root, thorax_mat)
	adopt(body, "petiole", body_root, body_mat)
	adopt(body, "gaster", gaster_pivot, body_mat)
	socket = body.get_meta("socket")
	var hairs: Dictionary = body.get_meta("hairs")
	add_hairs(head_pivot, hairs, "head")
	add_hairs(body_root, hairs, "body")
	add_hairs(gaster_pivot, hairs, "gaster")
	body.free()

# Moves one baked part, and what hangs from it, onto a pivot of this model.
func adopt(body: Node, part: String, pivot: Node3D, mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = body.get_node(part)
	for node: Node in [mi] + mi.find_children("*", "", true, false):
		node.owner = null
	body.remove_child(mi)
	mi.position = Vector3.ZERO
	pivot.add_child(mi)
	dress(mi, mat)
	return mi

# Gives a baked part its materials: the shell's, and eye_mat on the eyes and ocelli. A part that is all shell takes its
# material as an override, which is where red_ant.gd looks for it.
func dress(mi: MeshInstance3D, mat: Material) -> void:
	var mesh := mi.mesh
	if mesh.get_surface_count() == 1 and mesh.surface_get_name(0) == "cuticle":
		mi.material_override = mat
		return
	for s in mesh.get_surface_count():
		mi.set_surface_override_material(s, mat if mesh.surface_get_name(s) == "cuticle" else eye_mat)

# The hairs standing on one part, where the bake placed them.
func add_hairs(pivot: Node3D, hairs: Dictionary, part: String) -> void:
	var key := "%d:%s" % [caste, part]
	var mm: MultiMesh = hair_meshes.get(key)
	if mm == null:
		var places: Array = hairs[part]
		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = hair_mesh()
		mm.instance_count = places.size()
		for i in places.size():
			mm.set_instance_transform(i, places[i])
		hair_meshes[key] = mm
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = hair_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mmi)

# Antennae: from each socket a long scape, an elbow, then 11 funiculus segments.
func build_antennae() -> void:
	var thick: float = P["antenna_thick"]
	for side in [-1.0, 1.0]:
		var root := Node3D.new()
		root.position = Vector3(socket.x * side, socket.y, socket.z)
		head_pivot.add_child(root)
		var scape_len: float = P["scape"]
		var scape := add_mesh(root, limb(scape_len, scale_keys([0.0, 0.013, 0.5, 0.011, 0.9, 0.015, 1.0, 0.016], thick), vertex(C_ANTENNA), vertex(C_JOINT), 0, 14, 10, 1.0, 0.6), body_mat)
		var segs: Array = []
		var lens: Array = []
		var fs: float = P["funiculus"]
		for k in 11:
			var l := 0.06 if k == 0 else 0.05 - 0.0012 * float(k)
			if k == 10:
				l = 0.06   # the last segment is longer and pointed
			l *= fs
			var tip := [0.0, 0.0105, 1.0, 0.0105] if k < 10 else [0.0, 0.0105, 0.6, 0.01, 1.0, 0.004]
			segs.append(add_mesh(root, limb(l * 1.06, scale_keys(tip, thick), vertex(C_ANTENNA), vertex(C_JOINT), 1, 8, 8, 1.0, 0.8), body_mat))
			lens.append(l)
		antennae.append({"side": side, "root": root, "scape": scape, "scape_len": scape_len, "segs": segs, "lens": lens})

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

	var leg_col := vertex(C_LEG)
	var joint_col := vertex(C_JOINT)
	var coxa := add_mesh(torso, limb(coxa_len, scale_keys([0.0, 0.042, 0.5, 0.04, 1.0, 0.03], lk), leg_col, joint_col, 0, 10, 12, 1.0, 0.55), body_mat)
	place(coxa, base, base + coxa_dir * coxa_len)
	var troch_start: Vector3 = base + coxa_dir * coxa_len
	var hip: Vector3 = troch_start + coxa_dir * 0.035 * lk
	var troch := add_mesh(torso, limb(0.035 * lk, scale_keys([0.0, 0.026, 1.0, 0.024], lk), joint_col, joint_col, 0, 4, 8), body_mat)
	place(troch, troch_start, hip)

	# The femur is thickest along its middle and a little flattened, slimming to the knee; the tibia starts slim at the
	# knee and widens a little to its end.
	var femur := add_mesh(parts, limb(lf, scale_keys([0.0, 0.03, 0.2, 0.039, 0.55, 0.037, 0.9, 0.028, 1.0, 0.026], lk), leg_col, joint_col, 0, 14, 10, 0.82, 0.6), sleeve_mat)
	var tibia := add_mesh(parts, limb(lt, scale_keys([0.0, 0.021, 0.15, 0.022, 0.85, 0.027, 1.0, 0.025], lk), leg_col, joint_col, 0, 12, 10, 1.0, 0.8, true), sleeve_mat)
	var tarsus := add_mesh(parts, limb(ltar, scale_keys([0.0, 0.023, 0.4, 0.015, 1.0, 0.011], lk), vertex(C_TARSUS), joint_col, 5, 25, 8, 1.0, 0.7, true), body_mat)
	# A small spur at the end of the tibia, and the two claws at the end of the tarsus.
	var spur := add_mesh(tibia, limb(0.05, [0.0, 0.007, 1.0, 0.001], joint_col, joint_col, 0, 4, 6), body_mat, Vector3(0, -0.012, -lt + 0.01))
	spur.rotation = Vector3(-0.5, 0, 0)
	for s2 in [-1.0, 1.0]:
		var claw := add_mesh(tarsus, limb(0.035, [0.0, 0.006, 1.0, 0.001], vertex(C_CLAW), vertex(C_CLAW), 0, 4, 6), body_mat, Vector3(0, 0, -ltar + 0.005))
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

# Bends one leg so its foot lands on `foot`: two-bone inverse kinematics for femur and tibia. The hip goes where the
# torso has taken it (sway()).
func solve_leg(leg: Dictionary, foot: Vector3) -> void:
	var hip: Vector3 = torso.transform * (leg["hip"] as Vector3)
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

# Capture the push-off in world space so the outside feet initially stay
# behind as the hips accelerate. Release them before the joints overextend.
func plant_dodge_feet(side: float) -> void:
	for leg: Dictionary in legs:
		if float(leg["side"]) * side < 0.0:
			var contact: Vector3 = leg["foot"]
			contact.y = minf(contact.y, leg["rest"].y)
			leg["plant"] = to_global(contact)

func dodge_foot(leg: Dictionary, gait: Vector3) -> Vector3:
	var rest: Vector3 = leg["rest"]
	var span := float(leg["lf"]) + float(leg["lt"])
	var p := dodge_phase
	var target := rest
	var lift := 0.0
	# The front pair catches first, then the middle and rear pairs.
	var delay := clampf((rest.z + 0.8) * 0.065, 0.0, 0.1)
	if float(leg["side"]) * dodge_side < 0.0:
		var release := smoothstep(0.13, 0.32, p)
		var stretch := smoothstep(0.08, 0.25, p) * (1.0 - smoothstep(0.32, 0.64, p))
		target.x -= dodge_side * span * 0.17 * stretch
		if release < 1.0 and leg.has("plant"):
			var anchor := to_local(leg["plant"])
			target = (rest + (anchor - rest).limit_length(span * 0.21)).lerp(target, release)
		lift = smoothstep(0.18, 0.42, p) * (1.0 - smoothstep(0.46 + delay, 0.81 + delay, p))
		target.x += dodge_side * span * 0.22 * lift
	else:
		lift = smoothstep(0.0, 0.24, p) * (1.0 - smoothstep(0.29 + delay, 0.6 + delay, p))
		var reach := smoothstep(0.16, 0.5, p) * (1.0 - smoothstep(0.59 + delay, 0.94, p))
		target.x += dodge_side * span * (0.28 * reach - 0.13 * lift)
	target = FootGround.onto(self, target, rest.y, span * 0.6, span * 0.5)
	target.y += span * 0.23 * lift
	return target.lerp(gait, smoothstep(0.8, 1.0, p))

# ---------- Animation ----------

# Sways the body over the legs, whose feet stay where they stand: turned by `turn` (pitch, yaw, roll) around the middle
# of its hips, then shifted by `offset`, in model space. The legs bend to keep their feet planted. (ant.gd: the skid at
# the end of a dash.)
func sway(offset: Vector3, turn: Vector3) -> void:
	var b := Basis.from_euler(turn)
	torso.transform = Transform3D(b, hub + offset - b * hub)

# Where a foot goes in the air. rise: how fast the body is going up, as a share of a jump's speed (1 as it springs,
# 0 at the top, below 0 falling). lift: how far the body has risen from where it left the ground, in model units.
# Springing off, each foot stays where it pushed until its leg is straight, so the body goes up over legs trailing
# below it; as the jump slows they draw up into nearly the standing stance, lifted a little, at the top, and keep it
# coming down. Only a fall longer than a jump draws them in to hang.
func air_foot(leg: Dictionary, rise: float, lift: float) -> Vector3:
	var hip: Vector3 = leg["hip"]
	var rest: Vector3 = leg["rest"]
	var hang := hip.lerp(rest, 0.75) + Vector3(0, 0.12, 0)   # a long fall
	var tuck := hip.lerp(rest, 0.92) + Vector3(0, 0.04, 0)   # the top: almost as it stands
	if rise <= 0.0:
		return tuck.lerp(hang, clampf(-rise - 1.0, 0.0, 1.0))
	var pushed := rest - Vector3(0, minf(lift, 0.8), 0)     # the ground it pushed off, left behind (the leg goes straight)
	return tuck.lerp(pushed, smoothstep(0.3, 0.75, rise))

# ---------- Dying ----------
# The ant's death, over `k` from 0 to 1 (ant.gd die(), about DEATH_TIME long): it staggers, its legs giving way and the
# head dropping; it keels over onto its side and then its back; and its legs curl in over the body the way a dead ant's
# do, twitching a few times before they still. The antennae droop and stop. The whole model turns about its own long
# axis (`roll` is how far, toward the side `fall_side`), lifted so it lies on the ground rather than sinking into it.
var fall_side := 1.0
var dead_k := 0.0
var alive_pos := Vector3.INF   # where the model sat on the ant before it fell (put back by revive)

func animate_death(k: float, delta: float) -> void:
	dead_k = k
	time += delta
	var stagger := smoothstep(0.0, 0.25, k)
	var over := smoothstep(0.18, 0.62, k)            # how far it has rolled: 0 upright, 1 on its back
	var curl := smoothstep(0.35, 0.85, k)             # how far the legs have drawn in
	var twitch := (1.0 - smoothstep(0.55, 1.0, k)) * smoothstep(0.3, 0.45, k)
	# The roll: onto its side, then on over onto its back, about the middle of its body.
	var roll := lerpf(0.0, PI * 0.93, over) * fall_side
	var lie := 0.16 * sin(over * PI * 0.5)            # lifted by about its own half-height while on its side and back
	if alive_pos == Vector3.INF:
		alive_pos = position
	rotation = Vector3(0.0, 0.0, roll)
	position = alive_pos + Vector3(0.0, lie * scale.y, 0.0)
	# The body sags as the legs give, and the gaster and head go slack.
	torso.transform = Transform3D(Basis.from_euler(Vector3(0.12 * stagger, 0.0, 0.0)), hub + Vector3(0, -0.06 * stagger * (1.0 - over), 0) - Basis.from_euler(Vector3(0.12 * stagger, 0.0, 0.0)) * hub)
	head_pivot.rotation = Vector3(lerpf(0.0, 0.45, stagger), 0.0, 0.0)
	gaster_pivot.rotation = Vector3(lerpf(0.0, -0.18, stagger), 0.0, 0.0)
	body_root.position.y = 0.0
	for i in legs.size():
		var leg: Dictionary = legs[i]
		var hip: Vector3 = leg["hip"]
		var rest: Vector3 = leg["rest"]
		# Splayed as it staggers, then drawn in tight to the underside, feet together over the body.
		var splay := rest + (rest - Vector3(hip.x, rest.y, hip.z)) * 0.25 * stagger * (1.0 - curl)
		var tucked := hip.lerp(rest, 0.28) + Vector3(-float(leg["side"]) * 0.05, -0.04, 0.0)
		var foot := splay.lerp(tucked, curl)
		var j := sin(time * (19.0 + float(i) * 2.3) + float(i)) * 0.05 * twitch
		foot += Vector3(0.0, j, j * 0.6)
		var cur: Vector3 = leg["foot"]
		cur = cur.lerp(foot, clampf(delta * 18.0, 0.0, 1.0))
		leg["foot"] = cur
		solve_leg(leg, cur)
	# The antennae droop and fold back along the head.
	for an: Dictionary in antennae:
		var side: float = an["side"]
		var yaw := lerpf(0.95, 0.6, curl)
		var pitch := lerpf(0.62, -0.25, stagger)
		var sdir := Vector3(sin(yaw) * cos(pitch) * side, sin(pitch), -cos(yaw) * cos(pitch))
		var scape_len: float = an["scape_len"]
		place(an["scape"], Vector3.ZERO, sdir * scape_len)
		var p := sdir * scape_len
		var fp := lerpf(-0.3, -0.9, curl) + sin(time * 23.0 + side) * 0.08 * twitch
		var fy := 0.1
		var segs: Array = an["segs"]
		var lens: Array = an["lens"]
		for k2 in segs.size():
			var fd := Vector3(sin(fy) * cos(fp) * side, sin(fp), -cos(fy) * cos(fp))
			var q := p + fd * float(lens[k2])
			place(segs[k2], p, q)
			p = q
			fp -= 0.09
			fy += 0.04

# Back on its feet (once it has woken somewhere: ant.gd respawn).
func revive() -> void:
	dead_k = 0.0
	rotation = Vector3.ZERO
	if alive_pos != Vector3.INF:
		position = alive_pos
		alive_pos = Vector3.INF
	sway(Vector3.ZERO, Vector3.ZERO)
	head_pivot.rotation = Vector3.ZERO
	gaster_pivot.rotation = Vector3.ZERO

# speed: signed share of walking speed (negative walks backward, above 1 is a sprint).
# turn: turning speed in radians per second (positive turns left). grounded: feet on a surface.
# air_rise and air_lift: the jump's progress, in the air (see air_foot). The default hangs the legs ready to land.
func animate(delta: float, speed: float, turn: float, grounded: bool, swimming: bool, air_rise := -1.0, air_lift := 0.0) -> void:
	time += delta
	var drive := maxf(absf(speed), minf(absf(turn) * 0.35, 0.6))
	var dir := signf(speed) if absf(speed) > 0.05 else 1.0
	if swimming:
		drive = 0.8
	var stride := STRIDE * clampf(drive, 0.35, 1.0)
	if delta > 0.0:
		dt_avg = lerpf(dt_avg, delta, 0.05)
	var hz := 0.0
	if swimming:
		hz = SWIM_HZ
	else:
		if absf(speed) > 0.05:
			hz = absf(speed) * REF_SPEED * DUTY / stride   # the feet keep to the ground
		hz = maxf(hz, PIVOT_HZ * clampf(absf(turn) * 0.5, 0.0, 1.0))
		hz = minf(hz, minf(MAX_STEP_HZ, 0.33 / maxf(dt_avg, 0.001)))
	walk_phase += delta * TAU * hz * dir
	ground_t = ground_t + delta if grounded and not swimming else 0.0
	# Chamber bites cycle smoothly without restarting the overall excavation animation.
	var dig_k := 1.0
	if dig_pulse > 0.0:
		dig_pulse = maxf(0.0, dig_pulse - delta / dig_duration)
		if dig_pulse > 0.000001:
			dig_k = fposmod((1.0 - dig_pulse) * dig_cycles, 1.0)
	var lunge := pow(sin(dig_k * PI), 2.0) if dig_k < 1.0 else 0.0

	for leg: Dictionary in legs:
		var rest: Vector3 = leg["rest"]
		var c := fposmod(walk_phase / TAU + float(leg["phase"]), 1.0)
		var foot := rest
		if not grounded and not swimming:
			foot = air_foot(leg, air_rise, air_lift)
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
			# Turning on the spot, the legs shuffle round: front and back feet sweep opposite ways.
			var side_sweep := clampf(turn, -1.5, 1.5) * 0.09 * float(leg["side"]) * signf(rest.z) if absf(speed) < 0.3 else 0.0
			foot = rest + Vector3(side_sweep * dz, lift * STEP_HEIGHT * clampf(drive, 0.4, 1.0), dz * stride)
			if not swimming and (dodge_side == 0.0 or dodge_phase > 0.8):
				foot = FootGround.onto(self, foot, rest.y, (float(leg["lf"]) + float(leg["lt"])) * 0.6, (float(leg["lf"]) + float(leg["lt"])) * 0.5)
			if swimming:
				foot.y = rest.y + 0.18 + sin(walk_phase + float(leg["phase"]) * TAU) * 0.06
		if dodge_side != 0.0 and grounded and not swimming:
			foot = dodge_foot(leg, foot)
		if lunge > 0.0 and rest.z < -0.15:
			# The front legs rake the soil: reach forward and down, then pull back as the bite ends.
			foot += Vector3(0.0, 0.05 * lunge, -0.14 * sin(dig_k * TAU) - 0.05 * lunge)
		if not grounded or swimming:
			foot = torso.transform * foot   # nothing to stand on: the legs go where the body goes
		# Ease toward the target so changes of state never snap (springing off, the feet keep exactly to the ground they
		# pushed, which moves smoothly anyway).
		var cur: Vector3 = leg["foot"]
		var rate := 60.0 if not grounded and not swimming and air_rise > 0.75 else 30.0
		# Walking, the feet follow their steps exactly (eased, a quick patter would be smoothed into sliding feet); the
		# easing is only for the moment of landing or coming out of the water.
		if grounded and not swimming:
			rate = lerpf(30.0, 1000.0, clampf(ground_t / 0.2, 0.0, 1.0))
		cur = cur.lerp(foot, clampf(delta * rate, 0.0, 1.0)) if delta > 0.0 else foot
		leg["foot"] = cur
		solve_leg(leg, cur)

	# The body rocks very slightly with the gait; the gaster lags and the head looks about.
	var bob := sin(walk_phase * 2.0) * 0.006 * drive
	body_root.position.y = bob
	head_pivot.position.y = bob * 0.7
	gaster_pivot.rotation.x = sin(walk_phase * 2.0 + 0.6) * 0.025 * drive + sin(time * 0.9) * 0.01
	gaster_pivot.rotation.y = sin(walk_phase + 0.4) * 0.02 * drive
	if dodge_side != 0.0:
		gaster_pivot.rotation.y -= dodge_side * 0.16 * sin(dodge_phase * TAU) * sin(dodge_phase * PI)
	head_pivot.rotation.y = sin(time * 0.7) * 0.06 + turn * 0.05
	head_pivot.rotation.x = sin(time * 0.53) * 0.03
	if caste == QUEEN:
		# The queen's swollen gaster rises and falls slowly as she breathes.
		var breath := 1.0 + sin(time * 1.2) * 0.018
		gaster_pivot.scale = Vector3(breath, breath, 1.0 + (breath - 1.0) * 0.5)

	# Antennae: the scape swings and the funiculus curls, each side on its own rhythm. Walking, they take turns tapping
	# the ground ahead; something close, and both reach out toward it.
	sniff = move_toward(sniff, 1.0 if sniff_on else 0.0, delta * 3.0)
	var walking := clampf(absf(speed) * 1.5, 0.0, 1.0) * (0.0 if swimming or not grounded else 1.0)
	for an: Dictionary in antennae:
		var side: float = an["side"]
		var busy := 0.6 + 0.4 * minf(drive, 1.0)
		var tap := pow(maxf(0.0, sin(time * TAU * TAP_HZ + (0.0 if side > 0.0 else PI))), 3.0) * walking * (1.0 - sniff)
		var yaw := 0.95 + sin(time * 1.7 + side * 1.3) * 0.14 * busy - tap * 0.3
		var pitch := 0.62 + sin(time * 1.1 + side) * 0.1 - tap * TAP_DIP
		var sdir := Vector3(sin(yaw) * cos(pitch) * side, sin(pitch), -cos(yaw) * cos(pitch))
		var root: Node3D = an["root"]
		var tdir := Vector3.ZERO
		if sniff > 0.01 and root.is_inside_tree():
			tdir = (root.global_transform.affine_inverse() * sniff_target).normalized()
			tdir = (tdir + Vector3(side * 0.18, 0.05, 0.0)).normalized()   # the two a little apart
			if tdir.length() > 0.5:
				sdir = sdir.slerp(tdir, sniff * 0.85)
		var scape_len: float = an["scape_len"]
		place(an["scape"], Vector3.ZERO, sdir * scape_len)
		var p := sdir * scape_len
		var fy := -0.05 + sin(time * 2.3 + side * 0.7) * 0.1 * busy
		var fp := -0.3 + sin(time * 1.9 + side * 2.0) * 0.12 * busy - tap * 0.45
		var segs: Array = an["segs"]
		var lens: Array = an["lens"]
		for k in segs.size():
			var fd := Vector3(sin(fy) * cos(fp) * side, sin(fp), -cos(fy) * cos(fp))
			if tdir.length() > 0.5:
				fd = fd.slerp(tdir, sniff * 0.7)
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
		m.rotation.y = -s * (chew + bite)   # closed at rest; each swings out on its hinge to open

# Soldiers have a bigger, broader head and heavier jaws.
