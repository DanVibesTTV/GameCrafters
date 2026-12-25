class_name SolidMesh
extends RefCounted
## Collects simple solid shapes into one mesh, for the 3D view of a table.
## Places are the table's: x right, y down the table, and a height above it.

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()


static func at(p: Vector2, height: float) -> Vector3:
	return Vector3(p.x, height, p.y)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, color: Color) -> void:
	for p in [a, b, c, a, c, d]:
		_add(p, normal, color)


## An outline standing up from one height to another. [param side] is the color of its walls.
func prism(outline: PackedVector2Array, from: float, to: float, top: Color, side: Color) -> void:
	var triangles := Geometry2D.triangulate_polygon(outline)
	for i in triangles:
		_add(at(outline[i], to), Vector3.UP, top)
	var out := -1.0 if Geometry2D.is_polygon_clockwise(outline) else 1.0
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		if a.is_equal_approx(b):
			continue
		var normal := at((b - a).normalized().orthogonal() * out, 0.0)
		quad(at(a, from), at(b, from), at(b, to), at(a, to), normal, side)


func cylinder(middle: Vector2, radius: float, from: float, to: float, top: Color, side: Color, sides := 20) -> void:
	cone(middle, radius, radius, from, to, side, sides)
	disc(middle, radius, to, top, sides)


func disc(middle: Vector2, radius: float, height: float, color: Color, sides := 20) -> void:
	for i in sides:
		_add(at(middle, height), Vector3.UP, color)
		for k in [i, i + 1]:
			_add(at(middle + Vector2.from_angle(TAU * k / sides) * radius, height), Vector3.UP, color)


## The side of a cylinder that gets wider or narrower on its way up.
func cone(middle: Vector2, low: float, high: float, from: float, to: float, color: Color, sides := 20) -> void:
	var slope := (low - high) / (to - from)
	for i in sides:
		var a := Vector2.from_angle(TAU * i / sides)
		var b := Vector2.from_angle(TAU * (i + 1) / sides)
		quad(at(middle + a * low, from), at(middle + b * low, from), at(middle + b * high, to), at(middle + a * high, to),
			at((a + b).normalized(), slope).normalized(), color)


## A wall along a line, with round ends and corners.
func wall(line: PackedVector2Array, width: float, from: float, to: float, top: Color, side: Color) -> void:
	for i in line.size():
		cylinder(line[i], width / 2.0, from, to, top, side, 8)
		if i == 0 or line[i].distance_to(line[i - 1]) < 0.1:
			continue
		var across := (line[i] - line[i - 1]).normalized().orthogonal() * width / 2.0
		prism(PackedVector2Array([line[i - 1] - across, line[i] - across, line[i] + across, line[i - 1] + across]), from, to, top, side)


func build() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if _points.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _add(point: Vector3, normal: Vector3, color: Color) -> void:
	_points.append(point)
	_normals.append(normal)
	_colors.append(color)
