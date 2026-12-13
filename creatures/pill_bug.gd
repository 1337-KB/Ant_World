class_name PillBug
extends Crawler

const STARTLE_RANGE := 4.0
const CURL_HOLD := 2.0

# Body proportions. The shell is seven overlapping armour plates (tergites); the head rides on the first and
# the short tail plates (pleon and telson) on the last, so curling the seven closes the whole animal into a ball.
const PLATE_GAP := 0.24      # plate spacing along the walking body
const SHELL_W := 0.54        # half width of the widest plate
const SHELL_H := 0.34        # height of a plate's dome above its pivot
const SHELL_WALL := 0.6      # how far the side walls reach below the pivot, as a share of the dome's height
const WALK_Y := 0.26         # pivot height of the plates while walking
const BALL_CORE := 0.22      # pivot distance from the ball's centre when rolled up
const BALL_STEP := 0.88      # angle between neighbouring plates in the ball (radians)

var curl_time := 0.0
var curl := 0.0
var plates: Array[Node3D] = []
var underside: Node3D
var leg_rows: Array[Node3D] = []   # one pair of legs per plate, folded in as it curls
var head_node: Node3D
var tail_node: Node3D
var leg_phase := 0.0

func _ready() -> void:
	max_health = 30.0
	body_radius = 0.7
	hit_radius = 0.9
	wander_speed = 0.65
	wander_radius = 12.0
	super()

func take_damage(amount: float) -> void:
	super(amount * (0.5 if curl > 0.6 else 1.0))

func on_hurt() -> void:
	curl_time = CURL_HOLD

static func plate_width(i: int) -> float:
	return SHELL_W * (0.86 + 0.14 * sin(PI * (float(i) + 0.5) / 7.0))

func build_model() -> void:
	body_root = Node3D.new()
	add_child(body_root)
	# Slate grey, a little blue, with a waxy sheen; pale spots along the plate edges as in Armadillidium.
	var shell := BugParts.chitin(Color(0.36, 0.37, 0.39), 0.5, 0.28)
	var belly := BugParts.chitin(Color(0.42, 0.38, 0.33), 0.85, 0.0)
	var legs := BugParts.chitin(Color(0.52, 0.47, 0.4), 0.75, 0.05)
	var feelers := BugParts.chitin(Color(0.3, 0.29, 0.28), 0.6, 0.1)
	var eye := BugParts.eye(Color(0.03, 0.03, 0.03))
	BugParts.begin("pill_bug_v2")
	underside = BugParts.add(body_root, BugParts.ellipsoid(0.36, 0.12, 0.82, Color.WHITE), belly, Vector3(0, 0.2, 0))
	for i in 7:
		var plate := Node3D.new()
		body_root.add_child(plate)
		plates.append(plate)
		var width := plate_width(i)
		BugParts.add(plate, tergite(width, SHELL_H * (0.94 + 0.06 * sin(PI * float(i) / 6.0)), PLATE_GAP * 1.42), shell)
		var row := Node3D.new()
		row.position = Vector3(0, -0.08, 0.02)
		plate.add_child(row)
		leg_rows.append(row)
		for side in [-1.0, 1.0]:
			# Hidden under the shell's side walls; only the feet show at the edge, rippling as it walks.
			var hip := Vector3(side * 0.18, 0.0, 0.0)
			var knee := Vector3(side * (width - 0.1), -0.06, 0.03 + 0.012 * (float(i) - 3.0))
			var foot := Vector3(side * (width + 0.03), 0.09 - WALK_Y, 0.06 + 0.02 * (float(i) - 3.0))
			var upper := BugParts.add(row, BugParts.limb(hip.distance_to(knee), [0.0, 0.034, 1.0, 0.028], Color.WHITE, Color.WHITE, 0, 0, 6, 6), legs)
			BugParts.place(upper, hip, knee)
			var lower := BugParts.add(row, BugParts.limb(knee.distance_to(foot), [0.0, 0.027, 1.0, 0.016], Color.WHITE, Color.WHITE, 0, 3, 8, 6), legs)
			BugParts.place(lower, knee, foot)
	build_head(plates[0], shell, feelers, eye)
	build_tail(plates[6], shell)
	BugParts.end()
	pose_curl(0.0)

# One armour plate in cross-section: a rounded dome over the back, and side walls (the epimera) that drop almost to
# the ground and turn in under the body. Rolled up, those walls meet at the middle of the ball and close its sides.
# The rear edge is a little raised and darker where it overlaps the next plate.
func tergite(width: float, height: float, length: float) -> ArrayMesh:
	var wall := height * SHELL_WALL
	return BugParts.shape(8, 32,
		func(t: float) -> Vector3: return Vector3(0, 0.025 * t, lerpf(-length * 0.5, length * 0.5, t)),
		func(t: float) -> Vector2:
			# Nearly full size end to end, so neighbouring plates overlap like shingles; only a small bevel at each
			# edge and a raised, slightly narrower rear lip leave a fine groove between them.
			var r := 1.0 - 0.1 * (1.0 - smoothstep(0.0, 0.2, t)) - 0.08 * smoothstep(0.8, 1.0, t)
			return Vector2(width * r, height * r),
		func(_t: float, a: float) -> float:
			if sin(a) >= 0.0:
				return 1.0
			# Below the pivot the outline is pushed out to a rounded box, so the sides come straight down.
			return pow(pow(absf(cos(a)), 4.0) + pow(-sin(a) * height / wall, 4.0), -0.25),
		func(t: float, a: float) -> Color:
			var rear := smoothstep(0.72, 0.95, t)
			var side := absf(cos(a))
			var spot := 0.0
			if sin(a) > 0.0:
				spot = 1.0 - smoothstep(0.2, 0.5, absf(side - 0.62) * 6.0 + absf(t - 0.45) * 3.0)
			var under := 1.0 - smoothstep(-0.9, -0.5, sin(a))
			var shade := (1.0 - 0.32 * rear - 0.12 * smoothstep(0.55, 0.95, side)) * (1.0 - 0.35 * under)
			return Color.WHITE.lerp(Color(1.55, 1.45, 1.2), spot * 0.5) * shade, 2.0)

