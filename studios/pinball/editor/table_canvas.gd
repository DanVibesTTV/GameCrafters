class_name TableCanvas
extends Control
## The table in the editor: place parts, select, drag and erase them. Draws with
## the same art as the running game.

## The table changed. [param done] is false while a drag is still going.
signal changed(done: bool)
signal selection_changed
## The layer to work on was switched here.
signal level_changed
## A tool placed what it had to place, or was cancelled.
signal tool_finished

const GRID := 4
const PICK_RANGE := 5.0
const SELECTED := Color("5fd3f3")

var definition: Dictionary
var art: PinballArt
## "select", "erase", "machine" (the shell and the plunger), or a kind of part
## (PinballParts.TYPES).
var tool := "select": set = _set_tool
## Settings a placed part starts with, for example the side of a flipper.
var tool_settings := {}
## The layer to work on: 0 is the table, 1 the upper floor. Only its parts, and
## ramps, can be picked. The other layer is dimmed.
var level := 0: set = _set_level
## Ids of the selected parts.
var selection: Array = []

var _snap := true
var _hover := Vector2(-100, -100)
## Points of the wall or ramp being drawn.
var _wall: Array = []
var _drag_from := Vector2.INF
var _drag_moved := Vector2.ZERO
## Point of the selected wall or ramp that is being dragged, or -1.
var _drag_point := -1
## What the machine tool drags: a point of the shell (its index), "plunger", "top", or null.
var _grip = null
## The selected part is being turned by its grip.
var _turning := false
var _box_from := Vector2.INF
## Cuts off what reaches over the table's edge.
var _frame := Control.new()
var _table := PinballView.Layer.new()
var _upper := PinballView.Layer.new()
## Ramps, the selection and the tool, over both layers.
var _top := PinballView.Layer.new()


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
	_upper.paint = _draw_level.bind(1)
	_top.paint = _draw_top
	for layer in [_table, _upper, _top]:
		_frame.add_child(layer)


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
	_grip = null
	queue_redraw()


func _set_level(value: int) -> void:
	if level == value:
		return
	level = value
	_wall.clear()
	select(selection.filter(func(id): return can_pick(part_by_id(id))))
	level_changed.emit()


## True for a part of the layer being worked on. Ramps connect both.
func can_pick(part: Dictionary) -> bool:
	return part["type"] == "ramp" or PinballParts.level(part) == level


## The settings a new part of this kind gets for the layer.
func _level_settings(type: String) -> Dictionary:
	var id := "upper" if level == 1 else "lower"
	if type == "ramp":
		# From the upper floor a ramp leads down.
		return {"from": id, "to": "lower"}
	return {"layer": id} if PinballParts.settings(type).has("layer") else {}


# --- Changing the table -----------------------------------------------------------------

func place(type: String, at: Vector2) -> Dictionary:
	if definition["parts"].size() >= PinballFormat.MAX_PARTS:
		return {}
	var part := PinballParts.make(type, free_id("part", definition["parts"]), _free_name(type), at)
	part.merge(tool_settings, true)
	part.merge(_level_settings(type), true)
	definition["parts"].append(part)
	select([part["id"]])
	changed.emit(true)
	return part


func finish_wall() -> void:
	# A double click leaves the last point twice.
	while _wall.size() >= 2 and _wall[-1].distance_to(_wall[-2]) < 2.0:
		_wall.pop_back()
	if _wall.size() >= (3 if tool == "floor" else 2) and definition["parts"].size() < PinballFormat.MAX_PARTS:
		var part := PinballParts.make_line(tool, free_id("part", definition["parts"]), _free_name(tool), _wall)
		part.merge(_level_settings(tool), true)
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
	if PinballParts.is_line(part["type"]):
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


## The part under the mouse. Smaller and upper parts win over walls, ramps, pictures and floors.
func pick(at: Vector2) -> String:
	var best := ""
	var best_rank := INF
	for part in definition["parts"]:
		if not can_pick(part):
			continue
		var distance := PinballParts.distance(part, at)
		if part["type"] == "picture" and art.sprites.has(part.get("sprite", "")):
			var half := art.sprites.image(part["sprite"]).get_size() / 2.0
			distance = 0.0 if Rect2(-half, half * 2.0).has_point((at - PinballParts.position(part)).rotated(-deg_to_rad(part["angle"]))) else distance
		if distance > PICK_RANGE:
			continue
		var rank: float = distance + {"floor": 200.0, "picture": 100.0, "ramp": 50.0}.get(part["type"], 0.0)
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
		elif tool == "machine":
			_remove_shell_point()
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
		if _grip != null:
			_drag_machine()
		elif _drag_from != Vector2.INF:
			_drag()
		queue_redraw()


func _press(event: InputEventMouseButton) -> void:
	if tool == "machine":
		_grip = _grip_under_mouse()
		_drag_moved = Vector2.ZERO
		return
	if PinballParts.is_line(tool):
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
	_turning = selection.size() == 1 and PinballParts.turn_grip(part_by_id(selection[0])).distance_to(_hover) < 7.0
	if _drag_point < 0 and not _turning:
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


