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
const LAYER_HOLE_RADIUS := 11.0
const MAGNET_RADIUS := 12.0
const SLING := [Vector2(-16, -41), Vector2(-16, 21), Vector2(15, 42)]

const COLORS := {
	"red": Color("ff4d5e"), "orange": Color("ff9a3d"), "yellow": Color("ffe14d"), "green": Color("4de38a"),
	"blue": Color("4da6ff"), "purple": Color("b06bff"), "pink": Color("ff6bc4"), "white": Color("f2f4ff"),
}

const _SIDE := {"type": "enum", "values": ["left", "right"], "default": "left", "label": "Side"}
const _POWER := {"type": "int", "min": 20, "max": 200, "default": 100, "step": 5, "label": "Kick (%)"}
const _TURN := {"type": "int", "min": -180, "max": 180, "default": 0, "step": 5, "label": "Turned (°)"}
const _LAYER := {"type": "enum", "values": ["lower", "upper"], "labels": ["1 (table)", "2 (upper)"], "default": "lower", "label": "Layer"}
const _START := {"type": "enum", "values": ["off", "lit", "blinking"], "default": "off", "label": "At the start"}

## What a lamp can do. The order is that of [constant LAMP_STATES].
enum Lamp { OFF, LIT, BLINKING }
const LAMP_STATES := ["off", "lit", "blinking"]
## Settings that rules can change while playing, through the variable
## "kick.<name of the part>" and so on: name -> setting.
const LIVE := {"kick": "power", "hold": "hold", "direction": "angle", "pull": "pull"}
## Parts whose angle is only a direction. The others would have to move through the ball.
const WITH_DIRECTION := ["hole", "light", "picture"]
## Parts whose color rules can change. Ramps and floors are only drawn once.
const WITH_COLOR := ["bumper", "sling", "target", "one_way", "spinner", "rollover", "hole", "magnet", "layer_hole", "light", "text"]
## The "exit" of a hole that throws the ball out itself.
const NO_EXIT := "self"

