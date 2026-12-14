class_name RedQueen
extends Creature

# The rival red ants' queen. She lies at the back of the chamber inside the nest (red_nest.gd),
# far bigger than any worker, and cannot leave it. She lays the colony's workers and soldiers when
# there is sugar in the stores (managers/rival.gd decides what and when). She bites anything that
# comes up to her head, and hurting her raises the alarm through the whole nest. Kill her and the
# colony is finished.

const MODEL_SCALE := 2.1          # about 6 units long
const BITE := 12.0               # (the capital's queen bites harder: rival.gd CAPITAL_QUEEN_BITE)
const BITE_INTERVAL := 1.5
const BITE_REACH := 4.2           # from her head

var rival
var bite := BITE
var model: AntModel
var bite_cd := 0.0
var lay_timer := 6.0
var guard_msg_at := 0

func _ready() -> void:
	max_health = 700.0
	body_radius = 2.2
	hit_radius = 2.8
	hit_offset = Vector3(0, 1.2, 0.6)
	bar_height = 3.6
	bar_scale = 1.8
	super()
	model = AntModel.new()
	model.caste = AntModel.QUEEN
	model.scale = Vector3.ONE * MODEL_SCALE
	model.position = Vector3(0, -AntModel.GROUND * MODEL_SCALE, 0)
	add_child(model)
	RedAnt.paint(model, rival.sp() if rival != null and rival.has_method("sp") else {})

func loot_kind() -> String:
	return ""   # rival.gd spills the colony's stores instead

## The capital's queen cannot be hurt while her daughter nests stand or her Warden lives (dominion.gd).
func take_damage(amount: float) -> void:
	if rival != null and rival.has_method("guarded") and rival.guarded():
		var now := Time.get_ticks_msec()
		if now > guard_msg_at:
			guard_msg_at = now + 4000
			rival.dominion.guard_message()
		flash_hit()
		return
	super(amount)

func on_hurt() -> void:
	if rival != null:
		rival.alarm(global_position)

func head() -> Vector3:
	return global_position - global_transform.basis.z * 2.4 * MODEL_SCALE / 2.1 + Vector3(0, 1.0, 0)

func _physics_process(delta: float) -> void:
	if is_loaded.is_valid() and not is_loaded.call(global_position):
		return
	var elapsed := animation_delta(delta)
	if elapsed > 0.0:
		model.animate(elapsed, 0.0, 0.0, true, false)
	bite_cd -= delta
	if ant != null and ant.global_position.distance_to(head()) < BITE_REACH and bite_cd <= 0.0:
		bite_cd = BITE_INTERVAL
		ant.take_damage(bite, global_position)
	lay_timer -= delta
	if lay_timer <= 0.0:
		lay_timer = randf_range(18.0, 26.0)
		if rival != null:
			rival.lay()

func die() -> void:
	Effects.death_puff(get_parent(), global_position + Vector3(0, 1.0, 0), 3.0)
	super()
