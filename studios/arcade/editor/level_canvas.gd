class_name LevelCanvas
extends Control
## The level map in the arcade editor. Shows the whole scrolling level as a
## strip (start at the bottom, or at the left in a side-scroller), and lets the player place, move and
## erase the player ship and enemies, and paint terrain blocks on a grid.
##
## Level coordinates: x in field pixels, "at" = distance from the level start.
## The first screen (at < field height) is the player's start area; enemies are
## placed above it and fly in from the top when the scroll reaches them.
##
## A Wave Survival map is one square that shows as a whole. Its enemies come in
## waves (see [ArenaWavesPanel]), so only the ship and blocks are placed on it.

signal changed
## The selected enemies or blocks changed (indices into the definition's lists).
signal selection_changed(enemies: Array, blocks: Array)
## An exit was picked (its index), or none (-1).
signal exit_selected(index: int)
## A place where a story text starts was selected, or none (-1).
signal spot_selected(index: int)
## An NPC, item or story text on the map was selected, or none ({}).
signal piece_selected(piece: Dictionary)
## The visible part of the level moved (minimap jump).
signal changed_view

const SNAP := 4
const PICK_RADIUS := 10.0
## Outline colours for waves on the map, by wave order.
const WAVE_COLORS := [Color("ffd166"), Color("06d6a0"), Color("ef476f"), Color("118ab2"), Color("c77dff"), Color("f78c6b")]

## "select", "player", "erase", "exit", "item" ([member item]), "story" ([member story]), "npc" ([member npc]), an enemy type id or a terrain block id
## (built-in or one of the game's own).
var tool := "select"
var definition: Dictionary
## What the ship, enemies and blocks look like, and which types the game has.
var art := GameArt.new()
## Level distance shown at the bottom edge of the canvas (the left edge in a
## side-scroller).
var view_bottom := 0.0
## Selected enemy indices.
var selected: Array[int] = []
## Selected terrain block indices.
var selected_blocks: Array[int] = []

## The selected exit, or -1.
var exit := -1
## The own item the tool "item" places, and the selected placed one, or -1.
var item := ""
var placed := -1
## The story text the tool "story" places, and the selected spot, or -1.
var story := ""
var spot := -1
## The NPC the tool "npc" places, and the selected placed one, or -1.
var npc := ""
var placed_npc := -1

const SPOT := Color("ff9fd0")
const NPC := Color("8fe3b0")
## Something that a story switch brings or takes away.
const WHEN := Color("5fd3f3")
enum Drag { NONE, PLAYER, GROUP, BOX, BLOCKS, EXIT, ITEM, SPOT, NPC }
var _drag := Drag.NONE
var _drag_start := Vector2.ZERO          # level coords where a group drag started
var _drag_origins := {}                  # enemy index -> Vector2(x, at) at drag start
var _drag_block_origins := {}            # block index -> Vector2(x, at) at drag start
var _drag_taken := {}                    # places of the blocks that are not dragged
var _drag_offset := Vector2.ZERO         # how far the group has been moved
var _box_from := Vector2.ZERO            # screen coords of a selection rectangle
var _box_to := Vector2.ZERO
var _box_additive := false
var _paint_from := Vector2.ZERO          # level coords of the last painted point
var _font: Font

## Room for distance labels above, and the minimap below, a side-scroller's map.
const LABEL_ROOM := 18
const MINIMAP_ROOM := 46
const MINIMAP_SIZE := 28


func _ready() -> void:
	_font = ThemeDB.fallback_font
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resized.connect(queue_redraw)


func set_definition(def: Dictionary, assets: Dictionary = {}) -> void:
	definition = def
	art = GameArt.new(def, assets)
	selected.clear()
	selected_blocks.clear()
	view_bottom = 0.0
	select_exit(-1)


func sideways() -> bool:
	return ScrollFrame.is_sideways(definition)


## True for a Wave Survival map.
func still() -> bool:
	return ScrollFrame.is_still(definition)


func field_size() -> Vector2i:
	return ArcadeFormat.field_size(definition)


func pixel_scale() -> float:
	if still():  # quarter steps, to use the space there is
		return maxf(1.0, floorf(minf(size.x, size.y) / (field_size().x + 12) * 4.0) / 4.0)
	if sideways():
		return maxi(1, int(minf((size.y - LABEL_ROOM - MINIMAP_ROOM) / field_size().x, size.x / 240.0)))
	return maxi(1, int(minf(size.x / field_size().x, size.y / 240.0)))


## Where the field begins on the canvas, across the flight path: its left
## edge, or its upper edge in a side-scroller.
func field_origin() -> float:
	var across := field_size().x * pixel_scale()
	if sideways():
		return LABEL_ROOM + maxf(0.0, floorf((size.y - LABEL_ROOM - MINIMAP_ROOM - across) / 2.0))
	return floorf((size.x - across) / 2.0)


func visible_length() -> float:
	return (size.x if sideways() else size.y) / pixel_scale()


func level_length() -> float:
	if still():
		return field_size().y
	return float(definition.get("field", {}).get("level_length", 1600))