## Kind -> label, tip and settings (specs as in BlockLibrary, plus "label" and "step").
## "when" names settings and the values they must have for this one to matter.
## "lamp": it can be lit, so rules and groups can use it.
## [method settings] adds the ones many kinds share: "layer" and "start".
const TYPES := {
	"wall": {"label": "Wall", "tip": "Click to add points. Right click or Enter finishes the wall.",
		"settings": {"curve": {"type": "bool", "default": false, "label": "Curved"}}},
	"ramp": {"label": "Ramp", "tip": "Click where the ball rolls in, then along its way. Right click or Enter ends it, and the ball drops off there.",
		"settings": {"curve": {"type": "bool", "default": true, "label": "Curved"},
			"width": {"type": "int", "min": 20, "max": 40, "default": 26, "label": "Width"},
			"climb": {"type": "int", "min": 0, "max": 200, "default": 40, "step": 10, "label": "Climb"},
			"from": {"type": "enum", "values": ["lower", "upper"], "labels": ["1 (table)", "2 (upper)"], "default": "lower", "label": "Starts on layer"},
			"to": {"type": "enum", "values": ["lower", "upper"], "labels": ["1 (table)", "2 (upper)"], "default": "lower", "label": "Ends on layer"}, "color": "blue"}},
	"floor": {"label": "Upper floor", "tip": "Layer 2 of the table. Click around its corners. Right click or Enter closes it. Balls get up there by a ramp that ends on layer 2.",
		"settings": {"edge": {"type": "enum", "values": ["open_bottom", "closed", "open"], "labels": ["Open below", "All around", "None"], "default": "open_bottom", "label": "Rail"},
			"clear": {"type": "int", "min": 0, "max": 80, "default": 20, "step": 5, "label": "See-through (%)"}, "color": "blue"}},
	"layer_hole": {"label": "Layer hole", "tip": "A hole in the upper floor. The ball drops straight down to layer 1.", "settings": {"color": "white"}},
	"flipper": {"label": "Flipper", "tip": "Moves with the left or the right flipper button.",
		"settings": {"side": _SIDE, "length": {"type": "int", "min": 25, "max": 70, "default": 45, "label": "Length"}, "angle": _TURN}},
	"bumper": {"label": "Bumper", "tip": "Kicks the ball away.",
		"settings": {"radius": {"type": "int", "min": 9, "max": 32, "default": 17, "label": "Size"}, "power": _POWER, "color": "red"}},
	"sling": {"label": "Slingshot", "tip": "Kicks the ball from its long side. Usually above the flippers.",
		"settings": {"side": _SIDE, "size": {"type": "int", "min": 40, "max": 200, "default": 100, "step": 5, "label": "Size (%)"}, "angle": _TURN,
			"power": _POWER, "color": "yellow"}},
	"target": {"label": "Target", "tip": "Lights up when it is hit. A drop target also sinks into the table.", "lamp": true,
		"settings": {"angle": {"type": "int", "min": 0, "max": 359, "default": 90, "step": 5, "label": "Angle"},
			"length": {"type": "int", "min": 10, "max": 40, "default": 20, "label": "Length"},
			"drop": {"type": "bool", "default": false, "label": "Drops when hit"}, "color": "orange"}},
	"one_way": {"label": "One-way wall", "tip": "Balls pass it the way the arrow points, and bounce off the other side.",
		"settings": {"angle": {"type": "int", "min": 0, "max": 359, "default": 270, "step": 5, "label": "Lets through to"},
			"length": {"type": "int", "min": 20, "max": 200, "default": 50, "step": 5, "label": "Length"}, "color": "pink"}},
	"rollover": {"label": "Rollover", "tip": "Lights up when the ball rolls over it.", "lamp": true, "settings": {"color": "green"}},
	"hole": {"label": "Hole", "tip": "Catches the ball, holds it, and throws it out again: one way, at random, or turned by a variable that your rules change. It can also send the ball out of another hole.",
		"settings": {"angle": {"type": "int", "min": 0, "max": 359, "default": 90, "step": 5, "label": "Throws to"},
			"aim": {"type": "enum", "values": ["one_way", "random", "variable"], "default": "one_way", "label": "Direction"},
			"spread": {"type": "int", "min": 5, "max": 180, "default": 45, "step": 5, "label": "Up to ± (°)", "when": {"aim": "random"}},
			"variable": {"type": "string", "default": "counter", "label": "Variable", "when": {"aim": "variable"}},
			"turn": {"type": "int", "min": -180, "max": 180, "default": 45, "step": 5, "label": "Turns per 1 (°)", "when": {"aim": "variable"}},
			"power": _POWER,
			"hold": {"type": "float", "min": 0.2, "max": 5.0, "default": 1.0, "step": 0.1, "label": "Holds (s)"},
			"exit": {"type": "hole", "default": NO_EXIT, "label": "Comes out of"}, "color": "purple"}},
	"spinner": {"label": "Spinner", "tip": "A plate on a wire. The ball rolls through and spins it, the faster the longer. Every half turn runs the rules for \"Spinner turns\".",
		"settings": {"angle": {"type": "int", "min": 0, "max": 359, "default": 0, "step": 5, "label": "Angle"},
			"length": {"type": "int", "min": 20, "max": 60, "default": 30, "label": "Length"},
			"ease": {"type": "int", "min": 20, "max": 200, "default": 100, "step": 10, "label": "Spins easily (%)"}, "color": "blue"}},
	"magnet": {"label": "Magnet", "tip": "Pulls balls in, holds one for a while and lets it go. Below 0% it pushes them away. Rules switch it on and off.",
		"settings": {"on": {"type": "bool", "default": true, "label": "On at the start"},
			"reach": {"type": "int", "min": 20, "max": 120, "default": 50, "step": 5, "label": "Reach"},
			"pull": {"type": "int", "min": -200, "max": 200, "default": 100, "step": 10, "label": "Pull (%)"},
			"hold": {"type": "float", "min": 0.2, "max": 10.0, "default": 2.0, "step": 0.1, "label": "Holds (s)"},
			"power": {"type": "int", "min": 0, "max": 200, "default": 0, "step": 5, "label": "Throws out (%)"}, "color": "red"}},
	"post": {"label": "Post", "tip": "A small rubber post the ball bounces off.",
		"settings": {"radius": {"type": "int", "min": 3, "max": 12, "default": 4, "label": "Size"}}},
	"light": {"label": "Light", "tip": "A lamp in the table. Rules turn it off, on, or make it blink.", "lamp": true,
		"settings": {"shape": {"type": "enum", "values": ["round", "arrow", "star"], "default": "round", "label": "Shape"},
			"angle": {"type": "int", "min": 0, "max": 359, "default": 0, "step": 5, "label": "Angle", "when": {"shape": "arrow"}}, "color": "yellow"}},
	"text": {"label": "Text", "tip": "Words or a value on the table, such as {score} or {time.Timer 1}. The arrow beside the text lists what can be shown.",
		"settings": {"text": {"type": "string", "default": "TEXT", "label": "Text", "max_length": 60, "values_in_braces": true},
			"size": {"type": "enum", "values": ["small", "medium", "large"], "default": "medium", "label": "Size"}, "angle": _TURN,
			"hide_zero": {"type": "bool", "default": false, "label": "Hide while its value is 0"}, "color": "yellow"}},
	"picture": {"label": "Picture", "tip": "A sprite from PixelStudio, painted on the table.", "settings": {"angle": _TURN}},
}
## Parts that can wear a PixelStudio sprite.
const WITH_SPRITE := ["bumper", "target", "rollover", "hole", "layer_hole", "post", "light", "picture"]
## The images a part can have. The last two are for lamps, and only used with the first.
const TEXT_SIZES := {"small": 16, "medium": 32, "large": 48}
const SPRITE_KEYS := ["sprite", "sprite_lit", "sprite_blinking"]


