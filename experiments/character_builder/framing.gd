class_name CharacterFraming
extends RefCounted
## Finds out how much room a figure needs, so that nothing is cut off.

## Free pixels at the edge: one of them is for the outline.
const EDGE := 2.0
## A portrait gets this much smaller at most. Taller hats lose their tip.
const SMALLEST_PORTRAIT := 0.8
## Radius of the head in a 64 pixel portrait. It is always the same, because the
## eyes and mouths in looks.json are drawn for this size.
const PORTRAIT_HEAD := 16.5

static var _scales := {}


## Directions of a shape: x to its front, y along it.
static func axes(part: Dictionary) -> Basis:
	var along: Vector3 = part["b"] - part["a"]
	var y := along.normalized()
	var front: Vector3 = part["front"]
	if along.length() < 0.6:
		# Hardly any length: the shape follows the body, not its tiny axis.
		y = Vector3(-front.y, front.x, 0)
	elif absf(y.dot(front)) > 0.95:
		front = Vector3(-front.y, front.x, 0)
	var z := front.cross(y).normalized()
	return Basis(y.cross(z), y, z)


static func camera(yaw: float, pitch: float) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, deg_to_rad(-pitch))


## What the shapes cover as seen by [param cam], in units, with y down like on a picture.
static func bounds(parts: Array, cam: Basis, groups := []) -> Rect2:
	var from := Vector2.INF
	var to := -Vector2.INF
	for p in parts:
		if not groups.is_empty() and not p["group"] in groups:
			continue
		var shape := axes(p)
		var end: Vector3 = p["a"] + shape.y * (p["b"] - p["a"]).dot(shape.y)
		for i in 2:
			var squash: Vector3 = p["squash"] if i == 0 else p.get("squash_end", p["squash"])
			if p.has("flat") and p["flat"][i] > 0:
				squash.y = 0.0
			var reach := Vector2(_reach(shape, squash, cam.x), _reach(shape, squash, cam.y))
			var middle: Vector3 = p["a"] if i == 0 else end
			var half: Vector2 = reach * (p["ra"] if i == 0 else p["rb"])
			var at := Vector2(middle.dot(cam.x), -middle.dot(cam.y))
			from = from.min(at - half)
			to = to.max(at + half)
	return Rect2(from, to - from)


static func _reach(shape: Basis, squash: Vector3, way: Vector3) -> float:
	return (Vector3(shape.x.dot(way), shape.y.dot(way), shape.z.dot(way)) * squash).length()


## How big a fighter may be so that all its poses fit. The same for every frame,
## or it would grow and shrink while it moves. 1 for nearly everyone.
static func fighter_scale(c: Dictionary, yaw: float, pitch: float, size: int, feet: Vector2) -> float:
	var key := [c.hash(), yaw, pitch, size, feet]
	if _scales.has(key):
		return _scales[key]
	if _scales.size() > 64:
		_scales.clear()
	var cam := camera(yaw, pitch)
	var out := 1.0
	for state in FighterTemplate.FRAMES:
		for f in FighterTemplate.FRAMES[state]:
			var room := bounds(CharacterTest.figure(c, f[0], f[1])["parts"], cam)
			out = minf(out, (size - EDGE * 2.0) / room.size.x)
			# On the ground there is only the room above the feet, plus one pixel for the shoes.
			var high := size - EDGE * 2.0 if f[0] in ["fall", "lie", "jump", "jump_kick"] else feet.y - EDGE + 1.0
			out = minf(out, high / room.size.y)
	_scales[key] = out
	return out


## How many whole pixels a frame has to move to be inside the picture.
static func nudge(room: Rect2, size: Vector2, feet: Vector2) -> Vector2:
	var out := Vector2.ZERO
	for i in 2:
		var low := feet[i] + room.position[i]
		var high := feet[i] + room.end[i]
		if low < EDGE:
			out[i] = ceilf(EDGE - low)
		elif high > size[i] - EDGE:
			out[i] = -ceilf(high - size[i] + EDGE)
	return out


## [scale, where the middle of the head goes] for a portrait: hair and headwear
## fit as well, and the shoulders may be cut off.
static func portrait(figure: Dictionary, head_r: float, size: float, yaw: float, pitch: float) -> Array:
	var head: Transform3D = figure["head"]
	var cam := camera(yaw, pitch)
	var parts: Array = figure["parts"].map(func(p):
		var q: Dictionary = p.duplicate()
		q["a"] -= head.origin
		q["b"] -= head.origin
		return q)
	var room := bounds(parts, cam, [CharacterTest.Group.HEAD, CharacterTest.Group.HAIR, CharacterTest.Group.HAT, CharacterTest.Group.BRIM])
	var scale := PORTRAIT_HEAD * size / 64.0 / head_r
	# The head may sit a little lower to make room for hair.
	var lowest := size * 0.66
	var fit := minf((size - EDGE * 2.0) / room.size.x, (lowest - EDGE) / -room.position.y)
	scale *= clampf(fit / scale, SMALLEST_PORTRAIT, 1.0)
	var middle := Vector2(0.5, 0.5) * size
	middle.y = clampf(EDGE - room.position.y * scale, middle.y, lowest)
	middle.x = clampf(middle.x, EDGE - room.position.x * scale, maxf(EDGE - room.position.x * scale, size - EDGE - room.end.x * scale))
	return [scale, middle.round()]
