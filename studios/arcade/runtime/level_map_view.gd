class_name LevelMapView
extends Node2D
## The level map between two levels: the player moves on from the level just
## finished to the next one and starts it with the fire button. One page shows a
## world, or nine levels. A shortcut shows once the player has used it.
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
const SHORTCUT := Color("5fd3f3")

## The player pressed fire at the next level.
var done := false

var _definition: Dictionary
var _art: GameArt
var _screen: Vector2
var _from := -1
var _to := 0
var _stats := {}
## Finished levels, and ways to draw: those used, and all those through exits.
var _done := []
var _walked := []
var _shortcuts := []
## Where the levels of this page are: place in the list -> middle on the screen.
var _spots := {}
var _tick := 0
## The button may still be held from the level before.
var _released := false


## [param from] is the level just beaten and [param to] the next one, as places
## in the list. [param from] -1 shows the player standing at [param to].
## [param stats]: {"score", "lives"}, or {} to leave them out. [param done] and
## [param walked] are the ids of levels and [from, to] ways the player has been
## through. Without them, the map shows every shortcut and [param to] as reached
## by the straight way.
func setup(definition: Dictionary, art: GameArt, screen: Vector2, from: int, to: int, stats := {}, done := [], walked := []) -> void:
	_definition = definition
	_art = art
	_screen = screen
	_from = from
	_to = to
	_stats = stats
	_done = done
	_walked = walked
	_shortcuts = walked
	_spots = places(definition, to, screen)
	if stats.is_empty():
		_shortcuts = GameLevels.shortcuts(definition)
		var levels := GameLevels.list(definition)
		for i in ([from] if GameLevels.is_grid(definition) else range(to)):
			if i >= 0:
				_done.append(levels[i]["id"])
				_walked.append([levels[i]["id"], GameLevels.next_of(definition, levels[i]["id"])])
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


## Where the levels of the page with level [param index] are on the screen
## (place in the list -> middle). A line runs in rows from the bottom up, back
## and forth, so each level is beside the one before.
static func places(definition: Dictionary, index: int, screen: Vector2) -> Dictionary:
	var out := {}
	if GameLevels.is_grid(definition):
		var levels := GameLevels.list(definition)
		for i in levels.size():
			if GameLevels.page_of(definition, i) == GameLevels.page_of(definition, index):
				out[i] = spot(int(levels[i]["place"]) % GameLevels.PAGE, screen)
		return out
	var per_page := GameLevels.per_page(definition)
	var count := mini(per_page, GameLevels.list(definition).size() - index / per_page * per_page)
	var rows := ceili(float(count) / COLUMNS)
	var columns := mini(count, COLUMNS)
	var gap := Vector2(minf(88.0, screen.x / COLUMNS), minf(70.0, (screen.y - TOP - BOTTOM) / rows))
	var middle := Vector2(screen.x / 2.0, (TOP + screen.y - BOTTOM) / 2.0)
	for i in count:
		var row := i / COLUMNS
		var column := i % COLUMNS if row % 2 == 0 else COLUMNS - 1 - i % COLUMNS
		out[index / per_page * per_page + i] = (middle + Vector2(column - (columns - 1) / 2.0, (rows - 1) / 2.0 - row) * gap).floor()
	return out


## The middle of one of the nine places of a grid, counted from the lower left corner.
static func spot(place: int, screen: Vector2) -> Vector2:
	var gap := Vector2(minf(88.0, screen.x / COLUMNS), minf(70.0, (screen.y - TOP - BOTTOM) / 3.0))
	return (Vector2(screen.x / 2.0, (TOP + screen.y - BOTTOM) / 2.0) + Vector2(place % COLUMNS - 1, 1 - place / COLUMNS) * gap).floor()


## A point of the way between two levels of this page. It bends around a level in between.
func _on_way(from: Vector2, to: Vector2, part: float) -> Vector2:
	var side := Vector2.ZERO
	for at: Vector2 in _spots.values():
		if at != from and at != to and Geometry2D.get_closest_point_to_segment(at, from, to).distance_to(at) < 16.0:
			var across := (to - from).orthogonal().normalized()
			# Rather up or to the right, whichever way it goes.
			side = across * (44.0 if across.y < -0.5 or across.x > 0.5 else -44.0)
	return from.lerp(to, part) + side * 2.0 * part * (1.0 - part)


func _draw() -> void:
	if _definition.is_empty():
		return
	_draw_ground()
	if _stats.is_empty() and GameLevels.is_grid(_definition):
		# In the editor: free places, where levels can be dragged to.
		for i in GameLevels.PAGE:
			draw_rect(Rect2(spot(i, _screen) - TILE / 2.0, TILE), Color(AHEAD, 0.25), false, 1.0)
	var levels := GameLevels.list(_definition)
	var ways := _shortcuts.duplicate()
	for l in levels:
		for next in l["next"]:
			if not [l["id"], next] in ways:
				ways.append([l["id"], next])
	# Ways that were used lie over the others.
	for used in [false, true]:
		for way in ways:
			var from := GameLevels.index_of(_definition, way[0])
			var to := GameLevels.index_of(_definition, way[1])
			if (way in _walked) == used and _spots.has(from) and _spots.has(to):
				var straight: bool = GameLevels.next_of(_definition, way[0]) == way[1]
				_draw_way(_spots[from], _spots[to], NEXT if used else (Color(AHEAD, 0.7) if straight else Color(SHORTCUT, 0.8)))
	for i in _spots:
		_draw_level(_spots[i], i)
	_draw_player()
	_draw_texts()


func _draw_ground() -> void:
	draw_rect(Rect2(Vector2.ZERO, _screen), Color("10142b"))
	for x in range(8, int(_screen.x), 16):
		for y in range(8, int(_screen.y), 16):
			draw_rect(Rect2(x, y, 1, 1), Color(1, 1, 1, 0.12))


func _draw_way(from: Vector2, to: Vector2, color: Color) -> void:
	var steps := int(from.distance_to(to) / 6.0)
	for i in range(1, steps):
		draw_rect(Rect2(_on_way(from, to, float(i) / steps).floor() - Vector2(1, 1), Vector2(2, 2)), color)


func _draw_level(at: Vector2, index: int) -> void:
	var color := NEXT if index == _to else (CLEARED if GameLevels.list(_definition)[index]["id"] in _done else AHEAD)
	var box := Rect2(at - TILE / 2.0, TILE)
	draw_rect(Rect2(box.position + Vector2(0, 3), box.size), Color("070917"))
	draw_rect(box, Color("10142b").lerp(color, 0.28))
	if index == _to and arrived() and (_tick / 16) % 2 == 0:
		draw_rect(box, Color(NEXT, 0.25))
	draw_rect(box.grow(-0.5), color, false, 1.0)
	_text(Vector2(box.position.x, at.y + 5), GameLevels.number(_definition, index), color.lightened(0.35), box.size.x)


func _draw_player() -> void:
	var to: Vector2 = _spots[_to]
	# From another page, the player comes in from the left.
	var from: Vector2 = to if _from < 0 else _spots.get(_from, Vector2(-24, to.y))
	var part := 1.0 if _from < 0 else smoothstep(0.0, 1.0, clampf(float(_tick - WAIT) / WAY, 0.0, 1.0))
	var at := _on_way(from, to, part) if _spots.has(_from) else from.lerp(to, part)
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


func _draw_texts() -> void:
	var title := "LEVEL MAP"
	if GameLevels.in_worlds(_definition):
		title = "WORLD %d" % (GameLevels.page_of(_definition, _to) + 1)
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
