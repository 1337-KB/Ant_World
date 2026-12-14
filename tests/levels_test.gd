extends SceneTree

# Your ant's levels (upgrades.gd): a new worker starts at level 1 with 75 health; each level adds 25 health (a worker),
# 10% speed, 15 acid, 20% soil, rocks and carrying; the bar fills from XP and the ant levels up on its own; taking a
# rival colony's nests, beating its champion and conquering it pay XP once each, worth a whole level; old saves get
# their earlier progress credited; and the level survives saving.

var failures: Array[String] = []
var game: Main

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)

func run() -> void:
	game = (load("res://main.tscn") as PackedScene).instantiate() as Main
	root.add_child(game)
	while bool(game.get("loading")):
		await process_frame
	for i in 10:
		await process_frame
	var u := game.upgrades
	var a := game.ant
	a.role = 0
	u.xp = 0
	u.counted.clear()
	u.check()   # (whatever the start already counts: the first biome)
	u.xp = 0
	u.apply_stats(false)
	check(u.level() == 1 and is_equal_approx(a.max_health, 75.0), "A new worker is not level 1 with 75 health (level %d, %d)." % [u.level(), a.max_health])
	var base_soil := a.soil_cap()
	var base_speed := a.stat("speed")
	for l in range(2, Upgrades.MAX_LEVEL + 1):
		var b := u.bar()
		u.gain(int(b[1]) - int(b[0]), "test")
		check(u.level() == l, "Filling the bar did not make level %d." % l)
		check(is_equal_approx(a.max_health, 75.0 + 25.0 * (l - 1)), "Level %d health is %d, not %d." % [l, a.max_health, 75 + 25 * (l - 1)])
		check(is_equal_approx(a.acid_max, 70.0 + 15.0 * (l - 1)), "Level %d acid is %d." % [l, a.acid_max])
		check(is_equal_approx(a.stat("speed"), base_speed * (0.9 + 0.1 * (l - 1)) / 0.9), "Level %d speed is wrong." % l)
		check(is_equal_approx(a.soil_cap(), base_soil * (1.0 + 0.2 * (l - 1))), "Level %d soil is wrong." % l)
		check(a.rock_cap() == Ant.WORKER_ROCK_CAP + (l - 1) and a.carry_max == 30 + 10 * (l - 1), "Level %d rocks or carrying are wrong." % l)
		check(is_equal_approx(a.health, a.max_health), "Levelling up did not add the new health.")
	u.gain(5000, "test")
	check(u.level() == Upgrades.MAX_LEVEL and u.maxed(), "The ant went past level 5.")
	a.role = 1
	u.apply_stats(false)
	check(is_equal_approx(a.max_health, 160.0 * 1.75) and a.rock_cap() == Ant.ROCK_CAP + 8, "A level 5 soldier is not 280 health and 20 rocks.")
	a.role = 0

	# A rival colony, conquered: once each, and worth more than the biggest level.
	u.xp = 0
	u.apply_stats(false)
	u.check()
	var before := u.xp
	var dom: Dominion = game.ant_colonies.list[1] if game.ant_colonies.list.size() > 1 else game.dominion
	for n in dom.nests:
		if n != dom.capital:
			n.dead = true
	u.check()
	check(u.xp - before == int(Upgrades.XP["nests"]) * (dom.nests.size() - 1), "Taking nests did not pay XP once each.")
	dom.warden_dead = true
	dom.capital.dead = true
	dom.conquer()
	u.check()
	u.check()
	var colony := u.xp - before
	check(colony >= int(Upgrades.LEVEL_XP.max()), "A conquered colony was worth only %d XP." % colony)
	check(u.level() >= 3, "Conquering a colony from scratch did not level the ant up (level %d)." % u.level())

	# Saving, and a save from before levels (earlier progress is credited once).
	var saved := u.save_state()
	var u2 := Upgrades.new()
	u2.m = game
	u2.restore_state(JSON.parse_string(JSON.stringify(saved)))
	check(u2.xp == u.xp and u2.level() == u.level(), "The level did not survive saving.")
	var u3 := Upgrades.new()
	u3.m = game
	root.add_child(u3)
	u3.restore_state({"levels": {"carry": 3}, "stats": {"kills": 40, "meals": 10}})
	u3.credit_wait = 0.0
	u3.finish_catch_up()
	var expect := 40 * Upgrades.KILL_XP + 10 * int(Upgrades.XP["meals"])
	check(u3.xp >= expect and not u3.catch_up, "An old save's progress was not credited (%d XP)." % u3.xp)
	var once := u3.xp
	u3.check()
	check(u3.xp == once, "An old save's progress was credited twice.")
	u3.free()
	# A save with XP from the first, more generous rates is counted again.
	var u4 := Upgrades.new()
	u4.m = game
	root.add_child(u4)
	u4.restore_state({"xp": 9999, "counted": {"days": 50}, "stats": {"kills": 10}})
	u4.finish_catch_up()
	check(u4.xp < 9999 and u4.xp >= 10 * Upgrades.KILL_XP and not u4.recount, "A save with old XP rates was not counted again (%d XP)." % u4.xp)
	check(u4.save_state()["rules"] == Upgrades.RULES, "Saves do not record the XP rates.")
	u4.free()
	u2.free()
	u.apply_stats(false)
	if failures.is_empty():
		print("[levels-test] PASS")
	else:
		for f in failures:
			push_error("[levels-test] " + f)
	quit(0 if failures.is_empty() else 1)
