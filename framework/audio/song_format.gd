class_name SongFormat
extends RefCounted
## Versioned song asset for GameCrafters: TrackerStudio.
##
## A song is a small JSON document that every studio can use. It travels inside
## .gwgame packages (assets/songs/<song_id>.json) and is saved on its own by
## TrackerStudio. Songs carry their own format version, separate from the
## game's, so a song upgrades the same way wherever it is used.
##
## Version history:
##   1  First version: instruments, patterns of cells, named sections.
##   2  Every pattern has its own length: the number of rows in its cells. The
##      song's "rows" is only the length a new pattern gets.
##
## Document:
##   { "format": "gamecrafters.song", "format_version": 2,
##     "song_id", "title", "author",
##     "bpm": 125, "speed": 6,           # tick = 2.5 / bpm seconds, speed = ticks per row
##     "channels": 4, "rows": 32,        # length of a new pattern (16 rows = 1 bar)
##     "instruments": [ {"name", "wave", "vol", "decay"} ],
##     "patterns": [ {"name", "cells": [ row: [ cell per channel ] ] } ],
##     "sections": [ {"name", "order": [pattern index, ...], "next": "section name" or ""} ] }
##
## Cell: [note, instrument, effect, param]
##   note: 0 = nothing new, -1 = note off, 1..127 = MIDI note (60 = C-4... see note_name)
##   instrument: index into "instruments"
##   effect: "" or one of EFFECTS, param: 0..255
##
## A section plays its patterns in order, then goes on to "next". A section
## whose "next" is itself loops; "" stops the music.

const FORMAT_ID := "gamecrafters.song"
const CURRENT_VERSION := 2
const EXTENSION := "gwsong"

const WAVES := ["square", "pulse25", "pulse12", "triangle", "saw", "sine", "noise", "kick", "snare", "hihat"]
const WAVE_LABELS := {
	"square": "Square", "pulse25": "Pulse 25%", "pulse12": "Pulse 12%", "triangle": "Triangle",
	"saw": "Sawtooth", "sine": "Sine", "noise": "Noise", "kick": "Kick drum", "snare": "Snare drum", "hihat": "Hi-hat",
}
## Effects, with their tracker command digit (shown and typed in the pattern grid).
##   arp        0xy  cycles the note, +x and +y semitones every tick (chords)
##   slide_up   1xx  pitch rises xx/16 semitones every tick
##   slide_down 2xx  pitch falls xx/16 semitones every tick
##   vibrato    4xy  speed x, depth y (quarter semitones)
##   volume     Cxx  channel volume xx out of 64 (0x40)
const EFFECTS := {"arp": "0", "slide_up": "1", "slide_down": "2", "vibrato": "4", "volume": "C"}

const MIN_CHANNELS := 1
const MAX_CHANNELS := 8
const MIN_ROWS := 8
const MAX_ROWS := 64
const ROWS_PER_BEAT := 4
const ROWS_PER_BAR := 16
const MAX_PATTERNS := 64
const MAX_INSTRUMENTS := 16
const MAX_SECTIONS := 16
const MAX_ORDER := 64
const MIN_BPM := 40
const MAX_BPM := 300
const NOTE_NAMES := ["C-", "C#", "D-", "D#", "E-", "F-", "F#", "G-", "G#", "A-", "A#", "B-"]


static func migrations() -> Dictionary:
	return {1: _migrate_v1_to_v2}


## v2 lets patterns differ in length. Older songs already store every row.
static func _migrate_v1_to_v2(song: Dictionary) -> Dictionary:
	return song


static func new_song(title: String = "Untitled song") -> Dictionary:
	var song := {
		"format": FORMAT_ID,
		"format_version": CURRENT_VERSION,
		"song_id": _new_song_id(),
		"title": title,
		"author": "",
		"bpm": 125,
		"speed": 6,
		"channels": 4,
		"rows": 32,
		"instruments": default_instruments(),
		"patterns": [],
		"sections": [{"name": "loop", "order": [0], "next": "loop"}],
	}
	song["patterns"].append(new_pattern(song, "Pattern 1"))
	return song


