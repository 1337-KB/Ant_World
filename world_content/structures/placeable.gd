class_name Placeable
extends StaticBody3D

const MeshCollision := preload("res://world_content/structures/static_mesh_collision.gd")

# A crafted item placed in the world (wooden box, water barrel).
# Its origin is the center of the item's bounding box, like the building pieces.

var type := "box"
var stock := {}   # what a box or barrel holds: kind -> amount
const SURFACE_LAMPS := ["lamp", "crystal_lamp", "shell_lamp"]

# The queen can be hurt. If her health reaches zero she dies and the colony loses her.
signal destroyed(p: Placeable)
signal attacked
const QUEEN_MAX_HEALTH := 400.0
const QUEEN_REGEN := 1.0          # she heals herself, but slowly (health per second)
const QUEEN_REGEN_DELAY := 10.0   # only after this many seconds without being bitten
const SUGAR_HEAL := 25.0          # health she gains from one sugar you feed her
var health := QUEEN_MAX_HEALTH
var since_hit := 99.0
var health_label: WorldBar    # the queen's health bar (ui/world_bar.gd)
var queen_model: AntModel   # the queen's body, which idles: antennae, jaws, breathing

# Silk trap: catches spiders, a few times, then wears out.
const TRAP_USES := 3
const TRAP_RADIUS := 1.5
const TRAP_HOLD_SECONDS := 4.0
var uses_left := TRAP_USES
var web: Node3D

# Garden bed (see farm.gd): what is planted, how grown it is (0 to 1) and how much water the soil holds.
var crop := ""
var growth := 0.0
var farm_water := 0.0
var crop_node: Node3D
var farm_label: Label3D
var farm_soil_mat: StandardMaterial3D
var farm_main: Main
var farm_ground_position := Vector3.INF
var farm_underground := false
var farm_paused := false

# Barrel and box looks (furniture_model.gd): the water or heap inside follows what is stored.
var look := {}
var heap_collision: CollisionShape3D
var shown_fill := -1.0
var fill_timer := 0.0

# Defense traps (resin, pit, acid, collapse). Unlike the silk trap, these watch for creatures
# themselves. "hold" is how long a creature is stuck, "burst" is the radius of an area blast.
const DEFENSE := {
	"resin_trap": {"uses": 4, "radius": 1.6, "hold": 8.0},
	"pit_trap": {"uses": 3, "radius": 1.3, "hold": 6.0, "damage": 25.0},
	"acid_trap": {"uses": 2, "radius": 1.5, "burst": 3.4, "damage": 60.0},
	"collapse_trap": {"uses": 1, "radius": 1.4, "burst": 3.2, "damage": 40.0},
}
signal collapsed(center: Vector3, radius: float)
var defense_uses := 0
var defense_timer := 0.0
var caught := {}          # creature id -> when it can set this trap off again
var trap_vis: Node3D

# Gravity. If the ground under a placed item is dug away, it falls until something holds it.
signal moved(p: Placeable)
const FALL_GRAVITY := 28.0
const FALL_LIMIT := 40.0
var world: World
var fall_speed := 0.0
var fall_dist := 0.0
var support_timer := randf() * 0.3
var falling := false

func _notification(what: int) -> void:
	Registry.track_transform(self, "traps", what)
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED or what == NOTIFICATION_TRANSFORM_CHANGED:
		if type == "campfire":
			for child in get_children():
				if child is Campfire:
					Registry.update_spatial(child, "campfires")

