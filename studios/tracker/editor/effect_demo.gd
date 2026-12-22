class_name EffectDemo
extends VBoxContainer
## Shows what an effect's numbers do: move them, read what they mean at the
## song's tempo, see the pitch or volume as a curve, and hear it.
##
## The curve and the sound both come from [TrackerSynth], so they always match
## what a song does.

## Something else may be playing; it should stop now.
signal about_to_play

const NOTE := 60  # C-4
## Rows in the example: the effect is on the first four (volume: on the third).
const ROWS := 6
const EFFECT_ROWS := 4
const VOLUME_ROW := 2

## The effects to choose from (up and down for the slide).
var effects: Array
var effect := ""
var param := 0

var _get_song: Callable
var _code: Label
var _meaning: Label
var _pick: OptionButton
var _sliders := []
var _curve: EffectCurve
var _player: AudioStreamPlayer


## [param numbers]: a [label, factor, highest value] for every number in the effect's value.
## [param presets]: [label, param] pairs. [param get_song]: returns the open song, for its tempo.
func _init(p_effects: Array, start: int, numbers: Array, presets: Array, get_song: Callable) -> void:
	effects = p_effects
	effect = effects[0]
	param = start
	_get_song = get_song
	add_theme_constant_override("separation", 8)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	add_child(top)
	_code = Label.new()
	_code.custom_minimum_size.x = 60
	_code.add_theme_font_size_override("font_size", 26)
	_code.add_theme_color_override("font_color", PatternGrid.C_FX)
	top.add_child(_code)
	top.add_child(_button("Hear it", play))
	if effects.size() > 1:
		_pick = OptionButton.new()
		for e in effects:
			_pick.add_item("%s (%sxx)" % [String(e).get_slice("_", 1).capitalize(), SongFormat.EFFECTS[e]])
		_pick.focus_mode = Control.FOCUS_NONE
		_pick.item_selected.connect(func(i): show_value(effects[i], param))
		top.add_child(_pick)
	top.add_child(VSeparator.new())
	for p in presets:
		top.add_child(_button("%s %02X" % p, func():
			show_value(effect, p[1])
			play()))
	for n in numbers:
		var row := HBoxContainer.new()
		add_child(row)
		var l := Label.new()
		l.text = n[0]
		l.custom_minimum_size.x = 170
		row.add_child(l)
		var slider := HSlider.new()
		slider.max_value = n[2]
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(slider)
		var value := Label.new()
		value.custom_minimum_size.x = 80
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		_sliders.append({"slider": slider, "value": value, "factor": n[1], "max": n[2]})
		slider.value_changed.connect(func(_v): _from_sliders())
	_meaning = Label.new()
	_meaning.autowrap_mode = TextServer.AUTOWRAP_WORD
	_meaning.add_theme_color_override("font_color", Color("7ae582"))
	add_child(_meaning)
	_curve = EffectCurve.new()
	add_child(_curve)
	_player = AudioStreamPlayer.new()
	_player.volume_db = -4.0
	add_child(_player)
	visibility_changed.connect(func():
		if is_visible_in_tree():
			refresh()  # with the tempo the song has now
		else:
			_player.stop())


func show_value(p_effect: String, p_param: int) -> void:
	effect = p_effect
	param = p_param
	_player.stop()
	if is_visible_in_tree():
		refresh()


func play() -> void:
	about_to_play.emit()
	var song := _example()
	var synth := TrackerSynth.new(song)
	synth.play_pattern(0)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(TrackerSynth.DEFAULT_SAMPLE_HZ)
	wav.data = synth.render_pcm16((ROWS + 1) * SongFormat.row_frames(song, TrackerSynth.DEFAULT_SAMPLE_HZ))
	_player.stream = wav
	_player.play()


func refresh() -> void:
	var song: Dictionary = _get_song.call()
	var bpm := int(song["bpm"])
	var speed := int(song["speed"])
	_code.text = "%s%02X" % [SongFormat.EFFECTS[effect], param]
	_meaning.text = describe(effect, param, bpm, speed)
	if _pick:
		_pick.select(effects.find(effect))
	for s in _sliders:
		var v: int = mini(param / s["factor"] % 16 if s["max"] < 16 else param, s["max"])
		s["slider"].set_value_no_signal(v)
		s["value"].text = ("%X" if s["max"] < 16 else "%02X") % v + ("  (%d)" % v if v >= 10 else "")
	var example := _example()
	var labels := []
	for row in ROWS:
		var cell: Array = example["patterns"][0]["cells"][row][0]
		labels.append("%s %s" % [SongFormat.note_name(cell[0]), "%s%02X" % [SongFormat.EFFECTS[cell[2]], cell[3]] if cell[2] != "" else "···"])
	_curve.show_values(trace(example), speed, labels, effect == "volume")


