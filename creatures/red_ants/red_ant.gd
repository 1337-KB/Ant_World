class_name RedAnt
extends Crawler

# A rival red ant (managers/rival.gd runs their colony). Same build as your own ant (ant_model.gd),
# but a rust-red head and chest over a near-black gaster, like a wood ant.
#   Workers walk out from the nest to find sugar lying on the ground, carry it back through the
#   doorway and add it to the colony's stores. They bite anything that comes close.
#   Soldiers (big heads, heavy jaws) guard the nest. They chase ants that come near it, and every
#   soldier near an alarm (a red ant being hurt) comes running.
# The same ants also come to you: thieves are workers that walk to your stores, take sugar and
# carry it home, and raiders are soldiers in a night raid (managers/raids.gd).
# When the queen dies, the ones left lose their purpose and soon fade away.

enum Role { WORKER, SOLDIER }
enum State { FORAGE, FETCH, HAUL, GUARD, FIGHT, RETURN, STEAL, ESCAPE, ROUTE }

const MODEL_SCALE := 0.65         # the same size as your ant
const SOLDIER_SCALE := 0.78
const WORKER_HP := 35.0
const SOLDIER_HP := 85.0
const WORKER_BITE := 4.0
const SOLDIER_BITE := 7.0
const BITE_INTERVAL := 1.1
const ATTACK_RANGE := 1.6
const WORKER_SPEED := 3.6
const CARRY_SPEED := 3.3
const CHASE_SPEED := 5.3          # a little slower than a walking ant (6): you can always back off
const WARDEN_CHASE := 6.3         # the Rufa Warden keeps up with a walking ant: you have to fight her, or sprint
# The Rufa Warden (rival.gd spawns her with make_boss) fights in her own way:
#   - she rears up before every blow (WARDEN_WINDUP), and the HUD shows the dodge prompt (dodge_countdown); dash
#     out of reach or sideways in time and it misses, stay and it lands hard (WARDEN_STRIKE);
#   - from range she throws stones at you (combat/warden_rock.gd), aimed at where you are heading;
#   - at half health she calls her guard: WARDEN_GUARDS soldiers come up out of the royal chamber, once.
const WARDEN_WINDUP := 0.8
const WARDEN_DODGE_CUE := 0.35    # the prompt turns red with this long left: dodge now
const WARDEN_STRIKE := 26.0
const WARDEN_REACH := 3.6
const WARDEN_STRIKE_GAP := 1.5    # rest after a blow before she can rear again
const WARDEN_THROW_RANGE := Vector2(7.0, 32.0)
const WARDEN_THROW_GAP := Vector2(3.5, 5.5)
const WARDEN_GUARDS := 4
const SOLDIER_SIGHT := 16.0
const WORKER_SIGHT := 5.0         # workers only turn on you when you come right up to them
const CONTACT := 2.4              # this close, any red ant bites
const NEST_LEASH := 70.0          # soldiers give up a chase this far from the nest
const FORAGE_RANGE := 110.0
const ESCAPE_FAR := 95.0          # a thief this far from you gets home with what it took

const RED := Color(0.38, 0.1, 0.045)
const RED_CHEST := Color(0.44, 0.12, 0.05)
const DARK := Color(0.11, 0.05, 0.035)

var rival                          # the colony (managers/rival.gd)
var role := Role.WORKER
var state := State.FORAGE
var thief := false
var carrying := 0                  # sugar held in the jaws
var fetch_node: Pickup
var steal_from: Node3D             # a box or barrel of yours, for a thief
var escape_to := Vector3.ZERO
var haul_stage := 0
var route: Array = []              # points to walk through, in order (the nest's tunnels: rival.gd)
var route_i := 0
var after_route := State.FORAGE
var start_route: Array = []        # set before spawning: walk this first (a newly laid ant leaving the nest)
var search_cd := 0.0
var bite_cd := 0.0
var give_up := 0.0
var back_to := State.FORAGE
var fade_after := -1.0
var model: AntModel
var carry_mesh: MeshInstance3D
var last_pos := Vector3.ZERO
var last_yaw := 0.0
var windup := -1.0                 # the Warden: seconds until her blow lands (-1: not rearing)
var strike_cd := 0.0
var throw_cd := 2.5
var called_guards := false
var rear := 0.0                    # how far she is reared up, for the pose

