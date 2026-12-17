extends SceneTree

# Bakes a sculpted creature: sculpts every part of its design into meshes and saves the rig as a scene, which is all the
# game loads. The kinds: the orchid mantis (the Orchid Empress, mantis_design.gd here), the green mantis of the savanna
# (green_mantis/green_mantis_design.gd), the three castes of the ant (ant/ant_design.gd: the player's ant and the red
# ants), the grasshopper of the plains (grasshopper/grasshopper_design.gd) and the pseudoscorpion of the highlands
# (pseudoscorpion/pseudoscorpion_design.gd). Run it after changing a design (it takes up to about a minute):
#   godot --path . --script res://creatures/models/orchid_mantis/bake.gd -- orchid
#   godot --path . --script res://creatures/models/orchid_mantis/bake.gd -- green
#   godot --path . --script res://creatures/models/orchid_mantis/bake.gd -- ant_worker   (and ant_soldier, ant_queen)
#   godot --path . --script res://creatures/models/orchid_mantis/bake.gd -- grasshopper
#   godot --path . --script res://creatures/models/orchid_mantis/bake.gd -- pseudoscorpion
#   godot --path . --script res://creatures/models/orchid_mantis/bake.gd -- scorpion   (the Sand Scorpion boss)
#   godot --path . --script res://creatures/models/orchid_mantis/bake.gd -- centipede
#   godot --path . --script res://creatures/models/orchid_mantis/bake.gd -- beetle   (or dung_beetle)
#   godot --path . --script res://creatures/models/orchid_mantis/bake.gd -- keeper   (the Keeper of the Stones)
# To sculpt only some parts again and keep the rest from the last bake, list them after the kind:
#   godot --path . --script res://creatures/models/orchid_mantis/bake.gd -- orchid head,femur
# The baked scene also carries what the rig needs to know about that kind: for a mantis (orchid_mantis_model.gd), the
# grasshopper (grasshopper_model.gd) or the pseudoscorpion (pseudoscorpion_model.gd) its walking legs and how its
# materials differ from the defaults, and for a mantis how its abdomen curls; for an ant (ant_model.gd) where its
# antennae and hairs go.

