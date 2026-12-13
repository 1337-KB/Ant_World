extends SceneTree

# Sculpted creatures (beetles, centipedes) change colour for their species in the shader (species.gdshaderinc) instead
# of having their meshes recoloured. The shader must give the same colours as the mesh recolouring the other creatures
# still use (creature_kinds.gd recolour), and dressing a sculpted beetle must keep its shared, detailed mesh.
# Renders, so run it with a window (not --headless).

const PROBE := """
shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://creatures/models/sculpt/species.gdshaderinc"
vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}
void fragment() {
	ALBEDO = srgb_to_linear(species_colour(COLOR.rgb));
}
"""
const GRID := 12
const CELL := 40

class TestBeetle extends Beetle:
	func _ready() -> void:
		build_model()
	func _physics_process(_delta: float) -> void:
		pass

var failures: Array[String] = []


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)


func sample_colours() -> Array[Color]:
	var out: Array[Color] = []
	for h in 24:
		for s: float in [0.3, 0.65, 1.0]:
			for v: float in [0.4, 0.85]:
				var c := Color.from_hsv(float(h) / 24.0, s, v)
				out.append(Color8(c.r8, c.g8, c.b8))
	return out


func run() -> void:
	root.size = Vector2i(GRID * CELL, GRID * CELL)
	var scene := Node3D.new()
	root.add_child(scene)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = float(GRID)
	camera.position = Vector3(float(GRID) * 0.5, float(GRID) * 0.5, 5.0)
	scene.add_child(camera)
	camera.make_current()
	var colours := sample_colours()
	var probe := ShaderMaterial.new()
	probe.shader = Shader.new()
	probe.shader.code = PROBE
	var mesh_instance := MeshInstance3D.new()
	scene.add_child(mesh_instance)
	var cases := [["beetle", 1], ["beetle", 3], ["centipede", 2], ["dragonfly", 1]]
	for case: Array in cases:
		var s := CreatureKinds.info(case[0], case[1])
		var verts := PackedVector3Array()
		var cols := PackedColorArray()
		for i in GRID * GRID:
			var c: Color = colours[i % colours.size()]
			var x := float(i % GRID)
			var y := float(GRID - 1 - i / GRID)
			for p: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				verts.append(Vector3(x + p.x, y + p.y, 0.0))
				cols.append(c)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_COLOR] = cols
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh_instance.mesh = mesh
		mesh_instance.material_override = CreatureKinds.species_mat(probe, case[0], case[1], s)
		for f in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var worst := 0.0
		for i in GRID * GRID:
			var px := Vector2i((i % GRID) * CELL + CELL / 2, (i / GRID) * CELL + CELL / 2)
			var got := image.get_pixelv(px)
			var want := CreatureKinds.recolour(colours[i % colours.size()], s)
			worst = maxf(worst, maxf(absf(got.r - want.r), maxf(absf(got.g - want.g), absf(got.b - want.b))))
		print("[species-colour-test] %s: worst difference %.4f" % [s.get("name", ""), worst])
		check(worst < 0.03, "%s: the shader's colours differ from the mesh recolouring." % s.get("name", ""))
	mesh_instance.free()

	var plain := TestBeetle.new()
	var dressed := TestBeetle.new()
	scene.add_child(plain)
	scene.add_child(dressed)
	CreatureKinds.dress(dressed, "beetle", 1)
	var plain_shell := plain.model.shell as MeshInstance3D
	var dressed_shell := dressed.model.shell as MeshInstance3D
	check(dressed_shell.mesh == plain_shell.mesh, "Dressing a sculpted beetle replaced its shared, detailed mesh.")
	var tinted: ShaderMaterial = dressed_shell.get_surface_override_material(0)
	check(tinted != plain_shell.get_surface_override_material(0) and bool(tinted.get_shader_parameter("species_on")),
		"A sculpted beetle's species did not reach its shader.")
	check(not bool((plain_shell.get_surface_override_material(0) as ShaderMaterial).get_shader_parameter("species_on")),
		"A species changed the colours of the kind's own beetles.")
	scene.free()
	if failures.is_empty():
		print("[species-colour-test] PASS")
	else:
		for failure in failures:
			printerr("[species-colour-test] FAIL: ", failure)
	quit(0 if failures.is_empty() else 1)
