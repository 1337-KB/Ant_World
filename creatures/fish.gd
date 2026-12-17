class_name Fish
extends Creature

# A lake fish. It never leaves its lake. Most are passive: they drift about in loose shoals and
# dart away when you swim close. A few are aggressive: red, toothed, and fast. They only attack
# while you are SWIMMING in their lake. Climb onto a lily pad (or the shore) and they cannot
# reach you, though a hunting fish will circle underneath and wait.
# Passive fish drop sugar. Aggressive ones drop pearl shells.

# Fish are big next to the ant: about 3 to 4 ant lengths (a hunter up to about 5), big enough to be
# a threat without filling the lake. GROW scales the model (built at about one ant length) up to that.
const GROW := 3.0
const PASSIVE_SPEED := 3.2
const FLEE_SPEED := 9.0
const HUNT_SIGHT := 18.0        # how far an aggressive fish notices a swimmer
const HUNT_LOSE := 30.0
const HUNT_SPEED := 7.6
const BITE_RANGE := 1.5         # past the front of its mouth (see bite_reach)
const BITE_DAMAGE := 7.0
const BITE_COOLDOWN := 1.1
const LURK_RANGE := 12.0        # a hunter circles under you this close when you are out of the water
const ACCEL := 9.0
const ACTIVE_RANGE := 80.0      # farther than this from you, fish just hold still

var aggressive := false
var lake: Dictionary = {}
var terrain: Terrain
var vel := Vector3.ZERO
var target := Vector3.ZERO
var time := randf() * 10.0
var flee_time := 0.0
var bite_cd := 1.0
var retreat := 0.0
var wander_wait := 0.0
var fish_size := 1.0
var tail: Node3D
var model: FishModel
var species := 0
var preset_species := -1      # set by whoever makes it (the lake picks); -1 for any
var tail_rate := 6.0
# Turning: the head turns first and the body follows (fish_model.gd pose), curving into a C.
const MAX_BEND := 1.1
var tail_yaw := INF
var fish_roll := 0.0            # it rolls a little into its turns (and flicks out of them)
var swim_wave := 0.0

func _ready() -> void:
	max_health = 40.0 if aggressive else 16.0
	solid = false
	fish_size = (randf_range(0.8, 1.3) if not aggressive else randf_range(1.2, 1.5)) * GROW
	# Never bigger than its lake can hide: its body must fit under the surface with room to spare.
	var deep := float(lake.get("level0", 0.0)) - float(lake.get("floor", -10.0))
	fish_size = minf(fish_size, maxf(1.0, (deep * 0.85 - 1.1) / 0.97))
	species = preset_species if preset_species >= 0 else randi() % 3
	hit_radius = 0.9 * fish_size
	bar_height = 0.55 * fish_size
	super()
	build_model()
	pick_target()

func loot_kind() -> String:
	return "shell" if aggressive else "sugar"

func on_hurt() -> void:
	if aggressive:
		return
	flee_time = 3.0

# ---------- Model ----------

