extends RefCounted
## The "Static Hive" soundtrack, built on Daniel's TrackerStudio song
## "driving beats 1" (driving_beats_1.gwsong, kept next to this file).
##
## His three patterns, eight instruments, tempo and channel layout stay exactly
## as he wrote them, as patterns 0 to 2 and channels 1 to 4. Everything new is
## built from them: channel 5 (hats and percussion), channel 6 (arps and second
## melody), and the intro, transitions, second stage, boss, final phase, win and
## lose sections. The key is his, too: G with the half step up to G# (phrygian).
##
## Lanes are written as "row=note" pairs, with the token notation of
## BuiltinSongs ("16=A#5:444", "2===" is a note off).

const SOURCE := "res://teasers/static_hive/driving_beats_1.gwsong"
const SONG_ID := "teaser-static-hive-song"
const ROWS := 32
const CHANNELS := 6
## Channels: his four, and the two new ones.
enum { BASS, KICK, PAD, LEAD, PERC, ARP }
## Instruments 0 to 7 are his. These are new.
enum { I_LEAD, I_HARMONY, I_BASS, I_KICK, I_SNARE, I_HAT, I_SAW, I_PAD,
	I_STAB, I_ARP, I_HERO, I_GROWL, I_SIREN, I_CRASH, I_OPEN, I_DROP }

## The rhythm of his lead line. The new melodies use it as well.
const PULSE := [0, 6, 12, 16, 20, 26]

const HATS := "2=H 6=H 10=H 14=H 18=H 22=H 26=H 30=H"
const FAST_HATS := "0=H 1=H 2=O 4=H 5=H 6=O 8=H 9=H 10=O 12=H 13=H 14=O 16=H 17=H 18=O 20=H 21=H 22=O 24=H 25=H 26=O 28=H 29=H 30=O"
const BACKBEAT := "4=S 12=S 20=S 28=S"
const ROLL := "16=S 20=S 22=S 24=S 26=S 28=S 29=S 30=S 31=S"

var _song: Dictionary


static func build() -> Dictionary:
	return new()._build()


func _build() -> Dictionary:
	var errors := PackedStringArray()
	_song = SongLibrary.read_file(SOURCE, errors)
	assert(errors.is_empty(), "\n".join(errors))
	_song["song_id"] = SONG_ID
	_song["title"] = "Static Hive"
	_song["author"] = "DanVibesTTV"
	_song["channels"] = CHANNELS
	for p in _song["patterns"]:
		for row in p["cells"]:
			while row.size() < CHANNELS:
				row.append(SongFormat.empty_cell())
	_song["instruments"].append_array([
		{"name": "Stab", "wave": "pulse12", "vol": 0.15, "decay": 6.0},
		{"name": "Arp", "wave": "pulse25", "vol": 0.09, "decay": 9.0},
		{"name": "Hero lead", "wave": "square", "vol": 0.16, "decay": 1.2},
		{"name": "Growl bass", "wave": "saw", "vol": 0.30, "decay": 5.0},
		{"name": "Siren", "wave": "pulse12", "vol": 0.13, "decay": 0.0},
		{"name": "Crash", "wave": "noise", "vol": 0.20, "decay": 4.0},
		{"name": "Open hat", "wave": "hihat", "vol": 0.11, "decay": 16.0},
		{"name": "Drop", "wave": "sine", "vol": 0.42, "decay": 1.5},
	])
	_intro()
	_stage()
	_bridge()
	_overdrive()
	_boss()
	_endings()
	return _song


# --- Sections ----------------------------------------------------------------------

func _intro() -> void:
	# Only his pad pulse at first, then his Pattern 1, then a roll into the stage.
	var a := _from(0, "Intro: pulse", {BASS: "", KICK: "", ARP: "0=G1:201", PERC: "8=H 16=H 24=H 28=H 30=H"})
	_inst(a, ARP, I_DROP)
	var c := _from(0, "Intro: build", {PERC: HATS, LEAD: _pulse("G3 G#3 G3 G#3 G3 G#3")})
	_lane(c, PAD, ROLL, I_SNARE)
	_lane(c, ARP, _slide("G4", "103", 16, 16), I_SIREN)
	_section("intro", [a, 0, c], "stage")


