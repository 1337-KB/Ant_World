class_name Digging
extends RefCounted

# Digging, filling and smoothing the ground: holding the mouse to dig a continuous tunnel, the dig
# size (mouse wheel or [ ]), the preview sphere that shows where you will dig, filling with soil
# (hold X), the rules that keep some ground undiggable (the royal cell, under pools and trees), and
# clearing grass and pebbles where the ground changes. main.gd calls handle_dig() and
# update_brush_preview() every frame.

var m: Main

var brush := Main.DIG_RADIUS         # current dig radius. Smoothing and filling scale with it.
var brush_preview: MeshInstance3D
var brush_show := 0.0          # seconds the dig size display stays on screen after you change it
const BRUSH_SHOW_TIME := 2.5
var dig_cooldown := 0.0
var tunnel_cooldown := 0.0
var dig_lock := false   # after placing or menu use, ignore the held button until it is released
var dig_hold := -1.0   # -1 while no button is held
var has_last_dig := false
var last_dig_point := Vector3.ZERO
var shape := 0                 # tunnel shapes first, then chamber shapes ([=] to change)
var preview_mat: StandardMaterial3D
var shape_meshes := {}         # shape name -> the see-through prism shown as its preview (size 1)
var leveling := false
var level_origin := Vector3.ZERO
var level_normal := Vector3.UP
var level_help_shown := false
var level_success_shown := false
var chamber_size := 0
const CHAMBER_NAMES := ["Round", "Rectangular", "Oval"]
const CHAMBER_WIDTHS := [4.0, 5.0, 6.0]
const CHAMBER_HEIGHT := 5.0
const CHAMBER_DURATIONS := [3.0, 4.5, 6.0]
const CHAMBER_UPDATE_INTERVAL := 0.1
var chamber_check_time := 0.0
var chamber_problem_cache := ""
var chamber_last_target := {}
var chamber_feedback := ""

const DIG_DURATION := 0.6
const DIG_UPDATE_INTERVAL := 1.0 / 30.0
const DIG_EFFECT_INTERVAL := 0.2
const TUNNEL_INTERVAL := 0.75
const TUNNEL_STEP := 1.0
const SOIL_COLOR := Color(0.42, 0.33, 0.24)
var jobs: Array = []           # digs still widening: {from, point, brush, shape, aim, up, t, carved_at, effect_at}

func setup(main: Main) -> void:
	m = main

# ---------- Digging ----------

