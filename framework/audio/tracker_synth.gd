class_name TrackerSynth
extends RefCounted
## The tracker synth and sequencer for every GameCrafters studio.
##
## Plays a song from [SongFormat]: sections, pattern order, rows, ticks and
## per-tick effects, with sample-accurate timing (no Timer node). The same code
## feeds live playback in TrackerStudio ([method render_stereo] into an
## AudioStreamGenerator) and pre-renders songs for games ([method render_pcm16]).
##
## Built from the optimized synth in experiments/tracker_bench:
## - channel state lives in packed arrays;
## - the buffer is rendered in segments between ticks, one channel at a time,
##   so the waveform is chosen once per segment, not once per sample;
## - a one-pole gain ramp removes clicks when notes start and stop;
## - noise is a 15-bit shift register (NES-style) clocked at the note's pitch,
##   so drums sound the same on every play;
## - a soft limiter keeps the mix from clipping.
##
## The synth reads the song's dictionaries while it plays, so edits in the
## editor are heard at the next row.

enum Wave { SQUARE, PULSE25, PULSE12, TRIANGLE, SAW, SINE, NOISE, KICK, SNARE, HIHAT }
const WAVE_IDS := {"square": Wave.SQUARE, "pulse25": Wave.PULSE25, "pulse12": Wave.PULSE12,
	"triangle": Wave.TRIANGLE, "saw": Wave.SAW, "sine": Wave.SINE, "noise": Wave.NOISE,
	"kick": Wave.KICK, "snare": Wave.SNARE, "hihat": Wave.HIHAT}
const RAMP := 0.02  # gain smoothing per sample (about 2 ms at 22 kHz)
const DEFAULT_SAMPLE_HZ := 22050.0
## Kick: the pitch starts this many times higher and falls to the note.
const KICK_PITCH_START := 4.0
const KICK_PITCH_TIME := 0.03  # seconds

var song: Dictionary
var sample_hz := DEFAULT_SAMPLE_HZ
## True while the sequencer moves through rows. Preview notes work either way.
var playing := false
## Set when a section with no "next" has played to its end.
var finished := false
## Current position. section is -1 while one pattern loops (editor).
var section := -1
var order_pos := 0
var pattern_index := 0
var row := 0
var tick := 0
## Channels left out of the mix (editor mute buttons).
var muted := PackedByteArray()

var _loop_pattern := false
var _countdown := 0
var _n := 0
var _wave := PackedInt32Array()
var _phase := PackedFloat64Array()
var _inc := PackedFloat64Array()
var _base_note := PackedFloat64Array()
var _gain := PackedFloat64Array()
var _target := PackedFloat64Array()
var _decay := PackedFloat64Array()
var _inst_vol := PackedFloat64Array()
var _vol_scale := PackedFloat64Array()
var _env := PackedFloat64Array()
var _vib_phase := PackedFloat64Array()
var _lfsr := PackedInt32Array()
var _cut_ticks := PackedInt32Array()
var _effect: Array = []
var _param := PackedInt32Array()
var _kick_drop := 1.0


func _init(p_song: Dictionary, p_sample_hz: float = DEFAULT_SAMPLE_HZ) -> void:
	song = p_song
	sample_hz = p_sample_hz
	_kick_drop = exp(-1.0 / (KICK_PITCH_TIME * sample_hz))
	_n = int(song.get("channels", 4))
	for arr in [_wave, _lfsr, _param, _cut_ticks]:
		arr.resize(_n)
	for arr in [_phase, _inc, _base_note, _gain, _target, _decay, _inst_vol, _vol_scale, _env, _vib_phase]:
		arr.resize(_n)
	muted.resize(_n)
	_effect.resize(_n)
	for c in _n:
		_lfsr[c] = 1
		_decay[c] = 1.0
		_vol_scale[c] = 1.0
		_effect[c] = ""
	_countdown = _samples_per_tick()


func channel_count() -> int:
	return _n


# --- Transport -------------------------------------------------------------------

## Starts a section by name or index, from its first pattern.
func play_section(which) -> bool:
	var index: int = which if typeof(which) == TYPE_INT else SongFormat.find_section(song, String(which))
	var sections: Array = song.get("sections", [])
	if index < 0 or index >= sections.size() or sections[index]["order"].is_empty():
		return false
	section = index
	order_pos = 0
	_loop_pattern = false
	_start(int(sections[index]["order"][0]))
	return true


## Loops one pattern (the editor's "Play pattern"), optionally from a row.
func play_pattern(index: int, from_row: int = 0) -> void:
	section = -1
	_loop_pattern = true
	_start(clampi(index, 0, song["patterns"].size() - 1), from_row)


## Stops the sequencer and lets every channel fade out.
func stop() -> void:
	playing = false
	for c in _n:
		_target[c] = 0.0


## Plays one note right away on [param channel], for keyboard preview in the
## editor. It stops after [param hold_ticks] ticks.
func preview_note(channel: int, note: int, instrument: int, hold_ticks: int = 12) -> void:
	if channel < 0 or channel >= _n:
		return
	_trigger(channel, note, instrument)
	_effect[channel] = ""
	_cut_ticks[channel] = hold_ticks


