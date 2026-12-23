class_name PinballCabinet
extends RefCounted
## The machine around a table: the outer shell, the plunger with its launcher
## lane, and the one-way gate at the lane's end. All of it follows from the
## table's "shell" and "plunger" settings, for the simulation, the art and the
## editor alike.
##
## The shell is a line through points, from the bottom left over the top to the
## bottom right, with rounded corners. It is open at the bottom: that is the
## drain. Where the shell runs close beside the lane, it is the lane's outer
## wall. A plunger anywhere else gets walls of its own.

const BOTTOM := PinballParts.SIZE.y
## The shell keeps this far from the picture's edge, so its wall can be seen.
const EDGE := 4
const MAX_ROUND := 156
const MIN_POINTS := 3
const MAX_POINTS := 24
## From the middle of the lane to its walls.
const LANE_HALF := 13.0
## A shell this near to the lane's middle serves as its outer wall.
const NEAR := 33.0
const MIN_LANE := 40
## How far above the inner wall the gate reaches at a lane with walls of its own.
const GATE_RISE := 26.0
## A plunger lower than this has a lane that runs off the table.
const OPEN_BELOW := 480.0

## Shells to start from: id -> label, points and rounding.
const SHELLS := {
	"round": {"label": "Round top", "round": 156, "points": [[4, 560], [4, 4], [316, 4], [316, 560]]},
	"soft": {"label": "Soft corners", "round": 60, "points": [[4, 560], [4, 4], [316, 4], [316, 560]]},
	"cut": {"label": "Cut corners", "round": 16, "points": [[4, 560], [4, 110], [96, 4], [224, 4], [316, 110], [316, 560]]},
	"peak": {"label": "Pointed top", "round": 50, "points": [[4, 560], [4, 112], [160, 4], [316, 112], [316, 560]]},
	"slant": {"label": "Slanted top", "round": 110, "points": [[4, 560], [4, 150], [120, 4], [316, 4], [316, 560]]},
	"waist": {"label": "Waist", "round": 110, "points": [[4, 560], [4, 450], [30, 340], [4, 220], [4, 4], [316, 4], [316, 560]]},
}
const PLUNGERS := {
	"right": {"label": "Right side", "x": 303, "y": 520, "top": 165},
	"left": {"label": "Left side", "x": 17, "y": 520, "top": 165},
}

## Where a ball waits on the plunger.
var launch: Vector2
var lane_top: float
## 1 if the table lies right of the lane, -1 if it lies left of it.
var inward: float
## The lane's wall on the table's side.
var inner_x: float
var outer_x: float
var shell_is_wall: bool
var lane_bottom: float
## Where a ball sits is a bit above the plunger's tip.
var plunger_y: float
## From the lane's inner wall up to the outer one.
var gate: PackedVector2Array
## The shell with its corners rounded.
var shell: PackedVector2Array
## The middle between the shell and the lane, above the drain.
var center_x: float


func _init(table: Dictionary) -> void:
	shell = outline(table["shell"])
	var plunger: Dictionary = table["plunger"]
	launch = Vector2(plunger["x"], plunger["y"])
	lane_top = plunger["top"]
	plunger_y = launch.y + 10.0
	inward = 1.0 if launch.x < PinballParts.SIZE.x / 2.0 else -1.0
	inner_x = launch.x + inward * LANE_HALF
	outer_x = launch.x - inward * LANE_HALF
	shell_is_wall = maxf(_shell_beside(lane_top), _shell_beside(launch.y)) < NEAR
	lane_bottom = BOTTOM + 30.0 if launch.y > OPEN_BELOW else launch.y + 34.0
	var from := Vector2(inner_x, lane_top)
	var up := Vector2(-inward, -1.0).normalized()
	gate = PackedVector2Array([from, Vector2(outer_x, lane_top - GATE_RISE)])
	if shell_is_wall:
		var hit := _first_hit(from, from + up * 90.0)
		gate[1] = hit if hit != Vector2.INF else from + up * 36.0
	var left := EDGE + 0.0
	var right := PinballParts.SIZE.x - EDGE
	for i in shell.size() - 1:
		if maxf(shell[i].y, shell[i + 1].y) >= 470.0 and minf(shell[i].y, shell[i + 1].y) <= 470.0:
			var x := lerpf(shell[i].x, shell[i + 1].x, inverse_lerp(shell[i].y, shell[i + 1].y, 470.0)) if shell[i].y != shell[i + 1].y else shell[i].x
			if x < PinballParts.SIZE.x / 2.0:
				left = maxf(left, x)
			else:
				right = minf(right, x)
	if lane_bottom > BOTTOM:
		if inward > 0.0:
			left = maxf(left, inner_x)
		else:
			right = minf(right, inner_x)
	center_x = roundf((left + right) / 2.0)


