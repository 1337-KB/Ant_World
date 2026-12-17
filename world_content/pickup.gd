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
	# Dye pigments (pigments.gd), one per biome.
	"berry":    {"label": "Elderberries", "color": Color(0.42, 0.06, 0.46), "size": 0.28, "slow": 0.05},
	"petal":    {"label": "Buttercup petals", "color": Color(1.0, 0.86, 0.0), "size": 0.28, "slow": 0.0},
	"ochre":    {"label": "Red ochre", "color": Color(0.86, 0.22, 0.06), "size": 0.28, "slow": 0.15},
	"woad":     {"label": "Woad", "color": Color(0.14, 0.3, 0.72), "size": 0.26, "slow": 0.05},
	"chalk":    {"label": "Chalk", "color": Color(0.96, 0.96, 0.94), "size": 0.28, "slow": 0.15},
	"charcoal": {"label": "Charcoal", "color": Color(0.12, 0.11, 0.11), "size": 0.28, "slow": 0.08},
	"henna":    {"label": "Henna", "color": Color(0.95, 0.5, 0.08), "size": 0.26, "slow": 0.02},
	"ash":      {"label": "Ash", "color": Color(0.55, 0.53, 0.5), "size": 0.3, "slow": 0.05},
	# Dropped by termite workers. Wear it (Shift+Z) to pass for one of them inside a mound (mound_raid.gd).
	"scent":    {"label": "Termite scent", "color": Color(0.93, 0.83, 0.58), "size": 0.24, "slow": 0.0},
}

signal depleted   # emitted when the last of it is taken

var kind := "sugar"
var home := Vector3.ZERO   # the spot it spawned at; it returns here if it ever falls out of the world
var amount := 5            # how many units this pickup holds
var biome := -1            # which biome's look to use; worked out from where it lies if left at -1
var sealed := ""           # while set, it cannot be taken, and this is what you are told (a relic under guard)
var visual: Node3D

var pieces: Array = []     # the pile's separate pieces, bottom first (see ResourceModel)
var full := 1              # the amount it held when its look was built; the pile shrinks from there
var shown := 0             # how many pieces are showing
var pulse := 0.0

func _ready() -> void:
	Smoothing.begin(self)   # drawn smoothly between physics steps (smoothing.gd)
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
	# Only a pickup that can move needs its fall-out-of-the-world check each physics step: a frozen or sleeping one
	# switches it off (there are often 250 or more about), and waking up switches it back on.
	sleeping_state_changed.connect(func() -> void: set_physics_process(true))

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
	pile_root = built["root"]
	if kind != "relic":
		_lighten(built["root"])
	pieces = built["pieces"]
	full = maxi(amount, 1)
	shown = pieces.size()
	update_look()
	if kind != "relic":
		make_far_pile()

# A pile is a dozen or more small pieces, and hundreds of piles are loaded at once, so they were thousands of
# separate things to draw, twice over with their shadows. The pieces cast no shadow of their own (the soft patch
# under the pile does that job) and are not drawn past PILE_SEE units, where they would be a few pixels anyway.
const PILE_SEE := 90.0
# Past PILE_NEAR the pile is drawn as one merged copy (a few meshes: mesh_merge.gd) instead of its dozen pieces; up close
# the pieces are there, to lose their top ones as you take from it. The copy is made again when the pile shrinks.
const PILE_NEAR := 30.0
var pile_root: Node3D
var far_pile: Node3D

func make_far_pile() -> void:
	if far_pile != null:
		far_pile.queue_free()
		far_pile = null
	if pile_root == null or not is_instance_valid(pile_root):
		return
	var copy := pile_root.duplicate() as Node3D
	var merged := MeshMerge.flatten(copy)
	copy.free()
	far_pile = Node3D.new()
	far_pile.transform = pile_root.transform
	visual.add_child(far_pile)
	MeshMerge.apply(far_pile, merged)
	for ch in far_pile.get_children():
		var g := ch as GeometryInstance3D
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.visibility_range_begin = PILE_NEAR
		g.visibility_range_begin_margin = 4.0
		g.visibility_range_end = PILE_SEE
		g.visibility_range_end_margin = 10.0
	near_only(pile_root)

func near_only(n: Node) -> void:
	if n is GeometryInstance3D:
		var g := n as GeometryInstance3D
		g.visibility_range_end = PILE_NEAR
		g.visibility_range_end_margin = 4.0
	for c in n.get_children():
		near_only(c)

func _lighten(n: Node) -> void:
	if n is GeometryInstance3D:
		var g := n as GeometryInstance3D
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.visibility_range_end = PILE_SEE
		g.visibility_range_end_margin = 10.0
		g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	elif n is Decal:
		(n as Decal).distance_fade_enabled = true
		(n as Decal).distance_fade_begin = PILE_SEE - 20.0
		(n as Decal).distance_fade_length = 20.0
	for c in n.get_children():
		_lighten(c)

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
		if i == shown - 1:
			tw.tween_callback(make_far_pile)   # the far copy loses the same pieces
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
	if freeze or sleeping:
		set_physics_process(false)
		return
	if global_position.y < -20.0:
		linear_velocity = Vector3.ZERO
		if home != Vector3.ZERO:
			global_position = home
			freeze = true
		else:
			global_position.y = 70.0
