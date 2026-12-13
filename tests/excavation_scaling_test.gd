extends SceneTree

const COLUMNS := 512
const START_X := -600
const LAYERS := [-4, -2, 0]
const FIXTURE := Vector3i(200, 0, -7)

class TestMain extends Main:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func show_message(_text: String) -> void:
		pass

class TestAnt extends Ant:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

class FlatTerrain extends Terrain:
	var prepared := 0
	func ground_height(_x: float, _z: float, _w: PackedFloat32Array = PackedFloat32Array()) -> float:
		return 9.5
	func shallow_layer(_col: Vector2i, _cache: Dictionary) -> int:
		return Main.CY_MIN
	func prepare_chunk(_cp: Vector3i, _cache: Dictionary) -> Dictionary:
		prepared += 1
		return {}

class FlatSave extends SaveGame:
	func untouched(cp: Vector3i) -> Array:
		if not base.has(cp):
			var chunk := Chunk.new()
			chunk.density.fill(1.0)
			chunk.material.fill(Blocks.DIRT)
			for y in Chunk.SIZE:
				if cp.y * Chunk.SIZE + y >= 10:
					for i in Chunk.SIZE * Chunk.SIZE:
						chunk.density[y * Chunk.SIZE * Chunk.SIZE + i] = -1.0
			base[cp] = [chunk.density, chunk.material]
		return base[cp]

var failures: Array[String] = []
var directory := ""
var game: TestMain

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func make_game() -> TestMain:
	var result := TestMain.new()
	root.add_child(result)
	result.terrain = FlatTerrain.new()
	result.save.free()
	result.save = FlatSave.new()
	result.save.setup(result)
	result.save.save_path = directory.path_join("colony_save.dat")
	result.save.terrain_store.directory = directory.path_join("terrain_chunks")
	result.stream.setup(result)
	result.content.setup(result)
	result.ant = TestAnt.new()
	result.add_child(result.ant)
	result.ant.position = Vector3(0, 100, -1000)
	result.settling = Settling.new()
	result.settling.setup(result)
	return result

func free_game(value: TestMain) -> void:
	for property in value.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var node: Variant = value.get(property["name"])
			if node is Node and node.get_parent() == null:
				node.free()
	value.free()

func edit(cp: Vector3i, serial: int) -> Chunk:
	var baseline := game.save.untouched(cp)
	var chunk := game.world.get_or_create_chunk(cp)
	chunk.density = (baseline[0] as PackedFloat32Array).duplicate()
	chunk.material = (baseline[1] as PackedByteArray).duplicate()
	var index := (serial * 37) % (Chunk.SIZE * Chunk.SIZE * 8)
	chunk.density[index] = -0.5 - float(serial % 3) * 0.25
	chunk.material[index] = Blocks.STONE
	chunk.density[8 + 8 * Chunk.SIZE + 8 * Chunk.SIZE * Chunk.SIZE] = -1.0
	chunk.set_paint(8, 8, 8, serial % 28 + 1)
	var col := Vector2i(cp.x, cp.z)
	game.stream.col_data[col] = true
	game.stream.col_deep_from[col] = Main.CY_MIN
	game.stream.mark_edited([cp])
	return chunk

func evict_all() -> void:
	var attempts := 0
	while not game.stream.col_data.is_empty() and attempts < 10000:
		game.stream.evict_far(Vector3.ZERO, Vector2i.ZERO)
		attempts += 1
	check(game.stream.col_data.is_empty(), "Distant edited columns did not finish paging.")

func snapshot() -> Dictionary:
	return {"version": SaveGame.VERSION, "chunks": game.save.chunk_cache.duplicate(), "scars": game.settling.save_state()}

func same_chunk(chunk: Chunk, density: PackedFloat32Array, material: PackedByteArray, paint: PackedByteArray) -> bool:
	return chunk != null and chunk.density == density and chunk.material == material and chunk.paint == paint