# Hold left mouse to dig a continuous tunnel. Hold right mouse to smooth walls.
func handle_dig(delta: float) -> void:
	dig_cooldown -= delta
	tunnel_cooldown -= delta
	run_jobs(delta)
	if chamber_working():
		dig_hold = 0.0 if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else -1.0
		has_last_dig = false
		leveling = false
		return
	var fill_key := Settings.held(KEY_X)
	if not fill_key:
		level_help_shown = false
	elif not level_help_shown and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			and (m.mould == null or not m.mould.on) and (m.paint == null or not m.paint.on) and (m.planting == null or not m.planting.on):
		if (m.building.build_mode or m.crafting.held_type() != "") and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			m.show_message("Put away the held item and leave build mode to level surfaces.")
			level_help_shown = true
		elif not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			m.show_message("Aim at a floor or wall: [Hold X + right click] level, [Hold X + click] fill.")
			level_help_shown = true
	if dig_lock:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			dig_hold = -1.0
			has_last_dig = false
			leveling = false
			level_success_shown = false
			return   # still holding the button from placing or a menu click
		dig_lock = false
	var active := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not m.building.build_mode and m.crafting.held_type() == "" \
			and (m.mould == null or not m.mould.on) and (m.paint == null or not m.paint.on) and (m.planting == null or not m.planting.on)
	if chamber_dig_active() and active:
		var pressed := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		if pressed and dig_hold < 0.0 and not m.ant.controls_locked and not m.ant.swimming:
			excavate_chamber()
			heard()
		dig_hold = 0.0 if pressed else -1.0
		has_last_dig = false
		return
	var digging := active and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var smoothing := active and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	var leveling_now := smoothing and not digging and fill_key
	if not leveling_now:
		leveling = false
		level_success_shown = false

	if not digging:
		has_last_dig = false   # stroke ended
	if not (digging or smoothing):
		dig_hold = -1.0
		return
	var first := false
	if dig_hold < 0.0:
		dig_hold = 0.0
		first = true           # a fresh click digs exactly once, right away
	else:
		dig_hold += delta
	if not first and (dig_hold < Main.HOLD_DELAY or dig_cooldown > 0.0):
		return
	if digging and not fill_key and (tunnel_cooldown > 0.0 or chamber_working()):
		return

	var cam := m.ant.camera
	var hit = m.world.raycast(cam.global_position, -cam.global_transform.basis.z, Main.REACH)
	if hit == null:
		if leveling_now and (first or dig_cooldown <= 0.0):
			m.show_message("Aim at a nearby floor or wall to level it.")
			dig_cooldown = 0.6
		return
	var point: Vector3 = hit
	if digging and not fill_key and has_last_dig and last_dig_point.distance_to(point) < 6.0:
		point = last_dig_point.move_toward(point, TUNNEL_STEP)

	# The ground under and around water is too hard to dig.
	var target_normal := level_normal if leveling else (level_surface_normal(point, -cam.global_transform.basis.z) if leveling_now else Vector3.ZERO)
	var reach := maxf(brush, World.LEVEL_HALF_HEIGHT) if leveling_now else (brush if digging else brush * (Main.SMOOTH_RADIUS / Main.DIG_RADIUS))
	if leveling_now and target_normal != Vector3.ZERO and target_normal != Vector3.UP:
		reach = sqrt(brush * brush + World.LEVEL_HALF_HEIGHT * World.LEVEL_HALF_HEIGHT)
	var protected_point := project_level_point(point) if leveling_now and leveling else point
	var blocked := is_protected(protected_point, reach)
	if digging and has_last_dig and not blocked:
		blocked = is_protected(last_dig_point.lerp(point, 0.5), reach)
	if blocked:
		if first or (leveling_now and dig_cooldown <= 0.0):
			m.show_message("The ground here is too hard to dig.")
			if leveling_now:
				dig_cooldown = 0.6
		return
	heard()

	# Deep ground is made a moment after the ground near the surface. If you are about to dig into some that
	# is not made yet, make it now, so digging never opens a hole into nothing.
	if digging or leveling_now:
		var r := brush + 2.0
		var seen := {}
		for dx in [-r, r]:
			for dz in [-r, r]:
				var cp := World.world_to_chunk(floori(point.x + dx), floori(point.y - r), floori(point.z + dz))
				var col := Vector2i(cp.x, cp.z)
				if not seen.has(col) and m.world.is_pending(cp):
					seen[col] = true
					m.stream.make_deep_now(col)

	if leveling_now:
		if not leveling:
			if target_normal == Vector3.ZERO:
				if first or dig_cooldown <= 0.0:
					m.show_message("Aim at a floor or wall to level it.")
					dig_cooldown = 0.6
				return
			level_origin = point
			level_normal = target_normal
			leveling = true
		level_surface(project_level_point(point), level_normal)
		return

	if digging and Settings.held(KEY_X):
		has_last_dig = false
		fill_ground(point, -cam.global_transform.basis.z)
		return

	var dirty: Array[Vector3i]
	var clear_radius := brush * (Main.SMOOTH_RADIUS / Main.DIG_RADIUS) + 1.0
	if digging:
		if has_last_dig and last_dig_point.distance_to(point) < 0.5:
			return   # barely moved, skip
		var from := point
		if has_last_dig and last_dig_point.distance_to(point) < 6.0:
			from = last_dig_point   # connect to the previous point
		var duration := DIG_DURATION * pow(brush / Main.DIG_RADIUS, 2.0)
		var animation_duration := maxf(TUNNEL_INTERVAL, duration + (TUNNEL_INTERVAL - DIG_DURATION))
		jobs.append({"from": from, "point": point, "brush": brush, "shape": shape, "duration": duration, "aim": -cam.global_transform.basis.z,
			"up": m.ant.global_transform.basis.y, "t": 0.0, "carved_at": -1.0, "effect_at": -1.0, "removed": 0.0})
		m.ant.model.start_dig(animation_duration, maxi(1, roundi(animation_duration / TUNNEL_INTERVAL)))
		run_jobs(0.0)
		last_dig_point = point
		has_last_dig = true
		dig_cooldown = Main.DIG_INTERVAL
		tunnel_cooldown = animation_duration
		if m.pop != null:
			m.pop.maybe_worm(point)   # deep underground, the rock may burst open
		return
	else:
		var snap := m.content.surface_snapshot(point, clear_radius)   # what stands here, and how high its ground is
		dirty = m.world.smooth_sphere(point, brush * (Main.SMOOTH_RADIUS / Main.DIG_RADIUS))
		m.content.lift_from(snap)   # anything whose ground rose goes up with it instead of being buried

	dig_cooldown = Main.DIG_INTERVAL
	m.stream.mark_edited(dirty)
	m.stream.queue_remesh(dirty, point)
	clear_decor_near(point, clear_radius)
	m.content.wake_pickups(point, clear_radius)
	m.water.mark_water_dirty(point, clear_radius)

# Digging, filling or smoothing at a termite mound gives you away through termite scent (mound_raid.gd).
func heard() -> void:
	if m.mound_raid != null:
		m.mound_raid.loud("termites hear digging that is not their own")

# Coalesce missed updates into one carve rather than replaying terrain work after a slow frame.
func run_jobs(delta: float) -> void:
	for i in range(jobs.size() - 1, -1, -1):
		var j: Dictionary = jobs[i]
		j["t"] = float(j["t"]) + delta
		var chamber := j.has("chamber")
		var duration := float(j["duration"])
		var interval := CHAMBER_UPDATE_INTERVAL if chamber else DIG_UPDATE_INTERVAL
		var elapsed := minf(float(j["t"]), duration)
		var first := float(j["carved_at"]) < 0.0
		var finished := elapsed >= duration - 0.000001
		m.ui.show_excavation_progress(elapsed / duration, chamber)
		if first or finished or elapsed - float(j["carved_at"]) >= interval - 0.000001:
			var frac := 1.0 if finished else lerpf(0.35, 1.0, smoothstep(0.0, duration, elapsed))
			var effects := first or finished or elapsed - float(j["effect_at"]) >= DIG_EFFECT_INTERVAL - 0.000001
			if chamber:
				carve_chamber(j, frac, effects, finished)
			else:
				carve(j, float(j["brush"]) * frac, first, effects)
			j["carved_at"] = elapsed
			if effects:
				j["effect_at"] = elapsed
		if finished:
			if not chamber:
				m.ui.finish_excavation(float(j["removed"]) > 0.0, false)
			jobs.remove_at(i)

