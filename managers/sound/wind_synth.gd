extends RefCounted
## The rushing wind you hear when you move fast (speed_feel.gd). Built to sound like air going
## past you, not like breath on a microphone:
## - no deep rumble (a high-pass takes out everything under about 130 Hz, which is the "thump"
##   of wind on a mic),
## - a different noise in each ear, so it sounds wide and all around you instead of inside your head,
## - a broad roar in the middle range that rises in pitch and gets louder with speed,
## - a hiss of fine air on top that comes in as you go fast,
## - two faint narrow whistles that drift up and down with the gusts, the moan real wind has.

var rate := 22050.0
var level := 0.0       # how loud it is now (follows the target slowly so it never clicks)
var speed := 0.0       # 0..1, smoothed
var gust := 1.0        # slow random swell
var gust_to := 1.0
var gust_left := 0.0
var drift := 0.0       # slow wander of the whistle pitch

# Filter memory: for each of 6 bands and 2 ears, a "low" and a "band" value (see render).
# Bands: 0 high-pass, 1 roar, 2 upper roar, 3 hiss, 4 and 5 the whistles.
var z := PackedFloat64Array()

func _init(mix_rate: float) -> void:
	rate = mix_rate
	z.resize(26)   # 0..11 left ear, 12..23 right ear, 24..25 the top cut for each ear

static func coef(freq: float, rate_: float) -> float:
	return 2.0 * sin(PI * minf(freq, rate_ * 0.22) / rate_)

# Makes n stereo frames. target_speed is 0..1, target_level 0..max volume.
# Each band is a Chamberlin state-variable filter, written out inline because this runs
# thousands of times a second:  low += f*band;  high = x - low - q*band;  band += f*high.
func render(n: int, target_speed: float, target_level: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(n)
	if target_level < 0.0005 and level < 0.0005:
		level = 0.0
		return out   # silent: nothing to work out
	var dt := 1.0 / rate
	var f_hp := coef(130.0, rate)
	for i in n:
		speed += (target_speed - speed) * 0.00025
		level += (target_level - level) * 0.0003
		# Gusts: every second or two the wind leans to a new strength, smoothly.
		gust_left -= dt
		if gust_left <= 0.0:
			gust_left = randf_range(0.7, 2.2)
			gust_to = randf_range(0.65, 1.25)
		gust += (gust_to - gust) * 0.00012
		drift = clampf((drift + (randf() - 0.5) * 0.0004) * 0.99995, -0.3, 0.3)
		# Filter settings move with speed; they only need working out now and then.
		if i % 32 == 0:
			var s := speed * (0.8 + 0.2 * gust)
			_f_body = coef(lerpf(220.0, 620.0, s), rate)
			_f_body2 = coef(lerpf(520.0, 1300.0, s), rate)
			_soft = 1.0 - exp(-TAU * lerpf(1800.0, 3200.0, s) / rate)
			_f_hiss = coef(lerpf(2600.0, 4200.0, s), rate)
			var w1 := lerpf(520.0, 1250.0, s) * (1.0 + drift) * (0.92 + 0.08 * gust)
			_f_w1 = coef(w1, rate)
			_f_w2 = coef(w1 * 1.63, rate)
			_hiss_amt = smoothstep(0.35, 1.0, s) * 0.03
			_whistle_amt = smoothstep(0.45, 1.0, s) * 0.06 * gust
		var amp := level * gust * 1.05
		var frame := Vector2.ZERO
		for ch in 2:
			var o := ch * 12
			var x := randf() * 2.0 - 1.0
			# 0: high-pass the raw noise first, so there is no rumble anywhere.
			var low := z[o] + f_hp * z[o + 1]
			var clean := x - low - 1.2 * z[o + 1]
			z[o] = low
			z[o + 1] += f_hp * clean
			# 1: the roar, a wide soft band.
			low = z[o + 2] + _f_body * z[o + 3]
			var hi := clean - low - 1.1 * z[o + 3]
			z[o + 2] = low
			z[o + 3] += _f_body * hi
			var v := z[o + 3] * 1.5
			# 2: the upper roar.
			low = z[o + 4] + _f_body2 * z[o + 5]
			hi = clean - low - 1.4 * z[o + 5]
			z[o + 4] = low
			z[o + 5] += _f_body2 * hi
			v += z[o + 5] * 0.3
			# 3: hiss, the high part above the hiss filter.
			low = z[o + 6] + _f_hiss * z[o + 7]
			hi = clean - low - 1.0 * z[o + 7]
			z[o + 6] = low
			z[o + 7] += _f_hiss * hi
			v += hi * _hiss_amt
			# 4 and 5: two narrow whistles.
			low = z[o + 8] + _f_w1 * z[o + 9]
			hi = clean - low - 0.06 * z[o + 9]
			z[o + 8] = low
			z[o + 9] += _f_w1 * hi
			v += z[o + 9] * _whistle_amt
			low = z[o + 10] + _f_w2 * z[o + 11]
			hi = clean - low - 0.08 * z[o + 11]
			z[o + 10] = low
			z[o + 11] += _f_w2 * hi
			v += z[o + 11] * _whistle_amt * 0.6
			# A gentle top cut so the rush never turns into a harsh hiss.
			z[24 + ch] += (v - z[24 + ch]) * _soft
			frame[ch] = z[24 + ch] * amp
		out[i] = frame
	return out

var _f_body := 0.1
var _f_body2 := 0.2
var _f_hiss := 0.5
var _f_w1 := 0.2
var _f_w2 := 0.3
var _hiss_amt := 0.0
var _whistle_amt := 0.0
var _soft := 0.5
