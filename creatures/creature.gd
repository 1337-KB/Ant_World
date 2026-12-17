class_name Creature
extends Node3D

# The base for every creature (firefly, spider, beetle...). It holds what they all share:
# health, taking damage, dying, and dropping loot. Each animal extends this and adds its own
# behavior in _physics_process, usually as a small state machine.

signal died(creature: Creature)

# (point) -> how far inside the earth it is (above 0 is inside), from the voxel world itself (set by
# main). Collision rays alone cannot tell "inside the rock" from "in a cave", which let creatures walk
# into the ground of a termite mound and sink through it.
static var earth_at: Callable
static var dig_at: Callable   # (point, radius): digs a real hole, set by main.gd
const IN_EARTH := 0.25     # this far in, its body is clearly inside the earth, not brushing a bumpy floor

# How deep the middle of its body would be at p.
func body_depth(p: Vector3) -> float:
	if not earth_at.is_valid():
		return -1.0
	return float(earth_at.call(p + up * 0.5 * maxf(size, 1.0)))

# Eases its body back out of the earth when it is pressed into it (a tunnel wall, a steep bank): it is
# moved against the slope of the earth's depth, the shortest way out, a little each frame.
func earth_push(delta: float) -> void:
	if not earth_at.is_valid():
		return
	var c := global_position + up * 0.5 * maxf(size, 1.0)
	var d := float(earth_at.call(c))
	if d < 0.05:
		return
	var e := 0.25
	var g := Vector3(
		float(earth_at.call(c + Vector3(e, 0, 0))) - float(earth_at.call(c - Vector3(e, 0, 0))),
		float(earth_at.call(c + Vector3(0, e, 0))) - float(earth_at.call(c - Vector3(0, e, 0))),
		float(earth_at.call(c + Vector3(0, 0, e))) - float(earth_at.call(c - Vector3(0, 0, e))))
	if g.length() < 0.0001:
		return
	global_position -= g.normalized() * minf(0.5, (d + 0.1) * 6.0 * delta)

# May it move from where it is to p? Not if that puts its body into the earth, unless it is already
# that deep and this does not take it further in (so one that is wedged can always work its way out).
func room_at(p: Vector3) -> bool:
	var d := body_depth(p)
	return d < IN_EARTH or d <= body_depth(global_position) - 0.01

# A clear destination may be on the other side of a thin wall or floor.
func room_along(p: Vector3) -> bool:
	if not earth_at.is_valid():
		return true
	var from := global_position
	var steps := maxi(1, ceili(from.distance_to(p) / 0.25))
	for i in range(1, steps + 1):
		if not room_at(from.lerp(p, float(i) / steps)):
			return false
	return true

var max_health := 30.0
var health := 30.0
var nocturnal := false      # true for creatures that only come out at night
var diurnal := false       # true for creatures that only come out by day
var active := true          # inactive creatures are hidden and cannot be hit (fireflies by day)
var home := Vector3.ZERO     # where it lives; wandering stays near here
var is_loaded: Callable      # (position) -> true when the ground there exists. Set by main.
var ant: Ant                 # the player, set when it is spawned
var ground_at: Callable      # (x, z) -> ground height, set when it is spawned
var hit_radius := 0.0        # a big body (the termite queen) is hit anywhere within this of its middle
var hit_offset := Vector3.ZERO   # where that middle is, from the creature's origin, in its own directions

# Bosses: a big, tough version of a creature. The boss bar at the bottom of the screen replaces
# the little bar above its head. Set up by make_boss() right after it is spawned.
var is_boss := false
var boss_name := ""
var size := 1.0              # body scale; reach (bite range) grows with it
var kind_species := 0        # which species of its kind (creature_kinds.gd); 0 is the familiar one
var species_name := ""       # its name, shown when you target it
var damage_mult := 1.0       # how much harder it hits than the normal creature
var is_minion := false      # a helper summoned by a boss: no loot, never respawns
var respawns := true
var boss_loot := 40         # how many units of its loot a boss drops
var intro_done := false     # the camera has already swung to this boss when you first came near
var ring: MeshInstance3D      # glowing cracks on the ground warning of a boss move you can dodge
var enraged := false         # below half health a boss hits harder
# Ridden by the ant (creature_rides.gd): it goes where the rider steers instead of thinking for itself.
var ridden := false
var ride_dir := Vector3.ZERO     # flat direction the rider wants to go
var ride_speed := 0.0
var ride_climb := 0.0            # flyers only: up (+) or down (-) speed

const VISUAL_NEAR := 32.0
const VISUAL_FAR := 80.0
const VISUAL_MID_INTERVAL := 1.0 / 30.0
const VISUAL_FAR_INTERVAL := 1.0 / 15.0
var visual_elapsed := 0.0
var visual_wait := 0.0
var visual_interval := 0.0

# Only model poses use this clock. Movement, combat, lights and death keep their own full-rate updates.
func animation_delta(delta: float) -> float:
	var camera := get_viewport().get_camera_3d()
	var interval := 0.0
	if camera != null and not is_boss and not ridden:
		var radius := maxf(8.0 * maxf(size, 1.0), hit_radius + hit_offset.length())
		if uses_trail:
			radius = maxf(radius, 24.0 * size)
		var distance := camera.global_position.distance_to(global_position)
		var near_player := is_instance_valid(ant) and ant.global_position.distance_squared_to(global_position) <= pow(VISUAL_NEAR + radius, 2.0)
		if distance > VISUAL_NEAR + radius and not near_player:
			for plane: Plane in camera.get_frustum():
				if plane.distance_to(global_position) > radius:
					visual_elapsed = 0.0
					visual_wait = 0.0
					visual_interval = 0.0
					return 0.0
			interval = VISUAL_MID_INTERVAL if distance <= VISUAL_FAR + radius else VISUAL_FAR_INTERVAL
	if interval < visual_interval:
		visual_wait = 0.0
	visual_elapsed += delta
	visual_wait -= delta
	if interval > 0.0 and visual_wait > 0.000001:
		return 0.0
	var elapsed := visual_elapsed
	visual_elapsed = 0.0
	if interval != visual_interval or interval <= 0.0:
		visual_wait = interval
	else:
		visual_wait += interval
		if visual_wait < 0.0:
			visual_wait = interval
	visual_interval = interval
	return elapsed

func animate_visuals(delta: float) -> void:
	var elapsed := animation_delta(delta)
	if elapsed > 0.0 and has_method("animate"):
		call("animate", elapsed)

# Thinking and moving (_physics_process) get distance tiers too. Within SIM_NEAR of you, where every creature notices,
# chases and bites, a creature runs every physics step; past it, every second step while it is on screen and every
# fourth while it is out of view, each creature on its own beat so the work spreads evenly over the steps. The skipped
# time is handed on, so its speeds and timers stay true. Bosses, mounts, and creatures you hurt lately run every step.
const SIM_NEAR := 32.0
var sim_elapsed := 0.0
var sim_every := 1
var sim_steps := randi() % 12   # its own beat
var sim_skip := false    # true when the last physics step was skipped, for subclasses that check what happened in it

# The time to move this creature by in this physics step, or 0 when it waits for a later step.
func sim_delta(delta: float) -> float:
	sim_elapsed += delta
	sim_steps += 1
	sim_skip = sim_every > 1 and sim_steps % sim_every != 0
	if sim_skip:
		return 0.0
	var step := sim_elapsed
	sim_elapsed = 0.0
	sim_every = sim_tier()
	return step

