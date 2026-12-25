extends RefCounted
## Touch controls in the pinball studio's flat playtest, and the nudge swipe.

var _check: Callable
var _root: Node


func run(check: Callable, root: Node, name: Callable) -> void:
	_check = check
	_root = root
	name.call("pinball_touch")
	await _test_playtest()


func _test_playtest() -> void:
	var editor: Control = load("res://studios/pinball/editor/pinball_editor.gd").new()
	editor.size = Vector2(1280, 690)
	_root.add_child(editor)
	await _root.get_tree().process_frame
	editor.store.start_new(StarterTable.new_document("empty"))
	_touch(editor, 0, Vector2(640, 20), true)
	_touch(editor, 0, Vector2(640, 20), false)
	editor._start_playtest()
	for i in 3:
		await _root.get_tree().process_frame
	var runtime: PinballRuntime = editor._runtime
	var sim := runtime.sim
	var table: Rect2 = editor._screen.get_global_rect()
	var left := Vector2(20, table.get_center().y)
	var list: Vector2 = editor._log_list.get_global_rect().get_center()
	var controls := func() -> Dictionary: return runtime.controls_provider.call()
	_check.call("lift it to launch" in editor._status.text, "started by finger, the hint is about fingers")

	for i in 240:
		if sim.ball_ready():
			break
		await _root.get_tree().physics_frame
	_touch(editor, 0, left, true)
	_check.call(controls.call()["launch"] and not controls.call()["left"], "a finger pulls the plunger back")
	for i in 60:
		await _root.get_tree().physics_frame
	_touch(editor, 0, left, false)
	for i in 6:
		await _root.get_tree().physics_frame
	_check.call(not sim.ball_ready() and sim.balls[0].body.linear_velocity.y < 0.0, "and lifting it launches the ball")

	sim.place_ball(sim.balls[0], Vector2(147, 200), Vector2.ZERO)
	_touch(editor, 0, left, true)
	_touch(editor, 1, list, true)
	var held: Dictionary = controls.call()
	_check.call(held["left"] and held["right"] and not held["launch"], "two thumbs hold both flippers, the right one on the event list")
	_touch(editor, 0, left, false)
	_check.call(not controls.call()["left"] and controls.call()["right"], "each lets go of its own")

	_drag(editor, 1, list + Vector2(table.size.x * 0.05, 0))
	_check.call(not _nudges(controls.call()), "a finger that trembles does not nudge")
	_drag(editor, 1, list + Vector2(table.size.x * 0.2, 0))
	var nudged: Dictionary = controls.call()
	_check.call(nudged["nudge_right"] and nudged["right"] and not nudged["nudge_left"] and not nudged["nudge_up"], "a quick swipe nudges, and the flipper stays up")
	_drag(editor, 1, list)
	_check.call(not _nudges(controls.call()), "once per finger")
	_touch(editor, 1, list, false)
	for swipe in [[Vector2(-1, 0), "nudge_left"], [Vector2(0, -1), "nudge_up"]]:
		_touch(editor, 0, left, true)
		_drag(editor, 0, left + swipe[0] * table.size.x * 0.2)
		_check.call(controls.call()[swipe[1]], "a swipe makes %s" % swipe[1])
		_touch(editor, 0, left, false)
	_touch(editor, 0, left, true)
	_drag(editor, 0, left + Vector2(0, table.size.x * 0.2))
	_check.call(not _nudges(controls.call()), "a swipe down does not")
	_touch(editor, 0, left, false)
	_touch(editor, 0, left, true)
	for i in 4:
		await _root.get_tree().create_timer(0.15).timeout
		_drag(editor, 0, left + Vector2(table.size.x * 0.06 * (i + 1), 0))
	_check.call(not _nudges(controls.call()), "nor does a slow slide")

	var score := Vector2(table.get_center().x, table.position.y + 10)
	_touch(editor, 2, score, true)
	_check.call(runtime.lifecycle.is_in(GameLifecycle.State.PAUSED) and editor._touch.is_empty(), "a tap on the score pauses, and lets go of everything")
	_touch(editor, 1, list, true)
	_check.call(runtime.lifecycle.is_in(GameLifecycle.State.PAUSED), "the event list can be scrolled while paused")
	_touch(editor, 2, table.get_center(), true)
	_check.call(runtime.lifecycle.is_in(GameLifecycle.State.RUNNING) and editor._touch.is_empty(), "a tap on the table goes on, without a flip")
	_touch(editor, 0, editor._restart_button.get_global_rect().get_center(), true)
	_check.call(editor._touch.is_empty(), "the Restart button is not a flipper")
	_touch(editor, 0, left, true)
	editor._restart_playtest()
	_check.call(editor._touch.is_empty(), "a restart lets go of everything")
	editor._stop_playtest()
	_touch(editor, 0, left, true)
	_check.call(editor._touch.is_empty(), "in the editor, touches are not for the table")

	var key := InputEventKey.new()
	key.keycode = KEY_F5
	key.pressed = true
	editor._input(key)
	editor._start_playtest()
	_check.call("Hold Space" in editor._status.text, "started by key, the hint is about keys")
	editor._stop_playtest()
	editor.queue_free()
	await _root.get_tree().process_frame


func _nudges(controls: Dictionary) -> bool:
	return controls["nudge_left"] or controls["nudge_right"] or controls["nudge_up"]


func _touch(editor: Control, finger: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = at
	event.pressed = pressed
	editor._input(event)


func _drag(editor: Control, finger: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = at
	editor._input(event)
