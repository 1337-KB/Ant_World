extends SceneTree

# The Rufa Thatch, the red wood ants who rule the forest (dominion.gd): seven nests set apart in the forest, the first
# where it has always stood; taking nests and the trail each one shows to the next; the capital's guard and its Warden;
# conquest and its reward; waking, resting and the hoard at a taken nest; the map; and saving, old saves included.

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
var made: Array[Node] = []

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)

func new_game() -> TestMain:
	var game := TestMain.new()
	root.add_child(game)
	made.append(game)
	game.world_map = WorldMap.new()
	game.ant = TestAnt.new()
	game.add_child(game.ant)
	game.ant.spawn_point = Vector3(0, 70, 0)
	game.terrain.setup_noise()
	game.terrain.water = game.water   # (the lakes it finds while placing nests go on the water's list)
	game.rival.setup(game)
	game.dominion.setup(game)
	game.ant_colonies.list.append(game.dominion)   # (the forest's colony alone: colonies_test.gd has the others)
	return game

func seen_count(dom: Dominion) -> int:
	var k := 0
	for n in dom.nests:
		if n.seen:
			k += 1
	return k

func run() -> void:
	var game := new_game()
	var dom := game.dominion
	var start := Main.STORAGE_XZ
	var lone := Rival.new()   # where a nest on its own goes
	lone.m = game
	lone.find_site()

	# Seven nests: six outlying, the first where the lone nest has always stood, and the capital farthest out.
	check(dom.nests.size() == Dominion.OUTLYING + 1 and dom.capital == dom.nests.back() and dom.nests[0] == game.rival,
		"The dominion did not set out six outlying nests and a capital.")
	check(game.rival.site.is_equal_approx(lone.site), "The first red ant nest moved from where it has always stood.")
	var in_forest := 0
	var closest := INF
	var farthest_outlying := 0.0
	for i in dom.nests.size():
		var n: Rival = dom.nests[i]
		if game.terrain.biome_at(n.site.x, n.site.z) == Main.FOREST:
			in_forest += 1
		if n != dom.capital:
			farthest_outlying = maxf(farthest_outlying, Vector2(n.site.x, n.site.z).distance_to(start))
		for j in range(i + 1, dom.nests.size()):
			closest = minf(closest, Vector2(n.site.x, n.site.z).distance_to(Vector2(dom.nests[j].site.x, dom.nests[j].site.z)))
	var capital_d := Vector2(dom.capital.site.x, dom.capital.site.z).distance_to(start)
	check(in_forest == dom.nests.size(), "A Rufa nest stands outside the forest.")
	check(closest >= Dominion.NEST_GAP * 0.7, "Two Rufa nests stand too close together.")
	check(capital_d >= Dominion.CAPITAL_DIST.x and capital_d <= Dominion.CAPITAL_DIST.y, "The capital is not out at its distance.")
	var tunnels := 0
	for n in dom.nests:
		tunnels += n.prims.size()
		check(dom.blocks(n.site.x, n.site.z), "A nest's clearing does not keep other things off it.")
	check(game.terrain.rival_prims.size() == tunnels and tunnels > 0 and game.terrain.rival_sites.size() == dom.nests.size(),
		"The terrain does not carve every nest's tunnels.")
	check(dom.capital.level() == 4 and dom.nests[1].level() == 1, "The capital does not start at full size.")
	dom.publish_map()
	check(game.world_map.rival_nests.is_empty(), "Nests showed on the map before they were found.")

	# The capital's queen shrugs off every bite while any outlying nest stands.
	var queen := RedQueen.new()
	queen.rival = dom.capital
	root.add_child(queen)
	made.append(queen)
	queen.take_damage(100.0)
	check(is_equal_approx(queen.health, queen.max_health) and game.messages.size() == 1, "The capital's queen was hurt while her daughter nests stood.")

	# Taking a nest: it is yours, and its tunnels show the way to the next nest you have not found.
	var first := dom.nests[0]
	first.seen = true
	first.destroyed()
	check(first.dead and dom.taken_count() == 1 and seen_count(dom) == 2 and not dom.capital.seen,
		"Taking a nest did not show the way to the next.")
	check(int(first.hoard.get("sugar", 0)) == Rival.START_STOCK and int(first.hoard.get("resin", 0)) == 2 and int(first.hoard.get("fiber", 0)) == 4,
		"A taken nest's store did not start your hoard.")
	first.update(90.0)
	check(int(first.hoard["sugar"]) == Rival.START_STOCK + 3 and int(first.hoard["resin"]) == 3 and int(first.hoard["fiber"]) == 5,
		"A taken nest's store did not fill over time.")
	first.update(100000.0)
	check(int(first.hoard["sugar"]) == 40 and int(first.hoard["resin"]) == 10 and int(first.hoard["fiber"]) == 20, "A taken nest's hoard grew past its cap.")
	var live := dom.nests[1]
	live.update(Rival.INCOME_TIME if live.seen else Rival.UNSEEN_INCOME_TIME)   # (unfound nests grow more slowly)
	check(live.hoard.is_empty() and live.stock == Rival.START_STOCK + 1, "A living nest filled a hoard.")
	# Balance: each queen is tougher than the last, the capital's toughest of all.
	check(is_equal_approx(live.queen_hp(), Rival.QUEEN_HP + Rival.QUEEN_HP_STEP * float(dom.taken_count())) and dom.capital.queen_hp() == Rival.CAPITAL_QUEEN_HP,
		"The queens do not grow tougher through the campaign.")

	# It is a place to rest and to wake.
	var door := first.site + Vector3(cos(first.door), 0.0, sin(first.door)) * (RedNest.R + 3.0)
	check(dom.resting_at(first.site + Vector3(2, 0, 0)) == first and dom.resting_at(dom.nests[1].site) == null,
		"You could not rest at a nest you took, or could at one you did not.")
	var outposts := Outposts.new()
	outposts.m = game
	made.append(outposts)
	var home := Placeable.new()   # (a queen far away: with no queen you wake somewhere random)
	game.add_child(home)
	home.global_position = Vector3(5000, 0, 5000)
	game.queen = home
	var woke := outposts.pick_spawn(door + Vector3(20, 0, 0))
	check(Vector2(woke.x, woke.z).distance_to(Vector2(door.x, door.z)) < 1.0 and outposts.last_spot == "the nest you took",
		"You did not wake at the nest you took, nearest where you fell.")

	# The rest of the outlying nests: the capital shows only once they are all taken, still guarded by its Warden.
	for n in dom.outlying():
		n.destroyed()
	check(dom.taken_count() == Dominion.OUTLYING and dom.capital.seen and dom.capital_guarded(), "Taking every outlying nest did not lead to the capital, still guarded.")
	queen.take_damage(100.0)
	check(is_equal_approx(queen.health, queen.max_health), "The capital's queen was hurt while her Warden lived.")
	dom.warden_beaten(dom.capital.site)
	check(not dom.capital_guarded(), "Beating the Warden did not leave the capital's queen open.")
	queen.take_damage(100.0)
	check(queen.health < queen.max_health, "The open capital's queen could not be hurt.")

	# Conquest: no more raids, and a whole level's worth of XP for the colony (upgrades.gd).
	check(dom.raid_ready(), "The capital raided too little.")
	var upgrades := Upgrades.new()
	upgrades.m = game
	made.append(upgrades)
	dom.warden_dead = true
	dom.capital.destroyed()
	var colony_xp := 0
	for k in ["nests", "wardens", "conquered"]:
		colony_xp += int(Upgrades.XP[k]) * upgrades.count(k)
	check(dom.conquered and not dom.raid_ready() and colony_xp >= int(Upgrades.LEVEL_XP.max()),
		"Conquering the Rufa did not end their raids, or was worth less than a level (%d XP)." % colony_xp)
	dom.publish_map()
	var mine := 0
	for e: Dictionary in game.world_map.rival_nests:
		if e["kind"] == "outpost":
			mine += 1
	check(game.world_map.rival_nests.size() == dom.nests.size() and mine == dom.nests.size(), "The map did not show every taken nest as yours.")

	# Saving and loading, and a save from before there were seven nests.
	var saved := {"dominion": dom.save_state(), "rival": game.rival.save_state()}
	var again := new_game()
	again.dominion.restore_state(saved)
	check(again.dominion.conquered and again.dominion.warden_dead and again.dominion.taken_count() == Dominion.OUTLYING
		and int(again.dominion.nests[0].hoard.get("sugar", 0)) == 40, "Loading lost the dominion's state.")
	var old := new_game()
	old.dominion.restore_state({"rival": {"dead": true, "seen": true, "stock": 0}})
	check(old.dominion.nests[0].dead and old.dominion.taken_count() == 1 and not old.dominion.capital.dead,
		"An old save's red ant nest did not load as the first nest.")

	for node in made:
		if is_instance_valid(node) and node is TestMain:
			for property in node.get_property_list():
				if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
					var value: Variant = node.get(property["name"])
					if value is Node and is_instance_valid(value) and value.get_parent() == null:
						value.free()
	for node in made:
		if is_instance_valid(node):
			node.free()
	if failures.is_empty():
		print("[dominion-test] PASS")
	else:
		for failure in failures:
			push_error("[dominion-test] " + failure)
	quit(0 if failures.is_empty() else 1)
