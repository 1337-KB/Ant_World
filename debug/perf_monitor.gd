class_name PerfMonitor
extends RefCounted

# A timing panel for finding out what the game is busy with. F3 shows or hides it.
# Each line is a part of the game that shares the frame: how many milliseconds it used per frame on average over the last
# second, and the worst single frame. Under that are the waiting lines (how much of the world is still to build) and a
# clock that counts how long the world took to finish loading the last time you moved or teleported.
# Everything is also printed to the Output panel every 5 seconds while the panel is open, so it can be copied out.
#
# Use: var t := m.perf.mark() before some work, then m.perf.add("name", t) after it.

var m: Main
var layer: CanvasLayer
var label: Label
var shown := false
var window := {}          # name -> total usec this window
var worst := {}           # name -> worst usec in one call this window (summed per frame below)
var frame_acc := {}       # name -> usec so far this frame
var frames := 0
var timer := 0.0
var print_timer := 0.0
var text_cache := ""
var loading_since := -1.0
var last_load_secs := 0.0
var seen_busy := false
var frame_sum := 0.0          # real frame time this window (ms)
var physics_sum := 0.0        # physics time this window (ms): each step's time, times the steps run that frame
var steps_sum := 0
var last_phys_frames := -1
var busy_timer := 0.0
var busy_text := ""           # which kinds of nodes run code every frame, and how many of each
# Inside a physics step: how long all the nodes' own physics code takes (scripts, between two marker nodes that run
# first and last), the rest being the physics engine itself (collisions, contacts, moving bodies); and which kinds of
# creature take the most (crawler.gd, dragonfly.gd and ant.gd time themselves while the panel is open).
static var timing_physics := false
static var phys_by_kind := {}        # kind -> usec this window
var phys_scripts_usec := 0
var phys_steps := 0
var step_start := 0

static func add_physics(kind: String, usec: int) -> void:
	phys_by_kind[kind] = int(phys_by_kind.get(kind, 0)) + usec

class StepMark extends Node:
	var monitor: PerfMonitor
	var first := true
	func _physics_process(_delta: float) -> void:
		if first:
			monitor.step_start = Time.get_ticks_usec()
		else:
			monitor.phys_scripts_usec += Time.get_ticks_usec() - monitor.step_start
			monitor.phys_steps += 1

func setup(main: Main) -> void:
	m = main
	layer = CanvasLayer.new()
	layer.layer = 100
	m.add_child(layer)
	label = Label.new()
	label.position = Vector2(470, 90)
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(1, 1, 0.7))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 5)
	label.visible = false
	layer.add_child(label)
	RenderingServer.viewport_set_measure_render_time(m.get_viewport().get_viewport_rid(), true)   # lets us read how long drawing takes
	for first in [true, false]:
		var mark := StepMark.new()
		mark.monitor = self
		mark.first = first
		mark.process_physics_priority = -100000 if first else 100000
		mark.process_mode = Node.PROCESS_MODE_ALWAYS
		m.add_child(mark)

## The kinds of nodes that run code every frame (_process or _physics_process), most numerous first: thousands of small
## ones (pickups, creatures, plants) can cost more than one big system.
func count_busy() -> String:
	var counts := {}
	var stack: Array[Node] = [m]
	var total := 0
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if not (n.is_processing() or n.is_physics_processing()) or not n.can_process():
			continue
		var sc = n.get_script()
		if sc == null:
			continue
		var name: String = (sc as Script).get_global_name()
		if name == "":
			name = (sc as Script).resource_path.get_file().get_basename()
		counts[name] = int(counts.get(name, 0)) + 1
		total += 1
	var list := counts.keys()
	list.sort_custom(func(a, b): return int(counts[a]) > int(counts[b]))
	var parts := PackedStringArray()
	for i in mini(6, list.size()):
		parts.append("%s %d" % [list[i], counts[list[i]]])
	return "%d nodes: %s" % [total, ", ".join(parts)]

# ---------- What is drawn near you, by kind ----------
# Every mesh in view range (within the camera's reach and its own visibility range), counted by what it belongs to:
# objects and triangles. (Each object is drawn again for every shadow slice it falls in, so the totals on the
# "draw calls" line are higher.)
var drawn_text := ""
var tri_cache := {}

