class_name LevelCanvas
extends Control
## The level map in the arcade editor. Shows the whole scrolling level as a
## vertical strip (start at the bottom), and lets the player place, move and
## erase the player ship and enemies, and paint terrain blocks on a grid.
##
## Level coordinates: x in field pixels, "at" = distance from the level start.
## The first screen (at < field height) is the player's start area; enemies are
## placed above it and fly in from the top when the scroll reaches them.

signal changed
## The selected enemies or blocks changed (indices into the definition's lists).
signal selection_changed(enemies: Array, blocks: Array)
## The visible part of the level moved (minimap jump).
signal changed_view

const SNAP := 4
const PICK_RADIUS := 10.0
## Outline colours for waves on the map, by wave order.
const WAVE_COLORS := [Color("ffd166"), Color("06d6a0"), Color("ef476f"), Color("118ab2"), Color("c77dff"), Color("f78c6b")]

## "select", "player", "erase", an enemy type id or a terrain block id
## (built-in or one of the game's own).
var tool := "select"
var definition: Dictionary
## What the ship, enemies and blocks look like, and which types the game has.
var art := GameArt.new()
## Level distance shown at the bottom edge of the canvas.
var view_bottom := 0.0
## Selected enemy indices.
var selected: Array[int] = []
## Selected terrain block indices.
var selected_blocks: Array[int] = []

enum Drag { NONE, PLAYER, GROUP, BOX, BLOCKS }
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


func delete_selected() -> void:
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
		if not selected.is_empty() or not selected_blocks.is_empty():
			delete_selected()
			accept_event()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_A and event.ctrl_pressed:
		_set_selection(range(definition["enemies"].size()), range(definition["blocks"].size()))
		accept_event()


func _on_left_press(screen_pos: Vector2, shift: bool) -> void:
	var p := screen_to_level(screen_pos)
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
			if not art.enemy_types.has(tool):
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
		lo = lo.max(Vector2(8, ArcadeFormat.FIELD_HEIGHT) - o)
		hi = hi.min(Vector2(ArcadeFormat.FIELD_WIDTH - 8, level_length()) - o)
	var size := ShooterBlocks.BLOCK_SIZE
	for o in _drag_block_origins.values():
		lo = lo.max(-o)
		hi = hi.min(Vector2(ArcadeFormat.FIELD_WIDTH - size, level_length() - size) - o)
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
			player["x"] = int(clampf(snappedf(p.x, SNAP), 8, ArcadeFormat.FIELD_WIDTH - 8))
			var at := clampf(snappedf(p.y, SNAP), 6, ArcadeFormat.FIELD_HEIGHT - 20)
			player["y"] = int(ArcadeFormat.FIELD_HEIGHT - at)
			changed.emit()
		Drag.GROUP:
			_drag_group(p)
		Drag.BOX:
			_box_to = screen_pos
		Drag.BLOCKS:
			_paint_blocks(p)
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
	if x < 0 or x >= ArcadeFormat.FIELD_WIDTH or at < 0 or at >= level_length():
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
		clampf(snappedf(p.x, SNAP), 8, ArcadeFormat.FIELD_WIDTH - 8),
		clampf(snappedf(p.y, SNAP), ArcadeFormat.FIELD_HEIGHT, level_length()))


## Returns -1 for the player, an enemy index, or -2 for nothing.
func _pick(p: Vector2) -> int:
	var best := -2
	var best_d := INF
	var enemies: Array = definition["enemies"]
	for i in enemies.size():
		var d := p.distance_to(Vector2(enemies[i]["x"], enemies[i]["at"]))
		if d < best_d and d < maxf(PICK_RADIUS, _half_height(enemies[i])):
			best_d = d
			best = i
	if p.distance_to(Vector2(definition["player"]["x"], _player_at())) < minf(best_d, PICK_RADIUS):
		best = -1
	return best


## Half the height of an enemy's art. Only the game's own types say how tall they are.
func _half_height(e: Dictionary) -> float:
	return float(art.enemy_types.get(e["type"], {}).get("height", 0)) / 2.0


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
	if _set_block(p, ""):
		changed.emit()
	return false


