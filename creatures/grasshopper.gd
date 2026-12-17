class_name Grasshopper
extends Crawler

# A differential grasshopper (Melanoplus differentialis) of the plains, harmless: it wanders the grass and leaps away
# when you come close. Its body is sculpted from photographs (models/grasshopper/grasshopper_design.gd) and posed by its
# rig (grasshopper_model.gd): four walking legs that step as it walks, and two jumping legs, each a huge thigh with the
# herringbone ridges of its muscle and a spiny shin folded tight beneath it.
# A hop has three beats, the way a real one goes:
#   crouch  a quick dip as the jumping legs fold tight and load (the moment you can see it coming)
#   flight  the shins kick straight out and it is thrown along a real arc (a parabola, not a bob): nose up as it rises,
#           down as it falls, the walking legs hanging; the shins trail, then fold back in before it lands
#   land    a small squash on touchdown before it settles

const GrasshopperModel := preload("res://creatures/models/grasshopper/grasshopper_model.gd")
const STARTLE_RANGE := 7.0
const CROUCH_TIME := 0.13
const HOP_TIME := 0.55
const LAND_TIME := 0.14
const HOP_SPEED := 10.0
const HOP_HEIGHT := 1.6
const HOP_COOLDOWN := 1.3
const KICK := 1.9           # how far the shins swing open on a hop (radians)

enum Hop { NONE, CROUCH, FLIGHT, LAND }
var hop := Hop.NONE
var hop_t := 0.0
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
	match hop:
		Hop.CROUCH:
			hop_t += delta
			if hop_t >= CROUCH_TIME:
				hop = Hop.FLIGHT
				hop_t = 0.0
		Hop.FLIGHT:
			hop_t += delta
			walk_toward(hop_goal, HOP_SPEED, delta)   # thrown: a steady speed along the ground under the arc
			if hop_t >= HOP_TIME:
				hop = Hop.LAND
				hop_t = 0.0
		Hop.LAND:
			hop_t += delta
			if hop_t >= LAND_TIME:
				hop = Hop.NONE
		_:
			if dist < STARTLE_RANGE and hop_cooldown <= 0.0 and not ant_hidden():
				var away := -to_ant - up * (-to_ant).dot(up)
				if away.length_squared() < 0.01:
					away = -forward
				away = away.normalized().rotated(up, randf_range(-0.4, 0.4))
				face(away)   # it turns its back on you as it loads up
				hop_goal = global_position + away * HOP_SPEED * HOP_TIME
				hop = Hop.CROUCH
				hop_t = 0.0
				hop_cooldown = HOP_COOLDOWN
			else:
				wander(delta)

func animate(delta: float) -> void:
	var lift := 0.0     # the body's height off the ground
	var pitch := 0.0    # nose up (+)
	var squat := 0.0    # body lowered between the feet
	var kick := 0.0     # 0 folded, 1 the shins straight out
	var push := 0.0     # the thighs driving down and back
	match hop:
		Hop.CROUCH:
			var c := smoothstep(0.0, 1.0, hop_t / CROUCH_TIME)
			squat = 0.2 * c
			pitch = -0.08 * c
			push = -0.15 * c   # the thighs draw up as the legs load
		Hop.FLIGHT:
			var t := clampf(hop_t / HOP_TIME, 0.0, 1.0)
			lift = 4.0 * HOP_HEIGHT * t * (1.0 - t)
			pitch = 0.38 * (1.0 - 2.0 * t)
			kick = smoothstep(0.0, 0.07, t) * (1.0 - smoothstep(0.55, 0.9, t))
			push = smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.2, 0.5, t))
		Hop.LAND:
			var l := clampf(hop_t / LAND_TIME, 0.0, 1.0)
			squat = 0.11 * sin(PI * l)
			pitch = -0.06 * sin(PI * l)
	body_root.position.y = lift
	model.on_ground = hop != Hop.FLIGHT   # in a leap the feet hang, they do not reach for the ground
	body_root.rotation.x = lerpf(body_root.rotation.x, pitch, minf(1.0, delta * 25.0))
	model.set_crouch(squat)
	for leg in hind_legs:
		leg.rotation.x = -0.35 * push
	for knee in hind_knees:
		knee.rotation.x = -KICK * kick
	model.walk(cur_speed, delta, moving and hop == Hop.NONE)