## The standard 8-bit kit: two pulse channels, a bass and drums.
static func default_instruments() -> Array:
	return [
		{"name": "Lead", "wave": "square", "vol": 0.22, "decay": 0.0},
		{"name": "Harmony", "wave": "pulse25", "vol": 0.16, "decay": 0.0},
		{"name": "Bass", "wave": "triangle", "vol": 0.40, "decay": 0.0},
		{"name": "Kick", "wave": "kick", "vol": 0.55, "decay": 10.0},
		{"name": "Snare", "wave": "snare", "vol": 0.30, "decay": 14.0},
		{"name": "Hi-hat", "wave": "hihat", "vol": 0.12, "decay": 40.0},
		{"name": "Saw", "wave": "saw", "vol": 0.16, "decay": 0.0},
		{"name": "Sine pad", "wave": "sine", "vol": 0.30, "decay": 0.0},
	]


## [param rows]: the pattern's length (0 = the song's usual length).
static func new_pattern(song: Dictionary, name: String, rows: int = 0) -> Dictionary:
	return {"name": name, "cells": _empty_rows(song, rows if rows > 0 else int(song.get("rows", 32)))}


static func _empty_rows(song: Dictionary, count: int) -> Array:
	var out := []
	for r in count:
		var row := []
		for c in int(song.get("channels", 4)):
			row.append(empty_cell())
		out.append(row)
	return out


static func pattern_rows(song: Dictionary, index: int) -> int:
	return song["patterns"][index]["cells"].size()


## Gives one pattern a new length. A longer pattern gets empty rows at its end.
## When a shorter one would lose notes, they move into a new pattern that plays
## right after it in every section, so the song sounds the same.
## Returns {"error": text or "", "split": the new pattern's index or -1}.
static func set_pattern_rows(song: Dictionary, index: int, rows: int) -> Dictionary:
	var pattern: Dictionary = song["patterns"][index]
	var cells: Array = pattern["cells"]
	if rows >= cells.size():
		cells.append_array(_empty_rows(song, rows - cells.size()))
		return {"error": "", "split": -1}
	var rest := cells.slice(rows)
	if not rest.any(func(row): return row.any(func(cell): return cell[0] != 0 or cell[2] != "")):
		cells.resize(rows)
		return {"error": "", "split": -1}
	if song["patterns"].size() >= MAX_PATTERNS:
		return {"error": "The second half has notes, and there is no room for another pattern (up to %d)." % MAX_PATTERNS, "split": -1}
	var orders := []
	for s in song["sections"]:
		var order := []
		for p in s["order"]:
			order.append(p)
			if p == index:
				order.append(song["patterns"].size())
		if order.size() > MAX_ORDER:
			return {"error": "The second half has notes, and section \"%s\" has no room for another pattern (up to %d)." % [s["name"], MAX_ORDER], "split": -1}
		orders.append(order)
	cells.resize(rows)
	for i in orders.size():
		song["sections"][i]["order"] = orders[i]
	song["patterns"].append({"name": "%s (2)" % String(pattern.get("name", "")).left(20), "cells": rest})
	return {"error": "", "split": song["patterns"].size() - 1}


static func empty_cell() -> Array:
	return [0, 0, "", 0]


static func section_names(song: Dictionary) -> Array:
	var out := []
	for s in song.get("sections", []):
		if typeof(s) == TYPE_DICTIONARY:
			out.append(String(s.get("name", "")))
	return out


static func find_section(song: Dictionary, name: String) -> int:
	return section_names(song).find(name)


## Frames one section takes to play once (songs keep one tempo).
static func section_frames(song: Dictionary, section_index: int, sample_hz: float) -> int:
	var section: Dictionary = song["sections"][section_index]
	var rows := 0
	for p in section["order"]:
		rows += pattern_rows(song, p)
	return rows * row_frames(song, sample_hz)


static func row_frames(song: Dictionary, sample_hz: float) -> int:
	return int(song["speed"]) * samples_per_tick(float(song["bpm"]), sample_hz)


static func samples_per_tick(bpm: float, sample_hz: float) -> int:
	return int((2.5 / bpm) * sample_hz)


