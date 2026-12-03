class_name Molding
extends Node

# Moulding with mud. Press Shift+B to take out a ball of wet mud (soil mixed with water, the way real ants wet
# soil pellets with saliva and press them into place) and shape whatever you have in mind:
#   [1] Add       press pellets of mud where you aim; hold and drag to lay a bead of mud along a line
#   [2] Carve     cut mud away, wet or dry (gives the soil back)
#   [3] Smooth    round off lumps and blend pellets together (right click does this with any tool)
#   [4] Pull      draw wet mud out toward you, for horns, spikes, noses and handles
#   [5] Flatten   shave the mud down to a flat face, like a palette knife
#   [6] Wet       soak dried mud with water so it softens and can be reshaped (uses a little water)
#   [7] Dry       bake mud hard where you touch it. [Enter] dries everything you have moulded near you.
# Mud stays wet until you dry it, so you can take as long as you like. Wet mud is dark and glossy and can be
# smoothed, pulled and flattened; dried mud is pale and hard, and can only be carved until you wet it again.
#
# Mud is held up by whatever it touches: the ground, a building piece or another sculpture. Dig away everything
# under a sculpture and it drops until it lands.
#
# Sculptures live in their own grid, STEP units between samples (four times finer than the ground), so they can
# hold real detail. The grid is cut into chunks of N samples a side (N * STEP = 4 units). Each chunk is meshed by
# SculptMesher on a worker thread and is solid, so you can climb and stand on what you make.

const STEP := 0.25
const N := 16
const CHUNK := N * STEP
const AIR := -0.5            # density of empty space (densities are distances in units, kept within half a unit)
const DRY_FADE := 1.5         # seconds mud takes to pale as it dries
const WET := 1.0             # a sample's "w": WET while soft; -(clock + 1) from the moment it was dried; 0 never wet
const DRY_ALL_RANGE := 24.0  # [Enter] dries mud within this distance of you
const REACH := 14.0          # how far away you can work
const BRUSH_MIN := 0.3
const BRUSH_MAX := 2.0
const BRUSH_STEP := 0.1
const MAX_JOBS := 4

enum { ADD, CARVE, SMOOTH, PULL, FLATTEN, WETTEN, DRY }
const TOOL_NAMES := ["Add mud", "Carve", "Smooth", "Pull", "Flatten", "Wet", "Dry"]
const TOOL_COLORS := [Color(0.55, 0.36, 0.2, 0.25), Color(1.0, 0.55, 0.45, 0.22), Color(0.6, 0.8, 1.0, 0.2), Color(0.95, 0.85, 0.45, 0.22),
		Color(0.75, 0.95, 0.7, 0.22), Color(0.35, 0.6, 1.0, 0.25), Color(1.0, 0.9, 0.6, 0.22)]

var m: Main
var on := false
var tool := ADD
var brush := 0.6
var clock := 0.0                 # seconds since the game started (for the drying fade)
var chunks := {}                 # Vector3i -> {"d": densities, "w": wetness (see WET), "c": dye colour numbers (pigments.gd)}
var meshes := {}                 # Vector3i -> MeshInstance3D. A chunk with no mud of its own can still draw the surface
                                 # where mud starts right at its far edge (it owns the edges that start on its samples).
var versions := {}               # Vector3i -> how many times the mesh was asked for, so an outdated mesh is dropped
var dirty := {}                  # chunks that need a new mesh
var inflight := {}               # chunk -> worker task id
var done: Array = []             # finished meshes from the workers, as [chunk, version, result]
var mutex := Mutex.new()
var root: Node3D
var mat: ShaderMaterial
var preview: MeshInstance3D
var lock := false                # after switching modes, ignore held buttons until they are let go
var cool := 0.0
var last_point := Vector3.INF    # the last point of the stroke, so a drag lays a continuous bead
var last_add_time := -10.0
var hint := ""
var air_chunk := PackedFloat32Array()   # stand-ins for a chunk that does not exist yet
var dry_chunk := PackedFloat32Array()
var hint_t := 0.0
var settle_t := -1.0             # counts down after ground near a sculpture is dug away, then checks it is still held up
var settle_box := AABB()

func setup(main: Main) -> void:
	m = main
	air_chunk.resize(N * N * N)
	air_chunk.fill(AIR)
	dry_chunk.resize(N * N * N)
	root = Node3D.new()
	root.name = "Sculptures"
	m.add_child(root)
	var sh := Shader.new()
	sh.code = SHADER
	mat = ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("fade", DRY_FADE)
	m.world.carved.connect(on_carved)
	preview = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 24
	sm.rings = 12
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.material = pm
	preview.mesh = sm
	preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	preview.visible = false
	m.add_child(preview)

func _exit_tree() -> void:
	for k in inflight:
		WorkerThreadPool.wait_for_task_completion(inflight[k])
	inflight.clear()

# ---------- Mode and controls ----------

