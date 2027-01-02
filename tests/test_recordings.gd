extends RefCounted
## Recordings as sounds: opening WAV, MP3 and OGG files, trimming and playing
## them, and using them in games. run_tests.gd runs every test_* method here.

const AUDIO := "res://tests/fixtures/audio/"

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


func _open(file: String) -> Dictionary:
	var errors := PackedStringArray()
	var clip := SoundClip.import_file(FileAccess.get_file_as_bytes(AUDIO + file), errors)
	check.call(errors.is_empty() and not clip.is_empty(), "%s opens: %s" % [file, " ".join(errors)])
	return clip


func _tone() -> Dictionary:
	return SoundFormat.new_recording("Tone", _open("tone.ogg"))


## A WAV file with [param seconds] of a 220 Hz tone, loud from [param loud_from] on.
func _long_wav(seconds: float, loud_from := 0.0) -> PackedByteArray:
	const RATE := 8000
	var data := PackedByteArray()
	data.resize(int(seconds * RATE) * 2)
	for i in data.size() / 2:
		data.encode_s16(i * 2, int(sin(i * TAU * 220.0 / RATE) * (12000.0 if i >= loud_from * RATE else 0.0)))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	var path := "user://.test_long.wav"
	stream.save_to_wav(path)
	var bytes := FileAccess.get_file_as_bytes(path)
	DirAccess.remove_absolute(path)
	return bytes


func _peak(data: PackedByteArray) -> float:
	var peak := 0
	for i in data.size() / 2:
		peak = maxi(peak, absi(data.decode_s16(i * 2)))
	return peak / 32767.0


## Times the wave goes up through zero, which gives its pitch.
func _cycles(data: PackedByteArray) -> int:
	var n := 0
	for i in range(1, data.size() / 2):
		n += int(data.decode_s16(i * 2) > 0 and data.decode_s16(i * 2 - 2) <= 0)
	return n


func test_every_kind_of_file_opens() -> void:
	for file in ["tone.mp3", "tone.ogg", "tone-24-bit.wav"]:
		var clip := _open(file)
		var s := SoundFormat.new_recording("Tone", clip)
		check.call(SoundFormat.validate(s).is_empty(), "%s is a valid sound: %s" % [file, " ".join(SoundFormat.validate(s))])
		check.call(absf(SoundClip.seconds(clip["recording"]) - 1.5) < 0.1, "%s keeps its length (%.3f)" % [file, SoundClip.seconds(clip["recording"])])
		check.call(absf(clip["start"] - 0.3) < 0.06 and absf(clip["end"] - 1.15) < 0.08, "%s: the silence is trimmed (%.3f to %.3f)" % [file, clip["start"], clip["end"]])
		var stream := SoundRenderer.render(s)
		check.call(absf(_peak(stream.data) - 0.6) < 0.01, "%s plays at its volume (%.3f)" % [file, _peak(stream.data)])
		check.call(absf(stream.get_length() - SoundFormat.seconds(s)) < 0.002, "%s lasts as long as it says" % file)
		check.call(absi(stream.data.decode_s16(0)) < 40 and absi(stream.data.decode_s16(stream.data.size() - 2)) < 40, "%s starts and ends silent" % file)
		s.merge({"start": 0.5, "end": 1.0}, true)
		var cycles := _cycles(SoundRenderer.render(s).data)
		check.call(absi(cycles - 220) <= 1, "%s keeps its pitch (%d cycles)" % [file, cycles])


func test_files_that_cannot_be_opened() -> void:
	var cut := FileAccess.get_file_as_bytes(AUDIO + "tone-24-bit.wav").slice(0, 60)
	for bad in [[FileAccess.get_file_as_bytes(AUDIO + "opus.ogg"), "Opus"], ["hello, this is not audio".to_ascii_buffer(), "Only WAV"],
			[PackedByteArray(), "Only WAV"], [_long_wav(1.0, 9.0), "silent"], [cut, "no sound"]]:
		var errors := PackedStringArray()
		check.call(SoundClip.import_file(bad[0], errors).is_empty() and " ".join(errors).contains(bad[1]), "says \"%s\": %s" % [bad[1], " ".join(errors)])


func test_trim_pitch_and_fades() -> void:
	var s := _tone()
	s.merge({"start": 0.4, "end": 0.8, "volume": 0.3}, true)
	var stream := SoundRenderer.render(s)
	check.call(absf(stream.get_length() - 0.4) < 0.001 and absf(_peak(stream.data) - 0.3) < 0.01, "only the chosen part plays")
	s["shift"] = 12.0
	stream = SoundRenderer.render(s)
	check.call(absf(stream.get_length() - 0.2) < 0.001 and absf(SoundFormat.seconds(s) - 0.2) < 0.001, "an octave higher is half as long")
	s.merge({"shift": 0.0, "attack": 0.2, "fade": 0.1}, true)
	var data := SoundRenderer.render(s).data
	var tenth := data.size() / 20 * 2
	check.call(_peak(data.slice(0, tenth)) < 0.5 * _peak(data.slice(tenth * 5, tenth * 6)), "it fades in")
	check.call(_peak(data.slice(tenth * 9)) < 0.5 * _peak(data.slice(tenth * 5, tenth * 6)), "and out")
	s.merge({"loop": true}, true)
	stream = SoundRenderer.render(s)
	check.call(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and stream.loop_end * 2 == stream.data.size(), "a recording can loop")
	check.call(_peak(stream.data.slice(0, tenth)) > 0.25, "a loop has no fade inside it")


