class_name Ant
extends CharacterBody3D

signal deposit_requested
signal died
signal respawned   # after respawn() has moved you (main.gd covers the land with the loading screen if it is not built)
signal plate_broke   # a shell plate wore out and fell off

const BODY_SCALE := 0.65     # overall ant size. Lower = smaller ant (1.0 was the old size)
const SPEED := 6.0
const JUMP_SPEED := 7.0
const GRAVITY := 20.0
const STICK_FORCE := 3.0     # constant push into the surface we're walking on
const TURN_RATE := 4.0       # how fast "up" swings to a new surface
const CAMERA_FOLLOW := 5.0   # how quickly the camera catches up (lower = floatier)
const TELEPORT_JUMP := 4.0    # farther than this between physics steps is a teleport, not movement
const CAMERA_HEIGHT := 2.4 * BODY_SCALE   # how high the camera sits above the ant
const CAMERA_DISTANCE := 6.5 * BODY_SCALE # how far behind the ant it sits
const SENSITIVITY := 0.0015  # mouse look speed
const MOUSE_SMOOTH := 12.0   # how fast mouse movement is applied (lower = softer)
const A_D_TURNS := true      # true: A and D steer the ant. false: they strafe sideways.
const LOCK_BODY_FACE_RATE := 12.0   # how quickly the body swings to face where it is walking while locked on
const KEY_TURN_SPEED := 3.4  # radians per second when steering with A and D (a real ant pivots quickly)
const CAPACITY := 50         # max of each resource type
const PICKUP_RANGE := 1.6    # how close you must be to absorb a pickup
const SOIL_CAPACITY := 150.0 # how much soil you can carry
const WATER_CAPACITY := 100.0 # how much water you can carry
const SOIL_SLOW := 0.25      # slowdown at a full soil load
const WATER_SLOW := 0.15     # slowdown at a full water load
const LOAD_SLOWS_ANT := false # false: carrying things never slows you down
const SHOW_LOAD := false       # false: no bulge on the ant's back when carrying resources
const MAX_HEALTH := 100.0
# Dash: press Ctrl. Moving forward (or standing still) dashes at what is ahead and hurts what you hit.
# Holding A, D or S dashes sideways or back instead, and you cannot be hurt for a moment.
const DASH_KEY := KEY_CTRL
const DASH_SPEED := 32.0        # the peak speed of a dash
const DASH_TIME := 0.24
const DASH_RAMP := 0.15         # the first part of the dash eases up to full speed...
const DASH_HOLD := 0.25         # ...stays at full speed until here, then eases into normal movement
const DASH_COOLDOWN := 1.0
const DASH_COST := 20.0         # energy
const DASH_DAMAGE := 20.0       # forward dash damage for a worker. Soldiers multiply it (dash_dmg)
const DASH_HIT_RADIUS := 2.2
const EVADE_TIME := 0.45        # invulnerable this long after a side or back dash
# Dash follow-through, on the body you see (the ant itself still stops where the dash ends): as a dash brakes, its feet
# stay planted while the body runs on a little over them and springs back, tipping toward where it was going, and
# swivels to the side and back, so a dash ends like a skid instead of a sudden halt. Each is a damped spring, pushed
# while the dash brakes: the run-on and the swivel each overshoot their rest once, about a third as far, then settle.
# The legs bend to reach their feet (AntModel.sway), so the run-on stays within their reach.
const OVERSHOOT := 3.5          # push that carries the body on over its feet (about 0.09 model units at most)
const OVERSHOOT_FREQ := 18.0    # how quickly it springs back (radians a second)
const OVERSHOOT_DAMP := 0.32    # how quickly it settles (1 would be no overshoot at all)
const OVERSHOOT_LEAN := 1.2     # how far the body tips for each model unit it runs on (radians)
const SWIVEL := 8.0             # push that swings the body round to the side (about 18 degrees at most)
const SWIVEL_FREQ := 14.0       # a little slower than the run-on, so the swivel peaks just after the stop
const SWIVEL_DAMP := 0.3
# Jumping: Space crouches the body you see over its planted feet for JUMP_WINDUP, then the ant springs off the ground
# over straight legs, which draw up as it rises into nearly their standing stance at the top (AntModel.air_foot). Coming down it lands as its feet reach the ground (LAND_REACH), and the body sinks over its feet,
# deeper the harder it lands, then rises back to rest with a small overshoot. Both crouches tip the body a little nose
# up, which loads the gaster and keeps a soldier's big, low head clear of the ground. A loss of grip shorter than
# LAND_AFTER, as over bumpy ground, still finds the ground from further, so you do not fall off.
const JUMP_WINDUP := 0.1        # seconds of crouch before a jump leaves the ground (0: jump at once, no crouch)
const CROUCH_DEPTH := 0.075     # how low the body sinks before a jump (model units: it stands about 0.2 up)
const CROUCH_MAX := 0.09        # however hard you land, it sinks no further than this
const LAND_GIVE := 0.25         # push down on the body for each unit of landing speed (a plain jump sinks it about 0.06)
const CROUCH_FREQ := 16.0       # how quickly the body springs back up (radians a second)
const CROUCH_DAMP := 0.5        # how quickly it settles (it rises past its rest once, a little)
const WINDUP_FREQ := 30.0       # how quickly it sinks into a jump's crouch
const WINDUP_DAMP := 0.7
const CROUCH_TIP := 0.5         # nose-up tilt for each model unit the body sinks (radians)
const LAND_REACH := 0.1         # coming down, you land when your feet are this close to the ground...
const LAND_AFTER := 0.1         # ...once you have been in the air this long (seconds)
const ROCK_SLOW := 0.12        # slowdown when carrying a full load of rocks
const ROCK_CAP := 12          # soldiers can carry this many rocks
const WORKER_ROCK_CAP := 3    # workers can make and carry a few, so they are not defenseless
# A soldier carries only a little: enough to found a queen, build a campfire, make a leaf umbrella and light
# fires with resin. Anything not listed here a soldier cannot carry at all (workers carry CAPACITY of each).
const SOLDIER_CARRY := {"sugar": 30, "fiber": 30, "pebble": 10, "silk": 10, "resin": 10, "scent": 10}
var carry_max := 30            # how much of each resource you can carry. Rises from 30 to 70 as you level up (upgrades.gd)
# Your ant's level (upgrades.gd). A level 1 ant starts weaker than the class's own stats and grows past them.
var grow_level := 0            # 0 for level 1, 4 for level 5
var soil_k := 1.0              # how much soil you can carry
var speed_k := 0.85            # walking and sprinting speed
var energy_max := 80.0         # sprint energy
var acid_dmg_k := 0.7          # acid spray damage
var acid_range_k := 0.85       # acid spray reach
var acid_max := 70.0           # acid you can hold
var health_k := 0.75           # most health
var regen := 0.5               # health a second while the queen looks after you
# Classes. You change class by pressing E next to your queen.
const ROLE_NAMES := ["Worker", "Soldier"]
const ROLES := [
	# Worker: quickest, carries a lot, normal acid spray.
	{"speed": 1.2, "health": 100.0, "spray_range": 1.0, "spray_dmg": 1.0, "carry": 1.6, "soil": 1.5, "water": 1.5, "pickup": 1.6, "dig_max": 3.5, "dash_dmg": 1.0},
	# Soldier: normal speed, tough, a powerful long acid spray. Carries soil, water and a small pack (SOLDIER_CARRY).
	{"speed": 1.0, "health": 160.0, "spray_range": 2.6, "spray_dmg": 1.3, "carry": 0.0, "soil": 1.0, "water": 1.0, "pickup": 1.0, "dig_max": 2.5, "dash_dmg": 2.25},
]
const ARMOR_MAX := 3            # pearl shell plates you can wear
const ARMOR_REDUCTION := 0.12   # damage each plate takes off every hit
const PLATE_LIFE := 60.0        # damage a plate can take before it cracks and falls off (the outermost plate wears first)
const WADE_SLOW := 0.6       # walking speed in water, as a fraction of normal
const SWIM_SPEED := 3.6      # swimming speed
const FLOAT_DEPTH := 0.35    # how far under the surface the body rests when you just float
const ACID_MAX := 100.0
const HEALTH_REGEN := 0.5    # health gained per second, but only while the colony has a queen
const REGEN_CAP := 60.0      # the queen only heals you up to here. Above it you must eat sugar.
const EAT_COST := 3          # sugar one meal takes (press T)
const SUGAR_HEAL := 15.0     # health from one meal
const NO_QUEEN_RESPAWN_HEALTH := 30.0
# Hunger. Fullness runs from full to empty over one day (Main.DAY_LENGTH). Hungry (below HUNGRY_AT)
# the queen stops healing you; empty, you starve and lose health until you eat. Sugar fills you up.
const FULL_MAX := 100.0
const HUNGRY_AT := 25.0
const STARVE_EVERY := 4.0     # seconds between each point of health lost while starving
const STARVE_DAMAGE := 1.0
const SUGAR_FILL := 35.0      # fullness from one meal
const EFFORT_HUNGER := 1.5    # sprinting or dashing burns food this many times faster
const RESPAWN_FULL := 50.0
const SPRINT_MULT := 1.7     # sprint speed compared with walking
const ENERGY_MAX := 100.0
const SPRINT_DRAIN := 25.0   # energy used per second while sprinting (4 seconds from full)
const ENERGY_REGEN := 12.0   # energy gained per second when not sprinting
const RECOVER_AT := 35.0     # after running out, you cannot sprint until energy reaches this

