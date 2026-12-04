class_name Abilities
extends RefCounted

# Everything the ant can DO besides digging and building: spraying acid (hold G), choosing a class
# at your queen (E), the soldier's rocks (Y to make, V to throw), lighting fires (H) and putting
# them out with water (hold J), and how fire spreads. main.gd calls handle_spray(), handle_fire()
# and update_class_menu() every frame and forwards the key presses.

var m: Main

var spray: CPUParticles3D
var rock_cd := 0.0
var class_menu_open := false
var class_open_frame := -1
var class_layer: CanvasLayer
var class_buttons: Array = []
var douse_fx: CPUParticles3D
var fire_cd := 0.0
var splash_t := 0.0
var douse_splash_t := 0.0

func setup(main: Main) -> void:
	m = main

func setup_spray() -> void:
	spray = Effects.make(110, 0.45, 0.4, true,
		[Color(0.9, 1.0, 0.45, 0.95), Color(0.45, 1.0, 0.15, 0.75), Color(0.1, 0.65, 0.05, 0.0)], [0.7, 1.0, 0.3])
	spray.emitting = false
	spray.direction = Vector3(0, 0, -1)   # straight ahead of the node; we aim the node itself
	spray.spread = 8.0
	spray.initial_velocity_min = 13.0
	spray.initial_velocity_max = 17.0
	spray.gravity = Vector3(0, -3.0, 0)
	m.add_child(spray)

# Where a stream from origin along aim first hits solid ground, or Vector3.INF if it runs out.
func stream_end(origin: Vector3, aim: Vector3, reach: float) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(origin, origin + aim * reach)
	q.collision_mask = 1
	q.exclude = [m.ant.get_rid()]
	var hit := m.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return Vector3.INF
	return hit["position"]

# Hold G to spray acid in front of the camera. It hurts creatures in a narrow cone.
func handle_spray(delta: float) -> void:
	var want := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not m.ant.controls_locked \
			and not m.building.build_mode and not m.ant.umbrella_open and Input.is_key_pressed(KEY_G)
	if m.ant.acid_locked and m.ant.acid >= 20.0:
		m.ant.acid_locked = false
	var spraying := want and m.ant.acid > 0.0 and not m.ant.acid_locked
	spray.emitting = spraying

	if not spraying:
		m.ant.acid = minf(Ant.ACID_MAX, m.ant.acid + Main.ACID_REGEN * delta)
		return

	m.ant.acid = maxf(0.0, m.ant.acid - Main.ACID_DRAIN * delta)
	if m.ant.acid <= 0.0:
		m.ant.acid_locked = true
		m.show_message("Out of acid.")

	var cam := m.ant.camera
	var aim := -cam.global_transform.basis.z
	var origin := m.ant.global_position + m.ant.basis.y * 0.7
	spray.global_transform = Transform3D(Basis.looking_at(aim, m.ant.basis.y), origin)

	# A splash where the stream lands.
	splash_t -= delta
	if splash_t <= 0.0:
		splash_t = 0.12
		var end := stream_end(origin, aim, Main.SPRAY_RANGE * m.ant.stat("spray_range"))
		if end != Vector3.INF:
			Effects.acid_splash(m, end)

	var spray_reach := Main.SPRAY_RANGE * m.ant.stat("spray_range")
	var cone_cos := minf(0.96, 0.88 + 0.04 * (m.ant.stat("spray_range") - 1.0))
	var cone_tan := sqrt(1.0 - cone_cos * cone_cos) / cone_cos
	for c in Registry.of("creatures"):
		var cr := c as Creature
		if not cr.active:
			continue
		# Is any part of the creature inside the spray? A big body (the termite queen) counts by its whole size, not just its middle.
		var to_c: Vector3 = cr.hit_center() - origin
		var along := to_c.dot(aim)
		if along <= 0.01 or along > spray_reach + cr.hit_radius:
			continue
		var off_axis := (to_c - aim * along).length()
		if off_axis < along * cone_tan + cr.hit_radius:
			cr.take_damage(Main.SPRAY_DPS * m.ant.stat("spray_dmg") * delta)

# ---------- Ant classes ----------
# Press E next to your queen to pick a class. Worker: fast, carries a lot. Soldier: tough,
# strong long acid spray, carries only soil and water, and turns soil into rocks to throw.

func open_class_menu() -> void:
	refresh_class_menu()
	class_layer.visible = true
	class_menu_open = true
	class_open_frame = Engine.get_process_frames()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close_class_menu() -> void:
	class_menu_open = false
	m.dig.dig_lock = true
	if class_layer != null:
		class_layer.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func update_class_menu() -> void:
	if class_menu_open and (not is_instance_valid(m.queen) or m.ant.global_position.distance_to(m.queen.global_position) > Main.QUEEN_MENU_RANGE + 2.0):
		close_class_menu()

