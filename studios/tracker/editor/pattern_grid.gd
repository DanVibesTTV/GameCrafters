class_name PatternGrid
extends Control
## The pattern editor: rows going down, one column per channel, typed like a
## classic tracker. Each cell shows  note  instrument  effect, e.g. "C-5 00 037".
##
## Keys (when the grid has focus):
##   Z S X D C V G B H N J M , L .   notes in the current octave (lower row of the keyboard)
##   Q 2 W 3 E R 5 T 6 Y 7 U I 9 O 0 P   notes one octave up
##   1                 note off
##   0-9, A-F          instrument or effect digits (instrument and effect columns)
##   Delete/Backspace  clear      Arrows, Tab, PageUp/PageDown, Home/End  move
##   Ctrl+Up/Down      octave     Space  play or stop the pattern

signal about_to_edit
signal edited
signal note_entered(channel: int, note: int, instrument: int)
signal play_toggled
signal mute_toggled(channel: int)
signal cursor_moved
## The song, cursor or play position may look different now (the piano roll shows them too).
signal view_changed

const FONT_SIZE := 14
const CHAR_W := 9.0
const ROW_H := 18.0
const HEADER_H := 26.0
const ROWNUM_W := 4 * CHAR_W
const CELL_CHARS := 10  # "C-5 00 037"
const CHANNEL_GAP := 14.0
## Character offsets of the note, instrument and effect fields inside a cell.
const FIELD_START := [0, 4, 7]
const FIELD_LEN := [3, 2, 3]

const PIANO_LOW := [KEY_Z, KEY_S, KEY_X, KEY_D, KEY_C, KEY_V, KEY_G, KEY_B, KEY_H, KEY_N, KEY_J, KEY_M,
	KEY_COMMA, KEY_L, KEY_PERIOD]
const PIANO_HIGH := [KEY_Q, KEY_2, KEY_W, KEY_3, KEY_E, KEY_R, KEY_5, KEY_T, KEY_6, KEY_Y, KEY_7, KEY_U,
	KEY_I, KEY_9, KEY_O, KEY_0, KEY_P]

const C_BG := Color("101225")
const C_BEAT := Color("171a35")
const C_BAR := Color("1f2347")
const C_CURSOR_ROW := Color("2a2f5c")
const C_CURSOR := Color("5fd3f3")
const C_PLAY := Color("3b7a4a")
const C_NOTE := Color("e8ecff")
const C_INST := Color("f5c26b")
const C_FX := Color("b48cf2")
const C_DIM := Color(1, 1, 1, 0.22)
const C_ROWNUM := Color(1, 1, 1, 0.4)

var song: Dictionary
var pattern_index := 0
var cursor_row := 0
var cursor_ch := 0
## 0 note, 1 instrument, 2 effect
var cursor_field := 0
var octave := 4
var instrument := 0
var step := 1
## Row the music is playing in this pattern, or -1.
var play_row := -1
var muted := PackedByteArray()

var _scroll := 0
var _font: Font


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	_font = ThemeDB.fallback_font


func set_song(p_song: Dictionary) -> void:
	song = p_song
	pattern_index = clampi(pattern_index, 0, song["patterns"].size() - 1)
	cursor_row = clampi(cursor_row, 0, rows() - 1)
	cursor_ch = clampi(cursor_ch, 0, channels() - 1)
	muted.resize(channels())
	refresh()


## Redraws the pattern, in whichever view is open.
func refresh() -> void:
	queue_redraw()
	view_changed.emit()


func rows() -> int:
	return cells().size()


func channels() -> int:
	return int(song.get("channels", 4))


func cells() -> Array:
	return song["patterns"][pattern_index]["cells"]


func _get_minimum_size() -> Vector2:
	return Vector2(ROWNUM_W + 4 * (CELL_CHARS * CHAR_W + CHANNEL_GAP) + 8, HEADER_H + 8 * ROW_H)


func _visible_rows() -> int:
	return maxi(1, int((size.y - HEADER_H) / ROW_H))


func _channel_x(c: int) -> float:
	return ROWNUM_W + 8 + c * (CELL_CHARS * CHAR_W + CHANNEL_GAP)


func _keep_cursor_visible() -> void:
	var vis := _visible_rows()
	var target := cursor_row if play_row < 0 else play_row
	if target < _scroll:
		_scroll = target
	elif target >= _scroll + vis:
		_scroll = target - vis + 1
	_scroll = clampi(_scroll, 0, maxi(0, rows() - vis))


