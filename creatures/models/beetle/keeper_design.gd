extends "res://creatures/models/beetle/beetle_design.gd"

# The Keeper of the Stones: the beetle that guards the highlands relic. Black, heavy and old, its whole back armoured
# in rough, overlapping scales like weathered slate, two blunt horns thrust forward from its shield, saw-toothed jaws,
# and eyes that glow red from under a heavy brow (the eye surface is given its glow in play: beetle_model.gd).
# It keeps the ground beetle's frame (legs, shell and head pivots), so it walks, charges, rears and rolls as every
# beetle does (beetle.gd).

const COAL := Color(0.034, 0.032, 0.034)      # the black of the armour
const SLATE := Color(0.105, 0.098, 0.094)     # worn scale edges, a dull grey-black
const DEEP := Color(0.012, 0.011, 0.012)      # the gaps between scales
const EMBER := Color(0.55, 0.05, 0.02)        # the eyes (lit in play)

# The scales: rows SCALE_ROW apart down the back, SCALE_COL apart across, every other row shifted half a scale, each
# a plate that rises toward its back edge and stands proud of the one behind it.
const SCALE_ROW := 0.115
const SCALE_COL := 0.125
const SCALE_LIFT := 0.034

func specs() -> Array:
	var list := [
		{"name": "shell", "pivot": SHELL_PIVOT, "parent": "", "field": shell_field, "look": shell_look,
			"box": AABB(Vector3(-1.3, 0.3, -1.05), Vector3(2.6, 1.36, 2.72)), "h": 0.0125},
		{"name": "abdomen", "pivot": Vector3.ZERO, "parent": "", "field": abdomen_field, "look": abdomen_look,
			"box": AABB(Vector3(-0.88, 0.32, -0.82), Vector3(1.76, 0.61, 2.21)), "h": 0.019},
		{"name": "pronotum", "pivot": Vector3.ZERO, "parent": "", "field": pronotum_field, "look": pronotum_look,
			"box": AABB(Vector3(-1.2, 0.4, -2.47), Vector3(2.4, 1.46, 2.02)), "h": 0.011},
		{"name": "head", "pivot": HEAD_PIVOT, "parent": "", "field": head_field, "look": head_look,
			"box": AABB(Vector3(-0.56, 0.4, -2.08), Vector3(1.12, 0.58, 0.85)), "h": 0.0095, "extras": head_extras},
	]
	list.append({"name": "jaw", "pivot": Vector3(0.24, 0.62, -1.86), "parent": "head", "pair": true, "extras": jaw_part})
	list.append({"name": "antenna", "pivot": Vector3(0.36, 0.66, -1.84), "parent": "head", "pair": true, "extras": antenna_part})
	for part in ["front", "middle", "hind"]:
		var i := ["front", "middle", "hind"].find(part)
		var leg: Dictionary = walking[i]
		for bone in ["femur", "tibia", "tarsus"]:
			var pivot: Vector3 = leg["hip"] if bone == "femur" else (leg["knee"] if bone == "tibia" else leg["ankle"])
			list.append({"name": part + "_" + bone, "pivot": pivot, "parent": "", "pair": true,
				"extras": leg_part.bind(i, bone)})
	return list

func look() -> Dictionary:
	return {"cuticle": {"roughness": 0.66, "specular_level": 0.32, "pearl": 0.0, "sheen": 0.015,
		"clearcoat_amount": 0.06, "sss_strength": 0.02, "transmit_color": Color(0.12, 0.04, 0.03),
		"transmit_boost": 0.0, "inner_light": 0.0, "micro_scale": 22.0, "micro_strength": 0.75},
		"gloss": {"roughness": 0.3, "clearcoat_amount": 0.35}}

# ---------- The scales ----------

# Height of the scale armour at a point given as (across, along) on the surface, and how near the point is to a scale's
# edge (for the darker seams): returns Vector2(height, seam 0..1).
func scales(u: float, v: float) -> Vector2:
	var best := -1.0
	var seam := 1.0
	var row0 := roundi(v / SCALE_ROW)
	for row in range(row0 - 1, row0 + 2):
		var shift := 0.5 * SCALE_COL if row % 2 != 0 else 0.0
		var col0 := roundi((u - shift) / SCALE_COL)
		for col in range(col0 - 1, col0 + 2):
			var cu := float(col) * SCALE_COL + shift
			var cv := float(row) * SCALE_ROW
			var jitter := noise.get_noise_2d(float(col) * 3.7, float(row) * 5.3)
			var du := (u - cu) / (SCALE_COL * 0.62)
			var dv := (v - cv) / (SCALE_ROW * 0.78)
			var r := sqrt(du * du + dv * dv)
			if r >= 1.0:
				continue
			# Rises from the front (low, tucked under the scale ahead) to a thick back edge, then drops away.
			var rise := smoothstep(-1.0, 0.75, dv)
			var dome := sqrt(maxf(1.0 - r * r, 0.0))
			var hgt := SCALE_LIFT * (0.75 + 0.35 * jitter) * rise * pow(dome, 0.35)
			hgt += 0.006 * noise.get_noise_2d(u * 61.0, v * 61.0)   # pitted, weathered
			# Scales behind overlap scales ahead (the higher row wins), like slates on a roof.
			var key := hgt + float(row) * 0.0001
			if key > best:
				best = key
				seam = smoothstep(0.7, 1.0, r)
	return Vector2(maxf(best, 0.0), seam if best > 0.0 else 1.0)

