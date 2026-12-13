extends SceneTree

# The wheel (ui/hotbar_arc.gd) has two tabs, Resources (the hotbar) and Paint (the dye colours), switched in a bar at
# its top by scrolling or by clicking a tab with its pointer. It opens on the tab you are using; a colour from the
# paint tab takes out the dye with that colour in the mix, and anything from the resources tab puts it away. Shift+P
# no longer takes out the dye, so it is free for other keys.

class TestMain extends Main:
	var buttons_seen := 0   # mouse buttons and scrolls that got past the wheel to the game's own controls
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			buttons_seen += 1
			return
		super._unhandled_input(event)

class TestAnt extends Ant:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func apply_role_look() -> void:
		pass
	func show_armor() -> void:
		pass

const Wheel := preload("res://ui/hotbar_arc.gd")

var failures: Array[String] = []
var game: TestMain
var wheel

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func button(index: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = true
	root.push_input(event, true)

# (In the viewport's own coordinates: a headless window is tiny and stretched, which would scale the motion.)
func move(by: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = by
	root.push_input(event, true)

func run() -> void:
	game = TestMain.new()
	root.add_child(game)
	game.ant = TestAnt.new()
	game.add_child(game.ant)
	game.ui.setup(game)
	game.storage_ui = StorageUI.new()
	game.crafting = Crafting.new()
	game.crafting.ant = game.ant
	game.add_child(game.crafting)   # builds the wheel
	game.paint = Painting.new()
	game.add_child(game.paint)
	game.paint.setup(game)
	wheel = game.crafting.arc
	wheel.paint = game.paint
	wheel.game = game
	game.crafting.slots[0] = "lamp"
	game.crafting.items["lamp"] = 1

	# Not painting: the wheel opens on the resources tab. Scrolling switches to paint and goes no further.
	wheel.open_ring()
	check(wheel.tab == Wheel.RESOURCES, "The wheel must open on the resources tab when you are not painting.")
	button(MOUSE_BUTTON_WHEEL_DOWN)
	check(wheel.tab == Wheel.PAINT, "Scrolling with the wheel open must switch to the paint tab.")
	button(MOUSE_BUTTON_WHEEL_UP)
	check(wheel.tab == Wheel.RESOURCES, "Scrolling back must switch to the resources tab.")
	check(game.buttons_seen == 0, "Scrolling with the wheel open must not also change the dig or brush size.")

	# The pointer reaches the paint tab in the bar above the ring, and a click there switches to it without digging.
	var goal: Vector2 = wheel.tab_rect(Wheel.PAINT).get_center()
	for i in 20:
		move(goal / 0.8 / 20.0)
	check(wheel.tab_at(wheel.aim) == Wheel.PAINT, "The pointer cannot reach the paint tab in the bar above the ring.")
	game.dig.dig_lock = false
	button(MOUSE_BUTTON_LEFT)
	check(wheel.tab == Wheel.PAINT, "Clicking the paint tab must switch to it.")
	check(game.buttons_seen == 0 and game.dig.dig_lock, "A click on a tab must not also dig.")
	check(not wheel.aimed and wheel.aim == Vector2.ZERO, "Switching tabs must set the pointer back to the middle.")

	# Taking a colour from the paint tab takes out the dye with that colour, hands empty.
	var rr: Array = wheel.radii()
	wheel.aim = Vector2(0.0, -(float(rr[0]) + float(rr[1])) * 0.5)   # the first pigment, at the top of the inner ring
	wheel.aimed = true
	wheel.close_ring(true)
	wheel.follow_paint()
	check(game.paint.on, "Taking a colour from the paint tab must take out the dye.")
	check(game.paint.mix == [Pigments.KINDS[0]], "The colour taken must go in the mix.")
	check(game.crafting.held_type() == "", "Taking out the dye must empty your hands.")

	# Painting: the wheel opens on the paint tab. Taking an item from the resources tab puts the dye away.
	wheel.open_ring()
	check(wheel.tab == Wheel.PAINT, "The wheel must open on the paint tab while you are painting.")
	button(MOUSE_BUTTON_WHEEL_UP)
	rr = wheel.radii()
	wheel.aim = Vector2(0.0, -(float(rr[0]) + float(rr[2])) * 0.5)   # slot 1, at the top
	wheel.aimed = true
	wheel.close_ring(true)
	game.crafting.follow_arc()
	check(not game.paint.on, "Taking something from the resources tab must put the dye away.")
	check(game.crafting.held_type() == "lamp", "The item taken from the resources tab must be in your hands.")

	# It opens on the tab you are using, not the one it showed last: here another tool (building, moulding or
	# planting) put the dye away just before the wheel opened.
	wheel.open_ring()
	button(MOUSE_BUTTON_WHEEL_DOWN)
	rr = wheel.radii()
	wheel.aim = Vector2(0.0, -(float(rr[0]) + float(rr[1])) * 0.5)
	wheel.aimed = true
	wheel.close_ring(true)
	game.paint.on = false
	wheel.open_ring()
	check(wheel.tab == Wheel.RESOURCES, "The wheel must open on the tab you are using, not the one it showed last.")
	wheel.close_ring(false)

	# Letting go of Alt with the pointer up by the tab bar takes nothing: it is not on the ring. (The bar is straight
	# above the top slot, the lamp, so with empty hands taking anything would show.)
	game.crafting.deselect()
	game.crafting.follow_arc()
	wheel.open_ring()
	goal = wheel.tab_rect(Wheel.PAINT).get_center()
	for i in 20:
		move(goal / 0.8 / 20.0)
	wheel.close_ring(true)
	game.crafting.follow_arc()
	check(not game.paint.on and game.crafting.held_type() == "", "Letting go of Alt over the tab bar must take nothing.")

	# Shift+P is free: it no longer takes out the dye (P alone is still the termite test key).
	var passive := TermiteSoldier.passive
	var key := InputEventKey.new()
	key.keycode = KEY_P
	key.pressed = true
	key.shift_pressed = true
	game._unhandled_input(key)
	check(not game.paint.on and TermiteSoldier.passive == passive, "Shift+P must do nothing now.")

	for property in game.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = game.get(property["name"])
			if value is Node and value.get_parent() == null:
				value.free()
	game.free()
	if failures.is_empty():
		print("[wheel-tabs-test] PASS")
	else:
		for failure in failures:
			printerr("[wheel-tabs-test] FAIL: ", failure)
	quit(0 if failures.is_empty() else 1)
