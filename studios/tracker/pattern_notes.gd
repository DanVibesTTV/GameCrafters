class_name PatternNotes
extends RefCounted
## One channel of a pattern, read and edited as notes with a start and an end.
##
## This is how the piano roll sees a song. It stores nothing of its own: every
## call reads and writes the same cells the tracker shows and [TrackerSynth]
## plays. A note lasts until the next note in its channel, a note off, or the end
## of the pattern, where it rings on into whatever plays next.
##
## Notes are dictionaries:
##   row, note, inst   where it starts and what it plays
##   end               the row it ends before
##   heard_end         the same, or earlier when its instrument fades out first
##   stop              true when a note off ends it

## Instruments that fade at least this fast (drums, bells) end by themselves, so
## their notes need no note off.
const RINGS_OUT := 3.0
## A fading note counts as over at a tenth of its volume.
const SILENT := 0.1

var song: Dictionary
var pattern := 0
var channel := 0
var cells: Array


func _init(p_song: Dictionary, p_pattern: int, p_channel: int) -> void:
	song = p_song
	pattern = p_pattern
	channel = p_channel
	cells = song["patterns"][pattern]["cells"]


# --- Reading -------------------------------------------------------------------------

func all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row in cells.size():
		if cells[row][channel][0] > 0:
			out.append(_read(row))
	return out


## The note that covers a row, or {}. With [param heard], a note that has faded
## out by then does not count.
func at(row: int, heard: bool = false) -> Dictionary:
	for r in range(mini(row, cells.size() - 1), -1, -1):
		var value: int = cells[r][channel][0]
		if value < 0:
			return {}
		if value > 0:
			var n := _read(r)
			return {} if heard and row >= n["heard_end"] else n
	return {}


## Note offs that end no note in this pattern. They may stop one from the pattern before.
func loose_stops() -> PackedInt32Array:
	var out := PackedInt32Array()
	var sounding := false
	for row in cells.size():
		var value: int = cells[row][channel][0]
		if value < 0 and not sounding:
			out.append(row)
		if value != 0:
			sounding = value > 0
	return out


## The first row with a note or a note off, or the pattern's length.
func first_event() -> int:
	for row in cells.size():
		if cells[row][channel][0] != 0:
			return row
	return cells.size()


## The pitches of notes that ring into this pattern from the ones that can play before it.
func ringing_in() -> PackedInt32Array:
	var out := PackedInt32Array()
	var seen := {}
	var todo := _patterns_before(pattern)
	while not todo.is_empty():
		var p: int = todo.pop_back()
		if seen.has(p):
			continue
		seen[p] = true
		var before: Array = song["patterns"][p]["cells"]
		var last: Array = []
		for r in range(before.size() - 1, -1, -1):
			if before[r][channel][0] != 0:
				last = before[r][channel]
				break
		if last.is_empty():
			todo.append_array(_patterns_before(p))
		elif last[0] > 0 and not rings_out(last[1]) and not last[0] in out:
			out.append(last[0])
	return out


func rings_out(instrument: int) -> bool:
	return _fade(instrument) >= RINGS_OUT


# --- Editing -------------------------------------------------------------------------

## Puts a note at a row. It ends the note that was sounding there, because a
## channel plays one note at a time, and it stops at the latest at the next note.
## [param length] is in rows; 0 lets it ring until something else ends it.
func place(row: int, note: int, instrument: int, length: int) -> void:
	var next := _next_note(row)
	var end := mini(row + length, next) if length > 0 else next
	var cut := at(row)
	if not cut.is_empty() and cut["stop"] and cut["end"] > end:
		cells[cut["end"]][channel][0] = 0  # it ended the note that is cut short here
	_clear_stops(row, end)
	cells[row][channel][0] = note
	cells[row][channel][1] = instrument
	if end < next:
		_stop_at(end)


## Takes out the note that starts at a row, with its effects. A note before it
## that it ended keeps its length.
func remove(row: int) -> void:
	var n := _read(row)
	var before := at(row - 1) if row > 0 else {}
	var stop := not before.is_empty() and not rings_out(before["inst"])
	for r in range(row, n["heard_end"]):
		cells[r][channel][2] = ""
		cells[r][channel][3] = 0
	if n["stop"]:
		cells[n["end"]][channel][0] = 0
	cells[row][channel][0] = 0
	cells[row][channel][1] = 0
	if first_event() > row:
		stop = not ringing_in().is_empty()  # asked now, so a looping pattern's removed note does not count
	if stop:
		_stop_at(row)


