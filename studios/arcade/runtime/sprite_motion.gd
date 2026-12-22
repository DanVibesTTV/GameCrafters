class_name SpriteMotion
extends RefCounted
## Picks the state a sprite shows (see SpriteFormat.STATES) from how its ship or
## enemy moves. It only watches the simulation, once per tick, and never
## changes it.
##
## Directions follow the picture: "forward" is where it faces, "left" and
## "right" are its sides. What a sprite was not drawn for shows its idle frames.

## Slower than this (pixels per tick) counts as standing still.
const STILL := 0.12
## Turning faster than this (radians per tick, smoothed) counts as turning.
const TURNING := 0.02
## A state stays for at least this many ticks, so pictures do not flicker.
const HOLD := 5

## Key of a ship or enemy -> {pos, heading, spin, state, since}
var _seen := {}
var _tick := 0


func state_of(key) -> String:
	return _seen[key]["state"] if _seen.has(key) else SpriteFormat.IDLE


## Watches one ship or enemy for this tick.
## [param front] and [param right]: unit vectors, where the picture's front and
## right side point. [param heading]: the angle it faces or aims at.
## [param drawn]: the states its sprite has.
func watch(key, pos: Vector2, front: Vector2, right: Vector2, heading: float, drawn: Array) -> void:
	if not _seen.has(key):
		_seen[key] = {"pos": pos, "heading": heading, "spin": 0.0, "state": SpriteFormat.IDLE, "since": -HOLD}
	var s: Dictionary = _seen[key]
	s["spin"] = lerpf(s["spin"], absf(angle_difference(s["heading"], heading)), 0.2)
	var wanted := pick(pos - s["pos"], front, right, s["spin"] > TURNING, drawn)
	s["pos"] = pos
	s["heading"] = heading
	s["tick"] = _tick
	if wanted != s["state"] and _tick - s["since"] >= HOLD:
		s["state"] = wanted
		s["since"] = _tick


## Call once per tick, after everything was watched. Forgets what is gone.
func next_tick() -> void:
	for key in _seen.keys():
		if _seen[key]["tick"] != _tick:
			_seen.erase(key)
	_tick += 1


## The best state of [param drawn] for a movement of [param step] in one tick.
static func pick(step: Vector2, front: Vector2, right: Vector2, turning: bool, drawn: Array) -> String:
	var ahead := step.dot(front)
	var side := step.dot(right)
	var wishes := []
	if absf(ahead) > STILL:
		wishes.append("forward" if ahead > 0 else "back")
	if absf(side) > STILL:
		wishes.insert(0 if absf(side) >= absf(ahead) * 0.9 else wishes.size(), "right" if side > 0 else "left")
	if turning:
		wishes.append("turn")
	for w in wishes:
		if w in drawn:
			return w
	return SpriteFormat.IDLE