# Where a point of a domed part lies on its surface, as (across, along): across measured round the dome from its
# middle line, so the scales wrap over the sides instead of stretching.
static func dome_uv(q: Vector3, lift: float) -> Vector2:
	return Vector2(atan2(q.x, q.y + lift) * (0.75 + lift * 0.3), q.z)

# ---------- The shell (wing cases) ----------

func shell_field(p: Vector3) -> float:
	var radii := Vector3(0.94, 0.6, 1.25)
	var q := p - Vector3(0, 0.92, 0.24)
	var d := Sculpt.ellipsoid(q, radii)
	# A flatter, broad-shouldered top, and a hint of a keel down the middle, so it reads heavy, not round.
	d = Sculpt.smax(d, q.y - 0.52, 0.12)
	var top := smoothstep(-0.2, 0.05, q.y)
	d -= 0.018 * exp(-pow(q.x / 0.05, 2.0)) * top            # the raised seam between the two wing cases
	d += 0.012 * exp(-pow((absf(q.x) - 0.04) / 0.012, 2.0)) * top   # the cut beside it
	# Two rows of blunt knobs along each wing case.
	var uv := dome_uv(q, 0.3)
	for ridge: float in [0.3, 0.62]:
		var along := fposmod(q.z + 1.4, 0.3) / 0.3 - 0.5
		d -= 0.045 * exp(-pow((absf(uv.x) - ridge) / 0.05, 2.0)) * exp(-pow(along / 0.18, 2.0)) * top * smoothstep(1.2, 0.6, absf(q.z))
	if absf(d) < 0.08:
		d -= scales(uv.x, uv.y).x * smoothstep(-0.35, -0.05, q.y)
	# A row of thorns along each wing case's outer rim, and a heavy spike at each shoulder.
	var rim := smoothstep(0.7, 0.98, absf(q.x) / radii.x) * smoothstep(0.1, -0.12, q.y) * smoothstep(1.15, 0.7, absf(q.z))
	d -= 0.075 * rim * pow(maxf(0.0, sin(q.z * 15.0 + 0.6)), 3.0)
	for side: float in [1.0, -1.0]:
		d = Sculpt.smin(d, Sculpt.round_cone(p, Vector3(side * 0.78, 1.12, -0.72), Vector3(side * 1.08, 1.3, -0.82), 0.14, 0.012), 0.06)
	return d * 0.85

func shell_look(p: Vector3, _n: Vector3) -> Array:
	var q := p - Vector3(0, 0.92, 0.24)
	var uv := dome_uv(q, 0.3)
	var sc := scales(uv.x, uv.y)
	var c := COAL.lerp(SLATE, smoothstep(0.012, SCALE_LIFT, sc.x) * 0.8)     # the worn back edges catch the light
	c = c.lerp(DEEP, sc.y * 0.7)
	c = c.lerp(DEEP, exp(-pow(q.x / 0.02, 2.0)) * smoothstep(-0.1, 0.1, q.y))
	return [shade(c, p, 0.12), CUTICLE]

# ---------- The shield behind the head (pronotum), with its horns ----------

const HORN_ROOT := Vector3(0.34, 1.02, -1.2)

func horn_path(side: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3(side * 0.3, 1.02, -1.08), Vector3(side * 0.42, 1.26, -1.42),
		Vector3(side * 0.49, 1.56, -1.88), Vector3(side * 0.23, 1.48, -2.38)])

