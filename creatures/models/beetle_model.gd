class_name BeetleModel
extends Node3D

const Rig := preload("res://creatures/models/sculpt/sculpt_rig.gd")
const GROUND_SCENE := "res://creatures/models/beetle/ground_beetle.scn"
const SCARAB_SCENE := "res://creatures/models/beetle/dung_beetle.scn"
# The Keeper of the Stones (keeper_design.gd): black, scaled, horned, its eyes lit red from within.
const KEEPER_SCENE := "res://creatures/models/beetle/keeper.scn"
const EYE_GLOW := Color(1.0, 0.07, 0.02)
var keeper := false
var eye_mat: StandardMaterial3D
var eye_light: OmniLight3D
const STRIDE := 0.8
const DUTY := 0.55
const LIFT := 0.22

static var metal: ShaderMaterial
var scarab := false
var shell: Node3D
var head: Node3D
var rig := Rig.new()
var legs: Array = []
var antennae: Array[Node3D] = []
var jaws: Array[Node3D] = []
var shell_shape := Vector3.ONE
var threatening := false
var gape := 0.0
var abdomen: Node3D
var time := 0.0

func _ready() -> void:
	rig.leg_drop = 0.35
	rig.knee_out = 0.65
	rig.load_body(self, KEEPER_SCENE if keeper else (SCARAB_SCENE if scarab else GROUND_SCENE), 1.0)
	shell = rig.body.get_node("shell")
	head = rig.body.get_node("head")
	abdomen = rig.body.get_node("abdomen")
	for side in ["R", "L"]:
		antennae.append(head.get_node("antenna_" + side))
		jaws.append(head.get_node("jaw_" + side))
	legs = rig.legs
	if keeper:
		light_eyes()
	elif not scarab:
		if metal == null:
			metal = ShaderMaterial.new()
			metal.shader = preload("res://creatures/models/beetle/beetle_metal.gdshader")
			metal.set_meta("species_tint", true)   # species colour it in the shader (creature_kinds.gd)
		for node in [shell, head, rig.body.get_node("pronotum")]:
			var mi := node as MeshInstance3D
			for i in mi.mesh.get_surface_count():
				if mi.mesh.surface_get_name(i) == "cuticle":
					mi.set_surface_override_material(i, metal)
	if not keeper and not scarab:
		apply_species(0)
	time = randf() * 10.0
	animate(0.0, 0.0)

# The wing cases, shoulder shield and jaws share meshes across species.
# Keep the leg pivots and seat at the same height.
func apply_species(species: int) -> void:
	if keeper or scarab:
		return
	# Golden, violet, copper, black, darkling and tiger.
	const SHAPES := [Vector3.ONE, Vector3(0.92, 0.93, 1.09), Vector3(1.07, 1.06, 0.98),
		Vector3(1.19, 1.12, 0.97), Vector3(1.09, 1.22, 1.06), Vector3(0.84, 0.85, 1.11)]
	var id := clampi(species, 0, SHAPES.size() - 1)
	shell_shape = SHAPES[id]
	shell.scale = shell_shape
	(shell as MeshInstance3D).set_instance_shader_parameter("wing_case", id)
	rig.body.get_node("pronotum").scale.x = [1.0, 0.92, 1.08, 1.19, 0.96, 0.85][id]
	abdomen.scale.x = shell_shape.x
	head.scale.x = [1.0, 0.96, 1.03, 1.13, 0.95, 1.16][id]
	for jaw in jaws:
		jaw.scale = Vector3(1.12, 1.32, 1.65) if id == 5 else Vector3.ONE

# The Keeper's eyes burn: a red glow of their own, and a little red light thrown on the ground in front.
func light_eyes() -> void:
	eye_mat = StandardMaterial3D.new()
	eye_mat.albedo_color = Color(0.25, 0.01, 0.0)
	eye_mat.emission_enabled = true
	eye_mat.emission = EYE_GLOW
	eye_mat.emission_energy_multiplier = 5.0
	eye_mat.roughness = 0.15
	eye_mat.rim_enabled = true
	eye_mat.rim = 0.6
	var mi := head as MeshInstance3D
	for i in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_name(i) == "eye":
			mi.set_surface_override_material(i, eye_mat)
	eye_light = OmniLight3D.new()
	eye_light.light_color = Color(1.0, 0.15, 0.05)
	eye_light.light_energy = 0.45
	eye_light.omni_range = 1.9
	eye_light.shadow_enabled = false
	eye_light.position = Vector3(0, -0.05, -0.55)   # just ahead of the eyes, in the head's space
	head.add_child(eye_light)

# How fiercely the Keeper's eyes burn (1 calm; beetle.gd raises it as it winds up an attack).
var fury := 1.0

func set_legs_visible(on: bool) -> void:
	for leg: Dictionary in legs:
		for bone in ["femur", "tibia", "tarsus"]:
			(leg[bone] as Node3D).visible = on

