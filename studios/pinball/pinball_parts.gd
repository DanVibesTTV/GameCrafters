class_name PinballParts
extends RefCounted
## What can stand on a pinball table: the kinds of parts, their settings, and
## their shapes. The simulation, the art and the editor all use this, so what
## you see is what the ball hits.
##
## Lengths are pixels of the table (one is about 1.7 mm of a real table), x goes
## right and y goes down. Angles are whole degrees, clockwise, 0 pointing right.

## The playfield. [PinballCabinet] is the machine around it.
const SIZE := Vector2(320, 560)
const BALL_RADIUS := 8.0
const WALL := 5.0

const FLIPPER_REST := 30.0
const FLIPPER_UP := -25.0
const FLIPPER_BASE := 6.0
const FLIPPER_TIP := 3.5
const TARGET_THICK := 5.0
const ROLLOVER_RADIUS := 8.0
const HOLE_RADIUS := 10.0
const LIGHT_RADIUS := 6.0
const SLING := [Vector2(-16, -41), Vector2(-16, 21), Vector2(15, 42)]

const COLORS := {
	"red": Color("ff4d5e"), "orange": Color("ff9a3d"), "yellow": Color("ffe14d"), "green": Color("4de38a"),
	"blue": Color("4da6ff"), "purple": Color("b06bff"), "pink": Color("ff6bc4"), "white": Color("f2f4ff"),
}

const _SIDE := {"type": "enum", "values": ["left", "right"], "default": "left", "label": "Side"}
const _POWER := {"type": "int", "min": 20, "max": 200, "default": 100, "step": 5, "label": "Kick (%)"}
const _ANGLE := {"type": "int", "min": 0, "max": 359, "default": 0, "step": 5, "label": "Angle"}

## Kind -> label, tip and settings (specs as in BlockLibrary, plus "label" and "step").
## "lamp": it can be lit, so rules and groups can use it.
const TYPES := {
	"wall": {"label": "Wall", "tip": "Click to add points. Right click or Enter finishes the wall.",
		"settings": {"curve": {"type": "bool", "default": false, "label": "Curved"}}},
	"ramp": {"label": "Ramp", "tip": "Click where the ball rolls in, then along its way. Right click or Enter ends it, and the ball drops off there.",
		"settings": {"curve": {"type": "bool", "default": true, "label": "Curved"},
			"width": {"type": "int", "min": 20, "max": 40, "default": 26, "label": "Width"},
			"climb": {"type": "int", "min": 0, "max": 200, "default": 40, "step": 10, "label": "Climb"}, "color": "blue"}},
	"flipper": {"label": "Flipper", "tip": "Moves with the left or the right flipper button.",
		"settings": {"side": _SIDE, "length": {"type": "int", "min": 25, "max": 70, "default": 45, "label": "Length"}}},
	"bumper": {"label": "Bumper", "tip": "Kicks the ball away.",
		"settings": {"radius": {"type": "int", "min": 9, "max": 32, "default": 17, "label": "Size"}, "power": _POWER, "color": "red"}},
	"sling": {"label": "Slingshot", "tip": "Kicks the ball from its long side. Usually above the flippers.",
		"settings": {"side": _SIDE, "power": _POWER, "color": "yellow"}},
	"target": {"label": "Target", "tip": "Lights up when it is hit. A drop target also sinks into the table.", "lamp": true,
		"settings": {"angle": {"type": "int", "min": 0, "max": 359, "default": 90, "step": 5, "label": "Angle"},
			"length": {"type": "int", "min": 10, "max": 40, "default": 20, "label": "Length"},
			"drop": {"type": "bool", "default": false, "label": "Drops when hit"}, "color": "orange"}},
	"rollover": {"label": "Rollover", "tip": "Lights up when the ball rolls over it.", "lamp": true, "settings": {"color": "green"}},
	"hole": {"label": "Hole", "tip": "Catches the ball, holds it, and throws it out again.",
		"settings": {"angle": {"type": "int", "min": 0, "max": 359, "default": 90, "step": 5, "label": "Throws to"}, "power": _POWER,
			"hold": {"type": "float", "min": 0.2, "max": 5.0, "default": 1.0, "step": 0.1, "label": "Holds (s)"}, "color": "purple"}},
	"post": {"label": "Post", "tip": "A small rubber post the ball bounces off.",
		"settings": {"radius": {"type": "int", "min": 3, "max": 12, "default": 4, "label": "Size"}}},
	"light": {"label": "Light", "tip": "A lamp in the table. Rules turn it on and off.", "lamp": true,
		"settings": {"shape": {"type": "enum", "values": ["round", "arrow", "star"], "default": "round", "label": "Shape"}, "angle": _ANGLE, "color": "yellow"}},
	"picture": {"label": "Picture", "tip": "A sprite from PixelStudio, painted on the table.", "settings": {}},
}
## Parts that can wear a PixelStudio sprite.
const WITH_SPRITE := ["bumper", "target", "rollover", "hole", "post", "light", "picture"]