func _stage() -> void:
	# Opens with his Pattern 2-1 as it is; then the new channels join in.
	var hats := _from(1, "Stage: hats", {PERC: HATS})
	var high := _from(2, "Stage: high", {PERC: HATS})
	_lane(high, ARP, "0=G5 3=G#5 6=G5 8=D5 11=G5 14=G#5 16=G5 19=G#5 22=A#5 24=G5 27=G#5 30=F5", I_ARP)
	# The bass moves under his pad for the first time.
	var climb := _from(1, "Stage: climb", {PERC: HATS, LEAD: _pulse("G3 A#3 G3 F3 G#3 A3")})
	_bass(climb, ["D#2", "D#2", "F1", "F1"])
	_lane(climb, ARP, _chords(["D#5 G5 A#5", "D#5 G5 A#5", "F5 A5 C6", "F5 A5 C6"]), I_ARP)
	var turn := _from(2, "Stage: turn", {PERC: HATS, LEAD: _pulse("G#4 C5 G#4 G4 A#4 D4")})
	_bass(turn, ["G#1", "G#1", "G1", "G1"])
	_lane(turn, ARP, _chords(["G#4 C5 D#5", "G#4 C5 D#5", "G4 A#4 D5", "G4 A#4 D5"]), I_ARP)
	_lane(turn, KICK, "0=K 4=K 8=K 12=K 16=K 20=K 24=K 26=S 28=K 29=S 30=S 31=S", I_KICK)
	_section("stage", [1, hats, 2, high, climb, turn], "stage")


func _bridge() -> void:
	# The beat stops after a crash, then a rising siren and a roll bring it back.
	var fall := _blank("Bridge: fall")
	_lane(fall, KICK, "0=K", I_KICK)
	_lane(fall, PERC, "0=X 20=H 24=H 28=H", I_CRASH)
	_lane(fall, BASS, "0=G2:203 1=:203 2=:203 3=:203 4=:203 5=:203 6=:203 7=:203 8===", I_DROP)
	_lane(fall, PAD, "0=G4 7=== 12=G4 15=== 16=G#4 23=== 28=G#4 31===", I_PAD)
	_lane(fall, ARP, _chords(["G5 D#5 C5", "G5 D5 A#4", "G#5 D#5 C5", "G#5 F5 C5"]), I_ARP)
	var rise := _blank("Bridge: rise")
	_lane(rise, KICK, "0=K 4=K 8=K 12=K 16=K 18=K 20=K 22=K 24=K 26=K 28=K", I_KICK)
	_lane(rise, PAD, "8=S 12=S 16=S 18=S 20=S 22=S 24=S 25=S 26=S 27=S 28=S 29=S 30=S", I_SNARE)
	_lane(rise, PERC, HATS, I_HAT)
	_lane(rise, ARP, _slide("G4", "102", 0, 30) + " 30===", I_SIREN)
	_lane(rise, LEAD, _pulse("G3 G#3 G3 G#3 A#3 C4"), I_LEAD)
	_section("bridge", [fall, rise], "overdrive")


