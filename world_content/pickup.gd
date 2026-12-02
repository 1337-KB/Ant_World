class_name Pickup
extends RigidBody3D

# "slow" is how much a FULL stack (50) of this resource slows the ant.
const KINDS := {
	"sugar":  {"label": "Sugar",      "color": Color(1.0, 0.85, 0.3),  "size": 0.25, "slow": 0.10},
	"pebble": {"label": "Pebbles",    "color": Color(0.55, 0.55, 0.6), "size": 0.35, "slow": 0.30},
	"fiber":  {"label": "Leaf fiber", "color": Color(0.35, 0.75, 0.3), "size": 0.30, "slow": 0.20},
	"silk":   {"label": "Spider silk", "color": Color(0.92, 0.92, 0.96), "size": 0.25, "slow": 0.0},
	"resin":  {"label": "Resin", "color": Color(0.95, 0.6, 0.12), "size": 0.26, "slow": 0.0},
	"crystal": {"label": "Cave crystal", "color": Color(0.55, 0.5, 1.0), "size": 0.3, "slow": 0.15},
	"relic": {"label": "Biome relic", "color": Color(1.0, 0.88, 0.45), "size": 0.4, "slow": 0.0},
	"glow":   {"label": "Firefly glow", "color": Color(0.85, 1.0, 0.3), "size": 0.22, "slow": 0.0},
	"shell":  {"label": "Pearl shell", "color": Color(0.96, 0.78, 0.84), "size": 0.3, "slow": 0.12},
}

signal depleted   # emitted when the last of it is taken

var kind := "sugar"
var home := Vector3.ZERO   # the spot it spawned at; it returns here if it ever falls out of the world
var amount := 5            # how many units this pickup holds
var biome := -1            # which biome's look to use; worked out from where it lies if left at -1
var visual: Node3D

var pieces: Array = []     # the pile's separate pieces, bottom first (see ResourceModel)
var full := 1              # the amount it held when its look was built; the pile shrinks from there
var shown := 0             # how many pieces are showing
var pulse := 0.0

func _ready() -> void:
	Registry.add(self, "pickups")
	var s: float = KINDS[kind]["size"]
	var col := CollisionShape3D.new()
	if kind == "fiber":
		var box_shape := BoxShape3D.new()
		box_shape.size = Vector3(s * 2.4, s * 0.5, s * 1.6)
		col.shape = box_shape
	else:
		var shape := SphereShape3D.new()
		shape.radius = s
		col.shape = shape
	add_child(col)
	visual = Node3D.new()
	add_child(visual)
	# Most spawners place a pickup just after adding it, so build its look once it is in place.
	_build_look.call_deferred()
	set_process(kind == "glow")

	mass = 0.2
	# Layer 2 = pickups, layer 1 = terrain.
	collision_layer = 2
	collision_mask = 3

func _build_look() -> void:
	if not is_inside_tree():
		return
	if biome < 0:
		var m := get_parent()
		while m != null and m.get("terrain") == null:
			m = m.get_parent()
		if m != null:
			biome = m.terrain.biome_at(global_position.x, global_position.z)
		else:
			biome = ResourceModel.FOREST
	var s: float = KINDS[kind]["size"]
	var p := global_position.snapped(Vector3.ONE)
	var built := ResourceModel.build(kind, biome, s, hash(Vector3i(p)) ^ hash(kind))
	visual.add_child(built["root"])
	pieces = built["pieces"]
	full = maxi(amount, 1)
	shown = pieces.size()
	update_look()

# The pile loses its top pieces as it is taken, so a half-eaten heap of sugar looks half eaten.
func update_look() -> void:
	if pieces.is_empty() or kind == "relic":
		return
	var want := clampi(ceili(float(pieces.size()) * float(amount) / float(full)), 1, pieces.size())
	if want >= shown:
		return
	for i in range(want, shown):
		var piece: Node3D = pieces[i]
		if not is_instance_valid(piece):
			continue
		var tw := piece.create_tween()
		tw.tween_property(piece, "scale", piece.scale * 1.15, 0.05)
		tw.tween_property(piece, "scale", piece.scale * 0.01, 0.12)
		tw.tween_callback(piece.hide)
	shown = want

# Remove up to n units. Returns how many were actually taken.
func take(n: int) -> int:
	var got := mini(n, amount)
	if got <= 0:
		return 0
	amount -= got
	burst()
	if amount <= 0:
		depleted.emit()
		queue_free()
	else:
		update_look()
	return got

# A little puff of bits flying off the pile when something is taken from it.
func burst() -> void:
	var parent := get_parent()
	if parent == null or not is_inside_tree():
		return
	var info: Dictionary = KINDS[kind]
	var s: float = info["size"]
	var fx := CPUParticles3D.new()
	fx.one_shot = true
	fx.amount = 10 if kind != "relic" else 24
	fx.lifetime = 0.7
	fx.explosiveness = 0.95
	var bit := BoxMesh.new()
	bit.size = Vector3.ONE * s * 0.14
	var bm := StandardMaterial3D.new()
	bm.vertex_color_use_as_albedo = true
	bm.roughness = 0.4
	if kind in ["glow", "crystal", "relic", "resin"]:
		bm.emission_enabled = true
		bm.emission = info["color"]
		bm.emission_energy_multiplier = 1.5
	bit.material = bm
	fx.mesh = bit
	fx.direction = Vector3.UP
	fx.spread = 55.0
	fx.initial_velocity_min = 1.2
	fx.initial_velocity_max = 2.6
	fx.gravity = Vector3(0, -9.0, 0) if kind != "silk" and kind != "glow" else Vector3(0, -1.5, 0)
	fx.angular_velocity_min = -360.0
	fx.angular_velocity_max = 360.0
	fx.scale_amount_min = 0.6
	fx.scale_amount_max = 1.2
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 1.0))
	fade.add_point(Vector2(0.7, 0.8))
	fade.add_point(Vector2(1.0, 0.0))
	fx.scale_amount_curve = fade
	fx.color = info["color"]
	parent.add_child(fx)
	fx.global_position = global_position + Vector3(0, s * 0.3, 0)
	fx.emitting = true
	fx.finished.connect(fx.queue_free)

func _process(delta: float) -> void:
	# Firefly glow breathes softly.
	pulse += delta
	visual.scale = Vector3.ONE * (1.0 + 0.05 * sin(pulse * 2.6))

func _physics_process(_delta: float) -> void:
	if global_position.y < -20.0:
		linear_velocity = Vector3.ZERO
		if home != Vector3.ZERO:
			global_position = home
			freeze = true
		else:
			global_position.y = 70.0
