class_name StageCanvas
extends LevelCanvas
## The stage of a beat 'em up in the arcade editor: all segments in a row from
## left to right, with their looks. The player's start, crates and barrels are
## placed on it, and the lines between segments are dragged to change their
## length. The enemies come in waves (see [StagePanel]); the map shows where the
## screen stops for them.
##
## Of [LevelCanvas] it keeps the view: "view_bottom" is the place of the stage
## at the left edge.

## A crate or barrel was picked (its index), or none (-1).
signal prop_selected(index: int)
## The same for a decoration.
signal decor_selected(index: int)
## A segment was clicked.
signal segment_picked(index: int)

## Pixels next to a segment's end that still grab it.
const GRAB := 6.0
## What the tool of a decoration begins with. The sprite's id follows.
const DECOR := "decor:"
const EDGE := Color("ffd166")

## The selected crate or barrel, or -1.
var prop := -1
## The selected decoration, or -1.
var decor := -1
## The segment picked last, which the map outlines.
var segment := 0

enum Hold { NONE, PLAYER, PROP, DECOR, EDGE, EXIT, ITEM, SPOT, NPC }
var _hold := Hold.NONE
var _hold_offset := Vector2.ZERO
var _edge := -1
## What the stage was when an edge was grabbed.
var _before := {}


func set_definition(def: Dictionary, assets: Dictionary = {}) -> void:
	super.set_definition(def, assets)
	prop = -1
	decor = -1
	segment = 0
	_hold = Hold.NONE
	prop_selected.emit(-1)
	decor_selected.emit(-1)


func field_size() -> Vector2i:
	return BrawlerFormat.SCREEN


func pixel_scale() -> float:
	return maxf(1.0, floorf((size.y - LABEL_ROOM - MINIMAP_ROOM) / BrawlerFormat.SCREEN.y * 2.0) / 2.0)


func field_origin() -> float:
	return LABEL_ROOM + maxf(0.0, floorf((size.y - LABEL_ROOM - MINIMAP_ROOM - BrawlerFormat.SCREEN.y * pixel_scale()) / 2.0))


func visible_length() -> float:
	return size.x / pixel_scale()


func level_length() -> float:
	return float(BrawlerFormat.stage_length(definition)) if not definition.is_empty() else 1.0


func stage_to_screen(pos: Vector2) -> Vector2:
	return Vector2((pos.x - view_bottom) * pixel_scale(), field_origin() + pos.y * pixel_scale())


func screen_to_stage(at: Vector2) -> Vector2:
	return Vector2(at.x / pixel_scale() + view_bottom, (at.y - field_origin()) / pixel_scale())


func show_segment(index: int) -> void:
	segment = index
	view_bottom = clampf(BrawlerFormat.segment_start(definition, index) - 24.0, 0.0, max_view_bottom())
	changed_view.emit()
	queue_redraw()


## Only one of an exit, a crate or a decoration is selected.
func select_exit(index: int, scroll_to := false) -> void:
	if index >= 0:
		select_prop(-1)
	super.select_exit(index, scroll_to)


func select_placed(index: int) -> void:
	select_prop(-1)
	super.select_placed(index)


func select_spot(index: int) -> void:
	select_prop(-1)
	super.select_spot(index)


func _spot_pos(s: Dictionary) -> Vector2:
	return Vector2(s["x"], s["y"])


func select_npc(index: int) -> void:
	select_prop(-1)
	super.select_npc(index)


func _pick_npc(p: Vector2) -> int:
	return definition.get("placed_npcs", []).find_custom(func(n): return _is_on(p, Vector2(n["x"], n["y"]), art.npc_size(n["npc"]).max(Vector2(16, 16))))


func _pick_placed(p: Vector2) -> int:
	return definition.get("placed_items", []).find_custom(func(i): return _is_on(p, Vector2(i["x"], i["y"]), Vector2(18, 18)))


func _scroll_to_exit() -> void:
	view_bottom = clampf(definition["exits"][exit]["x"] - visible_length() / 2.0, 0.0, max_view_bottom())


func _pick_exit(p: Vector2) -> int:
	return definition.get("exits", []).find_custom(func(e): return _exit_box(e).has_point(p))