func carve(j: Dictionary, r: float, first: bool, effects: bool = true) -> void:
	var from: Vector3 = j["from"]
	var point: Vector3 = j["point"]
	var dirty: Array[Vector3i] = []
	var removed := 0.0
	if int(j["shape"]) == 0:
		dirty = m.world.dig_capsule(from, point, r)
		removed = m.world.last_removed
	else:
		# A shaped tunnel: the shape laid across the way you aim (its top toward your back), stamped along the
		# stroke often enough that the walls come out straight.
		var steps := maxi(1, ceili(from.distance_to(point) / (r * 0.5)))
		var seen := {}
		for i in steps:
			var at := from.lerp(point, float(i + 1) / float(steps)) if from != point else point
			for k in m.world.dig_shape(at, j["aim"], j["up"], r, TunnelShapes.NAMES[int(j["shape"])]):
				if not seen.has(k):
					seen[k] = true
					dirty.append(k)
			removed += m.world.last_removed
	j["removed"] = float(j["removed"]) + removed
	if removed > 0.01 and m.settling != null:
		m.settling.note_dig(point, r)   # a shallow hole fills back in after a while (settling.gd)
	var gained := removed * Main.SOIL_PER_VOLUME
	if gained > 0.0:
		if m.ant.soil + gained > m.ant.soil_cap() and first:
			m.show_message("Soil full. Extra is lost.")
		m.ant.soil = minf(m.ant.soil_cap(), m.ant.soil + gained)
	m.stream.mark_edited(dirty)
	m.stream.queue_remesh(dirty, point)
	var clear_radius := float(j["brush"]) + 2.0
	clear_decor_near(point, clear_radius)
	m.content.wake_pickups(point, clear_radius)
	m.water.mark_water_dirty(point, clear_radius)
	if removed > 0.01 and effects:
		spray(point, -(j["aim"] as Vector3), r, first)

# Soil thrown out of the hole, back toward the digger: crumbs that fall and a puff of dust.
func spray(point: Vector3, back: Vector3, r: float, first: bool) -> void:
	var power := clampf(r / Main.DIG_RADIUS, 0.4, 1.6) * (1.0 if first else 0.6)
	var at := point + back * (r * 0.4)
	var p := CPUParticles3D.new()
	p.amount = int(10.0 * power) + 4
	p.lifetime = 0.9
	p.explosiveness = 0.85
	p.local_coords = false
	p.direction = (back + Vector3.UP * 0.8).normalized()
	p.spread = 40.0
	p.initial_velocity_min = 2.0 * power
	p.initial_velocity_max = 5.0 * power
	p.gravity = Vector3(0, -18.0, 0)
	p.angular_velocity_min = -300.0
	p.angular_velocity_max = 300.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	var bit := SphereMesh.new()
	bit.radius = 0.07
	bit.height = 0.11
	bit.radial_segments = 5
	bit.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = SOIL_COLOR
	mat.roughness = 1.0
	bit.material = mat
	p.mesh = bit
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Effects.fire_once(m, at, p, 1.0)
	Effects.dust(m, at, 0.45 * power, SOIL_COLOR.lightened(0.2))

# A see-through ball at the aim point shows how big a hole you will dig.
func update_brush_preview() -> void:
	if brush_preview == null:
		brush_preview = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 24
		sm.rings = 12
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.95, 0.7, 0.18)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.no_depth_test = false
		preview_mat = mat
		shape_meshes["round"] = sm
		brush_preview.mesh = sm
		brush_preview.material_override = mat
		brush_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		brush_preview.visible = false
		m.add_child(brush_preview)
	if chamber_working():
		brush_preview.visible = false
		chamber_feedback = ""
		return
	if chamber_dig_active():
		update_chamber_preview()
		return
	chamber_feedback = ""
	preview_mat.no_depth_test = false
	brush_show -= m.get_process_delta_time()
	var level_preview := Settings.held(KEY_X) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var on := (brush_show > 0.0 or level_preview) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not m.building.build_mode and m.crafting.held_type() == "" \
			and not m.ant.controls_locked and not m.ant.swimming and (m.mould == null or not m.mould.on) and (m.paint == null or not m.paint.on) and (m.planting == null or not m.planting.on)
	if not on:
		brush_preview.visible = false
		return
	var cam := m.ant.camera
	var hit = m.world.raycast(cam.global_position, -cam.global_transform.basis.z, Main.REACH)
	if hit == null:
		brush_preview.visible = false
		return
	var point: Vector3 = hit
	var smoothing := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	var filling := Settings.held(KEY_X)
	var r := brush
	var mat2 := preview_mat
	var preview_normal := Vector3.UP
	if level_preview:
		mat2.albedo_color = Color(0.45, 0.9, 0.75, 0.3)
		if leveling:
			point = project_level_point(point)
			preview_normal = level_normal
		else:
			preview_normal = level_surface_normal(point, -cam.global_transform.basis.z)
			if preview_normal == Vector3.ZERO:
				brush_preview.visible = false
				return
	elif smoothing:
		r = brush * (Main.SMOOTH_RADIUS / Main.DIG_RADIUS)
		mat2.albedo_color = Color(0.6, 0.8, 1.0, 0.18)
	elif filling:
		r = FILL_RADIUS * brush / Main.DIG_RADIUS
		point -= -cam.global_transform.basis.z * r * 0.7
		mat2.albedo_color = Color(0.7, 0.5, 0.3, 0.22)
	else:
		mat2.albedo_color = Color(1.0, 0.95, 0.7, 0.18)
	var fade := 1.0 if level_preview else clampf(brush_show / 0.7, 0.0, 1.0)   # fades out over the last 0.7 seconds
	mat2.albedo_color.a *= fade
	if level_preview:
		if not shape_meshes.has("level"):
			var disc := CylinderMesh.new()
			disc.top_radius = 1.0
			disc.bottom_radius = 1.0
			disc.height = 0.04
			shape_meshes["level"] = disc
		brush_preview.mesh = shape_meshes["level"]
		var rotation := Basis(Quaternion(Vector3.UP, preview_normal))
		brush_preview.global_transform = Transform3D(rotation * Basis.from_scale(Vector3(r, 1.0, r)), point + preview_normal * 0.04)
		brush_preview.visible = true
		return
	var name: String = TunnelShapes.NAMES[shape] if not (smoothing or filling) else "round"
	brush_preview.mesh = shape_mesh(name)
	if name == "round":
		brush_preview.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * r), point)
	else:
		# Lined up the way dig_shape cuts: across the aim, its top toward the ant's back.
		var w := (-cam.global_transform.basis.z).normalized()
		var up := m.ant.global_transform.basis.y
		var u := up - w * up.dot(w)
		if u.length() < 0.1:
			var alt := Vector3.UP if absf(w.y) < 0.9 else Vector3.FORWARD
			u = alt - w * alt.dot(w)
		u = u.normalized()
		var x := u.cross(w).normalized()
		brush_preview.global_transform = Transform3D(Basis(x, u, w).scaled(Vector3.ONE * r), point)
	brush_preview.visible = true

