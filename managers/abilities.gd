class_name Abilities
extends RefCounted

# Everything the ant can DO besides digging and building: spraying acid (hold G), choosing a class
# at your queen (E), ammo (Y to make, V to throw, Shift+V to switch), lighting fires (H) and putting
# them out with water (hold J), and how fire spreads. main.gd calls handle_spray(), handle_fire()
# and update_class_menu() every frame and forwards the key presses.

var m: Main

var spray: LiquidStream        # the acid spray (combat/liquid_stream.gd)
var wet_t := 0.0
var douse_wet_t := 0.0
var rock_cd := 0.0
var bomb_cd := 0.0            # acid bomb reload (AcidBomb.RELOAD); counts down in main.gd
var bomb_msg_at := 0          # when the "reloading" message may show again
var class_menu_open := false
var class_open_frame := -1
var class_layer: CanvasLayer
var class_buttons: Array = []
var douse_fx: LiquidStream     # the water spray
var fire_cd := 0.0
var splash_t := 0.0
var douse_splash_t := 0.0
var acid_recovery_wait := 0.0
var spray_on := false          # acid is spraying this frame (mound_raid.gd spoils nurseries with it)
var spray_hit := Vector3.INF   # where it lands, or INF

func setup(main: Main) -> void:
	m = main

const ACID_SPEED := 15.0      # launch speed of the acid jet (the soldier's is faster, so it reaches further)
const ACID_FALL := 4.0        # how much it drops over its flight
const ACID_EMPTY_RECOVERY := 0.75
const ACID_RESTART := 20.0
const WATER_SPEED := 14.0
const WATER_FALL := 7.0       # water arcs down more

func setup_spray() -> void:
	spray = LiquidStream.new()
	m.add_child(spray)
	spray.setup("acid")
	apply_spray_role()

# Where the sprays leave the ant: just in front of the head, so they read clearly from behind.
func jet_origin() -> Vector3:
	return m.ant.global_position + m.ant.basis.y * 0.55 - m.ant.basis.z * 0.45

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
			and not m.building.build_mode and not m.ant.umbrella_open and Settings.held(KEY_G)
	var spray_time := use_acid(delta, want)
	var spraying := spray_time > 0.0
	var cam := m.ant.camera
	var aim := -cam.global_transform.basis.z
	var origin := jet_origin()
	var end := spray.update(delta, spraying, origin, aim, m.ant.basis.y, m.get_world_3d().direct_space_state, [m.ant.get_rid()])
	spray_on = spraying
	spray_hit = end
	# Where the spray lands: drops spatter and fizz over the patch it covers, and leave wet, etched spots.
	splash_t -= delta
	wet_t -= delta
	if end != Vector3.INF and splash_t <= 0.0:
		splash_t = 0.07
		Effects.acid_splash(m, spray.scatter(end, origin))
		if wet_t <= 0.0:
			wet_t = 0.3
			Effects.wet_spot(m, spray.scatter(end, origin), true, spray.hit_normal)

	if not spraying:
		return
	give_away("acid smells of nothing a termite makes")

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
			cr.acid_hit_ms = Time.get_ticks_msec()   # an acid kill, if it dies now (upgrades.gd)
			m.ant.damage_creature(cr, Main.SPRAY_DPS * m.ant.stat("spray_dmg") * spray_time)

func use_acid(delta: float, want: bool) -> float:
	if m.ant.acid_locked and m.ant.acid >= ACID_RESTART:
		m.ant.acid_locked = false
	if want and m.ant.acid > 0.0 and not m.ant.acid_locked:
		var emptied := m.ant.acid <= Main.ACID_DRAIN * delta
		var spray_time := minf(delta, m.ant.acid / Main.ACID_DRAIN)
		m.ant.acid = maxf(0.0, m.ant.acid - Main.ACID_DRAIN * spray_time)
		if emptied:
			m.ant.acid = 0.0
			m.ant.acid_locked = true
			acid_recovery_wait = ACID_EMPTY_RECOVERY
			m.show_message("Out of acid. Let it recover.")
			recover_acid(delta - spray_time)
		return spray_time
	recover_acid(delta)
	return 0.0

func recover_acid(delta: float) -> void:
	var waiting := minf(delta, acid_recovery_wait)
	acid_recovery_wait -= waiting
	m.ant.acid = minf(m.ant.acid_max, m.ant.acid + Main.ACID_REGEN * (delta - waiting))