func current_section_name() -> String:
	if section < 0 or section >= song.get("sections", []).size():
		return ""
	return String(song["sections"][section]["name"])


## The pitch a channel has right now as a MIDI note, with its effects. For tones
## only: noise runs faster than its note.
func channel_pitch(c: int) -> float:
	return 69.0 + 12.0 * log(_inc[c] * sample_hz / 440.0) / log(2.0)


## How loud a channel is right now, as a part of its instrument's volume.
func channel_level(c: int) -> float:
	return _target[c] / _inst_vol[c] if _inst_vol[c] > 0.0 else 0.0


## Moves on by one tick without making sound, to look at what effects do.
func skip_tick() -> void:
	_advance_tick()


func _start(p_pattern: int, from_row: int = 0) -> void:
	finished = false
	playing = true
	pattern_index = p_pattern
	row = clampi(from_row, 0, SongFormat.pattern_rows(song, pattern_index) - 1)
	tick = 0
	_countdown = _samples_per_tick()
	_process_row()


# --- Rendering -------------------------------------------------------------------

## Stereo frames for an AudioStreamGenerator (the editor's live playback).
func render_stereo(frames: int) -> PackedVector2Array:
	var mix := _mix(frames)
	var out := PackedVector2Array()
	out.resize(frames)
	for i in frames:
		var x: float = mix[i]
		x = x / (1.0 + absf(x) * 0.6)  # soft limiter
		out[i] = Vector2(x, x)
	return out


## Mono 16-bit PCM bytes, ready for an AudioStreamWAV (pre-rendered game music).
func render_pcm16(frames: int) -> PackedByteArray:
	var mix := _mix(frames)
	var out := PackedByteArray()
	out.resize(frames * 2)
	for i in frames:
		var x: float = mix[i]
		x = x / (1.0 + absf(x) * 0.6)
		out.encode_s16(i * 2, int(x * 32767.0))
	return out


func _mix(frames: int) -> PackedFloat32Array:
	var mix := PackedFloat32Array()
	mix.resize(frames)
	var pos := 0
	while pos < frames:
		if _countdown <= 0:
			_countdown = _samples_per_tick()
			_advance_tick()
		var count := mini(_countdown, frames - pos)
		for c in _n:
			if muted[c] == 0 and (_target[c] > 0.0 or _gain[c] > 0.0001):
				_render_channel(c, mix, pos, count)
		pos += count
		_countdown -= count
	return mix


func _render_channel(c: int, mix: PackedFloat32Array, start: int, count: int) -> void:
	var ph: float = _phase[c]
	var inc: float = _inc[c]
	var g: float = _gain[c]
	var t: float = _target[c]
	var decay: float = _decay[c]
	var end := start + count
	match _wave[c]:
		Wave.SQUARE:
			for i in range(start, end):
				mix[i] += g if ph < 0.5 else -g
				ph += inc
				if ph >= 1.0: ph -= 1.0
				t *= decay
				g += (t - g) * RAMP
		Wave.PULSE25:
			for i in range(start, end):
				mix[i] += g if ph < 0.25 else -g
				ph += inc
				if ph >= 1.0: ph -= 1.0
				t *= decay
				g += (t - g) * RAMP
		Wave.PULSE12:
			for i in range(start, end):
				mix[i] += g if ph < 0.125 else -g
				ph += inc
				if ph >= 1.0: ph -= 1.0
				t *= decay
				g += (t - g) * RAMP
		Wave.TRIANGLE:
			for i in range(start, end):
				mix[i] += g * (4.0 * absf(ph - 0.5) - 1.0)
				ph += inc
				if ph >= 1.0: ph -= 1.0
				t *= decay
				g += (t - g) * RAMP
		Wave.SAW:
			for i in range(start, end):
				mix[i] += g * (2.0 * ph - 1.0)
				ph += inc
				if ph >= 1.0: ph -= 1.0
				t *= decay
				g += (t - g) * RAMP
		Wave.SINE:
			for i in range(start, end):
				mix[i] += g * sin(ph * TAU)
				ph += inc
				if ph >= 1.0: ph -= 1.0
				t *= decay
				g += (t - g) * RAMP
		Wave.KICK:
			# A sine whose pitch drops fast: the classic chip kick.
			var env: float = _env[c]
			var drop := _kick_drop
			for i in range(start, end):
				mix[i] += g * sin(ph * TAU)
				ph += inc * (1.0 + env)
				if ph >= 1.0: ph -= 1.0
				env *= drop
				t *= decay
				g += (t - g) * RAMP
			_env[c] = env
		Wave.NOISE, Wave.SNARE, Wave.HIHAT:
			# Hi-hats use the short (93-step) loop, which sounds metallic.
			var tap := 6 if _wave[c] == Wave.HIHAT else 1
			var reg: int = _lfsr[c]
			for i in range(start, end):
				mix[i] += g if reg & 1 else -g
				ph += inc
				if ph >= 1.0:
					ph -= 1.0
					var bit := (reg ^ (reg >> tap)) & 1
					reg = (reg >> 1) | (bit << 14)
				t *= decay
				g += (t - g) * RAMP
			_lfsr[c] = reg
	_phase[c] = ph
	_gain[c] = g
	_target[c] = t