func toggle() -> void:
	on = not on
	lock = true
	last_point = Vector3.INF
	if on:
		m.building.build_mode = false
		m.crafting.deselect()
		m.show_message("Moulding. Mud is soil mixed with water, and stays wet until you dry it. [1-7] tools, [Shift+B] put it away.")

func select_tool(i: int) -> void:
	if i >= 0 and i < TOOL_NAMES.size():
		tool = i

func change_brush(amount: float) -> void:
	brush = clampf(snappedf(brush + amount, 0.05), BRUSH_MIN, BRUSH_MAX)

func hud_text() -> String:
	var t := "\nMOULDING   soil %d   water %d\n" % [floori(m.ant.soil), floori(m.ant.water)]
	for i in TOOL_NAMES.size():
		t += "%s [%d] %s   " % [">" if i == tool else " ", i + 1, TOOL_NAMES[i]]
	t += "\n[Hold left click] use tool   [Hold right click] smooth   [Mouse wheel or [ ]] brush size   [Shift+B] put away"
	t += "\nMud stays wet until you dry it: [7] dries where you touch, [Enter] dries everything near you. [6] softens dried mud again."
	if hint != "":
		t += "\n" + hint
	return t

func _process(delta: float) -> void:
	if m == null or m.ant == null:
		return
	clock += delta
	mat.set_shader_parameter("now", clock)
	if on and (m.building.build_mode or m.crafting == null or m.crafting.held_type() != ""):
		on = false   # picked up an item or went into build mode
	if on:
		handle_tools(delta)
	update_preview()
	if settle_t > 0.0:
		settle_t -= delta
		if settle_t <= 0.0:
			settle(settle_box)
	collect_meshes()
	start_meshes()

func say(text: String) -> void:
	hint = text
	hint_t = 2.5

func handle_tools(delta: float) -> void:
	hint_t -= delta
	if hint_t <= 0.0:
		hint = ""
	cool -= delta
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not m.ant.controls_locked
	var lmb := captured and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var rmb := captured and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if lock:
		if lmb or rmb:
			return
		lock = false
	var op := tool if lmb else (SMOOTH if rmb else -1)
	if op < 0:
		last_point = Vector3.INF
		return
	if cool > 0.0:
		return
	var hit := aim_hit()
	if hit.is_empty():
		return
	var point: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	var aim := -m.ant.camera.global_transform.basis.z
	cool = 0.06
	if op == ADD:
		if last_point != Vector3.INF and last_point.distance_to(point) < brush * 0.3 and clock - last_add_time < 0.3:
			return   # holding still: build up slowly instead of piling up a ball every frame
		if not mud_ready():
			return
		var pts: Array[Vector3] = [point]
		if last_point != Vector3.INF and last_point.distance_to(point) < 3.0:
			# Fill in the gap since the last pellet, so a drag lays one continuous bead.
			pts.clear()
			var gap := last_point.distance_to(point)
			var steps := maxi(1, ceili(gap / (brush * 0.45)))
			for i in range(1, steps + 1):
				pts.append(last_point.lerp(point, float(i) / steps))
		var reached := point
		if pts.size() > 6:
			pts.resize(6)   # a fast drag is laid over a few frames, so it never hitches
			reached = pts[5]
		for p in pts:
			if not apply(ADD, p, aim, normal):
				break
		last_add_time = clock
		last_point = reached
		return
	if op == CARVE and last_point != Vector3.INF and last_point.distance_to(point) < 3.0:
		var gap2 := last_point.distance_to(point)
		var steps2 := maxi(1, ceili(gap2 / (brush * 0.45)))
		var upto := mini(steps2, 4)   # a fast sweep is cut over a few frames
		for i in range(1, upto + 1):
			apply(CARVE, last_point.lerp(point, float(i) / steps2), aim, normal)
		last_point = last_point.lerp(point, float(upto) / steps2)
		cool = 0.05
		return
	else:
		apply(op, point, aim, normal)
	last_point = point
	if op != CARVE:
		cool = 0.05

func mud_ready() -> bool:
	if m.ant.soil < 0.05:
		say("No soil. Dig some first: mud is soil mixed with water.")
		return false
	if m.ant.water < 0.05:
		say("No water. Drink at a pool (hold F) to mix your soil into mud.")
		return false
	return true

# Ray from the camera through the crosshair against anything solid (ground, pieces and sculptures).
func aim_hit() -> Dictionary:
	var cam := m.ant.camera
	var from := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_transform.basis.z * REACH)
	q.exclude = [m.ant.get_rid()]
	q.collision_mask = 1
	return m.get_world_3d().direct_space_state.intersect_ray(q)

func update_preview() -> void:
	if not on or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or m.ant.controls_locked:
		preview.visible = false
		return
	var hit := aim_hit()
	if hit.is_empty():
		preview.visible = false
		return
	var op := SMOOTH if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) else tool
	var pm := (preview.mesh as SphereMesh).material as StandardMaterial3D
	pm.albedo_color = TOOL_COLORS[op]
	preview.global_position = hit["position"]
	preview.scale = Vector3.ONE * brush
	preview.visible = true

