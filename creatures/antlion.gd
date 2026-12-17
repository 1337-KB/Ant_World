class_name Antlion
extends Creature

enum State { WAIT, WINDUP, RECOVER }

const ATTACK_RANGE := 1.8
const WINDUP_TIME := 0.8
const DODGE_CUE := 0.25
const PULL_SPEED := 2.5

var state := State.WAIT
var windup := 0.0
var recovery := 0.0
var dust_time := 0.0
var jaws: Array[Node3D] = []

func _ready() -> void:
	max_health = 45.0
	hit_radius = 1.0
	hit_offset = Vector3(0, 0.25, 0)
	super()
	build_body(self)

# Its body, built onto root (itself, or the journal's sketch).
func build_body(root: Node3D) -> void:
	var shell := BugParts.chitin(Color(0.39, 0.27, 0.13), 0.75, 0.05)
	var jaw_mat := BugParts.chitin(Color(0.15, 0.09, 0.04), 0.4, 0.2)
	var markings := BugParts.chitin(Color(0.24, 0.16, 0.08), 0.8, 0.0)
	var eye := BugParts.eye(Color(0.045, 0.025, 0.015))
	BugParts.begin("antlion")
	BugParts.add(root, BugParts.ellipsoid(0.72, 0.3, 0.58, Color.WHITE, 24, 18, 2.5), shell, Vector3(0, 0.08, 0))
	BugParts.add(root, BugParts.ellipsoid(0.5, 0.11, 0.35, Color.WHITE), markings, Vector3(0, 0.3, -0.07))
	for side in [-1.0, 1.0]:
		BugParts.add(root, BugParts.ellipsoid(0.07, 0.055, 0.07, Color.WHITE), eye, Vector3(side * 0.57, 0.27, -0.17))
		var palp := BugParts.add(root, BugParts.limb(0.35, [0.0, 0.04, 1.0, 0.012], Color.WHITE, Color.WHITE, 0, 3), shell)
		BugParts.place(palp, Vector3(side * 0.27, 0.17, -0.42), Vector3(side * 0.4, 0.13, -0.7))
		var jaw := Node3D.new()
		jaw.position = Vector3(side * 0.35, 0.17, -0.35)
		root.add_child(jaw)
		jaws.append(jaw)
		var mandible := BugParts.shape(20, 12,
			func(t: float) -> Vector3: return Vector3(side * (0.32 * sin(PI * t * 0.85) - 0.15 * t), 0.12 * t, -1.1 * t),
			func(t: float) -> Vector2:
				var r := lerpf(0.15, 0.006, pow(t, 0.75))
				return Vector2(r, r * 0.65),
			BugParts.one, func(t: float, _a: float) -> Color: return Color.WHITE * lerpf(1.0, 0.65, t))
		BugParts.add(jaw, mandible, jaw_mat)
		for i in 3:
			var t := 0.28 + float(i) * 0.18
			var base := Vector3(side * (0.32 * sin(PI * t * 0.85) - 0.15 * t), 0.12 * t, -1.1 * t)
			var tooth := BugParts.add(jaw, BugParts.limb(0.16, [0.0, 0.035, 1.0, 0.002], Color.WHITE), jaw_mat)
			BugParts.place(tooth, base, base + Vector3(-side * 0.15, 0.01, -0.04))
	BugParts.end()

func _physics_process(delta: float) -> void:
	if not active or not is_instance_valid(ant) or (is_loaded.is_valid() and not is_loaded.call(global_position)):
		state = State.WAIT
		return
	var offset := global_position - ant.global_position
	var along := Vector2(offset.x, offset.z)
	var dist := along.length()
	var attack_dist := offset.length()
	var nearby := dist < Terrain.ANTLION_RADIUS and absf(offset.y) < 3.0 and not ant_hidden()
	if nearby and ant.attached and dist > 0.1:
		var pull := along.normalized() * PULL_SPEED * smoothstep(Terrain.ANTLION_RADIUS, 0.5, dist)
		ant.sand_pull += Vector3(pull.x, 0.0, pull.y)
		dust_time -= delta
		if dust_time <= 0.0:
			Effects.dust(get_parent(), ant.global_position, 0.35)
			dust_time = 0.7
	match state:
		State.WAIT:
			if nearby and attack_dist < ATTACK_RANGE:
				state = State.WINDUP
				windup = WINDUP_TIME
		State.WINDUP:
			if not nearby or attack_dist > ATTACK_RANGE * 1.5:
				state = State.WAIT
			else:
				windup -= delta
				if windup <= 0.0:
					ant.take_damage(12.0, global_position)
					state = State.RECOVER
					recovery = 1.3
		State.RECOVER:
			recovery -= delta
			if recovery <= 0.0:
				state = State.WAIT
	if dist > 0.1:
		rotation.y = atan2(-offset.x, -offset.z)
	for i in jaws.size():
		jaws[i].rotation.y = (1.0 if i == 0 else -1.0) * (0.32 if state == State.WINDUP else 0.0)
