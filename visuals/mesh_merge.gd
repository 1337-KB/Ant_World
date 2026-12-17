class_name MeshMerge
extends RefCounted

# Many small still parts, drawn as a few meshes. Every MeshInstance3D is its own object for the graphics card (a draw
# call each, and again for every shadow slice), so a plant built from two hundred hairs and drops costs two hundred
# draws though it never moves. flatten() bakes all the mesh parts under a node into one mesh per material (and
# shadow setting), placed where the parts were, and removes the parts.
#
# What it returns, [[mesh, material, shadow setting], ...], can be kept and put back on another node with apply(),
# so a kind of thing built many times is merged once.

static func flatten(root: Node3D) -> Array:
	var groups := {}    # key -> [SurfaceTool, material, shadow]
	var parts: Array[MeshInstance3D] = []
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var n: Node = item[0]
		var xf: Transform3D = item[1]
		for ch in n.get_children():
			if not ch is Node3D or not (ch as Node3D).visible:
				continue   # (hidden parts, and all under them, are left out)
			var cxf: Transform3D = xf * (ch as Node3D).transform
			var mi := ch as MeshInstance3D
			if mi != null and mi.mesh != null:
				parts.append(mi)
				for s in mi.mesh.get_surface_count():
					var mat: Material = mi.material_override
					if mat == null:
						mat = mi.get_surface_override_material(s)
					if mat == null:
						mat = mi.mesh.surface_get_material(s)
					var key := "%d/%d" % [mat.get_instance_id() if mat != null else 0, mi.cast_shadow]
					if not groups.has(key):
						var st := SurfaceTool.new()
						groups[key] = [st, mat, mi.cast_shadow]
					(groups[key][0] as SurfaceTool).append_from(mi.mesh, s, cxf)
			stack.append([ch, cxf])
	for mi in parts:
		mi.get_parent().remove_child(mi)
		mi.queue_free()
	var out: Array = []
	for key in groups:
		var g: Array = groups[key]
		out.append([(g[0] as SurfaceTool).commit(), g[1], g[2]])
	apply(root, out)
	return out

static func apply(root: Node3D, merged: Array) -> void:
	for g: Array in merged:
		var mi := MeshInstance3D.new()
		mi.mesh = g[0]
		mi.material_override = g[1]
		mi.cast_shadow = g[2]
		root.add_child(mi)