# The preview of a tunnel shape: its outline pushed one unit each way, at size 1 (scaled to the dig size).
func shape_mesh(name: String) -> Mesh:
	if shape_meshes.has(name):
		return shape_meshes[name]
	var o := TunnelShapes.outline(name, 1.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := o.size()
	for i in n:
		var a := o[i]
		var b := o[(i + 1) % n]
		for v in [Vector3(a.x, a.y, -1), Vector3(b.x, b.y, -1), Vector3(b.x, b.y, 1), Vector3(a.x, a.y, -1), Vector3(b.x, b.y, 1), Vector3(a.x, a.y, 1)]:
			st.add_vertex(v)
	var tris := Geometry2D.triangulate_polygon(o)
	for zc in [-1.0, 1.0]:
		for t in tris:
			st.add_vertex(Vector3(o[t].x, o[t].y, zc))
	var mesh := st.commit()
	shape_meshes[name] = mesh
	return mesh

# [=]: the next tunnel or chamber shape.
func next_shape() -> void:
	var was_chamber := chamber_selected()
	shape = (shape + 1) % (TunnelShapes.NAMES.size() + CHAMBER_NAMES.size())
	if was_chamber or chamber_selected():
		dig_lock = true
		dig_hold = -1.0
		has_last_dig = false
		leveling = false
		level_success_shown = false
		chamber_check_time = 0.0
	brush_show = BRUSH_SHOW_TIME
	if chamber_selected():
		m.show_message("Chamber shape: %s. Aim at a wall and click; wheel or [ ] changes size." % CHAMBER_NAMES[chamber_shape()])
		return
	var tip := "" if shape == 0 else "   It shows best at a bigger dig size (mouse wheel)."
	m.show_message("Tunnel shape: %s.%s" % [TunnelShapes.LABELS[shape], tip])

func change_brush(amount: float) -> void:
	if chamber_dig_active():
		chamber_size = clampi(chamber_size + (1 if amount > 0 else -1), 0, CHAMBER_WIDTHS.size() - 1)
		chamber_check_time = 0.0
		m.show_message("Chamber size: %s." % ["small", "medium", "large"][chamber_size])
		return
	brush = clampf(snappedf(brush + amount, 0.1), Main.BRUSH_MIN, m.ant.stat("dig_max"))
	brush_show = BRUSH_SHOW_TIME

func chamber_selected() -> bool:
	return shape >= TunnelShapes.NAMES.size()

func chamber_dig_active() -> bool:
	return chamber_selected() and not Settings.held(KEY_X) and (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
			or not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT))

func chamber_shape() -> int:
	return shape - TunnelShapes.NAMES.size()

func chamber_target() -> Dictionary:
	var cam := m.ant.camera
	var aim := -cam.global_transform.basis.z
	var hit = m.world.raycast(cam.global_position, aim, Main.REACH)
	if hit == null or absf(aim.y) > 0.5 or m.ant.global_transform.basis.y.dot(Vector3.UP) < 0.8:
		return {}
	var normal := level_surface_normal(hit, aim)
	if normal == Vector3.ZERO or normal == Vector3.UP:
		return {}
	var forward := -normal
	var width: float = CHAMBER_WIDTHS[chamber_size]
	var depth := width * (1.5 if chamber_shape() == 2 else 1.0)
	var center: Vector3 = hit + forward * (depth - 2.0)
	center.y = m.ant.global_position.y
	return {"center": center, "forward": forward, "width": width, "depth": depth}