# ---------- The grid ----------

static func key_of(g: Vector3i) -> Vector3i:
	return Vector3i(floori(float(g.x) / N), floori(float(g.y) / N), floori(float(g.z) / N))

static func local_index(g: Vector3i, k: Vector3i) -> int:
	return (g.x - k.x * N) + (g.y - k.y * N) * N + (g.z - k.z * N) * N * N

func get_d(g: Vector3i) -> float:
	var k := key_of(g)
	var c = chunks.get(k)
	if c == null:
		return AIR
	return (c["d"] as PackedFloat32Array)[local_index(g, k)]

func get_wet(g: Vector3i) -> float:
	var k := key_of(g)
	var c = chunks.get(k)
	if c == null:
		return 0.0
	return (c["w"] as PackedFloat32Array)[local_index(g, k)]

func new_chunk(k: Vector3i) -> Dictionary:
	var d := PackedFloat32Array()
	d.resize(N * N * N)
	d.fill(AIR)
	var w := PackedFloat32Array()
	w.resize(N * N * N)
	var col := PackedByteArray()
	col.resize(N * N * N)
	var c := {"d": d, "w": w, "c": col}
	chunks[k] = c
	return c

# Density at any point, blended from the eight samples around it.
func sample_at(p: Vector3) -> float:
	var q := p / STEP
	var g := Vector3i(floori(q.x), floori(q.y), floori(q.z))
	var f := q - Vector3(g)
	var c00 := lerpf(get_d(g), get_d(g + Vector3i(1, 0, 0)), f.x)
	var c10 := lerpf(get_d(g + Vector3i(0, 1, 0)), get_d(g + Vector3i(1, 1, 0)), f.x)
	var c01 := lerpf(get_d(g + Vector3i(0, 0, 1)), get_d(g + Vector3i(1, 0, 1)), f.x)
	var c11 := lerpf(get_d(g + Vector3i(0, 1, 1)), get_d(g + Vector3i(1, 1, 1)), f.x)
	return lerpf(lerpf(c00, c10, f.y), lerpf(c01, c11, f.y), f.z)

static func is_wet(w: float) -> bool:
	return w > 0.5

# [Enter]: dries all the wet mud within DRY_ALL_RANGE of you.
func dry_all() -> void:
	var here := m.ant.global_position
	var dried := -(clock + 1.0)
	var n := 0
	for k: Vector3i in chunks:
		var mid := (Vector3(k) + Vector3(0.5, 0.5, 0.5)) * CHUNK
		if mid.distance_to(here) > DRY_ALL_RANGE + CHUNK:
			continue
		var c: Dictionary = chunks[k]
		var w: PackedFloat32Array = c["w"]
		var changed := false
		for i in w.size():
			if w[i] > 0.5:
				w[i] = dried
				changed = true
				n += 1
		if changed:
			c["w"] = w
			for dz in range(-1, 1):
				for dy in range(-1, 1):
					for dx in range(-1, 1):
						dirty[k + Vector3i(dx, dy, dz)] = true
	say("Your mud is drying hard." if n > 0 else "There is no wet mud near you.")

static func occupancy(d: float) -> float:
	return clampf(d / STEP + 0.5, 0.0, 1.0)

