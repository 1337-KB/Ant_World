class_name TravelEncounters
extends RefCounted

const MIN_INTERVAL := 300.0
const MAX_INTERVAL := 480.0
const RETRY_INTERVAL := 5.0
const HOME_DISTANCE := 100.0

var m: Main
var remaining := randf_range(MIN_INTERVAL, MAX_INTERVAL)
var retry := 0.0
var previous_position := Vector3.INF

func setup(main: Main) -> void:
	m = main
	if m.save.has_save:
		restore_state(m.save.data.get("travel_encounters", {}))

func save_state() -> Dictionary:
	return {"remaining": remaining}

func restore_state(data: Dictionary) -> void:
	if data.has("remaining") and typeof(data["remaining"]) in [TYPE_FLOAT, TYPE_INT]:
		var saved := float(data["remaining"])
		if is_finite(saved):
			remaining = clampf(saved, 0.0, MAX_INTERVAL)

# Only successful placements start a new interval. An unsafe site is retried during travel.
func advance(delta: float, travelling: bool) -> bool:
	if not travelling:
		return false
	remaining = maxf(0.0, remaining - delta)
	if remaining > 0.0:
		return false
	retry = maxf(0.0, retry - delta)
	return retry <= 0.0

func attempted(placed: bool) -> void:
	if placed:
		remaining = randf_range(MIN_INTERVAL, MAX_INTERVAL)
		retry = 0.0
	else:
		retry = RETRY_INTERVAL

func update(delta: float) -> void:
	var ant := m.ant
	var pos := ant.global_position
	var movement := pos - previous_position
	previous_position = pos
	var input := Settings.held(KEY_W) or Settings.held(KEY_A) or Settings.held(KEY_S) or Settings.held(KEY_D)
	var distance := Vector2(movement.x, movement.z).length()
	var travelling := input and not ant.controls_locked and not ant.hidden and not ant.swimming \
		and ant.riding == null and not m.travel.gliding and m.atmos.openness >= 0.7 \
		and m.raids.hud_line() == "" and not m.weather.busy() and m.travel.rain_time <= 0.0 \
		and distance > delta * 0.5 and distance < 5.0
	if travelling:
		var home := m.outposts.home_from(pos)
		travelling = Vector2(pos.x - home.x, pos.z - home.z).length() >= HOME_DISTANCE \
			and absf(pos.y - m.terrain.ground_height(pos.x, pos.z)) < 3.0
	if not advance(delta, travelling):
		return
	attempted(place(movement.normalized()))

func place(direction: Vector3) -> bool:
	var forward := Vector3(direction.x, 0.0, direction.z).normalized()
	var side := Vector3(-forward.z, 0.0, forward.x)
	var origin := m.ant.global_position
	for i in 12:
		var center := origin + forward * randf_range(17.0, 22.0) + side * randf_range(-6.0, 6.0)
		var sites: Array[Vector3] = []
		for offset in [-3.0, 0.0, 3.0]:
			var spot: Variant = safe_ground(center + side * offset)
			if spot == null:
				break
			sites.append(spot)
		if sites.size() != 3:
			continue
		var reward_spot: Variant = safe_ground(center + forward * 3.0)
		if reward_spot == null:
			continue
		match randi() % 3:
			0:
				predator(sites[1])
			1:
				web_crossing(sites, reward_spot)
			2:
				discovery(sites)
		return true
	return false

func safe_ground(pos: Vector3) -> Variant:
	if not m.stream.col_in_world(m.stream.col_of(pos)):
		return null
	var home := m.outposts.home_from(pos)
	if Vector2(pos.x - home.x, pos.z - home.z).length() < HOME_DISTANCE:
		return null
	var key := m.stream.region_key(pos.x, pos.z)
	if not m.stream.region_done.has(key):
		return null
	pos.y = m.terrain.ground_height(pos.x, pos.z)
	if not m.stream.ground_ready(pos) or m.terrain.near_pool(pos.x, pos.z, 1.5) \
			or m.content.near_obstacle(pos.x, pos.z, 2.0):
		return null
	var hit = m.world.raycast(pos + Vector3.UP * 4.0, Vector3.DOWN, 8.0, 0.25)
	if hit == null or absf(hit.y - pos.y) > 1.0 or m.world.sample_density(hit + Vector3.UP * 1.5) > 0.0:
		return null
	return hit

func predator(pos: Vector3) -> void:
	var creature: Creature
	if m.atmos.night_creatures or m.terrain.biome_at(pos.x, pos.z) == Main.SWAMP:
		creature = m.pop.spawn_centipede(pos)
	else:
		creature = m.pop.spawn_beetle(pos)
	creature.respawns = false
	creature.nocturnal = false
	creature.diurnal = false
	creature.set_active(true)
	creature.max_health *= 1.4
	creature.health = creature.max_health
	creature.resize(creature.size * 1.2)
	creature.died.connect(_predator_defeated)
	m.show_message("A powerful wandering predator is ahead! Defeat it for extra supplies, or avoid it.")

func _predator_defeated(creature: Creature) -> void:
	drop("resin", 6, creature.global_position + Vector3.UP)
	drop("sugar", 8, creature.global_position + Vector3(0.5, 1.0, 0.0))
	m.show_message("The wandering predator is defeated. Collect its extra supplies.")

func web_crossing(sites: Array[Vector3], reward_spot: Vector3) -> void:
	for spot in sites:
		var web := WebPatch.new()
		web.ant = m.ant
		web.life = 30.0
		m.stream.region_node(m.stream.region_key(spot.x, spot.z)).add_child(web)
		web.global_position = spot
	drop("sugar", 12, reward_spot + Vector3.UP)
	m.show_message("Fresh webs block the way ahead! Jump or go around them to reach the sugar.")

func discovery(sites: Array[Vector3]) -> void:
	drop("sugar", 12, sites[0] + Vector3.UP)
	drop("fiber", 10, sites[1] + Vector3.UP)
	drop("resin", 6, sites[2] + Vector3.UP)
	m.show_message("You found an abandoned forager's supply cache ahead.")

func drop(kind: String, amount: int, pos: Vector3) -> void:
	var pickup := Pickup.new()
	pickup.kind = kind
	pickup.amount = amount
	pickup.home = pos
	m.stream.region_node(m.stream.region_key(pos.x, pos.z)).add_child(pickup)
	pickup.global_position = pos