func _ready() -> void:
	max_health = SOLDIER_HP if role == Role.SOLDIER else WORKER_HP
	body_radius = 0.45 if role == Role.SOLDIER else 0.38
	bar_height = 1.1
	wander_speed = 2.4 if role == Role.SOLDIER else 3.0
	state = State.GUARD if role == Role.SOLDIER else State.FORAGE
	if thief:
		state = State.STEAL
	super()
	if not start_route.is_empty():
		go_route(start_route, State.FORAGE, true)

## Walk a route through the nest, then carry on as `after`. Deposit is a pseudo state: HAUL.
func go_route(r: Array, after: State, from_nearest: bool = false) -> void:
	route = r
	route_i = nearest_route_point() if from_nearest else 0
	after_route = after
	state = State.ROUTE

func nearest_route_point() -> int:
	var best := 0
	var best_d := INF
	for i in route.size():
		var q: Vector3 = route[i]
		# Points on its own level count as nearer: one just under its feet may be in a tunnel it cannot reach from here.
		var d := flat_dist(q) + 3.0 * absf(q.y - global_position.y)
		if d < best_d:
			best_d = d
			best = i
	return best

# One step along the route. True once it is done.
func follow_route(delta: float, speed: float) -> bool:
	if route_i >= route.size():
		return true
	var cur: Vector3 = route[route_i]
	if global_position.distance_to(cur) > 12.0:
		route_i = nearest_route_point()   # knocked off it (a fight): pick it up again where it is closest
		cur = route[route_i]
	if global_position.distance_to(cur) < 2.0:
		route_i += 1
		if route_i >= route.size():
			return true
		cur = route[route_i]
	if goal_stuck(cur, global_position.distance_to(cur), delta):
		route_i = maxi(0, route_i - 1)   # cannot get to it from here: go back a point and come at it again
		reset_goal()
		cur = route[route_i]
	if route_i == 0 and nest_ok():
		walk_toward(round_dome(cur), speed, delta)   # coming from outside: round the dome to the doorway
	else:
		walk_toward(cur, speed, delta)
	return false

func loot_kind() -> String:
	return ""   # rival.gd drops what it carried, and its share of the reward

func build_model() -> void:
	body_root = Node3D.new()
	add_child(body_root)
	var sc := SOLDIER_SCALE if role == Role.SOLDIER else MODEL_SCALE
	model = AntModel.new()
	model.caste = AntModel.SOLDIER if role == Role.SOLDIER else AntModel.WORKER
	model.scale = Vector3.ONE * sc
	model.position = Vector3(0, 0.4 * sc, 0)
	body_root.add_child(model)   # builds itself now, so its materials exist
	paint(model, rival.sp() if rival != null and rival.has_method("sp") else {})
	carry_mesh = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.22, 0.2, 0.22)
	carry_mesh.mesh = bm
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.97, 0.95, 0.9)
	cm.roughness = 0.25
	carry_mesh.material_override = cm
	carry_mesh.position = Vector3(0, 0.32 * sc / MODEL_SCALE, -0.85 * sc / MODEL_SCALE)
	carry_mesh.rotation = Vector3(0.4, 0.6, 0.2)
	carry_mesh.visible = false
	body_root.add_child(carry_mesh)
	last_pos = global_position