func max_view_bottom() -> float:
	return maxf(0.0, level_length() - visible_length())


## Level distance at the bottom edge of the canvas: a square map sits in the middle.
func _bottom() -> float:
	return (level_length() - visible_length()) / 2.0 if still() else view_bottom


func scroll_by(amount: float) -> void:
	view_bottom = clampf(view_bottom + amount, 0.0, max_view_bottom())
	queue_redraw()


## Selects the given enemies (for example every member of a wave) and scrolls to them.
func select_enemies(indices: Array, scroll_to := true) -> void:
	_set_selection(indices)
	if scroll_to and not indices.is_empty():
		_scroll_to(definition["enemies"], indices)


## Selects the given terrain blocks (for example a whole section) and scrolls to them.
func select_blocks(indices: Array) -> void:
	_set_selection([], indices)
	if not indices.is_empty():
		_scroll_to(definition["blocks"], indices)


func _scroll_to(items: Array, indices: Array) -> void:
	var lo := INF
	var hi := -INF
	for i in indices:
		lo = minf(lo, float(items[i]["at"]))
		hi = maxf(hi, float(items[i]["at"]))
	view_bottom = clampf((lo + hi) / 2.0 - visible_length() / 2.0, 0.0, max_view_bottom())
	changed_view.emit()
	queue_redraw()


func select_exit(index: int, scroll_to := false) -> void:
	exit = index
	placed = -1
	placed_npc = -1
	if spot >= 0:
		spot = -1
		spot_selected.emit(-1)
	piece_selected.emit({})
	exit_selected.emit(index)
	if scroll_to and index >= 0:
		_scroll_to_exit()
		changed_view.emit()
	queue_redraw()


func _scroll_to_exit() -> void:
	view_bottom = clampf(definition["exits"][exit]["at"] - visible_length() / 2.0, 0.0, max_view_bottom())


func remove_exit(index: int) -> void:
	definition["exits"].remove_at(index)
	select_exit(-1)
	changed.emit()


## The exit at a point of the level, or -1.
func _pick_exit(p: Vector2) -> int:
	return definition.get("exits", []).find_custom(func(e): return p.distance_to(Vector2(e["x"], e["at"])) <= 16.0)


## Places a new exit at a point of the level. False if there are too many.
func _add_exit(p: Vector2) -> bool:
	var index := LevelExits.add(definition, p)
	if index < 0:
		return false
	select_exit(index)
	changed.emit()
	return true


## Selects an item that lies in the level, or none (-1).
func select_placed(index: int) -> void:
	select_exit(-1)
	placed = index
	if index >= 0:
		piece_selected.emit(definition["placed_items"][index])


func remove_placed(index: int) -> void:
	definition["placed_items"].remove_at(index)
	select_placed(-1)
	changed.emit()


## The placed item at a point of the level, or -1.
func _pick_placed(p: Vector2) -> int:
	return definition.get("placed_items", []).find_custom(func(i): return p.distance_to(Vector2(i["x"], i["at"])) <= 9.0)


## Places the picked item at a point of the level. False if there are too many.
func _add_placed(p: Vector2) -> bool:
	if not art.item_types.has(item):
		return false
	var index := GameItems.place(definition, item, p)
	if index < 0:
		return false
	select_placed(index)
	changed.emit()
	return true


## Selects a place where a story text starts, or none (-1).
func select_spot(index: int) -> void:
	select_exit(-1)
	spot = index
	if index >= 0:
		spot_selected.emit(index)
		piece_selected.emit(definition["story_spots"][index])


func remove_spot(index: int) -> void:
	definition["story_spots"].remove_at(index)
	select_spot(-1)
	changed.emit()


## Selects an NPC that stands in the level, or none (-1).
func select_npc(index: int) -> void:
	select_exit(-1)
	placed_npc = index
	if index >= 0:
		piece_selected.emit(definition["placed_npcs"][index])


func remove_npc(index: int) -> void:
	definition["placed_npcs"].remove_at(index)
	select_npc(-1)
	changed.emit()


## The NPC at a point of the level, or -1.
func _pick_npc(p: Vector2) -> int:
	return definition.get("placed_npcs", []).find_custom(func(n): return p.distance_to(Vector2(n["x"], n["at"])) <= maxf(9.0, art.npc_size(n["npc"]).x / 2.0))


## Places the picked NPC at a point of the level. False if there are too many.
func _add_npc(p: Vector2) -> bool:
	if not art.npc_types.has(npc):
		return false
	var index := GameNpcs.place(definition, npc, p)
	if index < 0:
		return false
	select_npc(index)
	changed.emit()
	return true


func _spot_pos(s: Dictionary) -> Vector2:
	return Vector2(s["x"], s["at"])


func _pick_spot(p: Vector2) -> int:
	return definition.get("story_spots", []).find_custom(func(s): return p.distance_to(_spot_pos(s)) <= 10.0)


## Lets the picked text start at a point of the level. False if there are too many.
func _add_spot(p: Vector2) -> bool:
	if not GameStory.names(definition).has(story):
		return false
	var index := GameStory.place(definition, story, p)
	if index < 0:
		return false
	select_spot(index)
	changed.emit()
	return true


