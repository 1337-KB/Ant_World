class_name TunnelShapes
extends RefCounted

# The shapes you can dig tunnels in. Each is a flat outline (its cross-section, looking down the tunnel), pushed
# along the way you aim. The outline is a 2D signed distance: negative inside, positive outside, in world units,
# for a point (x right, y up) on the cut face, at dig size r.
#
#   round  the original: a ball (a smooth round tube as you dig along)
#   box    a square with slightly softened corners
#   star   a five-pointed star, one point straight up
#   moon   a crescent moon, opening to the right
#
# The ground is sampled once per unit, so sharp points come out a little rounded; the star reads best at the
# larger dig sizes.

const NAMES := ["round", "box", "star", "moon"]
const LABELS := ["Round", "Box", "Star", "Moon"]

static func sdf(shape: String, x: float, y: float, r: float) -> float:
	match shape:
		"box":
			var s := r * 0.92
			var c := r * 0.12
			var qx := absf(x) - (s - c)
			var qy := absf(y) - (s - c)
			return Vector2(maxf(qx, 0.0), maxf(qy, 0.0)).length() + minf(maxf(qx, qy), 0.0) - c
		"star":
			return star5(Vector2(x, y), r * 1.3, 0.5)
		"moon":
			return moon(Vector2(x, y), r * 0.62, r * 1.08, r * 0.92)
	return Vector2(x, y).length() - r

# A five-pointed star of outer radius r; rf sets how deep the dips between the points go (Inigo Quilez's sdStar5).
static func star5(p: Vector2, r: float, rf: float) -> float:
	var k1 := Vector2(0.809016994375, -0.587785252292)
	var k2 := Vector2(-k1.x, k1.y)
	p.x = absf(p.x)
	p -= 2.0 * maxf(k1.dot(p), 0.0) * k1
	p -= 2.0 * maxf(k2.dot(p), 0.0) * k2
	p.x = absf(p.x)
	p.y -= r
	var ba := rf * Vector2(-k1.y, k1.x) - Vector2(0, 1)
	var h := clampf(p.dot(ba) / ba.dot(ba), 0.0, r)
	return (p - ba * h).length() * signf(p.y * ba.x - p.x * ba.y)

# A crescent: a disc of radius ra with a disc of radius rb, d to the right, bitten out of it (Inigo Quilez's sdMoon).
static func moon(p: Vector2, d: float, ra: float, rb: float) -> float:
	p.y = absf(p.y)
	var a := (ra * ra - rb * rb + d * d) / (2.0 * d)
	var b := sqrt(maxf(ra * ra - a * a, 0.0))
	if d * (p.x * b - p.y * a) > d * d * maxf(b - p.y, 0.0):
		return (p - Vector2(a, b)).length()
	return maxf(p.length() - ra, -((p - Vector2(d, 0)).length() - rb))

# The outline as a polygon (for the see-through preview of what you will dig).
static func outline(shape: String, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	match shape:
		"box":
			var s := r * 0.92
			pts = PackedVector2Array([Vector2(-s, -s), Vector2(s, -s), Vector2(s, s), Vector2(-s, s)])
		"star":
			var ro := r * 1.3
			for i in 10:
				var a := PI * 0.5 + TAU * float(i) / 10.0
				var rr := ro if i % 2 == 0 else ro * 0.5 * 0.95
				pts.append(Vector2(cos(a), sin(a)) * rr)
		"moon":
			var d := r * 0.62
			var ra := r * 1.08
			var rb := r * 0.92
			var a := (ra * ra - rb * rb + d * d) / (2.0 * d)
			var b := sqrt(maxf(ra * ra - a * a, 0.0))
			var t_out := atan2(b, a)                   # where the two circles cross, on the big one
			var t_in := atan2(b, a - d)                # and on the bitten-out one
			for i in 25:                               # the outer edge, round the left from the top horn
				var t := lerpf(t_out, TAU - t_out, float(i) / 24.0)
				pts.append(Vector2(cos(t), sin(t)) * ra)
			for i in 25:                               # the inner edge, back up from the bottom horn
				var t := lerpf(TAU - t_in, t_in, float(i) / 24.0)
				pts.append(Vector2(d, 0) + Vector2(cos(t), sin(t)) * rb)
		_:
			for i in 24:
				var a := TAU * float(i) / 24.0
				pts.append(Vector2(cos(a), sin(a)) * r)
	return pts