## The pitch (or for volume, the loudness from 0 to 1) at every tick of the example.
static func trace(song: Dictionary) -> PackedFloat64Array:
	var synth := TrackerSynth.new(song)
	synth.play_pattern(0)
	var volume: bool = song["patterns"][0]["cells"][VOLUME_ROW][0][2] == "volume"
	var out := PackedFloat64Array()
	for i in ROWS * int(song["speed"]):
		out.append(synth.channel_level(0) if volume else synth.channel_pitch(0))
		synth.skip_tick()
	return out


## A song with one note that shows the effect, at the given tempo.
static func example_song(p_effect: String, p_param: int, bpm: int, speed: int) -> Dictionary:
	var song := SongFormat.new_song()
	song["bpm"] = bpm
	song["speed"] = speed
	song["channels"] = 1
	var pattern := SongFormat.new_pattern(song, "", ROWS + 1)
	song["patterns"] = [pattern]
	var cells: Array = pattern["cells"]
	cells[0][0][0] = NOTE
	cells[ROWS][0][0] = -1
	for row in ([VOLUME_ROW] if p_effect == "volume" else range(EFFECT_ROWS)):
		cells[row][0][2] = p_effect
		cells[row][0][3] = p_param
	return song


## What the effect does with this value, in plain words.
static func describe(p_effect: String, p_param: int, bpm: int, speed: int) -> String:
	var x := p_param >> 4
	var y := p_param & 0xF
	var ticks := bpm / 2.5  # per second
	match p_effect:
		"arp":
			if p_param == 0:
				return "000 is the same as no effect."
			var text := "Plays %s, %s and %s in turn: the note itself, %d semitones higher and %d semitones higher. " % [
				SongFormat.note_name(NOTE), SongFormat.note_name(NOTE + x), SongFormat.note_name(NOTE + y), x, y]
			if speed < 3:
				return text + "But your song has only %s per row, so it never gets to all three. Use at least 3 ticks per row." % _count(speed, "tick")
			text += "At your song's tempo it changes %s times a second." % _number(ticks)
			if speed % 3 != 0:
				text += " Your song has %d ticks per row. With 3, 6, 9 or 12 all three notes get the same time." % speed
			return text
		"slide_up", "slide_down":
			if p_param == 0:
				return "00 does not slide."
			if speed < 2:
				return "Your song has only 1 tick per row, and slides start at a row's second tick. Use at least 2 ticks per row."
			var per_row := (speed - 1) * p_param / 16.0
			return "The pitch %s %s per row: %s on each of %s. A full octave takes about %s at this speed." % [
				"rises" if p_effect == "slide_up" else "falls", _semitones(per_row), _number(p_param / 16.0),
				_count(speed - 1, "tick"), _rows(12.0 / per_row)]
		"vibrato":
			if x == 0 or y == 0:
				return "The note stays still: both digits have to be at least 1."
			return "The pitch swings %s above and below the note, %s times a second at your song's tempo (one swing takes %s ticks)." % [
				_semitones(y / 4.0), _number(ticks * x / 32.0), _number(32.0 / x)]
		"volume":
			if p_param == 0:
				return "Silent. The note is over; only a new note makes this channel sound again."
			if p_param >= 64:
				return "Full volume: as loud as the instrument is set." + (" Anything above 40 sounds the same as 40." if p_param > 64 else "")
			return "%d%% of the instrument's own volume (%d out of 64)." % [roundi(p_param / 0.64), p_param]
	return ""


func _example() -> Dictionary:
	var song: Dictionary = _get_song.call()
	return example_song(effect, param, int(song["bpm"]), int(song["speed"]))


func _from_sliders() -> void:
	var value := 0
	for s in _sliders:
		value += int(s["slider"].value) * int(s["factor"])
	show_value(effect, value)


static func _semitones(n: float) -> String:
	return "%s semitone%s" % [_number(n), "" if is_equal_approx(n, 1.0) else "s"]


static func _rows(n: float) -> String:
	return "%s row%s" % [_number(n), "" if _number(n) == "1" else "s"]


static func _count(n: int, what: String) -> String:
	return "%d %s%s" % [n, what, "" if n == 1 else "s"]


## Short: "0.25", "6.3", "50".
static func _number(n: float) -> String:
	return String.num(snappedf(n, 0.01 if n < 2.0 else 0.1), 2).trim_suffix(".0")


static func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b