static func _exit_box(e: Dictionary) -> Rect2:
	var at := LevelExits.foot(e)
	return Rect2(at.x - 23, at.y - 74, 46, 72) if LevelExits.is_top(e) else Rect2(at.x - 24, at.y - 14, 48, 24)


func select_prop(index: int) -> void:
	if (exit >= 0 or placed >= 0 or spot >= 0 or placed_npc >= 0) and index >= 0:
		select_exit(-1)
	prop = index
	prop_selected.emit(index)
	if decor >= 0:
		decor = -1
		decor_selected.emit(-1)
	queue_redraw()


func select_decor(index: int) -> void:
	if (exit >= 0 or placed >= 0 or spot >= 0 or placed_npc >= 0) and index >= 0:
		select_exit(-1)
	if prop >= 0:
		prop = -1
		prop_selected.emit(-1)
	decor = index
	decor_selected.emit(index)
	queue_redraw()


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
	if decor >= 0:
		definition["decor"].remove_at(decor)
		select_decor(-1)
		changed.emit()
		return
	if prop < 0:
		return
	definition["props"].remove_at(prop)
	select_prop(-1)
	changed.emit()


# --- Input ----------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if definition.is_empty():
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT: scroll_by(-40)
			MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT: scroll_by(40)
			MOUSE_BUTTON_LEFT:
				if _minimap_rect().has_point(event.position):
					_jump_minimap(event.position)
				else:
					_press(event.position)
			MOUSE_BUTTON_RIGHT: _erase(event.position)
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_hold = Hold.NONE
	elif event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			if _hold != Hold.NONE:
				_move_held(event.position)
			elif _minimap_rect().has_point(event.position):
				_jump_minimap(event.position)
		else:
			mouse_default_cursor_shape = Control.CURSOR_HSIZE if tool == "select" and _edge_at(event.position) >= 0 else Control.CURSOR_ARROW
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_DELETE, KEY_BACKSPACE] and (exit >= 0 or placed >= 0 or spot >= 0 or placed_npc >= 0 or prop >= 0 or decor >= 0):
		delete_selected()
		accept_event()