func test_paging() -> void:
	var chunk := edit(FIXTURE, 17)
	var density := chunk.density.duplicate()
	var material := chunk.material.duplicate()
	var paint := chunk.paint.duplicate()
	game.stream.col_meshed[Vector2i(FIXTURE.x, FIXTURE.z)] = true
	game.stream.evict_far(Vector3.ZERO, Vector2i.ZERO)
	check(game.world.get_chunk(FIXTURE) != null, "A drawn column was evicted.")
	game.stream.col_meshed.clear()
	game.stream.gen_inflight[Vector3i(FIXTURE.x, FIXTURE.z, 1)] = true
	game.stream.evict_far(Vector3.ZERO, Vector2i.ZERO)
	check(game.world.get_chunk(FIXTURE) != null, "A column with a generation job was evicted.")
	game.stream.gen_inflight.clear()
	evict_all()
	check(game.world.chunks.is_empty() and game.save.base.is_empty(), "Cold terrain or baseline arrays stayed resident.")
	check(game.save.chunk_cache[FIXTURE].has("file") and not game.save.chunk_cache[FIXTURE].has("d"), "Cold cache retained voxel payloads.")
	check(game.save.dirty_chunks.is_empty(), "Persisted edits stayed dirty.")
	check(game.save.write_file(snapshot()) == OK, "Could not save the paged fixture.")
	var old_reference: Dictionary = game.save.chunk_cache[FIXTURE]
	var center := Vector3(FIXTURE * Chunk.SIZE) + Vector3(8, 8, 8)
	var pending := game.settling.restore(center, 2.0)
	check(not pending[0] and pending[1], "An unloaded shallow hole lost its pending settling work.")
	check(game.save.apply_saved_chunk(FIXTURE), "Could not restore a paged chunk.")
	check(same_chunk(game.world.get_chunk(FIXTURE), density, material, paint), "Density, material or paint changed on revisit.")
	var restored := game.world.get_chunk(FIXTURE)
	restored.density[19] = -0.75
	restored.material[19] = Blocks.STONE
	restored.set_paint(3, 4, 5, 11)
	game.stream.mark_edited([FIXTURE])
	game.stream.col_data[Vector2i(FIXTURE.x, FIXTURE.z)] = true
	evict_all()
	check(game.save.chunk_cache[FIXTURE]["file"] != old_reference["file"], "A new edit did not get a new immutable chunk version.")
	var previous := make_game()
	previous.save.load_file()
	check(previous.save.apply_saved_chunk(FIXTURE), "The previous saved version was lost after paging a newer edit.")
	check(same_chunk(previous.world.get_chunk(FIXTURE), density, material, paint), "Paging overwrote data referenced by the last successful save.")
	free_game(previous)
	check(game.save.write_file(snapshot()) == OK, "Could not atomically replace an existing save.")
	var shallow_cp := Vector3i(220, 0, -7)
	var shallow := edit(shallow_cp, 29)
	shallow.set_density(8, 10, 8, 1.0)
	var shallow_center := Vector3(shallow_cp * Chunk.SIZE) + Vector3(8, 8, 8)
	for step in 12:
		game.settling.restore(shallow_center, 3.0)
	check(shallow.get_density(8, 8, 8) > 0.99, "A loaded shallow hole no longer fills back in.")
	check(shallow.get_density(8, 10, 8) == 1.0, "Settling removed player-added ground.")
	evict_all()

