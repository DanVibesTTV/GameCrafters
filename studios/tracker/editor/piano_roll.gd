class_name PianoRoll
extends Control
## The piano roll: the same pattern as [PatternGrid], with time from left to right
## and pitch from bottom to top. Every channel has its own colour.
##
## It has no song or cursor of its own. It shows the grid's pattern, moves the
## grid's cursor and edits the same cells through [PatternNotes], so there is
## nothing to convert and both views always hold the same song.
##
## The mouse works on the chosen channel: click to draw a note (drag for its
## length), drag a note to move it, drag its right end to change its length, right
## click to delete it. Shift+click or Shift+drag picks several notes, which then
## move, change pitch, get effects, or are copied and deleted together.
## The strip at the bottom holds the effects of the chosen channel.
## Keys: the grid's, except Left/Right move in time and Up/Down change the pitch.

signal message(text: String)
## A channel or note was picked; new notes should use its instrument.
signal instrument_picked(index: int)

const CHANNEL_COLORS := [Color("5fd3f3"), Color("f5a65b"), Color("7ae582"), Color("ff7b9c"),
	Color("f2dd6e"), Color("b48cf2"), Color("5c8dff"), Color("d9a2c4")]
const KEYS_W := 44.0
const HEADER_H := 26.0
const RULER_H := 16.0
const EFFECTS_H := 34.0
const KEY_H := 13.0
const MIN_ROW_W := 19.0
const BAR := 10.0  # scrollbars
const BLACK_KEYS := [1, 3, 6, 8, 10]
const LOWEST := 1
const HIGHEST := 127

var grid: PatternGrid

## The highest note in view, and how far the view is scrolled to the right.
var _top := 84
var _left := 0.0
## Rows a new note gets: as long as the last one drawn or resized.
var _length := 4
var _bar_v := VScrollBar.new()
var _bar_h := HScrollBar.new()
var _hover := Vector2(-1, -1)
var _font: Font
var _shown_pattern := -1
var _shown_song := ""
## Where a selection in the effect strip began. It ends at the cursor.
var _anchor := 0

## The picked notes, as Vector2i(channel, row they start at) -> true. Empty while
## only the note under the cursor is selected. Read them with [method picked].
var _picked := {}
var _picked_cells: Array
## Copied notes: {"notes": [{"channel", "row", "copy"}], "span": rows, "channels": how many}.
var _clipboard := {}
## Cursor and play position when the view was last drawn, to follow only what moves.
var _seen := Vector2i(-1, -1)
var _by_mouse := false

## "", "draw", "move", "resize", "erase", "box", "effects" or "keys"
var _drag := ""
var _drag_cells: Array  # the pattern's cells, to notice when undo replaces them
var _drag_before: Array  # what was in them
var _drag_note: Dictionary
var _drag_offset := 0
var _drag_at := Vector2i(-1, -1)
var _drag_edited := false
var _drag_moved := false
var _drag_from := Vector2.ZERO
var _drag_rows: Array  # "move" and "box": the notes picked when it began
var _scroll_wait := 0.0


func _init(p_grid: PatternGrid) -> void:
	grid = p_grid
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	_font = ThemeDB.fallback_font
	for bar: ScrollBar in [_bar_v, _bar_h]:
		bar.focus_mode = Control.FOCUS_NONE
		add_child(bar)
	_bar_v.value_changed.connect(func(v): _scroll_to(HIGHEST - int(v), _left))
	_bar_h.value_changed.connect(func(v): _scroll_to(_top, v))
	grid.view_changed.connect(_on_view_changed)
	mouse_exited.connect(func():
		_hover = Vector2(-1, -1)
		queue_redraw())
	resized.connect(func():
		_shown_pattern = -1  # center the notes again
		_on_view_changed())
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	set_process(false)


func _get_minimum_size() -> Vector2:
	return Vector2(KEYS_W + 300, HEADER_H + RULER_H + EFFECTS_H + 8 * KEY_H)


func notes(channel: int = grid.cursor_ch) -> PatternNotes:
	return PatternNotes.new(grid.song, grid.pattern_index, channel)


## The note under the cursor, or {}.
func selected() -> Dictionary:
	return notes().at(grid.cursor_row, true)


## The picked notes that still exist, by channel and time.
func picked() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if _picked.is_empty() or not is_same(_picked_cells, grid.cells()):
		_picked.clear()  # undo or another pattern
		return out
	for key: Vector2i in _picked.keys():
		if key.y < grid.rows() and grid.cells()[key.y][key.x][0] > 0:
			out.append(key)
	out.sort()
	return out


## What edits work on: the picked notes, else the note under the cursor.
func targets() -> Array[Vector2i]:
	var out := picked()
	if out.is_empty():
		var n := selected()
		if not n.is_empty():
			out.append(Vector2i(grid.cursor_ch, n["row"]))
	return out


func pick(keys: Array) -> void:
	_picked.clear()
	_picked_cells = grid.cells()
	for key in keys:
		_picked[key] = true


