class_name Smoothing
extends RefCounted

# Physics runs 30 steps a second, and things moved by physics are drawn smoothly between the steps (physics
# interpolation, project settings). main.gd leaves it off for the world in general; what physics moves switches it on
# for itself with begin(): creatures, the ant, thrown rocks and bombs, falling pickups and rubble, the leaf raft.
#
# Whoever makes one of these sets its position just after adding it, so smoothing starts at the end of the frame
# from where it was put, or it would be drawn sliding in from wherever it was added.

static func begin(n: Node3D) -> void:
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	start.call_deferred(n)

static func start(n: Variant) -> void:   # (untyped: it may have been freed before the frame ended)
	if not is_instance_valid(n) or not n.is_inside_tree():
		return
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	n.reset_physics_interpolation()