func delete_selected() -> void:
	if placed_npc >= 0:
		remove_npc(placed_npc)
		return
	if spot >= 0:
		remove_spot(spot)
		return
	if placed >= 0:
		remove_placed(placed)
		return
	if exit >= 0:
		remove_exit(exit)
		return
	if selected.is_empty() and selected_blocks.is_empty():
		return
	_remove_all(definition["enemies"], selected)
	_remove_all(definition["blocks"], selected_blocks)
	_set_selection([])
	changed.emit()


static func _remove_all(items: Array, indices: Array) -> void:
	var order := indices.duplicate()
	order.sort()
	order.reverse()
	for i in order:
		items.remove_at(i)


# --- Coordinates ----------------------------------------------------------------

func level_to_screen(x: float, at: float) -> Vector2:
	var s := pixel_scale()
	if sideways():
		return Vector2((at - view_bottom) * s, field_origin() + x * s)
	return Vector2(field_origin() + x * s, size.y - (at - _bottom()) * s)


## Canvas rectangle of a part of the level.
func level_rect(x: float, at: float, across: float, length: float) -> Rect2:
	return Rect2(level_to_screen(x, at), Vector2.ZERO).expand(level_to_screen(x + across, at + length))


func screen_to_level(p: Vector2) -> Vector2:
	var s := pixel_scale()
	if sideways():
		return Vector2((p.y - field_origin()) / s, view_bottom + p.x / s)
	return Vector2((p.x - field_origin()) / s, _bottom() + (size.y - p.y) / s)


func _player_at() -> float:
	return field_size().y - float(definition["player"]["y"])


# --- Input ----------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if definition.is_empty():
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT:
				scroll_by(-24 if sideways() else 24)
			MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT:
				scroll_by(24 if sideways() else -24)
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
		if exit >= 0 or placed >= 0 or spot >= 0 or placed_npc >= 0 or not selected.is_empty() or not selected_blocks.is_empty():
			delete_selected()
			accept_event()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_A and event.ctrl_pressed:
		_set_selection(range(definition["enemies"].size()), range(definition["blocks"].size()))
		accept_event()


func _on_left_press(screen_pos: Vector2, shift: bool) -> void:
	var p := screen_to_level(screen_pos)
	if tool == "exit":
		if _add_exit(p):
			_drag = Drag.EXIT
		return
	if tool == "item":
		_set_selection([])
		if _add_placed(p):
			_drag = Drag.ITEM
		return
	if tool == "story":
		_set_selection([])
		if _add_spot(p):
			_drag = Drag.SPOT
		return
	if tool == "select" and _pick(p) == -2 and _pick_spot(p) >= 0:
		_set_selection([])
		select_spot(_pick_spot(p))
		_drag = Drag.SPOT
		return
	if tool == "npc":
		_set_selection([])
		if _add_npc(p):
			_drag = Drag.NPC
		return
	if tool == "select" and _pick(p) == -2 and _pick_npc(p) >= 0:
		_set_selection([])
		select_npc(_pick_npc(p))
		_drag = Drag.NPC
		return
	if tool == "select" and _pick(p) == -2 and _pick_placed(p) >= 0:
		_set_selection([])
		select_placed(_pick_placed(p))
		_drag = Drag.ITEM
		return
	if tool == "select" and _pick(p) == -2 and _pick_exit(p) >= 0:
		_set_selection([])
		select_exit(_pick_exit(p))
		_drag = Drag.EXIT
		return
	select_exit(-1)
	match tool:
		"select":
			var hit := _pick(p)
			var block := _pick_block(p) if hit == -2 else -1
			if hit == -1 and not shift:
				_drag = Drag.PLAYER
			elif hit >= 0 and shift:
				_set_selection(_toggled(selected, hit), selected_blocks)
			elif block >= 0 and shift:
				_set_selection(selected, _toggled(selected_blocks, block))
			elif hit >= 0 or block >= 0:
				if hit >= 0 and not hit in selected:
					_set_selection([hit])
				elif block >= 0 and not block in selected_blocks:
					_set_selection([], [block])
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
			if not _erase_at(p):
				_drag = Drag.BLOCKS
				_paint_from = p
		_:
			if art.block_types.has(tool):
				_set_selection([])
				_drag = Drag.BLOCKS
				_paint_from = p
				_on_drag(screen_pos)
				return
			if still() or not art.enemy_types.has(tool):
				return
			var pos := _clamp_enemy(p)
			definition["enemies"].append({"type": tool, "x": int(pos.x), "at": int(pos.y)})
			_set_selection([definition["enemies"].size() - 1])
			_start_group_drag(pos)
			changed.emit()


static func _toggled(indices: Array, i: int) -> Array:
	var out := indices.duplicate()
	if i in out:
		out.erase(i)
	else:
		out.append(i)
	return out