## Rust red head, chest and legs, a near-black gaster (the forest's Rufa). Used for the queen too. `sp` is the colony's
## species (ant_species.gd): each kind of ant has its own colours.
static func paint(am: AntModel, sp: Dictionary = {}) -> void:
	var body: Color = sp.get("body", RED)
	var chest: Color = sp.get("chest", RED_CHEST)
	var dark_c: Color = sp.get("dark", DARK)
	am.body_mat.albedo_color = AntModel.tint(body)
	if am.head_mat != null:
		am.head_mat.albedo_color = AntModel.tint(body)
	am.thorax_mat.albedo_color = AntModel.tint(chest)
	if am.sleeve_mat != null:
		am.sleeve_mat.albedo_color = AntModel.tint(body.darkened(0.15))
	var dark := am.body_mat.duplicate() as StandardMaterial3D
	dark.albedo_color = AntModel.tint(dark_c)
	dark.clearcoat = 0.45
	if am.gaster_pivot != null:
		_dark(am.gaster_pivot, dark, am.body_mat)

static func _dark(n: Node, dark: Material, body: Material) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if mi.material_override == body or mi.material_override == null:
				mi.material_override = dark
		_dark(c, dark, body)

func set_carrying(n: int) -> void:
	carrying = n
	carry_mesh.visible = n > 0

func on_hurt() -> void:
	if rival != null:
		rival.alarm(global_position)
	fight()

func fight() -> void:
	if state == State.FIGHT or dead:
		return
	back_to = state
	state = State.FIGHT
	give_up = 0.0

func nest_ok() -> bool:
	return rival != null and rival.nest != null and is_instance_valid(rival.nest)

func think(delta: float, to_ant: Vector3, dist: float) -> void:
	bite_cd -= delta
	if rival != null and rival.dead and not thief and not is_raider():
		if fade_after < 0.0:
			fade_after = randf_range(10.0, 40.0)
		fade_after -= delta
		if fade_after <= 0.0:
			take_damage(9999.0)
			return
		wander(delta)
		return

	# Anything that walks right up to a red ant gets bitten. Soldiers also come for you on sight.
	if state != State.FIGHT and not ant_hidden():
		var sight := SOLDIER_SIGHT if role == Role.SOLDIER else WORKER_SIGHT
		if thief and state == State.ESCAPE:
			sight = 0.0   # a thief with sugar runs for it unless you catch it
		if dist < CONTACT or (dist < sight and can_see_ant() and leash_ok()):
			fight()

	match state:
		State.FIGHT:
			do_fight(delta, to_ant, dist)
		State.FORAGE:
			search_cd -= delta
			if search_cd <= 0.0:
				search_cd = 2.5
				fetch_node = find_sugar()
				if fetch_node != null:
					state = State.FETCH
			if state == State.FORAGE:
				wander(delta)
		State.FETCH:
			if not is_instance_valid(fetch_node):
				state = State.FORAGE
				search_cd = 0.0
			else:
				walk_toward(fetch_node.global_position, WORKER_SPEED, delta)
				if global_position.distance_to(fetch_node.global_position) < 1.6:
					if fetch_node.take(1) > 0:
						set_carrying(1)
						if nest_ok():
							go_route(rival.store_in, State.HAUL)
						else:
							state = State.FORAGE
					else:
						state = State.FORAGE
		State.HAUL:
			# Reached the store chamber with its load: add it to the pile and walk back up.
			if carrying > 0 and rival != null:
				rival.deliver(carrying)
			set_carrying(0)
			search_cd = 0.0
			go_route(rival.store_out, State.FORAGE)
		State.ROUTE:
			if follow_route(delta, CARRY_SPEED if carrying > 0 else WORKER_SPEED):
				state = after_route
		State.GUARD:
			wander(delta)
		State.RETURN:
			walk_toward(home, WORKER_SPEED + 1.0, delta)
			if global_position.distance_to(home) < 3.0:
				state = State.GUARD if role == Role.SOLDIER else State.FORAGE
				pick_target()
		State.STEAL:
			if not is_instance_valid(steal_from) or int((steal_from.get("stock") as Dictionary).get("sugar", 0)) <= 0:
				steal_from = rival.steal_target(global_position) if rival != null else null
				if steal_from == null:
					state = State.ESCAPE
					return
			walk_toward(steal_from.global_position, WORKER_SPEED + 0.6, delta)
			if flat_dist(steal_from.global_position) < 2.8:
				var stock: Dictionary = steal_from.get("stock")
				var took := mini(int(stock.get("sugar", 0)), 4)
				stock["sugar"] = int(stock.get("sugar", 0)) - took
				set_carrying(carrying + took)
				if took > 0 and rival != null:
					rival.stolen(took)
				state = State.ESCAPE
		State.ESCAPE:
			walk_toward(escape_to, WORKER_SPEED + 0.8, delta)
			if dist > ESCAPE_FAR or global_position.distance_to(escape_to) < 4.0:
				if rival != null:
					rival.thief_escaped(self)
				queue_free()