## The settings a kind of part has. A color setting is written short in TYPES.
static func settings(type: String) -> Dictionary:
	var out := {}
	var specs: Dictionary = TYPES[type]["settings"]
	for name in specs:
		out[name] = specs[name] if name != "color" else {"type": "enum", "values": COLORS.keys(), "default": specs[name], "label": "Color"}
	return out


static func has_lamp(type: String) -> bool:
	return TYPES.get(type, {}).get("lamp", false)


static func make(type: String, id: String, name: String, at: Vector2) -> Dictionary:
	var part := {"id": id, "type": type, "name": name, "x": roundi(at.x), "y": roundi(at.y)}
	var specs := settings(type)
	for s in specs:
		part[s] = specs[s]["default"]
	return part


## Walls and ramps are lines through points. Everything else stands in one place.
static func is_line(type: String) -> bool:
	return type in ["wall", "ramp"]


## A wall or a ramp through [param points].
static func make_line(type: String, id: String, name: String, points: Array) -> Dictionary:
	var part := make(type, id, name, Vector2.ZERO)
	part.erase("x")
	part.erase("y")
	part["points"] = points.map(func(p): return [roundi(p.x), roundi(p.y)])
	return part


static func make_wall(id: String, name: String, points: Array, curve := false) -> Dictionary:
	return {"id": id, "type": "wall", "name": name, "curve": curve,
		"points": points.map(func(p): return [roundi(p.x), roundi(p.y)])}


static func position(part: Dictionary) -> Vector2:
	if is_line(part["type"]):
		return bounds(part).get_center()
	return Vector2(part["x"], part["y"])


static func move(part: Dictionary, by: Vector2) -> void:
	if is_line(part["type"]):
		for p in part["points"]:
			p[0] = int(p[0]) + roundi(by.x)
			p[1] = int(p[1]) + roundi(by.y)
		return
	part["x"] = int(part["x"]) + roundi(by.x)
	part["y"] = int(part["y"]) + roundi(by.y)


## 1 for the left side, -1 for the right one.
static func side(part: Dictionary) -> float:
	return 1.0 if part["side"] == "left" else -1.0


# --- Shapes --------------------------------------------------------------------------

## The line a wall or a ramp follows. A curved one runs smoothly through its points.
static func wall_line(part: Dictionary) -> PackedVector2Array:
	var points := PackedVector2Array()
	for p in part["points"]:
		points.append(Vector2(p[0], p[1]))
	if not part["curve"] or points.size() < 3:
		return points
	var line := PackedVector2Array([points[0]])
	for i in points.size() - 1:
		var before := points[maxi(i - 1, 0)]
		var after := points[mini(i + 2, points.size() - 1)]
		var steps := clampi(ceili(points[i].distance_to(points[i + 1]) / 10.0), 2, 16)
		for s in range(1, steps + 1):
			line.append(points[i].cubic_interpolate(points[i + 1], before, after, float(s) / steps))
	return line