func _overdrive() -> void:
	# Stage two: his kick and offbeat bass, a growl bass on top, and the hero lead.
	var tunes := {
		"Overdrive: A": ["G5 G#5 G5 A#5 G#5 F5", ["G1", "G1", "G1", "G1"], ["G4 A#4 D5", "G4 A#4 D5", "G4 A#4 D5", "G4 A#4 D5"]],
		"Overdrive: B": ["G5 C6 A#5 G#5 G5 D#5", ["G#1", "G#1", "G1", "G1"], ["G#4 C5 D#5", "G#4 C5 D#5", "G4 A#4 D5", "G4 A#4 D5"]],
		"Overdrive: C": ["D#6 D6 C6 A#5 G#5 C6", ["D#2", "D#2", "F1", "F1"], ["G4 A#4 D#5", "G4 A#4 D#5", "A4 C5 F5", "A4 C5 F5"]],
		"Overdrive: D": ["G#5 A#5 C6 D6 C6 G#5", ["G#1", "G#1", "G1", "G1"], ["G#4 C5 D#5", "G#4 C5 D#5", "B4 D5 G5", "B4 D5 G5"]],
	}
	var order := []
	for name in tunes:
		var t: Array = tunes[name]
		var p := _from(2, name, {PERC: FAST_HATS})
		_gallop(p, t[1])
		_lane(p, LEAD, _pulse(t[0]), I_HERO)
		_lane(p, ARP, _chords(t[2]), I_ARP)
		if name.ends_with("D"):
			_lane(p, KICK, "0=K 4=K 8=K 12=K 16=K 20=K 22=S 24=K 26=S 28=S 29=S 30=S 31=S", I_KICK)
		order.append(p)
	# Between the tunes, his Pattern 2-2 comes back with the fast hats.
	var home := _from(2, "Overdrive: home", {PERC: FAST_HATS})
	_lane(home, ARP, _chords(["G4 A#4 D5", "G4 A#4 D5", "G4 G#4 D5", "G4 A#4 F5"]), I_ARP)
	_section("overdrive", [order[0], order[1], order[0], order[3], order[2], order[3], home], "overdrive")


func _boss() -> void:
	# Transition: two sirens over a slow kick, then a stop right before the drop.
	var alarm := _blank("Warning: siren")
	_lane(alarm, ARP, _slide("G4", "103", 0, 8) + " " + _slide("G4", "103", 8, 8) + " " + _slide("G#4", "103", 16, 8) + " " + _slide("G#4", "103", 24, 8), I_SIREN)
	_lane(alarm, KICK, "0=K 8=K 16=K 24=K", I_KICK)
	_lane(alarm, PERC, "0=X 16=X", I_CRASH)
	_lane(alarm, BASS, "0=G1 6=== 8=G1 14=== 16=G#1 22=== 24=G#1 30===", I_GROWL)
	var stop := _blank("Warning: stop")
	_lane(stop, KICK, "0=K 4=K 8=K 12=K 16=K 18=K 20=K 22=K", I_KICK)
	_lane(stop, PAD, "8=S 12=S 16=S 18=S 20=S 21=S 22=S 23=S 24=S 25=S 26=S", I_SNARE)
	_lane(stop, LEAD, "0=G3 3=G#3 6=G3 8=G4 11=G#4 14=G4 16=G5 18=G#5 20=G5 22=G#5 24=G5 25=G#5 26=G5", I_HERO)
	_lane(stop, BASS, "0=G1 2=G1 4=G1 6=G1 8=G1 10=G1 12=G1 14=G1 16=G#1 18=G#1 20=G#1 22=G#1 24=G#1 26===", I_GROWL)
	_lane(stop, ARP, "28=G2:208 29=:208 30=:208 31=:208", I_DROP)

	var boss := []
	var lines := [
		["Boss: A", "G5 G#5 G5 G#5 G5 F5", ["G1", "G1", "G1", "G#1"], ["G4 G#4 D5", "G4 G#4 D5", "G4 G#4 D5", "G#4 C5 D#5"]],
		["Boss: B", "A#5 G#5 G5 D#6 D6 G#5", ["G#1", "G#1", "D#2", "F1"], ["G#4 C5 D#5", "G#4 C5 D#5", "G4 A#4 D#5", "F4 G#4 C5"]],
		["Boss: C", "G5 C6 D#6 D6 C6 G#5", ["C2", "C2", "G#1", "F1"], ["G4 C5 D#5", "G4 C5 D#5", "G#4 C5 D#5", "F4 G#4 C5"]],
	]
	for l in lines:
		var p := _blank(l[0])
		_lane(p, KICK, "0=K 4=K 7=K 8=K 12=K 16=K 20=K 23=K 24=K 28=K 30=K", I_KICK)
		_lane(p, PAD, BACKBEAT, I_SNARE)
		_gallop(p, l[2])
		_lane(p, LEAD, _pulse(l[1]), I_HERO)
		_lane(p, ARP, _chords(l[3]), I_STAB)
		_lane(p, PERC, FAST_HATS, I_HAT)
		boss.append(p)
	_lane(boss[2], PAD, "4=S 12=S 20=S 24=S 26=S 28=S 29=S 30=S 31=S", I_SNARE)
	_section("warning", [alarm, stop], "boss")
	_section("boss", [boss[0], boss[1], boss[0], boss[2]], "boss")

	# Final phase: a short break, then the boss loop with a double-time beat and
	# the melody an octave up.
	var snap := _blank("Rage: break")
	_lane(snap, PERC, "0=X 8=X 16=X", I_CRASH)
	_lane(snap, KICK, "0=K 8=K 16=K 20=K 24=K 26=K 28=K 30=K", I_KICK)
	_lane(snap, PAD, "16=S 18=S 20=S 22=S 24=S 25=S 26=S 27=S 28=S 29=S 30=S 31=S", I_SNARE)
	_lane(snap, ARP, _slide("G4", "104", 0, 32), I_SIREN)
	_lane(snap, LEAD, "0=G5 2=G#5 4=G5 8=G#5 10=G5 12=G#5 16=G5 17=G#5 18=G5 19=G#5 20=G5 21=G#5 22=G5 23=G#5", I_STAB)
	var rage := []
	for l in lines:
		var p := _blank(String(l[0]).replace("Boss", "Rage"))
		_lane(p, KICK, "0=K 2=K 6=K 8=K 10=K 14=K 16=K 18=K 22=K 24=K 26=K 30=K", I_KICK)
		_lane(p, PAD, "4=S 12=S 15=S 20=S 28=S 31=S", I_SNARE)
		_gallop(p, l[2])
		_lane(p, LEAD, _pulse(l[1], 12), I_HERO)
		_lane(p, ARP, _chords(l[3], 12), I_STAB)
		_lane(p, PERC, FAST_HATS, I_HAT)
		rage.append(p)
	_section("rage", [snap], "rage loop")
	_section("rage loop", [rage[0], rage[1], rage[0], rage[2]], "rage loop")


