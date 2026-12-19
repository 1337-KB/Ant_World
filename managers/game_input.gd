extends RefCounted

static func handle(game: Main, event: InputEvent) -> void:
	if game.settings_menu != null and game.settings_menu.is_open:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and game.settings_menu.waiting_for == "":
			game.close_settings()
		return   # the Esc menu is open, so other controls are off
	if event is InputEventKey and event.pressed and not event.echo:
		if game.hints != null:
			game.hints.key_pressed(event.keycode)
		if game.abilities.class_menu_open:
			if event.keycode == KEY_E and Engine.get_process_frames() == game.abilities.class_open_frame:
				return   # this is the same key press that just opened the menu
			if event.keycode == KEY_E or event.keycode == KEY_ESCAPE:
				game.abilities.close_class_menu()
			elif event.keycode == KEY_1:
				game.abilities.choose_role(0)
			elif event.keycode == KEY_2:
				game.abilities.choose_role(1)
			return
		if game.storage_ui.is_open:
			if event.keycode == KEY_E:
				if Engine.get_process_frames() == game.storage_open_frame:
					return   # this is the same key press that just opened the box
				game.dig.dig_lock = true
				game.storage_ui.close()
			return   # a box is open, so other controls are off
		if game.journal.is_open:
			game.journal.key(event.keycode)
			return   # the journal is open, so other controls are off
		if game.crafting.is_open and event.keycode != KEY_C:
			return   # the craft menu is open, so other controls are off
		if game.paint.text_layer.visible:
			if event.keycode == KEY_ESCAPE:
				game.paint._on_words(game.paint.words)
			return   # typing the words for a sign
		match event.keycode:
			KEY_ESCAPE:
				game.open_settings()
			KEY_ENTER, KEY_KP_ENTER:
				if game.mould.on:
					game.mould.dry_all()   # bake everything you have moulded near you
				elif game.paint.on:
					game.paint.ask_words()   # type the words for a sign
			KEY_X:
				if game.paint.on:
					game.paint.toggle_tool()   # spray or stencils
			KEY_B:
				game.dig.dig_lock = true
				if event.shift_pressed:
					game.mould.toggle()   # take out mud to mould, or put it away
					if game.mould.on:
						game.paint.on = false
				else:
					game.building.build_mode = not game.building.build_mode
					if game.building.build_mode:
						game.crafting.deselect()
						game.mould.on = false
						game.paint.on = false
			KEY_C:
				game.dig.dig_lock = true
				game.crafting.toggle_menu()
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
				game.dig.dig_lock = true
				var n: int = event.keycode - KEY_1
				if game.mould.on:
					game.mould.select_tool(n)
				elif game.paint.on:
					game.paint.select_pigment(n)
				elif game.planting.on:
					game.planting.select(n)
				elif game.building.build_mode:
					if n < game.PIECE_ORDER.size():
						game.building.selected = n
				else:
					game.crafting.select_slot(n)   # the wheel turns there; crafting.took_up says what you are holding once it settles
			KEY_R:
				if game.building.build_mode or game.crafting.held_type() != "":
					game.building.yaw += PI / 2.0   # turn the piece or item you are placing
				else:
					game.ui.toggle_resources()   # show every resource, or just the last one you used
			KEY_T:
				if event.shift_pressed:
					game.dig.dig_lock = true
					game.planting.toggle()   # take out your seeds, or put them away (planting.gd)
					if game.planting.on:
						game.paint.on = false
						game.mould.on = false
					return
				if not game.ant.eat_sugar():
					if int(game.ant.inventory["sugar"]) < Ant.EAT_COST:
						game.show_message("A meal takes %d sugar. You have %d." % [Ant.EAT_COST, int(game.ant.inventory["sugar"])])
					else:
						game.show_message("You are full and at full health.")
			KEY_Q:
				game.building.feed_queen()
			KEY_MINUS:
				game.gfx.cycle()
			KEY_EQUAL:
				game.dig.next_shape()   # tunnel and chamber shapes
			KEY_F4:
				game.gfx.probe()
			KEY_BRACKETLEFT:
				if game.mould.on:
					game.mould.wheel(false)   # the previous mould tool
				elif game.paint.on:
					game.paint.change_brush(-Painting.BRUSH_STEP)
				else:
					game.dig.change_brush(-game.BRUSH_STEP)
			KEY_BRACKETRIGHT:
				if game.mould.on:
					game.mould.wheel(true)    # the next mould tool
				elif game.paint.on:
					game.paint.change_brush(Painting.BRUSH_STEP)
				else:
					game.dig.change_brush(game.BRUSH_STEP)
			KEY_Y:
				game.abilities.craft_ammo()
			KEY_QUOTELEFT:
				game.targeting.toggle()
			KEY_I:
				game.targeting.cycle()
			KEY_V:
				if event.shift_pressed:
					game.abilities.toggle_ammo()
				else:
					game.abilities.throw_ammo()
			KEY_N:
				game.atmos.day_time = fposmod(game.atmos.day_time + 0.125, 1.0)
			KEY_M:
				if game.world_map.visible and event.shift_pressed:
					game.world_map.toggle_unexplored_preview()
				else:
					game.world_map.visible = not game.world_map.visible
			KEY_L:
				if game.pheromone.toggle():
					game.show_message("Pheromone trail ON. You are leaving a faint scent mist. Press L to stop.")
				else:
					game.show_message("Pheromone trail off. Your old trail fades over time.")
			KEY_O:
				game.pheromone.clear_trail()
				game.show_message("Your trail was wiped away.")
			KEY_P:
				if not event.shift_pressed:
					TermiteSoldier.passive = not TermiteSoldier.passive
					game.show_message("Termite soldiers are now passive. They will not attack." if TermiteSoldier.passive else "Termite soldiers are hostile again.")
			KEY_COMMA:
				Farm.cycle(game)
			KEY_Z:
				if game.world_map.visible:
					game.world_map.cycle_zoom()
				elif event.shift_pressed:
					game.mound_raid.use_scent()   # wear termite scent (mound_raid.gd)
				else:
					game.scent.smell()
			KEY_U:
				if game.progression.toggle_tracker():
					game.show_message("Termite tracker on. Its direction shows below the controls.")
				else:
					game.show_message("Termite tracker off.")
			KEY_TAB:
				game.progression.toggle()
			KEY_ALT:
				if not event.echo and not game.building.build_mode and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					game.crafting.arc.open_ring()   # hold Alt: the wheel, with its resources and paint tabs (hotbar_arc.gd)
			KEY_F5:
				game.save.save_now()
			KEY_F9:
				if event.shift_pressed:
					game.show_message("Starting a new world...")
					game.save.new_world()
			KEY_SEMICOLON:
				game.debug.force_worm()
			KEY_SLASH:
				game.debug.force_boss()
			KEY_PERIOD:
				game.debug.force_dragonfly()
			KEY_APOSTROPHE:
				if event.shift_pressed:
					game.weather.force_next()   # test: storm, sandstorm, snow, mist, clear (weather.gd)
				else:
					game.disasters.force()
			KEY_F7:
				game.raids.force()
			KEY_BACKSPACE:
				# What is the ant touching? (finds solid things you cannot see). Not F6: run from the editor, F5 to F8 are
				# Godot's own run, pause and stop keys.
				game.debug.probe_under()
			KEY_BACKSLASH:
				game.debug.teleport(-1 if event.shift_pressed else 1)
			KEY_F1:
				game.show_help = not game.show_help
			KEY_F3:
				game.perf.toggle()
			KEY_F2:
				# Hides one kind of thing at a time, to see what the graphics card spends its time on. (Not F5 to F8: run
				# from the editor, those are Godot's own run, pause and stop keys.)
				game.perf.cycle_hide()
			KEY_K:
				game.ant.respawn()
				game.show_message("Respawned at %s." % game.outposts.last_spot if is_instance_valid(game.queen) else "Respawned somewhere random. Place a queen to wake beside her.")

	if event is InputEventMouseButton and event.pressed:
		if game.crafting.is_open or game.storage_ui.is_open or game.abilities.class_menu_open or game.journal.is_open:
			return   # a menu is open, so clicks belong to it
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if event.shift_pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not game.building.build_mode:
				game.crafting.spin(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)   # Shift + wheel steps through the hotbar
				return
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and game.mould.on:
				game.mould.change_brush(Molding.BRUSH_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else -Molding.BRUSH_STEP)   # the wheel sets the brush size; [ ] pick the tool
			elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and game.paint.on:
				game.paint.wheel(event.button_index == MOUSE_BUTTON_WHEEL_UP)
			elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and game.planting.on:
				game.planting.wheel(event.button_index == MOUSE_BUTTON_WHEEL_UP)
			elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not game.building.build_mode:
				game.dig.change_brush(game.BRUSH_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else -game.BRUSH_STEP)
			return
		if event.button_index == MOUSE_BUTTON_MIDDLE and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			game.targeting.toggle()
			return
		# First click after the mouse was let go just recaptures it.
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if event.button_index == MOUSE_BUTTON_LEFT and game.hints != null:
			game.hints.dug()
		if game.planting.on and not game.building.build_mode and (event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT):
			game.planting.click(event.button_index == MOUSE_BUTTON_LEFT)   # plant, or pull up what you planted
			return
		if game.building.build_mode:
			game.dig.dig_lock = true
			if event.button_index == MOUSE_BUTTON_LEFT:
				game.building.place_piece()
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				game.building.remove_piece()
		elif game.crafting.held_type() != "" and game.crafting.held_type() != "umbrella" and game.crafting.held_type() != "leaf_boat":
			game.dig.dig_lock = true
			if event.button_index == MOUSE_BUTTON_LEFT:
				game.building.place_item()
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				game.building.pick_up_item()
