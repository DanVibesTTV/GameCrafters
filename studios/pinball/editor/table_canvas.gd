class_name TableCanvas
extends Control
## The table in the editor: place parts, select, drag and erase them. Draws with
## the same art as the running game.

## The table changed. [param done] is false while a drag is still going.
signal changed(done: bool)
signal selection_changed
## A tool placed what it had to place, or was cancelled.
signal tool_finished

const GRID := 4
const PICK_RANGE := 5.0
const SELECTED := Color("5fd3f3")

var definition: Dictionary
var art: PinballArt
## "select", "erase", or a kind of part (PinballParts.TYPES).
var tool := "select": set = _set_tool
## Settings a placed part starts with, for example the side of a flipper.
var tool_settings := {}
## Ids of the selected parts.
var selection: Array = []

var _snap := true
var _hover := Vector2(-100, -100)
## Points of the wall being drawn.
var _wall: Array = []
var _drag_from := Vector2.INF
var _drag_moved := Vector2.ZERO
## Point of the selected wall that is being dragged, or -1.
var _drag_point := -1
var _box_from := Vector2.INF
## Cuts off what reaches over the table's edge.
var _frame := Control.new()
var _table := PinballView.Layer.new()


func _init() -> void:
	focus_mode = Control.FOCUS_CLICK
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	mouse_exited.connect(func():
		_hover = Vector2(-100, -100)
		queue_redraw())


func _ready() -> void:
	_frame.clip_contents = true
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)
	_table.paint = _draw_table
	_frame.add_child(_table)


func show_table(p_definition: Dictionary, assets: Dictionary) -> void:
	definition = p_definition
	art = PinballArt.new(definition, assets)
	selection = selection.filter(func(id): return part_by_id(id) != {})
	queue_redraw()


func part_by_id(id: String) -> Dictionary:
	for p in definition["parts"]:
		if p["id"] == id:
			return p
	return {}


func selected_parts() -> Array:
	return selection.map(part_by_id)


func select(ids: Array) -> void:
	selection = ids
	selection_changed.emit()
	queue_redraw()


func _set_tool(value: String) -> void:
	tool = value
	_wall.clear()
	queue_redraw()


# --- Changing the table -----------------------------------------------------------------

func place(type: String, at: Vector2) -> Dictionary:
	if definition["parts"].size() >= PinballFormat.MAX_PARTS:
		return {}
	var part := PinballParts.make(type, free_id("part", definition["parts"]), _free_name(type), at)
	part.merge(tool_settings, true)
	definition["parts"].append(part)
	select([part["id"]])
	changed.emit(true)
	return part


func finish_wall() -> void:
	# A double click leaves the last point twice.
	while _wall.size() >= 2 and _wall[-1].distance_to(_wall[-2]) < 2.0:
		_wall.pop_back()
	if _wall.size() >= 2 and definition["parts"].size() < PinballFormat.MAX_PARTS:
		var part := PinballParts.make_wall(free_id("part", definition["parts"]), _free_name("wall"), _wall)
		definition["parts"].append(part)
		select([part["id"]])
		changed.emit(true)
	_wall.clear()
	queue_redraw()


func erase(ids: Array) -> void:
	if ids.is_empty():
		return
	definition["parts"].assign(definition["parts"].filter(func(p): return not p["id"] in ids))
	select(selection.filter(func(id): return not id in ids))
	changed.emit(true)


func duplicate_selection() -> void:
	var copies := []
	for part in selected_parts():
		if definition["parts"].size() >= PinballFormat.MAX_PARTS:
			break
		var copy: Dictionary = part.duplicate(true)
		copy["id"] = free_id("part", definition["parts"])
		copy["name"] = _free_name(part["type"])
		PinballParts.move(copy, Vector2(16, 16))
		_keep_on_table(copy)
		definition["parts"].append(copy)
		copies.append(copy["id"])
	if not copies.is_empty():
		select(copies)
		changed.emit(true)


func nudge(by: Vector2) -> void:
	if selection.is_empty():
		return
	for part in selected_parts():
		PinballParts.move(part, by)
		_keep_on_table(part)
	changed.emit(true)
	queue_redraw()


static func free_id(prefix: String, list: Array) -> String:
	var used := {}
	for item in list:
		used[item["id"]] = true
	var n := list.size() + 1
	while used.has("%s-%d" % [prefix, n]):
		n += 1
	return "%s-%d" % [prefix, n]


func _free_name(type: String) -> String:
	var n := 1
	var label: String = PinballParts.TYPES[type]["label"]
	while definition["parts"].any(func(p): return p["name"] == "%s %d" % [label, n]):
		n += 1
	return "%s %d" % [label, n]


