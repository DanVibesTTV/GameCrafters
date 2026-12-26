class_name BuiltinSongs
extends RefCounted
## The pre-made GameCrafters soundtracks that every creator can pick.
##
## Written in a compact text notation and built into normal song documents, so
## they open in TrackerStudio like any other song. Each lane is one channel of
## one pattern, one token per row ("|" marks bars and is ignored):
##   .        nothing new          ==      note off
##   C5, F#4  a note (C5 = C-5)    K S H   kick, snare, hi-hat (drum lanes)
##   C5:037   a note with an effect (tracker command digit + two hex digits)
##   :037     an effect on its own (keeps a chord arpeggio going)

const NEON_RUN_ID := "builtin-neon-run"
const PIXEL_CAFE_ID := "builtin-pixel-cafe"
const UNDER_CONSTRUCTION_ID := "builtin-under-construction"

const MEGACITY_THEME_ID := "builtin-megacity-theme"
const MEGACITY_THEME_FAST_ID := "builtin-megacity-theme-fast-edit"

## Full tracks by DanVibes, arranged for 8 channels from the original FL Studio
## projects. They are too long for the lane notation, so they are song files.
## The builds that offer songs to pick include them (include_filter in
## export_presets.cfg).
const TRACK_PATHS := {
	UNDER_CONSTRUCTION_ID: "res://framework/audio/songs/under_construction.gwsong",
	MEGACITY_THEME_ID: "res://framework/audio/songs/megacity_theme.gwsong",
	MEGACITY_THEME_FAST_ID: "res://framework/audio/songs/megacity_theme_fast_edit.gwsong",
}

## The song of Midnight Circuit, from the table's own folder.
const MIDNIGHT_CIRCUIT_ID := "midnight-circuit"
const MIDNIGHT_CIRCUIT_PATH := "res://teasers/midnight_circuit/midnight_circuit.gwsong"

## Drum letters: instrument index and note.
const DRUMS := {"K": [3, 36], "S": [4, 60], "H": [5, 84]}

static var _tracks := {}


static func all() -> Array:
	var out := [neon_run(), pixel_cafe()]
	for id in TRACK_PATHS.keys() + [MIDNIGHT_CIRCUIT_ID]:
		var song := track(id)
		if not song.is_empty():
			out.append(song)
	return out


static func by_id(song_id: String) -> Dictionary:
	for s in all():
		if s["song_id"] == song_id:
			return s
	return {}


## One of the songs that are files, or {} in a build without its file.
static func track(song_id: String) -> Dictionary:
	var path: String = TRACK_PATHS.get(song_id, MIDNIGHT_CIRCUIT_PATH)
	if not _tracks.has(song_id) and FileAccess.file_exists(path):
		_tracks[song_id] = SongLibrary.read_file(path, PackedStringArray())
	return _tracks.get(song_id, {}).duplicate(true)