func _ready() -> void:
	collision_layer = 0 if (type == "trap" or DEFENSE.has(type)) else 5   # layers 1 and 4, same as building pieces. Traps are walked over.
	collision_mask = 0

	var info: Dictionary = Crafting.RECIPES[type]
	if info.has("caps"):
		Registry.add(self, "containers")
	var size: Vector3 = info["size"]
	var wood := StandardMaterial3D.new()
	wood.albedo_color = info["color"]
	wood.roughness = 0.9
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(info["color"]).darkened(0.45)
	dark.roughness = 0.8

	if type == "trap":
		Registry.add(self, "traps")
		web = TrapModels.build("trap", TRAP_RADIUS, get_instance_id() % 7)   # a sheet web between grass stubs (trap_models.gd)
		web.position.y = -size.y * 0.5
		add_child(web)
		return   # no collision shape: ants and spiders walk straight over it
	if DEFENSE.has(type):
		defense_uses = int(DEFENSE[type]["uses"])
		build_defense_visual(size)
		return   # no collision shape: everything walks straight over it
	if type == "queen":
		# The queen: a dealate carpenter-ant queen (see ant_model.gd), sized to fill her box, feet on its floor.
		queen_model = AntModel.new()
		queen_model.caste = AntModel.QUEEN
		var s := size.z / AntModel.QUEEN_LENGTH
		queen_model.scale = Vector3.ONE * s
		queen_model.position = Vector3(0, -size.y * 0.5 - AntModel.GROUND * s, 0)
		add_child(queen_model)
		var tag := Label3D.new()
		tag.text = "Queen"
		tag.font = load("res://ui/fonts/Caveat.ttf")
		tag.font_size = 64
		tag.pixel_size = 0.009
		tag.outline_size = 12
		tag.outline_modulate = Color(0.12, 0.08, 0.03, 0.85)
		tag.modulate = Color(0.98, 0.9, 0.7)
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		tag.position = Vector3(0, size.y * 0.5 + 0.95, 0)
		add_child(tag)
		health_label = WorldBar.new()
		health_label.setup("queen", 1.9, 0.2)
		health_label.position = Vector3(0, size.y * 0.5 + 0.6, 0)
		add_child(health_label)
		update_health_label()
	elif type == "campfire":
		var cf := Campfire.new()
		add_child(cf)
		cf.setup(self, size)   # see campfire.gd
	elif type == "lamp":
		LampModel.build_glow(self, size)
	elif type == "crystal_lamp":
		LampModel.build_crystal(self, size)
	elif type == "shell_lamp":
		LampModel.build_shell(self, size)
	elif type == "shell_cluster":
		# Pearly scallops piled together.
		var pearl := StandardMaterial3D.new()
		pearl.albedo_color = Color(0.97, 0.8, 0.86)
		pearl.roughness = 0.2
		pearl.metallic = 0.25
		var ridge := StandardMaterial3D.new()
		ridge.albedo_color = Color(1.0, 0.94, 0.92)
		ridge.roughness = 0.25
		var lamp := type == "shell_lamp"
		if lamp:
			pearl.emission_enabled = true
			pearl.emission = Color(1.0, 0.55, 0.7)
			pearl.emission_energy_multiplier = 1.4
		var count := 3 if lamp else 5
		for i in count:
			var a := TAU * float(i) / float(count) + 0.4
			var r := 0.0 if (i == 0 and lamp) else size.x * 0.28
			var shell_node := Node3D.new()
			shell_node.position = Vector3(cos(a) * r, -size.y * 0.35 + (0.12 if i == 0 else 0.0), sin(a) * r)
			shell_node.rotation = Vector3(randf_range(-0.5, -0.15), -a + PI * 0.5, 0)
			add_child(shell_node)
			var disc := MeshInstance3D.new()
			var dsm := SphereMesh.new()
			dsm.radius = 0.5
			dsm.height = 1.0
			dsm.radial_segments = 12
			dsm.rings = 6
			disc.mesh = dsm
			disc.material_override = pearl
			var s := size.x * (0.55 if i == 0 else 0.4)
			disc.scale = Vector3(s, s * 0.28, s * 0.85)
			shell_node.add_child(disc)
			for j in 5:
				var ang := lerpf(-0.9, 0.9, float(j) / 4.0)
				var rb := MeshInstance3D.new()
				var rbm := BoxMesh.new()
				rbm.size = Vector3(s * 0.1, s * 0.1, s * 0.85)
				rb.mesh = rbm
				rb.material_override = ridge
				rb.rotation.y = ang
				rb.position = Vector3(sin(ang) * s * 0.28, s * 0.14, -cos(ang) * s * 0.28)
				shell_node.add_child(rb)
		if lamp:
			var light := OmniLight3D.new()
			light.light_color = Color(1.0, 0.65, 0.8)
			light.light_energy = 1.6
			light.omni_range = 14.0
			light.shadow_enabled = false
			light.position.y = size.y * 0.3
			add_child(light)
	elif type == "garden_bed":
		Farm.build_visual(self, size)
	elif type == "outpost":
		Outposts.build_model(self, size)
	elif type == "nest_chamber":
		NestChamber.build_model(self, size)   # brings its own collision: walls and a roof, the doorway open
		return
	elif type == "barrel" or type == "box":
		look = FurnitureModel.build_barrel(self, size) if type == "barrel" else FurnitureModel.build_box(self, size)
		for child in get_children():
			if child is MeshInstance3D and child != look.get("water") and child != look.get("heap"):
				MeshCollision.add(self, child.mesh, child.transform)
		if type == "box":
			var heap: MeshInstance3D = look["heap"]
			heap_collision = CollisionShape3D.new()
			var heap_shape := heap.mesh.create_trimesh_shape()
			heap_shape.backface_collision = true
			heap_collision.shape = heap_shape
			heap_collision.disabled = true
			add_child(heap_collision)
		update_fill()
		return
	else:
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		body.mesh = bm
		body.material_override = wood
		add_child(body)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	add_child(col)