func sim_tier() -> int:
	if is_boss or ridden or dying >= 0.0 or since_hurt < ALERT_TIME or not is_instance_valid(ant):
		return 1
	var radius := maxf(2.0 * maxf(size, 1.0), hit_radius + hit_offset.length())
	if ant.global_position.distance_to(global_position) - radius <= SIM_NEAR:
		return 1
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		for plane: Plane in camera.get_frustum():
			if plane.distance_to(global_position) > radius:
				return 4   # out of view
	return 2

func make_boss(title: String, scale_to: float, health_mult: float, damage: float, hue_shift: float = 0.0) -> void:
	is_boss = true
	nocturnal = false   # bosses are out day and night
	diurnal = false
	boss_name = title
	max_health *= health_mult
	health = max_health
	damage_mult = damage
	if hit_radius <= 0.0:
		hit_radius = 1.3
		hit_offset = Vector3(0, 0.9, 0)
	resize(size * scale_to)   # a boss is this many times its kind's usual size
	if hue_shift != 0.0:
		tint_boss(self, hue_shift, {})

func hit_center() -> Vector3:
	return global_position + global_transform.basis * hit_offset

func _ready() -> void:
	Registry.add(self, "creatures", 8.0 * size)
	health = max_health
	Smoothing.begin(self)   # drawn smoothly between physics steps, from where it is placed (smoothing.gd)

func _notification(what: int) -> void:
	Registry.track_transform(self, "creatures", what)

# Grows (or shrinks) the creature to a new size, with its body, hit zone and health bar.
func resize(to: float) -> void:
	var k := to / size
	size = to
	var br = get("body_root")
	if br is Node3D:
		(br as Node3D).scale = Vector3.ONE * size
	hit_radius *= k
	hit_offset *= k
	bar_height *= k
	Registry.update_spatial(self, "creatures", 8.0 * size)

## Out or hidden. With `smooth` (the day turning, atmosphere.gd) it does not just vanish: going
## in, it walks home to its den and sinks into it; coming out, it climbs out of the den.
# Sent away during a boss fight (population.gd hold_arena): kept in shelter whatever the time of day, until the fight is
# over; held_wants is whether it should be out when it is let go.
var held_for_boss := false
var held_wants := true

func set_active(value: bool, smooth: bool = false) -> void:
	if held_for_boss:
		held_wants = value
		if value:
			return
	if not smooth or not is_inside_tree() or is_boss or ridden:
		shelter = 0
		active = value
		visible = value
		set_fade(0.0)
		return
	if not value:
		if not visible or not active:
			active = false
			visible = false
			return
		shelter = 1
		shelter_t = 0.0
		reset_goal()
	else:
		if shelter == 1 or shelter == 2:
			shelter = 0   # it had not got in yet: it turns round and carries on
			set_fade(0.0)
			active = true
			visible = true
			return
		if active and visible:
			return
		shelter = 3
		shelter_t = 0.0
		var d := den_point()
		global_position = d + Vector3(0, -sink_depth(), 0)
		active = true
		visible = true
		set_fade(1.0)

# ---------- Going home when its time is over ----------
# shelter: 0 out, 1 walking home, 2 sinking into the den, 3 climbing out of it.
const SHELTER_GIVE_UP := 25.0   # seconds to get home; after that it goes to ground where it is
const DEN_SINK_TIME := 1.2
const DEN_RISE_TIME := 1.4
var den := Vector3.INF          # its den on the ground (den.gd), set by population.gd
var shelter := 0
var shelter_t := 0.0

func den_point() -> Vector3:
	if den == Vector3.INF:
		den = global_position
	return den

func sink_depth() -> float:
	return 1.1 * maxf(size, 1.0)

## Runs instead of the creature's own thinking while it is going in or coming out. True while busy.
func shelter_step(delta: float) -> bool:
	if shelter == 0:
		return false
	shelter_t += delta
	var d := den_point()
	match shelter:
		1:
			var flat := Vector2(d.x - global_position.x, d.z - global_position.z).length()
			if flat < 1.2 or shelter_t > SHELTER_GIVE_UP:
				if flat >= 1.2:
					den = global_position   # could not get home: it goes to ground right here
				shelter = 2
				shelter_t = 0.0
			else:
				go_home(d, delta)
		2:
			var k := clampf(shelter_t / DEN_SINK_TIME, 0.0, 1.0)
			global_position = global_position.move_toward(Vector3(d.x, d.y - sink_depth(), d.z), sink_depth() / DEN_SINK_TIME * delta * 1.2)
			set_fade(k)
			if k >= 1.0:
				shelter = 0
				active = false
				visible = false
				set_fade(0.0)
		3:
			var k2 := clampf(shelter_t / DEN_RISE_TIME, 0.0, 1.0)
			global_position = global_position.move_toward(d, sink_depth() / DEN_RISE_TIME * delta * 1.2)
			set_fade(1.0 - k2)
			animate_visuals(delta)
			if k2 >= 1.0:
				shelter = 0
				set_fade(0.0)
	return true

## Walking (or flying) home. Flyers override this.
func go_home(d: Vector3, delta: float) -> void:
	if has_method("walk_toward"):
		call("walk_toward", d, 4.5, delta)
	if has_method("stick_to_ground"):
		call("stick_to_ground", delta)
	if uses_trail:
		update_trail()   # a centipede's body follows its head
	animate_visuals(delta)

## Fades the whole body (0 solid, 1 gone), for going into and out of the den.
func set_fade(a: float) -> void:
	_fade(self, a)

func _fade(n: Node, a: float) -> void:
	for c in n.get_children():
		if c is WorldBar:
			continue   # the health bar stays clear
		if c is GeometryInstance3D and not (c is Label3D):
			(c as GeometryInstance3D).transparency = a
		elif c is Light3D:
			(c as Light3D).visible = a < 0.95
		_fade(c, a)

# A health bar floats over any creature you hurt, for a few seconds after the last hit (ui/world_bar.gd).
const BAR_SHOW_TIME := 4.0
var bar: WorldBar
var acid_hit_ms := -100000     # when your acid last touched it (upgrades.gd counts acid kills)
var bar_time := 0.0
var bar_height := 1.6       # how high above its origin the bar floats
var bar_scale := 1.0        # bigger creatures get a bigger bar

func show_bar() -> void:
	if is_boss:
		return   # the boss bar on screen shows this
	if bar == null:
		bar = WorldBar.new()
		bar.setup("creature", 0.9 * bar_scale, 0.11 * bar_scale)
		bar.position = Vector3(0, bar_height, 0)
		add_child(bar)
	bar.set_value(health / max_health)
	bar.visible = health > 0.0
	bar_time = BAR_SHOW_TIME

func _process(delta: float) -> void:
	if bar != null and bar.visible:
		bar_time -= delta
		if bar_time <= 0.0:
			bar.visible = false
	if dying >= 0.0:
		corpse_step(delta)
		return
	hurt_clock(delta)

func take_damage(amount: float) -> void:
	if dying >= 0.0:
		return
	health -= amount
	if is_boss and not enraged and health < max_health * 0.5:
		enraged = true
		damage_mult *= 1.3
	react_to_hit(amount)
	show_bar()
	on_hurt()
	hit_fx()
	if health <= 0.0:
		die()

# ---------- Reacting to being hurt ----------
# Every hit lands on the body: it jerks back and is shoved a little away from you (much less for
# a boss). Hit from out of sight, it knows where you are for a while (alerted) and the hunters come
# for you. Some dodge aside when you hit them up close. Badly hurt, the ones that are not brave run
# for it, back toward home, and keep their distance until they have healed; caught while running,
# a cornered animal turns and fights. Left alone for a while, a hurt creature slowly heals.