# Applies one touch of a tool. Returns false if it could not (no mud, or you are in the way).
func apply(op: int, center: Vector3, aim: Vector3, normal: Vector3) -> bool:
	var r := brush
	if op == ADD and (m.ant.global_position.distance_to(center) < r + 0.5 or (m.ant.global_position + m.ant.basis.y * 0.4).distance_to(center) < r + 0.5):
		say("You are in the way. Step back to add mud here.")
		return false
	# Mud is soft near where you touch it if anything there is still wet.
	var here := Vector3i(roundi(center.x / STEP), roundi(center.y / STEP), roundi(center.z / STEP))
	var soft := false
	for dz in range(-2, 3):
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				if is_wet(get_wet(here + Vector3i(dx, dy, dz))):
					soft = true
	if (op == SMOOTH or op == PULL or op == FLATTEN) and not soft:
		say("This mud has dried hard. Wet it first ([6]), or carve it.")
		return false
	if op == WETTEN and m.ant.water < 0.05:
		say("No water to soak the mud with. Drink at a pool (hold F) first.")
		return false
	var dried := -(clock + 1.0)
	var soaked := 0   # samples the Wet tool softened, to charge water for
	var reach := r + STEP * 2.0
	var lo := Vector3i(floori((center.x - reach) / STEP), floori((center.y - reach) / STEP), floori((center.z - reach) / STEP))
	var hi := Vector3i(ceili((center.x + reach) / STEP), ceili((center.y + reach) / STEP), ceili((center.z + reach) / STEP))
	var gs: Array[Vector3i] = []
	var nds := PackedFloat32Array()
	var nws := PackedFloat32Array()
	var vol := 0.0
	# Chunk by chunk, so each chunk's arrays are looked up once rather than for every sample.
	var klo := key_of(lo)
	var khi := key_of(hi)
	var reach2 := reach * reach
	var nn := N * N
	for kz in range(klo.z, khi.z + 1):
		for ky in range(klo.y, khi.y + 1):
			for kx in range(klo.x, khi.x + 1):
				var k := Vector3i(kx, ky, kz)
				var c = chunks.get(k)
				var da: PackedFloat32Array = c["d"] if c != null else air_chunk
				var wa: PackedFloat32Array = c["w"] if c != null else dry_chunk
				var b := k * N
				for z in range(maxi(lo.z, b.z), mini(hi.z, b.z + N - 1) + 1):
					var pz := z * STEP - center.z
					for y in range(maxi(lo.y, b.y), mini(hi.y, b.y + N - 1) + 1):
						var py := y * STEP - center.y
						var row := (y - b.y) * N + (z - b.z) * nn - b.x
						for x in range(maxi(lo.x, b.x), mini(hi.x, b.x + N - 1) + 1):
							var px := x * STEP - center.x
							var dd := px * px + py * py + pz * pz
							if dd > reach2:
								continue
							var dist := sqrt(dd)
							var li := row + x
							var d := da[li]
							var wu := wa[li]
							var f := clampf(1.0 - dist / r, 0.0, 1.0)
							var nd := d
							var nw := wu
							var g := Vector3i(x, y, z)
							match op:
								ADD:
									nd = maxf(d, minf(0.5, r - dist))
									if d <= 0.0 and nd > AIR + 0.001:
										nw = WET   # the new mud is wet; dried mud it is pressed onto stays dry
								CARVE:
									nd = minf(d, maxf(AIR, dist - r))
								SMOOTH:
									if f <= 0.0:
										continue
									var lx := x - b.x
									var ly := y - b.y
									var lz := z - b.z
									var avg := 0.0
									if lx > 0 and lx < N - 1 and ly > 0 and ly < N - 1 and lz > 0 and lz < N - 1:
										avg = (da[li + 1] + da[li - 1] + da[li + N] + da[li - N] + da[li + nn] + da[li - nn]) / 6.0
									else:
										avg = (get_d(g + Vector3i(1, 0, 0)) + get_d(g - Vector3i(1, 0, 0)) + get_d(g + Vector3i(0, 1, 0)) \
												+ get_d(g - Vector3i(0, 1, 0)) + get_d(g + Vector3i(0, 0, 1)) + get_d(g - Vector3i(0, 0, 1))) / 6.0
									if d > 0.0 and not is_wet(wu):
										continue   # dried mud does not move
									nd = lerpf(d, avg, 0.6 * f)
									if nd > AIR + 0.001:
										nw = WET
								PULL:
									if f <= 0.0:
										continue
									if d > 0.0 and not is_wet(wu):
										continue
									nd = lerpf(d, sample_at(Vector3(g) * STEP + aim * STEP * 1.6), 0.75 * f)
									if nd > AIR + 0.001:
										nw = WET
								FLATTEN:
									if f <= 0.0:
										continue
									if d > 0.0 and not is_wet(wu):
										continue
									var sd := clampf(-Vector3(px, py, pz).dot(normal), AIR, 0.5)
									nd = lerpf(d, minf(d, sd), 0.6 * f)
								WETTEN:
									if dist > r or d <= AIR + 0.001 or is_wet(wu):
										continue
									nw = WET
									if d > 0.0:
										soaked += 1
								DRY:
									if dist > r or not is_wet(wu):
										continue
									nw = dried
							if absf(nd - d) < 0.0005 and nw == wu:
								continue
							if nd <= AIR + 0.0005 and d <= AIR + 0.0005:
								continue
							gs.append(g)
							nds.append(nd)
							nws.append(nw)
							vol += (occupancy(nd) - occupancy(d)) * STEP * STEP * STEP
	if gs.is_empty():
		return true
	if soaked > 0:
		m.ant.water = maxf(0.0, m.ant.water - soaked * STEP * STEP * STEP * Digging.WATER_PER_FILL)
	# Pay for mud added (soil and water, as for filling ground); mud taken away gives its soil back.
	if vol > 0.0:
		m.ant.soil = maxf(0.0, m.ant.soil - vol * Main.SOIL_PER_VOLUME)
		m.ant.water = maxf(0.0, m.ant.water - vol * Digging.WATER_PER_FILL)
	elif vol < 0.0:
		m.ant.soil = minf(m.ant.soil_cap(), m.ant.soil - vol * Main.SOIL_PER_VOLUME)
	var touched := {}
	for i in gs.size():
		var g := gs[i]
		var k := key_of(g)
		var c = chunks.get(k)
		if c == null:
			if nds[i] <= AIR + 0.0005:
				continue
			c = new_chunk(k)
		var li := local_index(g, k)
		c["d"][li] = nds[i]   # written through the dictionary, so the chunk's own array changes (a typed copy would not)
		c["w"][li] = nws[i]
		if nds[i] <= AIR + 0.001:
			c["c"][li] = 0   # mud carved away takes its dye with it
		touched[k] = true
	# A change near a chunk's edge also changes its neighbours' meshes (they read past their own edge).
	for k in touched:
		for dz in range(-1, 2):
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var kk: Vector3i = k + Vector3i(dx, dy, dz)
					if kk == k or near_face(lo, hi, kk):
						dirty[kk] = true
		if op == CARVE:
			drop_if_empty(k)
	return true

