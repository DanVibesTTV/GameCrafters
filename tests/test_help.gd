extends RefCounted
## The studios' help windows. The effect texts give numbers, so they are checked
## against what the synth really does. run_tests.gd runs every test_* method.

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


func _trace(effect: String, param: int, speed: int = 6) -> PackedFloat64Array:
	return EffectDemo.trace(EffectDemo.example_song(effect, param, 125, speed))


func _says(effect: String, param: int, part: String, speed: int = 6) -> void:
	var text := EffectDemo.describe(effect, param, 125, speed)
	check.call(text.contains(part), "%s %02X says \"%s\": %s" % [effect, param, part, text])


func _near(a: float, b: float, what: String) -> void:
	check.call(absf(a - b) < 0.01, "%s: %.3f is %.3f" % [what, a, b])


func test_arpeggio_text_matches_the_synth() -> void:
	var t := _trace("arp", 0x47)
	for i in 6:
		_near(t[i], 60 + [0, 4, 7][i % 3], "tick %d" % i)
	_near(t[24], 60, "back to the note on a row without the effect")
	_says("arp", 0x47, "C-4, E-4 and G-4")
	_says("arp", 0x47, "50 times a second")
	_says("arp", 0x47, "only 2 ticks", 2)
	_says("arp", 0x47, "has 4 ticks per row", 4)


func test_slide_text_matches_the_synth() -> void:
	var t := _trace("slide_up", 0x08)
	_near(t[6] - t[0], 2.5, "a row of 08")
	_near(t[35], 70, "stays where it ended")
	_says("slide_up", 0x08, "rises 2.5 semitones per row: 0.5 on each of 5 ticks")
	_says("slide_up", 0x08, "4.8 rows")
	_near(_trace("slide_down", 0x10)[6], 55, "a row down of 10")
	_says("slide_down", 0x10, "falls 5 semitones")
	_near(_trace("slide_up", 0x20, 1)[5], 60, "nothing with 1 tick per row")
	_says("slide_up", 0x20, "at least 2 ticks", 1)


func test_vibrato_text_matches_the_synth() -> void:
	var t := _trace("vibrato", 0x44)
	var top := 0.0
	for v in t:
		top = maxf(top, v)
	_near(top, 61, "depth 4 is one semitone")
	_near(t[1], 61, "top after a quarter of 8 ticks")
	_near(t[9], 61, "and again 8 ticks later, in the next row")
	_near(t[24], 60, "back to the note on a row without the effect")
	_says("vibrato", 0x44, "swings 1 semitone above and below the note, 6.3 times a second")
	_says("vibrato", 0x44, "takes 8 ticks")
	_near(_trace("vibrato", 0x04)[3], 60, "no speed, no swing")
	_says("vibrato", 0x04, "stays still")


func test_volume_text_matches_the_synth() -> void:
	var t := _trace("volume", 0x20)
	_near(t[0], 1, "a new note is at full volume")
	_near(t[12], 0.5, "20 is half")
	_near(t[35], 0.5, "until the next note")
	_says("volume", 0x20, "50%")
	_near(_trace("volume", 0x7F)[12], 1, "above 40 is the same as 40")
	_says("volume", 0x7F, "same as 40")
	# After 00, only a new note brings the channel back.
	var song := EffectDemo.example_song("volume", 0, 125, 6)
	song["patterns"][0]["cells"][3][0] = [0, 0, "volume", 0x40]
	_near(EffectDemo.trace(song)[20], 0, "00 ends the note")
	_says("volume", 0, "only a new note")


func test_volume_after_a_pitch_effect_returns_to_the_note() -> void:
	for effect in [["arp", 0x47], ["vibrato", 0x44], ["slide_up", 0x08]]:
		var song := EffectDemo.example_song(effect[0], effect[1], 125, 6)
		var cells: Array = song["patterns"][0]["cells"]
		cells[1][0] = [0, 0, "volume", 0x20]
		cells[2][0] = SongFormat.empty_cell()
		cells[3][0] = SongFormat.empty_cell()
		var synth := TrackerSynth.new(song)
		synth.play_pattern(0)
		for i in 6:
			synth.skip_tick()
		_near(synth.channel_pitch(0), 62.5 if effect[0] == "slide_up" else 60.0, "Cxx after %s" % effect[0])
		_near(synth.channel_level(0), 0.5, "and the volume changes")


func test_song_help_opens_at_the_effect_under_the_cursor() -> void:
	var ed := TrackerEditor.new()
	root.add_child(ed)
	ed.size = Vector2(1280, 660)
	await root.get_tree().process_frame
	ed.song["patterns"][0]["cells"][0][0] = [60, 0, "vibrato", 0x35]
	ed._grid._move_to(0, 0, 2)
	ed._show_help()
	var demo: EffectDemo = ed._help._demos["vibrato"]
	check.call(ed._help.visible and demo.is_visible_in_tree(), "the vibrato topic is open")
	check.call(demo._code.text == "435" and demo._sliders[0]["slider"].value == 3 and demo._sliders[1]["slider"].value == 5, "with the cell's numbers")
	demo._sliders[0]["slider"].value = 9
	check.call(demo.param == 0x95 and demo._code.text == "495", "a slider changes one digit")
	ed._play_pattern()
	demo.play()
	check.call(not ed._player.synth.playing and demo._player.playing, "the example stops the song")
	ed._help.hide()
	check.call(not demo._player.playing, "closing the window stops the example")
	ed._grid._move_to(1, 0, 0)
	ed._show_help()
	check.call(demo.is_visible_in_tree(), "elsewhere it opens where it was left")
	check.call(not ed.dirty, "looking at help changes nothing in the song")
	for e in SongFormat.EFFECTS:
		check.call(SongHelp.EFFECT_TOPICS.has(e) and ed._help._demos.has(e), "%s is explained" % e)
	ed.queue_free()


func test_other_help_windows_open() -> void:
	for ed: Control in [SoundEditor.new(), PixelEditor.new()]:
		root.add_child(ed)
		await root.get_tree().process_frame
		ed._help.open()
		check.call(ed._help.visible and ed._help.topic_count() >= 2, "%s opens" % ed._help.title)
		check.call(not ed.dirty, "and changes nothing")
		ed.queue_free()
