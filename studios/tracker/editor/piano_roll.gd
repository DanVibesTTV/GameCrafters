class_name PianoRoll
extends Control
## The piano roll: the same pattern as [PatternGrid], with time from left to right
## and pitch from bottom to top. Every channel has its own colour.
##
## It has no song or cursor of its own. It shows the grid's pattern, moves the
## grid's cursor and edits the same cells through [PatternNotes], so there is
## nothing to convert and both views always hold the same song.
##
## Mouse: click empty space to draw a note (drag for its length), drag a note to
## move it, drag its right end to change its length, right click to delete it.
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

## "", "draw", "move", "resize", "erase", "effects" or "keys"
var _drag := ""
var _drag_cells: Array  # the pattern's cells, to notice when undo replaces them
var _drag_before: Array  # the channel as it was
var _drag_note: Dictionary
var _drag_offset := 0
var _drag_at := Vector2i(-1, -1)
var _drag_edited := false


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


func _get_minimum_size() -> Vector2:
	return Vector2(KEYS_W + 300, HEADER_H + RULER_H + EFFECTS_H + 8 * KEY_H)


func notes(channel: int = grid.cursor_ch) -> PatternNotes:
	return PatternNotes.new(grid.song, grid.pattern_index, channel)


## The note under the cursor, or {}.
func selected() -> Dictionary:
	return notes().at(grid.cursor_row, true)


## First and last row an effect goes on: the rows picked in the strip, else the note.
func effect_rows() -> Vector2i:
	if grid.cursor_field == 2:
		return Vector2i(mini(_anchor, grid.cursor_row), maxi(_anchor, grid.cursor_row))
	var n := selected()
	if n.is_empty():
		return Vector2i(grid.cursor_row, grid.cursor_row)
	return Vector2i(n["row"], n["heard_end"] - 1)


func select_channel(c: int) -> void:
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
	elif _drag == "":
		var row := grid.cursor_row if grid.play_row < 0 else grid.play_row
		var x := row * _row_w()
		var view := _right() - KEYS_W
		if x < _left or x + _row_w() > _left + view:
			# While playing, a page at a time; otherwise just far enough.
			_scroll_to(_top, x if grid.play_row >= 0 or x < _left else x + _row_w() - view)
	queue_redraw()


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


## The note drawn at a point: {"channel", "note"}, or {}. The chosen channel is on top.
func _hit(pos: Vector2) -> Dictionary:
	if not _in_roll(pos):
		return {}
	for c: int in [grid.cursor_ch] + range(grid.channels()):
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
	for c in grid.channels():
		if c != grid.cursor_ch:
			_draw_notes(c)
	_draw_notes(grid.cursor_ch)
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


func _draw_notes(c: int) -> void:
	var chosen := c == grid.cursor_ch
	var color: Color = CHANNEL_COLORS[c]
	if grid.muted[c]:
		color = color.lerp(Color.GRAY, 0.8)
	var strength := 1.0 if chosen else 0.38
	var list := notes(c)
	var row_seconds := int(grid.song["speed"]) * 2.5 / float(grid.song["bpm"])
	for pitch in list.ringing_in():
		var until := list.first_event()
		if until > 0:
			var r := Rect2(_x(0), _y(pitch) + 1, until * _row_w() - 2, KEY_H - 3)
			draw_rect(r, Color(color, 0.12 * strength))
			draw_rect(r, Color(color, 0.4 * strength), false, 1.0)
	for n in list.all():
		var y := _y(n["note"])
		if y < _roll_top() - KEY_H or y > _roll_bottom():
			continue
		var x := _x(n["row"])
		var width: float = (n["heard_end"] - n["row"]) * _row_w() - 1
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
			if grid.cursor_row >= n["row"] and grid.cursor_row < n["heard_end"]:
				draw_rect(Rect2(x - 1, y - 1, width + 2, KEY_H + 1), Color.WHITE, false, 2.0)


## Where a click would put a note.
func _draw_ghost() -> void:
	if _drag != "" or not _in_roll(_hover) or not _hit(_hover).is_empty():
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
		if event.pressed:
			_press(event)
		elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_drag = ""
		accept_event()
	elif event is InputEventMouseMotion:
		_hover = event.position
		if _drag != "":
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
			_left_press(e.position, e.shift_pressed)
		MOUSE_BUTTON_RIGHT:
			grab_focus()
			if _in_roll(e.position):
				_begin_drag("erase")
				_erase(e.position)


## [param on_top]: draw even where another channel already has this note.
func _left_press(pos: Vector2, on_top: bool = false) -> void:
	if pos.y < HEADER_H:
		var c := int(pos.x / _chip_w())
		if c < grid.channels():
			if fmod(pos.x, _chip_w()) > _chip_w() - 23:
				grid.mute_toggled.emit(c)
			else:
				select_channel(c)
	elif pos.y >= _roll_bottom():
		if pos.x >= KEYS_W:
			_anchor = _row_at(pos.x)
			_begin_drag("effects")
			_go_to(_anchor, grid.cursor_ch, 2)
	elif pos.x < KEYS_W:
		if pos.y >= _roll_top():
			_begin_drag("keys")
			_sound_key(pos)
	elif _in_roll(pos):
		var hit := _hit(pos)
		if hit.is_empty() or (on_top and hit["channel"] != grid.cursor_ch):
			_draw_note(_row_at(pos.x), _note_at(pos.y))
		else:
			_grab_note(hit, pos)
	elif pos.y < _roll_top():
		_go_to(_row_at(pos.x), grid.cursor_ch)