func pronotum_field(p: Vector3) -> float:
	var q := p - Vector3(0, 0.86, -1.0)
	var r := Vector3(0.98, 0.38, 0.52)
	var d := Sculpt.ellipsoid(q, r)
	d = Sculpt.smax(d, q.y - 0.27, 0.08)
	# A saw-toothed rim along each side, and a hooked point at each back corner.
	var side_band := smoothstep(0.65, 0.95, absf(q.x) / r.x) * smoothstep(0.15, -0.05, q.y)
	d -= 0.09 * side_band * maxf(0.0, sin(q.z * 24.0))
	for side: float in [1.0, -1.0]:
		d = Sculpt.smin(d, Sculpt.round_cone(p, Vector3(side * 0.78, 0.86, -0.72), Vector3(side * 1.12, 0.84, -0.5), 0.12, 0.015), 0.05)
	# The horns grow from the front of the shield, curving forward and in, ridged along their length.
	for side: float in [1.0, -1.0]:
		var path := horn_path(side)
		var h := 1e6
		for k in path.size() - 1:
			var t := float(k) / float(path.size() - 1)
			var r1 := lerpf(0.245, 0.028, pow(t, 0.7))
			var r2 := lerpf(0.245, 0.028, pow(float(k + 1) / float(path.size() - 1), 0.7))
			h = minf(h, Sculpt.round_cone(p, path[k], path[k + 1], r1, r2))
		h -= 0.012 * absf(sin(atan2(p.y - 1.05, p.x - side * 0.33) * 5.0))
		# Uneven chips in the outer ridges leave a worn edge.
		var chip := Vector3(0.53 * side, 1.57, -1.89 + 0.08 * side)
		h = maxf(h, 0.074 - p.distance_to(chip))
		d = Sculpt.smin(d, h, 0.09)
	if absf(d) < 0.08:
		var uv := dome_uv(q, 0.2)
		d -= scales(uv.x * 1.1, uv.y * 1.15 + 0.31).x * 0.8 * smoothstep(-0.2, 0.05, q.y)
	return d

func pronotum_look(p: Vector3, _n: Vector3) -> Array:
	var q := p - Vector3(0, 0.86, -1.0)
	var c := COAL
	var horn := smoothstep(-1.3, -1.7, p.z) * smoothstep(0.85, 1.0, p.y)
	if p.z < -1.15 and p.y > 0.95:
		c = COAL.lerp(SLATE, 0.25 + 0.4 * smoothstep(-1.5, -1.95, p.z))   # polished by use at the horn tips
	else:
		var uv := dome_uv(q, 0.2)
		var sc := scales(uv.x * 1.1, uv.y * 1.15 + 0.31)
		c = COAL.lerp(SLATE, smoothstep(0.01, SCALE_LIFT, sc.x) * 0.75).lerp(DEEP, sc.y * 0.6 * (1.0 - horn))
	return [shade(c, p, 0.1), CUTICLE]

# ---------- The head ----------

func head_field(p: Vector3) -> float:
	var d := Sculpt.ellipsoid(p - Vector3(0, 0.7, -1.6), Vector3(0.44, 0.22, 0.36))
	# The heavy brow the eyes look out from under.
	for side: float in [1.0, -1.0]:
		d = Sculpt.smin(d, Sculpt.ellipsoid(p - Vector3(side * 0.27, 0.83, -1.62), Vector3(0.15, 0.06, 0.15)), 0.05)
		d = Sculpt.smax(d, -Sculpt.ellipsoid(p - Vector3(side * 0.39, 0.75, -1.66), Vector3(0.12, 0.1, 0.12)), 0.03)   # eye socket
	d = Sculpt.smin(d, Sculpt.ellipsoid(p - Vector3(0, 0.64, -1.86), Vector3(0.3, 0.1, 0.18)), 0.04)
	d += 0.006 * noise.get_noise_3dv(p * 40.0)   # pitted
	return d

func head_look(p: Vector3, _n: Vector3) -> Array:
	var c := COAL.lerp(SLATE, 0.25 * smoothstep(0.78, 0.9, p.y))
	return [shade(c.darkened(0.3 * smoothstep(0.66, 0.5, p.y)), p, 0.12), CUTICLE]

func jaw_part(part: Sculpt.Part) -> void:
	const side := 1.0
	var jaw := PackedVector3Array([Vector3(side * 0.24, 0.62, -1.86), Vector3(side * 0.33, 0.6, -2.05),
		Vector3(side * 0.26, 0.58, -2.26), Vector3(side * 0.06, 0.58, -2.36)])
	var path := Sculpt.spline(jaw, 0.02)
	var lengths := along(path)
	var total := lengths[lengths.size() - 1]
	var radii := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in path.size():
		var t := lengths[i] / total
		radii.append(lerpf(0.085, 0.012, pow(t, 0.8)))
		colors.append(COAL.lerp(SLATE, smoothstep(0.6, 1.0, t) * 0.6))
	Sculpt.tube(part, GLOSS, path, radii, colors, 10, occluder, REACH)
	for k in 4:
		var t := 0.3 + 0.15 * float(k)
		var at := path[int(t * float(path.size() - 1))]
		var inward := Vector3(-side, 0, -0.2).normalized()
		Sculpt.spine(part, GLOSS, at, at + inward * (0.07 - 0.01 * float(k)), 0.022, COAL, SLATE, occluder, REACH, 6)

