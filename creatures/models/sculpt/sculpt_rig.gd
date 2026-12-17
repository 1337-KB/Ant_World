extends RefCounted

# What every rig for a sculpted creature shares (the mantises, the grasshopper and the pseudoscorpion): loading its baked
# body (made by orchid_mantis/bake.gd from a design) and dressing it in the cuticle and eye shaders, and walking legs
# placed by inverse kinematics. A rig extends this with the creature's own joints and poses.
#
# A walking leg is a dictionary made from the leg list the bake stores on the body ("legs" meta): where its hip is and
# where its foot tip rests ("hip", "rest", in the body's space), the lengths of its femur, tibia and tarsus (l1, l2, l3),
# its step in the gait ("phase"), and those three segments' nodes, whose rest pose is the sculpted one. "foot" is where
# its foot is now: place() bends the leg to reach it, the knee pushed up and out and the last segment sloping down to the
# ground from the outside.

const CUTICLE_SHADER := "res://creatures/models/orchid_mantis/cuticle.gdshader"
const EYE_SHADER := "res://creatures/models/orchid_mantis/eye.gdshader"

static var materials := {}    # one set of materials per kind and size, shared by every animal of that kind and size
static var micro: NoiseTexture2D

var body: Node3D
var kind := ""                # the baked body's name
var look := {}                # how this kind's materials differ from the defaults, from the baked body
var size := 1.0               # set by load_body(): how much bigger than the kind's usual size
var world := 1.0              # world units per unit of the sculpt: how thick its parts are for light to pass through
var legs: Array = []
var phase := 0.0
var leg_drop := 0.22          # how steeply each foot's last segment slopes down to the ground (radians)
var knee_out := 0.35          # knees are pushed up and this much outward
var on_ground := true         # feet find the real ground under them (off while it flies, swims or is in the air)

# Where a leg's knee and ankle go so its foot tip lands on `foot`: the last segment (tarsus) slopes down to the foot from
# the outside by `drop`, and the femur and tibia bend to reach its top, the knee pushed up and `out` outward. The designs
# use this too, for the rest pose, so the sculpted legs and the legs in play are placed the same way.
static func solve_joints(hip: Vector3, foot: Vector3, l1: float, l2: float, l3: float, drop: float, out: float) -> Array:
	var flat := Vector3(foot.x - hip.x, 0.0, foot.z - hip.z)
	var away := flat.normalized() if flat.length_squared() > 1e-8 else Vector3.RIGHT
	var tarsus := (away * cos(drop) + Vector3.DOWN * sin(drop)).normalized()
	var ankle := foot - tarsus * l3
	var to := ankle - hip
	var dir := to.normalized()
	var d := clampf(to.length(), absf(l1 - l2) + 0.001, (l1 + l2) * 0.999)
	ankle = hip + dir * d
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var lift := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var pole := Vector3.UP + away * out
	var perp := (pole - dir * pole.dot(dir)).normalized()
	return [hip + dir * a + perp * lift, ankle]

# Loads the baked body under `parent` at `model_scale` times the sculpt's size, dresses it, and finds its walking legs.
# `scale_to` is how much bigger than usual the animal is (its parent scales it); it only changes the materials.
func load_body(parent: Node3D, scene_path: String, model_scale: float, scale_to: float = 1.0) -> void:
	size = scale_to
	world = model_scale * scale_to
	body = (load(scene_path) as PackedScene).instantiate()
	body.scale = Vector3.ONE * model_scale
	kind = body.name
	look = body.get_meta("look", {})
	parent.add_child(body)
	dress(body)
	for info: Dictionary in body.get_meta("legs", []):
		var leg := info.duplicate()
		leg["femur"] = body.find_child(info["femur_node"], true, false)
		leg["tibia"] = body.find_child(info["tibia_node"], true, false)
		leg["tarsus"] = body.find_child(info["tarsus_node"], true, false)
		var joints := solve_joints(info["hip"], info["rest"], info["l1"], info["l2"], info["l3"], leg_drop, knee_out)
		leg["rest_dirs"] = [(joints[0] - info["hip"]).normalized(), (joints[1] - joints[0]).normalized(),
			(info["rest"] - joints[1]).normalized()]
		leg["foot"] = info["rest"]
		legs.append(leg)

# Gives every surface its material: the cuticle, the eyes, or the glossy parts (simple eyes, claws, pincers).
func dress(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, material(mi.mesh.surface_get_name(s), world, kind, look))
	for child in node.get_children():
		dress(child)