func _press(at: Vector2) -> void:
	var p := screen_to_stage(at)
	if tool == "player":
		_hold = Hold.PLAYER
		_hold_offset = Vector2.ZERO
		_move_held(at)
	elif tool == "erase":
		_erase(at)
	elif tool == "item":
		if _add_placed(p):
			_hold = Hold.ITEM
			_hold_offset = Vector2.ZERO
	elif tool == "story":
		if _add_spot(p):
			_hold = Hold.SPOT
			_hold_offset = Vector2.ZERO
	elif tool == "npc":
		if _add_npc(p):
			_hold = Hold.NPC
			_hold_offset = Vector2.ZERO
	elif tool == "exit":
		if _add_exit(p):
			_hold = Hold.EXIT
			_hold_offset = Vector2.ZERO
	elif BrawlerBlocks.PROPS.has(tool):
		if definition["props"].size() >= BrawlerFormat.MAX_PROPS:
			return
		var pos := _on_floor(p, 12)
		definition["props"].append({"type": tool, "x": int(pos.x), "y": int(pos.y), "holds": ""})
		select_prop(definition["props"].size() - 1)
		_hold = Hold.PROP
		_hold_offset = pos - p
		changed.emit()
	elif tool.begins_with(DECOR):
		var pieces: Array = definition.get_or_add("decor", [])
		if pieces.size() >= BrawlerFormat.MAX_DECOR:
			return
		# On the street it stands between the fighters, above that it hangs on the wall.
		var piece := {"sprite": tool.trim_prefix(DECOR), "x": 0, "y": 0, "place": "between" if p.y >= BrawlerFormat.FLOOR_TOP else "behind", "flip": false}
		pieces.append(piece)
		_put_decor(piece, p)
		select_decor(pieces.size() - 1)
		_hold = Hold.DECOR
		_hold_offset = Vector2.ZERO
		changed.emit()
	elif _pick_spot(p) >= 0:
		select_spot(_pick_spot(p))
		_hold = Hold.SPOT
		_hold_offset = _spot_pos(definition["story_spots"][spot]) - p
	elif _pick_npc(p) >= 0:
		select_npc(_pick_npc(p))
		_hold = Hold.NPC
		_hold_offset = _spot_pos(definition["placed_npcs"][placed_npc]) - p
	elif _decor_hit(p) >= 0 and _pick_placed(p) < 0:
		var piece: Dictionary = definition["decor"][_decor_hit(p)]
		select_decor(_decor_hit(p))
		_hold = Hold.DECOR
		_hold_offset = Vector2(piece["x"], piece["y"]) - p
	else:
		var hit := _prop_at(p)
		select_prop(hit)
		if exit >= 0 or placed >= 0 or spot >= 0 or placed_npc >= 0:
			select_exit(-1)
		if hit >= 0:
			_hold = Hold.PROP
			_hold_offset = Vector2(definition["props"][hit]["x"], definition["props"][hit]["y"]) - p
		elif _is_on(p, Vector2(definition["player"]["x"], definition["player"]["y"]), Vector2(20, 44)):
			_hold = Hold.PLAYER
			_hold_offset = Vector2(definition["player"]["x"], definition["player"]["y"]) - p
		elif _pick_placed(p) >= 0:
			select_placed(_pick_placed(p))
			_hold = Hold.ITEM
			_hold_offset = Vector2(definition["placed_items"][placed]["x"], definition["placed_items"][placed]["y"]) - p
		elif _pick_exit(p) >= 0:
			select_exit(_pick_exit(p))
			_hold = Hold.EXIT
			_hold_offset = Vector2(definition["exits"][exit]["x"] - p.x, 0)
		elif _edge_at(at) >= 0:
			_hold = Hold.EDGE
			_edge = _edge_at(at)
			_before = {"segments": definition["segments"].duplicate(true), "props": definition["props"].duplicate(true), "decor": definition.get("decor", []).duplicate(true),
				"exits": definition.get("exits", []).duplicate(true), "placed_items": definition.get("placed_items", []).duplicate(true),
				"story_spots": definition.get("story_spots", []).duplicate(true), "placed_npcs": definition.get("placed_npcs", []).duplicate(true)}
			_hold_offset = Vector2(BrawlerFormat.segment_start(definition, _edge + 1) - p.x, 0)
		else:
			segment = BrawlerFormat.segment_at(definition, p.x)
			segment_picked.emit(segment)


func _move_held(at: Vector2) -> void:
	var p := screen_to_stage(at) + _hold_offset
	match _hold:
		Hold.PLAYER:
			definition["player"]["x"] = int(clampf(snappedf(p.x, SNAP), 12, BrawlerFormat.SCREEN.x - 12))
			definition["player"]["y"] = int(clampf(snappedf(p.y, 2), BrawlerFormat.FLOOR_TOP, BrawlerFormat.FLOOR_BOTTOM))
		Hold.PROP:
			var pos := _on_floor(p, 12)
			definition["props"][prop]["x"] = int(pos.x)
			definition["props"][prop]["y"] = int(pos.y)
		Hold.DECOR:
			_put_decor(definition["decor"][decor], p)
		Hold.EXIT:
			LevelExits.put(definition, exit, p)
		Hold.SPOT:
			GameItems.put_piece(definition, definition["story_spots"][spot], p)
		Hold.NPC:
			GameItems.put_piece(definition, definition["placed_npcs"][placed_npc], p)
		Hold.ITEM:
			GameItems.put(definition, placed, p)
		Hold.EDGE:
			# Always from what it was, so moving the edge there and back loses nothing.
			for i in definition["segments"].size():
				definition["segments"][i]["length"] = _before["segments"][i]["length"]
			definition["props"].assign(_before["props"].duplicate(true))
			for key in ["decor", "exits", "placed_items", "story_spots", "placed_npcs"]:
				if definition.has(key):
					definition[key].assign(_before[key].duplicate(true))
			BrawlerFormat.set_segment_length(definition, _edge, int(snappedf(p.x, 20)) - BrawlerFormat.segment_start(definition, _edge))
	changed.emit()
	queue_redraw()


