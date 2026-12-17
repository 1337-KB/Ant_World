class_name Crawler
extends Creature

const DeathAnim := preload("res://creatures/death_anim.gd")

# The shared body of every ground creature that walks the terrain (beetle, centipede...).
# It finds the ground with rays, tilts with it, goes around steep obstacles, gets stuck in
# silk traps, waits while the ground is not built yet, and flips over when it dies.
# Each animal extends this and fills in build_model(), think() and animate().

const STUCK_SPEED := 0.1       # speed multiplier while stuck in a web
const STUCK_SECONDS := 4.0
const WEB_COOLDOWN := 2.5      # after breaking free, it ignores webs for a moment
const WANDER_RADIUS := 12.0

var queen_getter: Callable     # returns the colony's queen (Placeable) or null. Set by main.
var wander_speed := 2.0
var wander_radius := WANDER_RADIUS   # how far from home it wanders
var wander_min := 3.0                # and how close to home it will not bother with
var target := Vector3.ZERO
var wait := 0.0
var stuck_time := 0.0
var web_immunity := 0.0
var time := 0.0
var walk_phase := 0.0
var moving := false
var dead := false
var death_time := 0.0
var body_root: Node3D
var ghost := false          # boss burrowing: ignores the ground and rock while it tunnels

func _ready() -> void:
	super()
	build_model()
	forward = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
	pick_target()

# ---- Fill these in ----

func build_model() -> void:
	pass

# One step of the animal's decisions. to_ant is the vector to the player, dist its length.
func think(_delta: float, _to_ant: Vector3, _dist: float) -> void:
	pass

func animate(_delta: float) -> void:
	pass

# ---- Shared behavior ----

# Dies the way a real bug does: shudders, topples over onto its back, twitches its legs as they fold
# in, then fades away (see death_anim.gd). The loot drops the moment it dies.
func die() -> void:
	if dead:
		return
	dead = true
	climbing = false   # a creature that dies up a tree falls out of it
	# Far from you, a creature's whole region is asleep (not processed), which froze it mid-death until you came
	# close. It now finishes dying on its own, wherever it is.
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Registry.remove(self, "creatures")   # can't be hit or counted any more
	DeathAnim.start(self, ant.global_position if ant != null else global_position - global_transform.basis.x)
	died.emit(self)

func _physics_process(delta: float) -> void:
	# Timed for the F3 screen (perf_monitor.gd): how much of each physics step each kind of creature takes.
	if not PerfMonitor.timing_physics:
		physics_step(delta)
		return
	var t0 := Time.get_ticks_usec()
	physics_step(delta)
	PerfMonitor.add_physics(String(get_script().get_global_name()), Time.get_ticks_usec() - t0)

func physics_step(delta: float) -> void:
	if dead:
		sim_skip = false
		death_time += delta
		stick_to_ground(delta)
		if DeathAnim.step(self, death_time):
			queue_free()
		return
	delta = sim_delta(delta)
	if delta <= 0.0:
		return   # far from you: it moves on a later physics step (creature.gd sim_delta)
	if is_loaded.is_valid() and not is_loaded.call(global_position):
		return   # the ground here is not built yet, so wait
	if shelter_step(delta):
		return   # going home to its den, or coming out of it
	if not active:
		return   # hiding
	time += delta
	stuck_time -= delta
	web_immunity -= delta
	check_webs()
	moving = false

	var to_ant := ant.global_position - global_position
	# Near a fire it runs instead of thinking. A raider heads for your queen unless it is fighting you.
	# Hurt badly, it runs for it, and it may dodge a blow up close (creature.gd).
	if not fire_react(delta) and not survive_step(delta) and not raid_step(delta, to_ant.length()):
		think(delta, to_ant, to_ant.length())

	hurt_motion(delta)
	ease_stop(delta)
	push_apart(delta)
	if not ghost:
		earth_push(delta)
	keep_clear_of_obstacles(delta)
	stick_to_ground(delta)
	apply_pain()
	if uses_trail:
		update_trail()
	animate_visuals(delta)

