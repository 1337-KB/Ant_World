class_name Settings
extends Node

# Your settings: picture, sound, controls and hints. Changed in the Esc menu (ui/settings_menu.gd), applied
# at once, and kept in user://settings.cfg, apart from any saved world, so they stay the same in every world.
#
# Rebinding keys. The game's code was written with fixed keys (W to walk, E to use and so on). Rather than
# change every script, the keys are swapped on their way in: this node sits last under the root, so it sees
# each key press before anything else does, and turns the key you pressed into the key the code expects.
# Bind Jump to J, and pressing J reaches the game as Space; Space itself takes over whatever J used to do,
# so no action is ever left without a key. Code that checks whether a key is held down asks Settings.held()
# instead of Input.is_key_pressed(), which looks at the keys bound to that action.

const FILE := "user://settings.cfg"

# What each key does, in the order the Controls page lists them: [name, label, the key the code uses].
const ACTIONS := [
	["forward", "Walk forward", KEY_W], ["back", "Walk back", KEY_S], ["left", "Walk left", KEY_A],
	["right", "Walk right", KEY_D], ["jump", "Jump, swim up", KEY_SPACE], ["sprint", "Sprint", KEY_SHIFT],
	["dash", "Dash, dive", KEY_CTRL], ["use", "Open, use", KEY_E], ["drink", "Drink", KEY_F],
	["acid", "Acid spray", KEY_G], ["fire", "Light fire", KEY_H], ["douse", "Douse", KEY_J],
	["craft_ammo", "Craft selected ammo", KEY_Y], ["throw_ammo", "Throw ammo (Shift: switch)", KEY_V],
	["eat", "Eat sugar", KEY_T], ["feed", "Feed queen", KEY_Q], ["fill", "Fill (hold)", KEY_X],
	["rotate", "Rotate item", KEY_R], ["craft", "Craft", KEY_C], ["build", "Build", KEY_B],
	["ring", "Wheel (hotbar, paint)", KEY_ALT], ["map", "Map", KEY_M],
	["tracker", "Termite tracker", KEY_U], ["trail", "Scent trail", KEY_L], ["seed", "Choose seed", KEY_COMMA],
	["save", "Save", KEY_F5], ["help", "Key list", KEY_F1],
]

const DEFAULTS := {
	"quality": 1, "draw_distance": 0.75, "render_scale": 0.6, "fov": 0.43,
	"dust": true, "grass_shadows": true, "grass_density": 0.5, "fullscreen": false, "vsync": true,
	"vol_master": 0.8, "vol_ambience": 0.8, "vol_effects": 0.8,
	"mouse_speed": 0.45, "invert_y": false,
	"hints": true, "help_line": true,
}
const RADIUS_NEAR := 6       # columns of detailed ground drawn around you at the Near end of Draw distance...
const RADIUS_MID := 9        # ...at the default, hand off to the middle-distance terrain at 144 units...
const RADIUS_FAR := 18       # ...and at the Far end
const FOV_MIN := 60.0
const FOV_MAX := 95.0
const SCALE_MIN := 0.5       # share of the screen size the 3D picture is drawn at, at the Soft end of Sharpness
const EFFECTS_BUS := "Effects"

static var mouse_mult := 1.0
static var invert_y := false
static var bound := {}       # the key the code uses -> the key you press for it (only the ones you changed)
static var from_key := {}    # the key you press -> the key the code uses (the other way round)

var m: Main
var values := DEFAULTS.duplicate()
var hints_done := {}         # hint name -> true once you have seen it (hints.gd)

func setup(main: Main) -> void:
	m = main
	load_file()
	ensure_effects_bus()
	m.get_tree().node_added.connect(route_sound)

# ---------- Keys ----------

# Is the key the code calls `code` held down, wherever you have moved it to?
static func held(code: int) -> bool:
	return Input.is_key_pressed(bound.get(code, code))

func _input(event: InputEvent) -> void:
	if from_key.is_empty() or not (event is InputEventKey):
		return
	if m != null and m.settings_menu != null and m.settings_menu.waiting_for != "":
		return   # the menu wants the real key you pressed
	var e := event as InputEventKey
	if from_key.has(e.keycode):
		var code: int = from_key[e.keycode]
		e.keycode = code
		e.physical_keycode = code

func default_key(action: String) -> int:
	for a in ACTIONS:
		if a[0] == action:
			return a[2]
	return KEY_NONE

# The key you press for an action.
func key_of(action: String) -> int:
	var code := default_key(action)
	return bound.get(code, code)

func key_name(action: String) -> String:
	return pretty(key_of(action))

static func pretty(k: int) -> String:
	match k:
		KEY_SPACE: return "Space"
		KEY_SHIFT: return "Shift"
		KEY_CTRL: return "Ctrl"
		KEY_ALT: return "Alt"
		KEY_COMMA: return ","
		KEY_PERIOD: return "."
	return OS.get_keycode_string(k)

# Bind `action` to the key in `event`. Whatever had that key before takes this action's old key, so
# nothing ends up with no key and no key does two things.
func rebind(action: String, event: InputEventKey) -> void:
	var code := default_key(action)
	var new_key := event.keycode
	var old_key := key_of(action)
	if new_key == old_key or new_key == KEY_NONE:
		return
	# Who uses new_key now? The code key that new_key reaches.
	var other: int = from_key.get(new_key, new_key)
	set_pair(code, new_key)
	if other != code:
		set_pair(other, old_key)
	save_file()

func set_pair(code: int, key: int) -> void:
	if key == code:
		bound.erase(code)
	else:
		bound[code] = key
	rebuild_from_key()

