class_name TermiteWorker
extends Crawler

# A pale, blind-looking termite worker. There are two kinds of work:
#   - foragers walk out of the mound to find things lying on the ground (sugar, pebbles, leaf
#     fiber), carry one at a time in through the entrance and down the tunnels to the larder, put it
#     on the heap there (you can follow one and watch the heap grow), then go back out.
#   - nurses stay inside: they carry eggs from the queen's cell to the nurseries, take food from the
#     larder to the queen, and tend the fungus gardens, walking the tunnels between the rooms.
# Inside, they find their way along the tunnels (mound_nav.gd). It is weak and runs from ants. While the
# mound is calm, one that sees you runs to the nearest soldier to warn it, and that soldier drums the
# alarm (mound_defense.gd): catch it on the way and nobody hears. It takes no notice of an ant wearing
# termite scent, and dying it leaves some behind (population.gd). If the queen dies, workers wander lost
# and soon fade.

enum State { SEEK, FETCH, HAUL, FLEE, STORE, LEAVE, CHORE, WORK, WARN }

const FETCH_SPEED := 4.0
const HAUL_SPEED := 3.6
const FLEE_SPEED := 5.6
const FORAGE_RANGE := 60.0     # looks for resources this far from the mound
const FLEE_RANGE := 9.0
const WARN_REACH := 3.0        # this close to a soldier, it has told it
const WARN_GIVE_UP := 25.0     # seconds before a worker that cannot reach a soldier gives up
const FOOD := ["sugar", "pebble", "fiber"]

var colony: Dictionary
var state := State.SEEK
var carrying := ""
var fetch_node: Pickup
var haul_stage := 0            # 0: head for the entrance, 1: down the tunnels to the larder
var nurse := false             # works inside the mound instead of foraging (set by population.gd)
var walker: MoundNav.Walker
var chore := {}                # nurse: {"from": Vector3, "to": Vector3, "carry": String}
var work_time := 0.0
var search_cd := 0.0
var flee_time := 0.0
var warn_to: TermiteSoldier     # the soldier it is running to warn
var warn_at := Vector3.INF      # where it saw you
var warn_time := 0.0
var fade_after := -1.0         # after the queen dies, seconds until it fades away
var carry_mesh: MeshInstance3D
var model: TermiteModel
var last_pos := Vector3.ZERO

func _ready() -> void:
	max_health = 25.0
	body_radius = 0.35
	bar_height = 1.0
	wander_speed = 3.0
	wall_climber = true   # termites climb walls and ceilings like the ant (creature.gd)
	super()

func loot_kind() -> String:
	if colony.get("dead", false):
		return ""
	return carrying if carrying != "" and carrying != "egg" else "fiber"

const MODEL_SCALE := 0.6   # the termite body (see termite_model.gd) at this size is about 1 unit long, a little shorter than your ant

func build_model() -> void:
	body_root = Node3D.new()
	add_child(body_root)
	model = TermiteModel.new()
	model.caste = TermiteModel.WORKER
	model.scale = Vector3.ONE * MODEL_SCALE
	model.position = Vector3(0, -TermiteModel.GROUND * MODEL_SCALE, 0)   # feet on the creature's ground
	body_root.add_child(model)
	# What it carries, held in its jaws.
	carry_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.17 * MODEL_SCALE
	sm.height = 0.34 * MODEL_SCALE
	carry_mesh.mesh = sm
	carry_mesh.position = Vector3(0, 0.35, -0.98) * MODEL_SCALE
	carry_mesh.visible = false
	body_root.add_child(carry_mesh)
	last_pos = global_position

func now() -> float:
	return Time.get_ticks_msec() / 1000.0

# It takes no notice of an ant wearing termite scent.
func spots_ant() -> bool:
	return ant.disguise <= 0.0 and can_see_ant()

# It has seen you (or been bitten). While the mound is calm it runs to warn the nearest soldier; once the
# alarm sounds, or with no soldier left, it just runs.
func startled() -> void:
	warn_at = ant.global_position
	var s: TermiteSoldier = null
	if MoundDefense.is_mound(colony) and not MoundDefense.alarmed(colony):
		s = MoundDefense.nearest_soldier(colony, global_position)
	if s != null:
		warn_to = s
		warn_time = 0.0
		state = State.WARN
	else:
		state = State.FLEE
		flee_time = 3.0
	nav().clear()

