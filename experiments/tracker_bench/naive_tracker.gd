class_name NaiveTracker
extends RefCounted
## Direct port of the starter script from the design discussion: one
## Dictionary per channel, a match on the waveform for every sample of every
## channel. Kept as the baseline the optimized synth is measured against.

var sample_hz := 22050.0
var bpm := 125.0
var speed := 6
var tick_counter := 0
var samples_per_tick := 0
var sample_countdown := 0
var current_row := 0
var pattern: Array
var channels: Array = []
var rng := RandomNumberGenerator.new()


func _init(p_pattern: Array, p_sample_hz: float) -> void:
	pattern = p_pattern
	sample_hz = p_sample_hz
	samples_per_tick = int((2.5 / bpm) * sample_hz)
	for c in pattern[0].size():
		channels.append({"phase": 0.0, "freq": 0.0, "vol": 0.2, "wave": "square"})
	_process_row()


func render(frames: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(frames)
	for i in frames:
		sample_countdown -= 1
		if sample_countdown <= 0:
			sample_countdown = samples_per_tick
			_advance_tick()
		var mixed := 0.0
		for ch in channels:
			if ch.freq > 0.0:
				mixed += _oscillate(ch) * ch.vol
				ch.phase = fmod(ch.phase + (ch.freq / sample_hz), 1.0)
		out[i] = Vector2(mixed, mixed)
	return out


func _advance_tick() -> void:
	tick_counter += 1
	if tick_counter >= speed:
		tick_counter = 0
		current_row = (current_row + 1) % pattern.size()
		_process_row()


func _process_row() -> void:
	var row: Array = pattern[current_row]
	for i in channels.size():
		var note: int = row[i][0]
		if note > 0:
			var inst: Dictionary = TrackerDemoSong.INSTRUMENTS[row[i][1]]
			channels[i].freq = 440.0 * pow(2.0, (note - 69) / 12.0)
			channels[i].wave = inst["wave"]
			channels[i].vol = inst["vol"]
			channels[i].phase = 0.0
		elif note < 0:
			channels[i].freq = 0.0


func _oscillate(ch: Dictionary) -> float:
	match ch.wave:
		"square":
			return 1.0 if ch.phase < 0.5 else -1.0
		"pulse25":
			return 1.0 if ch.phase < 0.25 else -1.0
		"triangle":
			return 4.0 * abs(ch.phase - 0.5) - 1.0
		"noise":
			return rng.randf_range(-1.0, 1.0)
	return 0.0