const Sculpt := preload("res://creatures/models/sculpt/sculpt.gd")
# kind -> [design script, baked scene, root node name, settings given to the design before it is set up]
const KINDS := {
	"orchid": ["res://creatures/models/orchid_mantis/mantis_design.gd", "res://creatures/models/orchid_mantis/orchid_mantis.scn", "OrchidMantis", {}],
	"green": ["res://creatures/models/green_mantis/green_mantis_design.gd", "res://creatures/models/green_mantis/green_mantis.scn", "GreenMantis", {}],
	"ant_worker": ["res://creatures/models/ant/ant_design.gd", "res://creatures/models/ant/ant_worker.scn", "AntWorker", {"caste": 0}],
	"ant_soldier": ["res://creatures/models/ant/ant_design.gd", "res://creatures/models/ant/ant_soldier.scn", "AntSoldier", {"caste": 1}],
	"ant_queen": ["res://creatures/models/ant/ant_design.gd", "res://creatures/models/ant/ant_queen.scn", "AntQueen", {"caste": 2}],
	"grasshopper": ["res://creatures/models/grasshopper/grasshopper_design.gd", "res://creatures/models/grasshopper/grasshopper.scn", "Grasshopper", {}],
	"pseudoscorpion": ["res://creatures/models/pseudoscorpion/pseudoscorpion_design.gd", "res://creatures/models/pseudoscorpion/pseudoscorpion.scn", "Pseudoscorpion", {}],
	"scorpion": ["res://creatures/models/scorpion/scorpion_design.gd", "res://creatures/models/scorpion/scorpion.scn", "Scorpion", {}],
	"centipede": ["res://creatures/models/centipede/centipede_design.gd", "res://creatures/models/centipede/centipede.scn", "Centipede", {}],
	"beetle": ["res://creatures/models/beetle/beetle_design.gd", "res://creatures/models/beetle/ground_beetle.scn", "GroundBeetle", {"scarab": false}],
	"dung_beetle": ["res://creatures/models/beetle/beetle_design.gd", "res://creatures/models/beetle/dung_beetle.scn", "DungBeetle", {"scarab": true}],
	"keeper": ["res://creatures/models/beetle/keeper_design.gd", "res://creatures/models/beetle/keeper.scn", "Keeper", {"scarab": false}],
}

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var kind := "orchid"
	if not args.is_empty() and KINDS.has(args[0]):
		kind = args[0]
		args = args.slice(1)
	var only := PackedStringArray()
	if not args.is_empty():
		only = args[0].split(",")
	var OUT: String = KINDS[kind][1]
	var started := Time.get_ticks_msec()
	var design: RefCounted = (load(KINDS[kind][0]) as GDScript).new()
	var settings: Dictionary = KINDS[kind][3]
	for key: String in settings:
		design.set(key, settings[key])
	if design.has_method("setup"):
		design.call("setup")
	var old: Node = null
	if not only.is_empty() and ResourceLoader.exists(OUT):
		old = (load(OUT) as PackedScene).instantiate()
	var root := Node3D.new()
	root.name = KINDS[kind][2]
	var nodes := {}
	var pivots := {}
	var verts := 0
	var tris := 0
	for spec: Dictionary in design.call("specs"):
		var part_name: String = spec["name"]
		var pair: bool = spec.get("pair", false)
		var fresh := only.is_empty() or only.has(part_name)
		var part: Sculpt.Part = null
		if fresh:
			var t := Time.get_ticks_msec()
			part = design.call("bake_part", spec)
			print("[bake] %-12s %7d vertices %7d triangles %6.1f s" % [part_name, part.vertex_count(), part.triangle_count(),
				float(Time.get_ticks_msec() - t) / 1000.0])
		for side: String in (["R", "L"] if pair else [""]):
			var node_name := part_name if side == "" else part_name + "_" + side
			var pivot: Vector3 = spec["pivot"]
			if side == "L":
				pivot.x = -pivot.x
			var mesh: ArrayMesh
			if fresh:
				mesh = Sculpt.to_mesh(Sculpt.mirrored(part) if side == "L" else part, pivot)
			else:
				var previous: MeshInstance3D = old.find_child(node_name, true, false) if old != null else null
				if previous == null:
					printerr("[bake] %s is not in the last bake: bake it too" % node_name)
					quit(1)
					return
				mesh = previous.mesh
			var mi := MeshInstance3D.new()
			mi.name = node_name
			mi.mesh = mesh
			var parent_name: String = spec["parent"]
			var parent: Node3D = root
			var parent_pivot := Vector3.ZERO
			if parent_name != "":
				if side != "" and nodes.has(parent_name + "_" + side):
					parent_name += "_" + side
				parent = nodes[parent_name]
				parent_pivot = pivots[parent_name]
			mi.position = pivot - parent_pivot
			parent.add_child(mi)
			nodes[node_name] = mi
			pivots[node_name] = pivot
			for s in mesh.get_surface_count():
				verts += mesh.surface_get_array_len(s)
				tris += mesh.surface_get_array_index_len(s) / 3
	for meta_name: String in ["legs", "curl", "look"]:
		var method: String = "leg_meta" if meta_name == "legs" else meta_name
		if design.has_method(method):
			root.set_meta(meta_name, design.call(method))
	if design.has_method("meta"):
		var extra: Dictionary = design.call("meta")
		for key: String in extra:
			root.set_meta(key, extra[key])
	for node: Node in nodes.values():
		node.owner = root
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err == OK:
		err = ResourceSaver.save(packed, OUT, ResourceSaver.FLAG_COMPRESS)
	root.free()
	if old != null:
		old.free()
	if err != OK:
		printerr("[bake] could not save ", OUT, ": ", error_string(err))
		quit(1)
		return
	print("[bake] saved %s: %d vertices, %d triangles, %.1f s" % [OUT, verts, tris, float(Time.get_ticks_msec() - started) / 1000.0])
	quit()