func test_failures() -> void:
	var chunk := edit(Vector3i(210, 0, -7), 23)
	var original := chunk.density.duplicate()
	var store_directory := game.save.terrain_store.directory
	var blocker_path := directory.path_join("blocked")
	var blocker := FileAccess.open(blocker_path, FileAccess.WRITE)
	blocker.store_8(1)
	blocker.close()
	game.save.terrain_store.directory = blocker_path.path_join("unwritable")
	Engine.print_error_messages = false
	game.stream.evict_far(Vector3.ZERO, Vector2i.ZERO)
	var before := FileAccess.get_file_as_bytes(game.save.save_path)
	var error := game.save.write_file(snapshot())
	Engine.print_error_messages = true
	check(game.world.get_chunk(Vector3i(210, 0, -7)) != null and chunk.density == original, "A failed disk write discarded resident edits.")
	check(game.save.dirty_chunks.has(Vector3i(210, 0, -7)) and game.save.pending_error != "", "A paging failure was not retained and reported.")
	check(error != OK and FileAccess.get_file_as_bytes(game.save.save_path) == before, "A failed save damaged the previous manifest.")
	game.save.terrain_store.directory = store_directory
	var temporary := game.save.save_path + ".tmp"
	check(DirAccess.make_dir_absolute(temporary) == OK, "Could not create the manifest failure fixture.")
	Engine.print_error_messages = false
	error = game.save.write_file(snapshot())
	Engine.print_error_messages = true
	check(error != OK and FileAccess.get_file_as_bytes(game.save.save_path) == before, "A failed manifest write replaced the previous save.")
	check(DirAccess.remove_absolute(temporary) == OK, "Could not remove the manifest failure fixture.")
	game.save.page_retry_at = 0
	evict_all()
	var failed := make_game()
	var cp := Vector3i(250, Main.CY_MIN, 0)
	failed.save.saved_chunks[cp] = {"k": 1, "file": "0".repeat(64)}
	failed.stream.gen_inflight[Vector3i(cp.x, cp.z, 0)] = true
	Engine.print_error_messages = false
	failed.stream.gen_start_layers({"col": Vector2i(cp.x, cp.z), "cache": {}, "deep": false})
	Engine.print_error_messages = true
	check(failed.save.terrain_failed and failed.save.disabled, "Missing saved terrain did not disable saving.")
	check((failed.terrain as FlatTerrain).prepared == 0 and failed.world.chunks.is_empty(), "A failed disk read regenerated pristine terrain over an edit.")
	check(failed.save.saved_chunks.has(cp) and not failed.stream.gen_busy(), "Failed restoration consumed its edit or left synchronous generation waiting forever.")
	free_game(failed)
	var corrupt_path := store_directory.path_join("f".repeat(64) + ".chunk")
	var corrupt := FileAccess.open(corrupt_path, FileAccess.WRITE)
	var invalid := var_to_bytes({"d": PackedByteArray([1]), "m": PackedByteArray([2])})
	corrupt.store_64(invalid.size())
	corrupt.store_buffer(invalid.compress(FileAccess.COMPRESSION_ZSTD))
	corrupt.close()
	Engine.print_error_messages = false
	var corrupt_entry := game.save.terrain_store.read_entry({"k": 1, "file": "f".repeat(64)})
	Engine.print_error_messages = true
	check(corrupt_entry.is_empty(), "Corrupted terrain passed the content integrity check.")
	var bad_manifest := make_game()
	bad_manifest.save.save_path = directory.path_join("incomplete.dat")
	var incomplete := FileAccess.open(bad_manifest.save.save_path, FileAccess.WRITE)
	incomplete.store_8(1)
	incomplete.close()
	Engine.print_error_messages = false
	bad_manifest.save.load_file()
	Engine.print_error_messages = true
	check(bad_manifest.save.disabled and bad_manifest.save.terrain_failed, "An unreadable manifest could be overwritten by a new-world autosave.")
	free_game(bad_manifest)