func _erase(at: Vector2) -> void:
	if _pick_spot(screen_to_stage(at)) >= 0:
		remove_spot(_pick_spot(screen_to_stage(at)))
		return
	if _pick_npc(screen_to_stage(at)) >= 0:
		remove_npc(_pick_npc(screen_to_stage(at)))
		return
	if _pick_placed(screen_to_stage(at)) >= 0:
		remove_placed(_pick_placed(screen_to_stage(at)))
		return
	var piece := _decor_hit(screen_to_stage(at))
	if piece >= 0:
		definition["decor"].remove_at(piece)
		select_decor(-1)
		changed.emit()
		return
	var hit := _prop_at(screen_to_stage(at))
	if hit >= 0:
		definition["props"].remove_at(hit)
		select_prop(-1)
		changed.emit()
	elif _pick_exit(screen_to_stage(at)) >= 0:
		remove_exit(_pick_exit(screen_to_stage(at)))


func _put_decor(piece: Dictionary, p: Vector2) -> void:
	var stands: bool = piece["place"] == "between"
	piece["x"] = int(clampf(roundf(p.x), 0, level_length() - 1))
	piece["y"] = int(clampf(roundf(p.y), BrawlerFormat.FLOOR_TOP if stands else 1, BrawlerFormat.SCREEN.y))


## The decoration to pick at a point: the one in front if several are there. A
## crate, a barrel or the player wins over one that is behind them.
func _decor_hit(p: Vector2) -> int:
	var pieces: Array = definition.get("decor", [])
	var foot := -1.0
	var taken := _prop_at(p)
	if taken >= 0:
		foot = definition["props"][taken]["y"]
	elif _is_on(p, Vector2(definition["player"]["x"], definition["player"]["y"]), Vector2(20, 44)):
		foot = definition["player"]["y"]
	var best := -1
	var best_depth := foot
	for i in pieces.size():
		if not art.decor_rect(pieces[i]).has_point(p):
			continue
		var depth: float = {"behind": 0.0, "between": float(pieces[i]["y"]), "front": 1000.0}[pieces[i]["place"]]
		if depth >= best_depth:
			best = i
			best_depth = depth
	return best


func _on_floor(p: Vector2, margin: float) -> Vector2:
	return Vector2(clampf(snappedf(p.x, 2), margin, level_length() - margin), clampf(snappedf(p.y, 2), BrawlerFormat.FLOOR_TOP, BrawlerFormat.FLOOR_BOTTOM))


## True if a point is on something of this size that stands on [param foot].
static func _is_on(p: Vector2, foot: Vector2, box: Vector2) -> bool:
	return Rect2(foot - Vector2(box.x / 2.0, box.y), box + Vector2(0, 3)).has_point(p)


## The crate or barrel at a point: the one at the front if several are there.
func _prop_at(p: Vector2) -> int:
	var best := -1
	var props: Array = definition["props"]
	for i in props.size():
		if _is_on(p, Vector2(props[i]["x"], props[i]["y"]), Vector2(24, 28)) and (best < 0 or props[i]["y"] >= props[best]["y"]):
			best = i
	return best


## The segment whose end is at a point of the canvas, or -1.
func _edge_at(at: Vector2) -> int:
	if at.y < field_origin() or at.y > field_origin() + BrawlerFormat.SCREEN.y * pixel_scale():
		return -1
	for i in definition["segments"].size():
		if absf(at.x - (BrawlerFormat.segment_start(definition, i + 1) - view_bottom) * pixel_scale()) <= GRAB:
			return i
	return -1


# --- Minimap --------------------------------------------------------------------

func _minimap_rect() -> Rect2:
	return Rect2(4, field_origin() + BrawlerFormat.SCREEN.y * pixel_scale() + 14, size.x - 8, MINIMAP_SIZE)


func _jump_minimap(p: Vector2) -> void:
	var r := _minimap_rect()
	view_bottom = clampf((p.x - r.position.x) / r.size.x * level_length() - visible_length() / 2.0, 0.0, max_view_bottom())
	queue_redraw()
	changed_view.emit()


