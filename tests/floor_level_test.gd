extends SceneTree

class TestMain extends Main:
	var message := ""
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func show_message(text: String) -> void:
		message = text

class TestAnt extends Ant:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

class TestContent extends Content:
	func surface_snapshot(_point: Vector3, _radius: float) -> Array:
		return []
	func lift_from(_snap: Array) -> void:
		pass
	func wake_pickups(_point: Vector3, _radius: float) -> void:
		pass

class TestStream extends Streaming:
	var marked: Array = []
	var remeshed: Array = []
	func mark_edited(chunks: Array) -> void:
		marked = chunks
		super(chunks)
	func queue_remesh(chunks: Array, _point: Vector3) -> void:
		remeshed = chunks

class TestWater extends Water:
	var dirtied := false
	func mark_water_dirty(_point: Vector3, _radius: float) -> void:
		dirtied = true

class TestPiece extends Piece:
	func _ready() -> void:
		pass

class TestChamberDigging extends Digging:
	var blocked := false
	func chamber_target() -> Dictionary:
		var width: float = CHAMBER_WIDTHS[chamber_size]
		return {"center": Vector3(8, -10, 8), "forward": Vector3.FORWARD, "width": width,
			"depth": width * (1.5 if chamber_shape() == 2 else 1.0)}
	func chamber_problem(_target: Dictionary) -> String:
		return "Protected ground." if blocked else ""

class TestChamberTerrain extends Terrain:
	var surface := 100.0
	func ground_height(_x: float, _z: float, _w: PackedFloat32Array = PackedFloat32Array()) -> float:
		return surface

class TestChamberSafety extends Digging:
	var protected_at := Vector3.INF
	func is_protected(point: Vector3, radius: float) -> bool:
		return point.distance_to(protected_at) < radius

class TestChamberPreview extends Digging:
	var no_wall := true
	var blocked := false
	var target_center := Vector3(8, -10, 8)
	func chamber_target() -> Dictionary:
		if no_wall:
			return {}
		return {"center": target_center, "forward": Vector3.FORWARD, "width": 4.0, "depth": 4.0}
	func chamber_problem(_target: Dictionary) -> String:
		return "Protected ground." if blocked else ""

class TestPreviewWorld extends World:
	var hit: Variant = null
	func raycast(_origin: Vector3, _dir: Vector3, _max_dist: float, _step: float = 0.1) -> Variant:
		return hit

var failures: Array[String] = []
var carved_count := 0
const CENTER := Vector3(8, -10.25, 8)

func _initialize() -> void:
	call_deferred("run")

func make_floor(height: float = CENTER.y) -> World:
	var world := World.new()
	for x in range(2, 15):
		for z in range(2, 15):
			var floor_height := height + (0.7 if x < 8 else -0.7)
			for y in range(floori(height) - 3, ceili(height) + 4):
				var d := clampf(floor_height - y, -1.0, 1.0)
				world.set_voxel(x, y, z, d, Blocks.STONE if d > 0.0 else Blocks.AIR)
	return world

func make_wall(normal: Vector3, center: Vector3 = CENTER) -> World:
	var world := World.new()
	for x in range(1, 16):
		for z in range(1, 16):
			for y in range(floori(center.y) - 6, ceili(center.y) + 6):
				var bump := 0.7 if y < ceili(center.y) else -0.7
				var d := clampf(-(Vector3(x, y, z) - center).dot(normal) + bump, -1.0, 1.0)
				world.set_voxel(x, y, z, d, Blocks.STONE if d > 0.0 else Blocks.AIR)
	return world

func make_chamber_ground() -> World:
	var world := World.new()
	for x in range(-4, 21):
		for z in range(-4, 21):
			for y in range(-12, -3):
				world.set_voxel(x, y, z, 1.0, Blocks.STONE)
	return world