var rig: Node3D              # camera mount that follows the ant smoothly
var pivot: Node3D            # camera pitch (up and down)
var camera: Camera3D
var cam_arm: SpringArm3D     # holds the camera behind the pivot; keep_camera_in_open sets how long it is
var cam_len := 0.0          # the arm length last frame, eased back out after a wall
var attached := false        # true while stuck to a surface
var detach_timer := 0.0      # after a jump, ignore surfaces briefly
var look_yaw := 0.0          # mouse turning waiting to be applied
var look_pitch := 0.0        # mouse tilting waiting to be applied
var key_turn := 0.0          # current A/D turning speed
var spawn_point := Vector3(0, 70, 0)   # where you respawn (the queen, once placed)
var pick_spawn: Callable   # (where you fell) -> where to wake up: the queen or the nearest outpost (outposts.gd)
var health := MAX_HEALTH
var fullness := FULL_MAX       # how fed you are (see Hunger above)
var starve_clock := 0.0
var starved := false           # the last death was hunger (for the message when you wake)
# Dying: when your health runs out you do not vanish at once. The ant staggers, keels over onto its back and curls its
# legs in (ant_model.gd animate_death) while the camera eases in on it; then you wake (respawn) and the death screen
# comes up over that last picture. Nothing can hurt you, and you cannot move, while it plays.
const DEATH_TIME := 1.9
var dying := -1.0              # seconds into dying, or -1 while alive
var role := 0                  # 0 = worker, 1 = soldier
var max_health := MAX_HEALTH
var rocks := 0                 # soldiers make these from soil and throw them
enum Ammo { ROCK, ACID_BOMB }
const ACID_PER_BOMB := 12.5
var acid_bombs := 0
var selected_ammo: Ammo = Ammo.ROCK
var eat_cd := 0.0
var eating := 0.0            # seconds of chewing left; 0 when not eating
var eat_last_health := 0.0   # used to notice that you were hurt mid-meal
const EAT_TIME := 1.6        # how long one meal takes to eat
const EAT_MOVE := 0.3        # walking speed while eating, as a fraction of normal
var dash_time := 0.0           # time left in the current dash
var dash_cd := 0.0
var dash_vec := Vector3.ZERO
var dash_forward := false
var dash_side := 0.0 # signed side at takeoff, independent of turns during the dodge
var dash_hit: Array = []       # creatures already hit by this dash
var dash_swivel := 1.0         # which way this dash swivels the body: 1 left, -1 right
var run_on := Vector3.ZERO     # how far the body has run on over its feet, in model space (see OVERSHOOT)
var run_on_vel := Vector3.ZERO
var swivel := 0.0              # how far the body has swivelled round from the ant's heading (see SWIVEL)
var swivel_vel := 0.0
var last_eased := 1.0          # how far the dash had eased off last frame (dash_eased)
var jump_windup := 0.0         # seconds left of the crouch before a jump (JUMP_WINDUP)
var crouch := 0.0              # how far the body has sunk over its feet, in model units (see JUMP_WINDUP)
var crouch_vel := 0.0
var land_impact := 0.0         # how fast you came down on your last landing, until the body takes it (update_crouch)
var air_time := 0.0            # seconds since you last stood on something
var air_vel := Vector3.ZERO    # your velocity in the air last tick, before you hit anything
var ground_pos := Vector3.ZERO # where you last stood, for how high a jump has taken you (update_model)
var swayed := false            # the body was left swayed off its rest (sway_body)
var invuln := 0.0              # no damage while above zero
var sand_pull := Vector3.ZERO
var dash_key_down := false
signal dashed(forward: bool)
signal dash_hit_creature(c: Node)
signal attack_landed(defeated: bool)
signal damage_from(direction: Vector3)
signal leech_on(count: int)   # a leech latched on in the swamp's water (main.gd says so)
var body_mat: StandardMaterial3D
var thorax_mat: StandardMaterial3D   # the thorax has its own material so it can turn to metal when shell armor is worn
var sleeve_mat: StandardMaterial3D   # the middle of each leg (femur and tibia), armoured like sleeves
var soldier_parts: Node3D
var terrain_speed := 1.0       # set by the biome: cold and mud slow the ant
# The swamp's water: you swim slowly in it, and leeches latch on while you are in it (up to LEECH_MAX), each draining
# LEECH_DPS until you eat sugar, which gets them off (update_eating). The swamp is open water through and through
# (terrain.gd swamp_flood): the leaf boat is the way across it (rafting.gd).
const SWAMP_SWIM := 0.4
const LEECH_EVERY := 3.0       # seconds in the water between chances of a leech
const LEECH_CHANCE := 0.4
const LEECH_MAX := 3
const LEECH_DPS := 1.2
const LEECH_LIFE := 20.0       # a leech left alone drops off, full, after this long
var leech_age := 0.0
var in_swamp := false          # set by the biome (atmosphere.gd)
var leeches := 0
var leech_roll := LEECH_EVERY
var leech_tick := 1.0
var leech_meshes: Array[MeshInstance3D] = []
var trail_boost := 1.0         # set by your pheromone trail: walking a trail is faster (pheromone.gd)
# Momentum: speed you build up carries on. Landing from a launch or glide, coming out of a forward
# dash, sprint-hopping and running downhill all add speed on top of your walk or sprint; it bleeds
# away over a second or two, faster uphill or when you let go of W. In the air you keep your speed
# and only steer, so a sprint, a jump and a wall climb flow into each other.
const MOMENTUM_MAX := 12.0      # most extra speed you can carry
const MOMENTUM_DECAY := 4.0     # extra speed lost per second while you keep running forward
const MOMENTUM_STOP := 12.0     # ...and while you are not pressing forward (a short skid)
const MOMENTUM_EASE := 4.0      # below this much extra speed the loss tapers off, so you ease down into your run
const LAND_KEEP := 0.9          # share of your air speed kept when you land
const HOP_BONUS := 1.5          # extra speed for each sprint-jump, while you have less than HOP_CAP
const HOP_CAP := 6.0
const DASH_CARRY := 3.0         # extra speed you keep coming out of a forward dash
const SLOPE_GAIN := 12.0        # speed gained per second running straight down (scaled by the slope)
const SLOPE_LOSS := 10.0        # speed lost per second running straight up a wall
const AIR_TURN := 2.5           # how quickly you can steer a fast jump in the air
var momentum := 0.0
var mom_dir := Vector3.ZERO     # the way the momentum is carrying you
var air_speed := 0.0            # how fast you were moving sideways in the air, for the landing
var flung := false             # true while flying through the air from a spring grass blade (spring_grass.gd)
var seeds := 0                 # dandelion seeds carried, for gliding (travel.gd)
var riding: Node3D = null      # the leaf raft you are sitting on: it moves you, not your legs (rafting.gd)
var current := Vector3.ZERO    # a river's flow, pushing you while you swim (rafting.gd)
var sprint_cost_mult := 1.0    # set by the biome: heat drains sprint energy faster
var has_queen := false   # set by main every frame
var water_surface: Callable   # (position) -> water level there, or a very low number if not in water. Set by main.
var movement_ready: Callable   # (from, to) -> whether streamed terrain and water permit this step
var swimming := false
var armor := 0               # pearl shell plates worn (crafted from shells)
var armor_wear := 0.0        # damage the outermost plate has taken so far (it breaks at PLATE_LIFE)
var acid := ACID_MAX          # fuel for the acid spray
var acid_locked := false      # true after running dry, until it refills a bit
var energy := ENERGY_MAX      # sprint energy
var exhausted := false       # true after running out, until energy recovers
var sprinting := false
var umbrella_open := false     # holding the leaf umbrella over your head (managers/umbrella.gd): slow, no sprint or dash
var umbrella_wear := 0.0       # how much of its rain life the umbrella has used (saved)
var umbrella_age := 0.0        # seconds since it was made: it wilts after a while (saved)
var hidden := false          # standing quietly inside a bush (see hiding.gd): creatures that are not close cannot see you
var disguise := 0.0          # seconds left of termite scent: termites take you for one of their own (mound_raid.gd)
const LOCK_BREAKAWAY := 99.0   # the lock always holds the enemy in sight (lower this, in radians, to let it release when you turn far away)
const LOCK_TURN_RATE := 10.0   # how firmly the camera follows the enemy (lower = looser)
var cam_yaw := 0.0             # how far the camera is turned from the body's facing while locked on
var lock_engaged := false      # true while the lock is actually steering the camera
# The lock is soft: the mouse still moves the camera, as an offset from the enemy, so you can look down to dig
# or aim a throw. Let the mouse rest (and stop digging) and the camera eases back onto the enemy.
const LOCK_FREE_YAW := 1.4     # how far (radians) the mouse can pull the view off the enemy, each side
const LOCK_RETURN_AFTER := 0.9 # seconds of a still mouse before the view drifts back
const LOCK_RETURN_RATE := 2.5
var lock_off_yaw := 0.0
var lock_off_pitch := 0.0
var mouse_still := 0.0
var lock_target: Creature      # the enemy you are locked on to (see targeting.gd): the camera keeps it in sight
var focus_node: Node3D        # a boss move makes the camera swing to look at this for a moment
var focus_time := 0.0
var webbed_time := 0.0          # stuck in web (a boss spider's shot): cannot walk, jump or dash
var web_cocoon: MeshInstance3D
# Wriggling free: every fresh press of W, A, S, D or Space tears some of the web, so mashing gets you out
# in a second or two instead of the full time. Once free, new web will not stick for a moment, so a spider
# cannot keep you tied up with shot after shot.
const WIGGLE_CUT := 0.4        # seconds of web torn per key press
const WEB_GRACE := 1.5         # seconds after breaking free when web cannot stick
const WIGGLE_KEYS := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE]
var web_grace := 0.0
var glued := false             # the hold is a sundew's glue, not a web: no cocoon (sundew.gd)
var wiggle := 0.0              # the cocoon shakes as you struggle (fades fast)
var controls_locked := false   # true while a menu is open: no walking, jumping, or depositing
var look_locked := false       # true while the hotbar ring is open: the mouse picks a slot instead of looking
var inventory := {"sugar": 0, "pebble": 0, "fiber": 0, "glow": 0, "silk": 0, "resin": 0, "crystal": 0, "relic": 0, "shell": 0,
	"berry": 0, "petal": 0, "ochre": 0, "woad": 0, "chalk": 0, "charcoal": 0, "henna": 0,   # those seven are dye pigments
	"ash": 0,    # wood ash from burnt-out fires, which feeds a garden bed (farm.gd)
	"scent": 0}  # termite scent from termite workers, to pass as one of them in a mound (mound_raid.gd)