## A flipper around its pivot, not turned yet.
static func flipper_outline(part: Dictionary) -> PackedVector2Array:
	var s := side(part)
	var tip := Vector2(float(part["length"]) - FLIPPER_TIP, 0)
	var out := PackedVector2Array()
	for i in 9:
		out.append((tip + Vector2.from_angle(-PI / 2.0 + PI * i / 8.0) * FLIPPER_TIP) * Vector2(s, 1))
	for i in 9:
		out.append(Vector2.from_angle(PI / 2.0 + PI * i / 8.0) * FLIPPER_BASE * Vector2(s, 1))
	return out


## [param swing]: 0 at rest, 1 all the way up.
static func flipper_angle(part: Dictionary, swing: float) -> float:
	return deg_to_rad(lerpf(FLIPPER_REST, FLIPPER_UP, swing)) * side(part)


static func sling_points(part: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in SLING:
		out.append(position(part) + p * Vector2(side(part), 1))
	return out


## Out of the slingshot's kicking side.
static func sling_out(part: Dictionary) -> Vector2:
	var p := sling_points(part)
	var out := (p[2] - p[0]).normalized().orthogonal()
	return out if out.y < 0.0 else -out


static func target_outline(part: Dictionary) -> PackedVector2Array:
	var along := Vector2.from_angle(deg_to_rad(part["angle"])) * float(part["length"]) / 2.0
	var across := along.normalized().orthogonal() * TARGET_THICK / 2.0
	var at := position(part)
	return PackedVector2Array([at - along - across, at + along - across, at + along + across, at - along + across])


## How far [param at] is from the part, for picking it with the mouse. 0 is on it.
static func distance(part: Dictionary, at: Vector2) -> float:
	match part["type"]:
		"wall":
			return maxf(0.0, to_line(wall_line(part), at) - WALL / 2.0)
		"ramp":
			return maxf(0.0, to_line(wall_line(part), at) - float(part["width"]) / 2.0 - WALL)
		"flipper":
			var tip := position(part) + Vector2(float(part["length"]) * side(part), 0).rotated(flipper_angle(part, 0.0))
			return maxf(0.0, to_line(PackedVector2Array([position(part), tip]), at) - FLIPPER_BASE)
		"sling":
			return _to_outline(sling_points(part), at)
		"target":
			return _to_outline(target_outline(part), at)
	return maxf(0.0, position(part).distance_to(at) - radius(part))


static func radius(part: Dictionary) -> float:
	match part["type"]:
		"rollover": return ROLLOVER_RADIUS
		"hole": return HOLE_RADIUS
		"light": return LIGHT_RADIUS
		"picture": return 12.0
	return float(part.get("radius", 8))


static func bounds(part: Dictionary) -> Rect2:
	var points := PackedVector2Array()
	match part["type"]:
		"wall", "ramp": points = wall_line(part)
		"sling": points = sling_points(part)
		"target": points = target_outline(part)
		"flipper":
			points = Transform2D(flipper_angle(part, 0.0), position(part)) * flipper_outline(part)
		_:
			return Rect2(position(part), Vector2.ZERO).grow(radius(part))
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	match part["type"]:
		"wall": return box.grow(WALL / 2.0)
		"ramp": return box.grow(float(part["width"]) / 2.0 + WALL)
	return box


static func to_line(line: PackedVector2Array, at: Vector2) -> float:
	var best := INF
	for i in line.size() - 1:
		best = minf(best, at.distance_to(Geometry2D.get_closest_point_to_segment(at, line[i], line[i + 1])))
	return best


static func _to_outline(points: PackedVector2Array, at: Vector2) -> float:
	if Geometry2D.is_point_in_polygon(at, points):
		return 0.0
	points.append(points[0])
	return to_line(points, at)