## Moves a part back that was dragged over the edge.
static func _keep_on_table(part: Dictionary) -> void:
	if part["type"] == "wall":
		for p in part["points"]:
			p[0] = clampi(int(p[0]), 0, int(PinballParts.SIZE.x))
			p[1] = clampi(int(p[1]), 0, int(PinballParts.SIZE.y))
		return
	part["x"] = clampi(int(part["x"]), 0, int(PinballParts.SIZE.x))
	part["y"] = clampi(int(part["y"]), 0, int(PinballParts.SIZE.y))


# --- Mouse ----------------------------------------------------------------------------------

func table_scale() -> float:
	return maxf(0.1, minf(size.x / PinballParts.SIZE.x, size.y / PinballParts.SIZE.y))


func _origin() -> Vector2:
	return ((size - PinballParts.SIZE * table_scale()) / 2.0).floor()


func to_table(at: Vector2) -> Vector2:
	return (at - _origin()) / table_scale()


func _snapped(at: Vector2) -> Vector2:
	at = at.clamp(Vector2.ZERO, PinballParts.SIZE)
	return at.snapped(Vector2(GRID, GRID)) if _snap else at.round()


## The part under the mouse. Smaller and upper parts win over walls and pictures.
func pick(at: Vector2) -> String:
	var best := ""
	var best_rank := INF
	for part in definition["parts"]:
		var distance := PinballParts.distance(part, at)
		if part["type"] == "picture" and art.sprites.has(part.get("sprite", "")):
			var half := art.sprites.image(part["sprite"]).get_size() / 2.0
			distance = 0.0 if Rect2(PinballParts.position(part) - half, half * 2.0).has_point(at) else distance
		if distance > PICK_RANGE:
			continue
		var rank := distance + (100.0 if part["type"] == "picture" else 0.0)
		if rank < best_rank or (rank == best_rank and best != ""):
			best = part["id"]
			best_rank = rank
	return best


func _gui_input(event: InputEvent) -> void:
	if definition.is_empty():
		return
	if event is InputEventMouse:
		_snap = not event.alt_pressed
		_hover = to_table(event.position)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if not _wall.is_empty():
			finish_wall()
		else:
			var id := pick(_hover)
			if id != "":
				erase([id])
			elif tool != "select":
				tool_finished.emit()
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press(event)
		else:
			_release(event)
		accept_event()
	elif event is InputEventMouseMotion:
		if _drag_from != Vector2.INF:
			_drag()
		queue_redraw()


func _press(event: InputEventMouseButton) -> void:
	if tool == "wall":
		if event.double_click and not _wall.is_empty():
			finish_wall()
		elif _wall.size() < PinballFormat.MAX_POINTS:
			_wall.append(_snapped(_hover))
			queue_redraw()
		return
	if tool == "erase":
		var id := pick(_hover)
		if id != "":
			erase([id])
		return
	if tool != "select":
		place(tool, _snapped(_hover))
		return
	_drag_point = _point_under_mouse()
	if _drag_point < 0:
		var id := pick(_hover)
		if id == "":
			_box_from = _hover
			if not event.shift_pressed:
				select([])
			return
		if event.shift_pressed:
			select(selection.filter(func(s): return s != id) if id in selection else selection + [id])
			return
		if not id in selection:
			select([id])
	_drag_from = _hover
	_drag_moved = Vector2.ZERO


## The point of the one selected wall that is under the mouse, or -1.
func _point_under_mouse() -> int:
	if selection.size() != 1 or part_by_id(selection[0])["type"] != "wall":
		return -1
	var points: Array = part_by_id(selection[0])["points"]
	return points.find_custom(func(p): return Vector2(p[0], p[1]).distance_to(_hover) < 6.0)


func _drag() -> void:
	if _drag_point >= 0:
		var to := _snapped(_hover)
		var point: Array = part_by_id(selection[0])["points"][_drag_point]
		if Vector2(point[0], point[1]) != to:
			point[0] = int(to.x)
			point[1] = int(to.y)
			_drag_moved = Vector2.ONE
			changed.emit(false)
		return
	var total := _hover - _drag_from
	if _snap:
		total = total.snapped(Vector2(GRID, GRID))
	total = total.round()
	if total == _drag_moved:
		return
	for part in selected_parts():
		PinballParts.move(part, total - _drag_moved)
	_drag_moved = total
	changed.emit(false)