## The settings a kind of part has. A color setting is written short in TYPES.
static func settings(type: String) -> Dictionary:
	var out := {}
	var specs: Dictionary = TYPES[type]["settings"]
	for name in specs:
		out[name] = specs[name] if name != "color" else {"type": "enum", "values": COLORS.keys(), "default": specs[name], "label": "Color"}
	if has_lamp(type):
		out["start"] = _START
	if not type in ["ramp", "floor", "layer_hole"]:
		out["layer"] = _LAYER
	return out


## 0 for a part on the table, 1 for one on the upper floor. A ramp is where it starts.
static func level(part: Dictionary) -> int:
	match part["type"]:
		"floor", "layer_hole": return 1
		"ramp": return int(part["from"] == "upper")
	return int(part["layer"] == "upper")


## The variables that change this part while playing: "kick.Red bumper" -> its setting.
static func variables(part: Dictionary) -> Dictionary:
	var out := {}
	var specs: Dictionary = TYPES[part["type"]]["settings"]
	for kind in LIVE:
		if specs.has(LIVE[kind]) and (kind != "direction" or part["type"] in WITH_DIRECTION):
			out["%s.%s" % [kind, part["name"]]] = LIVE[kind]
	return out


## True for a variable name that means a part's setting.
static func is_live(variable: String) -> bool:
	return "." in variable and LIVE.has(variable.get_slice(".", 0))


## False for a setting that does nothing with the part's other settings.
static func matters(part: Dictionary, spec: Dictionary) -> bool:
	var when: Dictionary = spec.get("when", {})
	return when.keys().all(func(k): return part[k] == when[k])


static func has_lamp(type: String) -> bool:
	return TYPES.get(type, {}).get("lamp", false)


static func make(type: String, id: String, name: String, at: Vector2) -> Dictionary:
	var part := {"id": id, "type": type, "name": name, "x": roundi(at.x), "y": roundi(at.y)}
	var specs := settings(type)
	for s in specs:
		part[s] = specs[s]["default"]
	return part


## Walls, ramps and floors are lines through points. Everything else stands in one place.
static func is_line(type: String) -> bool:
	return type in ["wall", "ramp", "floor"]


## A wall, a ramp or a floor through [param points].
static func make_line(type: String, id: String, name: String, points: Array) -> Dictionary:
	var part := make(type, id, name, Vector2.ZERO)
	part.erase("x")
	part.erase("y")
	part["points"] = points.map(func(p): return [roundi(p.x), roundi(p.y)])
	return part