func build_defense_visual(size: Vector3) -> void:
	var r: float = float(DEFENSE[type]["radius"])
	trap_vis = TrapModels.build(type, r, get_instance_id() % 7)   # see trap_models.gd
	trap_vis.position.y = -size.y * 0.5
	add_child(trap_vis)
	if type == "acid_trap":
		var light := OmniLight3D.new()   # a faint sheen off the wet sac, so it can be found in a dark tunnel
		light.light_color = Color(0.85, 0.95, 0.6)
		light.light_energy = 0.25
		light.omni_range = 3.0
		light.shadow_enabled = false
		light.position.y = 0.4
		trap_vis.add_child(light)

# Looks for creatures standing on the trap, a few times a second.
func tick_defense(delta: float) -> void:
	if defense_uses <= 0:
		return
	defense_timer -= delta
	if defense_timer > 0.0:
		return
	defense_timer = 0.1
	var info: Dictionary = DEFENSE[type]
	var r: float = info["radius"]
	var now := Time.get_ticks_msec() / 1000.0
	for c in Registry.of("creatures"):
		var cr := c as Creature
		if cr == null or cr is Firefly or not cr.active:
			continue
		var off := cr.global_position - global_position
		if Vector2(off.x, off.z).length() > r or absf(off.y) > 2.0:
			continue
		var id := cr.get_instance_id()
		if float(caught.get(id, 0.0)) > now:
			continue
		caught[id] = now + float(info.get("hold", 1.0)) + 2.5
		spring(cr)
		if defense_uses <= 0:
			return

func hold_creature(cr: Creature, seconds: float) -> void:
	if "stuck_time" in cr:
		cr.set("stuck_time", seconds)
		cr.set("web_immunity", seconds + 2.5)

# A creature stepped on the trap.
func spring(cr: Creature) -> void:
	defense_uses -= 1
	var info: Dictionary = DEFENSE[type]
	match type:
		"resin_trap":
			hold_creature(cr, float(info["hold"]))
		"pit_trap":
			hold_creature(cr, float(info["hold"]))
			cr.take_damage(float(info["damage"]))
		"acid_trap", "collapse_trap":
			var burst: float = info["burst"]
			for c in Registry.of("creatures"):
				var other := c as Creature
				if other == null or other is Firefly or not other.active:
					continue
				var off := other.global_position - global_position
				if Vector2(off.x, off.z).length() <= burst and absf(off.y) < 3.0:
					other.take_damage(float(info["damage"]))
			if type == "collapse_trap":
				collapsed.emit(global_position + Vector3.UP * 1.2, 2.4)
	var frac := float(defense_uses) / float(info["uses"])
	if defense_uses <= 0:
		trap_vis.scale = Vector3.ONE * 0.5
		get_tree().create_timer(3.0 if type == "resin_trap" else 1.0).timeout.connect(queue_free)
	else:
		trap_vis.scale = Vector3.ONE * (0.6 + 0.4 * frac)

# A spider touched the web. Returns true if it got stuck. The web shrinks as it wears out.
func try_catch() -> bool:
	if type != "trap" or uses_left <= 0:
		return false
	uses_left -= 1
	if uses_left <= 0:
		get_tree().create_timer(TRAP_HOLD_SECONDS).timeout.connect(queue_free)
		web.scale = Vector3.ONE * 0.5
	else:
		web.scale = Vector3.ONE * (0.55 + 0.45 * float(uses_left) / float(TRAP_USES))
	return true

