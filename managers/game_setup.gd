extends RefCounted

static func setup_world(game: Main) -> void:
	game.settings = Settings.new()
	game.settings.setup(game)
	game.get_tree().root.add_child.call_deferred(game.settings)   # last under the root, so it sees each key first
	game.stream.setup(game)
	game.atmos.setup(game)
	game.gfx.setup(game)
	game.pop.setup(game)
	game.ui.setup(game)
	game.building.setup(game)
	game.abilities.setup(game)
	game.targeting.setup(game)
	game.dig.setup(game)
	game.add_child(game.cover)
	game.cover.setup(game)
	game.planting = Planting.new()
	game.add_child(game.planting)
	game.planting.setup(game)
	game.disasters.setup(game)
	game.raids.setup(game)
	game.water.setup(game)
	game.terrain.setup(game)
	game.content.setup(game)
	game.hill_grass.setup(game)
	game.perf.setup(game)
	game.save.setup(game)
	game.progression.setup(game)
	game.add_child(game.progression)
	game.journal.setup(game)
	game.add_child(game.journal)
	game.add_child(game.water)
	game.add_child(game.content)
	game.add_child(game.save)
	game.atmos.setup_environment()
	game.ui.setup_crosshair()
	game.ui.setup_hud()
	game.ui.setup_map()
	game.terrain.setup_noise()
	game.rival.setup(game)     # where the first red ants' nest stands (needs the terrain's noise)
	game.dominion.setup(game)  # and where the rest of their nests stand
	game.ant_colonies.setup(game)   # and the other biomes' colonies, each a different kind of ant

static func setup_player_and_systems(game: Main) -> void:
	game.save.load_file()      # reads your save, if there is one
	game.save.restore_early()  # destroyed colonies, time of day
	if game.save.has_save:
		game.cover.restore_state(game.save.data.get("cover", {}))   # before any scenery is built over it
		game.planting.restore_state(game.save.data.get("planting", {}))
	game.stream.setup_terrain_material()
	game.building.setup_ghost()

	game.stream.generate_terrain()

	game.create_storage()

	game.ant = Ant.new()
	game.add_child(game.ant)
	FootGround.skip = [game.ant.get_rid()]   # creatures' feet never stand on you (foot_ground.gd)
	Campfire.player = game.ant   # campfires show "[E] relight" or "[E] add fiber" when you are beside them
	game.pheromone = Pheromone.new()
	game.pheromone.ant = game.ant
	game.pheromone.home_at = func(p: Vector3) -> Vector3: return game.outposts.home_from(p) if game.outposts != null else game.ant.spawn_point
	game.add_child(game.pheromone)
	game.springs = Springs.new()
	game.springs.setup(game)
	game.add_child(game.springs)
	game.travel = Travel.new()
	game.add_child(game.travel)
	game.travel.setup(game)
	game.weather = Weather.new()
	game.add_child(game.weather)
	game.weather.setup(game)
	game.ambience = Ambience.new()
	game.add_child(game.ambience)
	game.ambience.setup(game)
	game.gathering = Gathering.new()
	game.add_child(game.gathering)
	game.gathering.setup(game)
	game.scent = Scent.new()
	game.add_child(game.scent)
	game.scent.setup(game)
	game.mound_raid = MoundRaid.new()
	game.add_child(game.mound_raid)
	game.mound_raid.setup(game)
	game.rafting = Rafting.new()
	game.add_child(game.rafting)
	game.rafting.setup(game)
	game.outposts = Outposts.new()
	game.add_child(game.outposts)
	game.outposts.setup(game)
	game.rides = CreatureRides.new()
	game.add_child(game.rides)
	game.rides.setup(game)
	game.sleeping = Sleeping.new()
	game.add_child(game.sleeping)
	game.sleeping.setup(game)
	game.upgrades = Upgrades.new()
	game.add_child(game.upgrades)
	game.upgrades.setup(game)
	game.xp_bar = XpBar.new()
	game.xp_bar.setup(game)
	game.add_child(game.xp_bar)
	game.settling = Settling.new()
	game.add_child(game.settling)
	game.settling.setup(game)
	game.speed_feel = SpeedFeel.new()
	game.add_child(game.speed_feel)
	game.speed_feel.setup(game)
	game.mould = Molding.new()
	game.add_child(game.mould)
	game.mould.setup(game)
	if game.save.has_save:
		game.mould.restore_state(game.save.data.get("sculpt", {}))
	game.paint = Painting.new()
	game.add_child(game.paint)
	game.paint.setup(game)
	if game.save.has_save:
		game.paint.restore_state(game.save.data.get("signs", {}))
	Woodlands.setup(game)   # each woodland's own ground, grass and light (woodlands.gd)
	game.hiding = Hiding.new()
	game.hiding.setup(game, game.ant)
	game.add_child(game.hiding)
	var rustle = preload("res://managers/sound/bush_rustle.gd").new()   # leaves rustling as you push through bushes
	rustle.setup(game, game.ant)
	game.add_child(rustle)
	var steps = preload("res://managers/sound/ant_steps.gd").new()   # the feather-light patter of the ant's legs
	steps.setup(game, game.ant)
	game.add_child(steps)
	game.sky_life = SkyLife.new()
	game.add_child(game.sky_life)
	game.butterflies = Butterflies.new()   # over the plains by day (butterflies.gd)
	game.butterflies.m = game
	game.add_child(game.butterflies)
	game.swamp_life = SwampLife.new()
	game.add_child(game.swamp_life)
	game.swamp_life.setup(game)
	game.tundra_life = TundraLife.new()
	game.add_child(game.tundra_life)
	game.tundra_life.setup(game)
	game.desert_bloom = DesertBloom.new()
	game.add_child(game.desert_bloom)
	game.desert_bloom.setup(game)
	game.cold = Cold.new()
	game.add_child(game.cold)
	game.cold.setup(game)