## The shell's corners, rounded.
static func outline(p_shell: Dictionary) -> PackedVector2Array:
	var points := PackedVector2Array()
	for p in p_shell["points"]:
		points.append(Vector2(p[0], p[1]))
	var line := PackedVector2Array([Vector2(points[0].x, BOTTOM + 30.0)])
	for i in range(1, points.size() - 1):
		var at := points[i]
		var back := points[i - 1] - at
		var on := points[i + 1] - at
		var bend := PI - absf(back.angle_to(on))
		if bend < 0.02 or bend > PI - 0.02 or p_shell["round"] < 1:
			line.append(at)
			continue
		var cut := minf(float(p_shell["round"]) * tan(bend / 2.0), minf(back.length(), on.length()) / 2.0)
		var radius := cut / tan(bend / 2.0)
		var middle := at + (back.normalized() + on.normalized()).normalized() * sqrt(cut * cut + radius * radius)
		var from := at + back.normalized() * cut - middle
		var turn := from.angle_to(at + on.normalized() * cut - middle)
		var steps := maxi(1, ceili(absf(turn) / (PI / 32.0) - 0.01))
		for s in steps + 1:
			line.append(middle + from.rotated(turn * s / steps))
	line.append(Vector2(points[-1].x, BOTTOM + 30.0))
	return line


## Every wall of the machine, one line each. The gate is not one of them.
func walls() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = [shell]
	var inner := PackedVector2Array([Vector2(inner_x, lane_top), Vector2(inner_x, lane_bottom)])
	var outer := PackedVector2Array([Vector2(outer_x, lane_bottom), gate[1]])
	if lane_bottom > BOTTOM:
		out.append(inner)
		if not shell_is_wall:
			out.append(outer)
	elif shell_is_wall:
		inner.append(Vector2(launch.x - inward * _shell_beside(lane_bottom), lane_bottom))
		out.append(inner)
	else:
		inner.append_array(outer)
		out.append(inner)
	return out


func in_lane(at: Vector2) -> bool:
	if at.y <= lane_top or at.y > lane_bottom + 40.0 or (at.x - inner_x) * inward >= 0.0:
		return false
	return shell_is_wall or (at.x - outer_x) * inward > 0.0


## True once a ball is clear of the gate, on the table's side.
func past_gate(at: Vector2) -> bool:
	var up := (gate[1] - gate[0]).normalized().orthogonal()
	if up.y > 0.0:
		up = -up
	return (at.x - inner_x) * inward > PinballParts.BALL_RADIUS or (at - gate[0]).dot(up) > PinballParts.BALL_RADIUS + PinballParts.WALL / 2.0


## True for a point inside the shell.
func contains(at: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(at, shell)


## What is wrong with the shell or the plunger's place, or "".
static func problem(table: Dictionary) -> String:
	var points: Array = table["shell"]["points"]
	for i in points.size() - 1:
		for k in range(i + 2, points.size() - 1):
			if Geometry2D.segment_intersects_segment(_point(points[i]), _point(points[i + 1]), _point(points[k]), _point(points[k + 1])) != null:
				return "The shell crosses itself. Drag its points apart."
	if points[0][0] >= points[-1][0]:
		return "The shell's left and right ends have changed places."
	var plunger: Dictionary = table["plunger"]
	if plunger["y"] - plunger["top"] < MIN_LANE:
		return "The plunger's lane is too short. Drag its upper end up."
	var cabinet := PinballCabinet.new(table)
	var room := PinballParts.BALL_RADIUS + PinballParts.WALL / 2.0
	for y in range(int(cabinet.lane_top - GATE_RISE), int(cabinet.launch.y) + 1, 4):
		var at := Vector2(cabinet.launch.x, y)
		if not cabinet.contains(at) or PinballParts.to_line(cabinet.shell, at) < room:
			return "The plunger's lane doesn't fit inside the shell. Move the plunger, its upper end or the shell."
	return ""


## Shortens the plunger's lane until it fits the shell. Leaves it alone if no length does.
static func fit_lane(table: Dictionary) -> void:
	var plunger: Dictionary = table["plunger"]
	var top := int(plunger["top"])
	while problem(table) != "":
		if plunger["y"] - plunger["top"] - 5 < MIN_LANE:
			plunger["top"] = top
			return
		plunger["top"] += 5


## The preset a shell or plunger is, or "" for one made by hand.
static func preset_of(settings: Dictionary, presets: Dictionary) -> String:
	for id in presets:
		if presets[id].keys().all(func(k): return k == "label" or str(_whole(settings[k])) == str(presets[id][k])):
			return id
	return ""


static func _whole(value):
	return value.map(_whole) if value is Array else int(value)


static func preset(presets: Dictionary, id: String) -> Dictionary:
	var out: Dictionary = presets[id].duplicate(true)
	out.erase("label")
	return out


## Moves a place for the plunger flush against the shell if it is close to it.
func snapped_to_shell(at: Vector2) -> Vector2:
	for side in [-1.0, 1.0]:
		var hit := _first_hit(at, at + Vector2(side * NEAR, 0))
		if hit != Vector2.INF:
			return Vector2(roundf(hit.x - side * LANE_HALF), at.y)
	return at


## How far the shell is from the lane's middle, on the lane's outer side.
func _shell_beside(y: float) -> float:
	var from := Vector2(launch.x, y)
	var hit := _first_hit(from, from + Vector2(-inward * PinballParts.SIZE.x, 0))
	return absf(hit.x - launch.x) if hit != Vector2.INF else INF


func _first_hit(from: Vector2, to: Vector2) -> Vector2:
	var best := Vector2.INF
	for i in shell.size() - 1:
		var hit = Geometry2D.segment_intersects_segment(from, to, shell[i], shell[i + 1])
		if hit != null and (best == Vector2.INF or from.distance_to(hit) < from.distance_to(best)):
			best = hit
	return best


static func _point(p: Array) -> Vector2:
	return Vector2(p[0], p[1])
