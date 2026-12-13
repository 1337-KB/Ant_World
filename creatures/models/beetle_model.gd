class_name BeetleModel
extends Node3D

const Rig := preload("res://creatures/models/sculpt/sculpt_rig.gd")
const GROUND_SCENE := "res://creatures/models/beetle/ground_beetle.scn"
const SCARAB_SCENE := "res://creatures/models/beetle/dung_beetle.scn"
const STRIDE := 0.8
const DUTY := 0.55
const LIFT := 0.22

static var metal: ShaderMaterial
var scarab := false
var shell: Node3D
var head: Node3D
var rig := Rig.new()
var legs: Array = []
var antennae: Array[Node3D] = []
var time := 0.0

func _ready() -> void:
	rig.leg_drop = 0.35
	rig.knee_out = 0.65
	rig.load_body(self, SCARAB_SCENE if scarab else GROUND_SCENE, 1.0)
	shell = rig.body.get_node("shell")
	head = rig.body.get_node("head")
	for side in ["R", "L"]:
		antennae.append(head.get_node("antenna_" + side))
	legs = rig.legs
	if not scarab:
		if metal == null:
			metal = ShaderMaterial.new()
			metal.shader = preload("res://creatures/models/beetle/beetle_metal.gdshader")
			metal.set_meta("species_tint", true)   # species colour it in the shader (creature_kinds.gd)
		for node in [shell, head, rig.body.get_node("pronotum")]:
			var mi := node as MeshInstance3D
			for i in mi.mesh.get_surface_count():
				if mi.mesh.surface_get_name(i) == "cuticle":
					mi.set_surface_override_material(i, metal)
	time = randf() * 10.0
	animate(0.0, 0.0)

func set_legs_visible(on: bool) -> void:
	for leg: Dictionary in legs:
		for bone in ["femur", "tibia", "tarsus"]:
			(leg[bone] as Node3D).visible = on

func animate(delta: float, speed: float) -> void:
	time += delta
	rig.step_legs(speed, delta, speed > 0.01, STRIDE, DUTY, LIFT, 2.0, 0.0, 7.0)
	for i in antennae.size():
		var side := 1.0 if i == 0 else -1.0
		antennae[i].rotation.y = side * sin(time * 1.9 + side) * 0.12
		antennae[i].rotation.x = sin(time * 1.3 + side * 2.0) * 0.08

func solve_leg(leg: Dictionary, foot: Vector3) -> void:
	rig.solve_leg(leg, foot)
