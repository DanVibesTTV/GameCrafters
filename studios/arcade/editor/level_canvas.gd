class_name LevelCanvas
extends Control
## The level map in the arcade editor. Shows the whole scrolling level as a
## vertical strip (start at the bottom), and lets the player place, move and
## erase the player ship and enemies.
##
## Level coordinates: x in field pixels, "at" = distance from the level start.
## The first screen (at < field height) is the player's start area; enemies are
## placed above it and fly in from the top when the scroll reaches them.

signal changed
signal selection_changed(index: int)
## The visible part of the level moved (minimap jump).
signal changed_view

const SNAP := 4
const PICK_RADIUS := 10.0

## "select", "player", "erase" or an enemy type id.
var tool := "select"
var definition: Dictionary
## Level distance shown at the bottom edge of the canvas.
var view_bottom := 0.0
var selected := -1

var _dragging := -2  # -2 nothing, -1 player, >= 0 enemy index
var _font: Font


func _ready() -> void:
	_font = ThemeDB.fallback_font
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK
	resized.connect(queue_redraw)


func set_definition(def: Dictionary) -> void:
	definition = def
	selected = -1
	view_bottom = 0.0
	queue_redraw()


func pixel_scale() -> int:
	return maxi(1, int(minf(size.x / ArcadeFormat.FIELD_WIDTH, size.y / 240.0)))


func field_origin_x() -> float:
	return floorf((size.x - ArcadeFormat.FIELD_WIDTH * pixel_scale()) / 2.0)


func visible_length() -> float:
	return size.y / pixel_scale()


func level_length() -> float:
	return float(definition.get("field", {}).get("level_length", 1600))


func max_view_bottom() -> float:
	return maxf(0.0, level_length() - visible_length())


func scroll_by(amount: float) -> void:
	view_bottom = clampf(view_bottom + amount, 0.0, max_view_bottom())
	queue_redraw()


# --- Coordinates ----------------------------------------------------------------

func level_to_screen(x: float, at: float) -> Vector2:
	var s := pixel_scale()
	return Vector2(field_origin_x() + x * s, size.y - (at - view_bottom) * s)


func screen_to_level(p: Vector2) -> Vector2:
	var s := pixel_scale()
	return Vector2((p.x - field_origin_x()) / s, view_bottom + (size.y - p.y) / s)


func _player_at() -> float:
	return ArcadeFormat.FIELD_HEIGHT - float(definition["player"]["y"])


# --- Input ----------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if definition.is_empty():
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				scroll_by(24)
			MOUSE_BUTTON_WHEEL_DOWN:
				scroll_by(-24)
			MOUSE_BUTTON_LEFT:
				if _minimap_rect().has_point(event.position):
					_jump_minimap(event.position)
				else:
					_on_left_click(screen_to_level(event.position))
			MOUSE_BUTTON_RIGHT:
				_erase_at(screen_to_level(event.position))
		accept_event()
	elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = -2
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT and _minimap_rect().has_point(event.position) and _dragging == -2:
		_jump_minimap(event.position)
	elif event is InputEventMouseMotion and _dragging > -2:
		_move_dragged(screen_to_level(event.position))
		accept_event()
	elif event is InputEventKey and event.pressed and (event.keycode == KEY_DELETE or event.keycode == KEY_BACKSPACE):
		if selected >= 0:
			definition["enemies"].remove_at(selected)
			_select(-1)
			changed.emit()
			accept_event()


func _on_left_click(p: Vector2) -> void:
	match tool:
		"select":
			_dragging = _pick(p)
			_select(_dragging if _dragging >= 0 else -1)
		"player":
			_dragging = -1
			_move_dragged(p)
		"erase":
			_erase_at(p)
		_:
			if not ShooterBlocks.ENEMY_TYPES.has(tool):
				return
			var pos := _clamp_enemy(p)
			definition["enemies"].append({"type": tool, "x": int(pos.x), "at": int(pos.y)})
			_select(definition["enemies"].size() - 1)
			_dragging = selected
			changed.emit()


func _move_dragged(p: Vector2) -> void:
	if _dragging == -1:
		var player: Dictionary = definition["player"]
		player["x"] = int(clampf(snappedf(p.x, SNAP), 8, ArcadeFormat.FIELD_WIDTH - 8))
		var at := clampf(snappedf(p.y, SNAP), 6, ArcadeFormat.FIELD_HEIGHT - 20)
		player["y"] = int(ArcadeFormat.FIELD_HEIGHT - at)
		changed.emit()
		queue_redraw()
	elif _dragging >= 0 and _dragging < definition["enemies"].size():
		var pos := _clamp_enemy(p)
		definition["enemies"][_dragging]["x"] = int(pos.x)
		definition["enemies"][_dragging]["at"] = int(pos.y)
		changed.emit()
		queue_redraw()


func _clamp_enemy(p: Vector2) -> Vector2:
	return Vector2(
		clampf(snappedf(p.x, SNAP), 8, ArcadeFormat.FIELD_WIDTH - 8),
		clampf(snappedf(p.y, SNAP), ArcadeFormat.FIELD_HEIGHT, level_length()))