func test_legacy() -> void:
	var legacy := make_game()
	legacy.save.save_path = directory.path_join("legacy.dat")
	var cp := Vector3i(280, 0, -2)
	var source := Chunk.new()
	var baseline := legacy.save.untouched(cp)
	source.density = (baseline[0] as PackedFloat32Array).duplicate()
	source.material = (baseline[1] as PackedByteArray).duplicate()
	source.density[8 + 8 * Chunk.SIZE + 8 * Chunk.SIZE * Chunk.SIZE] = -1.0
	source.set_paint(8, 8, 8, 7)
	var entry := {"d": source.density.to_byte_array(), "m": source.material, "p": source.paint}
	var raw := var_to_bytes({"version": 1, "chunks": {cp: entry}})
	var file := FileAccess.open(legacy.save.save_path, FileAccess.WRITE)
	file.store_64(raw.size())
	file.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))
	file.close()
	legacy.save.load_file()
	check(legacy.save.has_save, "A version-one inline save was rejected.")
	legacy.save.col_caches[Vector2i(cp.x, cp.z)] = {"max": 10.0}
	legacy.save.repair_old_ground()
	check(legacy.save.chunk_cache[cp].has("k"), "Legacy full chunks were not migrated to deltas.")
	legacy.save.migrate_pending(1.0e9)
	check(legacy.save.pending_pages.is_empty() and legacy.save.base.is_empty(), "Unvisited legacy edits retained voxel baselines after migration.")
	check(legacy.save.data["chunks"][cp].has("file") and legacy.save.saved_chunks[cp].has("file"),
		"Unvisited legacy payloads remained in a loaded-save alias.")
	check(legacy.save.apply_saved_chunk(cp), "Migrated legacy terrain was not restored.")
	check(same_chunk(legacy.world.get_chunk(cp), source.density, source.material, source.paint), "Legacy migration changed an aligned tunnel or its paint.")
	check(legacy.save.page_column(Vector2i(cp.x, cp.z), 1.0e9) == OK, "Migrated terrain could not be paged.")
	check(legacy.save.data["chunks"][cp].has("file") and not legacy.save.data["chunks"][cp].has("d"),
		"The loaded save dictionary retained cold legacy payloads.")
	free_game(legacy)

func test_settling() -> void:
	var settling := game.settling
	settling.note_dig(Vector3(-16.1, 8.0, -0.1), 1.0)
	settling.note_dig(Vector3(-13.0, 7.0, -0.1), 1.5)
	check(settling.joined(Vector3i(-6, 2, -1)).size() == 2, "Touching scars across negative-coordinate buckets were disconnected.")
	settling.note_dig(Vector3(-16.0, 6.1, -0.1), 3.0)
	settling.note_dig(Vector3(-21.0, 7.0, -0.1), 1.1)
	check(settling.joined(Vector3i(-6, 2, -1)).size() == 3, "A moved, enlarged scar did not update its spatial coverage.")
	settling.clock = 200.0
	settling.find_ready()
	check(settling.settling.is_empty(), "A deep connected dig failed to protect its shallow entrance.")
	var saved := settling.save_state()
	settling.restore_state(saved)
	check(settling.joined(Vector3i(-6, 2, -1)).size() == 3, "Scar connectivity was lost during save restoration.")
	check(is_equal_approx(float(settling.save_state()[0][3]), float(saved[0][3])), "Restoring scars reset their age.")
	settling.restore_state([])
	settling.note_dig(Vector3(100, 8, 0), 1.0)
	settling.clock += 179.0
	settling.find_ready()
	check(settling.settling.is_empty(), "A recent shallow hole settled early.")
	settling.clock += 2.0
	game.ant.position = Vector3(100, 8, 0)
	settling.find_ready()
	check(settling.settling.is_empty(), "A shallow hole settled beside the ant.")
	game.ant.position = Vector3(0, 100, -1000)
	var placed := Node3D.new()
	game.add_child(placed)
	placed.position = Vector3(100, 8, 0)
	Registry.add(placed, "placeables")
	settling.find_ready()
	check(settling.settling.is_empty(), "A shallow hole settled beside a placed structure.")
	Registry.remove(placed, "placeables")
	placed.free()
	settling.find_ready()
	check(settling.settling.size() == 1, "An old unprotected shallow hole never became eligible.")
	settling.note_dig(Vector3(100, 8, 0), 1.0)
	check(settling.settling.is_empty(), "Re-digging failed to stop settling.")
	settling.note_dig(Vector3(100, 6.1, 0), 3.0)
	settling.clock += 200.0
	settling.find_ready()
	check(settling.settling.is_empty(), "Deepening a scar left its old shallow eligibility cached.")
	settling.restore_state([])
	settling.note_dig(Vector3(110, 8, 0), 1.0)
	settling.clock += 200.0
	settling.find_ready()
	settling.check_t = 3.0
	settling._process(0.7)
	settling.find_ready()
	check(settling.scars.is_empty() and settling.buckets.is_empty() and settling.scar_buckets.is_empty(),
		"A finished shallow fill retained scar or spatial-index entries.")
	check(settling.groups.is_empty(), "Completed settling retained cached history groups.")
	for count in [2000, 10000]:
		for i in count:
			settling.note_dig(Vector3((i % 5000) * 3.0 - 7500, 0, -100 - floori(i / 5000.0) * 64), 1.5)
		settling.clock += 200.0
		var start := Time.get_ticks_usec()
		settling.find_ready()
		var elapsed := (Time.get_ticks_usec() - start) / 1000.0
		check(settling.settling.is_empty(), "A stress-test deep tunnel became eligible for settling.")
		check(settling.neighbor_checks < count * 16, "Connectivity checks grew beyond the local-neighbor bound.")
		var checks := settling.neighbor_checks
		start = Time.get_ticks_usec()
		settling.find_ready()
		var cached_ms := (Time.get_ticks_usec() - start) / 1000.0
		check(settling.neighbor_checks == 0, "Unchanged tunnel history rebuilt its cached connectivity.")
		print("[excavation-test] scars=%d distance_checks=%d rebuild_ms=%.2f cached_readiness_ms=%.3f" % [count, checks, elapsed, cached_ms])
		settling.restore_state([])