func _endings() -> void:
	# Win: his lead line climbs out of the dark key into G major.
	var win := _blank("Win: climb")
	_lane(win, PERC, "0=X 16=X", I_CRASH)
	_lane(win, KICK, "0=K 4=K 8=K 12=K 16=K 20=K 24=K 28=K", I_KICK)
	_lane(win, PAD, "4=S 12=S 20=S 24=S 28=S 30=S 31=S", I_SNARE)
	_bass(win, ["D#2", "D#2", "F1", "F1"])
	_lane(win, LEAD, _pulse("G5 A#5 D#6 F5 A5 C6"), I_HERO)
	_lane(win, ARP, _chords(["D#5 G5 A#5", "D#5 G5 A#5", "F5 A5 C6", "F5 A5 C6"]), I_ARP)
	var out := _blank("Win: home")
	_lane(out, PERC, "0=X", I_CRASH)
	_lane(out, KICK, "0=K 6=K 12=K 16=K", I_KICK)
	_lane(out, BASS, "0=G1 6=G1 12=G1 16=G1 28===", I_BASS)
	_lane(out, PAD, "0=G4 28===", I_PAD)
	_lane(out, LEAD, "0=B5 6=D6 12=B5 16=G6:442 17=:442 18=:442 19=:442 20=:442 21=:442 22=:442 23=:442 26===", I_HERO)
	_lane(out, ARP, _chords(["G5 B5 D6", "G5 B5 D6", "G5 B5 D6", ""]) + " 24=G5", I_ARP)
	_section("win", [win, out], "")

	# Lose: the pulse slows down and the last note falls.
	var lose := _blank("Lose")
	_lane(lose, PERC, "0=X", I_CRASH)
	_lane(lose, KICK, "0=K 6=K 14=K 24=K", I_KICK)
	_lane(lose, PAD, "0=G4 4=== 6=G4 11=== 14=F4 21=== 24=D#4 31===", I_PAD)
	_lane(lose, LEAD, "0=G4 6=G#4 14=F4 24=D#4", I_HERO)
	_lane(lose, BASS, "0=G1 5=== 6=G#1 12=== 14=F1 22=== 24=D#2 31===", I_BASS)
	var fall := _blank("Lose: fall")
	_lane(fall, LEAD, _slide("D4", "202", 0, 16) + " 16===", I_HERO)
	_lane(fall, BASS, _slide("G2", "202", 0, 14) + " 14===", I_DROP)
	_lane(fall, KICK, "0=K", I_KICK)
	_section("lose", [lose, fall], "")


