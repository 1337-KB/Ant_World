class_name RockShot
extends Node3D

# A rock thrown by a soldier ant. It flies in an arc and hurts the first creature it hits.
# Then it bounces, settles on the ground and stays there. A soldier can walk over it to pick it up again.
# In flight it looks like it was hurled hard: a puff of dust where it leaves your hands, a real lumpy
# stone tumbling end over end, a trail of dust billowing out behind it with bits of grit falling off,
# and a faint streak of motion just behind it. The dust hangs in the air and drifts after it has passed.

const GRAVITY := 22.0
const HIT_RADIUS := 2.0
const BOUNCE := 0.35         # how much speed is kept when it hits the ground
const FRICTION := 0.7        # sideways speed kept on each bounce
const REST_SPEED := 2.5      # slower than this and it stops
const REST_LIFE := 300.0     # a resting rock crumbles after this many seconds if nobody takes it
const PICKUP_DELAY := 0.5    # you cannot grab your own rock the instant you throw it

var world: World
var thrower: Ant
var velocity := Vector3.ZERO
var damage := 40.0
var resting := false
var hit_something := false
var age := 0.0
var rest_time := 0.0
var check_timer := 0.0
var dust_trail: CPUParticles3D
var grit: CPUParticles3D
var streak: MeshInstance3D
var streak_mesh: ImmediateMesh
var history: Array = []        # recent [position, age] in flight, for the motion streak
var spin_axis := Vector3.RIGHT
var spin_speed := 12.0
var launched := false

static var shapes: Array = []  # a few lumpy rock meshes, made once and shared
static var rock_mat: StandardMaterial3D
static var streak_mat: ShaderMaterial

func _ready() -> void:
	Smoothing.begin(self)   # drawn smoothly between physics steps (smoothing.gd)
	var mi := MeshInstance3D.new()
	if shapes.size() < 4:
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		shapes.append(RockMaker.make(rng, 0.22)["mesh"])
		rock_mat = StandardMaterial3D.new()
		rock_mat.albedo_color = Color(0.62, 0.58, 0.54)
		rock_mat.vertex_color_use_as_albedo = true
		rock_mat.roughness = 0.9
	mi.mesh = shapes[randi() % shapes.size()]
	mi.material_override = rock_mat
	add_child(mi)
	spin_axis = Vector3(randf_range(-1, 1), randf_range(-0.3, 0.3), randf_range(-1, 1)).normalized()
	spin_speed = randf_range(10.0, 16.0)
	# Dust billowing out behind it: small and dense where it leaves the rock, spreading and fading as it hangs in the air.
	dust_trail = Effects.make(170, 1.0, 0.75, false,
		[Color(0.62, 0.55, 0.45, 0.0), Color(0.62, 0.55, 0.45, 0.5), Color(0.66, 0.6, 0.5, 0.25), Color(0.7, 0.64, 0.55, 0.0)],
		[0.35, 0.8, 1.4, 1.9])
	# Torn, lit wisps like the rest of the game's dust (effects.gd), not round puffs.
	(dust_trail.mesh as QuadMesh).material = Effects.wisp_material(Color(1, 1, 1, 1), 1.0, 0.06, 0.3, Vector2(0.15, 0.9))
	dust_trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	dust_trail.emission_sphere_radius = 0.12
	dust_trail.direction = Vector3.UP
	dust_trail.spread = 180.0
	dust_trail.initial_velocity_min = 0.3
	dust_trail.initial_velocity_max = 1.2
	dust_trail.damping_min = 1.5
	dust_trail.damping_max = 3.0
	dust_trail.gravity = Vector3(0, 0.25, 0)
	dust_trail.angle_min = 0.0
	dust_trail.angle_max = 360.0
	dust_trail.emitting = false
	add_child(dust_trail)
	# Grit shaken off as it flies, falling away below its path.
	grit = Effects.make(24, 0.6, 0.09, false, [Color(0.35, 0.31, 0.27, 1.0), Color(0.35, 0.31, 0.27, 0.0)], [1.0, 0.6])
	grit.direction = Vector3.DOWN
	grit.spread = 60.0
	grit.initial_velocity_min = 0.5
	grit.initial_velocity_max = 2.0
	grit.gravity = Vector3(0, -14.0, 0)
	grit.emitting = false
	add_child(grit)
	# The motion streak.
	if streak_mat == null:
		streak_mat = ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = STREAK_SHADER
		streak_mat.shader = sh
	streak_mesh = ImmediateMesh.new()
	streak = MeshInstance3D.new()
	streak.mesh = streak_mesh
	streak.material_override = streak_mat
	streak.top_level = true
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	streak.extra_cull_margin = 50.0
	add_child(streak)