## Driving A-minor shooter theme: intro, a looping main part, a boss loop and a
## victory jingle.
static func neon_run() -> Dictionary:
	var song := _song(NEON_RUN_ID, "Neon Run", 150, [
		{"name": "Lead", "wave": "square", "vol": 0.20, "decay": 0.6},
		{"name": "Chords", "wave": "pulse25", "vol": 0.11, "decay": 0.0},
		{"name": "Bass", "wave": "triangle", "vol": 0.42, "decay": 0.0},
		{"name": "Kick", "wave": "kick", "vol": 0.55, "decay": 9.0},
		{"name": "Snare", "wave": "snare", "vol": 0.26, "decay": 13.0},
		{"name": "Hi-hat", "wave": "hihat", "vol": 0.10, "decay": 45.0},
		{"name": "Boss lead", "wave": "pulse12", "vol": 0.20, "decay": 0.0},
	])
	var beat := "K . H . S . H . K . H K S . H . "
	var fill := "K . H . S . H . K K S . S S S S "
	var four := "K . . . K . . . K . . . K . H . "
	_add(song, "Intro 1", [
		[0, _rest(32)],
		[1, _rest(32)],
		[2, _oct_bass("A2") + _oct_bass("F2")],
		[3, four + four],
	])
	_add(song, "Intro 2", [
		[0, _rest(32)],
		[1, _arp("C4", "047", 16) + _arp("G4", "047", 16)],
		[2, _oct_bass("C3") + _oct_bass("G2")],
		[3, beat + fill],
	])
	_add(song, "Main A", [
		[0, "A4 . C5 . E5 . A5 . G5 . E5 . C5 . D5 . | C5 . . . A4 . . . F4 . A4 . C5 . F5 ."],
		[1, _arp("A4", "037", 16) + _arp("F4", "047", 16)],
		[2, _oct_bass("A2") + _oct_bass("F2")],
		[3, beat + beat],
	])
	_add(song, "Main B", [
		[0, "E5 . . . G5 . E5 . C5 . . . D5 . E5 . | D5 . . . B4 . . . G4 . B4 . D5 . G5 ."],
		[1, _arp("C4", "047", 16) + _arp("G4", "047", 16)],
		[2, _oct_bass("C3") + _oct_bass("G2")],
		[3, beat + beat],
	])
	_add(song, "Main C", [
		[0, "A5 . . . G5 . A5 . E5 . . . C5 . D5 . | F5 . E5 . C5 . . . A4 . C5 . F5 . A5 ."],
		[1, _arp("A4", "037", 16) + _arp("F4", "047", 16)],
		[2, _oct_bass("A2") + _oct_bass("F2")],
		[3, beat + beat],
	])
	_add(song, "Main D", [
		[0, "G5 . . . D5 . . . B4 . D5 . G5 . B5 . | G#5 . . . E5 . . . B4 . . . E5 . == ."],
		[1, _arp("G4", "047", 16) + _arp("E4", "047", 16)],
		[2, _oct_bass("G2") + _oct_bass("E2")],
		[3, beat + fill],
	])
	var boss_beat := "K . H H S . H H K . H H S . S H "
	_add(song, "Boss A", [
		[6, "A5 . . . E5 . A5 . C6 . B5 . A5 . E5 . | F5 . E5 . D#5 . E5 . . . . . A4 . B4 ."],
		[1, _arp("A4", "037", 32)],
		[2, _pump("A1", "A2", 32)],
		[3, boss_beat + boss_beat],
	])
	_add(song, "Boss B", [
		[6, "C6 . . . A5 . F5 . C6 . D6 . C6 . A5 . | B5 . . . G#5 . E5 . B5:444 :444 :444 :444 G#5 . E5 ."],
		[1, _arp("F4", "047", 16) + _arp("E4", "047", 16)],
		[2, _pump("F1", "F2", 16) + _pump("E1", "E2", 16)],
		[3, boss_beat + "K . S . S . S S S S S S S S S S"],
	])
	_add(song, "Victory", [
		[0, "C5 . E5 . G5 . C6 . . . G5 . C6 . . . | . . . . . . . . . . . . == . . ."],
		[1, _arp("C4", "047", 24) + "== . . . . . . ."],
		[2, "C3 . . . C3 . . . C3 . . . C3 . . . | C2 . . . . . . . . . . . == . . ."],
		[3, "K . . . S . . . K . S . S S S S | K . . . . . . . . . . . . . . ."],
	])
	song["sections"] = [
		{"name": "intro", "order": [0, 1], "next": "loop"},
		{"name": "loop", "order": [2, 3, 4, 5], "next": "loop"},
		{"name": "boss", "order": [6, 7], "next": "boss"},
		{"name": "victory", "order": [8], "next": ""},
	]
	return song


