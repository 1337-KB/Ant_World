class_name TermiteQueen
extends Creature

# The termite queen: a huge, swollen, pale body that cannot move, deep in the royal cell at the
# bottom of the mound. She lays the colony's workers and soldiers, up to a limit. If she is
# killed (acid spray or fire), the colony is finished: no more termites, the mound turns grey,
# and what the workers stored spills out. Hurting her sounds the alarm at once (mound_defense.gd).
# While the alarm sounds she lays a soldier every few seconds, beyond her usual number; every
# nursery you spoil slows her laying, and with all of them spoiled she lays no more.

const SPAWN_INTERVAL := 22.0
const WORKER_CAP := 10
const SOLDIER_CAP := 8

# The Great Mound's queen is shielded until you have gathered the biome relics.
static var ward_up := true
static var ward_message: Callable
static var ward_cooldown := 0

var colony: Dictionary
var spawn_cb: Callable        # (colony, kind) -> void, set by main
var timer := 8.0
var time := 0.0
var model: TermiteModel   # her body: see termite_model.gd

func _ready() -> void:
	max_health = 1500.0 if colony.get("great", false) else 400.0
	body_radius = 3.0
	hit_radius = 3.4
	hit_offset = Vector3(0, 1.4, 2.6)   # the middle of her abdomen
	bar_height = 4.2
	bar_scale = 2.0
	super()
	build_model()

func take_damage(amount: float) -> void:
	if colony.get("great", false) and ward_up:
		var now := Time.get_ticks_msec()
		if now > ward_cooldown and ward_message.is_valid():
			ward_cooldown = now + 4000
			ward_message.call()
		return
	super(amount)

func loot_kind() -> String:
	return ""   # main drops the colony's stores instead

func on_hurt() -> void:
	colony["alarm_until"] = Time.get_ticks_msec() / 1000.0 + 40.0
	MoundDefense.raise_alarm(colony, global_position, MoundDefense.now())

const MODEL_SCALE := 1.95   # about 9 units long, most of it her swollen abdomen

func build_model() -> void:
	var body := Node3D.new()
	add_child(body)
	model = TermiteModel.new()
	model.caste = TermiteModel.QUEEN
	model.scale = Vector3.ONE * MODEL_SCALE
	model.position = Vector3(0, -TermiteModel.GROUND * MODEL_SCALE, -1.1)
	body.add_child(model)

func _physics_process(delta: float) -> void:
	if is_loaded.is_valid() and not is_loaded.call(global_position):
		return
	time += delta
	# She breathes slowly, her abdomen ripples and her antennae and little legs fidget.
	var elapsed := animation_delta(delta)
	if elapsed > 0.0:
		model.animate(elapsed, 0.0)
	timer -= delta
	MoundDefense.tick(colony, MoundDefense.now())   # the alarm runs its course even with no soldiers left
	var alarmed := MoundDefense.alarmed(colony)
	if alarmed:
		timer = minf(timer, MoundDefense.lay_interval(colony, SPAWN_INTERVAL))   # the alarm hurries her on
	if timer <= 0.0:
		var interval := MoundDefense.lay_interval(colony, SPAWN_INTERVAL)
		if interval == INF:
			timer = SPAWN_INTERVAL   # every nursery spoiled: she has no brood left to raise
			return
		timer = interval if alarmed else interval * randf_range(0.8, 1.2)
		var w := int(colony["workers"])
		var s := int(colony["soldiers"])
		var want := ""
		if alarmed:
			want = "soldier" if s < MoundDefense.soldier_cap(colony, SOLDIER_CAP) else ""
		elif float(s) / SOLDIER_CAP < float(w) / WORKER_CAP:
			want = "soldier" if s < SOLDIER_CAP else ""
		else:
			want = "worker" if w < WORKER_CAP else ""
		if want == "" and w < WORKER_CAP and not alarmed:
			want = "worker"
		if want != "" and spawn_cb.is_valid():
			spawn_cb.call(colony, want)