func feed(amount: float) -> void:
	health = minf(QUEEN_MAX_HEALTH, health + amount)
	update_health_label()

func take_damage(amount: float) -> void:
	if type != "queen" or health <= 0.0:
		return
	health -= amount
	since_hit = 0.0
	attacked.emit()
	update_health_label()
	if health <= 0.0:
		destroyed.emit(self)

# Is something solid right under the bottom of this item? Terrain by density, or another placed thing / building piece.
func supported() -> bool:
	if world == null:
		return true
	var info: Dictionary = Crafting.RECIPES[type]
	var size: Vector3 = info["size"]
	var half := size * 0.5
	var down := -global_transform.basis.y
	var base := global_position + down * (half.y + 0.2)
	for off in [Vector3.ZERO, Vector3(half.x * 0.7, 0, 0), Vector3(-half.x * 0.7, 0, 0), Vector3(0, 0, half.z * 0.7), Vector3(0, 0, -half.z * 0.7)]:
		if world.sample_density(base + global_transform.basis * off) > 0.0:
			return true
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + down * (half.y + 0.35), 1)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var col: Object = hit["collider"]
		if col is Placeable or col is Piece:
			return true
	return false

func _physics_process(delta: float) -> void:
	if type == "garden_bed":
		Farm.tick(self, delta)
	if DEFENSE.has(type):
		tick_defense(delta)
	if world == null:
		return
	if not falling:
		support_timer -= delta
		if support_timer > 0.0:
			return
		support_timer = 0.3
		if supported():
			return
		falling = true
		fall_speed = 0.0
		fall_dist = 0.0
		if type in SURFACE_LAMPS and global_basis.y.dot(Vector3.UP) < 0.999:
			var forward := global_basis.z
			var right := global_basis.x
			var yaw := atan2(forward.x, forward.z) if Vector2(forward.x, forward.z).length_squared() > 0.001 else atan2(-right.z, right.x)
			global_basis = Basis(Vector3.UP, yaw)
	fall_speed += FALL_GRAVITY * delta
	var step := fall_speed * delta
	global_position.y -= step
	fall_dist += step
	if supported() or fall_dist > FALL_LIMIT:
		falling = false
		support_timer = 0.3
		moved.emit(self)

# Shows how full a barrel or box is (the water level or the heap inside).
func update_fill() -> void:
	if look.is_empty():
		return
	var fill := 0.0
	if type == "barrel":
		fill = float(stock.get("water", 0.0)) / maxf(cap("water"), 1.0)
		FurnitureModel.set_barrel_fill(look, fill)
	else:
		var best := ""
		var most := 0.0
		var share := 0.0
		for k in stock:
			var n := float(stock[k])
			if n > most:
				most = n
				best = str(k)
			share += n / maxf(cap(str(k)), 1.0)
		fill = clampf(share, 0.0, 1.0)
		FurnitureModel.set_box_fill(look, fill, best)
		if heap_collision != null and not is_equal_approx(fill, shown_fill):
			var heap: MeshInstance3D = look["heap"]
			var faces := heap.mesh.get_faces()
			for i in faces.size():
				faces[i] = heap.transform * faces[i]
			(heap_collision.shape as ConcavePolygonShape3D).set_faces(faces)
			heap_collision.disabled = not heap.visible
	shown_fill = fill

func _process(delta: float) -> void:
	if not look.is_empty():
		fill_timer -= delta
		if fill_timer <= 0.0:
			fill_timer = 0.4
			update_fill()
		return
	if type != "queen" or health <= 0.0:
		return
	if queen_model != null and queen_model.is_visible_in_tree():
		queen_model.animate(delta, 0.0, 0.0, true, false)
	since_hit += delta
	if since_hit > QUEEN_REGEN_DELAY and health < QUEEN_MAX_HEALTH:
		health = minf(QUEEN_MAX_HEALTH, health + QUEEN_REGEN * delta)
		update_health_label()

func update_health_label() -> void:
	if health_label == null:
		return
	health_label.set_value(health / QUEEN_MAX_HEALTH)

# The most this item can hold of one kind of thing (0 if it can't hold it).
func cap(kind: String) -> float:
	var caps: Dictionary = Crafting.RECIPES[type].get("caps", {})
	return float(caps.get(kind, 0))

func total_stock() -> float:
	var t := 0.0
	for k in stock:
		t += float(stock[k])
	return t