func on_hurt() -> void:
	if health <= 0.0:
		return   # caught before it could tell anyone
	if state == State.FLEE:
		flee_time = 3.0
	elif state != State.WARN:
		startled()

func set_carrying(kind: String) -> void:
	carrying = kind
	carry_mesh.visible = kind != ""
	if kind == "egg":
		carry_mesh.material_override = MoundLife.mat("egg")
	elif kind != "":
		var info: Dictionary = Pickup.KINDS[kind]
		var m := make_mat(info["color"], 0.5)
		carry_mesh.material_override = m

func find_pickup() -> Pickup:
	var center: Vector3 = colony["center"]
	var best: Pickup = null
	var best_d := 60.0
	for n in Registry.of("pickups"):
		var p := n as Pickup
		if p == null or not FOOD.has(p.kind):
			continue
		if Vector2(p.global_position.x - center.x, p.global_position.z - center.z).length() > FORAGE_RANGE:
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

# Where to walk while hauling: around the mound's outside to the entrance, then in.
func haul_point() -> Vector3:
	var center: Vector3 = colony["center"]
	var eo: Vector3 = colony["entrance_out"]
	var ei: Vector3 = colony["entrance_in"]
	if haul_stage == 1:
		return ei
	var rad := float(colony["R"])
	var from_c := Vector2(global_position.x - center.x, global_position.z - center.z)
	var to_e := Vector2(eo.x - center.x, eo.z - center.z)
	if from_c.length() < rad + 12.0:
		var diff := wrapf(to_e.angle() - from_c.angle(), -PI, PI)
		if absf(diff) > 0.6:
			# Circle around the outside of the mound toward the entrance side.
			var ang := from_c.angle() + signf(diff) * 0.7
			var p2 := Vector2(center.x, center.z) + Vector2(cos(ang), sin(ang)) * (rad + 6.0)
			return Vector3(p2.x, global_position.y, p2.y)
	return eo

