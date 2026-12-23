class_name PinFlipper
extends RefCounted
## A flipper's outline and its swing. The angle is a function of time since the button was
## pressed, so every tick rate samples the same motion.

const LENGTH := 76.0
const BASE_RADIUS := 10.0
const TIP_RADIUS := 6.0
const REST := deg_to_rad(30.0)
const UP := deg_to_rad(-25.0)
const SWING_TIME := 0.035


## Outline for a flipper that points right (side 1) or left (side -1), around its pivot.
static func outline(side: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var tip := Vector2(LENGTH - TIP_RADIUS, 0)
	for i in 9:
		var a := -PI / 2.0 + PI * i / 8.0
		points.append((tip + Vector2.from_angle(a) * TIP_RADIUS) * Vector2(side, 1))
	for i in 9:
		var a := PI / 2.0 + PI * i / 8.0
		points.append(Vector2.from_angle(a) * BASE_RADIUS * Vector2(side, 1))
	return points


## 0 at rest, 1 fully up: constant acceleration, about 5 m/s at the tip at the end.
static func swing(seconds: float) -> float:
	var t := clampf(seconds / SWING_TIME, 0.0, 1.0)
	return t * t


static func angle(side: float, amount: float) -> float:
	return lerpf(REST, UP, amount) * side