# Something no termite would do: at a mound it gives you away through termite scent (mound_raid.gd).
func give_away(why: String) -> void:
	if m.mound_raid != null:
		m.mound_raid.loud(why)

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
		"WORKER  [1]\nQuickest ant. Carries a lot of every resource and picks things up from further away. Average acid spray. Holds 2 acid bombs. Shift+V switches ammo, Y crafts, V throws.",
		"SOLDIER  [2]\nTougher, with a longer health bar and a powerful long acid spray. Carries soil, water and a small pack (30 sugar, 30 fiber, 10 pebbles, 10 silk, 10 resin). Holds 4 acid bombs. Shift+V switches rocks/bombs, Y crafts, V throws.",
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
	hint.text = "Extra resources are dropped. Excess bombs return acid up to your tank limit. Press E or Esc to close."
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
	var bombs_before := m.ant.acid_bombs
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
	if bombs_before > m.ant.acid_bombs:
		msg += " Excess bombs returned acid to your tank (up to its limit)."
	m.show_message(msg)
	close_class_menu()

# Longer range for soldiers: the drops fly faster and live longer.
func apply_spray_role() -> void:
	var reach: float = m.ant.stat("spray_range")
	# The drops fly as far as the spray's real reach, so what you see is what hurts.
	spray.set_power(ACID_SPEED * (1.0 + 0.45 * (reach - 1.0)), ACID_FALL, Main.SPRAY_RANGE * reach)

func toggle_ammo() -> void:
	if m.building.build_mode or m.ant.controls_locked:
		return
	m.ant.selected_ammo = Ant.Ammo.ACID_BOMB if m.ant.selected_ammo == Ant.Ammo.ROCK else Ant.Ammo.ROCK

func craft_ammo() -> void:
	if m.ant.selected_ammo == Ant.Ammo.ROCK:
		convert_soil_to_rock()
		return
	if m.building.build_mode or m.ant.controls_locked:
		return
	var count := mini(2, m.ant.acid_bomb_cap() - m.ant.acid_bombs)
	if count <= 0:
		m.show_message("You cannot carry more acid bombs (%d max)." % m.ant.acid_bomb_cap())
		return
	var cost := count * Ant.ACID_PER_BOMB
	if m.ant.acid < cost:
		m.show_message("You need %.1f acid to make %d acid bomb(s)." % [cost, count])
		return
	m.ant.acid -= cost
	m.ant.acid_bombs += count
	if m.ant.acid <= 0.0:
		m.ant.acid_locked = true
		acid_recovery_wait = ACID_EMPTY_RECOVERY
	m.show_message("Made %d acid bomb(s)." % count)

func throw_ammo() -> void:
	if m.ant.selected_ammo == Ant.Ammo.ROCK:
		throw_rock()
		return
	if m.ant.umbrella_open:
		m.show_message("Fold your umbrella away first.")
		return
	if m.building.build_mode or m.ant.controls_locked or rock_cd > 0.0:
		return
	if m.ant.acid_bombs <= 0:
		m.show_message("No acid bombs. Press Y to craft them from acid.")
		return
	if bomb_cd > 0.0:
		if Time.get_ticks_msec() > bomb_msg_at:
			bomb_msg_at = Time.get_ticks_msec() + 1500
			m.show_message("Acid bomb reloading: %.1f s." % bomb_cd)
		return
	m.ant.acid_bombs -= 1
	rock_cd = Main.ROCK_COOLDOWN
	bomb_cd = AcidBomb.RELOAD
	var aim := -m.ant.camera.global_transform.basis.z
	var bomb := AcidBomb.new()
	bomb.world = m.world
	bomb.thrower = m.ant
	bomb.velocity = (aim + Vector3(0, 0.12, 0)).normalized() * Main.ROCK_SPEED
	m.add_child(bomb)
	bomb.global_position = m.ant.global_position + m.ant.basis.y * 0.9 + aim * 1.2
	give_away("termites never throw things")