func think(delta: float, to_ant: Vector3, dist: float) -> void:
	if colony.get("dead", false):
		if fade_after < 0.0:
			fade_after = randf_range(15.0, 50.0)
		fade_after -= delta
		if fade_after <= 0.0:
			take_damage(9999.0)
			return
		wander(delta)
		return

	if state != State.FLEE and state != State.WARN and dist < FLEE_RANGE and spots_ant():
		startled()

	if state == State.SEEK:
		if nurse:
			new_chore()   # a nurse's first job
		elif MoundNav.inside(colony, global_position):
			state = State.LEAVE   # a new forager: out through the tunnels first
			nav().clear()

	match state:
		State.SEEK:
			search_cd -= delta
			if search_cd <= 0.0:
				search_cd = 2.5
				fetch_node = find_pickup()
				if fetch_node != null:
					state = State.FETCH
			if state == State.SEEK:
				wander(delta)
		State.FETCH:
			if not is_instance_valid(fetch_node):
				state = State.SEEK
				search_cd = 0.0
			else:
				walk_toward(fetch_node.global_position, FETCH_SPEED, delta)
				if global_position.distance_to(fetch_node.global_position) < 1.6:
					var kind := fetch_node.kind
					if fetch_node.take(1) > 0:
						set_carrying(kind)
						haul_stage = 0
						state = State.HAUL
					else:
						state = State.SEEK
		State.HAUL:
			if haul_stage == 0:
				walk_toward(haul_point(), HAUL_SPEED, delta)
				if global_position.distance_to(colony["entrance_out"]) < 3.5 or MoundNav.inside(colony, global_position):
					haul_stage = 1
					nav().clear()
			elif nav().go(MoundLife.larder_spot(colony), HAUL_SPEED, delta):
				state = State.STORE
				work_time = 1.2
		State.STORE:
			# Puts its load on the heap: a short pause with its head down, then the heap grows.
			work_time -= delta
			if work_time <= 0.0:
				var stock: Dictionary = colony["stock"]
				if carrying != "":
					stock[carrying] = int(stock.get(carrying, 0)) + 1
				set_carrying("")
				MoundLife.update_larder(colony)
				state = State.LEAVE
				nav().clear()
		State.LEAVE:
			if nav().go(colony["entrance_out"], FETCH_SPEED, delta) or not MoundNav.inside(colony, global_position) and global_position.distance_to(colony["entrance_out"]) < 6.0:
				state = State.SEEK
				search_cd = 0.0
		State.CHORE:
			var leg: Vector3 = chore["to"] if bool(chore.get("picked", false)) else chore["from"]
			if nav().go(leg, HAUL_SPEED, delta):
				state = State.WORK
				work_time = randf_range(1.5, 4.0)
		State.WORK:
			work_time -= delta
			if work_time <= 0.0:
				if not bool(chore.get("picked", false)):
					chore["picked"] = true   # picked up what it came for: now take it where it goes
					var take := String(chore.get("carry", ""))
					if take == "sugar":
						# Food for the queen comes off the larder heap: whatever is there, or nothing.
						take = ""
						var stock: Dictionary = colony["stock"]
						for k in ["sugar", "fiber"]:
							if int(stock.get(k, 0)) > 0:
								stock[k] = int(stock[k]) - 1
								take = k
								MoundLife.update_larder(colony)
								break
					set_carrying(take)
					state = State.CHORE
					nav().clear()
				else:
					set_carrying("")
					new_chore()
		State.WARN:
			warn_time += delta
			if not is_instance_valid(warn_to) or warn_to.dead or warn_time > WARN_GIVE_UP or MoundDefense.alarmed(colony):
				state = State.FLEE   # too late, or nobody left to tell: it just runs
				flee_time = 2.0
				nav().clear()
			elif global_position.distance_to(warn_to.global_position) < WARN_REACH:
				warn_to.warned(warn_at)
				state = State.FLEE
				flee_time = 2.0
				nav().clear()
			else:
				var to_s := warn_to.global_position
				if MoundNav.inside(colony, global_position):
					nav().go(to_s, FLEE_SPEED, delta, 1.0)
				elif MoundNav.inside(colony, to_s) and global_position.distance_to(colony["entrance_out"]) > 3.5:
					walk_toward(colony["entrance_out"], FLEE_SPEED, delta)   # outside: round to the door first
				elif MoundNav.inside(colony, to_s):
					nav().go(to_s, FLEE_SPEED, delta, 1.0)
				else:
					walk_toward(to_s, FLEE_SPEED, delta)
		State.FLEE:
			flee_time -= delta
			if MoundNav.inside(colony, global_position):
				# Inside it runs down the tunnels to a room away from you, not into a wall.
				if not chore.has("hide"):
					chore["hide"] = MoundNav.spot_near(colony, global_position - to_ant.normalized() * 12.0, 10.0)
				nav().go(chore["hide"], FLEE_SPEED, delta)
			else:
				walk_toward(global_position - to_ant, FLEE_SPEED, delta)
			if flee_time <= 0.0:
				chore.erase("hide")
				nav().clear()
				if nurse:
					new_chore()
				elif carrying != "":
					state = State.HAUL
				else:
					state = State.SEEK

func nav() -> MoundNav.Walker:
	if walker == null:
		walker = MoundNav.Walker.new(self, colony)
	return walker

# A nurse's next job: carry an egg from the queen to a nursery, food from the larder to the queen,
# or go and tend a fungus garden or a nursery.
func new_chore() -> void:
	var rooms := {}
	for chm: Dictionary in colony.get("chambers", []):
		var role := String(chm["role"])
		if not rooms.has(role):
			rooms[role] = []
		(rooms[role] as Array).append(MoundLife.floor_of(null, chm) + Vector3.UP * 0.3)
	var pick := func(role: String) -> Vector3:
		var list: Array = rooms.get(role, [])
		return list[randi() % list.size()] if not list.is_empty() else Vector3(colony["hall"])
	var queen: Vector3 = colony["queen_pos"]
	var nearq := queen + (Vector3(colony["hall"]) - queen).normalized() * 6.0   # in front of her, not under her
	nearq.y = queen.y
	var roll := randf()
	if roll < 0.4 and rooms.has("nursery"):
		chore = {"from": nearq, "to": pick.call("nursery"), "carry": "egg"}
	elif roll < 0.7:
		chore = {"from": MoundLife.larder_spot(colony), "to": nearq, "carry": "sugar"}
	else:
		var role := "fungus" if rooms.has("fungus") else "nursery"
		chore = {"from": pick.call(role), "to": pick.call("sleep" if rooms.has("sleep") else "hall"), "carry": ""}
	state = State.CHORE
	nav().clear()

func animate(delta: float) -> void:
	# The legs step at the speed the body really moves, so the feet do not slide.
	var speed := (global_position - last_pos).length() / maxf(delta, 0.0001) if moving else 0.0
	last_pos = global_position
	model.animate(delta, speed / (MODEL_SCALE * size))