## The rows an effect goes on, as [channel, first row, last row] for every part.
func effect_spans() -> Array:
	var keys := picked()
	if keys.is_empty() or grid.cursor_field == 2:
		var rows := effect_rows()
		return [[grid.cursor_ch, rows.x, rows.y]]
	return keys.map(func(key): return [key.x, key.y, notes(key.x).at(key.y)["heard_end"] - 1])


## First and last row an effect goes on: the rows picked in the strip, else the note.
func effect_rows() -> Vector2i:
	if grid.cursor_field == 2:
		return Vector2i(mini(_anchor, grid.cursor_row), maxi(_anchor, grid.cursor_row))
	var n := selected()
	if n.is_empty():
		return Vector2i(grid.cursor_row, grid.cursor_row)
	return Vector2i(n["row"], n["heard_end"] - 1)


func select_channel(c: int) -> void:
	_picked.clear()
	_go_to(grid.cursor_row, c)
	_pick_instrument_of(c)
	_center_on_notes()


func _pick_instrument_of(c: int) -> void:
	for row in grid.cells():
		if row[c][0] > 0:
			instrument_picked.emit(row[c][1])
			return


func _on_view_changed() -> void:
	if not is_visible_in_tree() or grid.song.is_empty():
		_shown_pattern = -1
		return
	if _shown_pattern != grid.pattern_index or _shown_song != grid.song["song_id"]:
		_shown_pattern = grid.pattern_index
		_shown_song = grid.song["song_id"]
		_left = 0.0
		_center_on_notes()
	elif _drag == "" and not _by_mouse:
		_follow()
	_seen = Vector2i(grid.cursor_row, grid.play_row)
	if _bar_h.max_value != grid.rows() * _row_w():
		_scroll_to(_top, _left)  # the pattern has a new length
	queue_redraw()


## Keeps the play position in view, or the cursor when keys move it. It leaves the
## view alone if someone scrolled away.
func _follow() -> void:
	var row := grid.play_row
	if row >= 0:
		if row != _seen.y and (_seen.y < 0 or _row_in_view(_seen.y)) and not _row_in_view(row):
			_scroll_to(_top, row * _row_w())  # a page at a time
	elif grid.cursor_row != _seen.x:
		_show_row(grid.cursor_row)


func _row_in_view(row: int) -> bool:
	return _x(row) >= KEYS_W and _x(row + 1) <= _right()


func _show_row(row: int) -> void:
	if not _row_in_view(row):
		var x := row * _row_w()
		_scroll_to(_top, x if x < _left else x + _row_w() - (_right() - KEYS_W))


## Called when the roll takes the grid's place.
func open() -> void:
	if grid.cursor_field == 1:
		grid.cursor_field = 0
	_anchor = grid.cursor_row
	_shown_pattern = -1
	_on_view_changed()


# --- Geometry --------------------------------------------------------------------------

func _row_w() -> float:
	return maxf(MIN_ROW_W, floorf((_right() - KEYS_W) / grid.rows()))


func _roll_top() -> float:
	return HEADER_H + RULER_H


func _roll_bottom() -> float:
	return size.y - EFFECTS_H - (BAR if _bar_h.visible else 0.0)


func _right() -> float:
	return size.x - BAR


func _keys_visible() -> int:
	return maxi(1, int((_roll_bottom() - _roll_top()) / KEY_H))


func _x(row: float) -> float:
	return KEYS_W + row * _row_w() - _left


func _y(note: int) -> float:
	return _roll_top() + (_top - note) * KEY_H


func _row_at(x: float) -> int:
	return clampi(floori((x - KEYS_W + _left) / _row_w()), 0, grid.rows() - 1)


func _note_at(y: float) -> int:
	return clampi(_top - floori((y - _roll_top()) / KEY_H), LOWEST, HIGHEST)


func _in_roll(pos: Vector2) -> bool:
	return pos.x >= KEYS_W and pos.x < minf(_right(), _x(grid.rows())) and pos.y >= _roll_top() and pos.y < _roll_bottom()


func _chip_w() -> float:
	return minf(150.0, size.x / grid.channels())


func _scroll_to(top: int, left: float) -> void:
	if grid.song.is_empty():
		return
	var width := grid.rows() * _row_w()
	var view := _right() - KEYS_W
	_bar_h.visible = width > view
	_top = clampi(top, mini(HIGHEST, LOWEST + _keys_visible() - 1), HIGHEST)
	_left = clampf(left, 0.0, maxf(0.0, width - view))
	_place_bar(_bar_v, Rect2(_right(), _roll_top(), BAR, _roll_bottom() - _roll_top()), HIGHEST - LOWEST + 1, _keys_visible(), HIGHEST - _top)
	_place_bar(_bar_h, Rect2(KEYS_W, size.y - BAR, view, BAR), width, view, _left)
	queue_redraw()


