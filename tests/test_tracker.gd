extends RefCounted
## TrackerStudio and game-music tests. run_tests.gd runs every test_* method
## here with its own check() and the scene tree root.

var check: Callable
var root: Node


func run(p_check: Callable, p_root: Node, set_current: Callable) -> void:
	check = p_check
	root = p_root
	for m in get_method_list():
		var name: String = m["name"]
		if name.begins_with("test_"):
			set_current.call(name)
			call(name)


func _song() -> Dictionary:
	return SongFormat.prepare(BuiltinSongs.neon_run()).document


# --- Song format -----------------------------------------------------------------

func test_builtin_songs_are_valid_and_survive_json() -> void:
	for s in BuiltinSongs.all():
		var r := SongFormat.prepare(JSON.parse_string(SongLibrary.to_text(s)))
		check.call(r.ok(), "%s valid after a JSON round trip: %s" % [s["title"], ", ".join(r.errors)])
		check.call(typeof(r.document["patterns"][0]["cells"][0][0][0]) == TYPE_INT, "%s notes are ints again" % s["title"])
	var neon := _song()
	check.call(SongFormat.section_names(neon) == ["intro", "loop", "boss", "victory"], "Neon Run sections")
	check.call(neon["channels"] == 4, "four channels")


func test_full_tracks_are_ready_to_use() -> void:
	check.call(BuiltinSongs.all().size() == 5, "listed with the pre-made songs")
	for id in BuiltinSongs.TRACK_PATHS:
		var s := BuiltinSongs.track(id)
		check.call(s.get("song_id", "") == id, "%s loads under its own id" % id)
		if s.is_empty():
			continue
		check.call(s["author"] == "DanVibes" and s["channels"] == 8, "%s: credited, on 8 channels" % id)
		check.call(BuiltinSongs.by_id(id) == s, "%s: found by its id" % id)
		var rows := 0
		for i in s["sections"].size():
			var last: bool = i == s["sections"].size() - 1
			check.call(s["sections"][i]["next"] == ("" if last else s["sections"][i + 1]["name"]), "%s: section %d leads on" % [id, i])
			for p in s["sections"][i]["order"]:
				rows += SongFormat.pattern_rows(s, p)
		check.call(rows * SongFormat.row_frames(s, SongRenderer.SAMPLE_HZ) <= SongRenderer.MAX_SECONDS * SongRenderer.SAMPLE_HZ, "%s: games can play it to the end" % id)
		var title: String = s["title"]
		s["title"] = "Changed"
		check.call(BuiltinSongs.track(id)["title"] == title, "%s: a copy, so edits stay out of the original" % id)


func test_note_names() -> void:
	check.call(SongFormat.note_name(60) == "C-4", "60 is C-4")
	check.call(SongFormat.note_name(61) == "C#4", "61 is C#4")
	check.call(SongFormat.note_name(-1) == "===", "note off")
	for n in [24, 37, 60, 69, 95, 108]:
		check.call(SongFormat.parse_note(SongFormat.note_name(n)) == n, "note %d round trips" % n)
	check.call(SongFormat.parse_note("A4") == 69 and SongFormat.parse_note("Db4") == 61, "short names parse")
	check.call(SongFormat.parse_note("X9") == 0, "garbage is not a note")


func test_song_validation_is_readable() -> void:
	var s := _song()
	s["sections"][1]["order"].append(99)
	check.call("\n".join(SongFormat.validate(s)).contains("pattern that does not exist"), "bad order reported")
	s = _song()
	s["sections"][0]["next"] = "nowhere"
	check.call("\n".join(SongFormat.validate(s)).contains("does not exist"), "bad next reported")
	s = _song()
	s["patterns"][0]["cells"][0][0] = [60, 15, "", 0]
	check.call("\n".join(SongFormat.validate(s)).contains("instrument 0F"), "missing instrument reported")
	s = _song()
	s["sections"][1]["name"] = "intro"
	check.call("\n".join(SongFormat.validate(s)).contains("Two sections"), "duplicate section names reported")
	var newer := _song()
	newer["format_version"] = SongFormat.CURRENT_VERSION + 1
	var r := SongFormat.prepare(newer)
	check.call(not r.ok() and r.errors[0].contains("newer version"), "newer song format refused")


# --- Synth -----------------------------------------------------------------------