func build_head(plate: Node3D, shell: Material, feelers: Material, eye: Material) -> void:
	head_node = Node3D.new()
	plate.add_child(head_node)
	plate = head_node
	var front := -PLATE_GAP * 0.62
	var head := BugParts.shape(10, 22,
		func(t: float) -> Vector3: return Vector3(0, 0.03 - 0.1 * t, lerpf(front + 0.04, front - 0.17, t)),
		func(t: float) -> Vector2:
			var r := pow(maxf(sin(PI * (0.1 + 0.85 * t)), 0.0), 0.4)
			return Vector2(0.27 * r, 0.17 * r),
		BugParts.one, func(_t: float, a: float) -> Color: return Color.WHITE * (0.75 if sin(a) < 0.0 else 1.0), 2.2)
	BugParts.add(plate, head, shell)
	for side in [-1.0, 1.0]:
		BugParts.add(plate, BugParts.ellipsoid(0.045, 0.05, 0.05, Color.WHITE, 10, 8), eye, Vector3(side * 0.22, 0.0, front - 0.06))
		# Elbowed antenna: a stout base reaching out and down, then a short, jointed whip tipped forward.
		var base := Vector3(side * 0.13, -0.04, front - 0.16)
		var elbow := Vector3(side * 0.3, -0.1, front - 0.32)
		var tip := Vector3(side * 0.36, -0.2, front - 0.56)
		var stalk := BugParts.add(plate, BugParts.limb(base.distance_to(elbow), [0.0, 0.03, 1.0, 0.022], Color.WHITE, Color.WHITE, 0, 3, 8, 6), feelers)
		BugParts.place(stalk, base, elbow)
		var whip := BugParts.add(plate, BugParts.limb(elbow.distance_to(tip), [0.0, 0.022, 1.0, 0.01], Color.WHITE, Color.WHITE, 0, 4, 10, 6), feelers)
		BugParts.place(whip, elbow, tip)

# The tail: three short, narrowing plates and the rounded telson, tucked under the rear of the last plate.
func build_tail(plate: Node3D, shell: Material) -> void:
	tail_node = Node3D.new()
	plate.add_child(tail_node)
	plate = tail_node
	for k in 3:
		var w := SHELL_W * (0.72 - 0.15 * float(k))
		var z := PLATE_GAP * 0.62 + 0.08 + 0.1 * float(k)
		BugParts.add(plate, tergite(w, SHELL_H * (0.78 - 0.14 * float(k)), 0.15), shell, Vector3(0, -0.035 * float(k + 1), z))
	BugParts.add(plate, BugParts.ellipsoid(0.13, 0.07, 0.1, Color.WHITE, 14, 8), shell, Vector3(0, -0.15, PLATE_GAP * 0.62 + 0.42))

# Places the plates for a curl from 0 (walking) to 1 (a closed ball resting on the ground).
func pose_curl(c: float) -> void:
	var ball_r := BALL_CORE + SHELL_H
	var e := c * c * (3.0 - 2.0 * c)
	for i in plates.size():
		var plate := plates[i]
		var t := float(i) - 3.0
		var angle := t * BALL_STEP
		var walk_pos := Vector3(0, WALK_Y, t * PLATE_GAP)
		var ball_pos := Vector3(0, ball_r + BALL_CORE * cos(angle), BALL_CORE * sin(angle))
		plate.position = walk_pos.lerp(ball_pos, e)
		plate.rotation.x = angle * e
		# Rolled up, the plates slide apart over the outside of the ball, so each one stretches a little.
		plate.scale = Vector3(1.0, 1.0, lerpf(1.0, 1.3, e))
		if i < leg_rows.size():
			leg_rows[i].scale = Vector3.ONE * lerpf(1.0, 0.3, e)
	if underside != null:
		underside.scale.z = lerpf(1.0, 0.5, e)
		underside.position.y = lerpf(0.2, ball_r, e)
	# The head and tail fold in under the first and last plates, closing the ball.
	if head_node != null:
		head_node.rotation.x = -1.1 * e
		head_node.scale = Vector3.ONE * lerpf(1.0, 0.75, e)
	if tail_node != null:
		tail_node.rotation.x = 1.1 * e
		tail_node.scale = Vector3.ONE * lerpf(1.0, 0.75, e)

func think(delta: float, _to_ant: Vector3, dist: float) -> void:
	if dist < STARTLE_RANGE and not ant_hidden():
		curl_time = CURL_HOLD
	else:
		curl_time = maxf(0.0, curl_time - delta)
	if curl_time <= 0.0 and curl < 0.1:
		wander(delta)

func animate_visuals(delta: float) -> void:
	animate(delta)

func animate(delta: float) -> void:
	curl = move_toward(curl, 1.0 if curl_time > 0.0 else 0.0, delta * 2.0)
	if animation_delta(delta) <= 0.0:
		return
	pose_curl(curl)
	# Fourteen short legs ripple front to back in a wave while it walks.
	var drive := clampf(cur_speed / 0.6, 0.0, 1.0) if moving and curl < 0.05 else 0.0
	leg_phase += delta * (2.0 + 5.0 * drive)
	for i in leg_rows.size():
		leg_rows[i].rotation.y = sin(leg_phase - float(i) * 0.9) * 0.28 * drive