func build_class_menu() -> void:
	class_layer = CanvasLayer.new()
	class_layer.layer = 6
	class_layer.visible = false
	m.add_child(class_layer)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	class_layer.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(580, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.06, 0.05, 0.95)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Your queen can change what kind of ant you are"
	title.add_theme_font_size_override("font_size", 20)
	box.add_child(title)
	var descs := [
		"WORKER  [1]\nQuickest ant. Carries a lot of every resource and picks things up from further away. Average acid spray.",
		"SOLDIER  [2]\nTougher, with a longer health bar and a powerful long acid spray. Carries soil, water and a small pack (30 sugar, 30 fiber, 10 pebbles, 10 silk, 10 resin): enough to make a queen, a campfire or a leaf umbrella, and to light fires. Press Y to turn soil into rocks, V to throw them.",
	]
	class_buttons.clear()
	for i in 2:
		var b := Button.new()
		b.custom_minimum_size = Vector2(540, 112)
		b.pressed.connect(choose_role.bind(i))
		var l := Label.new()
		l.text = descs[i]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
		l.offset_left = 12.0
		l.offset_right = -12.0
		l.offset_top = 8.0
		l.offset_bottom = -8.0
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(l)
		box.add_child(b)
		class_buttons.append(b)
	var hint := Label.new()
	hint.text = "Anything your new class cannot carry is dropped next to you. Press E or Esc to close."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(540, 0)
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	box.add_child(hint)

func refresh_class_menu() -> void:
	for i in class_buttons.size():
		var b := class_buttons[i] as Button
		b.disabled = (i == m.ant.role)   # the class you already are is greyed out

func choose_role(i: int) -> void:
	if i == m.ant.role:
		return
	var overflow := m.ant.set_role(i)
	var dropped := 0
	for k in overflow:
		var n := int(overflow[k])
		if n <= 0:
			continue
		dropped += n
		var p := Pickup.new()
		p.kind = k
		p.amount = n
		m.add_child(p)
		p.global_position = m.ant.global_position + Vector3(randf_range(-1.5, 1.5), 0.6, randf_range(-1.5, 1.5))
	apply_spray_role()
	m.dig.brush = minf(m.dig.brush, m.ant.stat("dig_max"))
	var msg := "You are now a %s ant." % Ant.ROLE_NAMES[i]
	if dropped > 0:
		msg += " You dropped %d items you cannot carry." % dropped
	m.show_message(msg)
	close_class_menu()

# Longer range for soldiers: the drops fly faster and live longer.
func apply_spray_role() -> void:
	var reach: float = m.ant.stat("spray_range")
	spray.initial_velocity_min = 13.0 * reach
	spray.initial_velocity_max = 17.0 * reach
	spray.lifetime = 0.45 * (1.0 + 0.35 * (reach - 1.0))

func convert_soil_to_rock() -> void:
	if m.ant.role != 1 or m.building.build_mode or m.ant.controls_locked:
		return
	if m.ant.rocks >= Ant.ROCK_CAP:
		m.show_message("You cannot carry more rocks.")
	elif m.ant.soil < Main.SOIL_PER_ROCK:
		m.show_message("You need %d soil to make a rock." % int(Main.SOIL_PER_ROCK))
	else:
		m.ant.soil -= Main.SOIL_PER_ROCK
		m.ant.rocks += 1

func throw_rock() -> void:
	if m.ant.umbrella_open:
		m.show_message("Fold your umbrella away first.")
		return
	if m.ant.role != 1 or m.building.build_mode or m.ant.controls_locked or rock_cd > 0.0:
		return
	if m.ant.rocks <= 0:
		m.show_message("No rocks. Press Y to turn soil into rocks.")
		return
	m.ant.rocks -= 1
	rock_cd = Main.ROCK_COOLDOWN
	var aim := -m.ant.camera.global_transform.basis.z
	var rock := RockShot.new()
	rock.world = m.world
	rock.damage = Main.ROCK_DAMAGE
	rock.velocity = (aim + Vector3(0, 0.12, 0)).normalized() * Main.ROCK_SPEED
	m.add_child(rock)
	rock.global_position = m.ant.global_position + m.ant.basis.y * 0.9 + aim * 1.2

# ---------- Fire ----------
# Fires only start when the ant lights one with resin (H). They burn, spread over grass,
# and hurt anything in them. Water (hold J) puts them out.