func stress_paging() -> void:
	var start := Time.get_ticks_usec()
	var peak_chunks := 0
	for i in COLUMNS:
		for cy in LAYERS:
			edit(Vector3i(START_X + i, cy, 30), i * LAYERS.size() + cy + 10)
		peak_chunks = maxi(peak_chunks, game.world.chunks.size())
		if i % 8 == 7:
			evict_all()
			check(game.world.chunks.is_empty() and game.save.base.is_empty(), "Resident terrain grew after paging a stress batch.")
	for cp in game.save.chunk_cache:
		check(game.save.chunk_cache[cp].has("file") and not game.save.chunk_cache[cp].has("d"), "Stress history retained raw voxel payloads.")
	var elapsed := (Time.get_ticks_usec() - start) / 1000.0
	var save_start := Time.get_ticks_usec()
	var task := WorkerThreadPool.add_task(game.save.write_async.bind(snapshot()))
	# Page a new edit while the save thread is persisting its immutable snapshot.
	edit(Vector3i(299, -2, 30), 1927)
	evict_all()
	WorkerThreadPool.wait_for_task_completion(task)
	check(game.save.write_result == OK, "Concurrent saving and terrain paging failed.")
	check(game.save.write_file(snapshot()) == OK, "Could not write the final stress manifest.")
	var save_ms := (Time.get_ticks_usec() - save_start) / 1000.0
	print("[excavation-test] columns=%d edited_chunks=%d peak_resident_chunks=%d cold_resident_chunks=%d paging_ms=%.2f two_saves_ms=%.2f manifest_bytes=%d" % [
		COLUMNS, game.save.chunk_cache.size(), peak_chunks, game.world.chunks.size(), elapsed, save_ms,
		FileAccess.get_file_as_bytes(game.save.save_path).size()])
	check(peak_chunks <= 8 * LAYERS.size(), "Resident chunk count exceeded the active batch rather than retained excavation history.")