var soil := 0.0              # filled by digging
var water := 0.0             # filled by drinking at pools
var poison_time := 0.0        # seconds of poison left. Eating sugar cures it.
var poison_dps := 0.0
var poison_tick := 0.0

# Visual model
var model: AntModel          # the body, legs and their animation: see ant_model.gd
var self_light: OmniLight3D
var legs := []               # each entry: {"node": Node3D, "phase": float}
var walk_phase := 0.0
var load_bulge: MeshInstance3D
var load_mat: StandardMaterial3D

func _ready() -> void:
	# Resolve dodge input before enemy attacks on the same physics tick.
	process_physics_priority = -1
	# A sphere rotates cleanly around corners, unlike a long capsule.
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.4 * BODY_SCALE
	shape.shape = sphere
	shape.position = Vector3(0, 0.4 * BODY_SCALE, 0)
	add_child(shape)

	build_model()

	# The ant moves in physics steps (30 a second) and is drawn smoothly between them (main.gd).
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	# Camera rig: ignores the ant's rotation, and eases toward it each frame. It is moved every frame itself, so it is
	# not smoothed again; it follows where the ant is drawn, not where its last physics step left it.
	rig = Node3D.new()
	rig.top_level = true
	rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(rig)

	pivot = Node3D.new()
	pivot.position = Vector3(0, CAMERA_HEIGHT, 0)
	pivot.rotation.x = -0.3  # start looking slightly down
	rig.add_child(pivot)

	# Spring arm so the camera never goes inside terrain.
	var arm := SpringArm3D.new()
	cam_arm = arm
	arm.spring_length = CAMERA_DISTANCE
	arm.margin = 0.5
	var arm_shape := SphereShape3D.new()   # a fat probe, so the camera keeps clear of walls instead of poking through them
	arm_shape.radius = 0.45
	arm.shape = arm_shape
	arm.add_excluded_object(get_rid())
	pivot.add_child(arm)

	camera = Camera3D.new()
	camera.near = 0.05
	arm.add_child(camera)
	camera.make_current()

	floor_max_angle = deg_to_rad(60.0)
	floor_snap_length = 0.5
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# ---------- Model ----------

func build_model() -> void:
	model = AntModel.new()
	model.position = Vector3(0, 0.4 * BODY_SCALE, 0)
	model.scale = Vector3.ONE * BODY_SCALE
	add_child(model)   # builds itself in _ready, so its materials exist from here on

	# A short-range highlight from one shoulder. Atmosphere tunes this same
	# light at dusk, in the rain and underground.
	self_light = OmniLight3D.new()
	self_light.light_color = Color(0.82, 0.87, 1.0)
	self_light.light_energy = 0.12
	self_light.omni_range = 2.2
	self_light.omni_attenuation = 2.0
	self_light.shadow_enabled = false
	self_light.position = Vector3(-0.48, 1.02, -0.22)
	add_child(self_light)

	# The body: a dark brown carpenter-ant worker with jointed legs that step by inverse kinematics.
	body_mat = model.body_mat
	thorax_mat = model.thorax_mat
	sleeve_mat = model.sleeve_mat

	# The load carried on the abdomen. Grows with how full your inventory is.
	load_mat = StandardMaterial3D.new()
	load_mat.roughness = 0.6
	load_bulge = MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.3
	lm.height = 0.6
	lm.radial_segments = 12
	lm.rings = 6
	load_bulge.mesh = lm
	load_bulge.material_override = load_mat
	load_bulge.position = Vector3(0, 0.27, 0.62)
	load_bulge.visible = false
	model.add_child(load_bulge)

	# Soldier gear node, kept for anything that toggles it. Empty.
	soldier_parts = Node3D.new()
	soldier_parts.visible = false
	model.add_child(soldier_parts)
	# (The soldier's bigger head and jaws are part of the model: see AntModel.set_soldier.)