func blob(mat: StandardMaterial3D, size: Vector3, pos: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 10
	sm.rings = 5
	mi.mesh = sm
	mi.scale = size
	mi.position = pos
	mi.material_override = mat
	(parent if parent != null else self).add_child(mi)
	return mi

func make_mat(color: Color, rough: float = 0.4, metal: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mat.metallic = metal
	return mat

func build_model() -> void:
	# A freshwater lake fish (see models/fish_model.gd): pumpkinseed, shiner or yellow perch, or the
	# toothy redfin pickerel for an aggressive one.
	var root := Node3D.new()
	root.scale = Vector3.ONE * fish_size
	add_child(root)
	model = FishModel.new()
	model.kind = FishModel.PICKEREL if aggressive else clampi(species, 0, 2)
	root.add_child(model)
	tail = model.tail

# ---------- Water ----------

func level() -> float:
	return float(lake.get("level_now", lake.get("level0", 0.0)))

func in_lake(x: float, z: float, frac: float) -> bool:
	if lake.is_empty():
		return false
	return terrain.pool_dist(lake, x, z) < float(lake["radius"]) * frac

func floor_at(x: float, z: float) -> float:
	return terrain.ground_height(x, z)

# The deepest and shallowest this fish will swim at a spot, or an empty array when it is too shallow.
func band(x: float, z: float) -> Array:
	var lo := floor_at(x, z) + 0.3 + below()
	var hi := level() - 0.4 - above()
	if hi - lo < 0.4:
		return []
	return [lo, hi]

# How far the body reaches above its middle (the tall dorsal fin of a sunfish or perch) and
# below it, so it keeps under the surface and off the lake bed.
func above() -> float:
	return 0.62 * fish_size

func below() -> float:
	return 0.35 * fish_size

# How close the ant must be to the fish's middle for a bite: half its length plus a snap.
func bite_reach() -> float:
	return 0.95 * fish_size + BITE_RANGE

func pick_target() -> void:
	for i in 8:
		var a := randf() * TAU
		var r := randf_range(6.0, 22.0)
		var x := home.x + cos(a) * r
		var z := home.z + sin(a) * r
		if not in_lake(x, z, 0.76):
			continue
		var b := band(x, z)
		if b.is_empty():
			continue
		target = Vector3(x, randf_range(b[0], b[1]), z)
		return
	target = Vector3(home.x, level() - 1.0 - above(), home.z)

func ant_in_lake() -> bool:
	return ant.swimming and in_lake(ant.global_position.x, ant.global_position.z, 0.9)

# ---------- Behaviour ----------

func _physics_process(delta: float) -> void:
	if not active or ant == null or lake.is_empty() or terrain == null:
		return
	var to_ant := ant.global_position - global_position
	var dist := to_ant.length()
	if dist > ACTIVE_RANGE:
		return
	delta = sim_delta(delta)
	if delta <= 0.0:
		return   # far from you: it swims on a later physics step (creature.gd sim_delta)
	time += delta
	bite_cd -= delta
	flee_time -= delta
	retreat -= delta

	var want := Vector3.ZERO
	if aggressive:
		want = hunt(to_ant, dist)
	else:
		want = shy(to_ant, dist)
	if retreat > 0.0:
		want = -to_ant.normalized() * 4.5
	move_fish(want, delta)

	# Tail wag follows how fast it swims.
	tail_rate = lerpf(tail_rate, (5.0 + vel.length() * 2.2) * 2.0 / sqrt(fish_size), minf(1.0, 4.0 * delta))   # big fish beat their tails slower

# The body's bend and swimming wave, every frame (smooth between physics steps).
func _process(delta: float) -> void:
	super(delta)
	if model == null or not active or dying >= 0.0 or not visible:
		return
	var f := -global_transform.basis.z
	if Vector2(f.x, f.z).length() < 0.05:
		return
	var yaw := atan2(-f.x, -f.z)
	if tail_yaw == INF:
		tail_yaw = yaw
	var speed := vel.length()
	var length := model.L * fish_size
	tail_yaw = wrapf(tail_yaw + wrapf(yaw - tail_yaw, -PI, PI) * minf(1.0, (speed / length * 2.0 + 0.6) * delta), -PI, PI)
	var lag := wrapf(yaw - tail_yaw, -PI, PI)
	swim_wave = wrapf(swim_wave + delta * tail_rate, 0.0, TAU * 64.0)
	model.pose(clampf(-lag, -MAX_BEND, MAX_BEND), swim_wave, 0.12 + 0.025 * speed)
	# Turning, the body rolls toward the inside of the turn, more the faster it goes, and rights itself as it straightens.
	fish_roll = lerpf(fish_roll, clampf(lag * 0.7 * clampf(speed / 2.0, 0.3, 1.0), -0.45, 0.45), minf(1.0, 6.0 * delta))
	model.rotation.z = fish_roll
	if tail != null:
		tail.rotation.y = sin(swim_wave - 3.6) * (0.25 + 0.05 * speed)   # last in the wave down the body

func wander(speed: float, delta: float) -> Vector3:
	wander_wait -= delta
	if global_position.distance_to(target) < 1.5:
		if wander_wait <= 0.0 and randf() < 0.4:
			wander_wait = randf_range(1.0, 3.0)   # hang still for a moment
		pick_target()
	if wander_wait > 0.0:
		return Vector3.ZERO
	return (target - global_position).normalized() * speed

# A passive fish: drifts about, bolts away from a swimmer that gets close.
func shy(to_ant: Vector3, dist: float) -> Vector3:
	var swimmer_close := ant_in_lake() and dist < 5.0 + fish_size
	if swimmer_close or flee_time > 0.0:
		var away := -to_ant
		if absf(away.x) + absf(away.z) < 0.01:
			away = Vector3(randf() - 0.5, 0.0, randf() - 0.5)
		return away.normalized() * FLEE_SPEED
	return wander(PASSIVE_SPEED, get_physics_process_delta_time())

# An aggressive fish: hunts a swimmer, lurks under a pad, otherwise patrols.
func hunt(to_ant: Vector3, dist: float) -> Vector3:
	var swimmer := ant_in_lake()
	if swimmer and dist < HUNT_SIGHT:
		if dist < bite_reach() and bite_cd <= 0.0:
			bite()
		return to_ant.normalized() * HUNT_SPEED
	var out_of_water := not ant.swimming and in_lake(ant.global_position.x, ant.global_position.z, 0.95)
	if out_of_water and dist < LURK_RANGE:
		# You are on a lily pad: circle below you, close but out of reach.
		var a := time * 0.9 + float(get_instance_id() % 7)
		var ring := 3.0 + 0.6 * fish_size
		var spot := Vector3(ant.global_position.x + cos(a) * ring, level() - 1.0 - above(), ant.global_position.z + sin(a) * ring)
		return (spot - global_position).limit_length(3.0) * 2.2
	return wander(PASSIVE_SPEED * 1.5, get_physics_process_delta_time())

func bite() -> void:
	bite_cd = BITE_COOLDOWN
	retreat = 0.45   # a quick snap, then it backs off a moment
	ant.take_damage(BITE_DAMAGE * damage_mult, global_position)
	Effects.water_splash(get_parent(), ant.global_position + Vector3(0, 0.2, 0))

func move_fish(want: Vector3, delta: float) -> void:
	vel = vel.move_toward(want, ACCEL * delta)
	var next := global_position + vel * delta
	# Stay in the lake: turn back at the edge.
	if not in_lake(next.x, next.z, 0.8):
		var back := Vector3(home.x - global_position.x, 0.0, home.z - global_position.z).normalized()
		vel = vel.lerp(back * maxf(1.5, vel.length()), minf(1.0, 6.0 * delta))
		next = global_position + vel * delta
		if not in_lake(next.x, next.z, 0.84):
			next = global_position
			vel = Vector3.ZERO
			pick_target()
	var b := band(next.x, next.z)
	if b.is_empty():
		next.x = global_position.x
		next.z = global_position.z
		vel = Vector3.ZERO
		pick_target()
	else:
		next.y = clampf(next.y, b[0], b[1])
	global_position = next
	if vel.length() > 0.4:
		var dir := vel
		var flat := Vector2(dir.x, dir.z).length()
		if flat > 0.05:
			var look := Basis.looking_at(dir.normalized(), Vector3.UP)
			var q := basis.get_rotation_quaternion().slerp(look.get_rotation_quaternion(), minf(1.0, 7.0 * delta))
			basis = Basis(q)