func test_synth_rows_are_sample_accurate() -> void:
	var s := _song()
	var hz := 22050
	var spt := SongFormat.samples_per_tick(s["bpm"], hz)
	var synth := TrackerSynth.new(s, hz)
	synth.play_section("loop")
	var row_frames: int = spt * s["speed"]
	synth.render_pcm16(row_frames - 1)
	check.call(synth.row == 0, "still row 0 one frame before the row ends")
	synth.render_pcm16(2)
	check.call(synth.row == 1, "row 1 right after (got %d)" % synth.row)
	# Through the whole loop section and back to its start.
	synth.render_pcm16(SongFormat.section_frames(s, 1, hz) - row_frames)
	check.call(synth.current_section_name() == "loop" and synth.order_pos == 0 and synth.row == 0, "loop section loops")


func test_synth_follows_next_and_stops() -> void:
	var s := _song()
	var synth := TrackerSynth.new(s, 22050)
	synth.play_section("intro")
	synth.render_pcm16(SongFormat.section_frames(s, 0, 22050) + 10)
	check.call(synth.current_section_name() == "loop", "intro goes on to loop")
	synth.play_section("victory")
	synth.render_pcm16(SongFormat.section_frames(s, 3, 22050) + 10)
	check.call(synth.finished and not synth.playing, "victory stops at its end")


func test_synth_is_deterministic_and_makes_sound() -> void:
	var s := _song()
	var a := TrackerSynth.new(s, 22050)
	var b := TrackerSynth.new(s, 22050)
	a.play_section("boss")
	b.play_section("boss")
	var pa := a.render_pcm16(22050)
	check.call(pa == b.render_pcm16(22050), "same song renders the same bytes")
	var peak := 0
	for i in range(0, pa.size(), 2):
		peak = maxi(peak, absi(pa.decode_s16(i)))
	check.call(peak > 3000 and peak < 32767, "boss section is audible and not clipped (peak %d)" % peak)
	var idle := TrackerSynth.new(s, 22050)
	var silent := idle.render_stereo(512)
	check.call(silent[100] == Vector2.ZERO, "idle synth is silent")
	for wave in SongFormat.WAVES:
		var one := SongFormat.new_song()
		one["instruments"] = [{"name": "x", "wave": wave, "vol": 0.5, "decay": 0.0}]
		var t := TrackerSynth.new(one, 22050)
		t.preview_note(0, 60, 0)
		var out := t.render_stereo(2048)
		var loud := 0.0
		for v in out:
			loud = maxf(loud, absf(v.x))
		check.call(loud > 0.05, "%s makes sound (peak %.3f)" % [wave, loud])


func test_effects_change_the_sound() -> void:
	var plain := SongFormat.new_song()
	plain["patterns"][0]["cells"][0][0] = [60, 0, "", 0]
	var with_arp := plain.duplicate(true)
	for r in 4:
		with_arp["patterns"][0]["cells"][r][0][2] = "arp"
		with_arp["patterns"][0]["cells"][r][0][3] = 0x37
	var quiet := plain.duplicate(true)
	quiet["patterns"][0]["cells"][0][0] = [60, 0, "volume", 0x10]
	var renders := []
	for s in [plain, with_arp, quiet]:
		var t := TrackerSynth.new(s, 22050)
		t.play_pattern(0)
		renders.append(t.render_pcm16(8000))
	check.call(renders[0] != renders[1], "arpeggio changes the output")
	var peak := [0, 0]
	for k in 2:
		var buf: PackedByteArray = renders[0 if k == 0 else 2]
		for i in range(4000, buf.size(), 2):
			peak[k] = maxi(peak[k], absi(buf.decode_s16(i)))
	check.call(peak[1] < peak[0] / 2, "volume C10 is quieter (%d vs %d)" % [peak[1], peak[0]])


# --- Pre-rendered game music -------------------------------------------------------