# True if the edit box reaches within two samples of chunk kk.
func near_face(lo: Vector3i, hi: Vector3i, kk: Vector3i) -> bool:
	var a := kk * N - Vector3i(2, 2, 2)
	var b := kk * N + Vector3i(N + 1, N + 1, N + 1)
	return hi.x >= a.x and lo.x <= b.x and hi.y >= a.y and lo.y <= b.y and hi.z >= a.z and lo.z <= b.z

func drop_if_empty(k: Vector3i) -> void:
	var c = chunks.get(k)
	if c == null:
		return
	for v in (c["d"] as PackedFloat32Array):
		if v > AIR + 0.0005:
			return
	chunks.erase(k)
	dirty[k] = true   # its mesh is rebuilt from the neighbours, or goes

# ---------- Falling ----------

const SETTLE_DELAY := 0.35       # wait this long after the last dig before checking (digging is a stream of small cuts)
const MAX_FALL := 240            # samples (60 units): it never falls further than this in one go
const MAX_PIECE := 200000        # samples: a sculpture bigger than this is left where it is

# Ground was dug away in the box lo..hi (world units). If mud is near, check it once the digging pauses.
func on_carved(lo: Vector3, hi: Vector3) -> void:
	if chunks.is_empty():
		return
	var box := AABB(lo, hi - lo).grow(2.0)
	var klo := Vector3i((box.position / CHUNK).floor())
	var khi := Vector3i((box.end / CHUNK).floor())
	var near := false
	for kz in range(klo.z, khi.z + 1):
		for ky in range(klo.y, khi.y + 1):
			for kx in range(klo.x, khi.x + 1):
				if chunks.has(Vector3i(kx, ky, kz)):
					near = true
	if not near:
		return
	settle_box = box if settle_t <= 0.0 else settle_box.merge(box)
	settle_t = SETTLE_DELAY

# Finds each separate piece of mud near the box, and drops any piece that nothing holds up any more.
func settle(box: AABB) -> void:
	var klo := Vector3i((box.position / CHUNK).floor())
	var khi := Vector3i((box.end / CHUNK).floor())
	var seen := {}
	for kz in range(klo.z, khi.z + 1):
		for ky in range(klo.y, khi.y + 1):
			for kx in range(klo.x, khi.x + 1):
				var k := Vector3i(kx, ky, kz)
				if not chunks.has(k):
					continue
				var d: PackedFloat32Array = chunks[k]["d"]
				for i in d.size():
					if d[i] <= 0.0:
						continue
					var g := k * N + Vector3i(i % N, (i / N) % N, i / (N * N))
					if seen.has(g):
						continue
					var piece := flood(g, seen)
					if piece.size() > 0 and piece.size() < MAX_PIECE and not held_up(piece):
						drop(piece)

# Every mud sample joined to g (face to face), marking them in seen.
func flood(g0: Vector3i, seen: Dictionary) -> Array[Vector3i]:
	var out: Array[Vector3i] = [g0]
	seen[g0] = true
	var i := 0
	var dirs: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]
	while i < out.size():
		var g := out[i]
		i += 1
		for dv in dirs:
			var nb := g + dv
			if not seen.has(nb) and get_d(nb) > 0.0:
				seen[nb] = true
				out.append(nb)
				if out.size() >= MAX_PIECE:
					return out
	return out

# Held up if any of its mud is pressed into the ground, rests on something solid that is not mud (a building
# piece, a placed item, a log), or sits where the ground is not loaded (then we cannot tell, so leave it).
func held_up(piece: Array[Vector3i]) -> bool:
	var w := m.world
	for g in piece:
		var p := Vector3(g) * STEP
		if w.sample_density(p) > 0.0 or w.sample_density(p - Vector3(0, STEP, 0)) > 0.0:
			return true
		if w.get_chunk(World.world_to_chunk(floori(p.x), floori(p.y - 1.0), floori(p.z))) == null:
			return true
	var set := {}
	for g in piece:
		set[g] = true
	var space := m.get_world_3d().direct_space_state
	var q := PhysicsPointQueryParameters3D.new()
	q.collision_mask = 1
	var asked := 0
	for g in piece:
		if set.has(g - Vector3i(0, 1, 0)):
			continue   # not on the underside
		asked += 1
		if asked > 400:
			break
		q.position = Vector3(g) * STEP - Vector3(0, STEP * 0.6, 0)
		for hit in space.intersect_point(q, 4):
			if not is_mud_or_ground(hit["collider"]):
				return true
	return false