func rebuild_from_key() -> void:
	from_key.clear()
	for code in bound:
		from_key[bound[code]] = code

# Put the key names you have changed into a line of help text ("[E] open" becomes "[K] open").
func relabel(text: String) -> String:
	if bound.is_empty():
		return text
	# Two passes through stand-ins, so swapped keys (Space and J trading places) do not undo each other.
	var i := 0
	for code in bound:
		text = text.replace("[%s]" % pretty(code), "[\u0001%d]" % i).replace("[Hold %s" % pretty(code), "[Hold \u0001%d" % i)
		i += 1
	i = 0
	for code in bound:
		text = text.replace("\u0001%d]" % i, "%s]" % pretty(bound[code])).replace("[Hold \u0001%d" % i, "[Hold %s" % pretty(bound[code]))
		i += 1
	return text

func reset_keys() -> void:
	bound.clear()
	from_key.clear()
	save_file()

# ---------- Values ----------

func get_value(key: String) -> Variant:
	return values.get(key, DEFAULTS.get(key))

func set_value(key: String, v: Variant) -> void:
	values[key] = v
	apply(key)
	save_file()

func apply_fast_preset() -> void:
	var preset := {"quality": 0, "draw_distance": 0.0, "render_scale": 0.0,
		"grass_density": 0.25, "grass_shadows": false, "dust": false}
	values.merge(preset, true)
	for key in preset:
		apply(key)
	save_file()

func apply_all() -> void:
	for k in DEFAULTS:
		apply(k)

func apply(key: String) -> void:
	var v: Variant = get_value(key)
	match key:
		"quality":
			if m.gfx.quality != int(v):
				m.gfx.quality = int(v)
				m.gfx.apply()
				apply("render_scale")
				apply("dust")
		"render_scale":
			m.get_viewport().scaling_3d_scale = lerpf(SCALE_MIN, 1.0, float(v))
		"draw_distance":
			var dv := float(v)
			var cols := lerpf(RADIUS_NEAR, RADIUS_MID, dv / 0.75) if dv <= 0.75 else lerpf(RADIUS_MID, RADIUS_FAR, (dv - 0.75) / 0.25)
			m.apply_draw_distance(roundi(cols))
		"fov":
			if m.ant != null and m.ant.camera != null:
				m.ant.camera.fov = lerpf(FOV_MIN, FOV_MAX, float(v))
		"dust":
			if m.gfx.motes != null:
				m.gfx.motes.visible = bool(v) and m.gfx.quality >= 1
		"grass_shadows":
			m.hill_grass.set_shadows(bool(v))
		"grass_density":
			m.hill_grass.set_density(grass_density_k(float(v)))
		"fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if bool(v) else DisplayServer.WINDOW_MODE_WINDOWED)
		"vsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(v) else DisplayServer.VSYNC_DISABLED)
		"vol_master":
			set_bus("Master", float(v))
		"vol_ambience":
			set_bus(Ambience.BUS, float(v))
		"vol_effects":
			set_bus(EFFECTS_BUS, float(v))
		"mouse_speed":
			var s := float(v)   # the middle of the slider (0.45) is the old speed
			mouse_mult = lerpf(0.3, 1.0, s / 0.45) if s < 0.45 else lerpf(1.0, 2.8, (s - 0.45) / 0.55)
		"invert_y":
			invert_y = bool(v)
		"help_line":
			m.ui.help_line_on = bool(v)

## The Grass density slider: Off at the left, the usual grass in the middle, twice as thick at the right.
static func grass_density_k(v: float) -> float:
	return v / 0.5 if v <= 0.5 else lerpf(1.0, 2.0, (v - 0.5) / 0.5)

func set_bus(name: String, v: float) -> void:
	var i := AudioServer.get_bus_index(name)
	if i < 0:
		return
	AudioServer.set_bus_mute(i, v <= 0.001)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)))

# Every sound that is not part of the world around you (wind, footsteps, rustling, hits) goes through its
# own bus, so it has its own volume.
func ensure_effects_bus() -> void:
	if AudioServer.get_bus_index(EFFECTS_BUS) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, EFFECTS_BUS)
	AudioServer.set_bus_send(i, "Master")

func route_sound(n: Node) -> void:
	if (n is AudioStreamPlayer or n is AudioStreamPlayer3D or n is AudioStreamPlayer2D) and n.get("bus") == "Master":
		n.set("bus", EFFECTS_BUS)

# ---------- Hints ----------

func hint_seen(name: String) -> bool:
	return hints_done.has(name)

func mark_hint(name: String) -> void:
	hints_done[name] = true
	save_file()

func reset_hints() -> void:
	hints_done.clear()
	save_file()
	m.show_message("The hints will show again.")

# ---------- The file ----------

func load_file() -> void:
	var cf := ConfigFile.new()
	if cf.load(FILE) != OK:
		return
	for k in DEFAULTS:
		values[k] = cf.get_value("settings", k, DEFAULTS[k])
	bound.clear()
	if cf.has_section("keys"):
		for code in cf.get_section_keys("keys"):
			bound[int(code)] = int(cf.get_value("keys", code))
	rebuild_from_key()
	for name in cf.get_section_keys("hints") if cf.has_section("hints") else []:
		hints_done[name] = true

func save_file() -> void:
	var cf := ConfigFile.new()
	for k in values:
		cf.set_value("settings", k, values[k])
	for code in bound:   # only the keys you changed: the key the code uses = the key you press
		cf.set_value("keys", str(code), bound[code])
	for name in hints_done:
		cf.set_value("hints", name, true)
	cf.save(FILE)
