class_name SeedMeter
extends Control

# The dandelion seeds you carry for gliding (travel.gd), shown in the bottom left corner as little
# white puffs: a full puff for each seed you have, a faint outline for each empty slot.

var count := 0:
	set(v):
		if v != count:
			count = v
			pop = 1.0
			queue_redraw()
var slots := 3
var pop := 0.0   # a little swell when the count changes

const PUFF_R := 13.0
const GAP := 38.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	if pop > 0.0:
		pop = maxf(pop - delta * 3.0, 0.0)
		queue_redraw()

func _draw() -> void:
	for i in slots:
		var c := Vector2(PUFF_R + 4.0 + float(i) * GAP, PUFF_R + 4.0)
		var full := i < count
		var r := PUFF_R * (1.0 + (0.25 * pop if full and i == count - 1 else 0.0))
		# The seed's stalk, hanging below the puff.
		var stalk := Color(0.9, 0.88, 0.8, 0.95) if full else Color(1, 1, 1, 0.22)
		draw_line(c, c + Vector2(0, r * 1.3), Color(0, 0, 0, 0.5), 3.0, true)
		draw_line(c, c + Vector2(0, r * 1.3), stalk, 1.5, true)
		draw_circle(c + Vector2(0, r * 1.3), 2.0, stalk)
		if full:
			# A soft dark halo so it reads on bright ground, then the fine white hairs with a tuft at each tip.
			draw_circle(c, r + 2.0, Color(0, 0, 0, 0.28))
			for k in 16:
				var a := TAU * float(k) / 16.0
				var tip := c + Vector2(cos(a), sin(a)) * r
				draw_line(c, tip, Color(1, 1, 1, 0.9), 1.2, true)
				draw_circle(tip, 1.8, Color(1, 1, 1, 0.95))
			draw_circle(c, 2.5, Color(0.75, 0.62, 0.42))
		else:
			draw_arc(c, r, 0.0, TAU, 24, Color(1, 1, 1, 0.25), 1.5, true)