func is_mud_or_ground(o: Object) -> bool:
	var n := o as Node
	if n == null:
		return true
	var parent := n.get_parent()
	if parent == null:
		return false
	if parent.get_parent() == root:
		return true   # one of our own sculpture bodies
	return parent.has_meta("solid")   # a ground chunk's collision (already counted through the density field)

# Drops a piece of mud straight down until it lands on the ground, other mud, or something solid.
func drop(piece: Array[Vector3i]) -> void:
	var set := {}
	for g in piece:
		set[g] = true
	var w := m.world
	var space := m.get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	for k in meshes:
		var b := (meshes[k] as Node).get_node_or_null("Body") as CollisionObject3D
		if b != null:
			exclude.append(b.get_rid())
	if m.ant != null:
		exclude.append(m.ant.get_rid())
	var fall := MAX_FALL
	var low := Vector3(0, INF, 0)
	var asked := 0
	for g in piece:
		if set.has(g - Vector3i(0, 1, 0)):
			continue
		var p := Vector3(g) * STEP
		if p.y < low.y:
			low = p
		var j := 1
		while j < fall:
			var q := g - Vector3i(0, j, 0)
			var pq := Vector3(q) * STEP
			if w.sample_density(pq) > 0.0 or w.get_chunk(World.world_to_chunk(floori(pq.x), floori(pq.y), floori(pq.z))) == null:
				break
			if get_d(q) > 0.0 and not set.has(q):
				break
			j += 1
		fall = mini(fall, j)
		# Building pieces and placed items in the way (ask the physics engine for some of the underside).
		asked += 1
		if asked % 3 == 0 or asked < 60:
			var rq := PhysicsRayQueryParameters3D.create(p, p - Vector3(0, fall * STEP, 0))
			rq.collision_mask = 1
			rq.exclude = exclude
			var hit := space.intersect_ray(rq)
			if not hit.is_empty() and not is_mud_or_ground(hit["collider"]):
				fall = mini(fall, maxi(1, floori((p.y - (hit["position"] as Vector3).y) / STEP)))
	if fall <= 0 or fall >= MAX_FALL:
		return
	# Lift the piece out (with the thin layer of air values that shapes its surface), then set it down lower.
	var dirs: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]
	var moving := {}
	for g in piece:
		moving[g] = true
		for dv in dirs:
			var nb := g + dv
			if not moving.has(nb) and get_d(nb) > AIR + 0.001 and get_d(nb) <= 0.0:
				moving[nb] = true
	var vals := []
	for g: Vector3i in moving:
		vals.append([g, get_d(g), get_wet(g), get_dye(g)])
		set_sample(g, AIR, 0.0, 0)
	for v in vals:
		var g2: Vector3i = v[0] - Vector3i(0, fall, 0)
		var d2: float = v[1]
		if d2 > get_d(g2):
			set_sample(g2, d2, v[2], v[3])
	var touched := {}
	for g: Vector3i in moving:
		touched[key_of(g)] = true
		touched[key_of(g - Vector3i(0, fall, 0))] = true
	for k: Vector3i in touched:
		for dz in range(-1, 2):
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					dirty[k + Vector3i(dx, dy, dz)] = true
	for k: Vector3i in touched:
		drop_if_empty(k)
	var landed := low - Vector3(0, fall * STEP, 0)
	Effects.dust(m, landed, clampf(float(piece.size()) / 3000.0, 0.6, 2.0))
	if m.ant.global_position.distance_to(landed) < 40.0:
		say("Your sculpture fell: nothing was holding it up.")

func set_sample(g: Vector3i, d: float, w: float, dye: int = -1) -> void:
	var k := key_of(g)
	var c = chunks.get(k)
	if c == null:
		if d <= AIR + 0.0005:
			return
		c = new_chunk(k)
	var li := local_index(g, k)
	c["d"][li] = d
	c["w"][li] = w
	if dye >= 0:
		c["c"][li] = dye

func get_dye(g: Vector3i) -> int:
	var k := key_of(g)
	var c = chunks.get(k)
	if c == null:
		return 0
	return (c["c"] as PackedByteArray)[local_index(g, k)]

# Sprays dye (colour number id, or 0 to wash it off) on the mud within r of center. True if any changed.
func paint(center: Vector3, r: float, id: int) -> bool:
	var reach := r + STEP
	var lo := Vector3i(floori((center.x - reach) / STEP), floori((center.y - reach) / STEP), floori((center.z - reach) / STEP))
	var hi := Vector3i(ceili((center.x + reach) / STEP), ceili((center.y + reach) / STEP), ceili((center.z + reach) / STEP))
	var touched := {}
	var r2 := reach * reach
	for k: Vector3i in chunks:
		var b := k * N
		if b.x > hi.x or b.x + N - 1 < lo.x or b.y > hi.y or b.y + N - 1 < lo.y or b.z > hi.z or b.z + N - 1 < lo.z:
			continue
		var c: Dictionary = chunks[k]
		var d: PackedFloat32Array = c["d"]
		var col: PackedByteArray = c["c"]
		var changed := false
		for z in range(maxi(lo.z, b.z), mini(hi.z, b.z + N - 1) + 1):
			for y in range(maxi(lo.y, b.y), mini(hi.y, b.y + N - 1) + 1):
				for x in range(maxi(lo.x, b.x), mini(hi.x, b.x + N - 1) + 1):
					if (Vector3(x, y, z) * STEP).distance_squared_to(center) > r2:
						continue
					var li := (x - b.x) + (y - b.y) * N + (z - b.z) * N * N
					if d[li] > AIR + 0.001 and col[li] != id:
						col[li] = id
						changed = true
		if changed:
			c["c"] = col
			touched[k] = true
	for k: Vector3i in touched:
		for dz in range(-1, 1):
			for dy in range(-1, 1):
				for dx in range(-1, 1):
					dirty[k + Vector3i(dx, dy, dz)] = true
	return not touched.is_empty()