func _draw_minimap() -> void:
	var r := _minimap_rect()
	var k := r.size.x / level_length()
	draw_rect(r, Color("0b0d1f"))
	var at := 0.0
	for i in definition["segments"].size():
		var s: Dictionary = definition["segments"][i]
		var part := Rect2(r.position.x + at * k, r.position.y, float(s["length"]) * k, r.size.y)
		draw_rect(part, segment_color(i).darkened(0.55))
		if part.size.x > 24:
			draw_string(_font, part.position + Vector2(4, 12), String(s["name"]), HORIZONTAL_ALIGNMENT_LEFT, part.size.x - 6, 10, segment_color(i).lightened(0.4))
		draw_rect(Rect2(part.end.x - 1, r.position.y, 1, r.size.y), EDGE)
		at += float(s["length"])
	for p in definition["props"]:
		draw_rect(Rect2(r.position.x + p["x"] * k - 1, r.end.y - 8, 3, 3), Color("d9a566") if p["type"] == "crate" else Color("6fa8e8"))
	for i in definition.get("placed_items", []):
		draw_rect(Rect2(r.position.x + i["x"] * k - 1, r.end.y - 12, 3, 3), Color("ffd166"))
	for n in definition.get("placed_npcs", []):
		draw_rect(Rect2(r.position.x + n["x"] * k - 1, r.end.y - 16, 3, 5), NPC)
	for s in definition.get("story_spots", []):
		draw_rect(Rect2(r.position.x + s["x"] * k, r.position.y, 1, r.size.y), Color(SPOT, 0.8))
	for e in definition.get("exits", []):
		draw_rect(Rect2(r.position.x + e["x"] * k - 2, r.position.y + 14 if LevelExits.is_top(e) else r.end.y - 5, 5, 5), Color("5fd3f3"))
	var win := Rect2(r.position.x + view_bottom * k, r.position.y, visible_length() * k, r.size.y).intersection(r)
	draw_rect(win, Color(1, 1, 1, 0.12))
	draw_rect(win, Color(1, 1, 1, 0.7), false, 1.0)
	draw_rect(r, Color(1, 1, 1, 0.25), false, 1.0)


static func segment_color(i: int) -> Color:
	return WAVE_COLORS[i % WAVE_COLORS.size()]


# --- Drawing --------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("15172b"))
	if definition.is_empty():
		return
	var s := pixel_scale()
	var top := field_origin()
	var high := BrawlerFormat.SCREEN.y * s
	var shown := minf(size.x, (level_length() - view_bottom) * s)
	StageArt.draw(self, definition["segments"], view_bottom, Rect2(0, top, shown, high), s, art)
	# The floor everyone walks on.
	for y in [BrawlerFormat.FLOOR_TOP, BrawlerFormat.FLOOR_BOTTOM]:
		draw_dashed_line(Vector2(0, top + y * s), Vector2(shown, top + y * s), Color(1, 1, 1, 0.25), 1.0, 6.0)
	var from := 0.0
	for i in definition["segments"].size():
		_draw_segment(i, from)
		from += float(definition["segments"][i]["length"])
	_draw_exits()
	_draw_decor("behind")
	# Crates, barrels and what stands on the street, from back to front.
	var standing := []
	for i in definition["props"].size():
		standing.append([definition["props"][i]["y"], _draw_prop.bind(i)])
	var pieces: Array = definition.get("decor", [])
	for i in pieces.size():
		if pieces[i]["place"] == "between":
			standing.append([pieces[i]["y"], _draw_piece.bind(i)])
	var items: Array = definition.get("placed_items", [])
	for i in items.size():
		standing.append([items[i]["y"], _draw_one_placed.bind(i)])
	var friends: Array = definition.get("placed_npcs", [])
	for i in friends.size():
		if art.npc_types.has(friends[i]["npc"]):
			standing.append([friends[i]["y"], _draw_npc.bind(i, stage_to_screen(_spot_pos(friends[i]) - Vector2(0, art.npc_size(friends[i]["npc"]).y / 2.0)))])
	var start := stage_to_screen(Vector2(definition["player"]["x"], definition["player"]["y"]))
	standing.append([definition["player"]["y"], func(): art.draw_fighter(self, "", "idle", 0, start, 1.0, Color.WHITE, s)])
	standing.sort_custom(func(a, b): return a[0] < b[0])
	for one in standing:
		one[1].call()
	_draw_decor("front")
	StageArt.draw_front(self, definition["segments"], view_bottom, Rect2(0, top, shown, high), s, art, _placed())
	_draw_spots()
	_label(start + Vector2(-40, 12), "PLAYER", Color("5fd3f3"), 80)
	draw_rect(Rect2(0, top, shown, high), Color(1, 1, 1, 0.25), false, 1.0)
	_draw_minimap()


