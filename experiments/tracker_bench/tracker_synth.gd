class_name BenchTrackerSynth
extends RefCounted
## Optimized tracker synth for the TrackerStudio performance test.
##
## Same sound model as [NaiveTracker], arranged for GDScript speed (the product
## version is [TrackerSynth] in framework/audio):
## - channel state lives in packed arrays, not one Dictionary per channel;
## - the buffer is rendered in segments between tracker ticks, one channel at a
##   time, so the waveform is chosen once per segment instead of once per sample;
## - a one-pole gain ramp removes clicks on note start and cut;
## - noise is a 15-bit LFSR (NES-style), clocked by the note's pitch, so it is
##   deterministic and sounds the same on every play;
## - a soft limiter replaces dividing by the channel count.
##
## render() can feed an AudioStreamGenerator live (editor), or render a whole
## song or sound effect into a buffer once (games).

enum Wave { SQUARE, PULSE25, TRIANGLE, SAW, SINE, NOISE }
const WAVE_IDS := {"square": Wave.SQUARE, "pulse25": Wave.PULSE25, "triangle": Wave.TRIANGLE,
	"saw": Wave.SAW, "sine": Wave.SINE, "noise": Wave.NOISE}
const RAMP := 0.02  # gain smoothing per sample (about 2 ms at 22 kHz)

var sample_hz := 22050.0
var bpm := 125.0
var speed := 6
var pattern: Array
var instruments: Array
var current_row := 0
var tick := 0

var _samples_per_tick := 0
var _countdown := 0
var _n := 0
var _wave := PackedInt32Array()
var _phase := PackedFloat64Array()
var _inc := PackedFloat64Array()
var _base_note := PackedFloat64Array()
var _gain := PackedFloat64Array()
var _target := PackedFloat64Array()
var _decay := PackedFloat64Array()
var _lfsr := PackedInt32Array()
var _effect: Array = []
var _effect_param := PackedInt32Array()


func _init(p_pattern: Array, p_instruments: Array, p_sample_hz: float) -> void:
	pattern = p_pattern
	instruments = p_instruments
	sample_hz = p_sample_hz
	_samples_per_tick = int((2.5 / bpm) * sample_hz)
	_n = pattern[0].size()
	for arr in [_wave, _lfsr, _effect_param]:
		arr.resize(_n)
	for arr in [_phase, _inc, _base_note, _gain, _target, _decay]:
		arr.resize(_n)
	_effect.resize(_n)
	for c in _n:
		_lfsr[c] = 1
		_decay[c] = 1.0
		_effect[c] = ""
	_process_row()


func render(frames: int) -> PackedVector2Array:
	var mix := PackedFloat32Array()
	mix.resize(frames)
	var pos := 0
	while pos < frames:
		if _countdown <= 0:
			_countdown = _samples_per_tick
			_advance_tick()
		var count := mini(_countdown, frames - pos)
		for c in _n:
			if _target[c] > 0.0 or _gain[c] > 0.0001:
				_render_channel(c, mix, pos, count)
		pos += count
		_countdown -= count
	var out := PackedVector2Array()
	out.resize(frames)
	for i in frames:
		var x: float = mix[i]
		x = x / (1.0 + absf(x) * 0.6)  # soft limiter
		out[i] = Vector2(x, x)
	return out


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
		Wave.NOISE:
			var reg: int = _lfsr[c]
			var out := g if reg & 1 else -g
			for i in range(start, end):
				mix[i] += out if reg & 1 else -out
				ph += inc
				if ph >= 1.0:
					ph -= 1.0
					var bit := (reg ^ (reg >> 1)) & 1
					reg = (reg >> 1) | (bit << 14)
				t *= decay
				g += (t - g) * RAMP
				out = g
			_lfsr[c] = reg
	_phase[c] = ph
	_gain[c] = g
	_target[c] = t


func _advance_tick() -> void:
	tick += 1
	if tick >= speed:
		tick = 0
		current_row = (current_row + 1) % pattern.size()
		_process_row()
	else:
		_process_tick_effects()


func _process_row() -> void:
	var row: Array = pattern[current_row]
	for c in _n:
		var cell: Array = row[c]
		var note: int = cell[0]
		if note > 0:
			var inst: Dictionary = instruments[cell[1]]
			_wave[c] = WAVE_IDS.get(inst["wave"], Wave.SQUARE)
			_base_note[c] = note
			_set_pitch(c, note)
			_phase[c] = 0.0
			_target[c] = inst["vol"]
			var d: float = inst.get("decay", 0.0)
			_decay[c] = exp(-d / sample_hz) if d > 0.0 else 1.0
		elif note < 0:
			_target[c] = 0.0
		_effect[c] = cell[2]
		_effect_param[c] = cell[3]


## Per-tick effects: arpeggio and pitch slide (vibrato and volume slide go here too).
func _process_tick_effects() -> void:
	for c in _n:
		match _effect[c]:
			"arp":
				var p: int = _effect_param[c]
				var offsets := [0, (p >> 4) & 0xF, p & 0xF]
				_set_pitch(c, _base_note[c] + offsets[tick % 3])
			"slide":
				_base_note[c] += float(_effect_param[c]) / speed
				_set_pitch(c, _base_note[c])


func _set_pitch(c: int, note: float) -> void:
	var hz := 440.0 * pow(2.0, (note - 69.0) / 12.0)
	if _wave[c] == Wave.NOISE:
		hz *= 40.0  # noise is clocked much faster than its "note"
	_inc[c] = hz / sample_hz
