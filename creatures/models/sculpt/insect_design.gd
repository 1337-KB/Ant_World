extends RefCounted

# What every sculpted design shares (the mantises in creatures/models/orchid_mantis and green_mantis, the ant, the
# grasshopper and the pseudoscorpion): the surfaces a part is painted with, sculpting a part from its spec, ambient
# occlusion from the whole animal at rest, a little mottling, and small parts built as tubes along a path (beaded
# segments, claws, spines). A design extends this and gives specs() (its parts), and as it needs them leg_meta() (its
# walking legs), curl() (how far each abdomen segment bends as it curls) and look() (how its materials differ from the
# defaults); bake.gd bakes it.

const Sculpt := preload("res://creatures/models/sculpt/sculpt.gd")

const SURFACES := ["cuticle", "eye", "gloss"]
const CUTICLE := 0
const EYE := 1
const GLOSS := 2
const REACH := 0.09          # how far ambient occlusion looks

var noise := make_noise()
var occ: Array = []

static func make_noise() -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 1.0
	n.seed = 7
	return n

func bake_part(spec: Dictionary) -> Sculpt.Part:
	var part := Sculpt.Part.new(PackedStringArray(SURFACES))
	if spec.has("field"):
		Sculpt.sculpt(part, spec["field"], spec["box"], spec["h"], spec["look"], occluder, REACH)
	if spec.has("extras"):
		(spec["extras"] as Callable).call(part)
	return part

static func box_of(points: Array, margin: float) -> AABB:
	var box := AABB(points[0], Vector3.ZERO)
	for p: Vector3 in points:
		box = box.expand(p)
	return box.grow(margin)

# ---------- Ambient occlusion: the whole animal at rest ----------

func add_occluder(box: AABB, field: Callable, pair: bool) -> void:
	occ.append([box.grow(REACH * 1.1), field])
	if pair:
		var mirror := AABB(Vector3(-box.end.x, box.position.y, box.position.z), box.size)
		occ.append([mirror.grow(REACH * 1.1), mirrored_field.bind(field)])

func mirrored_field(p: Vector3, field: Callable) -> float:
	return field.call(Vector3(-p.x, p.y, p.z))

func occluder(p: Vector3) -> float:
	var d := 1e6
	for e: Array in occ:
		if (e[0] as AABB).has_point(p):
			d = minf(d, (e[1] as Callable).call(p))
	return d

# ---------- Colour ----------

func mottle(p: Vector3, amount: float) -> float:
	return 1.0 + amount * noise.get_noise_3dv(p * 9.0)

func shade(c: Color, p: Vector3, amount: float) -> Color:
	var k := mottle(p, amount)
	return Color(clampf(c.r * k, 0.0, 1.0), clampf(c.g * k, 0.0, 1.0), clampf(c.b * k, 0.0, 1.0))

# ---------- Small parts ----------

# Cumulative length along a path, at each point.
static func along(path: PackedVector3Array) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0])
	for i in range(1, path.size()):
		out.append(out[i - 1] + path[i].distance_to(path[i - 1]))
	return out

# A smooth curve (Catmull-Rom) through values `vs` at stations `zs` (increasing), at z; flat beyond the ends.
static func through(z: float, zs: PackedFloat32Array, vs: PackedVector3Array) -> Vector3:
	var n := zs.size()
	if z <= zs[0]:
		return vs[0]
	if z >= zs[n - 1]:
		return vs[n - 1]
	var i := 0
	while z > zs[i + 1]:
		i += 1
	var span := zs[i + 1] - zs[i]
	var t := (z - zs[i]) / span
	var m0 := (vs[i + 1] - vs[maxi(i - 1, 0)]) / (zs[i + 1] - zs[maxi(i - 1, 0)]) * span
	var m1 := (vs[mini(i + 2, n - 1)] - vs[i]) / (zs[mini(i + 2, n - 1)] - zs[i]) * span
	var t2 := t * t
	var t3 := t2 * t
	return vs[i] * (2.0 * t3 - 3.0 * t2 + 1.0) + m0 * (t3 - 2.0 * t2 + t) + vs[i + 1] * (3.0 * t2 - 2.0 * t3) + m1 * (t3 - t2)

# The distance to an ellipse with radii r round the origin (a close bound, like Sculpt.ellipsoid).
static func ellipse(q: Vector2, r: Vector2) -> float:
	var k0 := (q / r).length()
	var k1 := (q / (r * r)).length()
	if k1 < 1e-12:
		return -minf(r.x, r.y)
	return k0 * (k0 - 1.0) / k1

# A jointed, beaded tube (tarsi, palps) along control points, `beads` segments long; returns its tip.
func beaded(part: Sculpt.Part, controls: PackedVector3Array, radius: float, beads: int, c0: Color, c1: Color, taper: float) -> Vector3:
	var path := Sculpt.spline(controls, radius * 0.7)
	var lengths := along(path)
	var total := lengths[lengths.size() - 1]
	var radii := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in path.size():
		var t := lengths[i] / total
		var bead := 0.8 + 0.28 * sin(PI * fposmod(t * float(beads), 1.0))
		radii.append(radius * lerpf(1.0, taper, t) * bead)
		colors.append(c0.lerp(c1, smoothstep(0.55, 1.0, t)))
	Sculpt.tube(part, CUTICLE, path, radii, colors, 7, occluder, REACH)
	return path[path.size() - 1]

# Two small hooked claws at a foot's tip, coloured from base_col at the root to tip_col at the point.
func claws(part: Sculpt.Part, tip: Vector3, dir: Vector3, length: float, base_col: Color, tip_col: Color) -> void:
	var d := dir.normalized()
	var side := d.cross(Vector3.UP)
	if side.length_squared() < 1e-6:
		side = Vector3.RIGHT
	side = side.normalized()
	for s: float in [1.0, -1.0]:
		var p1 := tip + d * length * 0.45 + side * s * length * 0.25
		var p2 := tip + d * length * 0.75 + side * s * length * 0.35 + Vector3.DOWN * length * 0.45
		var path := Sculpt.spline(PackedVector3Array([tip, p1, p2]), length * 0.15)
		var radii := PackedFloat32Array()
		var colors := PackedColorArray()
		for i in path.size():
			var t := float(i) / float(path.size() - 1)
			radii.append(lerpf(length * 0.16, 0.0, t))
			colors.append(base_col.lerp(tip_col, t))
		Sculpt.tube(part, GLOSS, path, radii, colors, 5, occluder, REACH)

# A spine standing out of a field's surface: from a point in the frame's local space (with y = 0), go out along -Y
# (or +Y, when dir points that way) to the surface, then grow a sharp cone along `dir` (local space), coloured from
# base_col at its root to tip_col at its point.
func add_spine(part: Sculpt.Part, xf: Transform3D, field: Callable, at: Vector3, dir: Vector3, length: float, radius: float,
		base_col: Color, tip_col: Color) -> void:
	var out := signf(dir.y)
	var start := xf * Vector3(at.x, out * 0.12, at.z)
	var inward := xf.basis * Vector3(0.0, -out, 0.0)
	var p := start
	for i in 48:
		var d: float = field.call(p)
		if d < 0.0006:
			break
		p += inward * maxf(d * 0.9, 0.0004)
	var axis := (xf.basis * dir).normalized()
	var base := p - axis * radius * 0.6
	Sculpt.spine(part, CUTICLE, base, p + axis * length, radius, base_col, tip_col, occluder, REACH)