func _draw_exits() -> void:
	var exits: Array = definition.get("exits", [])
	for i in exits.size():
		var foot := LevelExits.foot(exits[i])
		if foot.x < view_bottom - 60 or foot.x > view_bottom + visible_length() + 60:
			continue
		ExitArt.draw(self, exits[i]["look"], stage_to_screen(foot), pixel_scale(), exits[i]["open"])
		_draw_needed(exits[i], stage_to_screen(foot - Vector2(0, 46 if LevelExits.is_top(exits[i]) else 24)))
		_label_exit(i, stage_to_screen(foot - Vector2(0, 80 if LevelExits.is_top(exits[i]) else 30)))
		if i == exit:
			var box := _exit_box(exits[i])
			draw_rect(Rect2(stage_to_screen(box.position), box.size * pixel_scale()), Color.WHITE, false, 1.0)


func _draw_spots() -> void:
	var spots: Array = definition.get("story_spots", [])
	for i in spots.size():
		var x := float(spots[i]["x"])
		draw_dashed_line(stage_to_screen(Vector2(x, BrawlerFormat.FLOOR_TOP)), stage_to_screen(Vector2(x, BrawlerFormat.FLOOR_BOTTOM)), Color(SPOT, 0.8), 1.0, 5.0)
		_draw_spot_mark(i, stage_to_screen(_spot_pos(spots[i])))


func _draw_one_placed(i: int) -> void:
	var piece: Dictionary = definition["placed_items"][i]
	if not art.item_types.has(piece["item"]):
		return
	var half: float = art.item_size(piece["item"]).y / 2.0 + 2
	var at := stage_to_screen(Vector2(piece["x"], piece["y"] - half))
	draw_rect(Rect2(stage_to_screen(Vector2(piece["x"] - 7, piece["y"] - 1)), Vector2(14, 3) * pixel_scale()), Color(0, 0, 0, 0.3))
	art.draw_item(self, piece["item"], at, pixel_scale())
	_draw_when(piece, at + Vector2(9, -7) * pixel_scale())
	if i == placed:
		draw_rect(Rect2(at, Vector2.ZERO).grow(10 * pixel_scale()), Color.WHITE, false, 1.0)


## Where the player, NPCs, crates and barrels stand. The foreground fades there.
func _placed() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for p in [definition["player"]] + definition["props"] + definition.get("placed_npcs", []):
		out.append(Rect2(p["x"] - view_bottom - 12, p["y"] - 40, 24, 40))
	return out


func _label(at: Vector2, text: String, color: Color, width := -1.0, font_size := 11) -> void:
	var align := HORIZONTAL_ALIGNMENT_CENTER if width > 0 else HORIZONTAL_ALIGNMENT_LEFT
	draw_string_outline(_font, at, text, align, width, font_size, 4, Color(0, 0, 0, 0.8))
	draw_string(_font, at, text, align, width, font_size, color)


func _draw_decor(place: String) -> void:
	var pieces: Array = definition.get("decor", [])
	for i in pieces.size():
		if pieces[i]["place"] == place:
			_draw_piece(i)


func _draw_piece(i: int) -> void:
	var piece: Dictionary = definition["decor"][i]
	var r := art.decor_rect(piece)
	if r.end.x < view_bottom or r.position.x > view_bottom + visible_length():
		return
	var strength := 1.0
	if piece["place"] == "front":
		strength = StagePicture.strength_of(Rect2(r.position - Vector2(view_bottom, 0), r.size), _placed())
	art.draw_decor(self, piece, stage_to_screen(Vector2(piece["x"], piece["y"])), pixel_scale(), Color(1, 1, 1, strength))
	if i == decor:
		draw_rect(Rect2(stage_to_screen(r.position), r.size * pixel_scale()).grow(1), Color.WHITE, false, 1.0)


