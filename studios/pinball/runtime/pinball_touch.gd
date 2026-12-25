class_name PinballTouch
extends RefCounted
## Touch controls for a pinball table, for every host that shows one: the left
## and the right half are the flipper buttons. While a ball waits on the plunger,
## a finger anywhere pulls it back, and lifting it launches. A quick swipe left,
## right or up nudges. A tap on the score display pauses.
##
## The host says which touches belong to the table, and mixes [method add_to]
## into the runtime's controls.

## A swipe crosses this much of the table's width within this time.
const SWIPE := 0.12
const SWIPE_MS := 200

## Fingers on the table: index -> {"control", "trail"}. The trail is where the
## finger was lately, as [time, place], and empty once it can't nudge.
var _fingers := {}
var _nudges := {}


func clear() -> void:
	_fingers.clear()
	_nudges.clear()


func is_empty() -> bool:
	return _fingers.is_empty()


## A finger goes down. [param table] is where the table's picture is, with the
## score display, in the same coordinates as [param at].
func press(finger: int, at: Vector2, table: Rect2, runtime: PinballRuntime) -> void:
	if at.y < table.position.y + PinballRuntime.DISPLAY_HEIGHT * table.size.y / runtime.screen.y:
		runtime.pause()
	elif runtime.sim.ball_ready():
		_fingers[finger] = {"control": "launch", "trail": []}
	else:
		_fingers[finger] = {"control": "left" if at.x < table.get_center().x else "right", "trail": [[Time.get_ticks_msec(), at]]}


## A finger moves. It keeps its flipper up, and nudges once if it is quick.
func drag(finger: int, at: Vector2, table: Rect2) -> void:
	var trail: Array = _fingers.get(finger, {}).get("trail", [])
	if trail.is_empty():
		return
	var now := Time.get_ticks_msec()
	trail.append([now, at])
	while now - int(trail[0][0]) > SWIPE_MS:
		trail.pop_front()
	var way: Vector2 = at - trail[0][1]
	if way.length() < table.size.x * SWIPE:
		return
	if absf(way.x) > absf(way.y):
		_nudges["nudge_left" if way.x < 0.0 else "nudge_right"] = true
	elif way.y < 0.0:
		_nudges["nudge_up"] = true
	else:
		return
	trail.clear()


func lift(finger: int) -> void:
	_fingers.erase(finger)


## Adds what the fingers hold to [param controls]. A nudge lasts for one call.
func add_to(controls: Dictionary) -> Dictionary:
	for finger: Dictionary in _fingers.values():
		controls[finger["control"]] = true
	controls.merge(_nudges, true)
	_nudges.clear()
	return controls