const ALERT_TIME := 8.0        # seconds it remembers where the blow came from
const KNOCK := 4.5             # how hard a full hit shoves it (units per second, fading fast)
const REACT_GAP := 300         # ms between reactions, so a steady spray does not jitter it every frame
const HEAL_AFTER := 12.0       # seconds without being hurt before it starts to heal
const HEAL_RATE := 0.02        # fraction of its health it gets back per second
const EVADE_TIME := 0.35
const EVADE_SPEED := 9.0
const EVADE_GAP := 2.5
const RETREAT_TIME := 5.0
const WARY_DIST := 9.0         # a hurt, wary creature runs again if you come this close
const CORNERED_TIME := 8.0     # how long a cornered animal fights before it can run again

var flee_below := 0.0          # runs when its health falls below this fraction (0: never runs)
var flee_speed := 7.0
var evade_chance := 0.0        # chance to dodge aside when hit up close
var since_hurt := INF
var hurt_from := Vector3.ZERO
var flinch := 0.0
var react_dmg := 0.0           # damage taken since the last reaction
var flash_t := 0.0             # >0 while the hit flash shows
var flash_nodes: Array = []    # its meshes, found the first time it is hit
static var flash_mat: StandardMaterial3D
var flinch_side := 1.0
var knock := Vector3.ZERO
var last_react := -10000
var evade_t := 0.0
var evade_cd := 0.0
var evade_dir := Vector3.ZERO
var retreat_t := 0.0
var retreat_clock := 0.0
var wary := false              # badly hurt and keeping away from you until it heals
var stand_ground := 0.0        # cornered: fights instead of running

func react_to_hit(amount: float) -> void:
	since_hurt = 0.0
	var dist := INF
	if ant != null:
		dist = ant.global_position.distance_to(global_position)
		if dist < 40.0:
			hurt_from = ant.global_position
	if health <= 0.0 or ridden:
		return
	react_dmg += amount   # a steady spray adds up between reactions, so it reads as hard as it really is
	var now := Time.get_ticks_msec()
	if now - last_react < REACT_GAP:
		return
	last_react = now
	var hurt_by := react_dmg
	react_dmg = 0.0
	flash_hit()
	var away := global_position - hurt_from if dist < 40.0 else -forward
	away -= up * away.dot(up)
	away = away.normalized() if away.length() > 0.01 else -forward
	var k := clampf(hurt_by / 8.0, 0.6, 1.0)   # every reaction is plainly visible; a real blow shows most
	if is_boss:
		k *= 0.3
	flinch = maxf(flinch, k)
	flinch_side = 1.0 if randf() < 0.5 else -1.0
	var gp = get("pose")
	if gp is GroundPose:
		(gp as GroundPose).recoil(self, away, k / sqrt(maxf(size, 1.0)))   # the body jerks away from the blow
	knock += away * KNOCK * k / maxf(size, 1.0)
	if is_boss:
		return
	if flee_below > 0.0 and stand_ground <= 0.0 and retreat_t <= 0.0 and health < max_health * flee_below:
		start_retreat(RETREAT_TIME)
	elif evade_chance > 0.0 and evade_cd <= 0.0 and retreat_t <= 0.0 and dist < 4.0 * maxf(size, 1.0) and randf() < evade_chance:
		evade_t = EVADE_TIME
		evade_cd = EVADE_GAP
		var side := up.cross(away).normalized() * (1.0 if randf() < 0.5 else -1.0)
		evade_dir = (side + away * 0.6).normalized()   # aside and a little back

# A brief red flash over its whole body when it is hit (a material overlay, so it works on any creature).
func flash_hit() -> void:
	if flash_mat == null:
		flash_mat = StandardMaterial3D.new()
		flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		flash_mat.albedo_color = Color(1.0, 0.18, 0.1, 0.45)
		flash_mat.disable_receive_shadows = true
	if flash_nodes.is_empty():
		_find_meshes(self)
	flash_t = 0.14
	for g in flash_nodes:
		if is_instance_valid(g):
			(g as GeometryInstance3D).material_overlay = flash_mat

func _find_meshes(n: Node) -> void:
	for ch in n.get_children():
		if ch == bar or ch == ring:
			continue
		if ch is MeshInstance3D or ch is MultiMeshInstance3D:
			flash_nodes.append(ch)
		_find_meshes(ch)

func start_retreat(t: float) -> void:
	retreat_t = t
	retreat_clock = 0.0
	evade_t = 0.0
	wary = true

# True for a while after it was hurt by you, even if it cannot see you.
func alerted() -> bool:
	return since_hurt < ALERT_TIME and not ant_hidden()

func hurt_clock(delta: float) -> void:
	since_hurt += delta
	if flash_t > 0.0:
		flash_t -= delta
		if flash_t <= 0.0:
			for g in flash_nodes:
				if is_instance_valid(g):
					(g as GeometryInstance3D).material_overlay = null
	flinch = move_toward(flinch, 0.0, 3.0 * delta)
	evade_cd -= delta
	stand_ground -= delta
	if since_hurt > HEAL_AFTER and health < max_health and health > 0.0 and not is_boss:
		health = minf(max_health, health + max_health * HEAL_RATE * delta)
	if wary and (health >= max_health * minf(1.0, flee_below * 2.0) or stand_ground > 0.0):
		wary = false

# The animal's own answer when cornered: turn on you (hunters override this).
func turned_on_ant() -> void:
	pass

# The shove from a hit. Walkers call this every frame.
func hurt_motion(delta: float) -> void:
	if knock.length() < 0.05:
		knock = Vector3.ZERO
		return
	var step := knock * delta
	if not bool(call("blocked", knock.normalized(), step.length() + 0.4, true)) and room_along(global_position + step):
		global_position += step
	knock *= exp(-7.0 * delta)

# Dodging and running away. Walkers call this before their own thinking; true while it is busy.
func survive_step(delta: float) -> bool:
	if is_boss or ridden or ant == null:
		return false
	if evade_t > 0.0:
		evade_t -= delta
		call("walk_toward", global_position + evade_dir * 6.0, EVADE_SPEED, delta)
		return true
	var to_ant := ant.global_position - global_position
	var dist := to_ant.length()
	if wary and retreat_t <= 0.0 and dist < WARY_DIST and not ant_hidden():
		start_retreat(2.5)
	if retreat_t <= 0.0:
		return false
	retreat_t -= delta
	retreat_clock += delta
	# Caught: you kept up with it and are still hitting it. It turns and fights.
	if retreat_clock > 1.2 and dist < body_radius * size + 1.8 and since_hurt < 0.6:
		retreat_t = 0.0
		stand_ground = CORNERED_TIME
		wary = false
		turned_on_ant()
		return false
	var away := -to_ant
	away -= up * away.dot(up)
	away = away.normalized() if away.length() > 0.01 else -forward
	var to_home := home - global_position
	to_home -= up * to_home.dot(up)
	if to_home.length() > 3.0 and to_home.normalized().dot(away) > -0.2:
		away = (away + to_home.normalized() * 0.6).normalized()   # makes for home when home is not toward you
	call("walk_toward", global_position + away * 10.0, flee_speed, delta)
	if retreat_t <= 0.0 and dist < 14.0 and not ant_hidden():
		retreat_t = 1.5   # you are still on its tail
	return true