func mesh_tris(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	var id := mesh.get_instance_id()
	if tri_cache.has(id):
		return tri_cache[id]
	var n := 0
	if mesh is ArrayMesh:
		var am := mesh as ArrayMesh
		for si in am.get_surface_count():
			var il := am.surface_get_array_index_len(si)
			n += (il if il > 0 else am.surface_get_array_len(si)) / 3
	else:
		n = mesh.get_faces().size() / 3
	tri_cache[id] = n
	return n

func drawn_kind(g: GeometryInstance3D, regions: Dictionary, chunks: Dictionary) -> String:
	if chunks.has(g.get_instance_id()):
		return "ground"
	if g.has_meta("leafy"):
		return "tree leaves"
	if g.material_override != null and g.material_override == OakTree.bark_material():
		return "tree wood"
	var n: Node = g
	while n != null and n != m:
		var sc = n.get_script()
		if sc != null:
			var nm: String = (sc as Script).get_global_name()
			return nm if nm != "" else (sc as Script).resource_path.get_file().get_basename()
		if n.get_parent() != null and regions.has(n.get_parent().get_instance_id()):
			return "region " + str(n.get_meta("made_by", "other"))
		if n.get_parent() == m:
			return String(n.name)
		n = n.get_parent()
	return "other"

func count_drawn() -> String:
	var cam := m.get_viewport().get_camera_3d()
	if cam == null:
		return ""
	var at := cam.global_position
	var reach := cam.far
	var regions := {}
	for r in m.stream.region_nodes.values():
		regions[(r as Node).get_instance_id()] = true
	var chunks := {}
	for c in m.stream.chunk_nodes.values():
		chunks[(c as Node).get_instance_id()] = true
	var objs := {}
	var tris := {}
	var stack: Array[Node] = [m]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and not (n as Node3D).visible:
			continue
		if n is CanvasItem or n is CanvasLayer:
			continue
		stack.append_array(n.get_children())
		var g := n as GeometryInstance3D
		if g == null or g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var d := g.global_position.distance_to(at)
		if d > reach + 30.0 or (g.visibility_range_end > 0.0 and d > g.visibility_range_end) or d < g.visibility_range_begin:
			continue
		var t := 0
		if g is MeshInstance3D:
			t = mesh_tris((g as MeshInstance3D).mesh)
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
			var mm := (g as MultiMeshInstance3D).multimesh
			var count := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			t = mesh_tris(mm.mesh) * count
		else:
			continue
		var k := drawn_kind(g, regions, chunks)
		objs[k] = int(objs.get(k, 0)) + 1
		tris[k] = int(tris.get(k, 0)) + t
	var keys := tris.keys()
	keys.sort_custom(func(a, b): return int(tris[a]) > int(tris[b]))
	var parts := PackedStringArray()
	for i in mini(8, keys.size()):
		parts.append("%s %d/%dk" % [keys[i], objs[keys[i]], int(tris[keys[i]]) / 1000])
	# Four to a line, so the list fits on the screen.
	var lines := PackedStringArray()
	for i in range(0, parts.size(), 4):
		lines.append(", ".join(parts.slice(i, i + 4)))
	return "\n    ".join(lines)

# ---------- What is the graphics card busy with? ----------
# F2 hides one kind of thing at a time (then the next, then none), so the GPU figure on this panel shows what each
# costs: stand still, press F2, wait two seconds, read the GPU line, and so on round. Only what is built now is hidden
# (walk on and new ground or trees show again).
const HIDE := ["nothing", "grass", "tree leaves", "all trees, plants and rocks", "ground (near)", "distant terrain",
	"water", "shadows", "mist (volumetric fog)", "firefly lights"]
var hide_step := 0

# ---------- Catching freezes ----------
# A freeze is one long frame, which an average hides. Every frame longer than HITCH_MS is noted with what took the time:
# the biggest timed part of the frame before it (whose work the long wait followed), the physics steps run, and the
# drawing. The last few are listed on the F3 panel and printed to the Output panel, even with F3 closed.
const HITCH_MS := 80.0
var hitches: Array[String] = []
var hitch_count := 0           # this window
var prev_acc := {}             # the frame before's timed parts

func note_hitch(ms: float, steps: int) -> void:
	var big := ""
	var big_us := 0
	for k in prev_acc:
		if k != "main total" and int(prev_acc[k]) > big_us:
			big_us = int(prev_acc[k])
			big = str(k)
	var vp := m.get_viewport().get_viewport_rid()
	var step_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var t := "%.0f ms at %.0f s: biggest timed part %s %.0f ms, main total %.0f, physics %d steps of %.1f, draw cpu %.1f GPU %.1f" % [
		ms, Time.get_ticks_msec() / 1000.0, big if big != "" else "none", big_us / 1000.0,
		int(prev_acc.get("main total", 0)) / 1000.0, steps, step_ms,
		RenderingServer.viewport_get_measured_render_time_cpu(vp), RenderingServer.viewport_get_measured_render_time_gpu(vp)]
	hitches.append(t)
	if hitches.size() > 4:
		hitches.remove_at(0)
	hitch_count += 1
	print("[freeze] ", t)

func cycle_hide() -> void:
	set_hidden(HIDE[hide_step], false)
	hide_step = (hide_step + 1) % HIDE.size()
	set_hidden(HIDE[hide_step], true)
	m.show_message("F2 test: hiding %s. Read the GPU line on F3 after a moment." % HIDE[hide_step])

func set_hidden(what: String, hidden: bool) -> void:
	match what:
		"grass":
			if m.hill_grass.root != null:
				m.hill_grass.root.visible = not hidden
		"tree leaves":
			for n: Node in m.stream.region_nodes.values():
				show_leaves(n, not hidden)
		"all trees, plants and rocks":
			for n: Node in m.stream.region_nodes.values():
				if n is Node3D:
					(n as Node3D).visible = not hidden
		"ground (near)":
			for n: Node in m.stream.chunk_nodes.values():
				if n is Node3D:
					(n as Node3D).visible = not hidden
		"distant terrain":
			for ft in [m.far_terrain, m.mid_terrain]:
				if ft != null and ft is Node3D:
					(ft as Node3D).visible = not hidden
		"water":
			if m.water is Node3D:
				(m.water as Node3D).visible = not hidden
		"mist (volumetric fog)":
			m.atmos.volumetric_blocked = hidden
		"firefly lights":
			for f in Registry.of("creatures"):
				if is_instance_valid(f) and f is Firefly and (f as Firefly).light != null:
					(f as Firefly).light.visible = not hidden
		"shadows":
			m.atmos.sun.shadow_enabled = not hidden
			m.atmos.moon.shadow_enabled = not hidden and m.atmos.moon.light_energy > 0.0

func show_leaves(n: Node, on: bool) -> void:
	if n is GeometryInstance3D and n.has_meta("leafy"):
		(n as GeometryInstance3D).visible = on
	for ch in n.get_children():
		show_leaves(ch, on)

func toggle() -> void:
	shown = not shown
	label.visible = shown
	timing_physics = shown

func mark() -> int:
	return Time.get_ticks_usec()

func add(key: String, start_usec: int) -> void:
	var d := Time.get_ticks_usec() - start_usec
	window[key] = int(window.get(key, 0)) + d
	frame_acc[key] = int(frame_acc.get(key, 0)) + d

# Called once per frame, at the end.
func update(delta: float) -> void:
	frames += 1
	if HIDE[hide_step] == "shadows":   # (the sky turns them back on each frame)
		m.atmos.sun.shadow_enabled = false
		m.atmos.moon.shadow_enabled = false
	for k in frame_acc:
		worst[k] = maxi(int(worst.get(k, 0)), int(frame_acc[k]))
	frame_sum += delta * 1000.0
	# Physics runs a fixed 60 steps a second: a slow frame runs several of them to catch up, each costing the same.
	var pf := Engine.get_physics_frames()
	var steps := 1 if last_phys_frames < 0 else maxi(0, pf - last_phys_frames)
	last_phys_frames = pf
	if delta * 1000.0 > HITCH_MS and not m.loading:
		note_hitch(delta * 1000.0, steps)
	prev_acc = frame_acc.duplicate()
	frame_acc.clear()
	steps_sum += steps
	physics_sum += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0 * float(steps)
	track_loading()
	if shown:
		busy_timer -= delta
		if busy_timer <= 0.0:
			busy_timer = 5.0   # (walking every node takes a few tens of ms: not too often)
			busy_text = count_busy()
			drawn_text = count_drawn()
	timer += delta
	if timer < 1.0:
		return
	var s := "F3 timing (ms per frame, average / worst)\n"
	s += "fps %d   frame %.1f ms\n" % [Engine.get_frames_per_second(), 1000.0 / maxf(1.0, float(Engine.get_frames_per_second()))]
	var keys := window.keys()
	keys.sort()
	var region_items: Array = []
	for k in keys:
		if str(k).begins_with("r:"):
			region_items.append([float(window[k]) / 1000.0 / float(maxi(frames, 1)), float(worst.get(k, 0)) / 1000.0, str(k).substr(2)])
			continue
		s += "%-13s %5.2f / %5.1f\n" % [k, float(window[k]) / 1000.0 / float(maxi(frames, 1)), float(worst.get(k, 0)) / 1000.0]
	region_items.sort_custom(func(x, y): return x[1] > y[1])
	var top := "regions, worst steps: "
	for i in mini(4, region_items.size()):
		top += "%s %.0f  " % [region_items[i][2], region_items[i][1]]
	s += top + "\n"
	# Where the rest of the frame goes: scripts, physics, and drawing (on the processor and on the graphics card).
	var vp := m.get_viewport().get_viewport_rid()
	# The rest of the frame: physics (creatures, the ant), and what is left over (creatures' and other nodes' own code,
	# the engine, and waiting for the graphics card). (Godot's own "process time" figure is not used: it reads far
	# higher than the whole frame takes.)
	var fr := frame_sum / float(maxi(frames, 1))
	var ph := physics_sum / float(maxi(frames, 1))
	var timed := float(window.get("main total", 0)) / 1000.0 / float(maxi(frames, 1))
	var per_step := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	s += "\nframe %.1f ms = timed above %.1f + physics %.1f (%.1f steps of %.1f) + rest %.1f\n" % [fr, timed, ph,
		float(steps_sum) / float(maxi(frames, 1)), per_step, maxf(0.0, fr - timed - ph)]
	# Inside one physics step: the nodes' own code against the engine, the bodies it is moving, and the kinds of creature
	# that cost the most.
	var scripts := float(phys_scripts_usec) / 1000.0 / float(maxi(phys_steps, 1))
	s += "physics step %.1f = scripts %.1f + engine %.1f   moving bodies %d   contacts %d   islands %d\n" % [per_step, scripts,
		maxf(0.0, per_step - scripts), Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
		Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS), Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT)]
	var kinds := phys_by_kind.keys()
	kinds.sort_custom(func(x, y): return int(phys_by_kind[x]) > int(phys_by_kind[y]))
	var by := "physics by kind (ms per step): "
	for i in mini(6, kinds.size()):
		by += "%s %.2f  " % [kinds[i], float(phys_by_kind[kinds[i]]) / 1000.0 / float(maxi(phys_steps, 1))]
	s += by + "\n"
	s += "running every frame: " + busy_text + "\n"
	s += "drawn near you (objects/triangles):\n    " + drawn_text + "\n"
	s += "freezes (over %.0f ms) this second: %d\n" % [HITCH_MS, hitch_count]
	for h in hitches:
		s += "  " + h + "\n"
	s += "draw: cpu %.1f ms   GPU %.1f ms\n" % [RenderingServer.viewport_get_measured_render_time_cpu(vp), RenderingServer.viewport_get_measured_render_time_gpu(vp)]
	s += "draw calls %d   objects %d   triangles %dk\n" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000]
	s += "graphics: %s   dust: %s   F2 hiding: %s\n" % [Graphics.NAMES[m.gfx.quality], "ON" if m.gfx.motes != null else "not created", HIDE[hide_step]]
	var st := m.stream
	s += "movement: %s   fall recoveries %d\n" % [
		"ready" if st.movement_wait_reason.is_empty() else "waiting for " + st.movement_wait_reason, st.fall_recoveries]
	s += "\nwaiting: columns %d (+%d building) deep %d regions %d meshes %d (+%d)\n" % [
		st.data_wanted.size(), st.gen_inflight.size(), st.deep_wanted.size(), st.region_queue.size(), st.remesh_queue.size(), st.mesh_inflight.size()]
	s += "region job items left %d\n" % [int(m.content.region_job.get("items", []).size())]
	s += "drawn: chunks %d   grass tiles %d   grass to build %d   regions %d\n" % [
		st.chunk_nodes.size(), m.hill_grass.tiles.size(), m.hill_grass.wanted.size(), st.region_nodes.size()]
	if loading_since >= 0.0:
		s += "LOADING for %.0f s\n" % [(Time.get_ticks_msec() / 1000.0) - loading_since]
	elif last_load_secs > 0.0:
		s += "last load took %.0f s\n" % last_load_secs
	text_cache = s
	label.text = s
	print_timer += timer
	if shown and print_timer >= 5.0:
		print_timer = 0.0
		print("[perf] ", s.replace("\n", " | "))
	window.clear()
	worst.clear()
	frame_sum = 0.0
	physics_sum = 0.0
	steps_sum = 0
	frames = 0
	hitch_count = 0
	timer = 0.0
	phys_by_kind.clear()
	phys_scripts_usec = 0
	phys_steps = 0

# Counts how long the world is busy: from the first waiting item until every queue is empty.
func track_loading() -> void:
	var st := m.stream
	var busy: bool = (not st.data_wanted.is_empty() or not st.region_queue.is_empty() or not st.remesh_queue.is_empty()
		or not st.mesh_inflight.is_empty() or not st.gen_inflight.is_empty() or not m.hill_grass.wanted.is_empty() or not m.content.region_job.is_empty())
	var now := Time.get_ticks_msec() / 1000.0
	if busy and loading_since < 0.0:
		loading_since = now
	elif not busy and loading_since >= 0.0:
		last_load_secs = now - loading_since
		loading_since = -1.0
