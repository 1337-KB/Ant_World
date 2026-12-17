class_name FootGround
extends RefCounted

# Feet that stand on what is really under them. A walking leg's foot target is worked out in the body's own space, on
# a flat floor at the body's foot level; on rough ground (a pebble, a root, the lip of a tunnel, a step up a bank) that
# floor is not where the ground is, and the feet sank into the obstacle or hung in the air while the whole body tilted
# stiffly. Here each target is moved up or down, along the body's up, to the real surface below it, so the legs reach
# up onto an obstacle and down into a dip on their own, and the body (whose tilt follows the plane of its feet,
# crawler.gd ground_frame) passes over smoothly.
#
# A ray per foot per frame, so only for animals near the camera (NEAR), and never more than BUDGET rays a frame in all.

const NEAR := 32.0
const BUDGET := 260
static var frame := -1
static var used := 0
static var cam_pos := Vector3.INF
static var enabled := true      # off: the old flat-floor feet and stiff tilt (for comparing)
static var skip: Array[RID] = []   # never stood on: your ant (set by main.gd)

# The foot target `foot` (in `node`'s space, where the flat floor is at height `floor_y`) moved to the ground: searched
# from `above` over the floor down to `below` under it (both in node units). Unchanged when nothing is found, when
# the animal is far from the camera, or the frame's rays are spent. `exclude` are bodies to ignore (the animal's own).
static func onto(node: Node3D, foot: Vector3, floor_y: float, above: float, below: float, exclude: Array = []) -> Vector3:
	if not enabled or node == null or not node.is_inside_tree():
		return foot
	var f := Engine.get_process_frames()
	if f != frame:
		frame = f
		used = 0
		var cam := node.get_viewport().get_camera_3d()
		cam_pos = cam.global_position if cam != null else Vector3.INF
	if used >= BUDGET:
		return foot
	var xf := node.global_transform
	if cam_pos != Vector3.INF and xf.origin.distance_squared_to(cam_pos) > NEAR * NEAR:
		return foot
	used += 1
	var base := Vector3(foot.x, floor_y, foot.z)
	var q := PhysicsRayQueryParameters3D.create(xf * (base + Vector3(0.0, above, 0.0)), xf * (base - Vector3(0.0, below, 0.0)))
	q.collision_mask = 1
	q.exclude = skip + exclude if not exclude.is_empty() else skip
	var hit := node.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return foot
	if (hit["normal"] as Vector3).dot(xf.basis.y.normalized()) < 0.2:
		return foot   # a wall or an overhang: not something to stand on
	var local: Vector3 = xf.affine_inverse() * (hit["position"] as Vector3)
	return foot + Vector3(0.0, local.y - floor_y, 0.0)