## The engine's playback starts with two silent samples and leaves out the last ones.
func test_a_loop_has_no_gap() -> void:
	var ramp := PackedVector2Array()
	for i in 1000:
		ramp.append(Vector2.ONE * (i + 1) / 1000.0)
	for pack in [false, true]:
		var back := SoundClip._exact(SoundClip._to_wav(ramp, false, pack), 1000)
		check.call(back.size() == 1000, "every sample is there (%d)" % back.size())
		var off := 0.0
		for i in back.size():
			off = maxf(off, absf(back[i].x - ramp[i].x))
		check.call(off < 0.003, "in its place (%.4f off)" % off)
	# 200 samples per wave, so the part that plays is 40 whole waves and repeats without a step.
	var wave := PackedVector2Array()
	for i in 10000:
		wave.append(Vector2.ONE * cos(i * TAU / 200.0))
	var recording := Marshalls.raw_to_base64(SoundClip._to_wav(wave, true, true).data)
	var s := SoundFormat.new_recording("Loop", {"recording": recording, "start": 1000 / 44100.0, "end": 9000 / 44100.0})
	s.merge({"loop": true, "volume": 1.0}, true)
	var data := SoundRenderer.render(s).data
	check.call(data.size() == 16000, "a loop keeps its length (%d)" % (data.size() / 2))
	var step := absi(data.decode_s16(0) - data.decode_s16(data.size() - 2))
	check.call(step < 400 and data.decode_s16(0) > 32000, "and goes from its end to its start without a step (%d)" % step)


func test_long_files_are_cut_to_what_a_sound_can_be() -> void:
	var errors := PackedStringArray()
	var clip := SoundClip.import_file(_long_wav(15.0, 2.0), errors)
	check.call(not clip["cut"] and absf(clip["start"] - 2.0) < 0.05 and absf(clip["end"] - clip["start"] - 10.0) < 0.01, "ten seconds are chosen at first")
	var s := SoundFormat.new_recording("Long", clip)
	check.call("\n".join(SoundFormat.validate(s)).contains("up to 10 seconds"), "the whole file is too long for a game")
	s.merge({"start": 5.0, "end": 8.0}, true)
	var before := SoundRenderer.render(s)
	SoundClip.fit(s)
	check.call(SoundFormat.validate(s).is_empty() and absf(SoundClip.seconds(s["recording"]) - 3.0) < 0.001, "saving keeps the chosen part")
	check.call(absi(_cycles(SoundRenderer.render(s).data) - _cycles(before.data)) <= 1, "which sounds the same")
	check.call(SoundClip.import_file(_long_wav(70.0), errors)["cut"], "very long files are cut off")
	var short := _tone()
	var kept := short.duplicate()
	SoundClip.fit(short)
	check.call(short == kept, "a short recording stays whole")


## Packages come from other people, and the engine trusts the sizes in the data.
func test_broken_recordings_are_refused() -> void:
	var good := _tone()
	var raw := Marshalls.base64_to_raw(good["recording"])
	for change in [[7, 0xff, "more samples than there are"], [0, 0x20, "not QOA"], [8, 2, "two channels"], [11, 0, "another rate"], [15, 0, "a wrong frame size"]]:
		var bytes := raw.duplicate()
		bytes[change[0]] = change[1]
		var s := good.duplicate()
		s["recording"] = Marshalls.raw_to_base64(bytes)
		check.call("\n".join(SoundFormat.validate(s)).contains("recording is broken"), "refused: %s" % change[2])
		check.call(SoundRenderer.render(s) != null, "and harmless: %s" % change[2])
	for bad in [["recording", 5, "broken"], ["recording", "", "broken"], ["start", 1.4, "after its start"], ["end", 99, "inside"], ["end", NAN, "inside"], ["start", "x", "inside"], ["shift", 40, "Pitch"]]:
		var s := good.duplicate()
		s[bad[0]] = bad[1]
		check.call("\n".join(SoundFormat.validate(s)).contains(bad[2]), "%s = %s is refused: %s" % [bad[0], bad[1], " ".join(SoundFormat.validate(s))])


