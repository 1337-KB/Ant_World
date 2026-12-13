class_name Grasshopper
extends Crawler

# A differential grasshopper (Melanoplus differentialis) of the plains, harmless: it wanders the grass and leaps away
# when you come close. Its body is sculpted from photographs (models/grasshopper/grasshopper_design.gd) and posed by its
# rig (grasshopper_model.gd): four walking legs that step as it walks, and two jumping legs, each a huge thigh with the
# herringbone ridges of its muscle and a spiny shin folded tight beneath it. On a hop the shins kick straight out and
# fold again before it lands.

const GrasshopperModel := preload("res://creatures/models/grasshopper/grasshopper_model.gd")
const STARTLE_RANGE := 7.0
const HOP_TIME := 0.55
const HOP_SPEED := 10.0
const HOP_COOLDOWN := 1.3
const KICK := 1.9           # how far the shins swing open on a hop (radians)

var hop_time := 0.0
var hop_cooldown := 0.0
var hop_goal := Vector3.ZERO
var model: GrasshopperModel          # the body and its rig
var hind_legs: Array[Node3D] = []    # the jumping legs, pivoting at the hip
var hind_knees: Array[Node3D] = []   # the shin and foot of each, pivoting at the knee
var walking_legs: Array = []

func _ready() -> void:
	max_health = 20.0
	body_radius = 0.6
	hit_radius = 0.8
	hit_offset = Vector3(0, 0.7, 0)
	wander_speed = 1.0
	wander_radius = 12.0
	diurnal = true
	flee_below = 1.0
	super()

func build_model() -> void:
	body_root = Node3D.new()
	add_child(body_root)
	model = GrasshopperModel.new()
	model.build(body_root)
	hind_legs = model.hind_femurs
	hind_knees = model.hind_tibiae
	walking_legs = model.legs

func think(delta: float, to_ant: Vector3, dist: float) -> void:
	hop_cooldown -= delta
	if hop_time > 0.0:
		hop_time = maxf(0.0, hop_time - delta)
		walk_toward(hop_goal, HOP_SPEED, delta)
	elif dist < STARTLE_RANGE and hop_cooldown <= 0.0 and not ant_hidden():
		var away := -to_ant - up * (-to_ant).dot(up)
		if away.length_squared() < 0.01:
			away = -forward
		hop_goal = global_position + away.normalized() * HOP_SPEED * HOP_TIME
		hop_time = HOP_TIME
		hop_cooldown = HOP_COOLDOWN
	else:
		wander(delta)

func animate(delta: float) -> void:
	var hopping := hop_time > 0.0
	var progress := 1.0 - hop_time / HOP_TIME
	body_root.position.y = sin(PI * progress) * 1.7 if hopping else 0.0
	# The shins kick straight out as it takes off, trail behind in the air, and fold back in before it lands.
	var kick := smoothstep(0.0, 0.12, progress) * (1.0 - smoothstep(0.7, 0.95, progress)) if hopping else 0.0
	for leg in hind_legs:
		leg.rotation.x = -0.35 * sin(PI * progress) if hopping else 0.0
	for knee in hind_knees:
		knee.rotation.x = -KICK * kick
	model.walk(cur_speed, delta, moving and not hopping)