# --- Pattern helpers ----------------------------------------------------------------

func _section(name: String, order: Array, next: String) -> void:
	if name == "intro":
		_song["sections"] = []
	_song["sections"].append({"name": name, "order": order, "next": next})


func _blank(name: String) -> int:
	_song["patterns"].append(SongFormat.new_pattern(_song, name))
	return _song["patterns"].size() - 1


## A copy of pattern [param base], with some channels rewritten: {channel: lane}.
func _from(base: int, name: String, lanes: Dictionary) -> int:
	var p: Dictionary = _song["patterns"][base].duplicate(true)
	p["name"] = name
	_song["patterns"].append(p)
	var index: int = _song["patterns"].size() - 1
	for c in lanes:
		_lane(index, c, lanes[c], {LEAD: I_LEAD, PERC: I_HAT, PAD: I_PAD}.get(c, I_BASS))
	return index


## Replaces one channel of a pattern with a lane of "row=token" pairs.
func _lane(pattern: int, channel: int, lane: String, instrument: int) -> void:
	var cells: Array = _song["patterns"][pattern]["cells"]
	for r in ROWS:
		cells[r][channel] = SongFormat.empty_cell()
	for pair in lane.split(" ", false):
		var at := pair.find("=")
		var token := pair.substr(at + 1)
		var cell: Array
		match token:
			"K": cell = [SongFormat.parse_note("G1"), I_KICK, "", 0]
			"S": cell = [SongFormat.parse_note("G5"), I_SNARE, "", 0]
			"H": cell = [84, I_HAT, "", 0]
			"O": cell = [86, I_OPEN, "", 0]
			"X": cell = [72, I_CRASH, "", 0]
			_: cell = BuiltinSongs._cell(token, instrument)
		cells[int(pair.left(at))][channel] = cell


func _inst(pattern: int, channel: int, instrument: int) -> void:
	for row in _song["patterns"][pattern]["cells"]:
		if row[channel][0] > 0:
			row[channel][1] = instrument


## His offbeat bass, with one note per eight rows.
func _bass(pattern: int, notes: Array) -> void:
	var lane := ""
	for beat in 8:
		lane += " %d=== %d=%s" % [beat * 4, beat * 4 + 2, notes[beat / 2]]
	_lane(pattern, BASS, lane, I_BASS)


## Galloping growl bass: off, two sixteenths, one more, on every beat.
func _gallop(pattern: int, notes: Array) -> void:
	var lane := ""
	for beat in 8:
		var n: String = notes[beat / 2]
		lane += " %d=%s %d=%s %d=%s" % [beat * 4, n, beat * 4 + 2, n, beat * 4 + 3, n]
	_lane(pattern, BASS, lane, I_GROWL)


## Six notes on the rhythm of his lead line, moved up by [param up] semitones.
func _pulse(notes: String, up: int = 0) -> String:
	var lane := ""
	var list := notes.split(" ")
	for i in PULSE.size():
		lane += " %d=%s" % [PULSE[i], _up(list[i], up)]
	return lane


## Broken chords in sixteenths, one chord per eight rows.
func _chords(chords: Array, up: int = 0) -> String:
	var lane := ""
	for i in chords.size():
		var notes: PackedStringArray = chords[i].split(" ", false)
		for k in 8 if not notes.is_empty() else 0:
			lane += " %d=%s" % [i * 8 + k, _up(notes[[0, 1, 2, 1, 0, 2, 1, 2][k]], up)]
	return lane


static func _up(note: String, semitones: int) -> String:
	return SongFormat.note_name(SongFormat.parse_note(note) + semitones).replace("-", "")


## One note that slides for [param rows] rows. [param fx] is the effect, like "103".
static func _slide(note: String, fx: String, from: int, rows: int) -> String:
	var lane := "%d=%s:%s" % [from, note, fx]
	for r in range(from + 1, mini(from + rows, ROWS)):
		lane += " %d=:%s" % [r, fx]
	return lane