func invalid_chamber_preview() -> Dictionary:
	var cam := m.ant.camera
	var aim := -cam.global_transform.basis.z
	var hit = m.world.raycast(cam.global_position, aim, Main.REACH)
	var reason := "Aim at a nearby tunnel wall."
	if m.ant.global_transform.basis.y.dot(Vector3.UP) < 0.8:
		reason = "Stand upright on a floor to place a chamber."
	elif hit != null and absf(aim.y) > 0.5:
		reason = "Look toward a wall, not the floor or ceiling."
	elif hit != null:
		reason = "Aim at a wall, not the floor or ceiling."
	var forward := Vector3(aim.x, 0.0, aim.z)
	if forward.length_squared() < 0.0001:
		var right := cam.global_transform.basis.x
		forward = Vector3.UP.cross(Vector3(right.x, 0.0, right.z))
	forward = forward.normalized()
	var width: float = CHAMBER_WIDTHS[chamber_size]
	var depth := width * (1.5 if chamber_shape() == 2 else 1.0)
	var point: Vector3 = hit if hit != null else cam.global_position + aim * Main.REACH
	var center := point + forward * (depth - 2.0)
	center.y = m.ant.global_position.y
	return {"target": {"center": center, "forward": forward, "width": width, "depth": depth}, "reason": reason}

func chamber_problem(target: Dictionary) -> String:
	var center: Vector3 = target["center"]
	var forward: Vector3 = target["forward"]
	var right := Vector3.UP.cross(forward)
	var width: float = target["width"]
	var depth: float = target["depth"]
	var ex := absf(right.x) * width + absf(forward.x) * depth + 2.0
	var ez := absf(right.z) * width + absf(forward.z) * depth + 2.0
	if floori(center.y - 1.0) < World.BEDROCK_Y:
		return "Too close to bedrock for a chamber."
	var lo := World.world_to_chunk(floori(center.x - ex), floori(center.y - 1.0), floori(center.z - ez))
	var hi := World.world_to_chunk(ceili(center.x + ex), ceili(center.y + CHAMBER_HEIGHT + 1.0), ceili(center.z + ez))
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.z, hi.z + 1):
			if not m.stream.col_data.has(Vector2i(cx, cz)):
				return "Terrain is still loading here. Wait before excavating."
			for cy in range(lo.y, hi.y + 1):
				if m.world.is_pending(Vector3i(cx, cy, cz)):
					return "Deep terrain is still loading here. Wait before excavating."
	for x in range(floori(center.x - ex), ceili(center.x + ex) + 1, 2):
		for z in range(floori(center.z - ez), ceili(center.z + ez) + 1, 2):
			if center.y + CHAMBER_HEIGHT + 2.0 > m.terrain.ground_height(x, z):
				return "The chamber needs more ground above it. Dig deeper first."
			if is_protected(Vector3(x, center.y + CHAMBER_HEIGHT * 0.5, z), CHAMBER_HEIGHT * 0.5 + 2.0):
				return "Protected ground is too close to this chamber."
	var reach := sqrt(width * width + depth * depth + CHAMBER_HEIGHT * CHAMBER_HEIGHT)
	for kind in ["placeables", "pieces"]:
		for node in Registry.of(kind):
			if not is_instance_valid(node) or node.is_queued_for_deletion():
				continue
			var size: Vector3 = Crafting.RECIPES[node.type]["size"] if node is Placeable else Piece.TYPES[node.type]["size"]
			if node.global_position.distance_to(center + Vector3.UP * CHAMBER_HEIGHT * 0.5) < reach + size.length() * 0.5:
				return "Move nearby placed items before excavating."
	return ""

func chamber_mesh() -> Mesh:
	var key := "chamber_box" if chamber_shape() == 1 else "chamber_dome"
	if shape_meshes.has(key):
		return shape_meshes[key]
	if chamber_shape() == 1:
		var box := BoxMesh.new()
		box.size = Vector3(2, 1, 2)
		shape_meshes[key] = box
		return box
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in 12:
		var a0 := float(ring) * PI * 0.5 / 12.0
		var a1 := float(ring + 1) * PI * 0.5 / 12.0
		for segment in 32:
			var t0 := TAU * float(segment) / 32.0
			var t1 := TAU * float(segment + 1) / 32.0
			var p0 := Vector3(cos(a0) * cos(t0), sin(a0), cos(a0) * sin(t0))
			var p1 := Vector3(cos(a0) * cos(t1), sin(a0), cos(a0) * sin(t1))
			var p2 := Vector3(cos(a1) * cos(t0), sin(a1), cos(a1) * sin(t0))
			var p3 := Vector3(cos(a1) * cos(t1), sin(a1), cos(a1) * sin(t1))
			for p in [p0, p1, p2, p1, p3, p2]:
				st.add_vertex(p)
			if ring == 0:
				for p in [Vector3.ZERO, p1, p0]:
					st.add_vertex(p)
	var mesh := st.commit()
	shape_meshes[key] = mesh
	return mesh

func update_chamber_preview() -> void:
	var active := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not m.ant.controls_locked \
			and not m.building.build_mode and m.crafting.held_type() == "" and not m.mould.on and not m.paint.on and not m.planting.on
	if not active:
		chamber_feedback = ""
		brush_preview.visible = false
		return
	update_active_chamber_preview()