# Walk into a silk trap and you get stuck for a few seconds.
func check_webs() -> void:
	if stuck_time > 0.0 or web_immunity > 0.0:
		return
	for t in Registry.nearby("traps", global_position, Placeable.TRAP_RADIUS):
		var web := t as Placeable
		var off := web.global_position - global_position
		if Vector2(off.x, off.z).length() < Placeable.TRAP_RADIUS and absf(off.y) < 2.0:
			if web.try_catch():
				stuck_time = STUCK_SECONDS
				web_immunity = STUCK_SECONDS + WEB_COOLDOWN
				return

func get_queen() -> Placeable:
	if not queen_getter.is_valid():
		return null
	var q = queen_getter.call()
	if is_instance_valid(q):
		return q
	return null

func wander(delta: float) -> void:
	if wait > 0.0:
		wait -= delta
		return
	var d := global_position.distance_to(target)
	var near_wall := d < 4.0 * maxf(size, 1.0) and blocked((target - global_position).normalized(), d, true)   # the spot is inside or behind something: close enough
	if d < maxf(1.5, 1.2 * size) or near_wall or goal_stuck(target, d, delta):
		wait = randf_range(1.0, 3.0)
		pick_target()
		reset_goal()
		return
	walk_toward(target, wander_speed, delta)

func pick_target() -> void:
	var a := randf() * TAU
	var r := randf_range(wander_min, wander_radius)
	target = home + Vector3(cos(a) * r, 0, sin(a) * r)
	if water_depth_at(target.x, target.z) > 0.3:
		target = dry_spot(home, wander_min, wander_radius)

func face(dir: Vector3) -> void:
	var flat := dir - up * dir.dot(up)
	if flat.length() > 0.01:
		forward = flat.normalized()

# Walk toward a point along the ground, going around steep obstacles.
func walk_toward(goal: Vector3, speed: float, delta: float) -> void:
	var point := plan_climb(goal)   # may turn trunks into walkable ground, or send it back down
	var dir := point - global_position
	var flat := dir - up * dir.dot(up)
	if flat.length() < 0.05:
		flat = Vector3(dir.x, 0.0, dir.z)   # its tilt lines up with the goal: head for it across the ground
		if flat.length() < 0.05:
			return
	flat = spread(flat.normalized(), dir.length(), speed, delta)
	var step := speed * path_speed * water_slow * delta * (STUCK_SPEED if stuck_time > 0.0 else 1.0)
	watch_stuck(delta)
	var chosen := steer_clear(flat, step, delta)
	if chosen == Vector3.ZERO:
		return
	forward = forward.lerp(chosen, minf(1.0, 10.0 * delta)).normalized()
	# Speeds up and turns gradually. Fast charges ramp up quickly so they still feel like charges.
	var top := speed * path_speed * water_slow * (STUCK_SPEED if stuck_time > 0.0 else 1.0) * turn_slow(forward, chosen)
	cur_speed = move_toward(cur_speed, top, top * (8.0 if top > 9.5 else 3.0) * delta)
	var go := forward
	if blocked(go, cur_speed * delta + 0.5, true):
		go = chosen
	var stride := cur_speed * delta
	var to := global_position + go * stride
	if not ghost and not room_along(to):
		# The step would put its body into the earth (the side of a tunnel, a steep bank in a mound).
		# It slides along instead: up the slope, or angled off the wall, whichever is clearest.
		var best := Vector3.INF
		var best_d := INF
		for cand: Vector3 in [to + up * stride, global_position + go.rotated(up, 0.7) * stride, global_position + go.rotated(up, -0.7) * stride, global_position + go.rotated(up, 1.3) * stride, global_position + go.rotated(up, -1.3) * stride]:
			if room_along(cand):
				var dd := body_depth(cand)
				if dd < best_d:
					best_d = dd
					best = cand
		if best == Vector3.INF:
			cur_speed *= 0.5
			return
		to = best
	global_position = to
	last_dir = go
	moving = true