## "C-4" style name. MIDI 60 is C-4 here (the common tracker convention).
static func note_name(note: int) -> String:
	if note == -1:
		return "==="
	if note <= 0:
		return "···"
	return "%s%d" % [NOTE_NAMES[note % 12], note / 12 - 1]


## Parses "C-4", "C#4", "C4" or "Db4". Returns 0 if it is not a note.
static func parse_note(text: String) -> int:
	var t := text.strip_edges().to_upper().replace("-", "")
	if t.length() < 2:
		return 0
	var base: int = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}.get(t[0], -1)
	if base < 0:
		return 0
	var i := 1
	if t[i] == "#":
		base += 1
		i += 1
	elif t[i] == "B" and t.length() > 2:
		base -= 1
		i += 1
	var octave_text := t.substr(i)
	if not octave_text.is_valid_int():
		return 0
	return clampi((int(octave_text) + 1) * 12 + base, 1, 127)


## Upgrades and validates a song. On success, result.document is ready to play.
static func prepare(song: Dictionary) -> FormatMigrator.Result:
	var result := FormatMigrator.upgrade(song, CURRENT_VERSION, migrations())
	if not result.ok():
		return result
	result.errors.append_array(validate(result.document))
	if result.ok():
		normalize(result.document)
	return result


## Readable problems with a song, or an empty list.
static func validate(song) -> PackedStringArray:
	var errors := PackedStringArray()
	if typeof(song) != TYPE_DICTIONARY or song.get("format", "") != FORMAT_ID:
		errors.append("This is not a GameCrafters song.")
		return errors
	for key in ["song_id", "title"]:
		if typeof(song.get(key)) != TYPE_STRING or String(song[key]).is_empty():
			errors.append("The song is missing \"%s\"." % key)
	for key in ["bpm", "speed", "channels", "rows"]:
		if not _is_number(song.get(key)):
			errors.append("The song is missing \"%s\"." % key)
	if not errors.is_empty():
		return errors
	if int(song["bpm"]) < MIN_BPM or int(song["bpm"]) > MAX_BPM:
		errors.append("The tempo must be between %d and %d BPM." % [MIN_BPM, MAX_BPM])
	if int(song["speed"]) < 1 or int(song["speed"]) > 31:
		errors.append("Speed (ticks per row) must be between 1 and 31.")
	var channels := int(song["channels"])
	var rows := int(song["rows"])
	if channels < MIN_CHANNELS or channels > MAX_CHANNELS:
		errors.append("A song has %d to %d channels." % [MIN_CHANNELS, MAX_CHANNELS])
		return errors
	if rows < MIN_ROWS or rows > MAX_ROWS:
		errors.append("Patterns have %d to %d rows." % [MIN_ROWS, MAX_ROWS])
		return errors
	var instruments = song.get("instruments")
	if typeof(instruments) != TYPE_ARRAY or instruments.is_empty() or instruments.size() > MAX_INSTRUMENTS:
		errors.append("A song needs 1 to %d instruments." % MAX_INSTRUMENTS)
		return errors
	for i in instruments.size():
		var inst = instruments[i]
		if typeof(inst) != TYPE_DICTIONARY or not inst.get("wave", "") in WAVES:
			errors.append("Instrument %s has an unknown sound." % hex2(i))
		elif not _is_number(inst.get("vol")) or float(inst["vol"]) < 0.0 or float(inst["vol"]) > 1.0:
			errors.append("Instrument %s needs a volume from 0 to 1." % hex2(i))
		elif not _is_number(inst.get("decay", 0.0)) or float(inst.get("decay", 0.0)) < 0.0:
			errors.append("Instrument %s has a broken fade." % hex2(i))
	var patterns = song.get("patterns")
	if typeof(patterns) != TYPE_ARRAY or patterns.is_empty() or patterns.size() > MAX_PATTERNS:
		errors.append("A song needs 1 to %d patterns." % MAX_PATTERNS)
		return errors
	for p in patterns.size():
		errors.append_array(_validate_pattern(patterns[p], p, channels, instruments.size()))
		if errors.size() > 8:
			return errors
	var sections = song.get("sections")
	if typeof(sections) != TYPE_ARRAY or sections.is_empty() or sections.size() > MAX_SECTIONS:
		errors.append("A song needs 1 to %d sections." % MAX_SECTIONS)
		return errors
	var names := {}
	for s in sections:
		if typeof(s) != TYPE_DICTIONARY or typeof(s.get("name")) != TYPE_STRING or String(s["name"]).strip_edges().is_empty():
			errors.append("Every section needs a name.")
			return errors
		if names.has(s["name"]):
			errors.append("Two sections are called \"%s\"." % s["name"])
		names[s["name"]] = true
	for s in sections:
		var order = s.get("order")
		if typeof(order) != TYPE_ARRAY or order.is_empty() or order.size() > MAX_ORDER:
			errors.append("Section \"%s\" needs 1 to %d patterns in its order." % [s["name"], MAX_ORDER])
			continue
		for p in order:
			if not _is_number(p) or int(p) < 0 or int(p) >= patterns.size():
				errors.append("Section \"%s\" plays a pattern that does not exist." % s["name"])
				break
		var next = s.get("next", "")
		if typeof(next) != TYPE_STRING or (next != "" and not names.has(next)):
			errors.append("Section \"%s\" goes on to a section that does not exist." % s["name"])
	return errors