func test_renderer_sets_loop_points() -> void:
	SongRenderer.clear_cache()
	var s := _song()
	var hz := SongRenderer.SAMPLE_HZ
	var streams := SongRenderer.render_all(s)
	var intro: AudioStreamWAV = streams["intro"]
	var intro_frames := SongFormat.section_frames(s, 0, hz)
	var loop_frames := SongFormat.section_frames(s, 1, hz)
	check.call(intro.loop_mode == AudioStreamWAV.LOOP_FORWARD, "intro chain loops")
	check.call(intro.loop_begin == intro_frames and intro.loop_end == intro_frames + loop_frames,
		"intro loops back to the start of loop (%d-%d)" % [intro.loop_begin, intro.loop_end])
	var boss: AudioStreamWAV = streams["boss"]
	check.call(boss.loop_begin == 0 and boss.loop_end == SongFormat.section_frames(s, 2, hz), "boss loops on itself")
	var victory: AudioStreamWAV = streams["victory"]
	check.call(victory.loop_mode == AudioStreamWAV.LOOP_DISABLED, "victory plays once")
	check.call(SongRenderer.render_all(s) == streams, "second render comes from the cache")


func test_music_player_follows_events() -> void:
	var mp := MusicPlayer.new()
	root.add_child(mp)
	check.call(mp.load_song(_song(), "intro").is_empty(), "song loads")
	mp.handle_event({"op": "section", "section": "boss"})
	check.call(mp.current_section == "" and mp.start_section == "boss", "before start, a switch picks the starting section")
	mp.start()
	check.call(mp.current_section == "boss", "starts with boss")
	mp.handle_event({"op": "section", "section": "nope"})
	check.call(mp.current_section == "boss", "unknown section ignored")
	mp.handle_event({"op": "stop"})
	check.call(mp.current_section == "", "stop")
	mp.free()


## Patterns of different lengths: 2 bars, then 4 bars.
func _mixed_song() -> Dictionary:
	var s := SongFormat.new_song("Mixed")
	s["bpm"] = 150
	s["patterns"].append(SongFormat.new_pattern(s, "Long", 64))
	for r in range(0, 32, 4):
		s["patterns"][0]["cells"][r][0] = [60 + r / 4, 0, "", 0]
	for r in range(0, 64, 4):
		s["patterns"][1]["cells"][r][0] = [48 + r / 4, 1, "", 0]
	s["sections"] = [
		{"name": "stage", "order": [0, 1], "next": "stage"},
		{"name": "boss", "order": [1], "next": "boss"},
		{"name": "win", "order": [0], "next": ""},
	]
	return s


func test_v1_song_upgrades_and_keeps_its_patterns() -> void:
	var old := _song()
	old["format_version"] = 1
	var r := SongFormat.prepare(old)
	check.call(r.ok() and r.from_version == 1, "v1 song prepares: %s" % ", ".join(r.errors))
	check.call(r.document["patterns"] == old["patterns"] and r.document["sections"] == old["sections"], "its music is unchanged")


func test_patterns_can_have_different_lengths() -> void:
	var s := _mixed_song()
	check.call(SongFormat.prepare(s).ok(), "2-bar and 4-bar patterns in one song are valid")
	var hz := 22050
	var row := SongFormat.row_frames(s, hz)
	check.call(SongFormat.section_frames(s, 0, hz) == 96 * row, "the section lasts 96 rows")
	var synth := TrackerSynth.new(s, hz)
	synth.play_section("stage")
	synth.render_pcm16(32 * row + 1)
	check.call(synth.pattern_index == 1 and synth.row == 0, "the long pattern starts after 32 rows")
	synth.render_pcm16(63 * row)
	check.call(synth.pattern_index == 1 and synth.row == 63, "it plays all 64 rows")
	synth.render_pcm16(row)
	check.call(synth.pattern_index == 0 and synth.row == 0, "then the section loops")
	s["patterns"][0]["cells"].resize(4)
	check.call(not SongFormat.validate(s).is_empty(), "a pattern that is too short is refused")


