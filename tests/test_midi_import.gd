extends RefCounted
## MIDI import tests. run_tests.gd runs every test_* method here with its own
## check() and the scene tree root. The MIDI files are built in code.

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


# --- A tiny MIDI writer --------------------------------------------------------------

static func _varlen(v: int) -> PackedByteArray:
	var out := PackedByteArray([v & 0x7F])
	v >>= 7
	while v > 0:
		out.insert(0, (v & 0x7F) | 0x80)
		v >>= 7
	return out


static func _chunk(tag: String, body: PackedByteArray) -> PackedByteArray:
	var out := tag.to_ascii_buffer()
	var n := body.size()
	out.append_array(PackedByteArray([n >> 24, (n >> 16) & 0xFF, (n >> 8) & 0xFF, n & 0xFF]))
	out.append_array(body)
	return out


## events: [[delta ticks, bytes...], ...]; end of track is added.
static func _track(events: Array) -> PackedByteArray:
	var body := PackedByteArray()
	for e in events:
		body.append_array(_varlen(e[0]))
		body.append_array(PackedByteArray(e.slice(1)))
	body.append_array(PackedByteArray([0, 0xFF, 0x2F, 0]))
	return _chunk("MTrk", body)


static func _name(text: String) -> Array:
	var bytes := text.to_ascii_buffer()
	var e := [0, 0xFF, 0x03, bytes.size()]
	for b in bytes:
		e.append(b)
	return e


## 96 ticks per beat, 150 BPM. Track 1: a melody with a chord and running
## status. Track 2: drums on MIDI channel 10.
static func sample_midi() -> PackedByteArray:
	var header := _chunk("MThd", PackedByteArray([0, 1, 0, 3, 0, 96]))
	var tempo := _track([_name("Conductor"), [0, 0xFF, 0x51, 3, 0x06, 0x1A, 0x80]])  # 400000 us = 150 BPM
	var lead := _track([
		_name("Lead"),
		[0, 0x90, 60, 100], [48, 0x80, 60, 0],          # C4, half a beat
		[48, 0x90, 64, 80], [0, 67, 90],                 # chord E4+G4 (running status) at beat 1
		[96, 64, 0], [0, 67, 0],                         # both off at beat 2 (velocity 0 = off)
		[96, 0x90, 72, 127], [24, 0x80, 72, 0],          # C5 at beat 3, a sixteenth long
	])
	var drums := _track([
		_name("Drums"),
		[0, 0x99, 36, 100], [24, 0x89, 36, 0],           # kick
		[72, 0x99, 38, 100], [24, 0x89, 38, 0],          # snare at beat 1
		[0, 0x99, 75, 100], [24, 0x89, 75, 0],           # claves: not a drum the tracker has
	])
	var out := header
	out.append_array(tempo)
	out.append_array(lead)
	out.append_array(drums)
	return out


# --- Tests ---------------------------------------------------------------------------

func test_reads_tracks_and_tempo() -> void:
	var m := MidiFile.parse(sample_midi())
	check.call(m.ok(), "parses: %s" % ", ".join(m.errors))
	check.call(m.ppq == 96 and is_equal_approx(m.bpm, 150.0), "96 ppq, 150 BPM (%s)" % m.bpm)
	check.call(m.tracks.size() == 2, "conductor track without notes is left out (%d)" % m.tracks.size())
	var lead: Dictionary = m.tracks[0]
	check.call(lead["name"] == "Lead" and lead["notes"].size() == 4, "lead has 4 notes")
	check.call(lead["notes"][1]["note"] == 67 and lead["notes"][1]["length"] == 96, "running status and velocity-0 note-off")
	check.call(m.is_drum_track(1) and not m.is_drum_track(0), "channel 10 is drums")
	check.call(m.track_label(0).begins_with("Lead  (4 notes, C-4 to C-5"), "label: %s" % m.track_label(0))


func test_format_0_splits_channels() -> void:
	var header := _chunk("MThd", PackedByteArray([0, 0, 0, 1, 0, 96]))
	var one := _track([[0, 0x90, 60, 90], [0, 0x99, 36, 90], [48, 0x80, 60, 0], [0, 0x89, 36, 0]])
	var bytes := header
	bytes.append_array(one)
	var m := MidiFile.parse(bytes)
	check.call(m.ok() and m.format == 0 and m.tracks.size() == 2, "one track per MIDI channel (%d)" % m.tracks.size())
	check.call(m.tracks[1]["name"] == "Channel 10" and m.is_drum_track(1), "drum part on its own")


func test_rejects_other_files() -> void:
	check.call(not MidiFile.parse("hello world, not midi".to_ascii_buffer()).ok(), "not a MIDI file")
	var smpte := _chunk("MThd", PackedByteArray([0, 0, 0, 1, 0xE7, 0x28]))
	check.call(MidiFile.parse(smpte).errors[0].contains("SMPTE"), "SMPTE timing refused")


