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
## The selected enemy indices changed.
signal selection_changed(indices: Array)
## The visible part of the level moved (minimap jump).
signal changed_view

const SNAP := 4
const PICK_RADIUS := 10.0
## Outline colours for waves on the map, by wave order.
const WAVE_COLORS := [Color("ffd166"), Color("06d6a0"), Color("ef476f"), Color("118ab2"), Color("c77dff"), Color("f78c6b")]

## "select", "player", "erase" or an enemy type id.
var tool := "select"
var definition: Dictionary
## Level distance shown at the bottom edge of the canvas.
var view_bottom := 0.0
## Selected enemy indices.
var selected: Array[int] = []

enum Drag { NONE, PLAYER, GROUP, BOX }
var _drag := Drag.NONE
var _drag_start := Vector2.ZERO          # level coords where a group drag started
var _drag_origins := {}                  # enemy index -> Vector2(x, at) at drag start
var _box_from := Vector2.ZERO            # screen coords of a selection rectangle
var _box_to := Vector2.ZERO
var _box_additive := false
var _font: Font


func _ready() -> void:
	_font = ThemeDB.fallback_font
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK
	resized.connect(queue_redraw)


func set_definition(def: Dictionary) -> void:
	definition = def
	selected.clear()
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


## Selects the given enemies (for example every member of a wave) and scrolls to them.
func select_enemies(indices: Array, scroll_to := true) -> void:
	_set_selection(indices)
	if scroll_to and not indices.is_empty():
		var lo := INF
		var hi := -INF
		for i in indices:
			lo = minf(lo, float(definition["enemies"][i]["at"]))
			hi = maxf(hi, float(definition["enemies"][i]["at"]))
		view_bottom = clampf((lo + hi) / 2.0 - visible_length() / 2.0, 0.0, max_view_bottom())
		changed_view.emit()
		queue_redraw()


func delete_selected() -> void:
	if selected.is_empty():
		return
	var order := selected.duplicate()
	order.sort()
	order.reverse()
	for i in order:
		definition["enemies"].remove_at(i)
	_set_selection([])
	changed.emit()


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
					_on_left_press(event.position, event.shift_pressed)
			MOUSE_BUTTON_RIGHT:
				_erase_at(screen_to_level(event.position))
		accept_event()
	elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _drag == Drag.BOX:
			_finish_box()
		_drag = Drag.NONE
		queue_redraw()
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT and _drag == Drag.NONE and _minimap_rect().has_point(event.position):
		_jump_minimap(event.position)
	elif event is InputEventMouseMotion and _drag != Drag.NONE:
		_on_drag(event.position)
		accept_event()
	elif event is InputEventKey and event.pressed and (event.keycode == KEY_DELETE or event.keycode == KEY_BACKSPACE):
		if not selected.is_empty():
			delete_selected()
			accept_event()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_A and event.ctrl_pressed:
		_set_selection(range(definition["enemies"].size()))
		accept_event()


func _on_left_press(screen_pos: Vector2, shift: bool) -> void:
	var p := screen_to_level(screen_pos)
	match tool:
		"select":
			var hit := _pick(p)
			if hit == -1 and not shift:
				_drag = Drag.PLAYER
			elif hit >= 0 and shift:
				var sel := selected.duplicate()
				if hit in sel:
					sel.erase(hit)
				else:
					sel.append(hit)
				_set_selection(sel)
			elif hit >= 0:
				if not hit in selected:
					_set_selection([hit])
				_start_group_drag(p)
			else:
				_drag = Drag.BOX
				_box_from = screen_pos
				_box_to = screen_pos
				_box_additive = shift
		"player":
			_drag = Drag.PLAYER
			_on_drag(screen_pos)
		"erase":
			_erase_at(p)
		_:
			if not ShooterBlocks.ENEMY_TYPES.has(tool):
				return
			var pos := _clamp_enemy(p)
			definition["enemies"].append({"type": tool, "x": int(pos.x), "at": int(pos.y)})
			_set_selection([definition["enemies"].size() - 1])
			_start_group_drag(pos)
			changed.emit()


func _start_group_drag(p: Vector2) -> void:
	_drag = Drag.GROUP
	_drag_start = p
	_drag_origins.clear()
	for i in selected:
		_drag_origins[i] = Vector2(definition["enemies"][i]["x"], definition["enemies"][i]["at"])


