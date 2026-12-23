class_name PinWorld
extends Node
## What both physics engines offer to the test. Lengths are millimetres, y points down,
## angles are radians as in Godot 2D. Each subclass converts to its engine's own units.

enum Ccd { OFF, RAY, SHAPE }

const BALL_RADIUS := 13.5
const BALL_MASS := 0.08
const FRICTION := 0.3
const LAYER_TABLE := 1
const LAYER_BALL := 2

## Emitted when a ball starts touching a named part.
signal touched(ball: int, part: String)


static func make(engine: String) -> PinWorld:
	return PinWorld2D.new() if engine == "2d" else PinWorld3D.new()


func set_gravity(_mm_per_s2: float) -> void: pass
func add_polygon(_points: PackedVector2Array, _bounce: float, _part: String = "") -> void: pass
func add_circle(_center: Vector2, _radius: float, _bounce: float, _part: String = "") -> void: pass
func add_flipper(_points: PackedVector2Array, _pivot: Vector2, _angle: float) -> int: return 0
func turn_flipper(_id: int, _angle: float) -> void: pass
func add_ball(_position: Vector2, _velocity: Vector2, _ccd: Ccd, _balls_collide: bool = false) -> int: return 0
func ball_position(_id: int) -> Vector2: return Vector2.ZERO
func ball_velocity(_id: int) -> Vector2: return Vector2.ZERO
func place_ball(_id: int, _position: Vector2, _velocity: Vector2) -> void: pass
func set_ball_velocity(_id: int, _velocity: Vector2) -> void: pass


## A wall of the given thickness along a line.
func add_wall(a: Vector2, b: Vector2, thickness: float, bounce: float, part: String = "") -> void:
	var n := (b - a).normalized().orthogonal() * thickness * 0.5
	add_polygon(PackedVector2Array([a + n, b + n, b - n, a - n]), bounce, part)