## Relaxed C-major tune for calm games and menus.
static func pixel_cafe() -> Dictionary:
	var song := _song(PIXEL_CAFE_ID, "Pixel Café", 100, [
		{"name": "Sine lead", "wave": "sine", "vol": 0.30, "decay": 0.8},
		{"name": "Broken chords", "wave": "pulse25", "vol": 0.09, "decay": 2.0},
		{"name": "Bass", "wave": "triangle", "vol": 0.40, "decay": 0.0},
		{"name": "Kick", "wave": "kick", "vol": 0.40, "decay": 10.0},
		{"name": "Snare", "wave": "snare", "vol": 0.16, "decay": 16.0},
		{"name": "Hi-hat", "wave": "hihat", "vol": 0.07, "decay": 50.0},
	])
	var groove := "K . . H S . . H K . K H S . . H "
	var chords_a := "C4 . E4 . G4 . E4 . C4 . E4 . G4 . E4 . | A3 . C4 . E4 . C4 . A3 . C4 . E4 . C4 . "
	var chords_b := "F3 . A3 . C4 . A3 . F3 . A3 . C4 . A3 . | G3 . B3 . D4 . B3 . G3 . B3 . D4 . B3 . "
	var bass_a := "C3 . . . . . G2 . C3 . . . G2 . . . | A2 . . . . . E2 . A2 . . . E2 . . . "
	var bass_b := "F2 . . . . . C3 . F2 . . . C3 . . . | G2 . . . . . D3 . G2 . . . B2 . . . "
	_add(song, "Intro", [
		[0, _rest(32)],
		[1, chords_a],
		[2, bass_a],
		[3, ". . . H . . . H . . . H . . . H | . . . H . . . H . . . H S . S ."],
	])
	_add(song, "Tune A", [
		[0, "E5 . . . D5 . C5 . . . G4 . . . . . | A4 . C5 . E5 . . . D5 . C5 . . . . ."],
		[1, chords_a],
		[2, bass_a],
		[3, groove + groove],
	])
	_add(song, "Tune B", [
		[0, "F5 . . . E5 . C5 . . . A4 . C5 . . . | D5 . . . . . B4 . G4 . . . . . == ."],
		[1, chords_b],
		[2, bass_b],
		[3, groove + "K . . H S . . H K . K H S . S S"],
	])
	song["sections"] = [
		{"name": "intro", "order": [0], "next": "loop"},
		{"name": "loop", "order": [1, 2], "next": "loop"},
	]
	return song


# --- Notation helpers -------------------------------------------------------------

static func _song(id: String, title: String, bpm: int, instruments: Array) -> Dictionary:
	var song := SongFormat.new_song(title)
	song["song_id"] = id
	song["author"] = "GameCrafters"
	song["bpm"] = bpm
	song["speed"] = 6
	song["rows"] = 32
	song["instruments"] = instruments
	song["patterns"] = []
	return song


## lanes: [[default instrument, tokens], ...] for channels 0..n-1.
static func _add(song: Dictionary, name: String, lanes: Array) -> void:
	var pattern := SongFormat.new_pattern(song, name)
	for c in lanes.size():
		var inst: int = lanes[c][0]
		var tokens := _tokens(lanes[c][1])
		assert(tokens.size() == song["rows"], "%s, channel %d has %d rows" % [name, c, tokens.size()])
		for r in mini(tokens.size(), song["rows"]):
			pattern["cells"][r][c] = _cell(tokens[r], inst)
	song["patterns"].append(pattern)


static func _tokens(lane: String) -> PackedStringArray:
	var out := PackedStringArray()
	for t in lane.replace("|", " ").split(" ", false):
		out.append(t)
	return out


static func _cell(token: String, inst: int) -> Array:
	var cell := SongFormat.empty_cell()
	var note_part := token
	var fx_part := ""
	if token.contains(":"):
		note_part = token.get_slice(":", 0)
		fx_part = token.get_slice(":", 1)
	if note_part == "==":
		cell[0] = -1
	elif DRUMS.has(note_part):
		cell[0] = DRUMS[note_part][1]
		cell[1] = DRUMS[note_part][0]
	elif note_part != "." and note_part != "":
		cell[0] = SongFormat.parse_note(note_part)
		cell[1] = inst
	if fx_part.length() == 3:
		for id in SongFormat.EFFECTS:
			if SongFormat.EFFECTS[id] == fx_part[0].to_upper():
				cell[2] = id
				cell[3] = fx_part.substr(1).hex_to_int()
	return cell


static func _rest(rows: int) -> String:
	return " .".repeat(rows) + " "


## A held chord as a fast arpeggio: the note, then the effect on every row.
static func _arp(root: String, fx: String, rows: int) -> String:
	return " %s:%s%s " % [root, fx, (" :" + fx).repeat(rows - 1)]


## Eighth-note octave bass for one bar: low, high, low, high...
static func _oct_bass(low: String) -> String:
	var high := SongFormat.note_name(SongFormat.parse_note(low) + 12).replace("-", "")
	return (" %s . %s ." % [low, high]).repeat(4) + " "


## Sixteenth-note pumping bass.
static func _pump(low: String, high: String, rows: int) -> String:
	return (" %s %s" % [low, high]).repeat(rows / 2) + " "
