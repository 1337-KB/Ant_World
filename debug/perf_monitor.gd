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
var physics_sum := 0.0
var busy_timer := 0.0
var busy_text := ""           # which kinds of nodes run code every frame, and how many of each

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

func toggle() -> void:
	shown = not shown
	label.visible = shown

func mark() -> int:
	return Time.get_ticks_usec()

func add(key: String, start_usec: int) -> void:
	var d := Time.get_ticks_usec() - start_usec
	window[key] = int(window.get(key, 0)) + d
	frame_acc[key] = int(frame_acc.get(key, 0)) + d

# Called once per frame, at the end.
func update(delta: float) -> void:
	frames += 1
	for k in frame_acc:
		worst[k] = maxi(int(worst.get(k, 0)), int(frame_acc[k]))
	frame_acc.clear()
	frame_sum += delta * 1000.0
	physics_sum += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	track_loading()
	if shown:
		busy_timer -= delta
		if busy_timer <= 0.0:
			busy_timer = 5.0   # (walking every node takes a few tens of ms: not too often)
			busy_text = count_busy()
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
	s += "\nframe %.1f ms = timed above %.1f + physics %.1f + rest %.1f\n" % [fr, timed, ph, maxf(0.0, fr - timed - ph)]
	s += "running every frame: " + busy_text + "\n"
	s += "draw: cpu %.1f ms   GPU %.1f ms\n" % [RenderingServer.viewport_get_measured_render_time_cpu(vp), RenderingServer.viewport_get_measured_render_time_gpu(vp)]
	s += "draw calls %d   objects %d   triangles %dk\n" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000]
	s += "graphics: %s   dust: %s\n" % [Graphics.NAMES[m.gfx.quality], "ON" if m.gfx.motes != null else "not created"]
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
	frames = 0
	timer = 0.0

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