func update_active_chamber_preview() -> void:
	var target := chamber_target() if not m.ant.swimming else {}
	if target.is_empty():
		var invalid := invalid_chamber_preview()
		target = invalid["target"]
		chamber_feedback = "You cannot excavate a chamber while swimming." if m.ant.swimming else invalid["reason"]
		chamber_last_target = {}
		chamber_check_time = 0.0
	else:
		chamber_check_time -= m.get_process_delta_time()
		var moved := chamber_last_target.is_empty()
		if not moved:
			moved = (target["center"] as Vector3).distance_to(chamber_last_target["center"]) > 0.02 \
					or (target["forward"] as Vector3).dot(chamber_last_target["forward"]) < 0.99999
		if chamber_check_time <= 0.0 or (moved and chamber_check_time <= 1.85):
			chamber_problem_cache = chamber_problem(target)
			chamber_last_target = target
			chamber_check_time = 2.0
			moved = false
		chamber_feedback = "Checking placement..." if moved else chamber_problem_cache
	var center: Vector3 = target["center"]
	var forward: Vector3 = target["forward"]
	var right := Vector3.UP.cross(forward)
	var scale := Vector3(target["width"], CHAMBER_HEIGHT, target["depth"])
	if chamber_shape() == 1:
		center.y += CHAMBER_HEIGHT * 0.5
	brush_preview.mesh = chamber_mesh()
	brush_preview.global_transform = Transform3D(Basis(right, Vector3.UP, forward) * Basis.from_scale(scale), center)
	preview_mat.no_depth_test = true
	preview_mat.albedo_color = Color(0.35, 0.9, 0.65, 0.17) if chamber_feedback == "" else Color(1.0, 0.12, 0.1, 0.32)
	brush_preview.visible = true

func excavate_chamber() -> void:
	if not jobs.is_empty() or tunnel_cooldown > 0.0:
		return
	var target := chamber_target()
	if target.is_empty():
		m.show_message(invalid_chamber_preview()["reason"])
		return
	var problem := chamber_problem(target)
	if problem != "":
		m.show_message(problem)
		return
	var duration: float = CHAMBER_DURATIONS[chamber_size]
	jobs.append({"chamber": target.duplicate(), "rectangular": chamber_shape() == 1, "duration": duration,
		"t": 0.0, "carved_at": -1.0, "effect_at": -1.0, "removed": 0.0, "full": false})
	m.ant.model.start_dig(duration, roundi(duration / TUNNEL_INTERVAL))
	tunnel_cooldown = duration
	run_jobs(0.0)

func chamber_working() -> bool:
	for job in jobs:
		if job.has("chamber"):
			return true
	return false

func carve_chamber(job: Dictionary, fraction: float, effects: bool, finished: bool) -> void:
	var target: Dictionary = job["chamber"]
	var width: float = target["width"]
	var depth: float = target["depth"]
	var forward: Vector3 = target["forward"]
	var center: Vector3 = target["center"]
	# Grow inward from the entrance rather than opening a disconnected pocket at the room's middle.
	var at := center - forward * depth * (1.0 - fraction)
	var dirty := m.world.dig_chamber(at, forward, width * fraction, depth * fraction,
		CHAMBER_HEIGHT * fraction, job["rectangular"])
	if dirty.is_empty():
		if finished:
			show_chamber_result(job)
		return
	job["removed"] = float(job["removed"]) + m.world.last_removed
	var gained := m.world.last_removed * Main.SOIL_PER_VOLUME
	job["full"] = bool(job["full"]) or m.ant.soil + gained > m.ant.soil_cap()
	m.ant.soil = minf(m.ant.soil_cap(), m.ant.soil + gained)
	m.stream.mark_edited(dirty)
	m.stream.queue_remesh(dirty, center)
	var radius := sqrt(width * width + depth * depth + CHAMBER_HEIGHT * CHAMBER_HEIGHT * 0.25) + 2.0
	clear_decor_near(center, radius)
	m.content.wake_pickups(center + Vector3.UP * CHAMBER_HEIGHT * 0.5, radius)
	m.water.mark_water_dirty(center + Vector3.UP * CHAMBER_HEIGHT * 0.5, radius)
	if m.settling != null:
		m.settling.note_dig(center + Vector3.UP * CHAMBER_HEIGHT * 0.5, CHAMBER_HEIGHT * 0.5)
	if effects:
		spray(at + Vector3.UP * CHAMBER_HEIGHT * fraction * 0.5, -forward, width * fraction, false)
	if finished:
		show_chamber_result(job)

func show_chamber_result(job: Dictionary) -> void:
	m.ui.finish_excavation(float(job["removed"]) > 0.0, true)
	if float(job["removed"]) <= 0.0:
		m.show_message("There is no ground to excavate here.")
	else:
		m.show_message("Chamber ready! Soil full; extra is lost." if job["full"] else "Chamber ready!")

# Hold X and click to spend carried soil and build ground back up where you aim.
const FILL_RADIUS := 1.8
const WATER_PER_FILL := 0.25   # water spent per unit of ground added. Dry soil will not pack, so it needs mixing into mud.