func test_changing_a_pattern_length_keeps_the_notes() -> void:
	var s := _mixed_song()
	var long_cells: Array = s["patterns"][1]["cells"].duplicate(true)
	var before := SongRenderer.render_section(s, 0).data
	var r := SongFormat.set_pattern_rows(s, 1, 32)
	check.call(r["error"] == "" and r["split"] == 2, "the second half becomes pattern 2 (%s)" % r)
	check.call(s["patterns"][1]["cells"] + s["patterns"][2]["cells"] == long_cells, "no note is lost")
	check.call(s["sections"][0]["order"] == [0, 1, 2] and s["sections"][1]["order"] == [1, 2], "sections play both halves")
	check.call(SongFormat.validate(s).is_empty() and SongRenderer.render_section(s, 0).data == before, "the song sounds the same")
	SongFormat.set_pattern_rows(s, 0, 64)
	check.call(SongFormat.pattern_rows(s, 0) == 64 and s["patterns"][0]["cells"][40][0] == SongFormat.empty_cell(), "a longer pattern gets empty rows")
	r = SongFormat.set_pattern_rows(s, 0, 32)
	check.call(r["split"] == -1 and s["patterns"].size() == 3, "an empty second half just goes away")
	while s["patterns"].size() < SongFormat.MAX_PATTERNS:
		s["patterns"].append(SongFormat.new_pattern(s, "x"))
	s["patterns"][5] = SongFormat.new_pattern(s, "Full", 64)
	s["patterns"][5]["cells"][50][0] = [60, 0, "", 0]
	r = SongFormat.set_pattern_rows(s, 5, 32)
	check.call(r["error"] != "" and SongFormat.pattern_rows(s, 5) == 64, "without room for the notes, the pattern stays long")


func test_music_boundaries() -> void:
	var s := _mixed_song()
	var row := SongFormat.row_frames(s, SongRenderer.SAMPLE_HZ)
	var at := func(rows: float, unit: String) -> float: return SongRenderer.next_boundary(s, 0, int(rows * row), unit) / float(row)
	check.call(at.call(0.0, "beat") == 4.0 and at.call(5.5, "beat") == 8.0, "next beat")
	check.call(at.call(5.5, "bar") == 16.0 and at.call(16.0, "bar") == 32.0 and at.call(40.0, "bar") == 48.0, "next bar")
	check.call(at.call(5.5, "pattern") == 32.0 and at.call(33.0, "pattern") == 96.0, "end of a 2-bar and a 4-bar pattern")
	check.call(SongRenderer.next_boundary(s, 2, 32 * row, "bar") == -1, "none after the music ended")


func test_music_player_switches_on_the_bar() -> void:
	var s := _mixed_song()
	var mp := MusicPlayer.new()
	root.add_child(mp)
	check.call(mp.load_song(s, "stage").is_empty(), "song loads")
	mp.start()
	var row := SongFormat.row_frames(s, SongRenderer.SAMPLE_HZ)
	var stage: AudioStreamWAV = mp._streams["stage"]
	var boss: AudioStreamWAV = mp._streams["boss"]
	mp.switch_section("boss", "bar")
	check.call(mp.current_section == "boss" and mp.is_switching(), "boss is chosen, the stage music plays on")
	var joined: AudioStreamWAV = mp._player.stream
	var from := 16 * row - mp._join
	check.call(from >= 0 and from < 4 * row, "joined up to the end of the first bar")
	check.call(joined.data.slice(0, mp._join * 2) == stage.data.slice(from * 2, 32 * row), "it goes on with the rest of the bar")
	check.call(joined.data.slice(mp._join * 2) == boss.data, "then plays boss from its start")
	check.call(joined.loop_begin == mp._join and joined.loop_end - joined.loop_begin == boss.loop_end, "and only boss loops")
	var join := mp._join
	mp.switch_section("boss", "bar")
	check.call(mp._player.stream == joined, "asking again changes nothing")
	mp.switch_section("win", "pattern")
	check.call(mp.current_section == "win" and mp._join <= join and mp._join > join - 4 * row, "another choice takes the waiting place")
	check.call(mp._player.stream.loop_mode == AudioStreamWAV.LOOP_DISABLED, "win plays once")
	mp.switch_section("boss", "now")
	check.call(not mp.is_switching() and mp._player.stream == boss, "right away cuts in")
	mp.stop()
	mp.switch_section("stage", "pattern")
	check.call(mp._player.stream == stage and not mp.is_switching(), "from silence, music starts at once")
	mp.free()


func test_v11_design_gets_switch_times() -> void:
	var doc := _music_doc()
	doc["format_version"] = 11
	for r in doc["definition"]["rules"]:
		for a in r["actions"]:
			a.get("params", {}).erase("switch")
	var r := ArcadeFormat.prepare(doc)
	check.call(r.ok() and r.from_version == 11, "v11 design prepares: %s" % ", ".join(r.errors))
	var got := {}
	for rule in r.document["definition"]["rules"]:
		for a in rule["actions"]:
			if a["block"] == "play_music_section":
				got[a["params"]["section"]] = a["params"]["switch"]
	check.call(got == {"boss": "bar", "victory": "now"}, "loops wait for the bar, tunes that play once cut in (%s)" % got)


