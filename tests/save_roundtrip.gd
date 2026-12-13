extends SceneTree

const CHUNK_POS := Vector3i(-2, 1, 3)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["write", "read"]:
		fail("Expected a phase and an isolated user directory.")
		return
	var actual := ProjectSettings.globalize_path("user://").simplify_path().replace("\\", "/").trim_suffix("/")
	var expected := args[1].simplify_path().replace("\\", "/").trim_suffix("/")
	if actual.to_lower() != expected.to_lower():
		fail("User directory is not the isolated test directory: " + actual)
		return

	var save := SaveGame.new()
	if args[0] == "write":
		if FileAccess.file_exists(SaveGame.PATH):
			save.free()
			fail("The isolated test directory unexpectedly contains a save.")
			return
		save.write_file({
			"version": SaveGame.VERSION,
			"ant": {"inv": {"sugar": 3}, "soil": 7.25, "water": 11.0},
			"chunks": {CHUNK_POS: {"d": PackedFloat32Array([0.0, -1.5, 2.25]), "m": PackedByteArray([255, 1, 2])}},
			"travel_encounters": {"remaining": 314.25},
		})
		if not FileAccess.file_exists(SaveGame.PATH):
			save.free()
			fail("Save file was not written.")
			return
	else:
		save.load_file()
		if not save.has_save:
			save.free()
			fail("Save file was not loaded.")
			return
		var ant: Dictionary = save.data.get("ant", {})
		var chunks: Dictionary = save.data.get("chunks", {})
		var chunk := save.terrain_store.read_entry(chunks.get(CHUNK_POS, {}))
		if ant.get("inv", {}).get("sugar") != 3 or ant.get("soil") != 7.25 or ant.get("water") != 11.0:
			save.free()
			fail("Ant resource data did not survive the save/load round trip.")
			return
		if chunk.get("d") != PackedFloat32Array([0.0, -1.5, 2.25]) or chunk.get("m") != PackedByteArray([255, 1, 2]):
			save.free()
			fail("Changed terrain data did not survive the save/load round trip.")
			return
		if not save.saved_chunks.has(CHUNK_POS):
			save.free()
			fail("Changed terrain was not queued for restoration.")
			return
		if save.data.get("travel_encounters", {}).get("remaining") != 314.25:
			save.free()
			fail("Encounter clock did not survive the save/load round trip.")
			return
	save.free()
	print("[save-test] %s PASS" % args[0])
	quit(0)


func fail(message: String) -> void:
	printerr("[save-test] FAIL: " + message)
	quit(1)