# ---------- Dying, for creatures without legs to fold (fireflies, dragonflies, fish, the queens) ----------
# Instead of vanishing, it goes limp: tips over, drops to the ground (or floats up in water), lies a
# moment, then fades away. Walkers have their own, fuller death (death_anim.gd).
var dying := -1.0
var die_basis := Basis.IDENTITY
var die_axis := Vector3.RIGHT
var die_roll := 2.4
var die_fall := 0.0

func corpse_step(delta: float) -> void:
	dying += delta
	var tip := clampf(dying / 0.7, 0.0, 1.0)
	global_transform.basis = die_basis.rotated(die_axis, tip * tip * die_roll)
	var floor_y := global_position.y
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5, global_position + Vector3.DOWN * 40.0)
	q.collision_mask = 1
	if ant != null:
		q.exclude = [ant.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		floor_y = (hit["position"] as Vector3).y + 0.1
	var surf := -INF
	if ant != null and ant.water_surface.is_valid():
		surf = float(ant.water_surface.call(global_position + Vector3.UP * 0.05))
	if surf > floor_y and surf > -1.0e8:
		global_position.y = lerpf(global_position.y, surf - 0.05, minf(1.0, 2.0 * delta))   # floats up, belly to the sky
	elif global_position.y > floor_y:
		die_fall += 14.0 * delta
		global_position.y = maxf(floor_y, global_position.y - die_fall * delta)
	if dying > 2.2:
		set_fade(clampf((dying - 2.2) / 1.2, 0.0, 1.0))
	if dying > 3.4:
		queue_free()

# A small puff where it is hit, at most four times a second so a steady spray does not flood the screen.
var last_hit_fx := 0
func hit_fx() -> void:
	var now := Time.get_ticks_msec()
	if now - last_hit_fx < 250 or not is_inside_tree() or not visible:
		return
	last_hit_fx = now
	Effects.hit_puff(get_parent(), global_position + Vector3(0, 0.4, 0) * maxf(1.0, scale.y))

func on_hurt() -> void:
	pass   # animals override this to flash, flee, or get angry

func die() -> void:
	if dying >= 0.0:
		return
	died.emit(self)
	Registry.remove(self, "creatures")   # can't be hit or counted any more
	if not is_inside_tree() or not visible:
		queue_free()
		return
	dying = 0.0
	set_physics_process(false)            # its own movement stops: it goes limp
	process_mode = Node.PROCESS_MODE_PAUSABLE   # finishes falling even where the region is asleep
	if bar != null:
		bar.visible = false
	die_basis = global_transform.basis
	var a := randf() * TAU
	die_axis = Vector3(cos(a), 0.0, sin(a))
	if is_boss or size > 1.5 or hit_radius > 2.0:
		die_roll = 0.3   # something that big slumps instead of rolling over

# Where the ground is under a point, for burrowing and landing. On the surface it is the terrain
# height, so a boss never comes up on a tree, a boulder or anything else you are standing on. In a
# tunnel (you are well below the surface) it follows your own height instead.
func burrow_y(p: Vector3) -> float:
	if ground_at.is_valid():
		var g := float(ground_at.call(p.x, p.z))
		if ant.global_position.y > g - 4.0:
			return g
	return ant.global_position.y

# A warning on the ground marking where a boss move will land. The ground itself gives it away: it
# darkens, and cracks split across it from the middle outward, glowing like embers through the soil,
# throbbing faster as the move gets closer. An uneven rim of glowing soil marks the edge, and dirt and
# grit jump off the ground along it. Hidden when shown is false.
# When it vanishes after a wide warning, the ground answers with a dust ring (the move landed).
const RING_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float charge = 0.0;       // 0 to 1: how far the cracks have spread (it climbs once shown)
uniform float seed = 0.0;
uniform float radius_world = 4.0; // so cracks are the same size in a small ring and a big one

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash2(i).x;
	float b = hash2(i + vec2(1.0, 0.0)).x;
	float c = hash2(i + vec2(0.0, 1.0)).x;
	float d = hash2(i + vec2(1.0, 1.0)).x;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
// Distance to the nearest crack line (the edges between cells, like dried mud).
float crack_dist(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	vec2 mg = vec2(0.0);
	vec2 mr = vec2(0.0);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 r = g + hash2(n + g) - f;
			float d = dot(r, r);
			if (d < md) {
				md = d;
				mr = r;
				mg = g;
			}
		}
	}
	md = 8.0;
	for (int j = -2; j <= 2; j++) {
		for (int i = -2; i <= 2; i++) {
			vec2 g = mg + vec2(float(i), float(j));
			vec2 r = g + hash2(n + g) - f;
			if (dot(mr - r, mr - r) > 0.00001) {
				md = min(md, dot(0.5 * (mr + r), normalize(r - mr)));
			}
		}
	}
	return md;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	vec2 w = p * radius_world;
	// Wobble the cells so the cracks wander instead of running straight.
	vec2 q = w * 0.6 + vec2(noise(w * 0.8 + seed), noise(w * 0.8 - seed + 4.0)) * 0.9 + seed * 3.0;
	float e = crack_dist(q);
	float width = mix(0.025, 0.045, charge);               // the cracks open wider as it comes
	float crack = 1.0 - smoothstep(width * 0.4, width, e);
	float fine = 1.0 - smoothstep(0.01, 0.025, crack_dist(q * 2.3 + 7.0));
	crack = max(crack, fine * 0.55);
	// They spread from the middle outward.
	float front = charge * 1.2;
	crack *= 1.0 - smoothstep(front - 0.2, front, r + (noise(p * 5.0 + seed) - 0.5) * 0.2);
	float beat = 0.78 + 0.22 * sin(TIME * mix(5.0, 14.0, charge));
	// A broken rim of glowing soil at the edge.
	float ang = atan(p.y, p.x);
	float edge = r + (noise(vec2(ang * 5.0, seed)) - 0.5) * 0.05;   // an uneven edge, not a drawn circle
	float rim = smoothstep(0.89, 0.945, edge) * (1.0 - smoothstep(0.955, 0.985, edge));
	rim *= 0.6 + 0.4 * noise(vec2(ang * 11.0, seed + 3.0));
	// The ground inside darkens, most in the middle.
	float shade = (0.18 + 0.22 * charge) * (1.0 - smoothstep(0.3, 1.0, r) * 0.6);
	vec3 ember = mix(vec3(0.85, 0.16, 0.04), vec3(1.0, 0.45, 0.12), crack * beat);
	float glow = max(crack * beat, rim * (0.7 + 0.3 * beat));
	ALBEDO = mix(vec3(0.05, 0.03, 0.02), ember * 1.3, clamp(glow * 1.4, 0.0, 1.0));
	ALPHA = clamp(max(shade, glow), 0.0, 1.0);
}
"""
static var ring_shader: Shader
var ring_fx: CPUParticles3D       # wisps of dirt lifting off the rim
var ring_grit: CPUParticles3D     # grit hopping on the ground along the rim
var ring_was_shown := false
var ring_point := Vector3.ZERO
var ring_radius := 1.0
var ring_tween: Tween

func set_ring(point: Vector3, radius: float, shown: bool) -> void:
	if ring == null:
		if ring_shader == null:
			ring_shader = Shader.new()
			ring_shader.code = RING_SHADER
		ring = MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(2.0, 2.0)
		var mat := ShaderMaterial.new()
		mat.shader = ring_shader
		mat.set_shader_parameter("seed", randf() * 20.0)
		ring.material_override = mat
		ring.mesh = pm
		ring.top_level = true
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		var soil := Color(0.5, 0.42, 0.33)
		ring_fx = Effects.make(26, 1.1, 0.9, false,
			[Color(soil.r, soil.g, soil.b, 0.0), Color(soil.r, soil.g, soil.b, 0.4), Color(soil.r, soil.g, soil.b, 0.0)], [0.5, 1.0, 1.5])
		(ring_fx.mesh as QuadMesh).material = Effects.wisp_material(Color(1, 1, 1, 1), 1.0, 0.06, 0.3, Vector2(0.15, 0.9))
		ring_fx.top_level = true
		ring_fx.emitting = false
		ring_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		ring_fx.emission_ring_axis = Vector3.UP
		ring_fx.emission_ring_height = 0.1
		ring_fx.direction = Vector3.UP
		ring_fx.spread = 15.0
		ring_fx.initial_velocity_min = 0.4
		ring_fx.initial_velocity_max = 1.2
		ring_fx.damping_min = 1.0
		ring_fx.damping_max = 2.0
		ring_fx.gravity = Vector3(0, 0.2, 0)
		add_child(ring_fx)
		ring_grit = CPUParticles3D.new()
		ring_grit.amount = 40
		ring_grit.lifetime = 0.45
		ring_grit.local_coords = false
		var bit := BoxMesh.new()
		bit.size = Vector3(0.07, 0.06, 0.08)
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color(0.32, 0.26, 0.2)
		bm.roughness = 1.0
		bit.material = bm
		ring_grit.mesh = bit
		ring_grit.top_level = true
		ring_grit.emitting = false
		ring_grit.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		ring_grit.emission_ring_axis = Vector3.UP
		ring_grit.emission_ring_height = 0.05
		ring_grit.direction = Vector3.UP
		ring_grit.spread = 20.0
		ring_grit.initial_velocity_min = 1.2
		ring_grit.initial_velocity_max = 2.6
		ring_grit.gravity = Vector3(0, -20.0, 0)
		ring_grit.angular_velocity_min = -300.0
		ring_grit.angular_velocity_max = 300.0
		ring_grit.scale_amount_min = 0.6
		ring_grit.scale_amount_max = 1.4
		ring_grit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring_grit)
	if ring_was_shown and not shown and ring_radius > 2.0:
		Effects.shockwave(get_parent(), ring_point, ring_radius)
	var mat := ring.material_override as ShaderMaterial
	if shown and not ring_was_shown:
		# Newly shown: the cracks start in the middle and spread out over the next second or so.
		mat.set_shader_parameter("seed", randf() * 20.0)
		mat.set_shader_parameter("charge", 0.0)
		if ring_tween != null:
			ring_tween.kill()
		ring_tween = ring.create_tween()
		ring_tween.tween_property(mat, "shader_parameter/charge", 1.0, 1.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	ring_was_shown = shown
	ring.visible = shown
	ring_fx.emitting = shown
	ring_grit.emitting = shown
	if shown:
		ring_point = point
		ring_radius = radius
		ring.global_position = point + Vector3(0, 0.25, 0)
		ring.scale = Vector3(radius, 1.0, radius)
		mat.set_shader_parameter("radius_world", radius)
		for fx in [ring_fx, ring_grit]:
			(fx as CPUParticles3D).global_position = point + Vector3(0, 0.3, 0)
			(fx as CPUParticles3D).emission_ring_radius = radius * 0.97
			(fx as CPUParticles3D).emission_ring_inner_radius = radius * 0.85

# Gives a boss its own colors so it is easy to tell from the normal creature: every material
# shifts around the color wheel, gets brighter, and gains a faint glowing rim.
func tint_boss(node: Node, hue_shift: float, done: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var old := mi.material_override as StandardMaterial3D
		if old != null:
			if not done.has(old):
				var mat := old.duplicate() as StandardMaterial3D
				var c := old.albedo_color
				mat.albedo_color = Color.from_hsv(fposmod(c.h + hue_shift, 1.0), minf(1.0, c.s * 1.1 + 0.1), clampf(c.v * 1.5 + 0.12, 0.0, 1.0), c.a)
				if old.emission_enabled:
					var e := old.emission
					mat.emission = Color.from_hsv(fposmod(e.h + hue_shift, 1.0), e.s, e.v)
				mat.rim_enabled = true
				mat.rim = 0.5
				mat.rim_tint = 0.4
				done[old] = mat
			mi.material_override = done[old]
	for ch in node.get_children():
		tint_boss(ch, hue_shift, done)

# What this creature drops when it dies ("" for nothing).
func loot_kind() -> String:
	return ""

# ---------- Colony raids ----------
# A raider (sent by raids.gd) follows a path down the breach tunnel to your queen and bites her.
# When you come close it turns on you with its own fighting moves, and goes back to the raid once
# you are far enough away. raid_step runs before the creature's own thinking; when it returns false,
# the creature thinks as usual that frame.

const RAID_FIGHT_RANGE := 8.0      # turns on an ant this close that it can see
const RAID_DISENGAGE := 15.0       # and goes back to the raid once you are this far away
const RAID_BITE_INTERVAL := 1.2
const RAID_QUEEN_REACH := 3.4      # measured to the queen's middle, she is big
var raid_path: Array = []          # points from the tunnel mouth to the queen. Empty when not raiding.
var raid_index := 0
var raid_queen: Node3D = null
var raid_damage := 3.0             # damage per bite on the queen
var raid_speed := 4.5
var raid_fighting := false
var raid_bite_cd := 0.0

func is_raider() -> bool:
	return not raid_path.is_empty()

func raid_step(delta: float, dist: float) -> bool:
	if raid_path.is_empty():
		return false
	raid_bite_cd -= delta
	if raid_fighting:
		if dist > RAID_DISENGAGE or ant_hidden():
			raid_fighting = false
		else:
			return false   # still fighting you
	elif dist < RAID_FIGHT_RANGE and bool(call("can_see_ant")):
		raid_fighting = true
		return false
	if not is_instance_valid(raid_queen):
		return true   # the queen is gone: it waits until raids.gd sends it away
	var qp := raid_queen.global_position
	if global_position.distance_to(qp) < RAID_QUEEN_REACH + body_radius * size:
		call("face", qp - global_position)
		if raid_bite_cd <= 0.0:
			raid_bite_cd = RAID_BITE_INTERVAL
			raid_queen.call("take_damage", raid_damage * damage_mult)
		return true
	# Knocked off the path (by a fight or a trap): pick it up again at the nearest point.
	var cur: Vector3 = raid_path[raid_index]
	if flat_dist(cur) > 6.0 or absf(cur.y - global_position.y) > 6.0:
		raid_index = nearest_raid_point()
		cur = raid_path[raid_index]
	if flat_dist(cur) < 1.8 and raid_index < raid_path.size() - 1:
		raid_index += 1
		cur = raid_path[raid_index]
	call("walk_toward", cur, raid_speed, delta)
	return true

func flat_dist(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()

func nearest_raid_point() -> int:
	var best := 0
	var best_d := INF
	for i in raid_path.size():
		var d := global_position.distance_to(raid_path[i] as Vector3)
		if d < best_d:
			best_d = d
			best = i
	return best

# ---------- Spreading out ----------
# Without this, a group of the same creature all take the exact same path in a single file.
# Each one gets its own sway, its own speed, and is nudged away from its neighbours.

const SEP_RADIUS := 3.0
var path_phase := randf() * TAU
var path_weave := randf_range(0.05, 0.13)    # how far (radians) its path drifts to each side: a gentle meander, not a zigzag
var path_speed := randf_range(0.88, 1.12)    # its own speed, a little faster or slower
var path_clock := 0.0
var sep_vec := Vector3.ZERO
var sep_timer := randf() * 0.2
var solid := true            # false for flyers: they pass through others
var body_radius := 0.8       # how much room its body takes on the ground (times size)
var reach_radius := 0.0      # how far its legs or body stick out to the side, for steering around trees and rocks (0 = same as body_radius)
var neighbours: Array = []   # solid creatures close by, refreshed a few times a second

# Creatures cannot walk through each other. Each frame, anything overlapping is pushed apart
# along the ground. The queen never moves, so others are pushed around her instead.
func push_apart(delta: float) -> void:
	if not solid:
		return
	sep_timer -= delta
	if sep_timer <= 0.0:
		sep_timer = 0.2
		neighbours.clear()
		sep_vec = Vector3.ZERO
		for c in Registry.nearby("creatures", global_position, 8.0 * size):
			var o := c as Creature
			if o == self or not o.solid:
				continue
			var off := global_position - o.global_position
			var d := off.length()
			if d > 8.0 * maxf(size, o.size):
				continue
			neighbours.append(o)
			if o.get_script() == get_script() and d < SEP_RADIUS * size and d > 0.01:
				sep_vec += off / d * (1.0 - d / (SEP_RADIUS * size))
	for o in neighbours:
		if not is_instance_valid(o):
			continue
		var oc := o as Creature
		var off := global_position - oc.global_position
		if absf(off.y) > 3.0 * maxf(size, oc.size):
			continue
		off.y = 0.0
		var d := off.length()
		var need := body_radius * size + oc.body_radius * oc.size
		if d >= need:
			continue
		var dir := off / d if d > 0.01 else Vector3(randf() - 0.5, 0, randf() - 0.5).normalized()
		var share := 1.0 if oc is TermiteQueen else 0.5
		var to := global_position + dir * (need - d) * share
		if room_along(to):   # never shoved through earth in a crowded tunnel
			global_position = to

# Eases the surface normal toward a new one without the error Godot's slerp throws when the two are almost the same
# or exactly opposite (its axis then fails to normalise).
static func safe_up(cur: Vector3, target: Vector3, t: float) -> Vector3:
	var r := cur.lerp(target.normalized(), t)
	return r.normalized() if r.length() > 0.001 else target.normalized()

# Takes the direction a creature wants to walk (along the ground, length 1) and returns the one
# it should use. dist_left is how far the goal is, speed is how fast it is moving.
# Steering memory, so it does not dither: once it starts going round an obstacle on one side it keeps to
# that side for a moment, and a wander goal it cannot get closer to is given up.
var avoid_side := 1.0
var avoid_hold := 0.0
var goal_best := INF
var goal_clock := 0.0

# Picks a way past obstacles: straight on if clear, else turning, preferring the side it already chose.
func steer_clear(flat: Vector3, step: float, delta: float) -> Vector3:
	avoid_hold -= delta
	var s := avoid_side
	for turn in [0.0, 0.9 * s, 1.6 * s, -0.9 * s, -1.6 * s]:
		var d := flat.rotated(up, turn)
		if not call("blocked", d, step + 1.0):
			if turn != 0.0 and avoid_hold <= 0.0:
				avoid_side = signf(turn)
			if turn != 0.0:
				avoid_hold = 0.8
			return d
	for turn in [0.0, 0.9 * s, -0.9 * s]:
		var d2 := flat.rotated(up, turn)
		if not call("blocked", d2, step + 0.5, true):
			return d2
	return Vector3.ZERO

# How fast to go given how far it still has to turn: it slows for sharp turns, so it never circles
# round a goal it keeps overshooting.
func turn_slow(fwd: Vector3, want: Vector3) -> float:
	return clampf(0.3 + 0.7 * fwd.dot(want), 0.3, 1.0)

# Wandering: true when this goal should be dropped because it is not getting any closer.
var goal_for := Vector3(INF, INF, INF)
func goal_stuck(goal: Vector3, dist: float, delta: float) -> bool:
	if goal != goal_for:
		goal_for = goal
		reset_goal()
	goal_clock += delta
	if dist < goal_best - 0.5:
		goal_best = dist
		goal_clock = 0.0
	return goal_clock > 2.5

func reset_goal() -> void:
	goal_best = INF
	goal_clock = 0.0

func spread(dir: Vector3, dist_left: float, speed: float, delta: float) -> Vector3:
	path_clock += delta
	var upv := Vector3.UP
	var u = get("up")
	if u is Vector3:
		upv = u
	var out := dir
	if dist_left > 6.0 and speed < 9.0:
		out = out.rotated(upv, sin(path_clock * 0.3 + path_phase) * path_weave)   # meanders a little while far from the goal
	out += (sep_vec - upv * sep_vec.dot(upv)) * 1.2
	out -= upv * out.dot(upv)
	if out.length() < 0.01:
		return dir
	return out.normalized()

# ---------- Staying out of trees and rocks ----------
# Steering turns a creature away from obstacles ahead, but a wide body (a boss spider's legs) can
# still clip something at its side. So each frame, rays are cast out around it and it is pushed
# away from anything inside its reach. Only big or wide creatures bother.

func keep_clear_of_obstacles(delta: float) -> void:
	var r := reach_radius * size if reach_radius > 0.0 else 0.0
	if r < 1.0 or bool(get("ghost")) or climbing:
		return
	var upv := up
	var from := global_position + upv * (0.9 * maxf(size, 1.0))
	var push := Vector3.ZERO
	for k in 8:
		var a := float(k) / 8.0 * TAU
		var dir := Vector3(cos(a), 0, sin(a))
		var hit: Dictionary = call("cast", from, from + dir * r)
		if hit.is_empty():
			continue
		var n: Vector3 = hit["normal"]
		if n.dot(upv) > 0.55:
			continue   # ground or a gentle slope, not an obstacle
		if climb_ok and is_tree(hit):
			continue   # it is about to climb this trunk
		if is_ground(hit) or squeeze_time > 0.0:
			continue   # the sides of a ditch or a squeeze: it walks along them, not bounced off them
		var d := from.distance_to(hit["position"] as Vector3)
		push -= dir * (r - d)
	if push.length() > 0.001:
		global_position += push * minf(1.0, 6.0 * delta)

# ---------- Fire ----------
# Animals fear fire. Near one they drop what they are doing and run away from it, and the one that
# is actually standing in the flames jerks and shudders in pain. Bosses are too big to be scared.

const FIRE_FEAR := 6.0          # how close a fire has to be to scare it
const FIRE_RUN_SPEED := 7.0
const FIRE_PAIN_TIME := 0.35
var scorch := 0.0               # >0 while it is being burned: it shudders
var fear_time := 0.0            # keeps running a moment after it is clear of the flames
var fear_from := Vector3.ZERO

# Fire.gd calls this every frame it burns the creature.
func scorched() -> void:
	scorch = FIRE_PAIN_TIME

func nearest_fire() -> Node3D:
	var best: Node3D = null
	var best_d := FIRE_FEAR + body_radius * size
	for f in Registry.nearby("fires", global_position, FIRE_FEAR + body_radius * size):
		if not is_instance_valid(f):
			continue
		var fire := f as Fire
		if fire == null or fire.out:
			continue
		var d := fire.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = fire
	# A lit campfire keeps everything well away (campfire.gd).
	for c in Registry.nearby("campfires", global_position, Campfire.FEAR + body_radius * size):
		if not is_instance_valid(c):
			continue
		var cf := c as Campfire
		if cf == null or not cf.lit():
			continue
		var d2 := cf.global_position.distance_to(global_position)
		if d2 < Campfire.FEAR + body_radius * size and d2 - Campfire.FEAR < best_d - FIRE_FEAR:
			best = cf
	return best

# True while the ant is hiding in a bush and this creature is too far away to find it (see hiding.gd).
func ant_hidden() -> bool:
	return ant != null and ant.hidden and global_position.distance_to(ant.global_position) > Hiding.REVEAL_DIST

# Returns true while it is running from a fire (its normal thinking is skipped that frame).
func fire_react(delta: float) -> bool:
	scorch = maxf(0.0, scorch - delta)
	fear_time -= delta
	if is_boss or climbing or bool(get("ghost")) or not active:
		return false
	var fire := nearest_fire()
	if fire != null:
		fear_from = fire.global_position
		fear_time = 0.8
	if fear_time <= 0.0:
		return false
	var away := global_position - fear_from
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3(randf() - 0.5, 0.0, randf() - 0.5)
	call("walk_toward", global_position + away.normalized() * 10.0, FIRE_RUN_SPEED, delta)
	return true

# Shudder while burning. Runs after the ground logic sets the body's tilt each frame.
func apply_pain() -> void:
	if flinch > 0.01:
		# Jerks back from the blow: the front rears up, it twists to one side, and it shudders.
		var e := Vector3(0.5 * flinch, 0.0, 0.22 * flinch * flinch_side)
		e += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 0.12 * flinch
		global_transform.basis = global_transform.basis * Basis.from_euler(e)
	if scorch <= 0.0:
		return
	var k := scorch / FIRE_PAIN_TIME
	var shake := Basis.from_euler(Vector3(randf_range(-1.0, 1.0) * 0.3 * k, 0.0, randf_range(-1.0, 1.0) * 0.3 * k))
	global_transform.basis = global_transform.basis * shake

# ---------- Climbing trees ----------
# Beetles, spiders and termites can climb trunks when they are hunting you and you are up high.
# Centipedes and worms cannot (they set can_climb to false). While climbing, "up" points away from
# the trunk, so walking "forward along the ground" becomes walking up or down the bark.

var water_slow := 1.0           # 1 on dry ground, less when wading or swimming
var floating := false           # on the water surface, paddling

# Water. Wading slows a creature down. Where the water is deeper than its body it floats on the surface,
# bobbing and paddling along, instead of walking on the lake bed. Returns true while it floats.
func water_float(delta: float) -> bool:
	water_slow = 1.0
	if ant == null or not ant.water_surface.is_valid():
		floating = false
		return false
	var surf: float = ant.water_surface.call(global_position + Vector3.UP * 0.05)
	if surf < -1.0e8:
		floating = false
		return false
	var body := 0.5 * maxf(size, 1.0)
	var depth := surf - global_position.y
	water_slow = 0.6
	if depth < body and not floating:
		return false   # only wading: it still walks on the ground
	floating = true
	water_slow = 0.45
	fall_speed = 0.0
	var bob := sin(Time.get_ticks_msec() * 0.003 + global_position.x) * 0.04
	var target := surf - 0.3 * body + bob
	global_position.y = lerpf(global_position.y, target, minf(1.0, 6.0 * delta))
	up = Creature.safe_up(up, Vector3.UP, minf(1.0, 4.0 * delta))
	var f := forward - up * forward.dot(up)
	if f.length() < 0.01:
		f = Vector3.FORWARD
	global_transform.basis = Basis.looking_at(f.normalized(), up)
	# Back on its feet once the ground comes up to meet it.
	var g: float = ground_at.call(global_position.x, global_position.z) if ground_at.is_valid() else -INF
	if g > surf - body * 0.8:
		floating = false
	return true

# Spiders, beetles, centipedes and termites keep out of deep water: they stop at the edge (so
# swimming away is a real escape) and go round lakes and rivers. One that ends up in the water
# anyway (knocked in, or the ground dug out under it) paddles toward the shore and nowhere else.

# How deep the water is over the ground at (x, z), or 0 where it is dry.
func water_depth_at(x: float, z: float) -> float:
	if ant == null or not ant.water_surface.is_valid() or not ground_at.is_valid():
		return 0.0
	var g: float = ground_at.call(x, z)
	var surf: float = ant.water_surface.call(Vector3(x, g + 0.05, z))
	if surf < -1.0e8:
		return 0.0
	return maxf(0.0, surf - g)

# True if walking this way would take it into water deeper than it can wade.
func water_blocks(dir: Vector3, length: float) -> bool:
	if not ground_at.is_valid():
		return false
	if global_position.y < float(ground_at.call(global_position.x, global_position.z)) - 2.0:
		return false   # down in a tunnel: the water above does not matter
	var p := global_position + dir * length
	var deep := water_depth_at(p.x, p.z)
	if floating:
		return deep > water_depth_at(global_position.x, global_position.z) + 0.05   # only toward shallower water
	return deep > 0.5 * maxf(size, 1.0)

# A wander spot on dry ground near home (a few tries, then home itself).
func dry_spot(near: Vector3, r_min: float, r_max: float) -> Vector3:
	for i in 6:
		var a := randf() * TAU
		var r := randf_range(r_min, r_max)
		var p := near + Vector3(cos(a) * r, 0, sin(a) * r)
		if water_depth_at(p.x, p.z) < 0.3:
			return p
	return near

var up := Vector3.UP
var forward := Vector3.FORWARD
var fall_speed := 0.0
var can_climb := true
var climbing := false        # currently on a trunk (or, for a wall climber, any wall or ceiling)
var climb_ok := false        # this frame trunks count as walkable instead of as walls
# A wall climber (termites) climbs any surface the way the ant does, not just tree trunks: walls, the sides and roofs
# of tunnels and chambers, rocks. When you are above it and it is after you, it heads for the nearest wall, goes up
# it, over onto the ceiling if that is where you are, and comes back down when it has nothing to chase up there.
var wall_climber := false
var wall_aim := Vector3.INF       # the wall it is heading for to start a climb
var wall_aim_time := 0.0

# Trees carry a "climbable" tag (set where they are built in content.gd).
# Banks of earth (the sides of a ditch, a dug trench, a steep little rise): bugs scramble up these
# instead of treating them as walls, as long as the bank is not taller than they can climb. Rock,
# trees and overhangs (a tunnel roof) still block.
func is_ground(hit: Dictionary) -> bool:
	var c = hit.get("collider")
	return is_instance_valid(c) and c is Node and (c as Node).has_meta("ground")

func bank_ok(hit: Dictionary, dir: Vector3) -> bool:
	if not is_ground(hit):
		return false
	var n: Vector3 = hit["normal"]
	if n.dot(up) < -0.15:
		return false   # an overhang
	var tall := 2.6 * maxf(size, 1.0)   # how high a bank it will climb
	var top: Vector3 = (hit["position"] as Vector3) + up * tall - dir * 0.3
	var over: Dictionary = call("cast", global_position + up * tall, top + dir * 1.2)
	return over.is_empty() or (over["normal"] as Vector3).dot(up) >= 0.55

# Unsticking: if it keeps trying to walk but goes nowhere, it squeezes through for a moment, judging
# gaps by its body alone (not its wide legs) and ignoring the push off nearby walls.
var squeeze_time := 0.0
var stuck_from := Vector3.ZERO
var stuck_clock := 0.0
func watch_stuck(delta: float) -> void:
	squeeze_time -= delta
	stuck_clock += delta
	if stuck_clock >= 1.2:
		if global_position.distance_to(stuck_from) < 0.4 * maxf(size, 1.0):
			squeeze_time = 2.0
		stuck_from = global_position
		stuck_clock = 0.0

func is_tree(hit: Dictionary) -> bool:
	var c = hit.get("collider")
	if not (is_instance_valid(c) and c is Node):
		return false
	if wall_climber:
		return true   # any solid surface will do
	return (c as Node).has_meta("climbable")

# Called at the start of walk_toward. Decides whether trunks are walkable this frame and, when
# already up a tree with nothing to chase, turns the goal into "go back down".
func plan_climb(point: Vector3) -> Vector3:
	climb_ok = false
	if not can_climb or ant == null:
		return point
	var chasing := point.distance_to(ant.global_position) < (6.0 if wall_climber else 3.0)
	var ant_y := ant.global_position.y
	if climbing:
		climb_ok = true
		if wall_climber and up.y < 0.2 and (not chasing or ant_y < global_position.y - 2.0):
			climbing = false   # on a ceiling with nothing up here to chase, or you are below: it lets go and drops
			return point
		if wall_climber and chasing:
			return ant.global_position   # on the wall or the ceiling: straight for you, whichever way that is
		if chasing and ant_y > global_position.y - 1.5:
			return point   # you are level with it or higher: keep going toward you
		return global_position + Vector3.DOWN * 8.0
	if chasing and ant_y > global_position.y + 2.5:
		climb_ok = true
		if wall_climber:
			var flat := Vector2(ant.global_position.x - global_position.x, ant.global_position.z - global_position.z)
			if flat.length() < 3.0 or (wall_aim != Vector3.INF and flat.length() < 9.0):
				return nearest_wall()   # you are overhead: it makes for a wall to go up (and keeps to it once chosen)
			return ant.global_position
	wall_aim = Vector3.INF
	return point

# The nearest wall round it (for a wall climber to go up), looked for every so often; where it is now if none.
func nearest_wall() -> Vector3:
	var now := Time.get_ticks_msec() * 0.001
	if wall_aim != Vector3.INF and now - wall_aim_time < 1.5:
		return wall_aim
	wall_aim_time = now
	var from := global_position + Vector3.UP * (0.8 * maxf(size, 1.0))
	var best := INF
	wall_aim = global_position + forward * 4.0
	for k in 12:
		var a := TAU * float(k) / 12.0
		var hit: Dictionary = call("cast", from, from + Vector3(cos(a), 0.0, sin(a)) * 16.0)
		if hit.is_empty() or (hit["normal"] as Vector3).y > 0.5:
			continue
		var d := from.distance_to(hit["position"])
		if d < best:
			best = d
			wall_aim = hit["position"]
	return wall_aim

# Steps onto a trunk when one is right in front and we want to go up it.
func try_mount() -> void:
	if not climb_ok or climbing:
		return
	var r := body_radius * size
	var from := global_position + up * (0.8 * maxf(size, 1.0))
	var hit: Dictionary = call("cast", from, from + forward * (r + 0.8))
	if hit.is_empty() or not is_tree(hit):
		return
	climbing = true
	up = (hit["normal"] as Vector3).normalized()
	global_position = hit["position"]
	cur_speed = 0.0

# Holds the body against the surface it is on: a wall ahead (inside corner), the surface beneath,
# or the edge it is walking around (outside corner). Lets go when there is nothing to hold, and
# stops climbing once it is back on flat ground or on top.
func climb_stick(delta: float) -> void:
	var r := body_radius * size
	var from := global_position + up * (0.8 * maxf(size, 1.0))
	var hit: Dictionary = call("cast", from, from + forward * (r + 0.6))
	if hit.is_empty():
		hit = call("cast", global_position + up * 1.2, global_position - up * 2.0)
	if hit.is_empty():
		var o := global_position + forward * 0.9 - up * 0.9
		hit = call("cast", o, o - forward * 1.5)
	if hit.is_empty():
		climbing = false   # nothing to hold: it falls
		return
	var n: Vector3 = hit["normal"]
	fall_speed = 0.0
	up = Creature.safe_up(up, n, minf(1.0, 10.0 * delta))
	global_position = global_position.lerp(hit["position"], minf(1.0, 18.0 * delta))
	if n.y > 0.8:
		climbing = false   # back on flat ground (or the top): the normal ground logic takes over
		return
	var f := forward - up * forward.dot(up)
	if f.length() < 0.01:
		f = up.cross(Vector3.RIGHT)
		if f.length() < 0.01:
			f = Vector3.FORWARD
	global_transform.basis = Basis.looking_at(f.normalized(), up)

# ---------- Smooth movement ----------
# Creatures speed up and slow down instead of snapping to full speed, and keep gliding a moment
# after they stop. walk_toward sets cur_speed; ease_stop runs on frames when nothing moved them.

var cur_speed := 0.0
var last_dir := Vector3.ZERO

func ease_stop(delta: float) -> void:
	if moving_now():
		return
	if cur_speed <= 0.05:
		cur_speed = 0.0
		return
	cur_speed = move_toward(cur_speed, 0.0, maxf(cur_speed, 4.0) * 4.0 * delta)
	var to := global_position + last_dir * cur_speed * delta
	if call("blocked", last_dir, cur_speed * delta + 0.5, true) or not room_along(to):
		cur_speed = 0.0
		return
	global_position = to
	if cur_speed > 0.8:
		set("moving", true)   # legs keep going while it glides to a stop

func moving_now() -> bool:
	return bool(get("moving"))

# ---------- Segmented bodies ----------
# Long bodies (centipede, worm) follow the exact path the head took, like a snake, instead of
# swinging out as a rigid line. That keeps the tail out of trees the head went around.

var uses_trail := false
var trail: Array = []        # where the head has been, newest first

func update_trail() -> void:
	var fwd := Vector3.FORWARD
	var f = get("forward")
	if f is Vector3:
		fwd = f
	if trail.is_empty():
		for k in 80:
			trail.append(global_position - fwd * (float(k) * 0.3))
		return
	if global_position.distance_to(trail[0]) > 0.3:
		trail.push_front(global_position)
		if trail.size() > 300:
			trail.resize(300)

# Places each segment (a dictionary with "node" and "z") on the trail, the right distance behind the head.
func follow_trail(body: Node3D, segs: Array, head_z: float, lift: float) -> void:
	var pts: Array = [global_position]
	pts.append_array(trail)
	var d := 0.0
	var k := 0
	var prev_local := body.to_local(global_position) + Vector3(0, lift, 0)
	for i in segs.size():
		var s: Dictionary = segs[i]
		var want := (float(s["z"]) - head_z) * size
		var seg_len := 0.0
		while k < pts.size() - 1:
			seg_len = (pts[k] as Vector3).distance_to(pts[k + 1])
			if d + seg_len >= want:
				break
			d += seg_len
			k += 1
		var p: Vector3 = pts[pts.size() - 1]
		if k < pts.size() - 1:
			p = (pts[k] as Vector3).lerp(pts[k + 1], (want - d) / maxf(seg_len, 0.0001))
		var local := body.to_local(p) + Vector3(0, lift, 0)
		var node: Node3D = s["node"]
		node.position = local
		var dir := prev_local - local
		if Vector2(dir.x, dir.z).length() > 0.01:
			node.rotation.y = atan2(-dir.x, -dir.z)
		prev_local = local
