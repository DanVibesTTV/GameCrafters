class_name LevelMapView
extends Node2D
## The level map between two levels: the player moves on from the level just
## beaten to the next one and starts it with the fire button. One page shows a
## world, or nine levels.
##
## The runtime shows it on the game's screen and calls [method step] every tick,
## the editor uses it as a preview.

const FONT := preload("res://app/intro/VT323-Regular.ttf")
const COLUMNS := 3
const TILE := Vector2(38, 22)
## Room for the title above the levels, and for the text below them.
const TOP := 44.0
const BOTTOM := 62.0
## Ticks before the player sets off, and for the way.
const WAIT := 30
const WAY := 70
const CLEARED := Color("7ae582")
const NEXT := Color("ffd166")
const AHEAD := Color("6d7899")

## The player pressed fire at the next level.
var done := false

var _definition: Dictionary
var _art: GameArt
var _screen: Vector2
var _from := -1
var _to := 0
var _stats := {}
var _tick := 0
## The button may still be held from the level before.
var _released := false


## [param from] is the level just beaten and [param to] the next one, as places
## in the list. [param from] -1 shows the player standing at [param to].
## [param stats]: {"score", "lives"}, or {} to leave them out.
func setup(definition: Dictionary, art: GameArt, screen: Vector2, from: int, to: int, stats := {}) -> void:
	_definition = definition
	_art = art
	_screen = screen
	_from = from
	_to = to
	_stats = stats
	queue_redraw()


func step(controls: Dictionary) -> void:
	_tick += 1
	var pressed: bool = controls.get("fire", false)
	if not pressed:
		_released = true
	elif _released:
		_released = false
		# The first press skips the way, the next one starts the level.
		if arrived():
			done = true
		else:
			_tick = WAIT + WAY
	queue_redraw()


## True when the player stands at the next level.
func arrived() -> bool:
	return _from < 0 or _tick >= WAIT + WAY


## Where the levels of the page with level [param index] are on the screen:
## in rows from the bottom up, back and forth, so each is beside the one before.
static func places(definition: Dictionary, index: int, screen: Vector2) -> Array[Vector2]:
	var per_page := GameLevels.per_page(definition)
	var count := mini(per_page, GameLevels.list(definition).size() - index / per_page * per_page)
	var rows := ceili(float(count) / COLUMNS)
	var columns := mini(count, COLUMNS)
	var gap := Vector2(minf(88.0, screen.x / COLUMNS), minf(70.0, (screen.y - TOP - BOTTOM) / rows))
	var middle := Vector2(screen.x / 2.0, (TOP + screen.y - BOTTOM) / 2.0)
	var out: Array[Vector2] = []
	for i in count:
		var row := i / COLUMNS
		var column := i % COLUMNS if row % 2 == 0 else COLUMNS - 1 - i % COLUMNS
		out.append((middle + Vector2(column - (columns - 1) / 2.0, (rows - 1) / 2.0 - row) * gap).floor())
	return out


func _draw() -> void:
	if _definition.is_empty():
		return
	var per_page := GameLevels.per_page(_definition)
	var first := _to / per_page * per_page
	var spots := places(_definition, _to, _screen)
	_draw_ground()
	for i in spots.size() - 1:
		_draw_way(spots[i], spots[i + 1], first + i < _to)
	for i in spots.size():
		_draw_level(spots[i], first + i)
	_draw_player(spots, first)
	_draw_texts(first)


func _draw_ground() -> void:
	draw_rect(Rect2(Vector2.ZERO, _screen), Color("10142b"))
	for x in range(8, int(_screen.x), 16):
		for y in range(8, int(_screen.y), 16):
			draw_rect(Rect2(x, y, 1, 1), Color(1, 1, 1, 0.12))


func _draw_way(from: Vector2, to: Vector2, walked: bool) -> void:
	var steps := int(from.distance_to(to) / 6.0)
	for i in range(1, steps):
		draw_rect(Rect2(from.lerp(to, float(i) / steps).floor() - Vector2(1, 1), Vector2(2, 2)), NEXT if walked else Color(AHEAD, 0.7))


func _draw_level(at: Vector2, index: int) -> void:
	var color := CLEARED if index < _to else (NEXT if index == _to else AHEAD)
	var box := Rect2(at - TILE / 2.0, TILE)
	draw_rect(Rect2(box.position + Vector2(0, 3), box.size), Color("070917"))
	draw_rect(box, Color("10142b").lerp(color, 0.28))
	if index == _to and arrived() and (_tick / 16) % 2 == 0:
		draw_rect(box, Color(NEXT, 0.25))
	draw_rect(box.grow(-0.5), color, false, 1.0)
	_text(Vector2(box.position.x, at.y + 5), GameLevels.number(_definition, index), color.lightened(0.35), box.size.x)


func _draw_player(spots: Array[Vector2], first: int) -> void:
	var to := spots[_to - first]
	# From another page, the player comes in from the left.
	var from := to if _from < 0 else (spots[_from - first] if _from >= first else Vector2(-24, to.y))
	var part := 1.0 if _from < 0 else smoothstep(0.0, 1.0, clampf(float(_tick - WAIT) / WAY, 0.0, 1.0))
	var at := from.lerp(to, part)
	var moving := part > 0.0 and part < 1.0
	if not _art.walks:
		var way := (to - from).angle() if moving and to != from else -PI / 2
		_art.draw_player(self, at + Vector2(0, -21 + roundf(sin(_tick * 0.08))), 1.0 if _art.has_player_sprite() else 2.0, _tick, way)
		return
	var feet := at + Vector2(0, -TILE.y / 2.0 + 4)
	draw_set_transform(feet, 0.0, Vector2(1, 0.4))
	draw_circle(Vector2.ZERO, 9, Color(0, 0, 0, 0.5))
	draw_set_transform(Vector2.ZERO)
	_art.draw_fighter(self, "", "walk" if moving else "idle", _tick / 5 % 6 if moving else _tick / 24 % 2, feet,
		-1.0 if moving and to.x < from.x else 1.0, Color.WHITE, 1.0, "", _tick, "forward" if moving else SpriteFormat.IDLE)


func _draw_texts(first: int) -> void:
	var title := "LEVEL MAP"
	if GameLevels.in_worlds(_definition):
		title = "WORLD %d" % (first / GameLevels.per_page(_definition) + 1)
	_text(Vector2(0, 32), title, Color.WHITE, _screen.x, 32)
	var name: String = GameLevels.list(_definition)[_to]["name"]
	var y := _screen.y - 34
	_text(Vector2(0, y), "LEVEL " + GameLevels.number(_definition, _to) if name == "" else GameLevels.number(_definition, _to) + "  " + name.to_upper(), NEXT, _screen.x)
	if arrived() and (_tick / 24) % 2 == 0:
		_text(Vector2(0, y + 14), "PRESS FIRE" if not _art.walks else "PRESS HIT", Color.WHITE, _screen.x)
	if not _stats.is_empty():
		_text(Vector2(6, _screen.y - 5), "SCORE %07d" % _stats["score"], Color("b9c9eb"), _screen.x - 12, 16, HORIZONTAL_ALIGNMENT_LEFT)
		_text(Vector2(6, _screen.y - 5), "LIVES %d" % _stats["lives"], Color("b9c9eb"), _screen.x - 12, 16, HORIZONTAL_ALIGNMENT_RIGHT)


func _text(at: Vector2, text: String, color: Color, width: float, size := 16, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	draw_string_outline(FONT, at.floor(), text, align, width, size, 4, Color("070917"))
	draw_string(FONT, at.floor(), text, align, width, size, color)