func run() -> void:
	for shape in ["round", "rectangular", "oval"]:
		var room := make_chamber_ground()
		var depth := 6.0 if shape == "oval" else 4.0
		var dirty_room := room.dig_chamber(Vector3(8, -10, 8), Vector3.FORWARD, 4.0, depth, 5.0, shape == "rectangular")
		check(not dirty_room.is_empty() and room.last_removed > 0.0, "A chamber must remove ground: " + shape)
		check(room.get_density(8, -9, 8) < 0.0 and is_zero_approx(room.get_density(8, -10, 8)) and room.get_density(8, -11, 8) > 0.0, "A chamber must carve above a level floor: " + shape)
		if shape == "round":
			check(room.get_density(11, -8, 11) > 0.0, "A round room must not carve its bounding-box corners.")
		elif shape == "rectangular":
			check(room.get_density(11, -8, 11) < 0.0, "A rectangular room must carve its corners.")
		else:
			check(room.get_density(8, -9, 13) < 0.0 and room.get_density(13, -9, 8) > 0.0, "An oval room must extend along its forward axis.")
	var rotated_room := make_chamber_ground()
	rotated_room.dig_chamber(Vector3(8, -10, 8), Vector3.RIGHT, 4.0, 6.0, 5.0, false)
	check(rotated_room.get_density(13, -9, 8) < 0.0 and rotated_room.get_density(8, -9, 13) > 0.0, "Rotating an oval must rotate its excavation.")
	var pending_room := make_chamber_ground()
	pending_room.chunks.erase(Vector3i(0, -1, 0))
	pending_room.pending_below[Vector2i(0, 0)] = 0
	check(pending_room.dig_chamber(Vector3(8, -10, 8), Vector3.FORWARD, 4.0, 4.0, 5.0, false).is_empty() and is_equal_approx(pending_room.get_density(17, -9, 8), 1.0), "Pending ground must reject the entire chamber.")
	var bedrock_room := make_chamber_ground()
	check(bedrock_room.dig_chamber(Vector3(8, World.BEDROCK_Y, 8), Vector3.FORWARD, 4.0, 4.0, 5.0, false).is_empty(), "A chamber intersecting bedrock must be rejected.")
	var world := make_floor()
	world.carved.connect(func(_lo: Vector3, _hi: Vector3) -> void: carved_count += 1)
	var old_edge := world.get_density(11, -10, 8)
	var plan := world.plan_floor_level(CENTER, 3.5)
	check(float(plan["added"]) > 0.0 and float(plan["removed"]) > 0.0, "Leveling must both cut bumps and fill dips.")
	var dirty := world.apply_floor_level(plan)
	check(not dirty.is_empty() and carved_count == 1, "Cutting must mark chunks and notify carve listeners.")
	for x in range(7, 10):
		for z in range(7, 10):
			check(absf(world.sample_density(Vector3(x, CENTER.y, z))) < 0.001, "The central floor must be flat at the selected height.")
	var target_edge := clampf(CENTER.y + 10.0, -1.0, 1.0)
	var edge := world.get_density(11, -10, 8)
	check(absf(edge - old_edge) > 0.001 and absf(edge - target_edge) > 0.001, "The brush edge must blend into the existing ground.")
	var second := world.plan_floor_level(CENTER + Vector3(2, 0, 0), 3.5)
	world.apply_floor_level(second)
	check(absf(world.sample_density(CENTER + Vector3(2, 0, 0))) < 0.001, "A continuing stroke must retain the selected height.")

	var low_roof := World.new()
	for x in range(2, 15):
		for z in range(2, 15):
			var floor_height := CENTER.y + (0.7 if x < 8 else -0.7)
			for y in range(-14, -6):
				var d := clampf(maxf(floor_height - y, y + 8.95), -1.0, 1.0)
				low_roof.set_voxel(x, y, z, d, Blocks.STONE if d > 0.0 else Blocks.AIR)
	var roof_before := low_roof.get_density(8, -8, 8)
	check(low_roof.sample_density(CENTER + Vector3.UP * World.LEVEL_HALF_HEIGHT) > 0.0, "The low-ceiling test must start inside the roof.")
	var roof_plan := low_roof.plan_floor_level(CENTER, 3.5)
	check(not roof_plan["edits"].is_empty(), "A low ceiling must not prevent leveling the floor.")
	low_roof.apply_floor_level(roof_plan)
	check(absf(low_roof.sample_density(CENTER)) < 0.001, "Leveling under a low ceiling must flatten the floor.")
	check(is_equal_approx(low_roof.get_density(8, -8, 8), roof_before), "Leveling must preserve the ceiling.")

	var bottom := make_floor(World.BEDROCK_Y + 0.25)
	var bedrock_plan := bottom.plan_floor_level(Vector3(8, World.BEDROCK_Y + 0.25, 8), 3.5)
	for pos: Vector3i in bedrock_plan["edits"]:
		check(pos.y >= World.BEDROCK_Y, "Leveling must not edit bedrock.")
	var pending := World.new()
	pending.pending_below[Vector2i(0, 0)] = 0
	var pending_plan := pending.plan_floor_level(CENTER, 3.5)
	check(pending_plan["edits"].is_empty(), "Ungenerated underground chunks must not be changed.")

	for normal in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3(1, 0, 1).normalized()]:
		var wall := make_wall(normal)
		var wall_plan := wall.plan_wall_level(CENTER, 3.5, normal)
		check(float(wall_plan["added"]) > 0.0 and float(wall_plan["removed"]) > 0.0, "A wall must cut bumps and fill dips: " + str(normal))
		var wall_carves := [0]
		wall.carved.connect(func(_lo: Vector3, _hi: Vector3) -> void: wall_carves[0] += 1)
		check(not wall.apply_floor_level(wall_plan).is_empty(), "A wall edit must mark changed chunks.")
		check(wall_carves[0] == 1, "Cutting a wall must notify carve listeners.")
		for y in [-11, -10]:
			var on_plane := Vector3(CENTER.x, y, CENTER.z)
			check(absf(wall.sample_density(on_plane)) < 0.001, "A wall must be vertical and flat at the selected plane: " + str(normal))
		var tangent := Vector3(-normal.z, 0, normal.x)
		var stroke_center := CENTER + tangent * 2.0 + Vector3.UP
		wall.apply_floor_level(wall.plan_wall_level(stroke_center, 3.5, normal))
		check(absf(wall.sample_density(stroke_center)) < 0.02, "A continuing wall stroke must retain its plane.")
	var angled_center := Vector3(8.35, -10.25, 8.4)
	for normal in [Vector3(0.9, 0, 0.4).normalized(), Vector3(-0.4, 0, 0.9).normalized()]:
		var wall := make_wall(normal, angled_center)
		wall.apply_floor_level(wall.plan_wall_level(angled_center, 3.5, normal))
		var tangent := Vector3(-normal.z, 0, normal.x)
		for side in [-0.75, 0.0, 0.75]:
			var on_plane: Vector3 = angled_center + tangent * side + Vector3.UP * 0.25
			var density := wall.sample_density(on_plane)
			check(absf(density) < 0.1, "An angled wall must be flat between voxel samples: %s" % density)
	var narrow_wall := make_wall(Vector3.RIGHT)
	for x in range(7, 12):
		for y in range(-14, -6):
			for z in range(4, 13):
				var d := maxf(narrow_wall.get_density(x, y, z), clampf(float(x) - 8.7, -1.0, 1.0))
				narrow_wall.set_voxel(x, y, z, d, Blocks.STONE if d > 0.0 else Blocks.AIR)
	var opposite_before := narrow_wall.get_density(9, -10, 8)
	narrow_wall.apply_floor_level(narrow_wall.plan_wall_level(CENTER, 3.5, Vector3.RIGHT))
	check(is_equal_approx(narrow_wall.get_density(9, -10, 8), opposite_before), "Leveling a wall must preserve an opposing wall.")
	var pending_wall := pending.plan_wall_level(CENTER, 3.5, Vector3.RIGHT)
	check(pending_wall["edits"].is_empty(), "Wall leveling must not edit pending chunks.")
	var low_center := Vector3(CENTER.x, World.BEDROCK_Y + 0.25, CENTER.z)
	var low_wall := make_wall(Vector3.RIGHT, low_center)
	var wall_bedrock_plan := low_wall.plan_wall_level(low_center, 3.5, Vector3.RIGHT)
	check(not wall_bedrock_plan["edits"].is_empty(), "The bedrock wall test must have editable ground.")
	for pos: Vector3i in wall_bedrock_plan["edits"]:
		check(pos.y >= World.BEDROCK_Y, "Wall leveling must not edit bedrock.")

	var game := TestMain.new()
	root.add_child(game)
	game.ant = TestAnt.new()
	game.add_child(game.ant)
	game.ant.position = Vector3(20, 0, 20)
	game.world = make_floor()
	game.content.free()
	game.content = TestContent.new()
	var stream := TestStream.new()
	game.stream = stream
	stream.setup(game)
	game.save.setup(game)
	for cp: Vector3i in game.world.chunks:
		var chunk: Chunk = game.world.chunks[cp]
		game.save.base[cp] = [chunk.density.duplicate(), chunk.material.duplicate()]
	var water := TestWater.new()
	game.water.free()
	game.water = water
	var digging := Digging.new()
	digging.setup(game)
	digging.brush = 3.5
	var selector := Digging.new()
	selector.setup(game)
	var tunnel_brush := selector.brush
	for index in range(1, TunnelShapes.NAMES.size()):
		selector.next_shape()
		check(selector.shape == index and not selector.chamber_selected(), "The existing tunnel shapes must remain in their original order.")
	selector.dig_hold = 1.0
	selector.has_last_dig = true
	selector.next_shape()
	check(selector.chamber_selected() and selector.chamber_shape() == 0 and selector.dig_lock and selector.dig_hold < 0.0 and not selector.has_last_dig, "Entering chamber selection must end the current dig and require a fresh click.")
	for index in range(Digging.CHAMBER_NAMES.size()):
		check(selector.chamber_selected() and selector.chamber_shape() == index and game.message.contains(Digging.CHAMBER_NAMES[index]), "Each chamber must appear in the existing shape cycle.")
		selector.next_shape()
	check(selector.shape == 0 and not selector.chamber_selected() and selector.dig_lock, "Cycling past the chambers must return to the round tunnel safely.")
	selector.shape = TunnelShapes.NAMES.size()
	selector.change_brush(0.5)
	check(selector.chamber_size == 1 and is_equal_approx(selector.brush, tunnel_brush), "Changing chamber size must preserve the tunnel brush size.")
	check(digging.level_surface_normal(CENTER, Vector3.DOWN) == Vector3.UP, "Aimed floors must retain horizontal leveling.")
	var costs := game.world.plan_floor_level(CENTER, digging.brush)
	var before := game.world.get_density(8, -10, 8)
	game.ant.soil = 0.0
	game.ant.water = 100.0
	digging.level_surface(CENTER)
	check(float(costs["added"]) > float(costs["removed"]), "The resource test requires more fill than cut.")
	if float(costs["added"]) > float(costs["removed"]):
		check(game.message.contains("soil") and is_equal_approx(game.world.get_density(8, -10, 8), before), "Insufficient soil must leave terrain unchanged.")
	game.ant.soil = 100.0
	game.ant.water = 0.0
	digging.level_surface(CENTER)
	check(game.message.contains("water") and is_equal_approx(game.world.get_density(8, -10, 8), before), "Insufficient water must leave terrain unchanged.")
	game.ant.position = CENTER
	game.ant.water = 100.0
	digging.level_surface(CENTER)
	check(game.message.contains("way") and is_equal_approx(game.world.get_density(8, -10, 8), before), "Leveling must not bury the player.")
	game.ant.position = Vector3(20, 0, 20)
	var piece := TestPiece.new()
	game.add_child(piece)
	piece.position = CENTER
	Registry.add(piece, "pieces")
	digging.level_surface(CENTER)
	check(game.message.contains("placed items") and is_equal_approx(game.world.get_density(8, -10, 8), before), "Leveling must not bury placed items.")
	piece.free()
	var expected_soil := minf(game.ant.soil_cap(), game.ant.soil + (float(costs["removed"]) - float(costs["added"])) * Main.SOIL_PER_VOLUME)
	var expected_water := game.ant.water - float(costs["added"]) * Digging.WATER_PER_FILL
	digging.level_surface(CENTER)
	check(is_equal_approx(game.ant.soil, expected_soil) and is_equal_approx(game.ant.water, expected_water), "Soil and water costs must match the applied cut and fill.")
	check(not stream.marked.is_empty() and stream.marked == stream.remeshed and water.dirtied, "Terrain edits must be saved, remeshed, and notify water.")
	var cp := World.world_to_chunk(8, -10, 8)
	check(game.save.dirty_chunks.has(cp), "The changed chunk must be marked for saving.")
	var saved := game.save.change_of(cp, game.world.get_chunk(cp))
	var leveled_density := game.world.get_density(8, -10, 8)
	var leveled_material := game.world.get_material(8, -10, 8)
	game.world = World.new()
	game.save.saved_chunks[cp] = saved
	check(game.save.apply_saved_chunk(cp), "The changed chunk must be restorable.")
	check(is_equal_approx(game.world.get_density(8, -10, 8), leveled_density) and game.world.get_material(8, -10, 8) == leveled_material, "Restoring must preserve the leveled terrain.")
	game.world = World.new()
	digging.level_surface(CENTER)
	check(game.message.contains("No open surface"), "An unavailable floor must produce guidance rather than silently doing nothing.")
	var wall_normal := Vector3(1, 0, 1).normalized()
	game.world = make_wall(wall_normal)
	game.save.base.clear()
	for wall_cp: Vector3i in game.world.chunks:
		var wall_chunk: Chunk = game.world.chunks[wall_cp]
		game.save.base[wall_cp] = [wall_chunk.density.duplicate(), wall_chunk.material.duplicate()]
	var detected_normal := digging.level_surface_normal(CENTER, -wall_normal)
	check(detected_normal.dot(wall_normal) > 0.99 and absf(detected_normal.y) < 0.001, "Aiming at a bumpy wall must choose a vertical plane.")
	digging.level_origin = CENTER
	digging.level_normal = wall_normal
	var projected := digging.project_level_point(CENTER + wall_normal * 2.0 + Vector3.UP)
	check(absf((projected - CENTER).dot(wall_normal)) < 0.001 and is_equal_approx(projected.y, CENTER.y + 1.0), "Wall strokes must project onto the original vertical plane.")
	game.ant.position = CENTER + wall_normal
	digging.level_surface(CENTER, wall_normal)
	check(game.message.contains("way"), "Wall leveling must protect the player.")
	game.ant.position = Vector3(20, 0, 20)
	var wall_piece := TestPiece.new()
	game.add_child(wall_piece)
	wall_piece.position = CENTER + Vector3.UP * 3.0
	Registry.add(wall_piece, "pieces")
	digging.level_surface(CENTER, wall_normal)
	check(game.message.contains("placed items"), "Wall leveling must protect nearby placed items.")
	wall_piece.free()
	var wall_costs := game.world.plan_wall_level(CENTER, digging.brush, wall_normal)
	var wall_before := game.world.get_density(8, -10, 8)
	check(float(wall_costs["added"]) > float(wall_costs["removed"]), "The wall resource test requires more fill than cut.")
	game.ant.soil = 0.0
	game.ant.water = 100.0
	digging.level_surface(CENTER, wall_normal)
	check(game.message.contains("soil") and is_equal_approx(game.world.get_density(8, -10, 8), wall_before), "A wall must not change without enough soil.")
	game.ant.soil = 100.0
	game.ant.water = 0.0
	digging.level_surface(CENTER, wall_normal)
	check(game.message.contains("water") and is_equal_approx(game.world.get_density(8, -10, 8), wall_before), "A wall must not change without enough water.")
	game.ant.water = 100.0
	stream.marked = []
	stream.remeshed = []
	water.dirtied = false
	var wall_expected_soil := minf(game.ant.soil_cap(), game.ant.soil + (float(wall_costs["removed"]) - float(wall_costs["added"])) * Main.SOIL_PER_VOLUME)
	var wall_expected_water := game.ant.water - float(wall_costs["added"]) * Digging.WATER_PER_FILL
	digging.level_surface(CENTER, wall_normal)
	check(is_equal_approx(game.ant.soil, wall_expected_soil) and is_equal_approx(game.ant.water, wall_expected_water), "Wall leveling must use the same soil and water accounting.")
	check(not stream.marked.is_empty() and stream.marked == stream.remeshed and water.dirtied, "Wall edits must be saved, remeshed, and notify water.")
	var wall_cp := World.world_to_chunk(8, -10, 8)
	var saved_wall := game.save.change_of(wall_cp, game.world.get_chunk(wall_cp))
	var leveled_wall_density := game.world.get_density(8, -10, 8)
	game.world = World.new()
	game.save.saved_chunks[wall_cp] = saved_wall
	check(game.save.apply_saved_chunk(wall_cp) and is_equal_approx(game.world.get_density(8, -10, 8), leveled_wall_density), "Restoring must preserve a leveled wall.")
	game.world = make_chamber_ground()
	game.save.base.clear()
	for room_cp: Vector3i in game.world.chunks:
		var room_chunk: Chunk = game.world.chunks[room_cp]
		game.save.base[room_cp] = [room_chunk.density.duplicate(), room_chunk.material.duplicate()]
	var chamber := TestChamberDigging.new()
	chamber.setup(game)
	var terrain := TestChamberTerrain.new()
	game.terrain = terrain
	var safety := TestChamberSafety.new()
	safety.setup(game)
	var target := chamber.chamber_target()
	for cx in range(-1, 2):
		for cz in range(-1, 2):
			stream.col_data[Vector2i(cx, cz)] = true
	check(safety.chamber_problem(target) == "", "A loaded, deep chamber without protected ground must be allowed.")
	safety.protected_at = Vector3(12, -7.5, 12)
	check(safety.chamber_problem(target).contains("Protected"), "Protected ground at the chamber edge must reject placement.")
	safety.protected_at = Vector3.INF
	terrain.surface = -7.0
	check(safety.chamber_problem(target).contains("above"), "Chambers must retain ground over their roof.")
	terrain.surface = 100.0
	game.world.pending_below[Vector2i(0, 0)] = 0
	game.world.chunks.erase(Vector3i(0, -1, 0))
	check(safety.chamber_problem(target).contains("loading"), "Pending ground must reject chamber placement.")
	game.world = make_chamber_ground()
	game.save.base.clear()
	for room_cp: Vector3i in game.world.chunks:
		var room_chunk: Chunk = game.world.chunks[room_cp]
		game.save.base[room_cp] = [room_chunk.density.duplicate(), room_chunk.material.duplicate()]
	chamber.blocked = true
	chamber.excavate_chamber()
	check(game.message.contains("Protected") and game.world.get_density(8, -9, 8) == 1.0, "Blocked chambers must leave terrain unchanged.")
	chamber.blocked = false
	game.ant.soil = 0.0
	game.ant.model = AntModel.new()
	var progress_root := Control.new()
	game.add_child(progress_root)
	progress_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.ui.hud = Label.new()
	progress_root.add_child(game.ui.hud)
	game.ui.setup_excavation_progress(progress_root)
	game.ui.update_excavation_progress(0.0)
	check(not game.ui.excavation_panel.visible, "Chamber progress must stay hidden when not excavating.")
	stream.marked = []
	stream.remeshed = []
	water.dirtied = false
	chamber.excavate_chamber()
	check(chamber.chamber_working() and game.ant.model.dig_duration >= 3.0 and game.ant.model.dig_cycles > 1, "A chamber must begin a multi-second animated excavation sequence.")
	game.ui.update_excavation_progress(0.0)
	check(game.ui.excavation_panel.visible and is_zero_approx(game.ui.excavation_bar.value) and game.ui.excavation_label.text == "Carving chamber...", "A chamber must show its carving alert and an empty progress bar at the start.")
	var initial_soil := game.ant.soil
	var pending_count := chamber.jobs.size()
	chamber.excavate_chamber()
	check(chamber.jobs.size() == pending_count, "Repeated chamber clicks must not overlap excavation jobs.")
	var chamber_duration := game.ant.model.dig_duration
	chamber.run_jobs(chamber_duration * 0.5)
	game.ui.update_excavation_progress(0.0)
	check(chamber.chamber_working() and game.ant.soil >= initial_soil, "A chamber must excavate progressively rather than finishing instantly.")
	check(is_equal_approx(game.ui.excavation_bar.value, 0.5) and game.ui.excavation_label.text == "Carving chamber...", "Progress must match the running excavation, without a premature ready alert.")
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() > 0:
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(arguments[0]) == OK, "Could not save the requested chamber HUD preview.")
	game.ui.hud.hide()
	game.ui.update_excavation_progress(0.0)
	check(not game.ui.excavation_panel.visible, "Chamber progress must respect HUD visibility while a menu is open.")
	game.ui.hud.show()
	chamber.run_jobs(chamber_duration * 0.5)
	game.ui.update_excavation_progress(0.0)
	check(not chamber.chamber_working() and game.message.contains("Chamber ready!"), "A chamber must report completion only after excavation finishes.")
	check(game.ui.excavation_panel.visible and is_equal_approx(game.ui.excavation_bar.value, 1.0)
		and game.ui.excavation_label.text == "Chamber ready!" and game.ui.chamber_sound.playing, "Finishing a chamber must show 100 percent, the ready alert and a completion sound.")
	game.ui.update_excavation_progress(1.6)
	check(not game.ui.excavation_panel.visible, "The completed chamber alert must dismiss itself.")
	check(game.ant.soil <= game.ant.soil_cap(), "Chamber soil must respect the normal capacity.")
	check(not stream.marked.is_empty() and stream.marked == stream.remeshed and water.dirtied, "Chambers must be saved, remeshed, and notify water.")
	var room_cp := World.world_to_chunk(8, -9, 8)
	var saved_room := game.save.change_of(room_cp, game.world.get_chunk(room_cp))
	var room_density := game.world.get_density(8, -9, 8)
	game.world = World.new()
	game.save.saved_chunks[room_cp] = saved_room
	check(game.save.apply_saved_chunk(room_cp) and is_equal_approx(game.world.get_density(8, -9, 8), room_density), "Restoring must preserve a chamber.")
	var last_duration := 0.0
	for room_shape in range(Digging.CHAMBER_NAMES.size()):
		game.world = make_chamber_ground()
		var reference := make_chamber_ground()
		chamber.chamber_size = room_shape
		chamber.shape = TunnelShapes.NAMES.size() + room_shape
		var room_target := chamber.chamber_target()
		reference.dig_chamber(room_target["center"], room_target["forward"], room_target["width"],
			room_target["depth"], Digging.CHAMBER_HEIGHT, room_shape == 1)
		var chamber_expected_soil := minf(game.ant.soil_cap(), reference.last_removed * Main.SOIL_PER_VOLUME)
		game.ant.soil = 0.0
		chamber.tunnel_cooldown = 0.0
		chamber.excavate_chamber()
		check(game.ant.model.dig_duration > last_duration, "Larger chambers must take longer to carve.")
		last_duration = game.ant.model.dig_duration
		for frame in ceili(game.ant.model.dig_duration * 60.0):
			game.ant.model.dig_pulse = 0.5
			chamber.run_jobs(1.0 / 60.0)
			check(is_equal_approx(game.ant.model.dig_pulse, 0.5), "Chamber terrain updates must not restart the ant's animation.")
		check(chamber.jobs.is_empty(), "Each chamber shape must finish its animated excavation.")
		check(is_equal_approx(game.ant.soil, chamber_expected_soil), "Progressive chambers must collect the same total soil as the final shape.")
		for parity_cp in reference.chunks:
			var actual_chunk := game.world.get_chunk(parity_cp)
			var reference_chunk := reference.get_chunk(parity_cp)
			var max_difference := INF if actual_chunk == null else 0.0
			if actual_chunk != null:
				for sample_index in actual_chunk.density.size():
					max_difference = maxf(max_difference, absf(actual_chunk.density[sample_index] - reference_chunk.density[sample_index]))
			check(max_difference < 0.00001, "Animated chamber must preserve its final shape within float precision: %d, %s." % [room_shape, parity_cp])
	game.ui.chamber_sound.stop()
	chamber.tunnel_cooldown = 0.0
	chamber.excavate_chamber()
	chamber.run_jobs(game.ant.model.dig_duration + 1.0)
	game.ui.update_excavation_progress(0.0)
	check(game.message.contains("no ground") and not game.ui.excavation_panel.visible
		and not game.ui.chamber_sound.playing, "An empty excavation must not show or sound a successful chamber completion.")
	game.ant.model.free()
	game.world = TestPreviewWorld.new()
	game.crafting = Crafting.new()
	game.crafting.add_child(game.crafting.icons)
	game.mould = Molding.new()
	game.paint = Painting.new()
	game.planting = Planting.new()
	var camera := Camera3D.new()
	game.ant.add_child(camera)
	game.ant.camera = camera
	var previous_mouse_mode := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var preview := TestChamberPreview.new()
	preview.setup(game)
	preview.shape = TunnelShapes.NAMES.size()
	preview.update_brush_preview()
	for index in range(Digging.CHAMBER_NAMES.size()):
		preview.shape = TunnelShapes.NAMES.size() + index
		preview.update_active_chamber_preview()
		check(preview.brush_preview.visible and preview.chamber_feedback.contains("wall") and preview.preview_mat.albedo_color.r > preview.preview_mat.albedo_color.g, "No wall must show a red preview and guidance for every chamber shape.")
	preview.excavate_chamber()
	check(game.message.contains("wall"), "Clicking without a wall must explain the invalid aim.")
	(game.world as TestPreviewWorld).hit = Vector3(20, -1, 20)
	camera.rotation.x = -PI * 0.5
	preview.update_active_chamber_preview()
	check(preview.brush_preview.visible and preview.chamber_feedback.contains("floor or ceiling") and preview.brush_preview.global_basis.determinant() > 0.0, "Looking down must show a red, well-oriented preview and explain the invalid angle.")
	camera.rotation.x = 0.0
	game.ant.basis = Basis(Vector3.FORWARD, PI * 0.5)
	preview.update_active_chamber_preview()
	check(preview.chamber_feedback.contains("upright"), "An ant on a wall must see why placement is invalid.")
	game.ant.basis = Basis.IDENTITY
	(game.world as TestPreviewWorld).hit = null
	preview.no_wall = false
	preview.update_active_chamber_preview()
	check(preview.brush_preview.visible and preview.chamber_feedback == "" and preview.preview_mat.albedo_color.g > preview.preview_mat.albedo_color.r, "Valid placement must show a green chamber preview.")
	preview.target_center += Vector3.RIGHT
	preview.blocked = true
	preview.chamber_check_time = 1.99
	preview.update_active_chamber_preview()
	check(preview.chamber_feedback != "" and preview.preview_mat.albedo_color.r > preview.preview_mat.albedo_color.g, "A moved preview must not remain green before it is checked.")
	preview.chamber_check_time = 0.0
	preview.update_active_chamber_preview()
	check(preview.chamber_feedback.contains("Protected") and preview.preview_mat.albedo_color.r > preview.preview_mat.albedo_color.g, "Blocked placement must show a red preview and its reason.")
	game.ant.swimming = true
	preview.update_active_chamber_preview()
	check(preview.brush_preview.visible and preview.chamber_feedback.contains("swimming"), "Swimming must show why chamber placement is unavailable.")
	game.ant.swimming = false
	game.building.build_mode = true
	preview.update_chamber_preview()
	check(not preview.brush_preview.visible and preview.chamber_feedback == "", "Other tools must clear chamber feedback.")
	game.building.build_mode = false
	Input.mouse_mode = previous_mouse_mode
	Registry.clear_all()
	for property in game.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = game.get(property["name"])
			if value is Node and value.get_parent() == null:
				value.free()
	game.free()
	if failures.is_empty():
		print("[floor-level-test] PASS")
		quit(0)
	else:
		for failure in failures:
			printerr("[floor-level-test] FAIL: " + failure)
		quit(1)

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