const FIRE_CAP := 60
# A burning line: hold H and sweep your aim along the ground to pour a line of resin; let go and the whole line
# catches at once, a wall of flame creatures will not cross. One resin pours LINE_PER_RESIN units of it.
const LINE_STEP := 1.6          # a fire every this far along the line
const LINE_PER_RESIN := 4.0
const LINE_MAX := 40.0
const LINE_FUEL := 20.0         # seconds each fire of the line burns even on bare ground
var line_pts: Array[Vector3] = []
var line_len := 0.0
var line_marks: Array = []
var h_down := false
const FIRE_RANGE := 9.0
const DOUSE_RANGE := 9.0
const WATER_DRAIN := 25.0   # water used per second of dousing

func setup_douse() -> void:
	douse_fx = Effects.make(110, 0.5, 0.36, true,
		[Color(0.85, 0.95, 1.0, 0.9), Color(0.4, 0.7, 1.0, 0.7), Color(0.2, 0.45, 1.0, 0.0)], [0.7, 1.0, 0.3])
	douse_fx.emitting = false
	douse_fx.direction = Vector3(0, 0, -1)
	douse_fx.spread = 10.0
	douse_fx.initial_velocity_min = 12.0
	douse_fx.initial_velocity_max = 16.0
	douse_fx.gravity = Vector3(0, -6.0, 0)
	m.add_child(douse_fx)

func handle_fire(delta: float) -> void:
	fire_cd -= delta
	var active := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not m.ant.controls_locked and not m.building.build_mode
	var h := active and Input.is_key_pressed(KEY_H)
	if h:
		trace_line()
	elif h_down:
		finish_line()
	h_down = h

	var dousing := active and Input.is_key_pressed(KEY_J) and m.ant.water > 0.0
	douse_fx.emitting = dousing
	if not dousing:
		return
	m.ant.water = maxf(0.0, m.ant.water - WATER_DRAIN * delta)
	var cam := m.ant.camera
	var aim := -cam.global_transform.basis.z
	var origin := m.ant.global_position + m.ant.basis.y * 0.7
	douse_fx.global_transform = Transform3D(Basis.looking_at(aim, m.ant.basis.y), origin)
	douse_splash_t -= delta
	if douse_splash_t <= 0.0:
		douse_splash_t = 0.12
		var wend := stream_end(origin, aim, DOUSE_RANGE)
		if wend != Vector3.INF:
			Effects.water_splash(m, wend)
	for f in Registry.of("fires"):
		if not is_instance_valid(f):
			continue
		var to_f: Vector3 = (f as Node3D).global_position - origin
		var d := to_f.length()
		if d < DOUSE_RANGE and d > 0.01 and to_f.normalized().dot(aim) > 0.8:
			(f as Fire).douse(delta)

# While H is held: follow your aim along the ground, marking where the resin goes.
func trace_line() -> void:
	var cam := m.ant.camera
	var hit = m.world.raycast(cam.global_position, -cam.global_transform.basis.z, FIRE_RANGE)
	if hit == null:
		return
	var p: Vector3 = (hit as Vector3) + Vector3(0, 0.15, 0)
	if line_pts.is_empty():
		line_pts.append(p)
		mark(p)
		return
	var last: Vector3 = line_pts[line_pts.size() - 1]
	var d := last.distance_to(p)
	if d < LINE_STEP:
		return
	var resin_len := float(int(m.ant.inventory["resin"])) * LINE_PER_RESIN
	if line_len + d > minf(LINE_MAX, resin_len):
		if line_len + LINE_STEP > resin_len:
			m.show_message("Out of resin for a longer line.")
		return
	var steps := int(d / LINE_STEP)
	for i in range(1, steps + 1):
		var q := last.lerp(p, float(i) / float(steps))
		line_pts.append(q)
		mark(q)
	line_len += d

# A drop of amber resin on the ground, showing where the line will burn.
func mark(p: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.18
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.55, 0.1)
	mat.emission_enabled = true
	mat.emission = Color(0.9, 0.45, 0.05)
	mat.emission_energy_multiplier = 0.6
	mat.roughness = 0.15
	mi.material_override = mat
	m.add_child(mi)
	mi.global_position = p - Vector3(0, 0.08, 0)
	line_marks.append(mi)

