class_name ScrollFrame
extends RefCounted
## Turns the field to match a game's scroll direction ("field.scroll").
##
## Every shooter is stored and simulated the same way: the ship flies towards
## y = 0 of a 240 x 320 field. An "up" game shows that field as it is. A
## "right" game (a side-scroller) shows it turned by 90 degrees, 320 x 240, so
## field up is screen right and field right is screen down. Only what the
## player sees and steers goes through here; the simulation and the rules never
## need to know.
##
## A Wave Survival game ("none") has a square field that never scrolls. Its
## screen has a strip above the field for score, wave and lives, because ship
## and enemies use the whole map.
##
## A beat 'em up ("walk") has a field as long as its stage. The screen shows the
## part of it that starts at [member camera].

const UP := "up"
const RIGHT := "right"
const NONE := "none"
const WALK := "walk"
const SCROLLS := [UP, RIGHT, NONE, WALK]

## The field of a scrolling game as the simulation knows it.
const FIELD := Vector2(ArcadeFormat.FIELD_WIDTH, ArcadeFormat.FIELD_HEIGHT)

## True for a side-scroller.
var sideways := false
## True for Wave Survival.
var still := false
## True for a beat 'em up.
var walking := false
## Beat 'em up: how far along the stage the left edge of the screen is.
var camera := 0.0

## Height of the strip above a Wave Survival field.
const STRIP := 16
const STAGE := Vector2(BrawlerFormat.SCREEN)
const ARENA := Vector2(ArcadeFormat.ARENA_SIZE, ArcadeFormat.ARENA_SIZE)


func _init(definition: Dictionary = {}) -> void:
	sideways = is_sideways(definition)
	still = is_still(definition)
	walking = is_walking(definition)


static func is_still(definition: Dictionary) -> bool:
	return definition.get("field", {}).get("scroll", UP) == NONE


static func is_sideways(definition: Dictionary) -> bool:
	return definition.get("field", {}).get("scroll", UP) == RIGHT


static func is_walking(definition: Dictionary) -> bool:
	return definition.get("field", {}).get("scroll", UP) == WALK


## Size of the game's screen in pixels.
func screen_size() -> Vector2:
	if still:
		return ARENA + Vector2(0, STRIP)
	if walking:
		return STAGE
	return Vector2(FIELD.y, FIELD.x) if sideways else FIELD


## Where a point of the field is on the screen.
func to_screen(pos: Vector2) -> Vector2:
	if still:
		return pos + Vector2(0, STRIP)
	if walking:
		return pos - Vector2(camera, 0)
	return Vector2(FIELD.y - pos.y, pos.x) if sideways else pos


## Where a rectangle of the field is on the screen.
func rect_to_screen(r: Rect2) -> Rect2:
	if still or walking:
		return Rect2(to_screen(r.position), r.size)
	return Rect2(FIELD.y - r.end.y, r.position.x, r.size.y, r.size.x) if sideways else r


## Which point of the field is at a point of the screen.
func to_field(pos: Vector2) -> Vector2:
	if still:
		return pos - Vector2(0, STRIP)
	if walking:
		return pos + Vector2(camera, 0)
	return Vector2(pos.y, FIELD.y - pos.x) if sideways else pos


## Turns the player's controls (screen directions) into field directions.
func to_field_controls(controls: Dictionary) -> Dictionary:
	if not sideways:
		return controls
	var turned := controls.duplicate()
	turned["x"] = float(controls.get("y", 0.0))
	turned["y"] = -float(controls.get("x", 0.0))
	return turned