# The material for one kind of surface at `world_scale`. `own_look` is the kind's look: shader settings for its
# "cuticle", "eye" and "gloss" surfaces that replace the defaults (the glossy surface takes the cuticle's, then the
# defaults' gloss, then its own).
static func material(surface: String, world_scale: float, kind_name: String = "", own_look: Dictionary = {}) -> Material:
	var key := "%s:%s@%.2f" % [kind_name, surface, world_scale]
	if materials.has(key):
		return materials[key]
	var m := ShaderMaterial.new()
	m.shader = load(EYE_SHADER if surface == "eye" else CUTICLE_SHADER)
	m.set_meta("species_tint", true)   # a species is coloured in the shader, not on the mesh (creature_kinds.gd)
	m.set_shader_parameter("world_scale", world_scale)
	if surface != "eye":
		m.set_shader_parameter("micro", micro_texture())
		m.set_shader_parameter("transmit_depth", 0.05 * world_scale)
	var own: Dictionary = own_look.get("eye" if surface == "eye" else "cuticle", {})
	for param: String in own:
		m.set_shader_parameter(param, own[param])
	if surface == "gloss":
		m.set_shader_parameter("roughness", 0.14)
		m.set_shader_parameter("clearcoat_amount", 0.9)
		m.set_shader_parameter("sss_strength", 0.15)
		m.set_shader_parameter("inner_light", 0.0)
		var gloss: Dictionary = own_look.get("gloss", {})
		for param: String in gloss:
			m.set_shader_parameter(param, gloss[param])
	materials[key] = m
	return m

# The fine, wrinkled grain of the cuticle, a height map the cuticle shader turns into tiny bumps.
static func micro_texture() -> NoiseTexture2D:
	if micro == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.035
		n.fractal_octaves = 4
		n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		micro = NoiseTexture2D.new()
		micro.noise = n
		micro.seamless = true
		micro.width = 256
		micro.height = 256
	return micro

# Steps the walking legs along at `speed` (world units a second); they settle back to their rest spots when it stops.
# Each foot spends `duty` of a step on the ground and travels `stride` (the sculpt's units), lifting `lift` as it swings
# forward; at `full_speed` and above the steps are full length, at up to `max_rate` steps a second. `raise` lifts every
# foot's spot (a crouching body sinks between its feet).
func step_legs(speed: float, delta: float, moving: bool, stride: float, duty: float, lift: float, full_speed: float,
		raise: float = 0.0, max_rate: float = 3.0) -> void:
	var drive := clampf(speed / full_speed, 0.0, 1.0) if moving else 0.0
	phase += clampf(speed * duty / (stride * world), 0.0, max_rate) * delta
	for leg: Dictionary in legs:
		var rest: Vector3 = leg["rest"] + Vector3(0.0, raise, 0.0)
		var target := rest
		if drive > 0.01:
			var c := fposmod(phase + float(leg["phase"]), 1.0)
			var along := 0.0
			var up := 0.0
			if c < duty:
				along = lerpf(-0.5, 0.5, c / duty)
			else:
				var s := (c - duty) / (1.0 - duty)
				along = lerpf(0.5, -0.5, smoothstep(0.0, 1.0, s))
				up = sin(PI * s)
			target = rest + Vector3(0.0, up * lift * maxf(drive, 0.4), along * stride * drive)
		if on_ground:
			# Onto whatever is really under the foot: up onto a stone, down into a dip (foot_ground.gd).
			var reach := float(leg["l1"]) + float(leg["l2"])
			target = FootGround.onto(leg.get("space", body), target, rest.y, reach * 0.65, reach * 0.55)
		var foot: Vector3 = leg["foot"]
		leg["foot"] = foot.lerp(target, clampf(delta * 20.0, 0.0, 1.0)) if delta > 0.0 else target
		place(leg)

func place(leg: Dictionary) -> void:
	var hip: Vector3 = leg["hip"]
	var foot: Vector3 = leg["foot"]
	var joints := solve_joints(hip, foot, leg["l1"], leg["l2"], leg["l3"], leg_drop, knee_out)
	var knee: Vector3 = joints[0]
	var ankle: Vector3 = joints[1]
	var rest: Array = leg["rest_dirs"]
	(leg["femur"] as Node3D).transform = Transform3D(Basis(Quaternion(rest[0], (knee - hip).normalized())), hip)
	(leg["tibia"] as Node3D).transform = Transform3D(Basis(Quaternion(rest[1], (ankle - knee).normalized())), knee)
	(leg["tarsus"] as Node3D).transform = Transform3D(Basis(Quaternion(rest[2], (foot - ankle).normalized())), ankle)

# Puts one leg's foot somewhere else (death_anim.gd folds the legs in with this).
func solve_leg(leg: Dictionary, foot: Vector3) -> void:
	leg["foot"] = foot
	place(leg)
