extends RefCounted

static func add(body: Node3D, mesh: Mesh, transform: Transform3D = Transform3D.IDENTITY) -> CollisionShape3D:
	var shape: ConcavePolygonShape3D
	if mesh.has_meta("_static_collision_shape"):
		shape = mesh.get_meta("_static_collision_shape")
	else:
		shape = mesh.create_trimesh_shape()
		shape.backface_collision = true
		mesh.set_meta("_static_collision_shape", shape)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.transform = transform
	body.add_child(collision)
	return collision