func leash_ok() -> bool:
	if is_raider() or thief or role == Role.WORKER:
		return true
	if not nest_ok():
		return true
	var c: Vector3 = rival.nest.center
	return Vector2(ant.global_position.x - c.x, ant.global_position.z - c.z).length() < NEST_LEASH

## For the HUD's dodge prompt (vital_arcs.gd): [seconds left, whole warning, cue, name], or empty.
func dodge_countdown() -> Array:
	if not is_boss or windup < 0.0 or dead:
		return []
	return [windup, WARDEN_WINDUP, WARDEN_DODGE_CUE, "WARDEN"]

func warden_fight(delta: float, to_ant: Vector3, dist: float) -> void:
	strike_cd -= delta
	throw_cd -= delta
	if not called_guards and health < max_health * 0.5:
		called_guards = true
		if rival != null and rival.has_method("call_guards"):
			rival.call_guards(global_position, WARDEN_GUARDS)
	var reach := WARDEN_REACH * maxf(size, 1.0) * 0.6
	if windup >= 0.0:
		# Rearing: she turns to follow you, then the blow lands where you are, if you are still there.
		face(to_ant)
		windup -= delta
		if windup <= 0.0:
			windup = -1.0
			strike_cd = WARDEN_STRIKE_GAP
			if dist < reach * 1.15:
				ant.take_damage(WARDEN_STRIKE * damage_mult / 1.8, global_position)
				Effects.dust(get_parent(), global_position - forward * reach * 0.7, 0.9)
		return
	if dist < reach and strike_cd <= 0.0:
		windup = WARDEN_WINDUP
		return
	if dist > WARDEN_THROW_RANGE.x and dist < WARDEN_THROW_RANGE.y and throw_cd <= 0.0 and can_see_ant():
		throw_cd = randf_range(WARDEN_THROW_GAP.x, WARDEN_THROW_GAP.y)
		throw_rock()
	if dist > reach * 0.8:
		walk_toward(ant.global_position, WARDEN_CHASE, delta)
	else:
		face(to_ant)

# A stone lobbed at where you will be when it lands, if you keep going the way you are.
func throw_rock() -> void:
	var from := global_position + Vector3(0, 1.2 * maxf(size, 1.0), 0) + forward * 1.2 * maxf(size, 1.0)
	var target := ant.global_position + Vector3(0, 0.3, 0)
	var flight := clampf(from.distance_to(target) / 16.0, 0.6, 1.5)
	target += Vector3(ant.velocity.x, 0.0, ant.velocity.z) * flight
	var rock := WardenRock.new()
	rock.ant = ant
	rock.thrower = self
	get_parent().add_child(rock)
	rock.launch(from, target, flight)