# --- Arcade integration -------------------------------------------------------------

func _music_doc() -> Dictionary:
	var doc := ArcadeFormat.new_document("Music test")
	MusicPanel.apply_default(doc)
	return doc


func test_v4_design_upgrades_to_music_format() -> void:
	var doc := ArcadeFormat.new_document("Old")
	doc["format_version"] = 4
	doc["definition"].erase("music")
	var r := ArcadeFormat.prepare(doc)
	check.call(r.ok() and r.from_version == 4, "v4 design prepares: %s" % ", ".join(r.errors))
	check.call(r.document["definition"]["music"] == ArcadeFormat.no_music(), "v5 adds empty music settings")


func test_music_design_is_valid_and_packs_its_song() -> void:
	var doc := _music_doc()
	var r := ArcadeFormat.prepare(doc)
	check.call(r.ok(), "default music design valid: %s" % ", ".join(r.errors))
	var bytes := GamePackage.to_bytes(doc)
	var errors := PackedStringArray()
	var loaded := GamePackage.from_bytes(bytes, errors)
	check.call(errors.is_empty(), "package read: %s" % ", ".join(errors))
	check.call(loaded.get("assets", {}).get("songs", {}).has(BuiltinSongs.NEON_RUN_ID), "song travels in the package")
	r = ArcadeFormat.prepare(loaded)
	check.call(r.ok(), "loaded music design valid: %s" % ", ".join(r.errors))
	var plain := GamePackage.from_bytes(GamePackage.to_bytes(ArcadeFormat.new_document()), errors)
	check.call(not plain.has("assets"), "games without music have no assets")


func test_music_references_checked() -> void:
	var doc := _music_doc()
	doc["definition"]["rules"].append({"event": "game_start", "actions": [{"block": "play_music_section", "params": {"section": "final boss"}}]})
	var errors := "\n".join(ArcadeFormat.prepare(doc).errors)
	check.call(errors.contains("\"final boss\", which the song does not have"), "missing section reported: %s" % errors)
	doc = _music_doc()
	doc["definition"]["music"]["start_section"] = "gone"
	check.call("\n".join(ArcadeFormat.prepare(doc).errors).contains("start section"), "bad start section reported")
	doc = _music_doc()
	doc["assets"]["songs"].clear()
	check.call("\n".join(ArcadeFormat.prepare(doc).errors).contains("song is missing"), "missing song reported")
	doc = ArcadeFormat.new_document()
	doc["definition"]["rules"].append({"event": "game_start", "actions": [{"block": "stop_music"}]})
	check.call(ArcadeFormat.prepare(doc).ok(), "stop music without a song is harmless")
	doc["definition"]["rules"].append({"event": "game_start", "actions": [{"block": "play_music_section", "params": {"section": "boss"}}]})
	check.call("\n".join(ArcadeFormat.prepare(doc).errors).contains("no song"), "section block without a song reported")


func test_runtime_plays_and_switches_music() -> void:
	var doc := _music_doc()
	var prepared := ArcadeFormat.prepare(doc).document
	var def: Dictionary = prepared["definition"]
	def["rules"].append({"event": "player_hit", "actions": [{"block": "set_music_speed", "params": {"percent": 150}}]})
	var rt := ShooterRuntime.new()
	root.add_child(rt)
	rt.assets = prepared["assets"]
	var errors := rt.load_game(def, GameSession.new("g", true))
	check.call(errors.is_empty() and rt.music != null, "runtime loads its music")
	check.call(rt.music.current_section == "", "silent until the game starts")
	rt.start()
	check.call(rt.music.current_section == "intro", "starts with intro")
	rt.sim._dispatch(ShooterBlocks.EVENT_WAVE_DESTROYED, {"wave": "wave-1"})
	rt.step_once({"x": 0.0, "y": 0.0, "fire": false})
	check.call(rt.music.current_section == "boss", "wave rule switches to boss (got %s)" % rt.music.current_section)
	rt.sim._dispatch(ShooterBlocks.EVENT_PLAYER_HIT, {"lives": 2})
	rt.step_once({"x": 0.0, "y": 0.0, "fire": false})
	check.call(is_equal_approx(rt.music._player.pitch_scale, 1.5), "music speed block")
	check.call(rt.restart() and rt.music.current_section == "", "restart resets the music")
	rt.unload()
	check.call(rt.music == null, "music freed on unload")
	rt.free()


