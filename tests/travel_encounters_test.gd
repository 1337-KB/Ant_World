extends SceneTree

const Encounters = preload("res://managers/travel_encounters.gd")

func _initialize() -> void:
	var encounters := Encounters.new()
	for i in 1000:
		encounters.attempted(true)
		if encounters.remaining < 300.0 or encounters.remaining > 480.0:
			fail("A successful encounter chose an interval outside 5-8 minutes.")
			return
	encounters.remaining = 300.0
	if encounters.advance(600.0, false) or encounters.remaining != 300.0:
		fail("Idle time advanced the encounter clock.")
		return
	if encounters.advance(299.0, true) or not encounters.advance(1.0, true):
		fail("The encounter was not due after five minutes of active travel.")
		return
	encounters.attempted(false)
	if encounters.remaining != 0.0 or encounters.advance(100.0, false):
		fail("An unsafe placement consumed the encounter or retried while idle.")
		return
	if encounters.advance(4.0, true) or not encounters.advance(1.0, true):
		fail("An unsafe placement was not retried after active travel resumed.")
		return
	encounters.attempted(true)
	var saved := encounters.save_state()
	var restored := Encounters.new()
	restored.restore_state(saved)
	if restored.remaining != encounters.remaining:
		fail("The encounter clock did not survive a save/restore.")
		return
	restored.restore_state({})
	if restored.remaining != encounters.remaining:
		fail("Loading an older save changed the initialized clock.")
		return
	print("[encounter-test] PASS")
	quit(0)

func fail(message: String) -> void:
	printerr("[encounter-test] FAIL: " + message)
	quit(1)