# ---------- Meshing ----------

# The chunk's samples plus one sample before and two after on each side, from its neighbours.
func gather(k: Vector3i) -> Array:
	var w := N + 3
	var dens := PackedFloat32Array()
	var wets := PackedFloat32Array()
	var air_row := PackedFloat32Array()
	air_row.resize(N)
	air_row.fill(AIR)
	var dry_row := PackedFloat32Array()
	dry_row.resize(N)
	var cols := PackedByteArray()
	var zero_row := PackedByteArray()
	zero_row.resize(N)
	var src := {}
	for dz in range(-1, 2):
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				src[Vector3i(dx, dy, dz)] = chunks.get(k + Vector3i(dx, dy, dz))
	var xs := [[-1, N - 1, 1], [0, 0, N], [1, 0, 2]]   # which neighbour, first local sample, how many
	for wz in w:
		var cz := -1 if wz == 0 else (0 if wz <= N else 1)
		var lz := N - 1 if wz == 0 else (wz - 1 if wz <= N else wz - N - 1)
		for wy in w:
			var cy := -1 if wy == 0 else (0 if wy <= N else 1)
			var ly := N - 1 if wy == 0 else (wy - 1 if wy <= N else wy - N - 1)
			for seg in xs:
				var c = src[Vector3i(seg[0], cy, cz)]
				var cnt: int = seg[2]
				if c == null:
					dens.append_array(air_row.slice(0, cnt))
					wets.append_array(dry_row.slice(0, cnt))
					cols.append_array(zero_row.slice(0, cnt))
				else:
					var s: int = seg[1] + ly * N + lz * N * N
					dens.append_array((c["d"] as PackedFloat32Array).slice(s, s + cnt))
					wets.append_array((c["w"] as PackedFloat32Array).slice(s, s + cnt))
					cols.append_array((c["c"] as PackedByteArray).slice(s, s + cnt))
	return [dens, wets, cols]

func start_meshes() -> void:
	if dirty.is_empty():
		return
	var keys := dirty.keys()
	# Nearest first, so what you are working on updates first.
	var here := m.ant.global_position / CHUNK
	keys.sort_custom(func(a, b): return Vector3(a).distance_squared_to(here) < Vector3(b).distance_squared_to(here))
	for k in keys:
		if inflight.size() >= MAX_JOBS:
			break
		if inflight.has(k):
			continue
		dirty.erase(k)
		if not has_mud_near(k):
			drop_mesh(k)
			continue
		versions[k] = int(versions.get(k, 0)) + 1
		var gw := gather(k)
		inflight[k] = WorkerThreadPool.add_task(_mesh_job.bind(k, int(versions[k]), gw[0], gw[1], gw[2]))

func _mesh_job(k: Vector3i, v: int, dens: PackedFloat32Array, wets: PackedFloat32Array, cols: PackedByteArray) -> void:
	var r := SculptMesher.build(dens, wets, N, STEP, cols)
	var faces: PackedVector3Array = r["faces"]
	if not faces.is_empty():
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		r["shape"] = shape
	mutex.lock()
	done.append([k, v, r])
	mutex.unlock()

func collect_meshes() -> void:
	mutex.lock()
	var got := done
	done = []
	mutex.unlock()
	for e in got:
		var k: Vector3i = e[0]
		if inflight.has(k):
			WorkerThreadPool.wait_for_task_completion(inflight[k])
			inflight.erase(k)
		if int(versions.get(k, 0)) != int(e[1]):
			continue   # changed again since: a newer mesh is on its way
		apply_mesh(k, e[2])

# The chunk or one of the chunks just after it holds mud (a chunk's mesh reaches two samples into those).
func has_mud_near(k: Vector3i) -> bool:
	for dz in 2:
		for dy in 2:
			for dx in 2:
				if chunks.has(k + Vector3i(dx, dy, dz)):
					return true
	return false

func drop_mesh(k: Vector3i) -> void:
	var mi = meshes.get(k)
	if mi != null and is_instance_valid(mi):
		(mi as Node).queue_free()
	meshes.erase(k)