func _start_group_drag(p: Vector2) -> void:
	_drag = Drag.GROUP
	_drag_start = p
	_drag_origins.clear()
	for i in selected:
		_drag_origins[i] = Vector2(definition["enemies"][i]["x"], definition["enemies"][i]["at"])
	_drag_block_origins.clear()
	_drag_taken.clear()
	_drag_offset = Vector2.ZERO
	if selected_blocks.is_empty():
		return
	for i in selected_blocks:
		_drag_block_origins[i] = Vector2(definition["blocks"][i]["x"], definition["blocks"][i]["at"])
	for i in definition["blocks"].size():
		if not _drag_block_origins.has(i):
			_drag_taken[Vector2i(int(definition["blocks"][i]["x"]), int(definition["blocks"][i]["at"]))] = true


## Moves the selected enemies and blocks together. With blocks in the
## selection the whole group moves in block steps, so it keeps its shape.
func _drag_group(p: Vector2) -> void:
	if _drag_origins.is_empty() and _drag_block_origins.is_empty():
		return
	# Clamp the move for the whole group, so a formation keeps its shape at the edges.
	var lo := Vector2(-INF, -INF)
	var hi := Vector2(INF, INF)
	for o in _drag_origins.values():
		lo = lo.max(Vector2(8, field_size().y) - o)
		hi = hi.min(Vector2(field_size().x - 8, level_length()) - o)
	var size := ShooterBlocks.BLOCK_SIZE
	for o in _drag_block_origins.values():
		lo = lo.max(-o)
		hi = hi.min(Vector2(field_size().x - size, level_length() - size) - o)
	var step := Vector2(SNAP, SNAP)
	if not _drag_block_origins.is_empty():
		step = Vector2(size, size)
		lo = (lo / step).ceil() * step
		hi = (hi / step).floor() * step
	var d := (p - _drag_start).snapped(step)
	d = Vector2(clampf(d.x, lo.x, hi.x), clampf(d.y, lo.y, hi.y))
	if d == _drag_offset:
		return
	# Two blocks cannot share a place: the group waits until the way is free.
	for o in _drag_block_origins.values():
		if _drag_taken.has(Vector2i(o + d)):
			return
	_drag_offset = d
	for i in _drag_origins:
		definition["enemies"][i]["x"] = int(_drag_origins[i].x + d.x)
		definition["enemies"][i]["at"] = int(_drag_origins[i].y + d.y)
	for i in _drag_block_origins:
		definition["blocks"][i]["x"] = int(_drag_block_origins[i].x + d.x)
		definition["blocks"][i]["at"] = int(_drag_block_origins[i].y + d.y)
	changed.emit()


func _on_drag(screen_pos: Vector2) -> void:
	var p := screen_to_level(screen_pos)
	match _drag:
		Drag.PLAYER:
			var player: Dictionary = definition["player"]
			player["x"] = int(clampf(snappedf(p.x, SNAP), 8, field_size().x - 8))
			var at := clampf(snappedf(p.y, SNAP), 8 if still() else 6, field_size().y - (8 if still() else 20))
			player["y"] = int(field_size().y - at)
			changed.emit()
		Drag.GROUP:
			_drag_group(p)
		Drag.BOX:
			_box_to = screen_pos
		Drag.BLOCKS:
			_paint_blocks(p)
		Drag.EXIT:
			LevelExits.put(definition, exit, p)
			changed.emit()
		Drag.SPOT:
			GameItems.put_piece(definition, definition["story_spots"][spot], p)
			changed.emit()
		Drag.NPC:
			GameItems.put_piece(definition, definition["placed_npcs"][placed_npc], p)
			changed.emit()
		Drag.ITEM:
			GameItems.put(definition, placed, p)
			changed.emit()
	queue_redraw()


## Paints blocks (or erases them, with the erase tool) from the last point to
## [param to], so a fast drag leaves no holes.
func _paint_blocks(to: Vector2) -> void:
	var steps := maxi(1, ceili(_paint_from.distance_to(to) / (ShooterBlocks.BLOCK_SIZE / 2.0)))
	var any := false
	for i in steps + 1:
		if _set_block(_paint_from.lerp(to, float(i) / steps), "" if tool == "erase" else tool):
			any = true
	_paint_from = to
	if any:
		changed.emit()


## Puts a block on the grid square at [param p] ("" removes it). Returns true
## if anything changed.
func _set_block(p: Vector2, type: String) -> bool:
	var size := ShooterBlocks.BLOCK_SIZE
	var x := floori(p.x / size) * size
	var at := floori(p.y / size) * size
	if x < 0 or x >= field_size().x or at < 0 or at >= level_length():
		return false
	var blocks: Array = definition["blocks"]
	for i in blocks.size():
		if int(blocks[i]["x"]) == x and int(blocks[i]["at"]) == at:
			if type == blocks[i]["type"]:
				return false
			if type == "":
				blocks.remove_at(i)
				_set_selection([])
			else:
				blocks[i]["type"] = type
			return true
	if type == "" or blocks.size() >= ArcadeFormat.MAX_BLOCKS:
		return false
	blocks.append({"type": type, "x": x, "at": at})
	return true