## The point of the one selected wall or ramp that is under the mouse, or -1.
func _point_under_mouse() -> int:
	if selection.size() != 1 or not PinballParts.is_line(part_by_id(selection[0])["type"]):
		return -1
	var points: Array = part_by_id(selection[0])["points"]
	return points.find_custom(func(p): return Vector2(p[0], p[1]).distance_to(_hover) < 6.0)


# --- The machine: shell and plunger -------------------------------------------------------------

## What the machine tool would drag here. A click on the shell's line between
## two points makes a new point there.
func _grip_under_mouse():
	var cabinet := art.cabinet
	if Vector2(cabinet.launch.x, cabinet.lane_top).distance_to(_hover) < 9.0:
		return "top"
	if Rect2(cabinet.launch - Vector2(13, 14), Vector2(26, 44)).has_point(_hover):
		return "plunger"
	var points: Array = definition["table"]["shell"]["points"]
	for i in points.size():
		if _shell_point(i).distance_to(_hover) < 8.0:
			return i
	if points.size() < PinballCabinet.MAX_POINTS:
		for i in points.size() - 1:
			if PinballParts.to_line(PackedVector2Array([_shell_point(i), _shell_point(i + 1)]), _hover) < 6.0:
				points.insert(i + 1, [roundi(_hover.x), roundi(_hover.y)])
				return i + 1
	return null


## Where a point of the shell is shown. The ends are drawn a bit up, to be easy to grab.
func _shell_point(i: int) -> Vector2:
	var p: Array = definition["table"]["shell"]["points"][i]
	return Vector2(p[0], minf(p[1], PinballParts.SIZE.y - 6.0))


func _drag_machine() -> void:
	var table: Dictionary = definition["table"]
	var before := str(table)
	var room := Rect2(Vector2.ZERO, PinballParts.SIZE).grow(-PinballCabinet.EDGE)
	var to := _snapped(_hover)
	var plunger: Dictionary = table["plunger"]
	match typeof(_grip):
		TYPE_INT:
			var points: Array = table["shell"]["points"]
			to = to.clamp(room.position, room.end)
			points[_grip][0] = int(to.x)
			if _grip > 0 and _grip < points.size() - 1:
				points[_grip][1] = int(to.y)
		TYPE_STRING when _grip == "plunger":
			to.y = clampf(to.y, 80.0, PinballCabinet.PLUNGERS["right"]["y"])
			if _snap:
				to = art.cabinet.snapped_to_shell(to)
			plunger["x"] = int(to.x)
			plunger["y"] = int(to.y)
			plunger["top"] = mini(int(plunger["top"]), int(plunger["y"]) - PinballCabinet.MIN_LANE)
		TYPE_STRING:
			plunger["top"] = clampi(int(to.y), PinballCabinet.MIN_LANE, int(plunger["y"]) - PinballCabinet.MIN_LANE)
	if str(table) == before:
		return
	_drag_moved = Vector2.ONE
	art.set_table(table)
	changed.emit(false)


func _remove_shell_point() -> void:
	var points: Array = definition["table"]["shell"]["points"]
	for i in range(1, points.size() - 1):
		if _shell_point(i).distance_to(_hover) < 8.0 and points.size() > PinballCabinet.MIN_POINTS:
			points.remove_at(i)
			changed.emit(true)
			return


func _draw_machine_grips(c: CanvasItem) -> void:
	var line := PackedVector2Array()
	for i in definition["table"]["shell"]["points"].size():
		line.append(_shell_point(i))
	c.draw_polyline(line, Color(SELECTED, 0.6), 1.0)
	for p in line:
		c.draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), PinballArt.OUTLINE)
		c.draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), SELECTED)
	var cabinet := art.cabinet
	c.draw_rect(Rect2(cabinet.launch - Vector2(13, 14), Vector2(26, 44)), SELECTED, false, 2.0)
	var top := Vector2(cabinet.launch.x, cabinet.lane_top)
	c.draw_circle(top, 6.0, PinballArt.OUTLINE)
	c.draw_circle(top, 5.0, SELECTED)


func _drag() -> void:
	if _turning:
		var part := part_by_id(selection[0])
		var at := PinballParts.position(part)
		var by := rad_to_deg((PinballParts.turn_grip(part) - at).angle_to(_hover - at))
		var now := float(PinballParts.turned(part))
		by = snappedf(now + by, 5.0 if _snap else 1.0) - now
		if roundi(by) != 0:
			PinballParts.turn(part, roundi(by))
			_drag_moved = Vector2.ONE
			changed.emit(false)
		return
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
	if _grip != null:
		_grip = null
		if _drag_moved != Vector2.ZERO:
			changed.emit(true)
		return
	if _box_from != Vector2.INF:
		var box := Rect2(_box_from, Vector2.ZERO).expand(_hover)
		_box_from = Vector2.INF
		if box.size.length() > 6.0:
			var inside: Array = definition["parts"].filter(func(p): return can_pick(p) and box.intersects(PinballParts.bounds(p))).map(func(p): return p["id"])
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
			select(definition["parts"].filter(can_pick).map(func(p): return p["id"]))
		KEY_1, KEY_KP_1: level = 0
		KEY_2, KEY_KP_2: level = 1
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
	for layer in [_table, _upper, _top]:
		layer.scale = Vector2(table_scale(), table_scale())
		layer.queue_redraw()
	_table.modulate = Color(0.45, 0.45, 0.5) if level == 1 else Color.WHITE
	_upper.modulate = Color(1, 1, 1, 0.3) if level == 0 else Color.WHITE


