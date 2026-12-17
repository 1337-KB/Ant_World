extends SceneTree

# A highland relic stands in its stone circle (stone_circle.gd), sealed by its guardian, the Keeper of the Stones
# (content.gd region_relic): the relic cannot be taken while the boss lives; beating it unseals the relic for good,
# and the guardian does not come back when the region is made again.

class TestMain extends Main:
	var messages: Array[String] = []
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func _unhandled_input(_event: InputEvent) -> void:
		pass
	func show_message(text: String) -> void:
		messages.append(text)

class TestAnt extends Ant:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)

func run() -> void:
	var game := TestMain.new()
	root.add_child(game)
	game.world_map = WorldMap.new()
	game.ant = TestAnt.new()
	game.add_child(game.ant)
	game.terrain.setup_noise()
	game.terrain.water = game.water
	game.stream.setup(game)
	game.pop.setup(game)
	game.content.setup(game)
	var c := game.content
	var key := Vector2i(999999, 0)
	for r in range(1, 90):
		for dx in range(-r, r + 1):
			for dz in [-r, r]:
				for k: Vector2i in [Vector2i(dx, dz), Vector2i(dz, dx)]:
					if key.x != 999999:
						break
					var sp = c.relic_spot(k)
					if sp != null and game.terrain.biome_at(sp.x, sp.y) == Main.HIGHLANDS:
						key = k
	check(key.x != 999999, "No highland relic found.")
	if key.x == 999999:
		finish()
		return
	var spot: Vector2 = c.relic_spot(key)
	print("[relic-guard-test] highland relic in region %s at (%.0f, %.0f)" % [key, spot.x, spot.y])
	c.region_relic({"key": key})
	var relic: Pickup = null
	for p in Registry.of("pickups"):
		if (p as Pickup).kind == "relic":
			relic = p
	var boss: Creature = null
	for cr in Registry.of("creatures"):
		if (cr as Creature).is_boss and (cr as Creature).boss_name == "Keeper of the Stones":
			boss = cr
	check(relic != null, "No relic was placed.")
	check(boss != null, "No guardian was spawned.")
	check(c.near_obstacle(spot.x + 10.0, spot.y), "The circle's ground is not kept clear.")
	if relic == null or boss == null:
		finish()
		return
	var g := game.terrain.ground_height(spot.x, spot.y)
	check(relic.global_position.y > g + 1.0, "The relic is not up on the altar (%.1f above the ground)." % (relic.global_position.y - g))
	check(relic.sealed != "", "The relic is not sealed while its guardian lives.")
	print("[relic-guard-test] relic %.1f above the ground, guardian %.0f away, health %.0f" % [relic.global_position.y - g, boss.global_position.distance_to(relic.global_position), boss.health])
	boss.take_damage(100000.0)
	check(relic.sealed == "", "Beating the guardian did not unseal the relic.")
	check(c.guardians_beaten.has(key), "The guardian's defeat was not remembered.")
	# Made again (the region came back into view): the relic is there, unsealed, and no guardian.
	relic.queue_free()
	await process_frame
	await process_frame
	var before := 0
	for cr in Registry.of("creatures"):
		if is_instance_valid(cr) and (cr as Creature).boss_name == "Keeper of the Stones" and (cr as Creature).dying < 0.0:
			before += 1
	c.region_relic({"key": key})
	var again := 0
	for cr in Registry.of("creatures"):
		if is_instance_valid(cr) and (cr as Creature).boss_name == "Keeper of the Stones" and (cr as Creature).dying < 0.0:
			again += 1
	check(again == before, "A beaten guardian came back.")
	for p in Registry.of("pickups"):
		if is_instance_valid(p) and (p as Pickup).kind == "relic" and not p.is_queued_for_deletion():
			check((p as Pickup).sealed == "", "The relic was sealed again after its guardian was beaten.")
	finish()

func finish() -> void:
	if failures.is_empty():
		print("[relic-guard-test] PASS")
	else:
		for f in failures:
			push_error("[relic-guard-test] " + f)
	quit(0 if failures.is_empty() else 1)