func space() -> PhysicsDirectSpaceState3D:
	return get_world_3d().direct_space_state

func cast(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = 1
	if ant != null:
		q.exclude = [ant.get_rid()]
	return space().intersect_ray(q)

# True if something steep or tall is in the way in this direction.
# Is there a wall, tree or rock ahead? Three rays (middle, left, right) are cast as wide as the
# body, so a big creature does not squeeze its sides through a gap or clip a trunk beside it.
# A narrow check (middle ray only) is the fallback when the wide check finds no way through.
func blocked(dir: Vector3, length: float, narrow: bool = false) -> bool:
	var r := (reach_radius if reach_radius > 0.0 else body_radius) * size
	if not ghost and water_blocks(dir, length + r):
		return true   # deep water: it will not walk in
	var from := global_position + up * (0.8 * maxf(size, 1.0))
	if squeeze_time > 0.0:
		narrow = true   # stuck a moment ago: squeeze through on its body width
		r = body_radius * size * 0.6
	var offsets := [0.0] if narrow else [0.0, -r * 0.5, r * 0.5, -r * 0.95, r * 0.95]
	var side := dir.cross(up).normalized()
	for o in offsets:
		var start: Vector3 = from + side * float(o)
		var hit := cast(start, start + dir * (length + (0.0 if narrow else r)))
		if hit.is_empty():
			continue
		var n: Vector3 = hit["normal"]
		if n.dot(up) < 0.55:   # a gentle slope is walkable, a wall is not
			if bank_ok(hit, dir):
				continue   # a bank of earth it can scramble up
			if climb_ok and (climbing or is_tree(hit)):
				continue   # a trunk it is climbing, or about to
			return true
	return false

func can_see_ant() -> bool:
	if ant_hidden():
		return false
	var from := global_position + up * 1.2
	var hit := cast(from, ant.global_position + Vector3(0, 0.5, 0))
	return hit.is_empty()

# A big animal stands on its legs, spread wide, not on the point under its middle: a hole narrower than its body (one
# you dug, a pit between rocks) is bridged, not fallen into. The height it stands at is the second highest of four
# points round its footprint (so one foot on a pebble does not lift it), never lower than the ground under its middle.
const BRIDGE_FROM := 1.2       # body radius (times size) from which it does this
const FOOT_SPREAD := 0.6       # how far out the four points are, as a share of the body radius

func footprint_height(at: Vector3) -> float:
	var r := body_radius * size * FOOT_SPREAD
	var fwd := Vector3(forward.x, 0.0, forward.z)
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var side := fwd.cross(Vector3.UP)
	var heights: Array[float] = []
	for off: Vector3 in [fwd * r, -fwd * r, side * r, -side * r]:
		var from := at + off + Vector3.UP * (1.2 * size)
		var hit := cast(from, at + off + Vector3.DOWN * (2.0 * size))
		if hit.is_empty() or body_depth(hit["position"]) > IN_EARTH or (hit["normal"] as Vector3).y <= 0.05:
			continue
		heights.append((hit["position"] as Vector3).y)
	if heights.size() < 2:
		return -INF
	heights.sort()
	return heights[heights.size() - 2]

# ---------- Its body on the ground ----------
# The body's pose on uneven ground and its weight (springs) live in ground_pose.gd, shared with the spiders.
var pose := GroundPose.new()

# Rest on the ground below, tilt with it, and fall if there isn't any.
# A ray that hits a surface from behind means we have ended up inside the ground,
# so in that case we climb back out instead of sinking further.
func stick_to_ground(delta: float) -> void:
	if ghost:
		return   # swimming through the rock: it does not follow the ground
	if not dead:
		try_mount()
		if climbing:
			climb_stick(delta)
			if climbing:
				pose.relax(self, body_root, delta)
				return
		if water_float(delta):
			pose.relax(self, body_root, delta)
			return
	# Inside the earth anyway (the ground was dug or built around it, or it was knocked in): it goes
	# back to the last place it stood, instead of falling through or climbing up through the rock.
	if body_depth(global_position) > 0.6 and last_good != Vector3.INF:
		fall_speed = 0.0
		global_position = global_position.lerp(last_good, minf(1.0, 14.0 * delta))
		if body_depth(global_position) > 0.6:
			global_position = last_good
		return
	var found := false
	var inside := false
	var fall_distance := (fall_speed + 20.0 * delta) * delta
	for lift in [1.2, 0.5]:
		var from: Vector3 = global_position + Vector3.UP * float(lift)
		var hit := cast(from, global_position + Vector3.DOWN * maxf(3.0, fall_distance))
		if hit.is_empty():
			continue
		if body_depth(hit["position"]) > IN_EARTH:
			continue   # the top of a tunnel roof, seen from inside the earth: not a floor. It drops into the tunnel.
		var n: Vector3 = hit["normal"]
		if n.y <= 0.05:
			inside = true   # a back face or a ceiling: we are inside rock
			continue
		found = true
		if fall_speed > 7.0:
			pose.impact(clampf(fall_speed / 16.0, 0.3, 1.0))   # it lands with a thump
		fall_speed = 0.0
		up = Creature.safe_up(up, n, minf(1.0, 8.0 * delta))
		var rest_at: Vector3 = hit["position"]
		if body_radius * size > BRIDGE_FROM:
			rest_at.y = maxf(rest_at.y, footprint_height(rest_at))
		pose.ground(self, body_root, rest_at, n, delta)
		global_position = global_position.lerp(rest_at, minf(1.0, 18.0 * delta))
		if body_depth(global_position) < IN_EARTH:
			last_good = global_position
		break
	if not found:
		pose.relax(self, body_root, delta)
		if inside:
			global_position.y += 7.0 * delta   # scramble up out of the ground (a steep bank it is climbing)
		else:
			fall_speed += 20.0 * delta
			var to := global_position + Vector3.DOWN * fall_speed * delta
			if room_along(to):
				global_position = to
			else:
				fall_speed = 0.0   # solid voxel terrain is still a floor while its collider is rebuilt
			if global_position.y < -20.0:
				global_position = home + Vector3(0, 5, 0)
				fall_speed = 0.0
	if not up.is_finite() or up.y < 0.2:
		up = Vector3.UP
	if not climbing and up.y < 0.72:
		# On a steep bank it leans into the slope but stays upright enough to keep walking: tipped right
		# over onto its side, "forward" toward the top of the bank would vanish and it would stall.
		var lean := Vector3(up.x, 0.0, up.z).normalized()
		up = (lean * 0.69 + Vector3.UP * 0.72).normalized()
	var f := forward - up * forward.dot(up)
	if f.length() < 0.01:
		f = Vector3.FORWARD
	global_transform.basis = Basis.looking_at(f.normalized(), up)

var last_good := Vector3.INF     # the last place it stood on the floor with room for its body

# ---- Model helpers ----

func add_blob(mat: StandardMaterial3D, size: Vector3, pos: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.scale = size
	mi.position = pos
	mi.material_override = mat
	(parent if parent != null else body_root).add_child(mi)
	return mi

# A thin cylinder stretched between two points.
func make_segment(a: Vector3, b: Vector3, radius: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = a.distance_to(b)
	cm.radial_segments = 6
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = (a + b) * 0.5
	mi.basis = Basis(Quaternion(Vector3.UP, (b - a).normalized()))
	return mi

func make_mat(color: Color, rough: float = 0.6, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m

func glow_mat(color: Color) -> StandardMaterial3D:
	var m := make_mat(color)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 2.5
	return m