func _draw_note(row: int, note: int) -> void:
	var list := notes()
	var cut := list.at(row, true)
	_go_to(row, grid.cursor_ch)
	_begin_drag("draw")
	_drag_note = {"row": row, "note": note, "inst": grid.instrument}
	_change(func(): notes().place(row, note, grid.instrument, 0 if list.rings_out(grid.instrument) else _length))
	grid.note_entered.emit(grid.cursor_ch, note, grid.instrument)
	if not cut.is_empty():
		message.emit("Channel %d plays one note at a time, so the new note ends the one before it. For a chord, draw on another channel." % (grid.cursor_ch + 1))


func _grab_note(hit: Dictionary, pos: Vector2) -> void:
	var n: Dictionary = hit["note"]
	_go_to(n["row"], hit["channel"])
	instrument_picked.emit(n["inst"])
	_begin_drag("resize" if _on_end(pos, n) else "move")
	_drag_note = n
	_drag_offset = _row_at(pos.x) - n["row"]
	_drag_at = Vector2i(n["heard_end"], 0) if _drag == "resize" else Vector2i(n["row"], n["note"])
	if _drag == "move":
		grid.note_entered.emit(grid.cursor_ch, n["note"], n["inst"])


func _erase(pos: Vector2) -> void:
	var hit := _hit(pos)
	if hit.is_empty():
		return
	if hit["channel"] != grid.cursor_ch:
		_go_to(hit["note"]["row"], hit["channel"])
	_start_edit()
	notes(hit["channel"]).remove(hit["note"]["row"])
	_finish_edit()


func _drag_to(pos: Vector2) -> void:
	if not is_same(_drag_cells, grid.cells()):
		_drag = ""  # undo or another pattern came in between
		return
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
			var to := Vector2i(clampi(row - _drag_offset, 0, grid.rows() - 1), _note_at(clampf(pos.y, _roll_top(), _roll_bottom() - 1)))
			if to == _drag_at:
				return
			var new_pitch := to.y != _drag_at.y
			_drag_at = to
			_change(func(): notes().move(_drag_note["row"], to.x, to.y))
			_go_to(to.x, grid.cursor_ch)
			if new_pitch:
				grid.note_entered.emit(grid.cursor_ch, to.y, _drag_note["inst"])


func _sound_key(pos: Vector2) -> void:
	var note := _note_at(pos.y)
	if _drag_at.y != note:
		_drag_at.y = note
		grid.note_entered.emit(grid.cursor_ch, note, grid.instrument)


func _begin_drag(kind: String) -> void:
	_drag = kind
	_drag_at = Vector2i(-1, -1)
	_drag_edited = false
	_drag_cells = grid.cells()
	_drag_before = _drag_cells.map(func(row): return row[grid.cursor_ch].duplicate())


## Edits the channel as it was when the drag began, so a note dragged across
## others leaves them as they were. The whole drag is one undo step.
func _change(edit: Callable) -> void:
	_start_edit()
	for r in _drag_before.size():
		_drag_cells[r][grid.cursor_ch] = _drag_before[r].duplicate()
	edit.call()
	_finish_edit()


func _start_edit() -> void:
	if not _drag_edited:
		grid.about_to_edit.emit()
		_drag_edited = true


func _finish_edit() -> void:
	grid.edited.emit()
	grid.refresh()


# --- Keys ------------------------------------------------------------------------------

func _key(e: InputEventKey) -> bool:
	var key := e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode
	if not (e.ctrl_pressed or e.meta_pressed):
		var n := selected()
		match key:
			KEY_LEFT, KEY_RIGHT:
				_go_to(grid.cursor_row + (1 if key == KEY_RIGHT else -1), grid.cursor_ch, grid.cursor_field)
				return true
			KEY_UP, KEY_DOWN:
				if not n.is_empty():
					var by := (12 if e.shift_pressed else 1) * (1 if key == KEY_UP else -1)
					var note := clampi(n["note"] + by, LOWEST, HIGHEST)
					grid.edit(func(): notes().move(n["row"], n["row"], note))
					grid.note_entered.emit(grid.cursor_ch, note, n["inst"])
					_show_note(note)
				return true
			KEY_DELETE, KEY_BACKSPACE:
				var rows := effect_rows()
				if grid.cursor_field == 2:
					grid.edit(func(): notes().set_effect(rows.x, rows.y, "", 0))
				elif not n.is_empty():
					grid.edit(func(): notes().remove(n["row"]))
				elif grid.cells()[grid.cursor_row][grid.cursor_ch][0] < 0:
					grid.edit(func(): grid.cells()[grid.cursor_row][grid.cursor_ch][0] = 0)
				return true
	# Typing notes and effects, moving and playing are the grid's own keys.
	var row := grid.cursor_row
	if not grid._key(e):
		return false
	_anchor = grid.cursor_row
	if grid.cursor_field == 0 and grid.cells()[row][grid.cursor_ch][0] > 0 and grid.cursor_row != row:
		_show_note(grid.cells()[row][grid.cursor_ch][0])
	return true


func _go_to(row: int, c: int, field: int = 0) -> void:
	if _drag != "effects":
		_anchor = clampi(row, 0, grid.rows() - 1)
	grid._move_to(row, c, field)
