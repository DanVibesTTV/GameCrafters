class_name RampPath
extends RefCounted
## The shape of a ramp. A ball that enters at the first point climbs, rolls along
## the path above the table, and drops off at the last point.
##
## Only the climbing part stands on the table, so balls bounce off it. They pass
## under the rest.

## The longest a climb gets, in pixels along the path.
const CLIMB_LENGTH := 60.0
const MIN_LENGTH := 60.0

var line: PackedVector2Array
var length := 0.0
## From the middle of the path to the middle of a rail.
var half: float
var climb_length: float
## Distance along the path of every point of the line.
var _at: PackedFloat32Array


func _init(part: Dictionary) -> void:
	var points := PinballParts.wall_line(part)
	line = PackedVector2Array([points[0]])
	_at = PackedFloat32Array([0.0])
	for p in points:
		if p.distance_to(line[-1]) < 0.5:
			continue
		length += p.distance_to(line[-1])
		line.append(p)
		_at.append(length)
	half = (float(part["width"]) + PinballParts.WALL) / 2.0
	climb_length = minf(CLIMB_LENGTH, length / 2.0)


func direction(progress: float) -> Vector2:
	var i := _segment(progress)
	return (line[i + 1] - line[i]).normalized()


func point(progress: float) -> Vector2:
	var i := _segment(progress)
	return line[i].lerp(line[i + 1], clampf((progress - _at[i]) / (_at[i + 1] - _at[i]), 0.0, 1.0))


func _segment(progress: float) -> int:
	return clampi(_at.bsearch(progress, false) - 1, 0, line.size() - 2)


## How far along the path [param at] is. Looks only near [param before], so a
## path may cross itself.
func progress_of(at: Vector2, before: float) -> float:
	var best := INF
	var out := before
	for i in range(_segment(before - 40.0), _segment(before + 40.0) + 1):
		var on := Geometry2D.get_closest_point_to_segment(at, line[i], line[i + 1])
		if at.distance_squared_to(on) < best:
			best = at.distance_squared_to(on)
			out = _at[i] + line[i].distance_to(on)
	return out


## True if a ball rolled in through the mouth on its way from one place to the other.
func entered(from: Vector2, to: Vector2) -> bool:
	var into := direction(0.0)
	var a := (from - line[0]).dot(into)
	var b := (to - line[0]).dot(into)
	if a > 0.0 or b <= 0.0:
		return false
	return absf((from.lerp(to, a / (a - b)) - line[0]).dot(into.orthogonal())) < half


## The rails on both sides, open at both ends.
func rails() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for outline in Geometry2D.offset_polyline(line, half, Geometry2D.JOIN_ROUND, Geometry2D.END_BUTT):
		var n := outline.size()
		# Start behind an open end, so no rail is cut in two.
		var first := 0
		for i in n:
			if _is_open(outline[i], outline[(i + 1) % n]):
				first = i + 1
		var rail := PackedVector2Array([outline[first % n]])
		for k in n:
			var a := outline[(first + k) % n]
			var b := outline[(first + k + 1) % n]
			if _is_open(a, b):
				out.append(rail)
				rail = PackedVector2Array()
			rail.append(b)
		if rail.size() > 1:
			out.append(rail)
	return out


## True for the edge that would close one of the ends.
func _is_open(a: Vector2, b: Vector2) -> bool:
	for end in [[line[0], direction(0.0)], [line[-1], direction(length)]]:
		if [a, b].all(func(p): return absf((p - end[0]).dot(end[1])) < 0.6 and p.distance_to(end[0]) < half + 1.0) and a.distance_to(b) > half:
			return true
	return false


## The part that stands on the table: both sides of the climb, and a pointed
## back that balls roll off.
func foot() -> PackedVector2Array:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var steps := maxi(2, ceili(climb_length / 10.0))
	for i in steps + 1:
		var s := climb_length * i / steps
		var side := direction(maxf(s - 0.1, 0.0)).orthogonal() * half
		left.append(point(s) + side)
		right.append(point(s) - side)
	left.append(point(climb_length) + direction(climb_length) * half)
	right.reverse()
	left.append_array(right)
	return left