func _draw_prop(i: int) -> void:
	var p: Dictionary = definition["props"][i]
	var s := pixel_scale()
	var foot := stage_to_screen(Vector2(p["x"], p["y"]))
	ItemArt.draw(self, p["type"], foot, s)
	if art.item_types.has(p["holds"]):
		art.draw_item(self, p["holds"], foot - Vector2(0, 14 * s), s, 16 * s, Color(1, 1, 1, 0.9))
	elif p["holds"] in BrawlerBlocks.ITEMS:
		ItemArt.draw(self, p["holds"], foot - Vector2(0, 7 * s), maxf(1.0, s - 0.5), Color(1, 1, 1, 0.9))
	if i == prop:
		draw_rect(Rect2(foot - Vector2(14, 28) * s, Vector2(28, 30) * s), Color.WHITE, false, 1.0)


## Name and end of a segment, and the place where its waves are fought.
func _draw_segment(i: int, from: float) -> void:
	var s: Dictionary = definition["segments"][i]
	var k := pixel_scale()
	var end := from + float(s["length"])
	if end < view_bottom or from > view_bottom + visible_length():
		return
	var top := field_origin()
	var high := BrawlerFormat.SCREEN.y * k
	var c := segment_color(i)
	var left := (from - view_bottom) * k
	var right := (end - view_bottom) * k
	draw_rect(Rect2(left, 0, right - left, LABEL_ROOM - 2), c.darkened(0.55 if i != segment else 0.3))
	# The name stays in view while its segment is.
	draw_string(_font, Vector2(maxf(left, 0) + 6, 12), "%d. %s" % [i + 1, s["name"]], HORIZONTAL_ALIGNMENT_LEFT, maxf(1.0, right - maxf(left, 0) - 8), 11, Color.WHITE)
	var arena := Rect2((end - BrawlerFormat.SCREEN.x - view_bottom) * k, top, BrawlerFormat.SCREEN.x * k, high)
	draw_rect(Rect2(arena.position, Vector2(1, high)), Color(c, 0.5))
	var y := top + 14
	_label(Vector2(arena.position.x + 6, y), "The screen stops here until all are beaten:", Color(1, 1, 1, 0.85))
	var number := 0
	for w in definition["waves"]:
		if w["on_cue"] or w["segment"] != s["id"]:
			continue
		number += 1
		y += 22
		if y > top + high * 0.5:
			break
		_draw_wave(Vector2(arena.position.x + 6, y), number, w)
	if number == 0:
		_label(Vector2(arena.position.x + 6, y + 16), "No waves yet: the player walks on.", Color("9db2cf"))
	if i + 1 < definition["segments"].size():
		var joins := BrawlerFormat.joins_next(definition["segments"], i)
		_label(Vector2(right - 148, top + high - 8), "Same look: scrolls on" if joins else "Walks off to the next look", EDGE, 140)
	draw_rect(Rect2(right - 1, top, 3, high), EDGE)
	draw_rect(Rect2(right - 5, top + high / 2 - 14, 11, 28), EDGE)
	for line in 3:
		draw_rect(Rect2(right - 3, top + high / 2 - 5 + line * 4, 7, 1), Color("5a4310"))


func _draw_wave(at: Vector2, number: int, wave: Dictionary) -> void:
	var name := "%d. %s" % [number, wave["name"]]
	var x := at.x + 8 + _font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_rect(Rect2(at - Vector2(3, 14), Vector2(x - at.x + wave["groups"].size() * 44 + 2, 20)), Color(0.05, 0.05, 0.12, 0.75))
	_label(at, name, Color.WHITE)
	for g in wave["groups"]:
		draw_texture_rect(art.fighter_icon(g["type"]), Rect2(x, at.y - 13, 18, 18), false)
		_label(Vector2(x + 20, at.y), "x%d" % g["count"], art.enemy_color(g["type"]))
		x += 44