func convert_soil_to_rock() -> void:
	if m.building.build_mode or m.ant.controls_locked:
		return
	if m.ant.rocks >= m.ant.rock_cap():
		if m.ant.role == 1:
			m.show_message("You cannot carry more rocks.")
		else:
			m.show_message("You can carry %d rocks. Each level lets you carry more, and soldiers carry the most." % m.ant.rock_cap())
	elif m.ant.soil < Main.SOIL_PER_ROCK:
		m.show_message("You need %d soil to make a rock." % int(Main.SOIL_PER_ROCK))
	else:
		m.ant.soil -= Main.SOIL_PER_ROCK
		m.ant.rocks += 1

func throw_rock() -> void:
	if m.ant.umbrella_open:
		m.show_message("Fold your umbrella away first.")
		return
	if m.building.build_mode or m.ant.controls_locked or rock_cd > 0.0:
		return
	if m.ant.rocks <= 0:
		m.show_message("No rocks. Press Y to turn soil into rocks.")
		return
	m.ant.rocks -= 1
	rock_cd = Main.ROCK_COOLDOWN
	var aim := -m.ant.camera.global_transform.basis.z
	var rock := RockShot.new()
	rock.world = m.world
	rock.thrower = m.ant
	rock.damage = Main.ROCK_DAMAGE
	rock.velocity = (aim + Vector3(0, 0.12, 0)).normalized() * Main.ROCK_SPEED
	m.add_child(rock)
	rock.global_position = m.ant.global_position + m.ant.basis.y * 0.9 + aim * 1.2
	give_away("termites never throw things")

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
	douse_fx = LiquidStream.new()
	m.add_child(douse_fx)
	douse_fx.setup("water")
	douse_fx.set_power(WATER_SPEED, WATER_FALL, DOUSE_RANGE)

func handle_fire(delta: float) -> void:
	fire_cd -= delta
	var active := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not m.ant.controls_locked and not m.building.build_mode
	var h := active and Settings.held(KEY_H)
	if h:
		trace_line()
	elif h_down:
		finish_line()
	h_down = h

	var dousing := active and Settings.held(KEY_J) and m.ant.water > 0.0
	var cam := m.ant.camera
	var aim := -cam.global_transform.basis.z
	var origin := jet_origin()
	var wend := douse_fx.update(delta, dousing, origin, aim, m.ant.basis.y, m.get_world_3d().direct_space_state, [m.ant.get_rid()])
	douse_splash_t -= delta
	douse_wet_t -= delta
	if wend != Vector3.INF and douse_splash_t <= 0.0:
		douse_splash_t = 0.07
		Effects.water_splash(m, douse_fx.scatter(wend, origin))
		if douse_wet_t <= 0.0:
			douse_wet_t = 0.25
			Effects.wet_spot(m, douse_fx.scatter(wend, origin), false, douse_fx.hit_normal)
	if not dousing:
		return
	m.ant.water = maxf(0.0, m.ant.water - WATER_DRAIN * delta)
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
	var ground_problem := ""
	for p in pts:
		var problem := fire_ground_problem(p)
		if problem != "":
			ground_problem = problem
			continue
		if spawn_fire(p, LINE_FUEL):
			lit += 1
	if lit > 0:
		m.ant.inventory["resin"] = int(m.ant.inventory["resin"]) - cost
		m.show_message("A line of fire, %d units long (%d resin). Creatures will not cross it." % [roundi(length), cost])
		give_away("termites never light fires")
	elif ground_problem != "":
		m.show_message(ground_problem)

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
	var problem := fire_ground_problem(pos)
	if problem != "":
		m.show_message(problem)
		return
	if spawn_fire(pos, 7.0):
		m.ant.inventory["resin"] = int(m.ant.inventory["resin"]) - 1
		m.show_message("Fire lit. Hold J to put it out with water.")
		give_away("termites never light fires")

func fire_ground_problem(pos: Vector3) -> String:
	if m.terrain.biome_at(pos.x, pos.z) == Main.SWAMP:
		return "The swamp floor is too wet to light a fire."
	if m.water.water_surface_at(pos + Vector3(0, 0.3, 0)) > -1.0e8:
		return "You cannot light a fire in water."
	return ""

# Returns true if a fire was started. start_fuel is how many seconds it burns on bare ground;
# grass and flowers around it feed it for longer.
func spawn_fire(pos: Vector3, start_fuel: float = 3.0) -> bool:
	if Registry.of("fires").size() >= FIRE_CAP:
		return false
	if fire_ground_problem(pos) != "":
		return false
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