func _finish_box() -> void:
	var r := Rect2(_box_from, Vector2.ZERO).expand(_box_to)
	var sel: Array = selected.duplicate() if _box_additive else []
	var enemies: Array = definition["enemies"]
	for i in enemies.size():
		if r.has_point(level_to_screen(enemies[i]["x"], enemies[i]["at"])) and not i in sel:
			sel.append(i)
	var block_sel: Array = selected_blocks.duplicate() if _box_additive else []
	var blocks: Array = definition["blocks"]
	var half := ShooterBlocks.BLOCK_SIZE / 2.0
	for i in blocks.size():
		if r.has_point(level_to_screen(blocks[i]["x"] + half, blocks[i]["at"] + half)) and not i in block_sel:
			block_sel.append(i)
	_set_selection(sel, block_sel)


func _clamp_enemy(p: Vector2) -> Vector2:
	return Vector2(
		clampf(snappedf(p.x, SNAP), 8, field_size().x - 8),
		clampf(snappedf(p.y, SNAP), field_size().y, level_length()))


## Returns -1 for the player, an enemy index, or -2 for nothing.
func _pick(p: Vector2) -> int:
	var best := -2
	var best_d := INF
	var enemies: Array = definition["enemies"]
	for i in enemies.size():
		var d := p.distance_to(Vector2(enemies[i]["x"], enemies[i]["at"]))
		if d < best_d and d < maxf(PICK_RADIUS, _half_size(enemies[i])):
			best_d = d
			best = i
	if p.distance_to(Vector2(definition["player"]["x"], _player_at())) < minf(best_d, PICK_RADIUS):
		best = -1
	return best


## Half the size of an enemy's art along the flight path. Only the game's own
## types say how big they are.
func _half_size(e: Dictionary) -> float:
	return float(art.enemy_types.get(e["type"], {}).get("length", 0)) / 2.0


## Index of the block at [param p], or -1.
func _pick_block(p: Vector2) -> int:
	var blocks: Array = definition["blocks"]
	for i in blocks.size():
		if Rect2(blocks[i]["x"], blocks[i]["at"], ShooterBlocks.BLOCK_SIZE, ShooterBlocks.BLOCK_SIZE).has_point(p):
			return i
	return -1


## Erases the enemy at [param p], or else the block there. Returns true if it
## was an enemy.
func _erase_at(p: Vector2) -> bool:
	var i := _pick(p)
	if i >= 0:
		definition["enemies"].remove_at(i)
		_set_selection([])
		changed.emit()
		return true
	if _pick_spot(p) >= 0:
		remove_spot(_pick_spot(p))
	elif _pick_npc(p) >= 0:
		remove_npc(_pick_npc(p))
	elif _pick_placed(p) >= 0:
		remove_placed(_pick_placed(p))
	elif _set_block(p, ""):
		changed.emit()
	elif _pick_exit(p) >= 0:
		remove_exit(_pick_exit(p))
	return false


func _set_selection(indices: Array, block_indices: Array = []) -> void:
	selected.assign(indices)
	selected_blocks.assign(block_indices)
	selection_changed.emit(selected.duplicate(), selected_blocks.duplicate())
	queue_redraw()


# --- Minimap: the whole level at a glance; click to jump --------------------------

func _minimap_rect() -> Rect2:
	if still():
		return Rect2()
	var after := field_origin() + field_size().x * pixel_scale() + 14
	return Rect2(4, after, size.x - 8, MINIMAP_SIZE) if sideways() else Rect2(after, 4, MINIMAP_SIZE, size.y - 8)


## Minimap rectangle of a part of the level.
func _minimap_part(x: float, at: float, across: float, length: float) -> Rect2:
	var r := _minimap_rect()
	var total := maxf(level_length(), 1.0)
	if sideways():
		var k := Vector2(r.size.x / total, r.size.y / field_size().x)
		return Rect2(r.position + Vector2(at, x) * k, Vector2(length, across) * k)
	var k := Vector2(r.size.x / field_size().x, r.size.y / total)
	return Rect2(Vector2(r.position.x + x * k.x, r.end.y - (at + length) * k.y), Vector2(across, length) * k)


func _jump_minimap(p: Vector2) -> void:
	var r := _minimap_rect()
	var at := ((p.x - r.position.x) / r.size.x if sideways() else (r.end.y - p.y) / r.size.y) * level_length()
	view_bottom = clampf(at - visible_length() / 2.0, 0.0, max_view_bottom())
	queue_redraw()
	changed_view.emit()