func do_fight(delta: float, to_ant: Vector3, dist: float) -> void:
	if is_boss:
		var lose_b := 40.0
		if dist > lose_b or ant_hidden() or not leash_ok():
			windup = -1.0
		else:
			give_up = 0.0
			warden_fight(delta, to_ant, dist)
			return
	var lose := 12.0 if role == Role.WORKER else 40.0
	if thief:
		lose = 10.0
	if dist > lose or ant_hidden() or not leash_ok():
		give_up += delta
		if give_up > 1.5:
			state = back_to if back_to != State.FIGHT else (State.GUARD if role == Role.SOLDIER else State.FORAGE)
			if state == State.ROUTE:
				route_i = nearest_route_point()
			elif not thief and not is_raider() and rival != null and (state == State.GUARD or state == State.FORAGE):
				var below_now: bool = rival.underground(global_position)
				var home_below: bool = rival.underground(home)
				if below_now and not home_below:
					go_route(rival.royal_out, state, true)   # chased you down into the nest: back up the tunnel
				elif home_below and not below_now:
					go_route(rival.royal_in, state, true)    # a guard that came up after you: back down to the queen
				elif global_position.distance_to(home) > 20.0:
					state = State.RETURN
			return
	else:
		give_up = 0.0
	if dist < ATTACK_RANGE * maxf(size, 1.0) + (0.2 if role == Role.SOLDIER else 0.0):
		face(to_ant)
		if bite_cd <= 0.0:
			bite_cd = BITE_INTERVAL
			ant.take_damage((SOLDIER_BITE if role == Role.SOLDIER else WORKER_BITE) * damage_mult, global_position)
	else:
		walk_toward(ant.global_position, WARDEN_CHASE if is_boss else CHASE_SPEED, delta)

# The nearest loose sugar around the nest that no other red ant is already after.
func find_sugar() -> Pickup:
	if not nest_ok():
		return null
	var c: Vector3 = rival.nest.center
	var best: Pickup = null
	var best_d := FORAGE_RANGE
	for n in Registry.of("pickups"):
		var p := n as Pickup
		if p == null or p.kind != "sugar" or p.has_meta("rival_store"):
			continue
		if Vector2(p.global_position.x - c.x, p.global_position.z - c.z).length() > FORAGE_RANGE:
			continue
		if p.has_meta("claimed_by"):
			var other = instance_from_id(int(p.get_meta("claimed_by")))
			if other != null and other != self:
				continue
		var d := global_position.distance_to(p.global_position)
		if d < best_d:
			best_d = d
			best = p
	if best != null:
		best.set_meta("claimed_by", get_instance_id())
	return best

# Heading for the doorway from outside: go round the dome instead of into its wall.
func round_dome(goal: Vector3) -> Vector3:
	var nest = rival.nest
	var c: Vector3 = nest.center
	var from_c := Vector2(global_position.x - c.x, global_position.z - c.z)
	var to_d := Vector2(cos(nest.door), sin(nest.door))
	if from_c.length() < RedNest.R + 8.0:
		var diff := wrapf(to_d.angle() - from_c.angle(), -PI, PI)
		if absf(diff) > 0.5:
			var ang := from_c.angle() + signf(diff) * 0.6
			var p2 := Vector2(c.x, c.z) + Vector2(cos(ang), sin(ang)) * (RedNest.R + 4.5)
			return Vector3(p2.x, global_position.y, p2.y)
	return goal

func animate(delta: float) -> void:
	var sc := SOLDIER_SCALE if role == Role.SOLDIER else MODEL_SCALE
	var speed := (global_position - last_pos).length() / maxf(delta, 0.0001) if moving else 0.0
	last_pos = global_position
	var yaw := atan2(forward.x, forward.z)
	var turn := wrapf(yaw - last_yaw, -PI, PI) / maxf(delta, 0.0001)
	last_yaw = yaw
	# The Warden rears up as she winds up a blow, and drops onto it.
	if is_boss:
		rear = lerpf(rear, 1.0 if windup >= 0.0 else 0.0, minf(1.0, delta * (6.0 if windup >= 0.0 else 14.0)))
		body_root.rotation.x = -0.45 * rear
		body_root.position.y = 0.25 * rear * size
	# The model's gait is tuned to your ant's speed (6) at your ant's size.
	model.animate(delta, minf(speed / 6.0 * MODEL_SCALE / sc, 1.8), clampf(turn * 0.3, -1.0, 1.0), true, false)