func level_surface_normal(point: Vector3, aim: Vector3) -> Vector3:
	var e := 0.35
	var gradient := Vector3(
		m.world.sample_density(point + Vector3(e, 0, 0)) - m.world.sample_density(point - Vector3(e, 0, 0)),
		m.world.sample_density(point + Vector3(0, e, 0)) - m.world.sample_density(point - Vector3(0, e, 0)),
		m.world.sample_density(point + Vector3(0, 0, e)) - m.world.sample_density(point - Vector3(0, 0, e)))
	if gradient.length_squared() <= 0.0001:
		return Vector3.ZERO
	var normal := -gradient.normalized()
	var horizontal := Vector3(normal.x, 0.0, normal.z)
	var aim_horizontal := Vector3(aim.x, 0.0, aim.z)
	# Looking into a bumpy wall can hit a steeply sloped patch whose normal points upward.
	if horizontal.length_squared() > 0.09 and absf(aim.y) < 0.5 and aim_horizontal.length_squared() > 0.0 \
			and absf(horizontal.normalized().dot(aim_horizontal.normalized())) > 0.6:
		return horizontal.normalized()
	if normal.y > 0.55:
		return Vector3.UP
	if normal.y < -0.55:
		return Vector3.ZERO
	return horizontal.normalized()

func project_level_point(point: Vector3) -> Vector3:
	return point - level_normal * (point - level_origin).dot(level_normal)

func level_surface(point: Vector3, normal: Vector3 = Vector3.UP) -> void:
	var ant_pos := m.ant.global_position
	var ant_offset := ant_pos - point
	var in_way := Vector2(ant_offset.x, ant_offset.z).length() < brush + 0.9 and absf(ant_offset.y) < 2.5
	if normal != Vector3.UP:
		var depth := ant_offset.dot(normal)
		in_way = absf(depth) < World.LEVEL_HALF_HEIGHT + 0.9 and (ant_offset - normal * depth).length() < brush + 1.4
	if in_way:
		m.show_message("You are in the way. Step back to level here.")
		dig_cooldown = 0.6
		return
	for kind in ["placeables", "pieces"]:
		for node in Registry.of(kind):
			if not is_instance_valid(node) or node.is_queued_for_deletion():
				continue
			var size: Vector3 = Crafting.RECIPES[node.type]["size"] if node is Placeable else Piece.TYPES[node.type]["size"]
			var pos: Vector3 = node.global_position
			var offset := pos - point
			var nearby := Vector2(offset.x, offset.z).length() < brush + Vector2(size.x, size.z).length() * 0.5 \
					and absf(offset.y) < 2.0 + size.length() * 0.5
			if normal != Vector3.UP:
				var depth := offset.dot(normal)
				var extent := size.length()
				nearby = absf(depth) < World.LEVEL_HALF_HEIGHT + extent and (offset - normal * depth).length() < brush + extent
			if nearby:
				m.show_message("Move nearby placed items before leveling this surface.")
				dig_cooldown = 0.6
				return
	var plan := m.world.plan_floor_level(point, brush) if normal == Vector3.UP else m.world.plan_wall_level(point, brush, normal)
	if (plan["edits"] as Dictionary).is_empty():
		if int(plan["floors"]) == 0:
			m.show_message("No open surface on this plane. Release and aim again.")
		elif not level_success_shown:
			m.show_message("This surface is already level here.")
		dig_cooldown = 0.6
		return
	var added: float = plan["added"]
	var removed: float = plan["removed"]
	var soil_needed := added * Main.SOIL_PER_VOLUME
	var soil_available := m.ant.soil + removed * Main.SOIL_PER_VOLUME
	if soil_needed > soil_available + 0.0001:
		m.show_message("Not enough soil to level this surface. Dig some first.")
		dig_cooldown = 0.6
		return
	var water_needed := added * WATER_PER_FILL
	if water_needed > m.ant.water + 0.0001:
		m.show_message("Not enough water to pack the soil. Drink at a pool first.")
		dig_cooldown = 0.6
		return
	var snap := m.content.surface_snapshot(point, brush + 1.0)
	var dirty := m.world.apply_floor_level(plan)
	dig_cooldown = Main.DIG_INTERVAL
	if dirty.is_empty():
		return
	m.ant.soil = minf(m.ant.soil_cap(), maxf(0.0, soil_available - soil_needed))
	m.ant.water = maxf(m.ant.water - water_needed, 0.0)
	if not level_success_shown:
		m.show_message("Surface leveled. Keep holding to extend it; release to choose a new plane.")
		level_success_shown = true
	m.content.lift_from(snap)
	m.stream.mark_edited(dirty)
	m.stream.queue_remesh(dirty, point)
	clear_decor_near(point, brush + 1.0)
	m.content.wake_pickups(point, brush + 1.0)
	m.water.mark_water_dirty(point, brush + 1.0)

func fill_ground(point: Vector3, aim: Vector3) -> void:
	if m.ant.soil < 1.0:
		m.show_message("No soil. Dig some first, then hold X and click to fill.")
		dig_cooldown = 0.6
		return
	if m.ant.water < 1.0:
		m.show_message("No water. Soil needs water to pack into mud. Drink at a pool (hold F) first.")
		dig_cooldown = 0.6
		return
	# Center the blob a little in front of the surface so it grows outward from it.
	var fr := FILL_RADIUS * brush / Main.DIG_RADIUS
	var center := point - aim.normalized() * fr * 0.7
	if m.ant.global_position.distance_to(center) < fr + 0.9 \
			or (m.ant.global_position + m.ant.basis.y * 0.4).distance_to(center) < fr + 0.9:
		m.show_message("You are in the way. Step back to fill here.")
		dig_cooldown = 0.6
		return
	var snap := m.content.surface_snapshot(center, fr + 1.0)
	var dirty := m.world.fill_sphere(center, fr)
	if dirty.is_empty():
		return
	m.content.lift_from(snap)   # things on the ground you filled under stay on top of it
	m.ant.soil = maxf(0.0, m.ant.soil - m.world.last_added * Main.SOIL_PER_VOLUME)
	m.ant.water = maxf(0.0, m.ant.water - m.world.last_added * WATER_PER_FILL)
	dig_cooldown = Main.DIG_INTERVAL
	m.stream.mark_edited(dirty)
	m.stream.queue_remesh(dirty, center)
	m.content.wake_pickups(center, fr + 1.0)
	m.water.mark_water_dirty(center, fr + 1.0)