func _blob(mat: StandardMaterial3D, radius: float, squash: Vector3, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 16
	m.rings = 8
	mi.mesh = m
	mi.material_override = mat
	mi.scale = squash
	mi.position = pos
	model.add_child(mi)

# ---------- Seeing the ant through trees and bushes ----------
# A glowing silhouette of the ant is drawn over the ant's own meshes, but only on the pixels where
# something nearer (a bush, a tree, a rock) is in front of it. The shader compares the scene depth
# with the ant's depth for every pixel, so there is no guessing about what blocks the view.
const XRAY_SHADER := """
shader_type spatial;
render_mode unshaded, depth_test_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 tint : source_color = vec4(1.0, 0.82, 0.45, 0.6);
uniform float margin = 0.8;

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).x;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= view.w;
	float scene_depth = -view.z;
	// Visible normally unless something closer than the ant (by more than the ant's own thickness) is in front.
	if (scene_depth > -VERTEX.z - margin) {
		discard;
	}
	ALBEDO = tint.rgb;
	ALPHA = tint.a;
}
"""
var xray_mat: ShaderMaterial

func update_xray(_delta: float) -> void:
	if xray_mat != null or model == null:
		return
	var shader := Shader.new()
	shader.code = XRAY_SHADER
	xray_mat = ShaderMaterial.new()
	xray_mat.shader = shader
	xray_mat.render_priority = 20
	set_xray(model, xray_mat)

# The antennae reach toward the nearest thing close ahead: a creature, a pickup, a find (dew drop, crumb...).
const SNIFF_RANGE := 3.5
var sniff_timer := 0.0

func update_sniff(delta: float) -> void:
	sniff_timer -= delta
	if sniff_timer > 0.0 or model == null:
		return
	sniff_timer = 0.25
	var at := global_position
	var fwd := -global_transform.basis.z
	var best: Node3D = null
	var best_d := SNIFF_RANGE
	var near: Array = Registry.nearby("creatures", at, SNIFF_RANGE)
	near.append_array(Registry.of("pickups"))
	near.append_array(Registry.of("finds"))
	for n in near:
		var n3 := n as Node3D
		if n3 == null or not is_instance_valid(n3) or n3 == self or not n3.is_inside_tree() or not n3.visible:
			continue
		var off := n3.global_position - at
		var d := off.length()
		if d < best_d and d > 0.2 and off.normalized().dot(fwd) > -0.1:
			best = n3
			best_d = d
	model.sniff_on = best != null and not dying
	if best != null:
		model.sniff_target = best.global_position + global_transform.basis.y * 0.25

func set_xray(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_overlay = mat
	for child in node.get_children():
		set_xray(child, mat)

func update_model(delta: float) -> void:
	update_sniff(delta)
	update_follow_through(delta)
	update_crouch(delta)
	ground_pose(delta)
	sway_body()
	# The legs step at the speed the ant really moves: forward, backward, or turning on the spot.
	var forward_speed := velocity.dot(-global_transform.basis.z) / SPEED
	var ground_speed := (velocity - global_transform.basis.y * velocity.dot(global_transform.basis.y)).length() / SPEED
	var signed := signf(forward_speed) * minf(ground_speed, 1.8) if absf(forward_speed) > 0.05 else ground_speed
	if dash_time > 0.0:
		var stepping := 1.0 - dash_eased()
		signed *= stepping * stepping   # as a dash brakes, the feet soon stop stepping and dig in: the body skids on over them
	# In the air the legs follow the jump: how fast you still rise, and how far you have come up (AntModel.air_foot).
	var up := global_transform.basis.y
	var rise: float = velocity.dot(up) / JUMP_SPEED
	var lift: float = maxf(0.0, (global_position - ground_pos).dot(up)) / model.scale.y
	model.dodge_side = dash_side if dash_time > 0.0 and attached and not swimming else 0.0
	model.dodge_phase = dash_phase()
	model.animate(delta, signed, key_turn, attached, swimming, rise, lift)

	# Show the load, sized by how full the inventory is, tinted by the main resource.
	var total := 0
	var best_kind := ""
	var best_count := 0
	for k in inventory:
		total += inventory[k]
		if inventory[k] > best_count:
			best_count = inventory[k]
			best_kind = k
	load_bulge.visible = SHOW_LOAD and total > 0
	if SHOW_LOAD and total > 0:
		var frac := clampf(float(total) / maxf(1.0, carry_cap("sugar") * inventory.size()), 0.0, 1.0)
		load_bulge.scale = Vector3.ONE * (0.4 + 1.3 * pow(frac, 0.7))
		load_mat.albedo_color = Pickup.KINDS[best_kind]["color"]

func dash_phase() -> float:
	return clampf(1.0 - dash_time / DASH_TIME, 0.0, 1.0)

# Share the braking curve between movement and the visible skid. On a dodge,
# leave a short weight transfer before takeoff and flatten the last few frames.
func dash_eased() -> float:
	var p := dash_phase()
	if dash_side != 0.0:
		# A little more time at speed pays back the planted first step.
		# The remaining speed falls to zero cubically for a soft handoff.
		var t := clampf((p - 0.34) / 0.66, 0.0, 1.0)
		return clampf(t * t * t * t * (15.0 + t * (10.0 * t - 24.0)), 0.0, 1.0)
	return smoothstep(DASH_HOLD, 1.0, p)

# The dash's follow-through (see OVERSHOOT): each bit of speed the dash loses as it eases off kicks the springs, so
# they get the same push in total at any frame rate (sway_body shows them).
func update_follow_through(delta: float) -> void:
	var eased := dash_eased()
	var kick := maxf(0.0, eased - last_eased)
	last_eased = eased
	if kick > 0.0:
		var along := basis.inverse() * dash_vec
		along.y = 0.0   # on the way the dash was going, along the ground
		run_on_vel += along.normalized() * OVERSHOOT * kick
		swivel_vel += dash_swivel * SWIVEL * kick
	if run_on == Vector3.ZERO and run_on_vel == Vector3.ZERO and swivel == 0.0 and swivel_vel == 0.0:
		return   # at rest
	var steps := maxi(1, ceili(delta / 0.004))   # short steps, so the springs behave the same at any frame rate
	var h := delta / float(steps)
	for i in steps:
		run_on_vel -= (run_on * OVERSHOOT_FREQ * OVERSHOOT_FREQ + run_on_vel * 2.0 * OVERSHOOT_DAMP * OVERSHOOT_FREQ) * h
		run_on += run_on_vel * h
		swivel_vel -= (swivel * SWIVEL_FREQ * SWIVEL_FREQ + swivel_vel * 2.0 * SWIVEL_DAMP * SWIVEL_FREQ) * h
		swivel += swivel_vel * h
	if kick <= 0.0 and run_on.length() + run_on_vel.length() * 0.05 < 0.0005 and absf(swivel) + absf(swivel_vel) * 0.05 < 0.0005:
		run_on = Vector3.ZERO   # settled
		run_on_vel = Vector3.ZERO
		swivel = 0.0
		swivel_vel = 0.0

# The jump's crouch (see JUMP_WINDUP), a damped spring: while a jump winds up it pulls the body down to CROUCH_DEPTH,
# otherwise back to rest, and a landing kicks it down by how fast you came down.
func update_crouch(delta: float) -> void:
	if land_impact > 0.0:
		crouch_vel += land_impact * LAND_GIVE
		land_impact = 0.0
	var winding := jump_windup > 0.0
	if not winding and crouch == 0.0 and crouch_vel == 0.0:
		return   # at rest
	var target := CROUCH_DEPTH if winding else 0.0
	var freq := WINDUP_FREQ if winding else CROUCH_FREQ
	var damp := WINDUP_DAMP if winding else CROUCH_DAMP
	var steps := maxi(1, ceili(delta / 0.004))
	var h := delta / float(steps)
	for i in steps:
		crouch_vel += ((target - crouch) * freq * freq - crouch_vel * 2.0 * damp * freq) * h
		crouch += crouch_vel * h
		if crouch > CROUCH_MAX:
			crouch = CROUCH_MAX   # bottomed out
			crouch_vel = minf(crouch_vel, 0.0)
	if not winding and absf(crouch) + absf(crouch_vel) * 0.05 < 0.0003:
		crouch = 0.0   # settled
		crouch_vel = 0.0

# Sways the body you see over its planted feet (AntModel.sway) by the dash's follow-through and the jump's crouch, and
# leaves it alone once both are at rest.
# ---------- The body over uneven ground ----------
# Your body turns to the surface under its middle (that is how you walk up walls and across ceilings), so a pebble or a
# root under you used to tip the whole ant at once, stiffly, about one axis. Now its body is posed by the ground under
# all its feet: four points round them (front, back, left, right) give the plane, and the body is turned (on its legs,
# which stay planted) from your up onto that plane and lifted to its height, easing in. Over a step you pitch up as
# your front feet climb and level out as your back feet follow. Only the look: how you move is unchanged.
const POSE_LEN := 0.5        # the footprint, front to back from the middle (world units)
const POSE_WID := 0.32       # and side to side
const POSE_RATE := 10.0
const POSE_MAX := 0.45       # never leans further than this off your up (radians)
var pose_turn := Vector3.ZERO   # pitch (x) and roll (z) of the body over its feet, eased
var pose_lift := 0.0            # model units

func ground_pose(delta: float) -> void:
	var want_turn := Vector3.ZERO
	var want_lift := 0.0
	if attached and not swimming and riding == null:
		var up := global_transform.basis.y.normalized()
		var fwd := -global_transform.basis.z.normalized()
		var side := global_transform.basis.x.normalized()
		var p := global_position
		var pts: Array = []
		for off: Vector3 in [fwd * POSE_LEN, -fwd * POSE_LEN, -side * POSE_WID, side * POSE_WID]:
			var hit := cast_ray(p + off + up * 0.45, p + off - up * 0.6)
			pts.append(null if hit.is_empty() or (hit["normal"] as Vector3).dot(up) < 0.2 else hit["position"])
		if pts[0] != null and pts[1] != null:
			# Pitch from front and back; roll from left and right when both found.
			var along: Vector3 = pts[0] - pts[1]
			var rise_f := along.dot(up)
			var pitch := atan2(rise_f, maxf(along.dot(fwd), 0.05))
			var roll := 0.0
			var mid: Vector3 = (pts[0] + pts[1]) * 0.5
			if pts[2] != null and pts[3] != null:
				var across: Vector3 = pts[3] - pts[2]
				roll = atan2(across.dot(up), maxf(across.dot(side), 0.05))
				mid = (pts[0] + pts[1] + pts[2] + pts[3]) * 0.25
			want_turn = Vector3(clampf(pitch, -POSE_MAX, POSE_MAX), 0.0, clampf(roll, -POSE_MAX, POSE_MAX))
			want_lift = clampf((mid - p).dot(up), -0.12, 0.3) / maxf(model.scale.y, 0.01)
	var k := minf(1.0, POSE_RATE * delta)
	pose_turn = pose_turn.lerp(want_turn, k)
	pose_lift = lerpf(pose_lift, want_lift, k)

func sway_body() -> void:
	var offset := run_on + Vector3(0.0, -crouch + pose_lift, 0.0)
	var turn := Vector3(run_on.z * OVERSHOOT_LEAN + crouch * CROUCH_TIP, swivel, -run_on.x * OVERSHOOT_LEAN) + pose_turn   # it tips the way it runs on
	if dash_side != 0.0 and dash_time > 0.0 and attached and not swimming:
		var p := dash_phase()
		var load := smoothstep(0.0, 0.09, p) * (1.0 - smoothstep(0.09, 0.26, p))
		var push := smoothstep(0.08, 0.28, p) * (1.0 - smoothstep(0.29, 0.65, p))
		var catch := smoothstep(0.54, 0.76, p) * (1.0 - smoothstep(0.76, 1.0, p))
		offset.x += dash_side * (0.105 * push - 0.032 * load)
		offset.y += 0.055 * push - 0.085 * load - 0.065 * catch
		turn.z += dash_side * (0.09 * load - 0.22 * push + 0.12 * catch)
	if offset == Vector3.ZERO and turn == Vector3.ZERO and not swayed:
		return
	model.sway(offset, turn)
	swayed = offset != Vector3.ZERO or turn != Vector3.ZERO

# ---------- Input and per-frame ----------

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not look_locked:
		# Queue the movement; _process applies it smoothly.
		look_yaw -= event.relative.x * SENSITIVITY * Settings.mouse_mult
		look_pitch -= event.relative.y * SENSITIVITY * Settings.mouse_mult * (-1.0 if Settings.invert_y else 1.0)
		mouse_still = 0.0
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E and not controls_locked:
		deposit_requested.emit()
	if event is InputEventKey and event.pressed and not event.echo and webbed_time > 0.0 and WIGGLE_KEYS.has(event.keycode):
		webbed_time -= WIGGLE_CUT
		wiggle = 1.0

func _process(delta: float) -> void:
	hunger(delta)
	var regen_cap := REGEN_CAP * max_health / MAX_HEALTH
	if has_queen and health < regen_cap and fullness > HUNGRY_AT:
		health = minf(regen_cap, health + regen * delta)   # the queen's care needs a fed ant
	# Apply a fraction of the queued mouse movement each frame, so looking is soft.
	var k := minf(1.0, MOUSE_SMOOTH * delta)
	var step_yaw := look_yaw * k
	var step_pitch := look_pitch * k
	look_yaw -= step_yaw
	look_pitch -= step_pitch
	mouse_still += delta
	var locked := lock_target != null and is_instance_valid(lock_target) and not controls_locked
	if locked:
		# Soft lock: the mouse moves the view off the enemy instead of turning the body.
		lock_off_yaw = clampf(lock_off_yaw + step_yaw, -LOCK_FREE_YAW, LOCK_FREE_YAW)
		lock_off_pitch = clampf(lock_off_pitch + step_pitch, -1.3, 1.0)
		var busy := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		if mouse_still > LOCK_RETURN_AFTER and not busy:
			var back := minf(1.0, LOCK_RETURN_RATE * delta)
			lock_off_yaw = lerpf(lock_off_yaw, 0.0, back)
			lock_off_pitch = lerpf(lock_off_pitch, 0.0, back)
	else:
		lock_off_yaw = 0.0
		lock_off_pitch = 0.0
		basis = basis.rotated(basis.y, step_yaw).orthonormalized()
		pivot.rotation.x = clampf(pivot.rotation.x + step_pitch, -1.3, 0.8)

	# Locked on: the camera holds the enemy in sight (cam_yaw), while the body is still yours to steer
	# with A and D and walk anywhere with W, so you can run away facing the enemy.
	lock_engaged = false
	if locked:
		var lt := basis.inverse() * (lock_target.hit_center() - pivot.global_position)
		var lflat := Vector2(lt.x, lt.z).length()
		var lyaw := atan2(-lt.x, -lt.z)
		if absf(lyaw) < LOCK_BREAKAWAY and lflat > 0.3:
			lock_engaged = true
			cam_yaw = lerp_angle(cam_yaw, lyaw + lock_off_yaw, minf(1.0, LOCK_TURN_RATE * delta))   # only the camera turns; the body stays as you steer it
			var lpitch := clampf(atan2(lt.y, maxf(lflat, 0.3)) + lock_off_pitch, -1.3, 0.8)
			pivot.rotation.x = lerpf(pivot.rotation.x, lpitch, minf(1.0, LOCK_TURN_RATE * 0.8 * delta))

	if not lock_engaged:
		cam_yaw = lerp_angle(cam_yaw, 0.0, minf(1.0, 3.0 * delta))   # lock off: the camera swings back behind the body

	# The camera swings toward whatever a boss move wants you to see. Moving the mouse still works.
	if focus_time > 0.0:
		focus_time -= delta
		if is_instance_valid(focus_node):
			var local := basis.inverse() * (focus_node.global_position + Vector3(0, 0.8, 0) - pivot.global_position)
			var flat := Vector2(local.x, local.z).length()
			if flat > 0.5:
				var want_yaw := atan2(-local.x, -local.z)
				basis = basis.rotated(basis.y, want_yaw * minf(1.0, 5.0 * delta)).orthonormalized()
				var want_pitch := clampf(atan2(local.y, flat), -0.6, 0.5)
				pivot.rotation.x = lerpf(pivot.rotation.x, want_pitch, minf(1.0, 4.0 * delta))
		else:
			focus_time = 0.0

	# A and D steer the ant, easing in and out. Left = positive turn.
	var turn_target := 0.0
	if A_D_TURNS and not lock_engaged and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not controls_locked:
		if Settings.held(KEY_A): turn_target += 1.0
		if Settings.held(KEY_D): turn_target -= 1.0
	key_turn = lerpf(key_turn, turn_target * KEY_TURN_SPEED, minf(1.0, 12.0 * delta))
	# A and D turn the whole ant, and the camera swings round with it.
	basis = basis.rotated(basis.y, key_turn * delta).orthonormalized()

	# Camera position follows the ant exactly (where it is drawn), but orientation eases toward the ant's.
	var drawn := get_global_transform_interpolated().origin
	if drawn.distance_to(global_position) > TELEPORT_JUMP:
		reset_physics_interpolation()   # a respawn or a teleport: be there at once, not slide there
		drawn = global_position
	rig.global_position = drawn
	var target := global_transform.basis.orthonormalized()
	if cam_yaw != 0.0:
		target = target.rotated(target.y, cam_yaw).orthonormalized()   # locked on: the camera looks at the enemy while the body points elsewhere
	var current := rig.global_transform.basis.orthonormalized()
	rig.global_transform.basis = current.slerp(target, minf(1.0, CAMERA_FOLLOW * delta)).orthonormalized()
	keep_camera_in_open(delta)
	if dying >= 0.0 and model != null:
		model.animate_death(clampf(dying / DEATH_TIME, 0.0, 1.0), delta)
		# The camera eases in on the body and tilts down to it.
		cam_arm.spring_length = lerpf(cam_arm.spring_length, minf(cam_len, CAMERA_DISTANCE * 0.6), minf(1.0, delta * 1.5))
		pivot.rotation.x = lerpf(pivot.rotation.x, -0.65, minf(1.0, delta * 1.2))
		return
	update_model(delta)
	update_xray(delta)

func _physics_process(delta: float) -> void:
	# Timed for the F3 screen (perf_monitor.gd): how much of each physics step each kind of creature takes.
	if not PerfMonitor.timing_physics:
		physics_step(delta)
		return
	var t0 := Time.get_ticks_usec()
	physics_step(delta)
	PerfMonitor.add_physics("Ant", Time.get_ticks_usec() - t0)

func physics_step(delta: float) -> void:
	if dying >= 0.0:
		dying_step(delta)
		return
	var pull := sand_pull
	sand_pull = Vector3.ZERO
	detach_timer -= delta
	eat_cd -= delta
	dash_cd -= delta
	update_eating(delta)
	update_leeches(delta)
	invuln -= delta
	var was_webbed := webbed_time > 0.0
	webbed_time -= delta
	web_grace -= delta
	if was_webbed and webbed_time <= 0.0:
		webbed_time = 0.0
		web_grace = WEB_GRACE   # free: the next web will not stick straight away
	wiggle = maxf(0.0, wiggle - delta * 5.0)
	if web_cocoon != null:
		web_cocoon.visible = webbed_time > 0.0 and not glued
		if web_cocoon.visible:
			WebLook.fade(web_cocoon, webbed_time / 0.8)   # the threads give way over the last moment
			web_cocoon.rotation.z = sin(Time.get_ticks_msec() * 0.045) * 0.12 * wiggle   # shakes as you struggle

	# Poison: a pulse of damage every second until it wears off.
	if poison_time > 0.0:
		poison_time -= delta
		poison_tick -= delta
		if poison_tick <= 0.0:
			poison_tick = 1.0
			take_damage(poison_dps)

	if riding != null:
		swimming = false
		attached = false
		jump_windup = 0.0
		air_time = 0.0
		return   # on a leaf raft: rafting.gd moves you

	# Walk relative to where the ant is facing (always along its surface).
	var input := Vector3.ZERO
	if not controls_locked:
		if Settings.held(KEY_W): input.z -= 1.0
		if Settings.held(KEY_S): input.z += 1.0
	# Left and Right arrows slide sideways (strafe), so you can circle an enemy while A and D still turn.
	if not controls_locked:
		if Settings.held(KEY_LEFT): input.x -= 1.0
		if Settings.held(KEY_RIGHT): input.x += 1.0
	if (not A_D_TURNS or lock_engaged) and not controls_locked:   # locked on: A and D slide left and right of the camera
		if Settings.held(KEY_A): input.x -= 1.0
		if Settings.held(KEY_D): input.x += 1.0
	var dir := (basis * input).normalized()
	if lock_engaged:
		# Locked on, the controls follow the CAMERA: W goes away from it, S toward it, A and D left and
		# right of it. The body turns to face where it is going, so after you spin round, S walks
		# toward the head. Nothing here is tied to which way the body happened to be pointing.
		var cam_basis := basis.rotated(basis.y, cam_yaw)
		dir = (cam_basis * input).normalized()
		if dir != Vector3.ZERO:
			var local := basis.inverse() * dir
			var want := atan2(-local.x, -local.z)
			var turn := want * minf(1.0, LOCK_BODY_FACE_RATE * delta)
			basis = basis.rotated(basis.y, turn).orthonormalized()
			cam_yaw -= turn   # keep the camera where it was while the body swings round
	if webbed_time > 0.0:
		dir = Vector3.ZERO
	var walk_dir := dir

	var speed: float = SPEED * stat("speed") * (1.0 - load_slow()) * terrain_speed * trail_boost
	if eating > 0.0:
		speed *= EAT_MOVE   # you slow down to chew
	if umbrella_open:
		speed *= 0.7   # holding the leaf umbrella up (umbrella.gd WALK)

	# Water: wading slows you down, and once your body is under the surface you swim.
	var surf := -INF
	if water_surface.is_valid():
		surf = water_surface.call(global_position)
	var wet: bool = surf > -1.0e8
	var depth: float = surf - (global_position.y + 0.4 * BODY_SCALE)    # how far under the surface the body's middle is
	swimming = wet and depth > 0.0
	if wet and not swimming:
		speed *= WADE_SLOW

	# Sprint: hold Shift while moving. Energy drains, and when it runs out you walk
	# until it refills past RECOVER_AT.
	sprinting = false
	if not controls_locked and not swimming and not umbrella_open and Settings.held(KEY_SHIFT) and input.length() > 0.0 and not exhausted:
		sprinting = true
		speed *= SPRINT_MULT
		energy = maxf(0.0, energy - SPRINT_DRAIN * sprint_cost_mult * delta)
		if energy <= 0.0:
			exhausted = true
	else:
		energy = minf(energy_max, energy + ENERGY_REGEN * delta)
		if exhausted and energy >= RECOVER_AT:
			exhausted = false

	# Dash
	var key_now := not controls_locked and not umbrella_open and Settings.held(DASH_KEY)
	if key_now and not dash_key_down and not swimming and attached and webbed_time <= 0.0 and dash_cd <= 0.0 and dash_time <= 0.0 and energy >= DASH_COST:
		start_dash()
	dash_key_down = key_now
	var dash_burst := -1.0
	if dash_time > 0.0:
		dash_time -= delta
		dir = dash_vec
		var p := dash_phase()
		var launch := smoothstep(0.10, 0.235, p) if dash_side != 0.0 else smoothstep(0.0, DASH_RAMP, p)
		dash_burst = launch * (1.0 - dash_eased())
		if dash_forward and input.z < 0.0:
			momentum = maxf(momentum, DASH_CARRY * smoothstep(DASH_HOLD, 1.0, p))
			mom_dir = dash_vec
		if dash_forward:
			dash_strike()

	if swimming:
		flung = false
		momentum = 0.0
		jump_windup = 0.0
		air_time = 0.0
		swim(delta, depth)
		return

	# 1. Find a surface to stick to. No surface means we're falling.
	var target_up := Vector3.UP
	var was_attached := attached
	attached = false
	if detach_timer <= 0.0:
		var n = find_surface(dir)
		if n != null:
			attached = true
			target_up = n
	var flew := air_time   # how long you were in the air, if you have just landed
	air_time = 0.0 if attached else air_time + delta

	# 2. Swing our up direction toward the surface normal.
	rotate_up_toward(target_up, minf(1.0, TURN_RATE * delta))
	up_direction = basis.y

	# 3. Move.
	if attached:
		flung = false
		var forward := input.z < 0.0 and dash_time <= 0.0 and webbed_time <= 0.0
		var sink := 0.0
		ground_pos = global_position
		if not was_attached:
			# Landing: keep most of the speed you had in the air.
			var keep := air_speed * LAND_KEEP - speed
			if keep > momentum:
				momentum = minf(MOMENTUM_MAX, keep)
				mom_dir = Vector3(velocity.x, 0.0, velocity.z)
			if flew > LAND_AFTER:
				land_impact = maxf(0.0, -air_vel.dot(target_up))   # the body sinks over its feet (update_crouch)
				sink = maxf(0.0, land_impact - STICK_FORCE)          # and you come down the last bit at that speed
		if walk_dir != Vector3.ZERO and forward:
			mom_dir = walk_dir
			momentum += (maxf(0.0, -walk_dir.y) * SLOPE_GAIN - maxf(0.0, walk_dir.y) * SLOPE_LOSS) * delta   # downhill speeds you up, uphill slows you
			momentum = clampf(momentum - MOMENTUM_DECAY * momentum_taper() * delta, 0.0, MOMENTUM_MAX)
		else:
			momentum = maxf(0.0, momentum - MOMENTUM_STOP * momentum_taper() * delta)
		var move := walk_dir * speed
		if momentum > 0.0:
			if forward:
				move = walk_dir * (speed + momentum)
			else:
				var slide := (mom_dir - basis.y * mom_dir.dot(basis.y)).normalized()   # skid on along the ground
				move += slide * momentum
		if dash_burst >= 0.0:
			move = move.lerp(dash_vec * DASH_SPEED, dash_burst)
		velocity = move - basis.y * STICK_FORCE - target_up * sink
		# Jump: crouch for JUMP_WINDUP (update_crouch), then spring.
		var launch := false
		if jump_windup > 0.0:
			jump_windup -= delta
			if controls_locked or webbed_time > 0.0:
				jump_windup = 0.0   # in a menu or held fast: no jump
			elif jump_windup <= delta * 0.5:
				jump_windup = 0.0
				launch = true
		elif Settings.held(KEY_SPACE) and not controls_locked and webbed_time <= 0.0:
			jump_windup = JUMP_WINDUP
			launch = JUMP_WINDUP <= 0.0
		if launch:
			if sprinting and forward and momentum < HOP_CAP:
				momentum += HOP_BONUS   # sprint-hopping builds speed
			velocity = move + (dir * HOP_BONUS if sprinting and forward else Vector3.ZERO) + basis.y * JUMP_SPEED
			detach_timer = 0.25
	else:
		jump_windup = 0.0   # lost the ground before it sprang: no jump
		velocity.y -= GRAVITY * delta
		var flat := Vector3(velocity.x, 0.0, velocity.z)
		if dash_burst >= 0.0:
			var walk_flat := Vector3(walk_dir.x, 0.0, walk_dir.z) * speed
			var dash_flat := Vector3(dash_vec.x, 0.0, dash_vec.z) * DASH_SPEED
			flat = walk_flat.lerp(dash_flat, dash_burst)
		elif flung:
			# Flung from a grass blade: keep the speed, and steer a little with A, D and the mouse.
			var fwd := Vector3(-basis.z.x, 0.0, -basis.z.z).normalized()
			if flat.length() > 0.5 and fwd.length() > 0.5:
				var turn := clampf(flat.normalized().signed_angle_to(fwd, Vector3.UP), -1.2 * delta, 1.2 * delta)
				flat = flat.rotated(Vector3.UP, turn)
		else:
			var want := Vector3(dir.x, 0.0, dir.z)
			var fast := flat.length()
			if fast > speed + 0.5 and want.length() > 0.1:
				# Moving faster than you can run: keep the speed and only steer.
				var turned := flat.normalized().slerp(want.normalized(), minf(1.0, AIR_TURN * delta))
				flat = turned * maxf(speed, fast - 1.0 * delta)
			elif want.length() <= 0.1:
				flat = flat.move_toward(Vector3.ZERO, 6.0 * delta)   # let go of W and you slow gently
			else:
				# Limited steering in the air.
				flat = flat.lerp(want * speed, 4.0 * delta)
		velocity.x = flat.x
		velocity.z = flat.z
		air_speed = Vector2(velocity.x, velocity.z).length()

	if attached:
		velocity += pull - basis.y * pull.dot(basis.y)
	else:
		air_vel = velocity   # before anything stops it, for how hard you land
	move_when_ready(delta)
	collect_nearby()

	if global_position.y < -120.0:
		respawn()

func move_when_ready(delta: float) -> void:
	if movement_ready.is_valid() and not movement_ready.call(global_position, global_position + velocity * delta):
		velocity = Vector3.ZERO
		return
	var start := global_position
	move_and_slide()
	if attached and not swimming and detach_timer <= 0.0:
		wrap_surface(global_position - start)

# On a convex bend the feet can travel past the branch before the slow
# wall-climbing turn catches up. Follow the sphere's contact around the bend.
func wrap_surface(step: Vector3) -> void:
	var up := basis.y
	var travel := step.slide(up)
	if travel.length_squared() < 0.000001:
		return
	# The slide's floor normal may be from the start of this tick.
	var hit := move_and_collide(-up * (0.4 * BODY_SCALE), true)
	if hit == null:
		# Sweep back toward the previous foothold. A centre ray alone misses
		# thin limbs and the lip of a ledge, especially at sprint speed.
		hit = move_and_collide(-step - up * (0.4 * BODY_SCALE), true)
		if hit == null:
			return
	var normal := hit.get_normal()
	# Leave inside corners to the gradual wall climb.
	if normal.dot(travel) <= 0.0 or normal.dot(up) > 0.9999:
		return
	move_and_collide(hit.get_travel())
	var turn := Basis(Quaternion(up, normal.normalized()))
	# Pivot about the sphere centre so rotating doesn't push it off the bark.
	global_position += (up - normal) * (0.4 * BODY_SCALE)
	basis = (turn * basis).orthonormalized()
	up_direction = basis.y
	mom_dir = turn * mom_dir
	if dash_time > 0.0:
		dash_vec = turn * dash_vec

# How much of the full speed loss applies now: all of it while you are fast, tapering off as the extra speed
# runs out (never below a small share, so it still ends), so landing from a fling settles into a run smoothly.
func momentum_taper() -> float:
	return lerpf(0.2, 1.0, smoothstep(0.0, MOMENTUM_EASE, momentum))

# A boss erupting under you throws you into the air.
func knock_up(power: float) -> void:
	velocity += basis.y * power
	detach_timer = 0.3

# Swings the camera toward a node for a few seconds (a boss telling you what it is about to do).
func focus_on(node: Node3D, seconds: float) -> void:
	focus_node = node
	focus_time = seconds

# Stuck to a sundew's glue for a few seconds: held just like a web (mash to wriggle free), with no cocoon.
# False when it does not stick (you just broke free of something).
func stick(seconds: float) -> bool:
	if web_grace > 0.0 or webbed_time > 0.0:
		return false
	webbed_time = seconds
	glued = true
	return true

# Stuck in web for a few seconds: a white cocoon shows around the ant.
func web_up(seconds: float) -> void:
	if web_grace > 0.0:
		return   # just broke free: it does not stick
	webbed_time = maxf(webbed_time, seconds)
	glued = false
	if web_cocoon == null:
		# Threads wound round your body and tying you to the ground (web_look.gd).
		web_cocoon = WebLook.instance(WebLook.wrap_mesh())
		add_child(web_cocoon)
	WebLook.fade(web_cocoon, 1.0)
	web_cocoon.visible = true

func start_dash() -> void:
	var left := Settings.held(KEY_A)
	var right := Settings.held(KEY_D)
	var back := Settings.held(KEY_S)
	dash_side = float(right) - float(left)
	if dash_side != 0.0 and model != null:
		model.plant_dodge_feet(dash_side)
	dash_forward = true
	dash_vec = -basis.z
	# A forward or backward dash swivels the way you are turning, or else the other way from the last one.
	var turning := look_yaw + key_turn * 0.1
	dash_swivel = signf(turning) if absf(turning) > 0.01 else -dash_swivel
	if left and not right:
		dash_vec = -basis.x
		dash_forward = false
		dash_swivel = -1.0   # a dodge's heavy gaster swings on the way it went, turning the head a little away
	elif right and not left:
		dash_vec = basis.x
		dash_forward = false
		dash_swivel = 1.0
	elif back:
		dash_vec = basis.z
		dash_forward = false
	dash_vec = dash_vec.normalized()
	dash_time = DASH_TIME
	dash_cd = DASH_COOLDOWN
	energy -= DASH_COST
	dash_hit.clear()
	if not dash_forward:
		invuln = EVADE_TIME
	dashed.emit(dash_forward)

# During a forward dash, hurt each creature the ant runs into, once.
func dash_strike() -> void:
	var center := global_position + basis.y * 0.4 * BODY_SCALE + dash_vec * 0.9
	var dmg := DASH_DAMAGE * stat("dash_dmg")
	for node in Registry.of("creatures"):
		var c := node as Creature
		if c == null or not c.active or dash_hit.has(c):
			continue
		if (c.hit_center() + Vector3(0, 0.5, 0)).distance_to(center) < DASH_HIT_RADIUS + c.hit_radius:
			dash_hit.append(c)
			damage_creature(c, dmg)
			dash_hit_creature.emit(c)

func damage_creature(target: Creature, amount: float) -> void:
	var before := target.health
	target.take_damage(amount)
	if before > 0.0 and target.health < before:
		attack_landed.emit(target.health <= 0.0)

# Returns the normal of the surface we should stick to, or null.
func find_surface(dir: Vector3) -> Variant:
	var up := basis.y
	var center := global_position + up * 0.4 * BODY_SCALE

	# A: a wall straight ahead (inside corner). Climb onto it.
	if dir.length() > 0.1:
		var wall := cast_ray(center, center + dir * 0.9)
		if not wall.is_empty():
			return wall["normal"]

	# B: ground directly beneath us. Coming down from a jump or a fall, only once your feet are about to touch it, so
	# you do not stop in mid-air and sink the last bit (see LAND_REACH). Touching something already (a steep slope the
	# short ray would miss), it reaches as far as ever.
	var reach := 1.0
	if air_time > LAND_AFTER and get_slide_collision_count() == 0:
		reach = 0.4 * BODY_SCALE + LAND_REACH
	var ground := cast_ray(center, center - up * reach)
	if not ground.is_empty():
		return ground["normal"]

	# C: the ground just ended (outside corner). Look back at the edge's face
	# from ahead and below, so we can wrap around it.
	if dir.length() > 0.1:
		var origin := center + dir * 0.9 - up * 0.9
		var edge := cast_ray(origin, origin - dir * 1.0)
		if not edge.is_empty():
			return edge["normal"]

	return null

# In a tight tunnel the camera pivot (above the ant) can end up inside solid ground, and then the
# camera looks out through the wall at the void behind it. Lower the pivot so it stays in open air.
# The pivot sits along the camera rig's up, which lags behind the body when the ant tips onto a slope
# or a wall, so the check runs along that same line (checking along the body's up let the pivot slip
# into the wall whenever the two differed).
const PIVOT_CLEAR := 0.6

func keep_camera_in_open(delta: float) -> void:
	var up := rig.global_transform.basis.y.normalized()
	var from := global_position + basis.y * 0.25
	var want := CAMERA_HEIGHT
	# Keep the pivot a probe's width clear of the ceiling: the spring arm's probe (0.45) cannot see a
	# wall it already overlaps when it starts, and would then swing the camera straight through it.
	var hit := cast_ray(from, global_position + up * (want + PIVOT_CLEAR))
	if not hit.is_empty():
		want = maxf(0.3, from.distance_to(hit["position"]) - PIVOT_CLEAR + 0.25)
	var cur := pivot.position.y
	# Drop fast when blocked, rise back slowly.
	pivot.position.y = want if want < cur else lerpf(cur, want, minf(1.0, 5.0 * delta))
	keep_arm_in_open(delta)

# The spring arm's own probe misses tunnel walls of dug ground from the inside, so the arm length is
# set here instead: five rays from the pivot back toward the camera (the middle and four corners of
# a small square, about the width of the old probe), and the camera stops short of the nearest hit.
const ARM_PROBE := 0.35
const ARM_MARGIN := 0.4
# Sprinting draws the camera in a little behind you, so the run feels close and urgent; it eases back when you slow.
const SPRINT_ZOOM := 0.18        # how much closer, as a share of the usual distance
const SPRINT_ZOOM_IN := 0.45     # seconds to ease in once you start sprinting
const SPRINT_ZOOM_OUT := 0.8     # and to ease back out when you stop
var sprint_zoom := 0.0

func keep_arm_in_open(delta: float) -> void:
	var t := cam_arm.global_transform
	var back := t.basis.z.normalized()
	var side := t.basis.x.normalized() * ARM_PROBE
	var lift := t.basis.y.normalized() * ARM_PROBE
	var going := sprinting and Vector2(velocity.x, velocity.z).length() > 1.0
	sprint_zoom = move_toward(sprint_zoom, 1.0 if going else 0.0, delta / (SPRINT_ZOOM_IN if going else SPRINT_ZOOM_OUT))
	var want := CAMERA_DISTANCE * (1.0 - SPRINT_ZOOM * smoothstep(0.0, 1.0, sprint_zoom))
	for off in [Vector3.ZERO, side + lift, side - lift, -side + lift, -side - lift]:
		var from: Vector3 = t.origin + off * 0.999
		var query := PhysicsRayQueryParameters3D.create(from, from + back * (CAMERA_DISTANCE + ARM_MARGIN))
		query.exclude = [get_rid()]
		query.collision_mask = 1
		query.hit_back_faces = true   # from inside solid ground too, so a camera already in a wall comes out
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			want = minf(want, from.distance_to(hit["position"]) - ARM_MARGIN)
	want = maxf(0.15, want)
	# Pull in at once when something is in the way, ease back out once it is clear.
	cam_len = want if want < cam_len else lerpf(cam_len, want, minf(1.0, 4.0 * delta))
	cam_arm.spring_length = cam_len

func cast_ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	query.collision_mask = 1  # terrain and built pieces only, never pickups
	query.hit_back_faces = false
	return get_world_3d().direct_space_state.intersect_ray(query)

# Rotate the whole body by the shortest turn that moves our up toward target.
func rotate_up_toward(target: Vector3, t: float) -> void:
	var cur := basis.y
	var d := cur.dot(target)
	if d > 0.9999:
		return
	if d < -0.999:
		target = basis.x  # exactly upside down: pass through sideways
	var next := cur.slerp(target.normalized(), t).normalized()
	basis = (Basis(Quaternion(cur, next)) * basis).orthonormalized()

# Absorb any pickup within reach, up to the capacity for its type.
func collect_nearby() -> void:
	var center := global_position + basis.y * 0.4 * BODY_SCALE
	var reach := PICKUP_RANGE * stat("pickup")
	# Soldiers can take their thrown rocks back.
	if rocks < rock_cap():
		for node in Registry.of("rocks"):
			var r := node as RockShot
			if r != null and r.can_collect() and r.global_position.distance_to(center) <= reach + 1.0:
				rocks += 1
				r.queue_free()
				if rocks >= rock_cap():
					break
	# Resources and finds are picked up by hand with E (gathering.gd), not by walking over them.

# ---------- Classes ----------

var health_bonus := 0.0   # maximum health earned by conquering termite mounds (progression.gd)

func stat(key: String) -> float:
	var v := float((ROLES[role] as Dictionary)[key])
	match key:   # the upgrade paths (upgrades.gd)
		"speed": v *= speed_k
		"spray_dmg": v *= acid_dmg_k
		"spray_range": v *= acid_range_k
		"health": v = v * health_k + health_bonus
	return v

## Rocks you can carry: soldiers 12, workers 3, and more each level (soldiers 2 more, workers 1).
func rock_cap() -> int:
	return ROCK_CAP + 2 * grow_level if role == 1 else WORKER_ROCK_CAP + grow_level

func acid_bomb_cap() -> int:
	return 4 if role == 1 else 2

func soil_cap() -> float:
	return SOIL_CAPACITY * stat("soil") * soil_k

func water_cap() -> float:
	return WATER_CAPACITY * stat("water")

# Switches class. Anything the new class cannot carry is returned, so the caller can drop it.
func set_role(new_role: int) -> Dictionary:
	var fraction := clampf(health / max_health, 0.0, 1.0)
	role = new_role
	max_health = stat("health")
	health = fraction * max_health   # you keep the same fraction of health
	var overflow := {}
	if acid_bombs > acid_bomb_cap():
		acid = minf(acid_max, acid + (acid_bombs - acid_bomb_cap()) * ACID_PER_BOMB)
		acid_bombs = acid_bomb_cap()
	if rocks > rock_cap():
		inventory["pebble"] = int(inventory["pebble"]) + rocks - rock_cap()   # the extra rocks crumble into pebbles
		rocks = rock_cap()
	for k in inventory:
		var cap := int(carry_cap(k))
		var have := int(inventory[k])
		if have > cap:
			overflow[k] = have - cap
			inventory[k] = cap
	soil = minf(soil, soil_cap())
	water = minf(water, water_cap())
	apply_role_look()
	return overflow

func apply_role_look() -> void:
	var soldier := role == 1
	body_mat.albedo_color = AntModel.tint(Color(0.33, 0.12, 0.06) if soldier else AntModel.BASE_COLOR)   # soldiers are a deeper red-brown
	if model.head_mat != null:
		model.head_mat.albedo_color = body_mat.albedo_color
	update_thorax()
	model.set_caste(AntModel.SOLDIER if soldier else AntModel.WORKER)   # majors have a huge head and heavy jaws
	if xray_mat != null:
		set_xray(model, xray_mat)   # the rebuilt body needs its see-through-bushes outline again
	model.scale = Vector3.ONE * BODY_SCALE * (1.18 if soldier else 1.0)
	model.position = Vector3(0, -AntModel.GROUND * model.scale.x, 0)   # feet on the ground at either size

# Total slowdown from everything you're carrying.
func load_slow() -> float:
	if not LOAD_SLOWS_ANT:
		return 0.0
	var total := 0.0
	for k in inventory:
		total += float(inventory[k]) / float(CAPACITY) * float(Pickup.KINDS[k]["slow"])
	total += soil / soil_cap() * SOIL_SLOW
	total += water / water_cap() * WATER_SLOW
	total += float(rocks) / float(maxi(rock_cap(), ROCK_CAP)) * ROCK_SLOW
	return total

func take_damage(amount: float, source: Vector3 = Vector3.INF) -> void:
	if invuln > 0.0:
		return   # dodging
	var before := health
	health -= amount * (1.0 - ARMOR_REDUCTION * float(armor))
	if health < before and source.is_finite():
		var direction := source - global_position
		if direction.length_squared() > 0.0001:
			damage_from.emit(direction.normalized())
	if armor > 0:
		# The plates take the hit too, and wear out: one breaks after PLATE_LIFE damage, then the next starts wearing.
		armor_wear += amount
		while armor > 0 and armor_wear >= PLATE_LIFE:
			armor_wear -= PLATE_LIFE
			armor -= 1
			show_armor()
			plate_broke.emit()
		if armor == 0:
			armor_wear = 0.0
	if health <= 0.0:
		die()

# Your health has run out: the death plays (DEATH_TIME), then you wake (finish_dying).
func die() -> void:
	if dying >= 0.0:
		return
	dying = 0.0
	health = 0.0
	invuln = 1.0e9
	eating = 0.0
	poison_time = 0.0
	dash_time = 0.0
	jump_windup = 0.0
	controls_locked = true
	if model != null:
		model.fall_side = -1.0 if randf() < 0.5 else 1.0

func dying_step(delta: float) -> void:
	dying += delta
	# It drops where it is: no walking, but it still falls if it died in the air or on a slope.
	velocity.x = move_toward(velocity.x, 0.0, 30.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 30.0 * delta)
	velocity.y -= GRAVITY * delta
	move_and_slide()
	if dying >= DEATH_TIME:
		finish_dying()

func finish_dying() -> void:
	dying = -1.0
	invuln = 0.0
	controls_locked = false
	if pivot != null:
		pivot.rotation.x = -0.3   # the view back as it starts (the death screen covers the change)
	respawn()
	died.emit()   # after respawning, so the message can say where you woke

# Wears one more shell plate. Worn armour shows as steel on the thorax and the leg sleeves: the more plates, the shinier.
func add_armor() -> void:
	if armor >= ARMOR_MAX:
		return
	armor += 1
	show_armor()

func show_armor() -> void:
	update_thorax()

# Armour turns the thorax and the middle of each leg (the femur and tibia, like sleeves) to polished steel.
# Each plate you wear makes the metal brighter and shinier.
const ARMOR_METAL := Color(0.66, 0.68, 0.72)

func update_thorax() -> void:
	if thorax_mat == null:
		return
	for mat: StandardMaterial3D in [thorax_mat, sleeve_mat]:
		if mat != null:
			armor_look(mat)

func armor_look(mat: StandardMaterial3D) -> void:
	var k := float(armor) / float(ARMOR_MAX)
	mat.emission_enabled = false
	if armor <= 0:
		mat.albedo_color = body_mat.albedo_color
		mat.vertex_color_use_as_albedo = body_mat.vertex_color_use_as_albedo
		mat.metallic = body_mat.metallic
		mat.roughness = body_mat.roughness
		mat.metallic_specular = body_mat.metallic_specular
		mat.rim = body_mat.rim
		mat.backlight_enabled = body_mat.backlight_enabled
		AntModel.translucent(mat, mat == thorax_mat)   # bare thorax shell lets light through again
		return
	# One even metal colour (not the body's painted browns), keeping the pitted surface for texture.
	mat.vertex_color_use_as_albedo = false
	mat.albedo_color = ARMOR_METAL.darkened(0.18 * (1.0 - k))
	mat.metallic = lerpf(0.7, 0.85, k)
	mat.roughness = lerpf(0.42, 0.26, k)
	mat.metallic_specular = 0.7
	mat.rim = 0.35   # a bright edge, so the metal still reads in dark tunnels with nothing to reflect
	mat.backlight_enabled = false
	AntModel.translucent(mat, false)   # metal is not see-through

# Fullness drains over a day, faster while you exert yourself. Empty, you lose health every few
# seconds until you eat (not while you are chewing: the meal gets in first).
func hunger(delta: float) -> void:
	var rate := FULL_MAX / Main.DAY_LENGTH
	if sprinting or dash_time > 0.0:
		rate *= EFFORT_HUNGER
	fullness = maxf(0.0, fullness - rate * delta)
	if fullness > 0.0 or eating > 0.0:
		starve_clock = 0.0
		return
	starve_clock += delta
	if starve_clock >= STARVE_EVERY:
		starve_clock -= STARVE_EVERY
		health -= STARVE_DAMAGE * max_health / MAX_HEALTH   # straight off: armour does not help an empty stomach
		if health <= 0.0:
			starved = true
			die()

func hungry() -> bool:
	return fullness <= HUNGRY_AT

func apply_poison(seconds: float, dps: float) -> void:
	poison_time = maxf(poison_time, seconds)
	poison_dps = maxf(poison_dps, dps)

# Eat a meal (EAT_COST sugar) from what you carry. Eating takes a moment: you slow down and chew while the health
# trickles in (see update_eating). Returns true if it worked or you are already eating.
func eat_sugar() -> bool:
	if eating > 0.0:
		return true
	if int(inventory["sugar"]) < EAT_COST or (health >= max_health and poison_time <= 0.0 and fullness >= FULL_MAX - 5.0):
		return false
	inventory["sugar"] = int(inventory["sugar"]) - EAT_COST
	start_eating()
	return true

func start_eating() -> void:
	eating = EAT_TIME
	eat_last_health = health

# Called every physics frame. Heals a little each frame while you chew, cures poison at the end,
# and stops the meal early if something hurts you (the sugar is already gone).
func update_eating(delta: float) -> void:
	if eating <= 0.0:
		return
	if health < eat_last_health - 0.01:
		eating = 0.0   # hurt: you stop eating
		eat_cd = 0.5
		return
	eating -= delta
	health = minf(max_health, health + SUGAR_HEAL * delta / EAT_TIME)
	fullness = minf(FULL_MAX, fullness + SUGAR_FILL * delta / EAT_TIME)
	eat_last_health = health
	if eating <= 0.0:
		eating = 0.0
		eat_cd = 0.3
		poison_time = 0.0   # sugar cures poison
		set_leeches(0)       # and the leeches let go
		poison_dps = 0.0

# Leeches: a chance of one latching on every LEECH_EVERY seconds in the swamp's water; each drains health once a second.
func update_leeches(delta: float) -> void:
	if in_swamp and swimming:
		leech_roll -= delta
		if leech_roll <= 0.0:
			leech_roll = LEECH_EVERY
			if leeches < LEECH_MAX and randf() < LEECH_CHANCE:
				set_leeches(leeches + 1)
				leech_on.emit(leeches)
	if leeches > 0:
		leech_age += delta
		if leech_age >= LEECH_LIFE:
			leech_age = 0.0
			set_leeches(leeches - 1)
		leech_tick -= delta
		if leech_tick <= 0.0:
			leech_tick = 1.0
			take_damage(LEECH_DPS * float(leeches))
	for i in leech_meshes.size():
		if leech_meshes[i].visible:   # each one pulses as it feeds
			var k := 1.0 + 0.18 * sin(Time.get_ticks_msec() * 0.006 + float(i) * 2.1)
			leech_meshes[i].scale = Vector3(1.0 / sqrt(k), 1.0 / sqrt(k), k)

# Shows as many leeches on the body as are on you: dark, glossy, ribbed worms on the gaster and the thorax.
func set_leeches(n: int) -> void:
	if n == 0 or leeches == 0:
		leech_age = 0.0
	leeches = n
	if leech_meshes.is_empty() and model != null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.09, 0.07, 0.05)
		mat.roughness = 0.2
		mat.metallic_specular = 0.8
		mat.rim_enabled = true
		mat.rim = 0.4
		var spots: Array = [[model.gaster_pivot, Vector3(0.12, 0.12, 0.45), Vector3(0.3, 0.4, 0.6)],
			[model.gaster_pivot, Vector3(-0.1, 0.17, 0.62), Vector3(-0.5, -0.3, 0.3)],
			[model.torso, Vector3(0.1, 0.06, -0.2), Vector3(0.2, 0.6, 0.4)]]
		for sp: Array in spots:
			var mi := MeshInstance3D.new()
			var cap := CapsuleMesh.new()
			cap.radius = 0.045
			cap.height = 0.22
			cap.radial_segments = 8
			cap.rings = 4
			mi.mesh = cap
			mi.material_override = mat
			var holder := Node3D.new()
			(sp[0] as Node3D).add_child(holder)
			holder.position = sp[1]
			holder.rotation = sp[2] + Vector3(PI * 0.5, 0, 0)
			holder.add_child(mi)
			leech_meshes.append(mi)
	for i in leech_meshes.size():
		leech_meshes[i].visible = i < n

func respawn() -> void:
	set_leeches(0)
	if dying >= 0.0:
		dying = -1.0   # (woken some other way, mid-death: the debug key)
	if model != null:
		model.revive()
	health = (REGEN_CAP if has_queen else NO_QUEEN_RESPAWN_HEALTH) * max_health / MAX_HEALTH
	fullness = maxf(fullness, RESPAWN_FULL)   # you wake fed enough to go and find food
	starve_clock = 0.0
	poison_time = 0.0
	poison_dps = 0.0
	momentum = 0.0
	global_position = pick_spawn.call(global_position) if pick_spawn.is_valid() else spawn_point
	basis = Basis.IDENTITY
	velocity = Vector3.ZERO
	flung = false
	riding = null
	jump_windup = 0.0   # no jump started before you fell carries over
	respawned.emit()

# How much of a kind of thing you carry: sugar, pebble, fiber, soil, or water.
func carried(kind: String) -> float:
	match kind:
		"soil": return soil
		"water": return water
		"rock": return float(rocks)
	return float(inventory[kind])

func carry_cap(kind: String) -> float:
	match kind:
		"soil": return soil_cap()
		"water": return water_cap()
		"rock": return float(rock_cap())
	if role == 1:
		# The soldier's small pack grows too: its base size until you can carry 50, then in step with you.
		var base := int(SOLDIER_CARRY.get(kind, 0))
		return float(maxi(base, roundi(float(base) * float(carry_max) / 50.0)))
	return float(carry_max)

func set_carried(kind: String, value: float) -> void:
	match kind:
		"soil": soil = value
		"water": water = value
		"rock": rocks = int(value)
		_: inventory[kind] = int(value)

# Swimming: W and S go where the camera looks (look down to dive), Space rises, Ctrl sinks.
# With no input you float gently up to the surface.
func swim(delta: float, depth: float) -> void:
	attached = false
	rotate_up_toward(Vector3.UP, minf(1.0, 3.0 * delta))   # right yourself
	up_direction = basis.y

	var look := -camera.global_transform.basis.z
	var move := Vector3.ZERO
	var vertical := 0.0
	if not controls_locked:
		if Settings.held(KEY_W): move += look
		if Settings.held(KEY_S): move -= look
		if Settings.held(KEY_SPACE): vertical += 1.0
		if Settings.held(KEY_CTRL): vertical -= 1.0

	var target := Vector3.ZERO
	if move.length() > 0.0:
		target = move.normalized() * SWIM_SPEED * (SWAMP_SWIM if in_swamp else 1.0)
	target.y += vertical * SWIM_SPEED * 0.7
	if move.length() == 0.0 and vertical == 0.0:
		target.y = clampf((depth - FLOAT_DEPTH) * 1.5, -1.5, 2.0)   # drift up to the surface

	velocity = velocity.lerp(target + current, minf(1.0, 5.0 * delta))
	move_when_ready(delta)
	# Bumping the edge of a lily pad while swimming hops you up onto it.
	if move.length() > 0.0:
		for i in get_slide_collision_count():
			var hit := get_slide_collision(i)
			if hit.get_collider() is LilyPad and hit.get_normal().y < 0.6:
				velocity.y = maxf(velocity.y, 5.0)
				break
	collect_nearby()
	if global_position.y < -120.0:
		respawn()