static func _validate_pattern(pattern, index: int, channels: int, instrument_count: int) -> PackedStringArray:
	var errors := PackedStringArray()
	var label := "Pattern %s" % hex2(index)
	if typeof(pattern) != TYPE_DICTIONARY or typeof(pattern.get("cells")) != TYPE_ARRAY:
		errors.append("%s is broken." % label)
		return errors
	var cells: Array = pattern["cells"]
	if cells.size() < MIN_ROWS or cells.size() > MAX_ROWS:
		errors.append("%s has %d rows, it needs %d to %d." % [label, cells.size(), MIN_ROWS, MAX_ROWS])
		return errors
	for r in cells.size():
		var row = cells[r]
		if typeof(row) != TYPE_ARRAY or row.size() != channels:
			errors.append("%s, row %d does not have %d channels." % [label, r, channels])
			return errors
		for cell in row:
			if typeof(cell) != TYPE_ARRAY or cell.size() != 4 or not _is_number(cell[0]) or not _is_number(cell[1]) \
					or typeof(cell[2]) != TYPE_STRING or not _is_number(cell[3]):
				errors.append("%s, row %d has a broken cell." % [label, r])
				return errors
			var note := int(cell[0])
			if note < -1 or note > 127:
				errors.append("%s, row %d has a note out of range." % [label, r])
				return errors
			if note > 0 and (int(cell[1]) < 0 or int(cell[1]) >= instrument_count):
				errors.append("%s, row %d uses instrument %s, which does not exist." % [label, r, hex2(int(cell[1]))])
				return errors
			if cell[2] != "" and not EFFECTS.has(cell[2]):
				errors.append("%s, row %d has an unknown effect." % [label, r])
				return errors
			if int(cell[3]) < 0 or int(cell[3]) > 255:
				errors.append("%s, row %d has an effect value out of range." % [label, r])
				return errors
	return errors


## JSON reads every number as a float. Turns the song's whole numbers back into ints
## so the synth and editor can index with them.
static func normalize(song: Dictionary) -> void:
	for key in ["bpm", "speed", "channels", "rows"]:
		song[key] = int(song[key])
	for p in song["patterns"]:
		for row in p["cells"]:
			for cell in row:
				cell[0] = int(cell[0])
				cell[1] = int(cell[1])
				cell[3] = int(cell[3])
	for s in song["sections"]:
		var order: Array = s["order"]
		for i in order.size():
			order[i] = int(order[i])
		if not s.has("next"):
			s["next"] = ""


static func hex2(n: int) -> String:
	return "%02X" % n


static func _is_number(v) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT


static func _new_song_id() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "song-%08x%08x" % [rng.randi(), Time.get_unix_time_from_system()]