func test_older_sounds_still_open() -> void:
	var old := BuiltinSounds.by_id("builtin-laser").duplicate()
	old["format_version"] = 1
	var r := SoundFormat.prepare(old)
	check.call(r.ok() and r.document == BuiltinSounds.by_id("builtin-laser"), "a version 1 sound is unchanged")


func test_recording_in_a_game() -> void:
	var s := _tone()
	var doc := ArcadeFormat.new_document("Voices")
	doc["definition"]["sounds"]["moments"] = {"shot_single": s["sound_id"]}
	doc["definition"]["rules"].append({"event": "game_start", "actions": [{"block": "play_sound", "params": {"sound": s["sound_id"]}}]})
	doc["assets"] = {"sounds": {s["sound_id"]: s}}
	var errors := PackedStringArray()
	var back := GamePackage.from_bytes(GamePackage.to_bytes(doc), errors)
	var result := ArcadeFormat.prepare(back)
	check.call(errors.is_empty() and result.ok(), "a game with a recording survives being a file: %s" % " ".join(result.errors))
	var kept: Dictionary = result.document["assets"]["sounds"][s["sound_id"]]
	check.call(kept["recording"] == s["recording"], "with the recording unchanged")
	var player := SoundPlayer.new()
	root.add_child(player)
	check.call(player.load_sounds(result.document["assets"]["sounds"], [s["sound_id"]]).is_empty(), "the game loads it")
	player.start()
	check.call(player.play(s["sound_id"]), "and plays it")
	player.queue_free()


func test_a_game_holds_only_so_much() -> void:
	var errors := PackedStringArray()
	var s := SoundFormat.new_recording("Long", SoundClip.import_file(_long_wav(10.0), errors))
	var sounds := {}
	var uses := []
	for i in 31:
		sounds["s%d" % i] = s
		uses.append({"name": "Rule", "sound": "s%d" % i, "loop": false})
	check.call(AssetChecks.check_sounds({"assets": {"sounds": sounds}}, uses.slice(0, 30) + uses.slice(0, 5)).is_empty(), "five minutes fit, each sound counted once")
	check.call(" ".join(AssetChecks.check_sounds({"assets": {"sounds": sounds}}, uses)).contains("The limit is 300"), "more does not")


func test_sounds_page_edits_a_recording() -> void:
	var ed := SoundEditor.new()
	root.add_child(ed)
	ed._import_bytes(FileAccess.get_file_as_bytes(AUDIO + "tone.mp3"), "tone.mp3")
	var id: String = ed.sound["sound_id"]
	check.call(ed.sound["title"] == "tone" and SoundFormat.is_recording(ed.sound) and ed.dirty, "a file opens as a sound with its name")
	check.call(ed._sliders["shift"].visible and ed._sliders["volume"].visible and not ed._sliders["noise"].visible and not ed._wave_pick.visible and not ed._change_button.visible, "only what works on a recording shows")
	ed._view.size = Vector2(300, 120)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position.x = ed._view._x(ed.sound["start"])
	ed._view._gui_input(click)
	var move := InputEventMouseMotion.new()
	move.position.x = ed._view._x(0.6)
	ed._view._gui_input(move)
	click.pressed = false
	ed._view._gui_input(click)
	check.call(absf(ed.sound["start"] - 0.6) < 0.01, "dragging a handle trims it")
	ed._undo_step(ed._undo, ed._redo, "undo")
	check.call(ed.sound["start"] < 0.5, "undo brings it back")
	ed._sliders["shift"].value = -3
	ed._save()
	check.call(SoundLibrary.find(id).get("shift", 0) == -3 and not ed.dirty, "it is saved")
	check.call(SoundLibrary.list_saved().any(func(s): return s["sound_id"] == id), "and listed")
	ed._import_bytes("nonsense".to_ascii_buffer(), "broken.mp3")
	check.call(ed.sound["sound_id"] == id, "a broken file leaves the sound alone")
	ed._import_bytes(SoundLibrary.to_text(BuiltinSounds.by_id("builtin-coin")).to_utf8_buffer(), "coin.gwsound")
	check.call(ed.sound["title"] == "Coin" and ed._sliders["noise"].visible and not ed._sliders["shift"].visible, "a made sound gets all its sliders back")
	ed._import_bytes(_long_wav(14.0), "long.wav")
	ed._view._held = "end"
	ed._view._move_handle(ed._view._x(13.0))
	check.call(absf(ed.sound["end"] - 13.0) < 0.05 and absf(ed.sound["end"] - ed.sound["start"] - 10.0) < 0.01, "the other handle follows at ten seconds")
	var long_id: String = ed.sound["sound_id"]
	ed._save()
	check.call(SoundFormat.validate(SoundLibrary.find(long_id)).is_empty(), "a long file is cut when it is saved")
	for saved in [id, long_id]:
		DirAccess.remove_absolute(SoundLibrary.saved_path(saved))
	ed.queue_free()