func _draw_minimap() -> void:
	var r := _minimap_rect()
	if still() or not Rect2(Vector2.ZERO, size).encloses(r):
		return
	draw_rect(r, Color("0b0d1f"))
	for b in definition["blocks"]:
		if float(b["at"]) <= level_length():
			var part := _minimap_part(b["x"], b["at"], ShooterBlocks.BLOCK_SIZE, ShooterBlocks.BLOCK_SIZE)
			draw_rect(Rect2(part.position, part.size.max(Vector2.ONE)), Color(art.block_color(b["type"]), 0.8))
	for e in definition["enemies"]:
		draw_rect(Rect2(_minimap_part(e["x"], e["at"], 0, 0).position - Vector2(1, 1), Vector2(3, 3)), art.enemy_color(e["type"]))
	for i in definition.get("placed_items", []):
		draw_rect(Rect2(_minimap_part(i["x"], i["at"], 0, 0).position - Vector2(1, 1), Vector2(3, 3)), Color("ffd166"))
	for n in definition.get("placed_npcs", []):
		draw_rect(Rect2(_minimap_part(n["x"], n["at"], 0, 0).position - Vector2(1, 1), Vector2(3, 3)), NPC)
	for s in definition.get("story_spots", []):
		draw_rect(_minimap_part(0, s["at"], field_size().x, 0).grow(0.5), Color(SPOT, 0.8))
	for e in definition.get("exits", []):
		draw_rect(Rect2(_minimap_part(e["x"], e["at"], 0, 0).position - Vector2(2, 2), Vector2(5, 5)), Color("5fd3f3"))
	var win := _minimap_part(0, view_bottom, field_size().x, visible_length())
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
			var half := maxf(8.0, _half_size(e))
			var r := Rect2(p - Vector2(half, half) * s, Vector2(half, half) * 2 * s)
			box = r if first else box.merge(r)
			first = false
		if first or not box.intersects(Rect2(Vector2.ZERO, size), true):
			continue
		var c: Color = WAVE_COLORS[w % WAVE_COLORS.size()]
		_draw_wait_line(waves[w], c)
		box = box.grow(3)
		draw_rect(box, Color(c, 0.08))
		draw_rect(box, Color(c, 0.8), false, 1.0)
		var label: String = waves[w]["name"]
		if waves[w].get("on_cue", false):
			label += "  (on cue)"
		elif waves[w].get("path", "default") != "default":
			label += "  · " + ShooterBlocks.value_label(waves[w]["path"], sideways())
		draw_string(_font, box.position + Vector2(2, -4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, c)


## Marks the distance the ship has to pass before a waiting wave moves.
func _draw_wait_line(wave: Dictionary, c: Color) -> void:
	var wait_until := ArcadeFormat.wait_distance(definition, wave)
	if wait_until <= 0:
		return
	var from := level_to_screen(0, wait_until)
	draw_dashed_line(from, level_to_screen(field_size().x, wait_until), Color(c, 0.9), 2.0, 8.0)
	draw_string(_font, from + (Vector2(4, 26) if sideways() else Vector2(4, -4)), "%s: waits until the ship is here" % wave["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, c)


static func section_color(i: int) -> Color:
	return WAVE_COLORS[(i + 3) % WAVE_COLORS.size()].lightened(0.25)


func _draw_blocks() -> void:
	var tile := ShooterBlocks.BLOCK_SIZE
	var boxes := {}  # section id -> outline around its blocks
	for b in definition["blocks"]:
		if float(b["at"]) >= level_length():
			continue
		var r := level_rect(b["x"], b["at"], tile, tile)
		if b.has("section"):
			boxes[b["section"]] = boxes[b["section"]].merge(r) if boxes.has(b["section"]) else r
		if r.intersects(Rect2(Vector2.ZERO, size)):
			draw_texture_rect(art.block_texture(b["type"]), r, false)
	for i in selected_blocks:
		var b: Dictionary = definition["blocks"][i]
		var r := level_rect(b["x"], b["at"], tile, tile)
		draw_rect(r, Color(1, 1, 1, 0.25))
		draw_rect(r.grow(-1), Color.WHITE, false, 2.0)
	var sections: Array = definition["sections"]
	for i in sections.size():
		if not boxes.has(sections[i]["id"]):
			continue
		var box: Rect2 = boxes[sections[i]["id"]].grow(3)
		var c := section_color(i)
		draw_rect(box, c, false, 2.0)
		# Below its blocks, or next to them where the minimap is close below.
		var label_at := Vector2(box.end.x + 4, box.position.y + 14) if sideways() else Vector2(box.position.x + 2, box.end.y + 12)
		draw_string(_font, label_at, "Section: %s" % sections[i]["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, c)


# --- Drawing --------------------------------------------------------------------

func _draw_exits() -> void:
	var exits: Array = definition.get("exits", [])
	for i in exits.size():
		var at := level_to_screen(exits[i]["x"], exits[i]["at"])
		ExitArt.draw(self, exits[i]["look"], at, pixel_scale(), exits[i]["open"])
		_label_exit(i, at + Vector2(0, 26 * pixel_scale()))
		_draw_needed(exits[i], at)
		if i == exit:
			draw_rect(Rect2(at, Vector2.ZERO).grow(17 * pixel_scale()), Color.WHITE, false, 1.0)


## Over a locked exit: the item that opens it.
func _draw_needed(e: Dictionary, at: Vector2) -> void:
	if not e["open"] and art.item_types.has(e.get("needs", "")):
		draw_circle(at, 9.0 * pixel_scale(), Color("10142b", 0.85))
		art.draw_item(self, e["needs"], at, pixel_scale(), 12.0 * pixel_scale())


## Where story texts start: a line across the level, or a circle in Wave Survival.
func _draw_spots() -> void:
	var spots: Array = definition.get("story_spots", [])
	for i in spots.size():
		var at := level_to_screen(spots[i]["x"], spots[i]["at"])
		if still():
			draw_arc(at, GameStory.REACH * pixel_scale(), 0, TAU, 40, Color(SPOT, 0.7), 1.0)
		else:
			draw_dashed_line(level_to_screen(0, spots[i]["at"]), level_to_screen(field_size().x, spots[i]["at"]), Color(SPOT, 0.7), 1.0, 5.0)
		_draw_spot_mark(i, at)


## A small speech bubble with the name of the text.
func _draw_spot_mark(i: int, at: Vector2) -> void:
	var box := Rect2(at - Vector2(9, 7), Vector2(18, 13))
	draw_rect(box.grow(1), Color("15172b"))
	draw_colored_polygon(PackedVector2Array([at + Vector2(-4, 6), at + Vector2(3, 6), at + Vector2(-4, 12)]), SPOT)
	draw_rect(box, SPOT)
	for x in [-5, -1, 3]:
		draw_rect(Rect2(at + Vector2(x, -2), Vector2(3, 3)), Color("15172b"))
	var text: String = GameStory.names(definition).get(definition["story_spots"][i]["story"], "?")
	draw_string_outline(_font, at + Vector2(13, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, Color(0, 0, 0, 0.8))
	draw_string(_font, at + Vector2(13, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, SPOT)
	_draw_when(definition["story_spots"][i], at - Vector2(18, 0))
	if i == spot:
		draw_rect(box.grow(4), Color.WHITE, false, 1.0)


func _draw_placed() -> void:
	var items: Array = definition.get("placed_items", [])
	for i in items.size():
		var at := level_to_screen(items[i]["x"], items[i]["at"])
		if art.item_types.has(items[i]["item"]):
			art.draw_item(self, items[i]["item"], at, pixel_scale())
			_draw_when(items[i], at + Vector2(9, -7) * pixel_scale())
		if i == placed:
			draw_rect(Rect2(at, Vector2.ZERO).grow(10 * pixel_scale()), Color.WHITE, false, 1.0)


func _draw_npcs() -> void:
	var all: Array = definition.get("placed_npcs", [])
	for i in all.size():
		if art.npc_types.has(all[i]["npc"]):
			_draw_npc(i, level_to_screen(all[i]["x"], all[i]["at"]))


## One NPC with its middle on [param at], and its name.
func _draw_npc(i: int, at: Vector2) -> void:
	var id: String = definition["placed_npcs"][i]["npc"]
	var half := art.npc_size(id) * pixel_scale() / 2.0
	art.draw_npc(self, id, at, pixel_scale())
	var under := at + Vector2(-60, half.y + 12)
	draw_string_outline(_font, under, art.npc_types[id]["name"], HORIZONTAL_ALIGNMENT_CENTER, 120, 11, 4, Color(0, 0, 0, 0.8))
	draw_string(_font, under, art.npc_types[id]["name"], HORIZONTAL_ALIGNMENT_CENTER, 120, 11, NPC)
	_draw_when(definition["placed_npcs"][i], at + Vector2(half.x + 6, -half.y + 4))
	if i == placed_npc:
		draw_rect(Rect2(at - half, half * 2.0).grow(3), Color.WHITE, false, 1.0)


## A little switch beside something that is not always there.
func _draw_when(piece: Dictionary, at: Vector2) -> void:
	if not piece.has("when"):
		return
	var on: bool = piece["when"][0]["on"]
	var box := Rect2((at - Vector2(7, 4)).floor(), Vector2(14, 8))
	draw_rect(box.grow(1), Color("15172b"))
	draw_rect(box, WHEN if on else Color("6d7899"))
	draw_rect(Rect2(box.position + Vector2(7 if on else 1, 1), Vector2(6, 6)), Color.WHITE)


## The name of an exit and where it leads, centered under a point.
func _label_exit(i: int, at: Vector2) -> void:
	var to := GameLevels.index_of(definition, definition["exits"][i]["to"])
	var text := "%s: %s" % [definition["exits"][i]["name"], "to level " + GameLevels.number(definition, to) if to >= 0 else "leads nowhere"]
	draw_string_outline(_font, at - Vector2(100, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 200, 11, 4, Color(0, 0, 0, 0.8))
	draw_string(_font, at - Vector2(100, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 200, 11, Color("5fd3f3") if to >= 0 else Color("ff7b7b"))


## Use the same coordinates as the terrain editor. These guides do not snap enemies.
func _draw_guides(width: float) -> void:
	var step := ShooterBlocks.BLOCK_SIZE
	var end := minf(view_bottom + visible_length(), level_length())
	var first := ceilf(view_bottom / step) * step
	for x in range(step, int(width), step):
		draw_line(level_to_screen(x, view_bottom), level_to_screen(x, end), Color(0.52, 0.75, 1, 0.08))
		var at := first
		while at < end:
			draw_rect(Rect2(level_to_screen(x, at), Vector2(2, 2)), Color(0.52, 0.75, 1, 0.23))
			at += step


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("15172b"))
	if definition.is_empty():
		return
	if still():
		_draw_arena()
		return
	var s := pixel_scale()
	var canvas := Rect2(Vector2.ZERO, size)
	var width := field_size().x
	var start := field_size().y
	var shown := level_rect(0, view_bottom, width, minf(visible_length(), level_length() - view_bottom)).intersection(canvas)
	# Start of the level: the lower left corner, or the upper left one in a side-scroller.
	art.background.draw(self, shown, level_to_screen(0, 0) - shown.position, Vector2.ZERO, s)
	_draw_guides(width)
	# Grid every 80 level pixels, labelled with distance.
	var line := floorf(view_bottom / 80.0) * 80.0
	while line <= view_bottom + visible_length():
		var p := level_to_screen(0, line)
		draw_line(p, level_to_screen(width, line), Color(1, 1, 1, 0.07))
		if sideways():
			draw_string(_font, p + Vector2(-20, -5), str(int(line)), HORIZONTAL_ALIGNMENT_CENTER, 40, 11, Color("9db2cf"))
		else:
			draw_string(_font, p + Vector2(-44, 4), str(int(line)), HORIZONTAL_ALIGNMENT_RIGHT, 40, 11, Color("9db2cf"))
		line += 80.0
	# Start area and level end.
	var start_area := level_rect(0, 0, width, start)
	if start_area.intersects(canvas):
		draw_rect(start_area, Color(0.37, 0.83, 0.95, 0.06))
		draw_line(level_to_screen(0, start), level_to_screen(width, start), Color(0.37, 0.83, 0.95, 0.5), 1.0)
		draw_string(_font, start_area.position + Vector2(4, 14), "START SCREEN (player area)", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.37, 0.83, 0.95, 0.8))
	var end := level_to_screen(0, level_length())
	if canvas.grow(1).has_point(end):
		draw_line(end, level_to_screen(width, level_length()), Color("ffd166"), 2.0)
		if sideways():
			draw_string(_font, end + Vector2(-104, 14), "LEVEL END", HORIZONTAL_ALIGNMENT_RIGHT, 100, 11, Color("ffd166"))
		else:
			draw_string(_font, end + Vector2(4, 14), "LEVEL END", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("ffd166"))
	draw_rect(level_rect(0, view_bottom, width, visible_length()), Color(1, 1, 1, 0.25), false, 1.0)
	_draw_exits()
	_draw_blocks()
	_draw_placed()
	_draw_npcs()
	_draw_spots()
	_draw_waves()
	# Enemies.
	var enemies: Array = definition["enemies"]
	for i in enemies.size():
		var e: Dictionary = enemies[i]
		var p := level_to_screen(e["x"], e["at"])
		if not Rect2(Vector2.ZERO, size).grow(20).has_point(p):
			continue
		art.draw_enemy(self, e["type"], p, s)
		if i in selected:
			var half := maxf(8.0, _half_size(e))
			draw_rect(Rect2(p - Vector2(half, half) * s, Vector2(half, half) * 2 * s), Color.WHITE, false, 1.0)
			if _half_size(e) > 0.0:  # an own type: show its hit size
				draw_arc(p, float(art.enemy_types[e["type"]]["radius"]) * s, 0, TAU, 32, Color("ffd166"), 1.0)
	_draw_selection_box()
	_draw_minimap()
	# Player start.
	var pp := level_to_screen(definition["player"]["x"], _player_at())
	art.draw_player(self, pp, s)
	draw_string(_font, pp + Vector2(-20, 12 * s), "PLAYER", HORIZONTAL_ALIGNMENT_CENTER, 40, 10, Color(0.37, 0.83, 0.95, 0.9))


func _draw_selection_box() -> void:
	if _drag == Drag.BOX:
		var box := Rect2(_box_from, Vector2.ZERO).expand(_box_to)
		draw_rect(box, Color(1, 1, 1, 0.08))
		draw_rect(box, Color(1, 1, 1, 0.7), false, 1.0)


## The square map of a Wave Survival game.
func _draw_arena() -> void:
	var s := pixel_scale()
	var field := field_size()
	var map := level_rect(0, 0, field.x, field.y)
	art.background.draw(self, map, Vector2.ZERO, Vector2.ZERO, s)
	for i in range(1, field.x / 32):
		draw_line(level_to_screen(i * 32, 0), level_to_screen(i * 32, field.y), Color(1, 1, 1, 0.07))
		draw_line(level_to_screen(0, i * 32), level_to_screen(field.x, i * 32), Color(1, 1, 1, 0.07))
	draw_rect(map, Color(0.37, 0.83, 0.95, 0.5), false, 1.0)
	_draw_exits()
	_draw_blocks()
	_draw_placed()
	_draw_npcs()
	_draw_spots()
	_draw_selection_box()
	var ship := level_to_screen(definition["player"]["x"], _player_at())
	art.draw_player(self, ship, s)
	draw_string(_font, ship + Vector2(-20, 12 * s), "PLAYER", HORIZONTAL_ALIGNMENT_CENTER, 40, 10, Color(0.37, 0.83, 0.95, 0.9))