func _release(event: InputEventMouseButton) -> void:
	if _box_from != Vector2.INF:
		var box := Rect2(_box_from, Vector2.ZERO).expand(_hover)
		_box_from = Vector2.INF
		if box.size.length() > 6.0:
			var inside: Array = definition["parts"].filter(func(p): return box.intersects(PinballParts.bounds(p))).map(func(p): return p["id"])
			if event.shift_pressed:
				inside.append_array(selection.filter(func(id): return not id in inside))
			select(inside)
		queue_redraw()
	if _drag_from != Vector2.INF:
		_drag_from = Vector2.INF
		if _drag_moved != Vector2.ZERO:
			for part in selected_parts():
				_keep_on_table(part)
			changed.emit(true)


## Keys while the table is in use. Returns true if the key did something.
func handle_key(event: InputEventKey) -> bool:
	match event.keycode:
		KEY_DELETE, KEY_BACKSPACE:
			erase(selection.duplicate())
		KEY_ENTER, KEY_KP_ENTER:
			if _wall.is_empty():
				return false
			finish_wall()
		KEY_ESCAPE:
			if not _wall.is_empty():
				_wall.clear()
			elif tool != "select":
				tool_finished.emit()
			else:
				select([])
			queue_redraw()
		KEY_LEFT: nudge(Vector2(-1, 0))
		KEY_RIGHT: nudge(Vector2(1, 0))
		KEY_UP: nudge(Vector2(0, -1))
		KEY_DOWN: nudge(Vector2(0, 1))
		KEY_A:
			if not event.ctrl_pressed:
				return false
			select(definition["parts"].map(func(p): return p["id"]))
		KEY_D:
			if not event.ctrl_pressed:
				return false
			duplicate_selection()
		_:
			return false
	return true


# --- Drawing ---------------------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0a0b18"))
	if definition.is_empty():
		return
	# The art sets transforms of its own, so it draws on a child that has the scale.
	_frame.position = _origin()
	_frame.size = PinballParts.SIZE * table_scale()
	_table.scale = Vector2(table_scale(), table_scale())
	_table.queue_redraw()


func _draw_table(c: CanvasItem) -> void:
	if definition.is_empty():
		return
	var parts: Array = definition["parts"]
	art.draw_floor(c)
	for part in parts:
		if part["type"] == "picture":
			art.draw_part(c, part)
	for part in parts:
		if PinballArt.is_flat(part) and part["type"] != "picture":
			art.draw_part(c, part)
	for part in parts:
		if PinballArt.is_fixed(part) and part["type"] != "picture":
			art.draw_part(c, part)
	art.draw_cabinet(c)
	art.draw_plunger(c, 0.0)
	art.draw_gate(c)
	art.draw_ball(c, PinballParts.LAUNCH)
	for part in parts:
		if not PinballArt.is_flat(part) and not PinballArt.is_fixed(part):
			art.draw_part(c, part)
	for part in selected_parts():
		_draw_selected(c, part)
	_draw_tool(c)
	if _box_from != Vector2.INF:
		c.draw_rect(Rect2(_box_from, Vector2.ZERO).expand(_hover), SELECTED, false, 1.0)


func _draw_selected(c: CanvasItem, part: Dictionary) -> void:
	c.draw_rect(PinballParts.bounds(part).grow(4.0), SELECTED, false, 1.0)
	if part["type"] == "wall" and selection.size() == 1:
		for p in part["points"]:
			c.draw_rect(Rect2(Vector2(p[0], p[1]) - Vector2(3, 3), Vector2(6, 6)), SELECTED)
	# Everything in the same group.
	if part.get("group", "") != "":
		for other in definition["parts"]:
			if other.get("group", "") == part["group"] and other != part:
				c.draw_arc(PinballParts.position(other), PinballParts.radius(other) + 6.0, 0, TAU, 20, Color(SELECTED, 0.6), 1.0)


func _draw_tool(c: CanvasItem) -> void:
	var at := _snapped(_hover)
	if tool == "wall":
		var line := PackedVector2Array(_wall)
		line.append(at)
		if line.size() > 1:
			c.draw_polyline(line, SELECTED, PinballParts.WALL)
		if _hover.x > -50:
			c.draw_circle(at, 3.0, SELECTED)
	elif PinballParts.TYPES.has(tool) and Rect2(Vector2.ZERO, PinballParts.SIZE).has_point(_hover):
		var ghost := PinballParts.make(tool, "", "", at)
		ghost.merge(tool_settings, true)
		c.draw_rect(PinballParts.bounds(ghost).grow(2.0), Color(SELECTED, 0.5), false, 1.0)
		art.draw_part(c, ghost)
