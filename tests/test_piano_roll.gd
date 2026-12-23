extends RefCounted
## The piano roll and the tracker grid are two views of the same cells. These
## tests edit through one and read through the other.
## run_tests.gd runs every test_* method.

var check: Callable
var root: Node


func run(p_check: Callable, p_root: Node, set_current: Callable) -> void:
	check = p_check
	root = p_root
	for m in get_method_list():
		var name: String = m["name"]
		if name.begins_with("test_"):
			set_current.call(name)
			await call(name)


func _editor(view: int = 1) -> TrackerEditor:
	var ed := TrackerEditor.new()
	root.add_child(ed)
	ed.size = Vector2(1280, 660)
	ed._new_song()
	await root.get_tree().process_frame
	await root.get_tree().process_frame
	ed._show_view(view)
	await root.get_tree().process_frame
	await root.get_tree().process_frame
	return ed


func _point(roll: PianoRoll, row: float, note: int) -> Vector2:
	return Vector2(roll._x(row + 0.4), roll._y(note) + 5)


func _mouse(roll: PianoRoll, pos: Vector2, pressed: bool, button: MouseButton = MOUSE_BUTTON_LEFT, shift: bool = false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = pos
	e.shift_pressed = shift
	roll._gui_input(e)


func _move(roll: PianoRoll, pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	roll._gui_input(e)


func _drag(roll: PianoRoll, path: Array, button: MouseButton = MOUSE_BUTTON_LEFT, shift: bool = false) -> void:
	_mouse(roll, path[0], true, button, shift)
	for p in path.slice(1):
		_move(roll, p)
	_mouse(roll, path[-1], false, button, shift)


func _key(view: Control, code: Key, unicode: String = "") -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.physical_keycode = code
	e.unicode = unicode.unicode_at(0) if unicode != "" else 0
	view._gui_input(e)


func _ctrl(view: Control, code: Key) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = code
	e.ctrl_pressed = true
	view._gui_input(e)


## One channel as text: a note's name, "=" for a note off, "." for nothing.
func _line(cells: Array, c: int, rows: int) -> String:
	var out := PackedStringArray()
	for r in rows:
		var n: int = cells[r][c][0]
		out.append("." if n == 0 else ("=" if n < 0 else SongFormat.note_name(n).replace("-", "")))
	return " ".join(out)


func _notes(text: String, inst: int = 0) -> PatternNotes:
	var song := SongFormat.new_song()
	var row := 0
	for part in text.split(" "):
		song["patterns"][0]["cells"][row][0] = [0 if part == "." else (-1 if part == "=" else SongFormat.parse_note(part)),
			inst if part.length() > 1 else 0, "", 0]
		row += 1
	return PatternNotes.new(song, 0, 0)


func _is(list: PatternNotes, rows: int, want: String, what: String) -> void:
	var got := _line(list.cells, 0, rows)
	check.call(got == want, "%s: want %s, got %s" % [what, want, got])


# --- Notes in cells ----------------------------------------------------------------

func test_notes_are_read_from_cells() -> void:
	var list := _notes("C4 . . = . E4 . G4")
	var all := list.all()
	check.call(all.map(func(n): return [n["row"], n["end"], n["stop"]]) == [[0, 3, true], [5, 7, false], [7, 32, false]], "starts and ends: %s" % str(all))
	check.call(list.at(2)["note"] == 60 and list.at(3).is_empty() and list.at(6)["note"] == 64, "the note at a row")
	check.call(_notes("= . C4 = . =").loose_stops() == PackedInt32Array([0, 5]), "note offs without a note")
	var kick := _notes("C2 . . . . . . .", 3)
	check.call(kick.all()[0]["heard_end"] < 4 and kick.at(6, true).is_empty() and not kick.at(6).is_empty(), "a kick fades out early")


func test_placing_and_removing_notes() -> void:
	var list := _notes(". . . . . . . .")
	list.place(0, 60, 0, 8)
	_is(list, 10, "C4 . . . . . . . = .", "a note and its end")
	list.place(4, 64, 0, 2)
	_is(list, 10, "C4 . . . E4 . = . . .", "a new note cuts the old one")
	list.remove(4)
	_is(list, 10, "C4 . . . = . . . . .", "the one before keeps its length")
	list.remove(0)
	_is(list, 10, ". . . . . . . . . .", "nothing is left behind")
	list = _notes("C4 . . E4 . =")
	list.place(1, 62, 0, 8)
	_is(list, 7, "C4 D4 . E4 . = .", "a long note stops at the next one, without a note off")
	list = _notes(". . . .")
	list.place(30, 60, 0, 8)
	check.call(list.at(31)["end"] == 32 and not list.at(31)["stop"], "at the end of the pattern it rings on")
	list = _notes("C2 . . . C2", 3)
	list.remove(4)
	_is(list, 6, "C2 . . . . .", "drums need no note off")


func test_moving_and_resizing_notes() -> void:
	var list := _notes("C4 . = . E4 . . =")
	list.set_effect(4, 5, "vibrato", 0x44)
	list.move(4, 3, 65)
	_is(list, 9, "C4 . = F4 . . = . .", "moved with its length")
	check.call(list.cells[3][0][2] == "vibrato" and list.cells[4][0][2] == "vibrato" and list.cells[5][0][2] == "", "and its effects")
	list.set_end(0, 9)
	_is(list, 9, "C4 . . F4 . . = . .", "a note can grow up to the next one")
	list.set_end(3, 5)
	_is(list, 9, "C4 . . F4 . = . . .", "shorter")
	list.set_end(3, 32)
	check.call(list.at(20)["note"] == 65 and not list.at(20)["stop"], "to the pattern's end")
	list = _notes("C2 . . . . .", 3)
	list.move(0, 2, 36)
	_is(list, 6, ". . C2 . . .", "a moved drum still rings out")


func test_notes_ringing_in_from_the_pattern_before() -> void:
	var song := SongFormat.new_song()
	for i in 3:
		song["patterns"].append(SongFormat.new_pattern(song, "p"))
	song["patterns"][0]["cells"][8][0][0] = 60
	song["patterns"][2]["cells"][0][0][0] = 64
	song["sections"] = [{"name": "a", "order": [0, 1], "next": "b"}, {"name": "b", "order": [2, 3], "next": ""}]
	check.call(PatternNotes.new(song, 1, 0).ringing_in() == PackedInt32Array([60]), "from the pattern before")
	check.call(PatternNotes.new(song, 2, 0).ringing_in() == PackedInt32Array([60]), "through an empty pattern and into the next section")
	check.call(PatternNotes.new(song, 0, 0).ringing_in().is_empty(), "nothing plays before the first one")
	PatternNotes.new(song, 2, 0).remove(0)
	check.call(song["patterns"][2]["cells"][0][0][0] == -1, "removing the note that ended it leaves a note off")


## Whatever is done in the roll, the song stays valid and other channels stay as they are.
func test_random_edits_keep_the_song_valid() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var song: Dictionary = SongFormat.prepare(BuiltinSongs.neon_run()).document
	var bad := 0
	for i in 600:
		var p := rng.randi_range(0, song["patterns"].size() - 1)
		var c := rng.randi_range(0, 3)
		var list := PatternNotes.new(song, p, c)
		var others := str(list.cells.map(func(row): return row.slice(0, c) + row.slice(c + 1)))
		var rows := list.cells.size()
		var all := list.all()
		var n: Dictionary = all[rng.randi_range(0, all.size() - 1)] if not all.is_empty() else {}
		var row := rng.randi_range(0, rows - 1)
		var action := rng.randi_range(0, 3) if not n.is_empty() else 0
		match action:
			0:
				var length := rng.randi_range(1, 12)
				var next := list._next_note(row)
				list.place(row, 60, 0, length)
				if list.at(row)["end"] != mini(row + length, next):
					bad += 1
			1: list.remove(n["row"])
			2:
				list.move(n["row"], row, 50)
				if list.at(row)["note"] != 50 or list.at(row)["row"] != row:
					bad += 1
			3:
				list.set_end(n["row"], row + 1)
				if list.at(n["row"])["end"] != clampi(row + 1, n["row"] + 1, list._next_note(n["row"])):
					bad += 1
		if others != str(list.cells.map(func(r): return r.slice(0, c) + r.slice(c + 1))):
			bad += 1
	check.call(bad == 0, "%d of 600 edits went wrong" % bad)
	check.call(SongFormat.validate(song).is_empty(), "still a valid song: %s" % ", ".join(SongFormat.validate(song)))


# --- The two views -------------------------------------------------------------------

## The same tune, drawn with the mouse and typed in the tracker, is the same data and sound.
func test_both_views_make_the_same_song() -> void:
	var a := await _editor(1)
	var roll := a._roll
	roll._length = 4
	_drag(roll, [_point(roll, 0, 60), _point(roll, 0, 60)])
	_drag(roll, [_point(roll, 4, 64), _point(roll, 5, 64)])
	_drag(roll, [_point(roll, 8, 67), _point(roll, 9, 67), _point(roll, 11, 67)])
	roll.select_channel(1)
	a._select_instrument(3)
	_mouse(roll, _point(roll, 0, 60), true)  # on top of channel 1's note
	_mouse(roll, _point(roll, 0, 60), false)
	roll.select_channel(0)
	_drag(roll, [_point(roll, 9, 67), _point(roll, 9, 67)])
	a._note_bar._set_effect(4)

	var b := await _editor(0)
	var grid := b._grid
	grid._move_to(0, 0, 0)
	_key(grid, KEY_Z)
	grid._move_to(4, 0, 0)
	_key(grid, KEY_C)
	grid._move_to(6, 0, 0)
	_key(grid, KEY_1)
	grid._move_to(8, 0, 0)
	_key(grid, KEY_B)
	grid._move_to(12, 0, 0)
	_key(grid, KEY_1)
	for r in range(8, 12):
		grid._move_to(r, 0, 2)
		for ch in ["4", "4", "4"]:
			_key(grid, KEY_NONE, ch)
	grid._move_to(0, 1, 0)
	b._select_instrument(3)
	_key(grid, KEY_Z)

	check.call(a.song["patterns"] == b.song["patterns"], "same cells:\n%s\n%s" % [_line(a.song["patterns"][0]["cells"], 0, 14), _line(b.song["patterns"][0]["cells"], 0, 14)])
	var pcm := []
	for ed in [a, b]:
		var synth := TrackerSynth.new(ed.song)
		synth.play_pattern(0)
		pcm.append(synth.render_pcm16(40000))
	check.call(pcm[0] == pcm[1], "and the same sound, byte for byte")
	a.free()
	b.free()


func test_switching_views_changes_nothing() -> void:
	var ed := await _editor(0)
	for song in BuiltinSongs.all():
		ed._open_song(song, "", false)
		var before := SongLibrary.to_text(ed.song)
		for p in ed.song["patterns"].size():
			ed._select_pattern(p)
			for c in ed.song["channels"]:
				ed._show_view(1)
				ed._roll.select_channel(c)
				ed._roll._go_to(3, c)
				await root.get_tree().process_frame
				ed._show_view(0)
		check.call(SongLibrary.to_text(ed.song) == before and not ed.dirty, "%s is untouched" % song["title"])
		check.call(ed._grid.cursor_row == 3 and ed._grid.cursor_ch == ed.song["channels"] - 1, "the cursor is shared")
	ed.free()


func test_a_drag_is_one_undo_step_and_spares_other_notes() -> void:
	var ed := await _editor()
	var roll := ed._roll
	var cells: Array = ed._grid.cells()
	cells[0][0][0] = 60
	cells[2][0][0] = -1
	cells[6][0][0] = 60
	cells[8][0][0] = -1
	var before := _line(cells, 0, 32)
	var steps := ed._undo.size()
	_drag(roll, [_point(roll, 0, 60), _point(roll, 3, 60), _point(roll, 6, 60), _point(roll, 12, 62)])
	check.call(_line(cells, 0, 15) == ". . . . . . C4 . = . . . D4 . =", "dragged across another note: %s" % _line(cells, 0, 15))
	check.call(ed._undo.size() == steps + 1, "one undo step")
	ed._undo_step(ed._undo, ed._redo, "undo")
	check.call(_line(ed._grid.cells(), 0, 32) == before, "undo brings it back")
	_drag(roll, [_point(roll, 0, 60), _point(roll, 0, 60)])
	check.call(ed._undo.size() == steps, "a click only selects")
	# Undo in the middle of a drag ends the drag.
	_mouse(roll, _point(roll, 0, 60), true)
	_move(roll, _point(roll, 1, 60))
	ed._undo_step(ed._undo, ed._redo, "undo")
	_move(roll, _point(roll, 4, 60))
	check.call(_line(ed._grid.cells(), 0, 32) == before, "a drag stops at undo")
	ed.free()


func test_mouse_resizes_and_erases() -> void:
	var ed := await _editor()
	var roll := ed._roll
	_drag(roll, [_point(roll, 2, 60), _point(roll, 2, 60)])
	check.call(_line(ed._grid.cells(), 0, 8) == ". . C4 . . . = .", "drawn")
	var end := Vector2(roll._x(6) - 2, roll._y(60) + 5)
	_drag(roll, [end, end + Vector2(-2 * roll._row_w(), 0)])
	check.call(_line(ed._grid.cells(), 0, 8) == ". . C4 . = . . .", "end dragged: %s" % _line(ed._grid.cells(), 0, 8))
	_drag(roll, [_point(roll, 2, 60), _point(roll, 2, 60)], MOUSE_BUTTON_RIGHT)
	check.call(_line(ed._grid.cells(), 0, 8) == ". . . . . . . .", "right click deletes")
	ed.free()


func test_roll_keys() -> void:
	var ed := await _editor()
	var roll := ed._roll
	_key(roll, KEY_Z)
	check.call(ed._grid.cells()[0][0][0] == 60 and ed._grid.cursor_row == 1, "typing works as in the tracker")
	_key(roll, KEY_UP)
	check.call(ed._grid.cells()[0][0][0] == 61, "up raises the note under the cursor")
	_key(roll, KEY_RIGHT)
	check.call(ed._grid.cursor_row == 2, "right moves in time")
	_drag(roll, [Vector2(roll._x(1.5), roll._roll_bottom() + 15), Vector2(roll._x(3.5), roll._roll_bottom() + 15)])
	check.call(roll.effect_rows() == Vector2i(1, 3), "rows picked in the strip")
	ed._note_bar._set_effect(4)
	check.call(ed._grid.cells()[3][0][2] == "vibrato" and ed._grid.cells()[0][0][2] == "", "get the effect")
	var steps := ed._undo.size()
	var slider: HSlider = ed._note_bar._numbers[1]["slider"]
	slider.drag_started.emit()
	slider.value = 6
	slider.value = 7
	slider.drag_ended.emit(true)
	check.call(ed._grid.cells()[2][0][3] == 0x47 and ed._undo.size() == steps + 1, "a slider drag is one step")
	_key(roll, KEY_DELETE)
	check.call(ed._grid.cells()[2][0][2] == "", "delete clears the picked effects")
	roll._go_to(0, 0)
	_key(roll, KEY_DELETE)
	check.call(ed._grid.cells()[0][0][0] == 0, "delete removes the note")
	ed.free()


func test_every_effect_can_be_picked() -> void:
	check.call(NoteBar.EFFECTS.keys() == SongFormat.EFFECTS.keys(), "the bar lists the song format's effects")


# --- Long notes, other channels, several notes ----------------------------------------

func test_the_view_stays_while_stretching_a_long_note() -> void:
	var ed := await _editor()
	var roll := ed._roll
	ed._set_pattern_length(64)
	check.call(roll._bar_h.visible, "4 bars get a scrollbar")
	_drag(roll, [_point(roll, 0, 60), _point(roll, 20, 60)])
	roll._scroll_to(roll._top, 10 * roll._row_w())
	var left := roll._left
	var end := Vector2(roll._x(21) - 2, roll._y(60) + 5)
	_mouse(roll, end, true)
	check.call(roll._left == left, "grabbing the end does not scroll")
	_move(roll, end + Vector2(3 * roll._row_w(), 0))
	_mouse(roll, end, false)
	ed._grid.refresh()
	check.call(roll._left == left, "nor does letting go")
	check.call(roll.notes().at(0)["end"] == 24, "stretched (%d)" % roll.notes().at(0)["end"])
	# Past the edge the view scrolls along, up to the end of the pattern.
	end = Vector2(roll._x(24) - 2, roll._y(60) + 5)
	_mouse(roll, end, true)
	_move(roll, Vector2(roll.size.x + 40, end.y))
	for i in 60:
		roll._process(0.05)
	_mouse(roll, end, false)
	check.call(roll.notes().at(0)["end"] == 64 and roll._left > left, "stretched to the last row")
	# Playing does not pull the view back once someone has scrolled away.
	roll._scroll_to(roll._top, 0.0)
	ed._grid.play_row = 50
	ed._grid.refresh()
	check.call(roll._row_in_view(50), "the view goes to where the music starts")
	roll._scroll_to(roll._top, 0.0)
	ed._grid.play_row = 51
	ed._grid.refresh()
	check.call(roll._left == 0.0, "but not after scrolling away")
	ed.free()


func test_drawing_over_another_channel() -> void:
	var ed := await _editor()
	var roll := ed._roll
	_drag(roll, [_point(roll, 0, 60), _point(roll, 0, 60)])
	roll.select_channel(1)
	_drag(roll, [_point(roll, 0, 60), _point(roll, 0, 60)])
	var cells := ed._grid.cells()
	check.call(cells[0][0][0] == 60 and cells[0][1][0] == 60 and ed._grid.cursor_ch == 1, "the same note on both channels")
	_drag(roll, [_point(roll, 0, 60), _point(roll, 1, 60), _point(roll, 2, 60)], MOUSE_BUTTON_RIGHT)
	check.call(cells[0][0][0] == 60 and cells[0][1][0] == 0, "one right drag deletes on one channel")
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.ctrl_pressed = true
	e.position = _point(roll, 0, 60)
	roll._gui_input(e)
	_mouse(roll, e.position, false)
	check.call(ed._grid.cursor_ch == 0, "Ctrl+click goes to the note's channel")
	ed.free()


func test_picking_and_moving_several_notes() -> void:
	var ed := await _editor()
	var roll := ed._roll
	for n in [[0, 60], [4, 62], [8, 64]]:
		_drag(roll, [_point(roll, n[0], n[1]), _point(roll, n[0], n[1])])
	_drag(roll, [_point(roll, 0, 65), _point(roll, 5, 59)], MOUSE_BUTTON_LEFT, true)
	check.call(roll.picked() == [Vector2i(0, 0), Vector2i(0, 4)], "a rectangle picks two: %s" % str(roll.picked()))
	var steps := ed._undo.size()
	_drag(roll, [_point(roll, 4, 62), _point(roll, 6, 64), _point(roll, 17, 65)])
	check.call(_line(ed._grid.cells(), 0, 22) == ". . . . . . . . E4 . . . = D#4 . . . F4 . . . =", "moved together: %s" % _line(ed._grid.cells(), 0, 22))
	check.call(ed._undo.size() == steps + 1 and roll.picked().size() == 2, "one undo step, still picked")
	_key(roll, KEY_UP)
	_key(roll, KEY_LEFT)
	check.call(_line(ed._grid.cells(), 0, 21) == ". . . . . . . . E4 . . . E4 . . . F#4 . . . =", "arrow keys move them too: %s" % _line(ed._grid.cells(), 0, 21))
	_drag(roll, [_point(roll, 8, 64), _point(roll, 8, 64)], MOUSE_BUTTON_LEFT, true)
	check.call(roll.picked().size() == 3, "Shift+click adds one")
	_drag(roll, [_point(roll, 12, 64), _point(roll, 12, 64)], MOUSE_BUTTON_LEFT, true)
	check.call(roll.picked() == [Vector2i(0, 8), Vector2i(0, 16)], "and takes one out")
	ed._note_bar._set_effect(4)
	check.call(ed._grid.cells()[8][0][2] == "vibrato" and ed._grid.cells()[12][0][2] == "" and ed._grid.cells()[16][0][2] == "vibrato", "an effect goes to all of them")
	_drag(roll, [_point(roll, 28, 66), _point(roll, 28, 66)])
	check.call(roll.picked().is_empty() and ed._grid.cells()[28][0][0] == 0, "a click beside them lets go")
	_ctrl(roll, KEY_A)
	_key(roll, KEY_DELETE)
	check.call(roll.notes().all().is_empty() and roll.notes().loose_stops().is_empty(), "delete all")
	ed.free()


func test_copy_and_paste() -> void:
	var ed := await _editor()
	var roll := ed._roll
	for n in [[0, 60], [4, 62]]:
		_drag(roll, [_point(roll, n[0], n[1]), _point(roll, n[0], n[1])])
	roll.notes().set_effect(4, 5, "vibrato", 0x44)
	_ctrl(roll, KEY_A)
	_key(roll, KEY_SHIFT)
	_key(roll, KEY_CTRL)  # the key itself comes before Ctrl+C
	_key(roll, KEY_SPACE)
	_key(roll, KEY_SPACE)
	check.call(roll.picked().size() == 2, "Shift, Ctrl and Space keep the selection")
	_ctrl(roll, KEY_C)
	roll._go_to(8, 0)
	_ctrl(roll, KEY_V)
	_ctrl(roll, KEY_V)
	check.call(_line(ed._grid.cells(), 0, 25) == "C4 . . . D4 . . . C4 . . . D4 . . . C4 . . . D4 . . . =", "pasted twice in a row: %s" % _line(ed._grid.cells(), 0, 25))
	check.call(ed._grid.cells()[20][0][2] == "vibrato" and ed._grid.cells()[8][0][2] == "", "with effects")
	ed._undo_step(ed._undo, ed._redo, "undo")
	check.call(ed._grid.cells()[16][0][0] <= 0, "each paste is one undo step")
	roll.select_channel(2)
	ed._add_pattern(false)
	roll._go_to(28, 2)
	_ctrl(roll, KEY_V)
	check.call(ed._grid.cells()[28][2][0] == 60 and roll.picked().size() == 1, "into another pattern and channel; what does not fit is left out")
	ed._select_pattern(0)
	roll._go_to(0, 0)
	_ctrl(roll, KEY_X)
	check.call(ed._grid.cells()[0][0][0] == 0 and ed._grid.cells()[4][0][0] == 62, "cut takes the selected note")
	check.call(SongFormat.validate(ed.song).is_empty(), "song stays valid")
	ed.free()


func test_moving_across_channels_keeps_each_in_its_own() -> void:
	var ed := await _editor()
	var roll := ed._roll
	var cells := ed._grid.cells()
	cells[0][0] = [60, 0, "", 0]
	cells[2][0] = [62, 0, "", 0]
	cells[4][0][0] = -1
	cells[0][3] = [36, 3, "", 0]
	roll.pick([Vector2i(0, 0), Vector2i(0, 2), Vector2i(3, 0)])
	_ctrl(roll, KEY_C)
	roll._nudge(Vector2i(1, 0))
	check.call(_line(cells, 0, 6) == ". C4 . D4 . =" and _line(cells, 3, 6) == ". C2 . . . .", "neighbours keep their lengths: %s / %s" % [_line(cells, 0, 6), _line(cells, 3, 6)])
	roll._go_to(8, 1)
	_ctrl(roll, KEY_V)
	check.call(cells[8][0][0] == 60 and cells[8][3][0] == 36 and cells[8][1][0] == 0, "several channels are pasted back into their own")
	ed.free()