# --- Sequencer ---------------------------------------------------------------------

func _samples_per_tick() -> int:
	return maxi(1, SongFormat.samples_per_tick(float(song.get("bpm", 125)), sample_hz))


func _advance_tick() -> void:
	for c in _n:
		if _cut_ticks[c] > 0:
			_cut_ticks[c] -= 1
			if _cut_ticks[c] == 0:
				_target[c] = 0.0
	if not playing:
		return
	tick += 1
	if tick >= int(song.get("speed", 6)):
		tick = 0
		_next_row()
	else:
		_process_tick_effects()


func _next_row() -> void:
	row += 1
	if pattern_index >= song["patterns"].size() or row >= SongFormat.pattern_rows(song, pattern_index):
		row = 0
		if not _loop_pattern:
			if not _next_order():
				return
	_process_row()


## Moves to the next pattern in the order, following "next" at the section's end.
## Returns false when the music has ended.
func _next_order() -> bool:
	var sections: Array = song["sections"]
	if section < 0 or section >= sections.size():
		_end_song()
		return false
	order_pos += 1
	if order_pos >= sections[section]["order"].size():
		var next := SongFormat.find_section(song, String(sections[section].get("next", "")))
		if next < 0:
			_end_song()
			return false
		section = next
		order_pos = 0
	var order: Array = sections[section]["order"]
	if order.is_empty():
		_end_song()
		return false
	pattern_index = int(order[mini(order_pos, order.size() - 1)])
	return true


func _end_song() -> void:
	finished = true
	stop()


func _process_row() -> void:
	var patterns: Array = song["patterns"]
	if pattern_index < 0 or pattern_index >= patterns.size():
		return
	var cells: Array = patterns[pattern_index]["cells"]
	if row >= cells.size():
		return
	var cells_row: Array = cells[row]
	for c in mini(_n, cells_row.size()):
		var cell: Array = cells_row[c]
		var note: int = cell[0]
		if note > 0:
			_trigger(c, note, cell[1])
			_cut_ticks[c] = 0
		elif note < 0:
			_target[c] = 0.0
		_effect[c] = cell[2]
		_param[c] = cell[3]
		match _effect[c]:
			"volume":
				_vol_scale[c] = clampf(_param[c] / 64.0, 0.0, 1.0)
				if _target[c] > 0.0 or note > 0:
					_target[c] = _inst_vol[c] * _vol_scale[c]
				_set_pitch(c, _base_note[c])  # an arpeggio or vibrato before this row is over
			"":
				_set_pitch(c, _base_note[c])
			_:
				_process_effect(c)


func _trigger(c: int, note: int, instrument: int) -> void:
	var instruments: Array = song["instruments"]
	if instrument < 0 or instrument >= instruments.size():
		return
	var inst: Dictionary = instruments[instrument]
	_wave[c] = WAVE_IDS.get(inst.get("wave", "square"), Wave.SQUARE)
	_base_note[c] = note
	_vib_phase[c] = 0.0
	_vol_scale[c] = 1.0
	_inst_vol[c] = float(inst.get("vol", 0.2))
	_target[c] = _inst_vol[c]
	var d := float(inst.get("decay", 0.0))
	_decay[c] = exp(-d / sample_hz) if d > 0.0 else 1.0
	_env[c] = KICK_PITCH_START - 1.0
	# Tones restart their phase so every note starts the same; noise keeps running.
	if _wave[c] < Wave.NOISE or _wave[c] == Wave.KICK:
		_phase[c] = 0.0
	_set_pitch(c, note)


func _process_tick_effects() -> void:
	for c in _n:
		if _effect[c] != "" and _effect[c] != "volume":
			_process_effect(c)


func _process_effect(c: int) -> void:
	var p: int = _param[c]
	match _effect[c]:
		"arp":
			var offsets := [0, (p >> 4) & 0xF, p & 0xF]
			_set_pitch(c, _base_note[c] + offsets[tick % 3])
		"slide_up":
			if tick > 0:
				_base_note[c] = minf(_base_note[c] + p / 16.0, 127.0)
			_set_pitch(c, _base_note[c])
		"slide_down":
			if tick > 0:
				_base_note[c] = maxf(_base_note[c] - p / 16.0, 1.0)
			_set_pitch(c, _base_note[c])
		"vibrato":
			_vib_phase[c] += ((p >> 4) & 0xF) / 32.0
			_set_pitch(c, _base_note[c] + sin(_vib_phase[c] * TAU) * (p & 0xF) / 4.0)


func _set_pitch(c: int, note: float) -> void:
	if note <= 0.0:
		return
	var hz := 440.0 * pow(2.0, (note - 69.0) / 12.0)
	match _wave[c]:
		Wave.NOISE:
			hz *= 40.0  # noise is clocked much faster than its "note"
		Wave.SNARE:
			hz *= 24.0
		Wave.HIHAT:
			hz *= 60.0
	# The noise clock can step at most once per sample.
	_inc[c] = minf(hz / sample_hz, 0.999)