# --- Drawing ---------------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_BG)
	if song.is_empty():
		return
	_keep_cursor_visible()
	var asc := _font.get_ascent(FONT_SIZE)
	# Header: channel names and mute state.
	for c in channels():
		var x := _channel_x(c)
		var label := "%d %s" % [c + 1, "muted" if muted[c] else _channel_label(c)]
		draw_rect(Rect2(x - 4, 2, CELL_CHARS * CHAR_W + 8, HEADER_H - 6), Color("2a1f3a") if muted[c] else Color("1f2240"))
		draw_string(_font, Vector2(x, 2 + asc + 2), label, HORIZONTAL_ALIGNMENT_LEFT, CELL_CHARS * CHAR_W, FONT_SIZE - 1,
			Color("ff7b7b") if muted[c] else Color(1, 1, 1, 0.65))
	var all: Array = cells()
	var vis := _visible_rows()
	for i in range(_scroll, mini(rows(), _scroll + vis + 1)):
		var y := HEADER_H + (i - _scroll) * ROW_H
		var bg := C_BG
		if i % 16 == 0:
			bg = C_BAR
		elif i % 4 == 0:
			bg = C_BEAT
		if i == cursor_row and has_focus():
			bg = C_CURSOR_ROW
		if i == play_row:
			bg = C_PLAY
		draw_rect(Rect2(0, y, size.x, ROW_H), bg)
		_draw_text(Vector2(4, y + asc + 1), "%02X" % i, C_ROWNUM)
		var row: Array = all[i]
		for c in mini(channels(), row.size()):
			var x := _channel_x(c)
			if i == cursor_row and c == cursor_ch:
				var fx: float = x + FIELD_START[cursor_field] * CHAR_W - 1
				var cursor_rect := Rect2(fx, y + 1, FIELD_LEN[cursor_field] * CHAR_W + 2, ROW_H - 2)
				if has_focus():
					draw_rect(cursor_rect, C_CURSOR)
				else:
					draw_rect(cursor_rect, Color(C_CURSOR, 0.35), false, 1.0)
			var cell: Array = row[c]
			var note: int = cell[0]
			var on_cursor_note := has_focus() and i == cursor_row and c == cursor_ch
			_draw_text(Vector2(x, y + asc + 1), SongFormat.note_name(note),
				C_DIM if note == 0 else (C_BG if on_cursor_note and cursor_field == 0 else C_NOTE))
			_draw_text(Vector2(x + 4 * CHAR_W, y + asc + 1), "%02X" % cell[1] if note > 0 else "··",
				C_DIM if note <= 0 else (C_BG if on_cursor_note and cursor_field == 1 else C_INST))
			var fx_text := "···"
			if cell[2] != "":
				fx_text = "%s%02X" % [SongFormat.EFFECTS.get(cell[2], "?"), cell[3]]
			_draw_text(Vector2(x + 7 * CHAR_W, y + asc + 1), fx_text,
				C_DIM if cell[2] == "" else (C_BG if on_cursor_note and cursor_field == 2 else C_FX))
	if not has_focus():
		draw_string(_font, Vector2(8, size.y - 6), "Click the pattern to type notes.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.35))


## Draws one character per fixed-width slot, so columns line up with any font.
func _draw_text(pos: Vector2, text: String, color: Color) -> void:
	for k in text.length():
		draw_char(_font, pos + Vector2(k * CHAR_W, 0), text[k], FONT_SIZE, color)


func _channel_label(c: int) -> String:
	# Name a channel after the instrument it uses first in this pattern.
	for row in cells():
		var cell: Array = row[c]
		if cell[0] > 0 and cell[1] < song["instruments"].size():
			return String(song["instruments"][cell[1]].get("name", ""))
	return "—"


# --- Input -----------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_scroll = maxi(0, _scroll - 3)
				_move_to(cursor_row - 3, cursor_ch, cursor_field)
			MOUSE_BUTTON_WHEEL_DOWN:
				_move_to(cursor_row + 3, cursor_ch, cursor_field)
			MOUSE_BUTTON_LEFT:
				grab_focus()
				_click(event.position)
		accept_event()
	elif event is InputEventKey and event.pressed:
		if _key(event):
			accept_event()


func _click(pos: Vector2) -> void:
	for c in channels():
		var x := _channel_x(c)
		if pos.x >= x - 4 and pos.x < x + CELL_CHARS * CHAR_W + 4:
			if pos.y < HEADER_H:
				mute_toggled.emit(c)
				return
			var col := (pos.x - x) / CHAR_W
			var field := 0 if col < 3.5 else (1 if col < 6.5 else 2)
			_move_to(_scroll + int((pos.y - HEADER_H) / ROW_H), c, field)
			return


func _key(e: InputEventKey) -> bool:
	var key := e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode
	if e.ctrl_pressed or e.meta_pressed:
		match key:
			KEY_UP:
				octave = mini(octave + 1, 8)
			KEY_DOWN:
				octave = maxi(octave - 1, 0)
			_:
				return false
		cursor_moved.emit()
		return true
	match key:
		KEY_UP: _move_to(cursor_row - 1, cursor_ch, cursor_field)
		KEY_DOWN: _move_to(cursor_row + 1, cursor_ch, cursor_field)
		KEY_PAGEUP: _move_to(cursor_row - 8, cursor_ch, cursor_field)
		KEY_PAGEDOWN: _move_to(cursor_row + 8, cursor_ch, cursor_field)
		KEY_HOME: _move_to(0, cursor_ch, cursor_field)
		KEY_END: _move_to(rows() - 1, cursor_ch, cursor_field)
		KEY_LEFT:
			if cursor_field > 0:
				_move_to(cursor_row, cursor_ch, cursor_field - 1)
			elif cursor_ch > 0:
				_move_to(cursor_row, cursor_ch - 1, 2)
		KEY_RIGHT:
			if cursor_field < 2:
				_move_to(cursor_row, cursor_ch, cursor_field + 1)
			elif cursor_ch < channels() - 1:
				_move_to(cursor_row, cursor_ch + 1, 0)
		KEY_TAB:
			_move_to(cursor_row, wrapi(cursor_ch + (-1 if e.shift_pressed else 1), 0, channels()), cursor_field)
		KEY_SPACE: play_toggled.emit()
		KEY_DELETE, KEY_BACKSPACE: _clear_field()
		KEY_KP_ADD:
			octave = mini(octave + 1, 8)
			cursor_moved.emit()
		KEY_KP_SUBTRACT:
			octave = maxi(octave - 1, 0)
			cursor_moved.emit()
		_:
			return _type(key, e)
	return true


func _type(key: Key, e: InputEventKey) -> bool:
	if cursor_field == 0:
		if key == KEY_1:
			_set_cell(func(cell): cell[0] = -1; cell[1] = 0)
			_advance()
			return true
		var semis := PIANO_LOW.find(key)
		var base := octave
		if semis < 0:
			semis = PIANO_HIGH.find(key)
			base = octave + 1
		if semis < 0:
			return false
		var note := clampi((base + 1) * 12 + semis, 1, 127)
		var inst := instrument
		_set_cell(func(cell): cell[0] = note; cell[1] = inst)
		note_entered.emit(cursor_ch, note, inst)
		_advance()
		return true
	var digit := _hex_digit(e)
	if digit < 0:
		return false
	if cursor_field == 1:
		var count: int = song["instruments"].size()
		if digit < count:
			_set_cell(func(cell): cell[1] = digit)
			instrument = digit
			_advance()
	else:
		# Effect digits shift in from the right, like typing "C20": command digit + two hex digits.
		var cell: Array = cells()[cursor_row][cursor_ch]
		var value := 0
		if cell[2] != "":
			value = (String(SongFormat.EFFECTS[cell[2]]).hex_to_int() << 8) | int(cell[3])
		value = ((value << 4) | digit) & 0xFFF
		var effect := _effect_for_command(value >> 8)
		if effect == "":
			effect = "arp"  # not a command yet: keep the digits typed so far
		var param := value & 0xFF
		if value == 0:
			effect = ""
		_set_cell(func(c): c[2] = effect; c[3] = param)
	return true


static func _effect_for_command(cmd: int) -> String:
	var digit := "%X" % cmd
	for id in SongFormat.EFFECTS:
		if SongFormat.EFFECTS[id] == digit:
			return id
	return ""


func _hex_digit(e: InputEventKey) -> int:
	var ch := char(e.unicode).to_upper() if e.unicode > 0 else ""
	if ch.length() == 1 and "0123456789ABCDEF".contains(ch):
		return "0123456789ABCDEF".find(ch)
	return -1


func _clear_field() -> void:
	match cursor_field:
		0, 1:
			_set_cell(func(cell): cell[0] = 0; cell[1] = 0)
		2:
			_set_cell(func(cell): cell[2] = ""; cell[3] = 0)
	_advance()


## Changes the song as one undo step.
func edit(change: Callable) -> void:
	about_to_edit.emit()
	change.call()
	edited.emit()
	refresh()


func _set_cell(change: Callable) -> void:
	edit(func(): change.call(cells()[cursor_row][cursor_ch]))


func _advance() -> void:
	_move_to(cursor_row + step, cursor_ch, cursor_field)


func _move_to(r: int, c: int, field: int) -> void:
	cursor_row = clampi(r, 0, rows() - 1)
	cursor_ch = clampi(c, 0, channels() - 1)
	cursor_field = clampi(field, 0, 2)
	cursor_moved.emit()
	refresh()
