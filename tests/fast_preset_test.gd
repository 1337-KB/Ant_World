extends SceneTree

# Exercise the menu without writing user settings or loading a world.
class TestSettings extends Settings:
	var applied := {}
	var saves := 0

	func apply(key: String) -> void:
		applied[key] = get_value(key)

	func save_file() -> void:
		saves += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var settings := TestSettings.new()
	settings.values["fov"] = 0.72
	var menu := preload("res://ui/settings_menu.gd").new()
	root.add_child(menu)
	menu.setup(settings)
	for child in menu.body.get_child(0).get_children():
		if child is Button and child.text == "Fast preset":
			child.pressed.emit()
			break
	await process_frame
	var expected := {"quality": 0, "draw_distance": 0.0, "render_scale": 0.0,
		"grass_density": 0.25, "grass_shadows": false, "dust": false}
	var ok: bool = settings.applied == expected and settings.saves == 1 and settings.get_value("fov") == 0.72
	menu.free()
	settings.free()
	print("[fast-preset-test] ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