static func setup_view_and_controls(game: Main) -> void:
	# The detailed ground reaches 84 to 276 units. A medium-detail picture (grid of 8)
	# out to 560, and past that a coarse one (grid of 16) to the horizon. Each is drawn lower than the
	# one inside it, so the finer one always wins where they overlap.
	# Keep the backing grid continuous. Its opening follows the ant each
	# frame, independently of the slower, snapped grid rebuilds.
	game.mid_terrain = game.make_far_terrain(560.0, 8.0, 0.0, 2.5, 40.0, 48.0, 0.14, false)
	game.far_terrain = game.make_far_terrain(900.0, 16.0, 440.0, 4.0, 64.0, 480.0, 0.55, true)
	game.atmos.setup_headlamp()   # needs the ant's camera, which exists once the ant is in the scene
	game.gfx.start()              # same: it adds depth of field and floating dust to that camera
	game.settings_menu = load("res://ui/settings_menu.gd").new()
	game.add_child(game.settings_menu)
	game.settings_menu.setup(game.settings)
	game.settings_menu.on_resume = game.close_settings
	game.settings_menu.on_save = func(): game.save.save_now()
	game.settings_menu.on_journal = func():
		game.close_settings()
		game.journal.toggle()
	game.settings_menu.on_quit = func():
		game.save.save_now(false, true)
		game.get_tree().quit()
	game.hints = Hints.new()
	game.add_child(game.hints)
	game.hints.setup(game)
	game.settings.apply_all()
	game.ant.position = game.storage_pos + Vector3(-6, 15, 0)
	game.ant.deposit_requested.connect(game._on_deposit)
	game.ant.respawned.connect(game._on_respawned)
	game.ant.water_surface = game.water.water_surface_at
	game.ant.movement_ready = game.player_movement_ready

	game.debug.setup(game)
	game.debug.print_nearest_mounds()
	game.debug.print_nearest_lakes()
	game.debug.print_nearest_farms()
	if game.save.has_save:
		game.save.restore_ant()
		game.save.restore_map()
	game.crafting = Crafting.new()
	game.crafting.outposts = game.outposts
	game.crafting.ant = game.ant
	game.add_child(game.crafting)
	game.umbrella = preload("res://managers/umbrella.gd").new()
	game.add_child(game.umbrella)
	game.umbrella.setup(game)
	game.crafting.crafted.connect(func(type: String):
		if type == "umbrella":
			game.umbrella.made())
	game.crafting.arc.paint = game.paint   # the wheel's paint tab picks dye colours and takes out the dye (hotbar_arc.gd)
	game.crafting.arc.game = game
	game.crafting.took_up.connect(func(t: String):
		if t == "umbrella":
			game.show_message("Leaf umbrella open. Rain can't hurt you.")
		elif t == "leaf_boat":
			game.show_message("Your leaf boat. Stand at the water's edge (or swim) and press E to launch it.")
		else:
			game.show_message("Holding %s. Left click to place it." % Crafting.RECIPES[t]["label"]))
	game.storage_ui = StorageUI.new()
	game.storage_ui.ant = game.ant
	game.add_child(game.storage_ui)
	game.crafting.progression = game.progression
	game.save.restore_crafting()
	game.compass.setup(game)
	game.add_child(game.compass)
	game.abilities.setup_spray()
	game.abilities.build_class_menu()
	game.abilities.setup_douse()
	game.ant.plate_broke.connect(func(): game.show_message("A shell plate cracked and fell off. %s" % ("%d left." % game.ant.armor if game.ant.armor > 0 else "Craft a new one from shells.")))
	game.ant.died.connect(func():
		if game.ant.starved:
			game.ant.starved = false
			game.show_message("You starved. You woke at %s. Carry sugar and eat it with [T]." % game.outposts.last_spot)
		else:
			game.show_message("You were killed. You woke at %s." % game.outposts.last_spot + ("" if is_instance_valid(game.queen) else " Place a queen to wake beside her.")))
	game.ant.dash_hit_creature.connect(func(_c): game.show_message("Dash hit!"))
	game.ant.leech_on.connect(func(n: int): game.show_message("A leech latched on! (%d) It drains your health. Eat sugar [T] to get it off, and keep out of the swamp water: cross it in a leaf boat (craft menu)." % n))
	game.crafting.crafted.connect(func(t: String):
		if t != "umbrella":   # the umbrella says its own (umbrella.gd made())
			game.show_message(("You are wearing %d shell plate(s)." % game.ant.armor) if t == "shell_armor" else ("Crafted %s. It is in your hotbar." % Crafting.RECIPES[t]["label"])))
