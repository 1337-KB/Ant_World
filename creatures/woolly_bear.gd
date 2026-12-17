class_name WoollyBear
extends Crawler

# The arctic woolly bear: a fat, bristly caterpillar, black at both ends and rust in the middle, that
# lives out on the tundra and simply freezes solid in winter and thaws out again. It never attacks.
# It inches along with humps rolling down its back from tail to head. Hurt it and it rolls up into a
# tight bristly ball on its side and waits (it takes less damage that way), then uncurls and creeps
# off. Killing one drops fiber (its bristles).

const LENGTH := 6.4
const RADIUS := 0.62
const CURL_TIME := 6.0         # how long it stays rolled up after being hurt
const CURL_ARMOR := 0.5        # damage that gets through the bristles while it is rolled up
const SEGMENTS := 13

var coat: Array = []           # the fur shells (each has its own material, so crawl and curl can be set)
var feet: Array = []
var curl_t := 0.0
var curl := 0.0
var crawl_phase := 0.0
# Turning: the head turns first and the rest of the body follows along the path it took, so the body curves.
# tail_yaw is the way the tail end faces; it catches up with the head as the caterpillar creeps on.
const MAX_BEND := 1.7          # radians between head and tail at most (a bit under a right angle)
var tail_yaw := INF
var bend := 0.0
var idle_t := 0.0

func _ready() -> void:
	max_health = 45.0
	body_radius = 1.4
	wander_speed = 0.7
	wander_radius = 18.0
	diurnal = true
	bar_height = 1.9
	hit_radius = 2.2
	hit_offset = Vector3(0, 0.6, 0)
	super()

func loot_kind() -> String:
	return "fiber"

func take_damage(amount: float) -> void:
	if curl > 0.6:
		amount *= CURL_ARMOR
	super(amount)

func on_hurt() -> void:
	curl_t = CURL_TIME

func build_model() -> void:
	body_root = Node3D.new()
	add_child(body_root)
	# The body: a row of overlapping segments, fattest in the middle, the head a little smaller.
	var parts := []
	for i in SEGMENTS:
		var t := float(i) / float(SEGMENTS - 1)          # 0 at the head, 1 at the tail
		var z := lerpf(-LENGTH * 0.5, LENGTH * 0.5, t)
		var fat := 0.82 + 0.18 * sin(t * PI)
		var r := RADIUS * fat
		parts.append(Fur.lump(Vector3(0, r, z), Vector3(r * 1.05, r, LENGTH / float(SEGMENTS) * 1.4), Callable(self, "coat_colour")))
	var mesh := Fur.join(parts)
	coat = Fur.coat(body_root, mesh, 16, 0.5, 20.0, Vector3.ZERO)
	for mi in coat:
		var mat: ShaderMaterial = mi.material_override
		mat.set_shader_parameter("thin", 0.85)
		mat.set_shader_parameter("tip_light", 1.6)
		mat.set_shader_parameter("crawl_k", 1.6)
		mat.set_shader_parameter("body_len", LENGTH)
	# A small shiny black head capsule peeking out in front, and stubby prolegs underneath.
	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(0.05, 0.04, 0.035)
	head_mat.roughness = 0.3
	var head := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = RADIUS * 0.55
	hs.height = RADIUS * 1.0
	head.mesh = hs
	head.material_override = head_mat
	head.position = Vector3(0, RADIUS * 0.55, -LENGTH * 0.5 - RADIUS * 0.15)
	body_root.add_child(head)
	feet.append(head)
	var leg_mat := StandardMaterial3D.new()
	leg_mat.albedo_color = Color(0.16, 0.1, 0.07)
	leg_mat.roughness = 0.8
	for i in [1, 2, 3, 7, 8, 9, 10, 12]:
		for side in [-1.0, 1.0]:
			var leg := MeshInstance3D.new()
			var cs := CylinderMesh.new()
			cs.top_radius = 0.09
			cs.bottom_radius = 0.12
			cs.height = 0.3
			leg.mesh = cs
			leg.material_override = leg_mat
			var z := lerpf(-LENGTH * 0.5, LENGTH * 0.5, float(i) / float(SEGMENTS - 1))
			leg.position = Vector3(side * RADIUS * 0.45, 0.13, z)
			leg.set_meta("z", z)
			leg.set_meta("x", leg.position.x)
			body_root.add_child(leg)
			feet.append(leg)