func head_extras(part: Sculpt.Part) -> void:
	for side: float in [1.0, -1.0]:
		# The eyes, deep in their sockets under the brow: painted on the eye surface, which glows red in play.
		var eye := Vector3(side * 0.38, 0.75, -1.67)
		var eye_field := func(p: Vector3) -> float: return Sculpt.ellipsoid(p - eye, Vector3(0.085, 0.075, 0.095))
		Sculpt.sculpt(part, eye_field, AABB(eye - Vector3.ONE * 0.11, Vector3.ONE * 0.22), 0.008,
			func(_p: Vector3, _n: Vector3) -> Array: return [EMBER, EYE], occluder, REACH)
		var palp := PackedVector3Array([Vector3(side * 0.14, 0.56, -1.86), Vector3(side * 0.24, 0.48, -1.98),
			Vector3(side * 0.28, 0.46, -2.06)])
		beaded(part, palp, 0.026, 4, COAL.lerp(SLATE, 0.3), DEEP, 0.45)

func antenna_part(part: Sculpt.Part) -> void:
	# Short and elbowed, ending in a club of plates, held low.
	var antenna := PackedVector3Array([Vector3(0.36, 0.66, -1.84), Vector3(0.55, 0.67, -1.95),
		Vector3(0.66, 0.7, -2.06)])
	var tip := beaded(part, antenna, 0.03, 6, COAL.lerp(SLATE, 0.3), COAL, 0.7)
	for k in 3:
		var start := tip + Vector3(0.012 * float(k), 0, -0.012 * float(k))
		var end := start + Vector3(0.08 + 0.012 * float(k), 0.03 * float(k - 1), -0.07)
		Sculpt.tube(part, CUTICLE, PackedVector3Array([start, start.lerp(end, 0.55), end]),
			PackedFloat32Array([0.024, 0.032, 0.006]), PackedColorArray([COAL, SLATE, COAL]),
			8, occluder, REACH)

# ---------- Legs: thick, armoured, the tibiae saw-toothed ----------

func leg_part(part: Sculpt.Part, index: int, bone: String) -> void:
	var leg: Dictionary = walking[index]
	var a: Vector3 = leg["hip"] if bone == "femur" else (leg["knee"] if bone == "tibia" else leg["ankle"])
	var b: Vector3 = leg["knee"] if bone == "femur" else (leg["ankle"] if bone == "tibia" else leg["rest"])
	var radius := 0.14 if bone == "femur" else (0.1 if bone == "tibia" else 0.05)
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	var colors := PackedColorArray()
	for j in 21:
		var t := float(j) / 20.0
		points.append(a.lerp(b, t))
		var bulge := 0.68 + 0.4 * sin(PI * t)
		if bone == "tarsus":
			bulge *= 0.78 + 0.22 * sin(PI * fposmod(t * 5.0, 1.0))
		elif bone == "tibia":
			bulge *= lerpf(0.8, 1.25, t)   # widening to a spiked end, a digging leg
		radii.append(radius * bulge * lerpf(1.0, 0.8, t) * (1.0 + 0.06 * noise.get_noise_1d(t * 40.0 + float(index) * 9.0)))
		var joint := 1.0 - smoothstep(0.02, 0.14, minf(t, 1.0 - t))
		colors.append(COAL.lerp(SLATE, 0.18 * (1.0 - joint)).lerp(DEEP, joint * 0.7))
	Sculpt.tube(part, CUTICLE, points, radii, colors, 14, occluder, REACH)
	var dir := (b - a).normalized()
	var out := dir.cross(Vector3.UP).normalized()
	if bone == "tarsus":
		claws(part, b, dir, 0.12, COAL, SLATE)
	elif bone == "tibia":
		# Saw teeth down the outer edge and a crown of spurs at the end.
		for k in 7:
			var t := 0.18 + 0.11 * float(k)
			var at := a.lerp(b, t) + out * radius * lerpf(0.8, 1.2, t)
			var length := 0.05 + 0.03 * t
			Sculpt.spine(part, GLOSS, at, at + out * length + dir * length * 0.6, 0.022, COAL, SLATE, occluder, REACH, 6)
		for k in 3:
			var ang := TAU * float(k) / 3.0
			var radial := out.rotated(dir, ang)
			Sculpt.spine(part, GLOSS, b - dir * 0.02, b + dir * 0.09 + radial * 0.06, 0.02, COAL, SLATE, occluder, REACH, 6)
	else:
		# The femur: a few rough knobs.
		for k in 3:
			var at := a.lerp(b, 0.3 + 0.2 * float(k)) + Vector3.UP * radius * 0.85
			Sculpt.spine(part, CUTICLE, at, at + Vector3.UP * 0.04 + dir * 0.03, 0.03, COAL, SLATE, occluder, REACH, 6)
