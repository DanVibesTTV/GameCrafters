extends RefCounted
## "Storm Front", the soundtrack of Storm Relay. It grew out of the built-in song
## Neon Run: same tempo and drum kit, with new parts in D minor. Every section
## keeps that tempo and key, so rules can switch between them at any bar:
##   standby   the relay is quiet
##   charge    half charged: drums and melody come in
##   core      the core is open: one held chord and a pumping bass
##   storm     multiball
##   restored  the whole grid is up, then back to standby
##   blackout  game over

const SONGS := preload("res://framework/audio/builtin_songs.gd")
const ID := "storm-relay-song"

const BEAT := "K . H . S . H . K . H K S . H . "
const FILL := "K . H . S . H . K K S . S S S S "
const RUSH := "K . H H S . H K K . H H S . S H "
const PULSE := "K . . . . . H . K . . . . . H . "


static func build() -> Dictionary:
	var song: Dictionary = SONGS._song(ID, "Storm Front", 150, [
		{"name": "Lead", "wave": "square", "vol": 0.17, "decay": 0.9},
		{"name": "Chords", "wave": "pulse25", "vol": 0.09, "decay": 0.0},
		{"name": "Bass", "wave": "triangle", "vol": 0.40, "decay": 0.0},
		{"name": "Kick", "wave": "kick", "vol": 0.52, "decay": 9.0},
		{"name": "Snare", "wave": "snare", "vol": 0.24, "decay": 13.0},
		{"name": "Hi-hat", "wave": "hihat", "vol": 0.09, "decay": 45.0},
		{"name": "Storm lead", "wave": "saw", "vol": 0.17, "decay": 0.5},
		{"name": "Bell", "wave": "sine", "vol": 0.20, "decay": 3.0},
		{"name": "Thunder", "wave": "noise", "vol": 0.13, "decay": 2.2},
	])
	song["channels"] = 6
	var rest := SONGS._rest(16)

	_add(song, "Standby 1", ["", _dm_bb(), _held("D2", "A#1"), PULSE + PULSE,
		"D5 . . . . . A4 . . . . . F4 . . . | D5 . . . . . A#4 . . . . . F4 . . .", "D3" + " .".repeat(31)])
	_add(song, "Standby 2", ["", _f_c(), _held("F2", "C2"), PULSE + PULSE,
		"C5 . . . . . A4 . . . . . F4 . . . | C5 . . . . . G4 . . . E4 . . . . .", ""])

	_add(song, "Charge 1", ["D5 . . F5 . . A5 . . . G5 . F5 . E5 . | F5 . . D5 . . A#4 . . . D5 . F5 . . .",
		_dm_bb(), _drive("D2", "A#1"), BEAT + BEAT, "", ""])
	_add(song, "Charge 2", ["A5 . . F5 . . C5 . . . F5 . A5 . . . | G5 . . E5 . . C5 . . . E5 . G5 . E5 .",
		_f_c(), _drive("F2", "C2"), BEAT + FILL, "", ""])

	_add(song, "Core 1", ["", SONGS._arp("D4", "037", 32), SONGS._pump("D2", "D3", 32), PULSE + BEAT,
		"D5 . . D5 . . D5 . D#5 . . D#5 . . D5 . | D5 . . D5 . . D5 . F5 . . F5 . . E5 .", "D3" + " .".repeat(31)])
	_add(song, "Core 2", ["", SONGS._arp("D#4", "047", 16) + SONGS._arp("A3", "047", 16), SONGS._pump("D#2", "D#3", 16) + SONGS._pump("A1", "A2", 16), BEAT + FILL,
		"G5 . . G5 . . G5 . A#5 . . A#5 . . G5 . | A5 . . A5 . . A5 . C#6 . . C#6 . . E6 .", rest + "A3" + " .".repeat(15)])

	_add(song, "Storm 1", ["D5 . D5 F5 . D5 A5 . . G5 . F5 E5 . F5 . | D5 . D5 F5 . D5 A#5 . . A5 . F5 G5 . A5 .",
		_dm_bb(), SONGS._pump("D2", "D3", 16) + SONGS._pump("A#1", "A#2", 16), RUSH + RUSH, "", "D3" + " .".repeat(31)])
	_add(song, "Storm 2", ["G5 . G5 A#5 . G5 D6 . . C6 . A#5 A5 . G5 . | A5 . A5 C#6 . A5 E6 . . D6 . C#6 A5 . E5 .",
		SONGS._arp("G4", "037", 16) + SONGS._arp("A4", "047", 16), SONGS._pump("G1", "G2", 16) + SONGS._pump("A1", "A2", 16), RUSH + FILL, "", ""])
	_add(song, "Storm 3", ["A5 . . . C6 . A5 . F5 . . . A5 . C6 . | G5 . . . E5 . G5 . C6 . . . G5 . E5 .",
		_f_c(), SONGS._pump("F1", "F2", 16) + SONGS._pump("C2", "C3", 16), RUSH + RUSH, "A4 . . . . . . . C5 . . . . . . . | G4 . . . . . . . E5 . . . . . . .", ""])
	_add(song, "Storm 4", ["D6 . . . A#5 . D6 . F6 . . . D6 . A#5 . | C#6 . . . A5 . C#6 . E6 . D6 . C#6 . A5 .",
		SONGS._arp("A#4", "047", 16) + SONGS._arp("A4", "047", 16), SONGS._pump("A#1", "A#2", 16) + SONGS._pump("A1", "A2", 16), RUSH + FILL, "", rest + "A3" + " .".repeat(15)])

	_add(song, "Restored", ["D5 . F#5 . A5 . D6 . . . A5 . D6 . F#6 . | G6 . F#6 . D6 . A5 . D6 . . . . . == .",
		SONGS._arp("D4", "047", 16) + SONGS._arp("G4", "047", 8) + SONGS._arp("D4", "047", 8), _drive("D2", "G1"), BEAT + FILL,
		"D5 . . . F#5 . . . A5 . . . D6 . . . | . . . . . . . . . . . . . . . .", "D4" + " .".repeat(31)])
	_add(song, "Blackout", ["A5 . . G5 . . F5 . . E5 . . D5 . . . | . . . . . . . . . . . . == . . .",
		"D4:037" + " :037".repeat(15) + " == . . . . . . . . . . . . . . .", "D3 . . . C3 . . . A#2 . . . A2 . . . | D2 . . . . . . . . . . . == . . .",
		"K . . . K . . . K . . . K . . . | K . . . . . . . . . . . . . . .", "", rest + "D2" + " .".repeat(15)])
	song["sections"] = [
		{"name": "standby", "order": [0, 1], "next": "standby"},
		{"name": "charge", "order": [2, 3], "next": "charge"},
		{"name": "core", "order": [4, 5], "next": "core"},
		{"name": "storm", "order": [6, 7, 8, 9], "next": "storm"},
		{"name": "restored", "order": [10], "next": "standby"},
		{"name": "blackout", "order": [11], "next": ""},
	]
	return song


## Lanes: lead, chords, bass, drums, bell, thunder. "" is a silent one.
static func _add(song: Dictionary, name: String, lanes: Array) -> void:
	var instruments := [0, 1, 2, 3, 7, 8]
	var full := []
	for i in lanes.size():
		full.append([instruments[i], lanes[i] if lanes[i] != "" else SONGS._rest(32)])
	SONGS._add(song, name, full)
	# The storm has a rougher lead.
	if name.begins_with("Storm"):
		for row in song["patterns"][-1]["cells"]:
			if row[0][0] > 0:
				row[0][1] = 6


static func _dm_bb() -> String:
	return SONGS._arp("D4", "037", 16) + SONGS._arp("A#3", "047", 16)


static func _f_c() -> String:
	return SONGS._arp("F4", "047", 16) + SONGS._arp("C4", "047", 16)


static func _held(a: String, b: String) -> String:
	return "%s%s %s%s" % [a, " .".repeat(15), b, " .".repeat(15)]


static func _drive(a: String, b: String) -> String:
	return SONGS._oct_bass(a) + SONGS._oct_bass(b)