func test_melody_to_rows() -> void:
	var m := MidiFile.parse(sample_midi())
	var song := SongFormat.new_song()  # speed 6: 4 rows per beat
	var high := MidiImport.track_to_rows(m, 0, song, {"instrument": 1})
	var rows: Array = high["rows"]
	check.call(rows[0] == [60, 1, "", 0], "C4 on row 0 with the chosen instrument")
	check.call(rows[2] == [-1, 0, "", 0], "note-off where C4 ends")
	check.call(rows[4][0] == 67 and high["dropped"] == 1, "chord keeps the highest note (G4)")
	check.call(rows[8] == [-1, 0, "", 0] and rows[6] == null, "chord stops at beat 2, nothing in between")
	check.call(rows[12][0] == 72 and rows[13] == [-1, 0, "", 0], "C5 on beat 3, off a row later")
	var low := MidiImport.track_to_rows(m, 0, song, {"keep": "lowest", "transpose": -12, "velocity": true})
	check.call(low["rows"][4][0] == 52, "lowest note, an octave down (E3)")
	check.call(low["rows"][0][2] == "volume" and low["rows"][0][3] == 50, "velocity 100 becomes volume 50 of 64")
	check.call(low["rows"][12][3] == 64, "velocity 127 becomes full volume")


func test_drums_use_drum_instruments() -> void:
	var m := MidiFile.parse(sample_midi())
	var song := SongFormat.prepare(BuiltinSongs.neon_run()).document  # Kick 3, Snare 4, Hi-hat 5
	var r := MidiImport.track_to_rows(m, 1, song, {"instrument": 0})
	check.call(r["rows"][0] == [36, 3, "", 0], "kick on the kick instrument")
	check.call(r["rows"][4] == [60, 4, "", 0], "snare on the snare instrument")
	check.call(r["dropped"] == 1, "claves left out")


func test_write_fills_patterns_and_adds_new_ones() -> void:
	var song := SongFormat.new_song()
	song["patterns"][0]["cells"][0][1] = [50, 0, "", 0]
	var rows := []
	rows.resize(70)
	rows[0] = [60, 0, "", 0]
	rows[33] = [62, 0, "", 0]
	rows[69] = [64, 0, "", 0]
	var res := MidiImport.write(song, rows, 2, 0)
	check.call(res["first"] == 0 and res["last"] == 2 and res["created"] == 2, "3 patterns, 2 new (%s)" % res)
	check.call(song["patterns"][1]["cells"][1][2][0] == 62 and song["patterns"][2]["cells"][5][2][0] == 64, "notes land in later patterns")
	check.call(song["patterns"][0]["cells"][0][1][0] == 50, "other channels untouched")
	check.call(SongFormat.validate(song).is_empty(), "song stays valid: %s" % ", ".join(SongFormat.validate(song)))


func test_write_follows_each_patterns_length() -> void:
	var song := SongFormat.new_song()
	song["patterns"] = [SongFormat.new_pattern(song, "Long", 64), SongFormat.new_pattern(song, "Short", 32)]
	var rows := []
	rows.resize(97)
	rows[64] = [60, 0, "", 0]
	rows[96] = [62, 0, "", 0]
	var res := MidiImport.write(song, rows, 0, 0)
	check.call(res["last"] == 2 and res["created"] == 1, "one new pattern after 64 + 32 rows (%s)" % res)
	check.call(song["patterns"][1]["cells"][0][0][0] == 60 and song["patterns"][2]["cells"][0][0][0] == 62, "notes follow the lengths")
	check.call(SongFormat.pattern_rows(song, 2) == 64, "new patterns are as long as the first one")


func test_editor_import_dialog() -> void:
	var editor: Control = load("res://studios/tracker/editor/tracker_editor.gd").new()
	root.add_child(editor)
	await root.get_tree().process_frame
	editor._grid.cursor_ch = 1
	editor._open_midi(sample_midi(), "sample.mid")
	check.call(editor._midi_dialog.visible, "dialog shown")
	check.call(editor._midi_picks["channel"].selected == 1, "channel defaults to the cursor's")
	var before: int = editor.song["patterns"].size()
	editor._midi_picks["tempo"].button_pressed = true
	editor._apply_midi()
	check.call(editor.song["bpm"] == 150, "tempo taken from the file")
	check.call(editor.song["patterns"][0]["cells"][0][1][0] == 60, "lead written into channel 2")
	check.call(editor.song["patterns"].size() == before, "short track fits, no new patterns")
	check.call(editor._status.text.begins_with("Imported \"Lead\" into channel 2"), "status: %s" % editor._status.text)
	editor._undo_step(editor._undo, editor._redo, "undo")
	check.call(editor.song["patterns"][0]["cells"][0][1][0] != 60 or editor.song["bpm"] != 150, "undo restores the song")
	editor.queue_free()