# Only a thin slab of ground is locked, so water and trees always have something under them.
# Pools and pockets lock the layer under their water, and trees and boulders lock the ground
# just under their base. Everything deeper, and everything beside them, is diggable.
const POOL_LOCK_DEPTH := 3.0       # how far below a pool or pocket floor stays solid
const OBSTACLE_LOCK_DEPTH := 5.0   # how far below a tree or boulder base stays solid

# True if a dig of this radius at this point would cut into one of those locked slabs.
func is_protected(point: Vector3, radius: float) -> bool:
	var top := point.y + radius      # the highest and lowest points the dig reaches
	var bottom := point.y - radius

	for p in m.terrain.pools_at(point.x, point.z):
		var reach := float(p["radius"]) * (1.12 if p.get("lake", false) else 1.4) + radius
		if m.terrain.pool_dist(p, point.x, point.z) < reach \
				and top > float(p["floor"]) - POOL_LOCK_DEPTH and bottom < float(p["level0"]) + 0.5:
			return true

	if m.terrain.edge_dist(point.x, point.z) < Main.RIVER_WIDTH + radius and top > Main.RIVER_BED_Y - POOL_LOCK_DEPTH and bottom < Main.RIVER_LEVEL + 0.5:
		return true   # the riverbed stays, so the river keeps its water

	# The royal cell has thick walls while its colony lives: the only way in is the guarded antechamber.
	var mm := m.terrain.mound_near(point.x, point.z)
	if not mm.is_empty() and not bool(mm["dead"]):
		var rc: Vector3 = mm["royal"]
		var rr: Vector3 = mm["royal_r"]
		var rq := Vector3((point.x - rc.x) / rr.x, (point.y - rc.y) / rr.y, (point.z - rc.z) / rr.z)
		if (rq.length() - 1.0) * 6.6 < Main.ROYAL_WALL + radius:
			return true

	for p in m.terrain.pockets_at_cell(Vector2i(floori(point.x / Main.POCKET_CELL), floori(point.z / Main.POCKET_CELL))):
		var pos: Vector3 = p["pos"]
		var r: Vector3 = p["radii"]
		var q := Vector2((point.x - pos.x) / (r.x * 1.3 + radius), (point.z - pos.z) / (r.z * 1.3 + radius))
		if q.length() < 1.0 and top > float(p["floor"]) - POOL_LOCK_DEPTH and bottom < float(p["level"]):
			return true

	for o in m.content.obstacles_near(point.x, point.z):
		var op: Vector3 = o["pos"]
		if Vector2(point.x - op.x, point.z - op.z).length() < float(o["radius"]) + radius * 0.5 \
				and top > op.y - OBSTACLE_LOCK_DEPTH and bottom < op.y + 2.0:
			return true
	return false

# Hide grass and pebbles whose ground has been dug away. Returns how many were hidden.
# With burn = true it is a fire: only plants go (grass, flowers, ferns), never pebbles.
func clear_decor_near(point: Vector3, radius: float, burn: bool = false) -> int:
	var count := 0
	for decor in m.stream.decor_sets:
		var rect: Rect2 = decor["rect"]
		if not rect.grow(radius + 1.0).has_point(Vector2(point.x, point.z)):
			continue   # nothing of this square is near the dig
		if burn and decor.has("bodies"):
			continue   # pebbles do not burn
		var mm: MultiMesh = decor["mm"]
		var pos: Array = decor["pos"]
		var hidden: Array = decor["hidden"]
		for i in pos.size():
			if hidden[i] == 1:
				continue
			var p: Vector3 = pos[i]
			if Vector2(p.x - point.x, p.z - point.z).length() > radius:
				continue
			if m.world.sample_density(p - Vector3(0, 0.3, 0)) < 0.0:
				hidden[i] = 1
				count += 1
				mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), p))
				if decor.has("bodies") and decor["bodies"][i] != null:
					decor["bodies"][i].queue_free()   # the pebble is gone, so its solid body goes too
	return count

# How many plants stand within radius of a point and could burn (counts only, changes nothing).
func fuel_near(point: Vector3, radius: float) -> int:
	var count := 0
	for decor in m.stream.decor_sets:
		var rect: Rect2 = decor["rect"]
		if not rect.grow(radius + 1.0).has_point(Vector2(point.x, point.z)) or decor.has("bodies"):
			continue
		var pos: Array = decor["pos"]
		var hidden: Array = decor["hidden"]
		for i in pos.size():
			if hidden[i] == 1:
				continue
			var p: Vector3 = pos[i]
			if Vector2(p.x - point.x, p.z - point.z).length() <= radius:
				count += 1
	return count