func _place_bar(bar: ScrollBar, box: Rect2, length: float, page: float, value: float) -> void:
	bar.position = box.position
	bar.size = box.size
	bar.max_value = length
	bar.page = page
	bar.set_value_no_signal(value)


## Scrolls to the chosen channel's notes, or to any notes if it has none.
func _center_on_notes() -> void:
	var pitches := []
	for c: int in [grid.cursor_ch] + range(grid.channels()):
		for n in notes(c).all():
			pitches.append(n["note"])
		if not pitches.is_empty():
			break
	var middle: int = (pitches.min() + pitches.max()) / 2 if not pitches.is_empty() else (grid.octave + 1) * 12 + 6
	_scroll_to(middle + _keys_visible() / 2, _left)


func _show_note(note: int) -> void:
	if note > _top or note <= _top - _keys_visible():
		_scroll_to(note + _keys_visible() / 2, _left)


## The chosen channel's note at a point: {"channel", "note"}, or {}. With
## [param any_channel], also another channel's if there is none.
func _hit(pos: Vector2, any_channel: bool = false) -> Dictionary:
	if not _in_roll(pos):
		return {}
	for c: int in [grid.cursor_ch] + (range(grid.channels()) if any_channel else []):
		var n := notes(c).at(_row_at(pos.x), true)
		if not n.is_empty() and n["note"] == _note_at(pos.y):
			return {"channel": c, "note": n}
	return {}


func _on_end(pos: Vector2, n: Dictionary) -> bool:
	var width: float = (n["heard_end"] - n["row"]) * _row_w()
	return pos.x > _x(n["heard_end"]) - minf(7.0, width / 3.0)


# --- Drawing ---------------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PatternGrid.C_BG)
	if grid.song.is_empty():
		return
	_draw_lanes()
	var picks := picked()
	for c in grid.channels():
		if c != grid.cursor_ch:
			_draw_notes(c, picks)
	_draw_notes(grid.cursor_ch, picks)
	_draw_box()
	_draw_ghost()
	_draw_effects()
	draw_rect(Rect2(_right(), HEADER_H, BAR, size.y), PatternGrid.C_BG)
	_draw_keys()
	_draw_channels()


func _draw_lanes() -> void:
	var right := minf(_right(), _x(grid.rows()))
	for i in _keys_visible() + 1:
		var note := _top - i
		if note >= LOWEST:
			var shade := Color("141731") if note % 12 in BLACK_KEYS else Color("1b1f40")
			draw_rect(Rect2(KEYS_W, _y(note), right - KEYS_W, KEY_H - 1), shade)
	for row in grid.rows() + 1:
		var x := _x(row)
		if x < KEYS_W or x > size.x:
			continue
		var strength := 0.4 if row % SongFormat.ROWS_PER_BAR == 0 else (0.18 if row % SongFormat.ROWS_PER_BEAT == 0 else 0.05)
		draw_rect(Rect2(x, _roll_top() if strength < 0.1 else HEADER_H, 1, size.y), Color(1, 1, 1, strength))
		if row % SongFormat.ROWS_PER_BEAT == 0 and row < grid.rows():
			draw_string(_font, Vector2(x + 4, HEADER_H + 12), "%02X" % row, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, PatternGrid.C_ROWNUM)
	_draw_column(grid.cursor_row, Color(PatternGrid.C_CURSOR, 0.14 if has_focus() else 0.06))
	if grid.play_row >= 0:
		_draw_column(grid.play_row, Color(0.48, 0.9, 0.51, 0.3))


func _draw_column(row: int, color: Color) -> void:
	draw_rect(Rect2(_x(row), HEADER_H, _row_w(), size.y - HEADER_H), color)


func _draw_notes(c: int, picks: Array[Vector2i]) -> void:
	var chosen := c == grid.cursor_ch
	var color: Color = CHANNEL_COLORS[c]
	if grid.muted[c]:
		color = color.lerp(Color.GRAY, 0.8)
	var usual := 1.0 if chosen else 0.38
	var list := notes(c)
	var row_seconds := int(grid.song["speed"]) * 2.5 / float(grid.song["bpm"])
	for pitch in list.ringing_in():
		var until := list.first_event()
		if until > 0:
			var r := Rect2(_x(0), _y(pitch) + 1, until * _row_w() - 2, KEY_H - 3)
			draw_rect(r, Color(color, 0.12 * usual))
			draw_rect(r, Color(color, 0.4 * usual), false, 1.0)
	for n in list.all():
		var y := _y(n["note"])
		if y < _roll_top() - KEY_H or y > _roll_bottom():
			continue
		var x := _x(n["row"])
		var width: float = (n["heard_end"] - n["row"]) * _row_w() - 1
		var is_picked := Vector2i(c, n["row"]) in picks
		var strength := 0.8 if is_picked and not chosen else usual
		var fade := list._fade(n["inst"])
		if fade > 0.0:
			# As loud as it is on each row.
			for r in range(n["row"], n["heard_end"]):
				var level := exp(-fade * (r - n["row"]) * row_seconds)
				draw_rect(Rect2(_x(r), y, minf(_row_w(), x + width - _x(r)), KEY_H - 1), Color(color, strength * lerpf(0.25, 1.0, level)))
		else:
			draw_rect(Rect2(x, y, width, KEY_H - 1), Color(color, strength))
		if chosen:
			draw_rect(Rect2(x, y, 2, KEY_H - 1), Color(1, 1, 1, 0.8))
			if n["heard_end"] == grid.rows() and not list.rings_out(n["inst"]):
				# It rings on into the next pattern.
				var tip := Vector2(x + width, y + (KEY_H - 1) / 2)
				draw_colored_polygon([tip, tip + Vector2(-6, -5), tip + Vector2(-6, 5)], PatternGrid.C_BG)
			if width > 30:
				draw_string(_font, Vector2(x + 5, y + 10), SongFormat.note_name(n["note"]), HORIZONTAL_ALIGNMENT_LEFT, width - 6, 10, PatternGrid.C_BG)
		var at_cursor: bool = chosen and picks.is_empty() and grid.cursor_row >= n["row"] and grid.cursor_row < n["heard_end"]
		if is_picked or at_cursor:
			draw_rect(Rect2(x - 1, y - 1, width + 2, KEY_H + 1), Color.WHITE, false, 2.0)