# H let go: a short tap lights one fire as before; a line catches all along.
func finish_line() -> void:
	var pts := line_pts.duplicate()
	for mk in line_marks:
		if is_instance_valid(mk):
			(mk as Node).queue_free()
	line_marks.clear()
	line_pts.clear()
	var length := line_len
	line_len = 0.0
	if pts.size() < 3:
		if fire_cd <= 0.0:
			fire_cd = 0.6
			light_fire()
		return
	var cost := maxi(1, ceili(length / LINE_PER_RESIN))
	if int(m.ant.inventory["resin"]) < cost:
		m.show_message("A line that long needs %d resin." % cost)
		return
	var lit := 0
	for p in pts:
		if spawn_fire(p, LINE_FUEL):
			lit += 1
	if lit > 0:
		m.ant.inventory["resin"] = int(m.ant.inventory["resin"]) - cost
		m.show_message("A line of fire, %d units long (%d resin). Creatures will not cross it." % [roundi(length), cost])

func light_fire() -> void:
	if m.ant.umbrella_open:
		m.show_message("Fold your umbrella away first.")
		return
	if int(m.ant.inventory["resin"]) <= 0:
		m.show_message("You need resin to light a fire. Collect the amber drops.")
		return
	var cam := m.ant.camera
	var hit = m.world.raycast(cam.global_position, -cam.global_transform.basis.z, FIRE_RANGE)
	if hit == null:
		m.show_message("Aim at the ground to light a fire.")
		return
	var pos: Vector3 = (hit as Vector3) + Vector3(0, 0.15, 0)
	if spawn_fire(pos, 7.0):
		m.ant.inventory["resin"] = int(m.ant.inventory["resin"]) - 1
		m.show_message("Fire lit. Hold J to put it out with water.")

# Returns true if a fire was started. start_fuel is how many seconds it burns on bare ground;
# grass and flowers around it feed it for longer.
func spawn_fire(pos: Vector3, start_fuel: float = 3.0) -> bool:
	if Registry.of("fires").size() >= FIRE_CAP:
		return false
	if m.water.water_surface_at(pos + Vector3(0, 0.3, 0)) > -1.0e8:
		return false   # nothing burns in water
	for f in Registry.of("fires"):
		if is_instance_valid(f) and (f as Node3D).global_position.distance_to(pos) < 1.2:
			return false
	var fire := Fire.new()
	fire.ant = m.ant
	fire.queen_getter = func(): return m.queen
	fire.spread_cb = spread_fire
	fire.burn_cb = burn_plants
	fire.heat_cb = heat_plants
	fire.fuel = start_fuel
	m.add_child(fire)
	fire.global_position = pos
	return true

# Burns the grass and flowers around a point and says how many went.
func burn_plants(pos: Vector3, radius: float) -> int:
	return m.cover.burn(pos, radius)   # grass and flowers burn away for good, leaving bare soil (ground_cover.gd)

# The wind that pushes fire along (the same direction as the swaying grass).
const WIND := Vector2(0.8, 0.6)

# Fire creeps only where there is something to burn, and mostly the way the wind blows.
# reach is 1 for a ground fire and larger for embers thrown off a burning tree.
func spread_fire(from: Vector3, reach: float = 1.0) -> void:
	var ang := randf() * TAU
	if randf() < 0.7:
		ang = WIND.angle() + randf_range(-1.1, 1.1)
	var dist := randf_range(1.8, 3.0) * reach
	var x := from.x + cos(ang) * dist
	var z := from.z + sin(ang) * dist
	if absf(x) > Main.HALF - 1.0 or absf(z) > Main.HALF - 1.0:
		return
	if m.cover.fuel(Vector3(x, from.y, z), 2.0) < 2:
		return   # bare ground, nothing to burn
	var hit = m.world.raycast(Vector3(x, from.y + 4.0, z), Vector3.DOWN, 10.0)
	if hit == null:
		return
	spawn_fire((hit as Vector3) + Vector3(0, 0.15, 0))

# Fire heats the bushes and trees beside it. After a few seconds of heat they catch.
func heat_plants(pos: Vector3, seconds: float) -> void:
	for pl in Registry.of("plants"):
		if not is_instance_valid(pl):
			continue
		var n := pl as Node3D
		if n.get_meta("burning", false) or n.get_meta("burnt", false):
			continue
		var off := n.global_position - pos
		if Vector2(off.x, off.z).length() > float(n.get_meta("burn_r", 3.0)) + 1.5:
			continue
		var heat := float(n.get_meta("heat", 0.0)) + seconds
		n.set_meta("heat", heat)
		if heat >= 2.5:
			ignite_plant(n)

func ignite_plant(n: Node3D) -> void:
	n.set_meta("burning", true)
	var pb := PlantBurn.new()
	pb.spread_cb = spread_fire
	pb.fire_cb = spawn_fire
	n.add_child(pb)