func _set_selection(indices: Array, block_indices: Array = []) -> void:
	selected.assign(indices)
	selected_blocks.assign(block_indices)
	selection_changed.emit(selected.duplicate(), selected_blocks.duplicate())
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
	var block := Vector2(r.size.x / ArcadeFormat.FIELD_WIDTH, k) * ShooterBlocks.BLOCK_SIZE
	for b in definition["blocks"]:
		var corner := Vector2(r.position.x + float(b["x"]) / ArcadeFormat.FIELD_WIDTH * r.size.x, r.end.y - float(b["at"]) * k - block.y)
		if corner.y >= r.position.y - block.y:
			draw_rect(Rect2(corner, block.max(Vector2.ONE)), Color(art.block_color(b["type"]), 0.8))
	for e in definition["enemies"]:
		var p := Vector2(r.position.x + float(e["x"]) / ArcadeFormat.FIELD_WIDTH * r.size.x, r.end.y - float(e["at"]) * k)
		draw_rect(Rect2(p - Vector2(1, 1), Vector2(3, 3)), art.enemy_color(e["type"]))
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
			var half := maxf(8.0, _half_height(e))
			var r := Rect2(p - Vector2(half, half) * s, Vector2(half, half) * 2 * s)
			box = r if first else box.merge(r)
			first = false
		if first or box.end.y < 0 or box.position.y > size.y:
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
			label += "  · " + ShooterBlocks.value_label(waves[w]["path"])
		draw_string(_font, box.position + Vector2(2, -4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, c)


## Marks the distance the ship has to pass before a waiting wave moves.
func _draw_wait_line(wave: Dictionary, c: Color) -> void:
	var wait_until := ArcadeFormat.wait_distance(definition, wave)
	if wait_until <= 0:
		return
	var from := level_to_screen(0, wait_until)
	draw_dashed_line(from, from + Vector2(ArcadeFormat.FIELD_WIDTH * pixel_scale(), 0), Color(c, 0.9), 2.0, 8.0)
	draw_string(_font, from + Vector2(4, -4), "%s: waits until the ship is here" % wave["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, c)


static func section_color(i: int) -> Color:
	return WAVE_COLORS[(i + 3) % WAVE_COLORS.size()].lightened(0.25)


func _draw_blocks() -> void:
	var tile := Vector2.ONE * ShooterBlocks.BLOCK_SIZE * pixel_scale()
	var boxes := {}  # section id -> outline around its blocks
	for b in definition["blocks"]:
		if float(b["at"]) >= level_length():
			continue
		var r := Rect2(level_to_screen(b["x"], b["at"]) - Vector2(0, tile.y), tile)
		if b.has("section"):
			boxes[b["section"]] = boxes[b["section"]].merge(r) if boxes.has(b["section"]) else r
		if r.end.y > 0 and r.position.y < size.y:
			draw_texture_rect(art.block_texture(b["type"]), r, false)
	for i in selected_blocks:
		var b: Dictionary = definition["blocks"][i]
		var r := Rect2(level_to_screen(b["x"], b["at"]) - Vector2(0, tile.y), tile)
		draw_rect(r, Color(1, 1, 1, 0.25))
		draw_rect(r.grow(-1), Color.WHITE, false, 2.0)
	var sections: Array = definition["sections"]
	for i in sections.size():
		if not boxes.has(sections[i]["id"]):
			continue
		var box: Rect2 = boxes[sections[i]["id"]].grow(3)
		var c := section_color(i)
		draw_rect(box, c, false, 2.0)
		draw_string(_font, Vector2(box.position.x + 2, box.end.y + 12), "Section: %s" % sections[i]["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, c)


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
	_draw_blocks()
	_draw_waves()
	# Enemies.
	var enemies: Array = definition["enemies"]
	for i in enemies.size():
		var e: Dictionary = enemies[i]
		var p := level_to_screen(e["x"], e["at"])
		if p.y < -20 or p.y > size.y + 20:
			continue
		art.draw_enemy(self, e["type"], p, s)
		if i in selected:
			var half := maxf(8.0, _half_height(e))
			draw_rect(Rect2(p - Vector2(half, half) * s, Vector2(half, half) * 2 * s), Color.WHITE, false, 1.0)
			if _half_height(e) > 0.0:  # an own type: show its hit size
				draw_arc(p, float(art.enemy_types[e["type"]]["radius"]) * s, 0, TAU, 32, Color("ffd166"), 1.0)
	if _drag == Drag.BOX:
		var box := Rect2(_box_from, Vector2.ZERO).expand(_box_to)
		draw_rect(box, Color(1, 1, 1, 0.08))
		draw_rect(box, Color(1, 1, 1, 0.7), false, 1.0)
	_draw_minimap()
	# Player start.
	var pp := level_to_screen(definition["player"]["x"], _player_at())
	art.draw_player(self, pp, s)
	draw_string(_font, pp + Vector2(-20, 12 * s), "PLAYER", HORIZONTAL_ALIGNMENT_CENTER, 40, 10, Color(0.37, 0.83, 0.95, 0.9))