## The rectangle that picks notes, in whole rows and pitches.
func _draw_box() -> void:
	if _drag == "box" and _drag_moved:
		var area := _box()
		var r := Rect2(_x(area.position.x), _y(area.end.y - 1), area.size.x * _row_w(), area.size.y * KEY_H)
		draw_rect(r, Color(1, 1, 1, 0.1))
		draw_rect(r, Color(1, 1, 1, 0.7), false, 1.0)


## Rows and pitches between where the box began and the mouse.
func _box() -> Rect2i:
	var from := Vector2i(_drag_note["row"], _drag_note["note"])
	var low := Vector2i(mini(from.x, _drag_at.x), mini(from.y, _drag_at.y))
	return Rect2i(low, Vector2i(maxi(from.x, _drag_at.x), maxi(from.y, _drag_at.y)) - low + Vector2i.ONE)


## Where a click would put a note.
func _draw_ghost() -> void:
	if _drag != "" or not _picked.is_empty() or Input.is_key_pressed(KEY_SHIFT) or not _in_roll(_hover) or not _hit(_hover).is_empty():
		return
	var row := _row_at(_hover.x)
	var list := notes()
	var length := 1 if list.rings_out(grid.instrument) else _length
	var end := mini(row + length, list._next_note(row))
	var color: Color = CHANNEL_COLORS[grid.cursor_ch]
	draw_rect(Rect2(_x(row), _y(_note_at(_hover.y)), (end - row) * _row_w() - 1, KEY_H - 1), Color(color, 0.8), false, 1.0)


## The chosen channel's effects, one cell per row, with a line where notes sound.
func _draw_effects() -> void:
	var top := _roll_bottom()
	draw_rect(Rect2(0, top, size.x, EFFECTS_H), Color("0c0e1e"))
	var c := grid.cursor_ch
	var list := notes()
	var color: Color = CHANNEL_COLORS[c]
	var picked := effect_rows()
	for row in grid.rows():
		var box := Rect2(_x(row) + 1, top + 8, _row_w() - 2, EFFECTS_H - 11)
		var cell: Array = grid.cells()[row][c]
		if row >= picked.x and row <= picked.y and grid.cursor_field == 2:
			draw_rect(box, Color(PatternGrid.C_CURSOR, 0.45 if has_focus() else 0.25))
		elif row == grid.play_row:
			draw_rect(box, Color(PatternGrid.C_PLAY, 0.6))
		else:
			draw_rect(box, Color(1, 1, 1, 0.08 if row % SongFormat.ROWS_PER_BEAT == 0 else 0.04))
		if cell[2] != "":
			var code := "%s%02X" % [SongFormat.EFFECTS.get(cell[2], "?"), cell[3]]
			draw_string(_font, box.position + Vector2(0, 15), code, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 9, PatternGrid.C_FX.lightened(0.25))
	for n in list.all():
		draw_rect(Rect2(_x(n["row"]) + 1, top + 3, (n["heard_end"] - n["row"]) * _row_w() - 2, 3), color)
	for row in list.loose_stops():
		draw_rect(Rect2(_x(row) + 1, top + 1, 6, 6), Color("ff7b7b"))