## Moves the note that starts at [param row], with its length and effects.
func move(row: int, to_row: int, to_note: int) -> void:
	if to_row == row:
		cells[row][channel][0] = to_note
		return
	var n := copy(row)
	remove(row)
	paste(n, to_row, to_note)


## Moves several notes together, so they do not cut each other on the way.
## [param rows]: where they start, from first to last.
func move_all(rows: Array, by_rows: int, by_notes: int) -> void:
	if by_rows == 0:
		for r in rows:
			cells[r][channel][0] += by_notes
		return
	var copies := rows.map(copy)
	remove_all(rows)
	for i in rows.size():
		paste(copies[i], rows[i] + by_rows, copies[i]["note"] + by_notes)


## Takes out several notes, from first to last in [param rows].
func remove_all(rows: Array) -> void:
	for i in range(rows.size() - 1, -1, -1):
		remove(rows[i])


## The note that starts at a row, with its length and effects, for [method paste].
func copy(row: int) -> Dictionary:
	var n := _read(row)
	var effects := []
	for r in range(row, n["heard_end"]):
		effects.append([cells[r][channel][2], cells[r][channel][3]])
	return {"note": n["note"], "inst": n["inst"], "effects": effects, "heard": n["heard_end"] - row,
		"length": 0 if rings_out(n["inst"]) and not n["stop"] else n["end"] - row}


func paste(copied: Dictionary, row: int, note: int) -> void:
	place(row, note, copied["inst"], copied["length"])
	var end: int = _read(row)["end"]
	var effects: Array = copied["effects"]
	for i in effects.size():
		if row + i < end:
			cells[row + i][channel][2] = effects[i][0]
			cells[row + i][channel][3] = effects[i][1]


## Makes the note that starts at a row end before [param end]. At the next note or
## the end of the pattern it needs no note off.
func set_end(row: int, end: int) -> void:
	var n := _read(row)
	var next := _next_note(row)
	end = clampi(end, row + 1, next)
	if n["stop"]:
		cells[n["end"]][channel][0] = 0
	_clear_stops(row + 1, end)
	if end < next:
		_stop_at(end)


## Gives rows an effect, or none with "". Volume stays until the next note, so it
## only goes on the first row.
func set_effect(from: int, to: int, effect: String, param: int) -> void:
	for r in range(from, to + 1):
		var here := effect != "" and (r == from or effect != "volume")
		cells[r][channel][2] = effect if here else ""
		cells[r][channel][3] = param if here else 0


# --- Helpers -------------------------------------------------------------------------

func _read(row: int) -> Dictionary:
	var cell: Array = cells[row][channel]
	var end := row + 1
	while end < cells.size() and cells[end][channel][0] == 0:
		end += 1
	var heard := end
	var fade := _fade(cell[1])
	if fade > 0.0:
		var row_seconds := int(song["speed"]) * 2.5 / float(song["bpm"])
		heard = mini(end, row + maxi(1, ceili(-log(SILENT) / fade / row_seconds)))
	return {"row": row, "note": cell[0], "inst": cell[1], "end": end, "heard_end": heard,
		"stop": end < cells.size() and cells[end][channel][0] < 0}


func _fade(instrument: int) -> float:
	var instruments: Array = song["instruments"]
	return float(instruments[instrument].get("decay", 0.0)) if instrument < instruments.size() else 0.0


func _next_note(row: int) -> int:
	for r in range(row + 1, cells.size()):
		if cells[r][channel][0] > 0:
			return r
	return cells.size()


func _stop_at(row: int) -> void:
	cells[row][channel][0] = -1
	cells[row][channel][1] = 0


func _clear_stops(from: int, to: int) -> void:
	for r in range(from, to):
		if cells[r][channel][0] < 0:
			cells[r][channel][0] = 0


func _patterns_before(index: int) -> Array:
	var out := []
	for s in song["sections"]:
		var order: Array = s["order"]
		for i in range(1, order.size()):
			if order[i] == index:
				out.append(order[i - 1])
		var next := SongFormat.find_section(song, s.get("next", ""))
		if next >= 0 and song["sections"][next]["order"][0] == index:
			out.append(order[-1])
	# A broken section order is shown under Problems; here it must not crash.
	return out.filter(func(p): return p >= 0 and p < song["patterns"].size())