# ---------- A living body ----------
# A beetle is heavy and alive, not a rigid toy, so its body rides on springs above its legs:
#   - it bobs with its steps and rocks from side to side as each tripod of legs takes its weight
#   - it rocks back as it speeds up and pitches forward as it brakes, and leans into its turns, the head turning first
#   - blows knock it back and flinch its head, then it wobbles back into place
#   - heavy landings (a slam, bursting out of the ground, crashing into a wall) squash it down and it springs back
#   - at rest it breathes: the body swells and settles
# The springs move the whole body (legs too), and the feet are put back where they stand on the ground, so they stay
# planted while the body moves over them (animate). `loose` is off while it is curled into a ball.
const SPRING_K := 55.0         # how stiff: higher snaps back faster
const SPRING_DAMP := 8.0       # how quickly a wobble dies away (below about 15 it overshoots, which reads as weight)
const SQUASH_K := 80.0
const SQUASH_DAMP := 9.0
var loose := true
var pitch := Vector2.ZERO      # (value, velocity) of each spring
var roll := Vector2.ZERO
var bob := Vector2.ZERO
var squash := Vector2.ZERO
var head_yaw := Vector2.ZERO
var flinch := 0.0              # the head's jerk from a blow, dying away

static func spring(s: Vector2, target: float, k: float, damp: float, delta: float) -> Vector2:
	var v := s.y + ((target - s.x) * k - s.y * damp) * delta
	return Vector2(s.x + v * delta, v)

# Knocked by a blow coming from `from` (a direction in its own space, pointing from the blow toward it), as hard as `k`
# (about 1 for a heavy hit).
func recoil(from: Vector3, k: float) -> void:
	pitch.y += -from.z * 3.4 * k
	roll.y += from.x * 3.4 * k
	squash.y += 1.4 * k
	flinch = clampf(flinch + 0.6 * k, 0.0, 1.0)

# A heavy landing or a crash: squashed down, then springing back up.
func impact(k: float) -> void:
	squash.y += 4.0 * k
	bob.y -= 1.2 * k
	pitch.y += 0.8 * k

# `accel` is how fast it is speeding up along its way (negative when braking), `turn` how fast it turns (radians a
# second, positive to its left).
func animate(delta: float, speed: float, accel: float = 0.0, turn: float = 0.0) -> void:
	time += delta
	if eye_mat != null:
		var throb := 0.85 + 0.15 * sin(time * 2.2)   # a slow pulse, like breathing
		eye_mat.emission_energy_multiplier = 5.0 * throb * fury
		eye_light.light_energy = 0.45 * throb * fury
	rig.step_legs(speed, delta, speed > 0.01, STRIDE, DUTY, LIFT, 2.0, 0.0, 7.0)
	var drive := clampf(speed / 2.0, 0.0, 1.0)
	var breath := sin(time * 2.3) * (1.0 - drive) if loose else 0.0
	abdomen.position.y = 0.018 * breath
	gape = move_toward(gape, 1.0 if threatening else 0.0, delta * (4.0 if threatening else 13.0))
	if delta > 0.0 and loose:
		var step := TAU * rig.phase
		pitch = spring(pitch, clampf(-accel * 0.012, -0.14, 0.14), SPRING_K, SPRING_DAMP, delta)
		roll = spring(roll, clampf(-turn * 0.07 * maxf(drive, 0.3), -0.16, 0.16), SPRING_K, SPRING_DAMP, delta)
		bob = spring(bob, 0.0, SPRING_K, SPRING_DAMP, delta)
		squash = spring(squash, 0.012 * sin(time * 1.6) * (1.0 - drive), SQUASH_K, SQUASH_DAMP, delta)
		head_yaw = spring(head_yaw, clampf(turn * 0.14, -0.4, 0.4) + 0.08 * sin(time * 0.7) * (1.0 - drive), 30.0, 7.0, delta)
		flinch = move_toward(flinch, 0.0, delta * 2.5)
		# The step itself: a dip as each tripod lands, a rock from side to side, a nod.
		var gait_bob := -absf(sin(step)) * 0.045 * drive
		var gait_roll := sin(step) * 0.035 * drive
		var gait_pitch := sin(step * 2.0) * 0.015 * drive
		var s := clampf(squash.x, -0.25, 0.3)
		var basis := Basis.from_euler(Vector3(pitch.x + gait_pitch, 0.0, roll.x + gait_roll)) \
			* Basis.from_scale(Vector3(1.0 + 0.5 * s, 1.0 - s, 1.0 + 0.5 * s))
		transform = Transform3D(basis, Vector3(0.0, bob.x + gait_bob - 0.35 * maxf(s, 0.0), 0.0))
		# The feet stay where they stand on the ground: put back into the moved body's own space.
		var inv := transform.affine_inverse()
		for leg: Dictionary in legs:
			var f: Vector3 = leg["foot"]
			leg["foot"] = inv * f
			rig.place(leg)
			leg["foot"] = f
		head.rotation.y = head_yaw.x + sin(time * 47.0) * 0.06 * flinch
		head.rotation.z = sin(time * 31.0) * 0.04 * flinch + (sin(time * 38.0) * 0.025 * (fury - 1.2) if fury > 1.2 else 0.0)
	elif not loose:
		transform = Transform3D.IDENTITY
	for i in antennae.size():
		var side := 1.0 if i == 0 else -1.0
		var probe := sin(time * (1.7 + 0.23 * i) + side) * 0.16 + sin(time * 4.2 + i) * 0.045
		antennae[i].rotation.y = side * (probe + flinch * 0.4 + gape * 0.18) + head_yaw.x * 0.35
		jaws[i].rotation.y = -side * (0.035 + 0.52 * gape + 0.025 * breath)
		antennae[i].rotation.x = sin(time * 1.3 + side * 2.0) * 0.08 - flinch * 0.3

func solve_leg(leg: Dictionary, foot: Vector3) -> void:
	rig.solve_leg(leg, foot)