func _draw_keys() -> void:
	draw_rect(Rect2(0, HEADER_H, KEYS_W, size.y), PatternGrid.C_BG)
	var hovered := _note_at(_hover.y) if _hover.y >= _roll_top() and _hover.y < _roll_bottom() else -1
	for i in _keys_visible() + 1:
		var note := _top - i
		var y := _y(note)
		if note < LOWEST or y >= _roll_bottom():
			break
		var black: bool = note % 12 in BLACK_KEYS
		var color := Color("23263f") if black else Color("d5d9ee")
		if note == hovered:
			color = CHANNEL_COLORS[grid.cursor_ch]
		draw_rect(Rect2(0, y, KEYS_W * 0.65 if black else KEYS_W - 2, KEY_H - 1), color)
		if note % 12 == 0 or note == hovered:
			draw_string(_font, Vector2(4, y + 10), SongFormat.note_name(note).replace("-", ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 10,
				Color("101225"))
	var top := _roll_bottom()
	draw_rect(Rect2(0, top, KEYS_W, EFFECTS_H), Color("0c0e1e"))
	draw_string(_font, Vector2(4, top + 22), "Effect", HORIZONTAL_ALIGNMENT_LEFT, KEYS_W, 11, PatternGrid.C_FX)


func _draw_channels() -> void:
	draw_rect(Rect2(0, 0, size.x, HEADER_H), PatternGrid.C_BG)
	var w := _chip_w()
	for c in grid.channels():
		var color: Color = CHANNEL_COLORS[c]
		var chosen := c == grid.cursor_ch
		var box := Rect2(c * w + 1, 2, w - 4, HEADER_H - 5)
		draw_rect(box, Color(color, 0.35 if chosen else 0.1))
		if chosen:
			draw_rect(box, color, false, 1.0)
		draw_rect(Rect2(box.position + Vector2(5, 6), Vector2(9, 9)), color)
		draw_string(_font, box.position + Vector2(19, 15), "%d %s" % [c + 1, grid._channel_label(c)], HORIZONTAL_ALIGNMENT_LEFT,
			box.size.x - 40, 13, Color(1, 1, 1, 0.95 if chosen else 0.6))
		var mute := Rect2(box.end.x - 19, box.position.y + 3, 16, box.size.y - 6)
		draw_rect(mute, Color("ff7b7b") if grid.muted[c] else Color(1, 1, 1, 0.12))
		draw_string(_font, mute.position + Vector2(0, 12), "M", HORIZONTAL_ALIGNMENT_CENTER, 16, 11, PatternGrid.C_BG if grid.muted[c] else Color(1, 1, 1, 0.6))


func _get_tooltip(pos: Vector2) -> String:
	if pos.y < HEADER_H and pos.x < _chip_w() * grid.channels():
		return "Mute this channel" if fmod(pos.x, _chip_w()) > _chip_w() - 23 else "Draw on this channel. Each one plays one note at a time."
	if pos.y >= _roll_bottom():
		return "Effects of this channel, one per row. Click or drag over rows, then pick an effect below or type its digits."
	return ""


# --- Mouse -----------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if grid.song.is_empty():
		return
	if event is InputEventMouseButton:
		_by_mouse = true  # the view stays where the mouse is
		if event.pressed:
			_press(event)
		elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_release()
		_by_mouse = false
		accept_event()
	elif event is InputEventMouseMotion:
		_hover = event.position
		if _drag != "":
			_drag_moved = _drag_moved or _hover.distance_to(_drag_from) > 4.0
			_drag_to(event.position)
		var hit := _hit(event.position)
		var resizing := _drag == "resize" or (_drag == "" and not hit.is_empty() and _on_end(event.position, hit["note"]))
		mouse_default_cursor_shape = Control.CURSOR_HSIZE if resizing else Control.CURSOR_ARROW
		queue_redraw()
	elif event is InputEventKey and event.pressed:
		if _key(event):
			accept_event()


func _press(e: InputEventMouseButton) -> void:
	match e.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			var by := -1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1
			if e.shift_pressed:
				_scroll_to(_top, _left + by * 3 * _row_w())
			else:
				_scroll_to(_top - by * 3, _left)
		MOUSE_BUTTON_WHEEL_LEFT:
			_scroll_to(_top, _left - _row_w())
		MOUSE_BUTTON_WHEEL_RIGHT:
			_scroll_to(_top, _left + _row_w())
		MOUSE_BUTTON_LEFT:
			grab_focus()
			_left_press(e)
		MOUSE_BUTTON_RIGHT:
			grab_focus()
			if _in_roll(e.position):
				_begin_drag("erase", e.position)
				_erase(e.position)


func _left_press(e: InputEventMouseButton) -> void:
	var pos := e.position
	var ctrl := e.ctrl_pressed or e.meta_pressed
	if pos.y < HEADER_H:
		var c := int(pos.x / _chip_w())
		if c < grid.channels():
			if fmod(pos.x, _chip_w()) > _chip_w() - 23:
				grid.mute_toggled.emit(c)
			else:
				select_channel(c)
	elif pos.y >= _roll_bottom():
		if pos.x >= KEYS_W:
			_picked.clear()
			_anchor = _row_at(pos.x)
			_begin_drag("effects", pos)
			_go_to(_anchor, grid.cursor_ch, 2)
	elif pos.x < KEYS_W:
		if pos.y >= _roll_top():
			_begin_drag("keys", pos)
			_sound_key(pos)
	elif _in_roll(pos):
		var hit := _hit(pos, ctrl)
		if e.shift_pressed:
			_begin_drag("box", pos)
			_drag_note = {"row": _row_at(pos.x), "note": _note_at(pos.y), "all": ctrl}
			_drag_rows = picked()
		elif not hit.is_empty():
			_grab_note(hit, pos)
		elif not picked().is_empty():
			_unpick()  # a click beside the picked notes only lets go of them
		else:
			_draw_note(pos)
	elif pos.y < _roll_top():
		_go_to(_row_at(pos.x), grid.cursor_ch)


func _unpick() -> void:
	_picked.clear()
	grid.refresh()


## Shift+click: picks a note, or lets go of it. The note that was selected stays in.
func _toggle_pick(pos: Vector2) -> void:
	var hit := _hit(pos, true)
	if hit.is_empty():
		return
	var key := Vector2i(hit["channel"], hit["note"]["row"])
	var keys: Array = targets() if grid.cursor_field != 2 else picked()
	if key in keys and not picked().is_empty():
		keys.erase(key)
	elif not key in keys:
		keys.append(key)
	pick(keys)
	grid.refresh()


func _draw_note(pos: Vector2) -> void:
	var row := _row_at(pos.x)
	var note := _note_at(pos.y)
	var list := notes()
	var cut := list.at(row, true)
	_go_to(row, grid.cursor_ch)
	_begin_drag("draw", pos)
	_drag_note = {"row": row, "note": note, "inst": grid.instrument}
	_change(func(): notes().place(row, note, grid.instrument, 0 if list.rings_out(grid.instrument) else _length))
	grid.note_entered.emit(grid.cursor_ch, note, grid.instrument)
	if not cut.is_empty():
		message.emit("Channel %d plays one note at a time, so the new note ends the one before it. For a chord, draw on another channel." % (grid.cursor_ch + 1))


func _grab_note(hit: Dictionary, pos: Vector2) -> void:
	var n: Dictionary = hit["note"]
	var key := Vector2i(hit["channel"], n["row"])
	var resize := _on_end(pos, n)
	if resize or not key in picked():
		_picked.clear()
	_drag_rows = picked() if not _picked.is_empty() else [key]
	_go_to(n["row"], hit["channel"])
	instrument_picked.emit(n["inst"])
	_begin_drag("resize" if resize else "move", pos)
	_drag_note = n
	_drag_offset = _row_at(pos.x) - n["row"]
	_drag_at = Vector2i(n["heard_end"], 0) if resize else Vector2i.ZERO
	if _drag == "move":
		grid.note_entered.emit(grid.cursor_ch, n["note"], n["inst"])


## Deletes the chosen channel's note here. On another channel's note, that channel
## is chosen first, but only at the start of a drag.
func _erase(pos: Vector2) -> void:
	var hit := _hit(pos, not _drag_moved and not _drag_edited)
	if hit.is_empty():
		return
	if hit["channel"] != grid.cursor_ch:
		_go_to(hit["note"]["row"], hit["channel"])
	_start_edit()
	notes(hit["channel"]).remove(hit["note"]["row"])
	_finish_edit()


func _drag_to(pos: Vector2) -> void:
	if not is_same(_drag_cells, grid.cells()):
		_end_drag()  # undo or another pattern came in between
		return
	if _drag != "erase":
		pos.x = clampf(pos.x, KEYS_W, _right())  # beyond the edge the view scrolls instead
	var row := _row_at(pos.x)
	match _drag:
		"erase":
			_erase(pos)
		"keys":
			if pos.y >= _roll_top() and pos.y < _roll_bottom():
				_sound_key(pos)
		"effects":
			if row != grid.cursor_row:
				_go_to(row, grid.cursor_ch, 2)
		"draw", "resize":
			var start: int = _drag_note["row"]
			var end := maxi(row, start) + 1
			if _drag == "resize":
				# The end goes to the nearest line, not to the row under the mouse.
				end = clampi(roundi((pos.x - KEYS_W + _left) / _row_w()), start + 1, grid.rows())
			if _drag_at.x == end or (_drag == "draw" and _drag_at.x < 0 and row == start):
				return
			_drag_at.x = end
			_length = end - start
			if _drag == "draw":
				_change(func(): notes().place(start, _drag_note["note"], _drag_note["inst"], end - start))
			else:
				_change(func(): notes().set_end(start, end))
		"move":
			var to := _keep_inside(_drag_rows, row - _drag_offset - _drag_note["row"],
				_note_at(clampf(pos.y, _roll_top(), _roll_bottom() - 1)) - _drag_note["note"])
			if to == _drag_at:
				return
			var new_pitch := to.y != _drag_at.y
			_drag_at = to
			_change(func(): _shift(_drag_rows, to))
			_go_to(_drag_note["row"] + to.x, grid.cursor_ch)
			if new_pitch:
				grid.note_entered.emit(grid.cursor_ch, _drag_note["note"] + to.y, _drag_note["inst"])
		"box":
			_drag_at = Vector2i(row, _note_at(clampf(pos.y, _roll_top(), _roll_bottom() - 1)))
			if _drag_moved:
				_pick_box()


## Picks the notes the box touches, on the chosen channel or on all of them, next
## to those that were picked before.
func _pick_box() -> void:
	var area := _box()
	var keys := _drag_rows.duplicate()
	for c: int in (range(grid.channels()) if _drag_note["all"] else [grid.cursor_ch]):
		for n in notes(c).all():
			if n["row"] < area.end.x and n["heard_end"] > area.position.x and n["note"] >= area.position.y and n["note"] < area.end.y:
				keys.append(Vector2i(c, n["row"]))
	pick(keys)
	grid.refresh()


func _release() -> void:
	var was := _drag
	_end_drag()
	if not _drag_moved:
		if was == "box":
			_toggle_pick(_drag_from)
		elif was == "move" and not _picked.is_empty():
			_unpick()  # a click on one of them selects just that one


func _end_drag() -> void:
	_drag = ""
	set_process(false)
	queue_redraw()


## Scrolls while a drag goes past the edge of the view.
func _process(delta: float) -> void:
	_scroll_wait -= delta
	if _scroll_wait > 0.0 or not _drag in ["draw", "resize", "move", "box", "effects"]:
		return
	_scroll_wait = 0.05
	var by := Vector2i(int(_hover.x > _right()) - int(_hover.x < KEYS_W), 0)
	if _drag in ["move", "box"]:
		by.y = int(_hover.y < _roll_top()) - int(_hover.y > _roll_bottom())
	if _drag_moved and by != Vector2i.ZERO:
		_scroll_to(_top + by.y, _left + by.x * _row_w())
		_drag_to(_hover)


func _sound_key(pos: Vector2) -> void:
	var note := _note_at(pos.y)
	if _drag_at.y != note:
		_drag_at.y = note
		grid.note_entered.emit(grid.cursor_ch, note, grid.instrument)


func _begin_drag(kind: String, pos: Vector2) -> void:
	_drag = kind
	_drag_at = Vector2i(-1, -1)
	_drag_edited = false
	_drag_moved = false
	_drag_from = pos
	_hover = pos
	_drag_cells = grid.cells()
	_drag_before = _drag_cells.duplicate(true)
	set_process(true)


## Edits the pattern as it was when the drag began, so a note dragged across
## others leaves them as they were. The whole drag is one undo step.
func _change(edit: Callable) -> void:
	_start_edit()
	for r in _drag_before.size():
		for c in grid.channels():
			_drag_cells[r][c] = _drag_before[r][c].duplicate()
	edit.call()
	_finish_edit()


func _start_edit() -> void:
	if not _drag_edited:
		grid.about_to_edit.emit()
		_drag_edited = true


func _finish_edit() -> void:
	grid.edited.emit()
	grid.refresh()


# --- Several notes at once ---------------------------------------------------------------

## The nearest (rows, semitones) to a wanted move that keeps every note in the pattern.
func _keep_inside(keys: Array, by_rows: int, by_notes: int) -> Vector2i:
	var first := grid.rows()
	var last := 0
	var low := HIGHEST
	var high := LOWEST
	for key: Vector2i in keys:
		var note: int = (_drag_before if _drag == "move" else grid.cells())[key.y][key.x][0]
		first = mini(first, key.y)
		last = maxi(last, key.y)
		low = mini(low, note)
		high = maxi(high, note)
	return Vector2i(clampi(by_rows, -first, grid.rows() - 1 - last), clampi(by_notes, LOWEST - low, HIGHEST - high))


## Start rows by channel, from first to last.
static func _by_channel(keys: Array) -> Dictionary:
	var out := {}
	for key: Vector2i in keys:
		if not out.has(key.x):
			out[key.x] = []
		out[key.x].append(key.y)
	for c in out:
		out[c].sort()
	return out


## Moves notes by (rows, semitones). Picked notes stay picked.
func _shift(keys: Array, by: Vector2i) -> void:
	var channels := _by_channel(keys)
	for c in channels:
		notes(c).move_all(channels[c], by.x, by.y)
	if not _picked.is_empty():
		pick(keys.map(func(key): return Vector2i(key.x, key.y + by.x)))


func _delete(keys: Array) -> void:
	var channels := _by_channel(keys)
	grid.edit(func():
		for c in channels:
			notes(c).remove_all(channels[c]))
	_unpick()


func copy_notes() -> bool:
	var keys := targets()
	if keys.is_empty():
		message.emit("Select notes to copy first: Shift+drag a rectangle around them, or Shift+click them.")
		return false
	var first := grid.rows()
	for key in keys:
		first = mini(first, key.y)
	var list := []
	var end := 0
	for key in keys:
		var copied := notes(key.x).copy(key.y)
		list.append({"channel": key.x, "row": key.y - first, "copy": copied})
		end = maxi(end, key.y - first + copied["heard"])
	# In whole beats, so pasting again and again keeps the rhythm.
	_clipboard = {"notes": list, "span": ceili(end / float(SongFormat.ROWS_PER_BEAT)) * SongFormat.ROWS_PER_BEAT,
		"channels": _by_channel(keys).size()}
	message.emit("Copied %s. Ctrl+V pastes at the blue column; click the numbers above the notes to move it." % _count(keys.size()))
	return true


## Puts the copied notes at the cursor and moves it behind them. Notes from one
## channel go to the chosen one, notes from several go back to their own.
func paste_notes() -> void:
	if _clipboard.is_empty():
		message.emit("Nothing copied yet.")
		return
	var at := grid.cursor_row
	var keys := []
	var fitting := []
	for n in _clipboard["notes"]:
		var c: int = grid.cursor_ch if _clipboard["channels"] == 1 else n["channel"]
		if c < grid.channels() and at + n["row"] < grid.rows():
			fitting.append(n)
			keys.append(Vector2i(c, at + n["row"]))
	grid.edit(func():
		for i in fitting.size():
			var copied: Dictionary = fitting[i]["copy"].duplicate()
			if copied["inst"] >= grid.song["instruments"].size():
				copied["inst"] = grid.instrument  # copied from another song
			notes(keys[i].x).paste(copied, keys[i].y, copied["note"]))
	pick(keys)
	var next: int = at + _clipboard["span"]
	_go_to(next if next < grid.rows() else at, grid.cursor_ch)
	var left_out: int = _clipboard["notes"].size() - fitting.size()
	message.emit("Pasted %s.%s" % [_count(fitting.size()), " %d did not fit in the pattern." % left_out if left_out > 0 else ""])


static func _count(n: int) -> String:
	return "%d note%s" % [n, "" if n == 1 else "s"]


# --- Keys ------------------------------------------------------------------------------

func _key(e: InputEventKey) -> bool:
	var key := e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode
	if e.ctrl_pressed or e.meta_pressed:
		match e.keycode:
			KEY_C:
				copy_notes()
				return true
			KEY_X:
				if copy_notes():
					_delete(targets())
				return true
			KEY_V:
				paste_notes()
				return true
			KEY_A:
				var keys := []
				for c: int in (range(grid.channels()) if e.shift_pressed else [grid.cursor_ch]):
					keys.append_array(notes(c).all().map(func(n): return Vector2i(c, n["row"])))
				pick(keys)
				grid.refresh()
				return true
	else:
		var several := not picked().is_empty()
		var forward := 1 if key in [KEY_RIGHT, KEY_UP] else -1
		match key:
			KEY_ESCAPE:
				if several:
					_unpick()
				return several
			KEY_LEFT, KEY_RIGHT:
				if several:
					_nudge(Vector2i(forward, 0))
				else:
					_go_to(grid.cursor_row + forward, grid.cursor_ch, grid.cursor_field)
				return true
			KEY_UP, KEY_DOWN:
				_nudge(Vector2i(0, forward * (12 if e.shift_pressed else 1)))
				return true
			KEY_DELETE, KEY_BACKSPACE:
				var rows := effect_rows()
				if grid.cursor_field == 2 and not several:
					grid.edit(func(): notes().set_effect(rows.x, rows.y, "", 0))
				elif not targets().is_empty():
					_delete(targets())
				elif grid.cells()[grid.cursor_row][grid.cursor_ch][0] < 0:
					grid.edit(func(): grid.cells()[grid.cursor_row][grid.cursor_ch][0] = 0)
				return true
	# Typing notes and effects, moving and playing are the grid's own keys.
	var row := grid.cursor_row
	if not grid._key(e):
		return false
	if key != KEY_SPACE and not (e.ctrl_pressed or e.meta_pressed):
		_picked.clear()  # typing goes on at the cursor
		grid.refresh()
	_anchor = grid.cursor_row
	if grid.cursor_field == 0 and grid.cells()[row][grid.cursor_ch][0] > 0 and grid.cursor_row != row:
		_show_note(grid.cells()[row][grid.cursor_ch][0])
	return true


## Moves the selected notes one step with the arrow keys, if all of them have room.
func _nudge(by: Vector2i) -> void:
	var keys := targets()
	if keys.is_empty() or _keep_inside(keys, by.x, by.y) != by:
		return
	grid.edit(func(): _shift(keys, by))
	var key: Vector2i = keys[0] + Vector2i(0, by.x)
	var cell: Array = grid.cells()[key.y][key.x]
	if by.y != 0:
		grid.note_entered.emit(key.x, cell[0], cell[1])
	if keys.size() == 1:
		_show_note(cell[0])


func _go_to(row: int, c: int, field: int = 0) -> void:
	if _drag != "effects":
		_anchor = clampi(row, 0, grid.rows() - 1)
	grid._move_to(row, c, field)