func verify_restart() -> void:
	game.save.load_file()
	check(game.save.has_save, "The stress save did not load in a fresh process.")
	check(game.save.chunk_cache.size() == COLUMNS * LAYERS.size() + 4, "Restart lost edited chunk references.")
	check(game.world.chunks.is_empty() and game.save.base.is_empty(), "Loading the manifest eagerly materialized distant terrain.")
	check(game.save.apply_saved_chunk(FIXTURE), "The revised fixture was not restored after restarting.")
	var chunk := game.world.get_chunk(FIXTURE)
	if chunk != null:
		check(chunk.density[19] == -0.75 and chunk.material[19] == Blocks.STONE, "Edits made after returning were lost across restart.")
		check(chunk.paint[3 + 5 * Chunk.SIZE + 4 * Chunk.SIZE * Chunk.SIZE] == 11, "Paint added after returning was lost across restart.")
	for i in COLUMNS:
		if i == 0:
			game.stream.gen_inflight[Vector3i(START_X, 30, 0)] = true
			game.stream.gen_start_layers({"col": Vector2i(START_X, 30), "cache": {}, "deep": false})
			game.stream.gen_sync()
			check(game.stream.col_data.has(Vector2i(START_X, 30)), "Streaming did not mark restored terrain ready.")
		for cy in LAYERS:
			var cp := Vector3i(START_X + i, cy, 30)
			if i != 0:
				check(game.save.apply_saved_chunk(cp), "A stress-test tunnel could not be restored.")
			var restored := game.world.get_chunk(cp)
			if restored != null:
				var serial: int = i * LAYERS.size() + cy + 10
				var index := (serial * 37) % (Chunk.SIZE * Chunk.SIZE * 8)
				check(restored.density[index] == -0.5 - float(serial % 3) * 0.25 and restored.material[index] == Blocks.STONE,
					"A stress-test tunnel's density or material changed.")
				check(restored.paint[8 + 8 * Chunk.SIZE + 8 * Chunk.SIZE * Chunk.SIZE] == serial % 28 + 1, "A stress-test tunnel's paint changed.")
			game.world.chunks.erase(cp)
			game.save.base.erase(cp)

func test_store_cleanup() -> void:
	var store := SaveGame.TerrainStorage.new()
	store.directory = directory.path_join("cleanup")
	var reference := store.write_entry({"d": PackedByteArray([1]), "m": PackedByteArray([2])})
	check(not reference.is_empty(), "Could not create the cleanup fixture.")
	var keep := FileAccess.open(store.directory.path_join("unrelated.keep"), FileAccess.WRITE)
	keep.store_8(1)
	keep.close()
	check(store.clear() == OK, "New-world terrain cleanup failed.")
	check(FileAccess.file_exists(store.directory.path_join("unrelated.keep")), "Terrain cleanup deleted an unrelated file.")
	if not reference.is_empty():
		check(not FileAccess.file_exists(store.directory.path_join(reference["file"] + ".chunk")), "New-world cleanup retained old terrain blobs.")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["write", "read"] or not args[1].get_file().begins_with("ant-excavation-test-"):
		printerr("[excavation-test] Requires write/read and a new ant-excavation-test-* directory.")
		quit(1)
		return
	directory = args[1]
	if args[0] == "write":
		if DirAccess.dir_exists_absolute(directory) or DirAccess.make_dir_recursive_absolute(directory) != OK:
			printerr("[excavation-test] Refusing an existing or unwritable test directory.")
			quit(1)
			return
	Registry.clear_all()
	game = make_game()
	if args[0] == "write":
		test_paging()
		test_failures()
		test_legacy()
		test_settling()
		test_store_cleanup()
		stress_paging()
	else:
		verify_restart()
	Registry.clear_all()
	free_game(game)
	if failures.is_empty():
		print("[excavation-test] %s PASS" % args[0])
		quit(0)
	else:
		for failure in failures:
			printerr("[excavation-test] FAIL: " + failure)
		quit(1)
