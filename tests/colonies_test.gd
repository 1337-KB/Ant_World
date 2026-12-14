extends SceneTree

# Every biome's rival ant colony (ant_colonies.gd, ant_species.gd): each a different kind of ant, with all its nests
# well inside its own biome and apart from each other; the terrain carving every colony's tunnels; each colony's own
# names and colours; one thief nest for the whole world; conquering one colony leaving the others standing; and saving.
# Prints where each colony stands and how long setting them all up took.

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

func new_game(seed_v: int) -> TestMain:
	var game := TestMain.new()
	root.add_child(game)
	made.append(game)
	game.world_map = WorldMap.new()
	game.ant = TestAnt.new()
	game.add_child(game.ant)
	game.ant.spawn_point = Vector3(0, 70, 0)
	game.terrain.setup_noise()
	if seed_v != 0:
		game.terrain.noise.seed = seed_v
	game.terrain.water = game.water
	game.rival.setup(game)
	game.dominion.setup(game)
	var t0 := Time.get_ticks_msec()
	game.ant_colonies.setup(game)
	print("[colonies-test] seed %d: colonies set up in %d ms" % [game.terrain.noise.seed, Time.get_ticks_msec() - t0])
	return game

func run() -> void:
	for seed_v in [0, 4242]:
		check_world(new_game(seed_v))
	if failures.is_empty():
		print("[colonies-test] PASS")
	else:
		for failure in failures:
			push_error("[colonies-test] " + failure)
	for n in made:
		if is_instance_valid(n):
			n.free()
	quit(0 if failures.is_empty() else 1)

func check_world(game: TestMain) -> void:
	var ac := game.ant_colonies
	var t := game.terrain
	check(ac.list[0] == game.dominion and game.dominion.nests[0] == game.rival, "The forest's colony is not the first, with its first nest.")
	check(ac.list.size() >= 5, "Fewer than five biomes have a colony (%d)." % ac.list.size())
	var ids := {}
	var tunnels := 0
	var sites := 0
	for d: Dominion in ac.list:
		ids[d.species["id"]] = true
		check(d.capital != null and d.capital.capital and d.nests.back() == d.capital, "%s has no capital." % d.short())
		check(d.nests.size() >= 4, "%s has only %d nests." % [d.short(), d.nests.size()])
		var outside := 0
		var closest := INF
		var start_d := INF
		for i in d.nests.size():
			var n: Rival = d.nests[i]
			if t.biome_at(n.site.x, n.site.z) != d.biome:
				outside += 1
			start_d = minf(start_d, Vector2(n.site.x, n.site.z).distance_to(Main.STORAGE_XZ))
			check(n.dominion == d and n.sp() == d.species, "A %s nest does not know its colony." % d.short())
			for j in range(i + 1, d.nests.size()):
				closest = minf(closest, Vector2(n.site.x, n.site.z).distance_to(Vector2(d.nests[j].site.x, d.nests[j].site.z)))
			check(ac.blocks(n.site.x, n.site.z), "A %s nest's clearing is not kept clear." % d.short())
		check(outside == 0, "%d %s nests stand outside the %s." % [outside, d.short(), d.land()])
		check(closest >= Dominion.NEST_GAP * 0.7, "Two %s nests stand too close together." % d.short())
		tunnels += d.prims().size()
		sites += d.nests.size()
		var c := d.capital.site
		print("[colonies-test]   %-12s %-9s %d nests, capital at (%.0f, %.0f), %.0f from start; nearest nest %.0f from start" % [
			d.short(), d.land(), d.nests.size(), c.x, c.z, Vector2(c.x, c.z).distance_to(Main.STORAGE_XZ), start_d])
	check(ids.size() == ac.list.size(), "Two colonies are the same species.")
	check(t.rival_prims.size() == tunnels and t.rival_sites.size() == sites, "The terrain does not carve every colony's tunnels.")
	# Colonies never share land: no nest of one stands near another's.
	for a: Dominion in ac.list:
		for b: Dominion in ac.list:
			if a == b:
				continue
			for na in a.nests:
				for nb in b.nests:
					check(Vector2(na.site.x, na.site.z).distance_to(Vector2(nb.site.x, nb.site.z)) > Dominion.NEST_GAP * 0.7,
						"A %s nest stands right by a %s nest." % [a.short(), b.short()])

	# Each colony's own names and colours.
	if ac.list.size() > 1:
		var other: Dominion = ac.list[1]
		var entry := other.capital.map_entry()
		check(str(entry["text"]).begins_with(other.short() + " capital"), "The map does not name the colony's capital.")
		var ant := RedAnt.new()
		ant.rival = other.nests[0]
		root.add_child(ant)
		made.append(ant)
		var want := AntModel.tint(other.species["body"])
		check(ant.model != null and ant.model.body_mat.albedo_color.is_equal_approx(want), "A %s ant is not its colony's colour." % other.short())
		var forest_ant := RedAnt.new()
		forest_ant.rival = game.rival
		root.add_child(forest_ant)
		made.append(forest_ant)
		check(forest_ant.model.body_mat.albedo_color.is_equal_approx(AntModel.tint(RedAnt.RED)), "The Rufa are no longer rust red.")
		check(other.first_sight(other.nests[0]).contains(str(other.species["name"])), "Finding a nest does not name its colony.")

	# One nest in all the world sends thieves: the living one nearest your queen.
	var q := Placeable.new()
	game.add_child(q)
	game.queen = q
	q.global_position = game.dominion.capital.site
	ac.pick_thief_nest()
	var senders := ac.all_nests().filter(func(n: Rival) -> bool: return n.sends_thieves)
	check(senders.size() == 1 and senders[0] == game.dominion.capital, "More than one nest, or the wrong one, sends thieves.")

	# Conquer one colony: the rest still stand, and only the forest's gives the acid tank.
	if ac.list.size() > 1:
		var other: Dominion = ac.list[1]
		for n in other.nests:
			n.dead = true
		other.warden_dead = true
		other.conquer()
		check(other.conquered and not game.dominion.conquered and other.acid_tank_k() == 1.0, "Conquering one colony touched another, or gave the acid tank.")
		check(ac.conquered_count() == 1 and ac.taken_total() == other.nests.size(), "The totals do not count the conquered colony.")
		# Saving: the forest under "dominion", the others under "ant_colonies".
		var data := {"dominion": game.dominion.save_state(), "rival": game.rival.save_state(), "ant_colonies": ac.save_state()}
		var again := new_game(int(game.terrain.noise.seed))
		again.ant_colonies.restore_state(data)
		var back := again.ant_colonies.of(other.species["id"])
		check(back != null and back.conquered and back.nests[0].dead and not again.dominion.conquered, "Loading lost a colony's state.")
		var old := new_game(int(game.terrain.noise.seed))
		old.ant_colonies.restore_state({"rival": {"dead": true, "seen": true, "stock": 0}})
		check(old.dominion.nests[0].dead and not old.ant_colonies.list[1].nests[0].dead, "An old save did not load.")
	print(ac.progress_text())