static func make_wall(id: String, name: String, points: Array, curve := false) -> Dictionary:
	return {"id": id, "type": "wall", "name": name, "curve": curve, "layer": "lower",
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


## The outline of an upper floor.
static func floor_outline(part: Dictionary) -> PackedVector2Array:
	return PackedVector2Array(part["points"].map(func(p): return Vector2(p[0], p[1])))


## The rails along an upper floor's edge, one line each. "open_bottom" leaves out
## the sides that face straight down, give or take 25 degrees.
static func floor_rails(part: Dictionary) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if part["edge"] == "open":
		return out
	var points := floor_outline(part)
	var n := points.size()
	var outward := -1.0 if Geometry2D.is_polygon_clockwise(points) else 1.0
	var railed := range(n).map(func(i):
		return part["edge"] == "closed" or ((points[(i + 1) % n] - points[i]).normalized().orthogonal() * outward).y < 0.9)
	# Start behind an open side, so no rail is cut in two.
	var first := railed.find(false) + 1
	var rail := PackedVector2Array([points[first % n]])
	for k in n:
		var i := (first + k) % n
		if railed[i]:
			rail.append(points[(i + 1) % n])
			continue
		if rail.size() > 1:
			out.append(rail)
		rail = PackedVector2Array([points[(i + 1) % n]])
	if rail.size() > 1:
		out.append(rail)
	return out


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
	return deg_to_rad(lerpf(FLIPPER_REST, FLIPPER_UP, swing) * side(part) + float(part["angle"]))


static func sling_points(part: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	var turn := deg_to_rad(part["angle"])
	for p: Vector2 in SLING:
		out.append(position(part) + (p * Vector2(side(part), 1) * float(part["size"]) / 100.0).rotated(turn))
	return out


## Out of the slingshot's kicking side.
static func sling_out(part: Dictionary) -> Vector2:
	var p := sling_points(part)
	return (p[2] - p[0]).normalized().orthogonal() * side(part)


## Where the grip that turns a part with the mouse is, or INF if it has none.
static func turn_grip(part: Dictionary) -> Vector2:
	match part["type"]:
		"flipper":
			return position(part) + Vector2((float(part["length"]) + 14.0) * side(part), 0).rotated(flipper_angle(part, 0.0))
		"sling":
			return position(part) + sling_out(part) * (20.0 + 14.0 * float(part["size"]) / 100.0)
		"target":
			return position(part) + Vector2.from_angle(deg_to_rad(part["angle"])) * (float(part["length"]) / 2.0 + 14.0)
		"hole", "one_way", "spinner":
			return position(part) + Vector2.from_angle(deg_to_rad(part["angle"])) * 32.0
		"light":
			if part["shape"] == "arrow":
				return position(part) + Vector2.from_angle(deg_to_rad(part["angle"])) * 26.0
		"text":
			return position(part) + Vector2.from_angle(deg_to_rad(float(part["angle"]) - 90.0)) * (text_size(part).y / 2.0 + 18.0)
		"picture":
			return position(part) + Vector2.from_angle(deg_to_rad(float(part["angle"]) - 90.0)) * 26.0
	if part.get("sprite", "") != "":
		return position(part) + Vector2.from_angle(deg_to_rad(float(part.get("sprite_angle", 0)) - 90.0)) * (radius(part) + 16.0)
	return Vector2.INF


static func _has_own_angle(part: Dictionary) -> bool:
	return part["type"] in ["flipper", "sling", "target", "one_way", "spinner", "hole", "text", "picture"] or part["type"] == "light" and part["shape"] == "arrow"


## The angle that [method turn] changes.
static func turned(part: Dictionary) -> int:
	return int(part["angle"] if _has_own_angle(part) else part.get("sprite_angle", 0))


## Turns a part by [param degrees], within what its angle setting allows. Its
## image turns with it. A round part only has its image to turn.
static func turn(part: Dictionary, degrees: int) -> void:
	if _has_own_angle(part):
		var low: int = settings(part["type"])["angle"]["min"]
		part["angle"] = wrapi(int(part["angle"]) + degrees, low, low + 360)
	if part.get("sprite", "") != "" and part["type"] != "picture":
		part["sprite_angle"] = wrapi(int(part.get("sprite_angle", 0)) + degrees, 0, 360)


## How far a part's image is turned, in degrees. [param angle] is its angle now.
static func image_angle(part: Dictionary, angle: float) -> float:
	if part["type"] == "picture":
		return angle
	return float(part.get("sprite_angle", 0)) + angle - float(part.get("angle", 0))


## A one-way wall from end to end, across the way it lets balls through.
static func one_way_line(part: Dictionary) -> PackedVector2Array:
	var along := Vector2.from_angle(deg_to_rad(part["angle"])).orthogonal() * float(part["length"]) / 2.0
	return PackedVector2Array([position(part) - along, position(part) + along])


## A spinner's wire from end to end. Balls roll through it either way.
static func spinner_line(part: Dictionary) -> PackedVector2Array:
	var along := Vector2.from_angle(deg_to_rad(part["angle"])) * float(part["length"]) / 2.0
	return PackedVector2Array([position(part) - along, position(part) + along])


## How much room a text takes, with sample values in it.
static func text_size(part: Dictionary) -> Vector2:
	return PinballText.size(PinballText.sample(part["text"]), TEXT_SIZES[part["size"]]).max(Vector2(8, 8))


static func text_outline(part: Dictionary) -> PackedVector2Array:
	var half := text_size(part) / 2.0
	return Transform2D(deg_to_rad(part["angle"]), position(part)) * PackedVector2Array([-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)])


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
		"one_way":
			return maxf(0.0, to_line(one_way_line(part), at) - WALL / 2.0)
		"spinner":
			return maxf(0.0, to_line(spinner_line(part), at) - WALL / 2.0)
		"text":
			return _to_outline(text_outline(part), at)
		"floor":
			return _to_outline(floor_outline(part), at)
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
		"layer_hole": return LAYER_HOLE_RADIUS
		"magnet": return MAGNET_RADIUS
		"light": return LIGHT_RADIUS
		"picture": return 12.0
	return float(part.get("radius", 8))


static func bounds(part: Dictionary) -> Rect2:
	var points := PackedVector2Array()
	match part["type"]:
		"wall", "ramp": points = wall_line(part)
		"floor": points = floor_outline(part)
		"text": points = text_outline(part)
		"one_way": points = one_way_line(part)
		"spinner": points = spinner_line(part)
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
		"wall", "one_way", "spinner": return box.grow(WALL / 2.0)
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