func apply_mesh(k: Vector3i, r: Dictionary) -> void:
	var verts: PackedVector3Array = r["verts"]
	if verts.is_empty() or (r["idx"] as PackedInt32Array).is_empty():
		drop_mesh(k)
		return
	var mi = meshes.get(k)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = r["norms"]
	arrays[Mesh.ARRAY_TEX_UV2] = r["uv2"]
	arrays[Mesh.ARRAY_COLOR] = r["cols"]
	arrays[Mesh.ARRAY_INDEX] = r["idx"]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if mi == null or not is_instance_valid(mi):
		mi = MeshInstance3D.new()
		(mi as MeshInstance3D).material_override = mat
		(mi as MeshInstance3D).position = Vector3(k) * CHUNK
		(mi as GeometryInstance3D).visibility_range_end = 300.0
		root.add_child(mi)
		meshes[k] = mi
	(mi as MeshInstance3D).mesh = mesh
	var body := (mi as Node).get_node_or_null("Body") as StaticBody3D
	if r.has("shape"):
		if body == null:
			body = StaticBody3D.new()
			body.name = "Body"
			var col := CollisionShape3D.new()
			body.add_child(col)
			(mi as Node).add_child(body)
		(body.get_child(0) as CollisionShape3D).shape = r["shape"]

# ---------- Saving ----------

# Each chunk's densities, one byte a sample, and which samples are still wet (one byte each; they pack small).
func save_state() -> Dictionary:
	var out := {}
	var wet := {}
	var dyes := {}
	for k in chunks:
		var d: PackedFloat32Array = chunks[k]["d"]
		var w: PackedFloat32Array = chunks[k]["w"]
		var b := PackedByteArray()
		b.resize(d.size())
		var wb := PackedByteArray()
		wb.resize(d.size())
		var any_wet := false
		for i in d.size():
			b[i] = clampi(roundi((d[i] - AIR) * 255.0), 0, 255)
			if w[i] > 0.5:
				wb[i] = 1
				any_wet = true
		out[k] = b
		if any_wet:
			wet[k] = wb
		var col: PackedByteArray = chunks[k]["c"]
		if col.count(0) != col.size():
			dyes[k] = col
	return {"chunks": out, "wet": wet, "dye": dyes}

func restore_state(s: Dictionary) -> void:
	var saved: Dictionary = s.get("chunks", {})
	var wet: Dictionary = s.get("wet", {})
	var dyes: Dictionary = s.get("dye", {})
	for k in saved:
		var b: PackedByteArray = saved[k]
		if b.size() != N * N * N:
			continue
		var c := new_chunk(k)
		var d := PackedFloat32Array()
		d.resize(b.size())
		for i in b.size():
			d[i] = float(b[i]) / 255.0 + AIR
		c["d"] = d
		if wet.has(k):
			var wb: PackedByteArray = wet[k]
			var w := PackedFloat32Array()
			w.resize(b.size())
			for i in mini(wb.size(), b.size()):
				w[i] = WET if wb[i] == 1 else 0.0
			c["w"] = w
		if dyes.has(k) and (dyes[k] as PackedByteArray).size() == b.size():
			c["c"] = dyes[k]
		for dz in range(-1, 1):
			for dy in range(-1, 1):
				for dx in range(-1, 1):
					dirty[k + Vector3i(dx, dy, dz)] = true

const SHADER := """
shader_type spatial;

// Moulded mud. UV2.x is the wetness: 1 while wet, dark and glossy; -(time + 1) from the moment it was dried, when
// it pales and goes matte over a second or two; 0 for mud that was never wet. A little noise in world space
// gives it the grain of packed soil and the mark of each pellet.
uniform float now = 0.0;
uniform float fade = 1.5;
varying vec4 dye;
varying float wetv;
varying vec3 wpos;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	if (UV2.x > 0.5) {
		wetv = 1.0;
	} else if (UV2.x < -0.5) {
		wetv = clamp(1.0 - (now - (-UV2.x - 1.0)) / fade, 0.0, 1.0);
	} else {
		wetv = 0.0;
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	dye = COLOR;
}

void fragment() {
	float n = vnoise(wpos * 5.0) * 0.6 + vnoise(wpos * 17.0) * 0.4;
	vec3 dry = mix(vec3(0.55, 0.43, 0.31), vec3(0.70, 0.58, 0.43), n);
	vec3 wet = mix(vec3(0.20, 0.13, 0.08), vec3(0.29, 0.19, 0.12), n);
	float w = smoothstep(0.0, 1.0, wetv);
	vec3 mud = mix(dry, wet, w);
	// Sprayed dye: soaks into the grain of the mud, speckled at the edge of a patch, a little deeper when wet.
	float amt = smoothstep(0.05, 0.5, dye.a + (n - 0.5) * 0.35);
	vec3 tint = pow(dye.rgb, vec3(2.2)) * (0.85 + 0.25 * n) * mix(1.0, 0.72, w);
	ALBEDO = mix(mud, tint, amt * 0.95);
	ROUGHNESS = mix(0.92, 0.22, w);
	SPECULAR = mix(0.25, 0.7, w);
}
"""