const STREAK_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
void fragment() {
	// UV.x: 0 at the rock, 1 at the tail; UV.y across. Brightest at the rock, soft at the edges.
	float a = (1.0 - UV.x) * (1.0 - UV.x) * (1.0 - abs(UV.y * 2.0 - 1.0));
	ALBEDO = vec3(0.85, 0.8, 0.72);
	ALPHA = a * COLOR.a * 0.4;
}
"""

const STREAK_TIME := 0.14      # how far back the motion streak reaches, in seconds of flight

# The streak: a ribbon through where the rock was a moment ago, turned to face the camera and tapering away.
func _process(delta: float) -> void:
	if streak_mesh == null:
		return
	streak_mesh.clear_surfaces()
	for h: Array in history:
		h[1] += delta
	while not history.is_empty() and float(history[0][1]) > STREAK_TIME:
		history.pop_front()
	if resting or history.size() < 2:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var pts: Array = history.duplicate()
	pts.append([global_position, 0.0])
	streak_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := pts.size()
	var fade := clampf(velocity.length() / 12.0, 0.0, 1.0)
	for i in range(n - 1, -1, -1):
		var p: Vector3 = pts[i][0]
		var nxt: Vector3 = pts[maxi(i - 1, 0)][0]
		var prv: Vector3 = pts[mini(i + 1, n - 1)][0]
		var dir := (prv - nxt)
		if dir.length() < 0.0001:
			dir = velocity
		var side := dir.cross(cam.global_position - p).normalized()
		var k := float(pts[i][1]) / STREAK_TIME     # 0 at the rock, 1 at the tail
		var w := 0.2 * (1.0 - k * 0.7)
		streak_mesh.surface_set_color(Color(1, 1, 1, fade))
		streak_mesh.surface_set_uv(Vector2(k, 0.0))
		streak_mesh.surface_add_vertex(p - side * w)
		streak_mesh.surface_set_color(Color(1, 1, 1, fade))
		streak_mesh.surface_set_uv(Vector2(k, 1.0))
		streak_mesh.surface_add_vertex(p + side * w)
	streak_mesh.surface_end()

# True when it is resting and a soldier may take it.
func can_collect() -> bool:
	return resting and age > PICKUP_DELAY

func _surface_normal(p: Vector3) -> Vector3:
	var e := 0.4
	var n := Vector3(
		world.sample_density(p - Vector3(e, 0, 0)) - world.sample_density(p + Vector3(e, 0, 0)),
		world.sample_density(p - Vector3(0, e, 0)) - world.sample_density(p + Vector3(0, e, 0)),
		world.sample_density(p - Vector3(0, 0, e)) - world.sample_density(p + Vector3(0, 0, e)))
	if n.length() < 0.001:
		return Vector3.UP
	return n.normalized()

func _physics_process(delta: float) -> void:
	age += delta
	if resting:
		rest_time += delta
		if rest_time > REST_LIFE:
			queue_free()
			return
		# If the ground under it is dug away, it falls again.
		check_timer -= delta
		if check_timer <= 0.0:
			check_timer = 0.3
			if world != null and world.sample_density(global_position + Vector3(0, -0.3, 0)) <= 0.0:
				resting = false
				launched = true   # falling again, no throw puff
				Registry.remove(self, "rocks")
				velocity = Vector3.ZERO
		return

	if not launched:
		launched = true
		# A puff of dust where it leaves your hands, blown forward with it.
		Effects.dust(get_parent(), global_position, 0.6, Color(0.62, 0.55, 0.45))
		dust_trail.emitting = true
		grit.emitting = true
	history.append([global_position, 0.0])
	var steps := 2
	var dt := delta / float(steps)
	for i in steps:
		velocity.y -= GRAVITY * dt
		var next := global_position + velocity * dt
		if not hit_something:
			for c in Registry.of("creatures"):
				var cr := c as Creature
				if cr == null or not cr.active:
					continue
				var reach := HIT_RADIUS + (3.5 if cr is TermiteQueen else 0.0)
				if (cr.global_position + Vector3(0, 0.6, 0)).distance_to(next) < reach:
					if is_instance_valid(thrower):
						thrower.damage_creature(cr, damage)
					else:
						cr.take_damage(damage)
					Effects.impact(get_parent(), cr.global_position + Vector3(0, 0.5, 0), 0.6, Color(0.55, 0.5, 0.45))
					hit_something = true
					# It knocks off the target and drops.
					velocity = -velocity * 0.15 + Vector3(0, 3.0, 0)
					next = global_position + velocity * dt
					break
		if world != null and world.sample_density(next) > 0.0:
			var n := _surface_normal(next)
			var along := velocity.dot(n)
			if along < -6.0:
				Effects.impact(get_parent(), global_position, clampf(-along / 18.0, 0.3, 0.8))
			if along < 0.0:
				velocity -= (1.0 + BOUNCE) * along * n
			var sideways := velocity - n * velocity.dot(n)
			velocity = n * velocity.dot(n) + sideways * FRICTION
			if velocity.length() < REST_SPEED:
				resting = true
				dust_trail.emitting = false
				grit.emitting = false
				history.clear()
				velocity = Vector3.ZERO
				rest_time = 0.0
				Registry.add(self, "rocks")
				return
			continue   # stay where we were this step; we bounce next step
		global_position = next
	# Tumbles end over end as it flies, slowing after it hits something.
	var mi_spin := spin_speed * (0.4 if hit_something else 1.0)
	for ch in get_children():
		if ch is MeshInstance3D and ch != streak:
			(ch as Node3D).rotate(spin_axis, mi_spin * delta)