# Black bands at both ends, rust in the middle third, with a soft edge between.
func coat_colour(pos: Vector3, _n: Vector3) -> Color:
	var t := absf(pos.z) / (LENGTH * 0.5)
	var black := Color(0.07, 0.055, 0.045)
	var rust := Color(0.6, 0.2, 0.05)
	return rust.lerp(black, clampf((t - 0.42) / 0.16, 0.0, 1.0))

func think(delta: float, _to_ant: Vector3, _dist: float) -> void:
	if curl_t > 0.0:
		curl_t -= delta
		return
	if curl > 0.2:
		return   # still uncurling
	wander(delta)

func animate_visuals(delta: float) -> void:
	animate(delta)

func animate(delta: float) -> void:
	curl = move_toward(curl, 1.0 if curl_t > 0.0 else 0.0, delta * (2.5 if curl_t > 0.0 else 0.6))
	delta = animation_delta(delta)
	if delta <= 0.0:
		return
	if moving:
		crawl_phase += delta * 5.0
	var c := curl * curl * (3.0 - 2.0 * curl)
	# The bend: how far the head has turned from where the tail still points. The tail catches up faster the
	# faster it creeps (it follows the head's path); standing still it settles slowly and sways now and then,
	# the head swinging about as it feels for leaves.
	var f := -global_transform.basis.z
	var yaw := atan2(-f.x, -f.z)
	if tail_yaw == INF:
		tail_yaw = yaw
	var lag := wrapf(yaw - tail_yaw, -PI, PI)
	tail_yaw = wrapf(tail_yaw + lag * minf(1.0, (cur_speed / LENGTH * 1.6 + 0.35) * delta), -PI, PI)
	lag = wrapf(yaw - tail_yaw, -PI, PI)
	idle_t += delta
	var sway := 0.0 if moving else 0.35 * sin(idle_t * 0.6 + float(get_instance_id() % 97)) * sin(idle_t * 0.23)
	bend = clampf(-lag + sway, -MAX_BEND, MAX_BEND) * (1.0 - c)
	for mi in coat:
		var mat: ShaderMaterial = mi.material_override
		mat.set_shader_parameter("crawl", 0.12 if moving and c < 0.05 else 0.0)
		mat.set_shader_parameter("crawl_phase", crawl_phase)
		mat.set_shader_parameter("curl", c)
		mat.set_shader_parameter("bend", bend)
	# Rolled up, it lies on its side as a bristly ring.
	body_root.rotation = Vector3(0, 0, c * PI * 0.5)
	body_root.position = Vector3(-c * RADIUS * 0.2, c * RADIUS * 0.9, 0)
	for leg in feet:
		(leg as Node3D).visible = c < 0.15
	# The prolegs lift as the hump passes over them, and follow the body's curve (as fur.gd bends the coat).
	for leg in feet:
		if leg.has_meta("z"):
			var z: float = leg.get_meta("z")
			var w := sin(z * 1.6 + crawl_phase)
			var at := bent(Vector3(float(leg.get_meta("x", 0.0)), 0.0, z))
			(leg as Node3D).position = Vector3(at.x, 0.13 + (0.1 * maxf(w, 0.0) if moving else 0.0), at.z)

# Where a point of the straight body ends up with the body bent (the same arc as the coat's shader, fur.gd).
func bent(p: Vector3) -> Vector3:
	if absf(bend) < 0.001:
		return p
	var kap := bend / LENGTH
	var zh := -LENGTH * 0.5
	var ph := kap * (p.z - zh)
	return Vector3((1.0 - cos(ph)) / kap + p.x * cos(ph), p.y, zh + sin(ph) / kap - p.x * sin(ph))