# --- Editors ----------------------------------------------------------------------------

func test_tracker_editor_types_notes() -> void:
	var ed := TrackerEditor.new()
	root.add_child(ed)
	var grid: PatternGrid = ed._grid
	ed._new_song()
	grid.cursor_row = 0
	grid.cursor_ch = 0
	grid.octave = 4
	grid.instrument = 2
	var key := InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_Q  # C one octave above the base octave
	grid._gui_input(key)
	var cell: Array = ed.song["patterns"][0]["cells"][0][0]
	check.call(cell[0] == 72 and cell[1] == 2, "Q types C-5 with the selected instrument (got %s)" % str(cell))
	check.call(grid.cursor_row == 1, "cursor steps down")
	grid.cursor_row = 0
	grid.cursor_field = 2
	for ch in ["C", "2", "0"]:
		var k := InputEventKey.new()
		k.pressed = true
		k.unicode = ch.unicode_at(0)
		grid._gui_input(k)
	check.call(cell[2] == "volume" and cell[3] == 0x20, "typing C20 sets volume 20 (got %s)" % str(cell))
	check.call(ed.dirty, "editing marks the song changed")
	ed._undo_step(ed._undo, ed._redo, "undo")
	check.call(ed.song["patterns"][0]["cells"][0][0][2] == "arp", "undo steps back one edit")
	check.call(SongFormat.validate(ed.song).is_empty(), "edited song still valid")
	ed.free()


func test_app_switches_studios() -> void:
	var host: Control = load("res://app/studio_host.gd").new()
	root.add_child(host)
	check.call(host._studios.size() == 4 and host._studios[0].visible, "arcade shows first")
	host.show_studio(1)
	check.call(host._studios[1].visible and not host._studios[0].visible, "TrackerStudio shows")
	check.call(host._studios[0].process_mode == Node.PROCESS_MODE_DISABLED, "hidden studio stops processing")
	host.show_studio(2)
	check.call(host._studios[2] is PixelEditor and host._studios[2].visible, "PixelStudio shows")
	host.show_studio(3)
	check.call(host._studios[3].get_script().resource_path.ends_with("pinball_editor.gd") and host._studios[3].visible, "Pinball Studio shows")
	var arcade = host._studios[0]
	check.call(ArcadeFormat.prepare(arcade.document).ok(), "new arcade design with music is valid: %s" % ", ".join(ArcadeFormat.prepare(arcade.document).errors))
	host.free()


func test_tracker_editor_switches_pattern_length() -> void:
	var ed := TrackerEditor.new()
	root.add_child(ed)
	ed._new_song()
	ed.song["patterns"][0]["cells"][0][0] = [60, 0, "", 0]
	check.call(ed._pattern_length.text == "2 bars" and ed._repeat_button.disabled, "new patterns have 2 bars")
	ed._pattern_length.item_selected.emit(1)
	check.call(ed._grid.rows() == 64 and ed._pattern_length.text == "4 bars", "switched to 4 bars")
	ed._repeat_button.pressed.emit()
	check.call(ed._grid.cells()[32][0][0] == 60, "bars 1-2 copied to 3-4")
	ed._grid.cells()[32][0][0] = 62
	check.call(ed._grid.cells()[0][0][0] == 60, "the copy is independent")
	ed._add_pattern(false)
	check.call(ed._grid.rows() == 64, "the next new pattern is as long")
	ed._select_pattern(0)
	ed._grid.cursor_row = 60
	ed._pattern_length.item_selected.emit(0)
	check.call(ed._grid.rows() == 32 and ed._grid.cursor_row == 31, "back to 2 bars, cursor inside")
	check.call(ed.song["sections"][0]["order"] == [0, 2] and ed.song["patterns"][2]["cells"][0][0][0] == 62, "the second half plays on as its own pattern")
	ed._undo_step(ed._undo, ed._redo, "undo")
	check.call(ed._grid.rows() == 64 and ed._pattern_length.text == "4 bars", "undo brings the 4 bars back")
	check.call(SongFormat.validate(ed.song).is_empty(), "song stays valid")
	ed.free()