func _draw_table(c: CanvasItem) -> void:
	if definition.is_empty():
		return
	art.draw_floor(c)
	_draw_level(c, 0)
	art.draw_cabinet(c)
	art.draw_plunger(c, 0.0)
	art.draw_gate(c)
	art.draw_ball(c, art.cabinet.launch)


## The parts of one layer, from the floor up. Lamps show how they start.
func _draw_level(c: CanvasItem, which: int) -> void:
	if definition.is_empty():
		return
	var parts: Array = definition["parts"].filter(func(p): return p["type"] != "ramp" and PinballParts.level(p) == which)
	for wanted: Callable in [
			func(p): return p["type"] == "floor",
			func(p): return p["type"] == "picture",
			func(p): return PinballArt.is_flat(p) and p["type"] != "picture",
			func(p): return p["type"] in ["wall", "post"],
			func(p): return not PinballArt.is_flat(p) and not PinballArt.is_fixed(p)]:
		for part in parts.filter(wanted):
			var state := PinballArt.IDLE
			if PinballParts.has_lamp(part["type"]):
				state = {"lamp": PinballParts.LAMP_STATES.find(part["start"]), "flash": 0.0, "swing": 0.0}
			elif part["type"] == "hole":
				var exit := part_by_id(part["exit"])
				if exit != {} and exit != part:
					state = PinballArt.IDLE.merged({"exit": exit["color"]})
			art.draw_part(c, part, state)


func _draw_top(c: CanvasItem) -> void:
	if definition.is_empty():
		return
	for part in definition["parts"]:
		if part["type"] == "ramp":
			art.draw_part(c, part)
	for part in selected_parts():
		_draw_selected(c, part)
	if tool == "machine":
		_draw_machine_grips(c)
	_draw_tool(c)
	if _box_from != Vector2.INF:
		c.draw_rect(Rect2(_box_from, Vector2.ZERO).expand(_hover), SELECTED, false, 1.0)


func _draw_selected(c: CanvasItem, part: Dictionary) -> void:
	c.draw_rect(PinballParts.bounds(part).grow(4.0), SELECTED, false, 1.0)
	# Where balls that fall in come out.
	var exit := part_by_id(part["exit"]) if part["type"] == "hole" else {}
	if exit != {}:
		c.draw_dashed_line(PinballParts.position(part), PinballParts.position(exit), SELECTED, 2.0, 6.0)
	if PinballParts.is_line(part["type"]) and selection.size() == 1:
		for p in part["points"]:
			c.draw_rect(Rect2(Vector2(p[0], p[1]) - Vector2(3, 3), Vector2(6, 6)), SELECTED)
	var grip := PinballParts.turn_grip(part)
	if selection.size() == 1 and grip != Vector2.INF:
		c.draw_line(PinballParts.position(part), grip, Color(SELECTED, 0.5), 1.0)
		c.draw_circle(grip, 5.0, PinballArt.OUTLINE)
		c.draw_circle(grip, 4.0, SELECTED)
	# Everything in the same group, with its place in the order rules go by.
	if part.get("group", "") != "":
		var number := 0
		for other in definition["parts"]:
			if other.get("group", "") != part["group"]:
				continue
			number += 1
			var at := PinballParts.position(other)
			if other != part:
				c.draw_arc(at, PinballParts.radius(other) + 6.0, 0, TAU, 20, Color(SELECTED, 0.6), 1.0)
			var font := get_theme_default_font()
			c.draw_string_outline(font, at + Vector2(9, -7), str(number), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, PinballArt.OUTLINE)
			c.draw_string(font, at + Vector2(9, -7), str(number), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, SELECTED)


func _draw_tool(c: CanvasItem) -> void:
	var at := _snapped(_hover)
	if PinballParts.is_line(tool):
		var line := PackedVector2Array(_wall)
		line.append(at)
		if line.size() > 1 and tool == "ramp":
			var ghost := PinballParts.make_line(tool, "", "", Array(line))
			if RampPath.new(ghost).length > 1.0:
				art.draw_part(c, ghost)
		elif line.size() > 1:
			if tool == "floor" and line.size() > 2:
				line.append(line[0])
			c.draw_polyline(line, SELECTED, PinballParts.WALL)
		if _hover.x > -50:
			c.draw_circle(at, 3.0, SELECTED)
	elif PinballParts.TYPES.has(tool) and Rect2(Vector2.ZERO, PinballParts.SIZE).has_point(_hover):
		var ghost := PinballParts.make(tool, "", "", at)
		ghost.merge(tool_settings, true)
		c.draw_rect(PinballParts.bounds(ghost).grow(2.0), Color(SELECTED, 0.5), false, 1.0)
		art.draw_part(c, ghost)