func _on_drag(screen_pos: Vector2) -> void:
	var p := screen_to_level(screen_pos)
	match _drag:
		Drag.PLAYER:
			var player: Dictionary = definition["player"]
			player["x"] = int(clampf(snappedf(p.x, SNAP), 8, ArcadeFormat.FIELD_WIDTH - 8))
			var at := clampf(snappedf(p.y, SNAP), 6, ArcadeFormat.FIELD_HEIGHT - 20)
			player["y"] = int(ArcadeFormat.FIELD_HEIGHT - at)
			changed.emit()
		Drag.GROUP:
			if _drag_origins.is_empty():
				return
			# Clamp the move for the whole group, so a formation keeps its shape at the edges.
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			for o in _drag_origins.values():
				lo = lo.min(o)
				hi = hi.max(o)
			var d := (p - _drag_start).snapped(Vector2(SNAP, SNAP))
			d.x = clampf(d.x, 8 - lo.x, ArcadeFormat.FIELD_WIDTH - 8 - hi.x)
			d.y = clampf(d.y, ArcadeFormat.FIELD_HEIGHT - lo.y, level_length() - hi.y)
			for i in _drag_origins:
				var o: Vector2 = _drag_origins[i]
				definition["enemies"][i]["x"] = int(o.x + d.x)
				definition["enemies"][i]["at"] = int(o.y + d.y)
			changed.emit()
		Drag.BOX:
			_box_to = screen_pos
	queue_redraw()


func _finish_box() -> void:
	var r := Rect2(_box_from, Vector2.ZERO).expand(_box_to)
	var sel: Array = selected.duplicate() if _box_additive else []
	var enemies: Array = definition["enemies"]
	for i in enemies.size():
		if r.has_point(level_to_screen(enemies[i]["x"], enemies[i]["at"])) and not i in sel:
			sel.append(i)
	_set_selection(sel)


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
		_set_selection([])
		changed.emit()


func _set_selection(indices: Array) -> void:
	selected.assign(indices)
	selection_changed.emit(selected.duplicate())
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


## Draws a labelled outline around each wave's enemies.
func _draw_waves() -> void:
	var waves: Array = definition.get("waves", [])
	var s := pixel_scale()
	for w in waves.size():
		var id: String = waves[w]["id"]
		var box := Rect2()
		var first := true
		for e in definition["enemies"]:
			if e.get("wave", "") != id:
				continue
			var p := level_to_screen(e["x"], e["at"])
			var r := Rect2(p - Vector2(8, 8) * s, Vector2(16, 16) * s)
			box = r if first else box.merge(r)
			first = false
		if first or box.end.y < 0 or box.position.y > size.y:
			continue
		var c: Color = WAVE_COLORS[w % WAVE_COLORS.size()]
		box = box.grow(3)
		draw_rect(box, Color(c, 0.08))
		draw_rect(box, Color(c, 0.8), false, 1.0)
		var label: String = waves[w]["name"]
		if waves[w].get("on_cue", false):
			label += "  (on cue)"
		elif waves[w].get("path", "default") != "default":
			label += "  · " + ShooterBlocks.value_label(waves[w]["path"])
		draw_string(_font, box.position + Vector2(2, -4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, c)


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
	_draw_waves()
	# Enemies.
	var enemies: Array = definition["enemies"]
	for i in enemies.size():
		var e: Dictionary = enemies[i]
		var p := level_to_screen(e["x"], e["at"])
		if p.y < -20 or p.y > size.y + 20:
			continue
		PixelSprites.draw(self, e["type"], p, s)
		if i in selected:
			draw_rect(Rect2(p - Vector2(8, 8) * s, Vector2(16, 16) * s), Color.WHITE, false, 1.0)
	if _drag == Drag.BOX:
		var box := Rect2(_box_from, Vector2.ZERO).expand(_box_to)
		draw_rect(box, Color(1, 1, 1, 0.08))
		draw_rect(box, Color(1, 1, 1, 0.7), false, 1.0)
	_draw_minimap()
	# Player start.
	var pp := level_to_screen(definition["player"]["x"], _player_at())
	PixelSprites.draw(self, "player", pp, s)
	draw_string(_font, pp + Vector2(-20, 12 * s), "PLAYER", HORIZONTAL_ALIGNMENT_CENTER, 40, 10, Color(0.37, 0.83, 0.95, 0.9))