## Returns -1 for the player, an enemy index, or -2 for nothing.
func _pick(p: Vector2) -> int:
	var best := -2
	var best_d := PICK_RADIUS
	var enemies: Array = definition["enemies"]
	for i in enemies.size():
		var d := p.distance_to(Vector2(enemies[i]["x"], enemies[i]["at"]))
		if d < best_d:
			best_d = d
			best = i
	if p.distance_to(Vector2(definition["player"]["x"], _player_at())) < best_d:
		best = -1
	return best


func _erase_at(p: Vector2) -> void:
	var i := _pick(p)
	if i >= 0:
		definition["enemies"].remove_at(i)
		_select(-1)
		changed.emit()


func _select(i: int) -> void:
	selected = i
	selection_changed.emit(i)
	queue_redraw()


# --- Minimap: the whole level at a glance; click to jump --------------------------

func _minimap_rect() -> Rect2:
	var x := field_origin_x() + ArcadeFormat.FIELD_WIDTH * pixel_scale() + 14
	return Rect2(x, 4, 28, size.y - 8)


func _jump_minimap(p: Vector2) -> void:
	var r := _minimap_rect()
	var at := (r.end.y - p.y) / r.size.y * level_length()
	view_bottom = clampf(at - visible_length() / 2.0, 0.0, max_view_bottom())
	queue_redraw()
	changed_view.emit()


func _draw_minimap() -> void:
	var r := _minimap_rect()
	if r.end.x > size.x:
		return
	draw_rect(r, Color("0b0d1f"))
	var k := r.size.y / maxf(level_length(), 1.0)
	for e in definition["enemies"]:
		var p := Vector2(r.position.x + float(e["x"]) / ArcadeFormat.FIELD_WIDTH * r.size.x, r.end.y - float(e["at"]) * k)
		draw_rect(Rect2(p - Vector2(1, 1), Vector2(3, 3)), PixelSprites.COLORS.get(e["type"], Color.WHITE))
	var win := Rect2(r.position.x, r.end.y - (view_bottom + visible_length()) * k, r.size.x, visible_length() * k)
	draw_rect(win.intersection(r), Color(1, 1, 1, 0.12))
	draw_rect(win.intersection(r), Color(1, 1, 1, 0.6), false, 1.0)
	draw_rect(r, Color(1, 1, 1, 0.25), false, 1.0)


# --- Drawing --------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("15172b"))
	if definition.is_empty():
		return
	var s := pixel_scale()
	var ox := field_origin_x()
	var fw := ArcadeFormat.FIELD_WIDTH * s
	var top_at := view_bottom + visible_length()
	var end_y := level_to_screen(0, level_length()).y
	draw_rect(Rect2(ox, maxf(end_y, 0), fw, size.y - maxf(end_y, 0)), Color("0b0d1f"))
	# Grid every 80 level pixels, labelled with distance.
	var line := floorf(view_bottom / 80.0) * 80.0
	while line <= top_at:
		var y := level_to_screen(0, line).y
		draw_line(Vector2(ox, y), Vector2(ox + fw, y), Color(1, 1, 1, 0.07))
		draw_string(_font, Vector2(ox - 44, y + 4), str(int(line)), HORIZONTAL_ALIGNMENT_RIGHT, 40, 11, Color(1, 1, 1, 0.35))
		line += 80.0
	# Start area and level end.
	var start_y := level_to_screen(0, ArcadeFormat.FIELD_HEIGHT).y
	draw_rect(Rect2(ox, start_y, fw, size.y - start_y), Color(0.37, 0.83, 0.95, 0.06))
	draw_line(Vector2(ox, start_y), Vector2(ox + fw, start_y), Color(0.37, 0.83, 0.95, 0.5), 1.0)
	draw_string(_font, Vector2(ox + 4, start_y + 14), "START SCREEN (player area)", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.37, 0.83, 0.95, 0.8))
	if end_y >= 0:
		draw_line(Vector2(ox, end_y), Vector2(ox + fw, end_y), Color("ffd166"), 2.0)
		draw_string(_font, Vector2(ox + 4, end_y + 14), "LEVEL END", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("ffd166"))
	draw_rect(Rect2(ox, 0, fw, size.y), Color(1, 1, 1, 0.25), false, 1.0)
	# Enemies.
	var enemies: Array = definition["enemies"]
	for i in enemies.size():
		var e: Dictionary = enemies[i]
		var p := level_to_screen(e["x"], e["at"])
		if p.y < -20 or p.y > size.y + 20:
			continue
		PixelSprites.draw(self, e["type"], p, s)
		if i == selected:
			draw_rect(Rect2(p - Vector2(8, 8) * s, Vector2(16, 16) * s), Color.WHITE, false, 1.0)
	_draw_minimap()
	# Player start.
	var pp := level_to_screen(definition["player"]["x"], _player_at())
	PixelSprites.draw(self, "player", pp, s)
	draw_string(_font, pp + Vector2(-20, 12 * s), "PLAYER", HORIZONTAL_ALIGNMENT_CENTER, 40, 10, Color(0.37, 0.83, 0.95, 0.9))
