class_name SoundRenderer
extends RefCounted
## Turns a [SoundFormat] sound into an AudioStreamWAV. [SoundClip] does it for
## recordings; the rest of this is about sounds made of waves and noise. Games render their sounds
## once, when they load; the Sounds page renders on every change.
##
## Pitch, brightness and volume are worked out once per block of samples. The
## result is scaled so its peak is the sound's volume, because muffling and
## mixing change the level a lot.
##
## Loops repeat exactly: the length is a whole number of blocks, wobble and
## swell fit a whole number of times, and the pitch is nudged (by less than one
## cycle over the whole loop) so the wave ends where it began. The filter has a
## memory, so a loop is rendered twice and the second pass is kept.

const SAMPLE_HZ := 22050
const BLOCK := 32
## The shortest ramps, against clicks.
const MIN_RAMP := 0.002
## Noise is clocked this much faster than its note, as in [TrackerSynth].
const NOISE_CLOCK := 40.0
const CACHE_SIZE := 96

static var _cache: Dictionary = {}


## Renders a prepared sound. Results are cached, so a playtest restart is instant.
static func render(sound: Dictionary) -> AudioStreamWAV:
	var values := [sound["loop"], sound["wave"]]
	for key in SoundFormat.PARAMS:
		values.append(float(sound[key]))
	var recorded := SoundFormat.is_recording(sound)
	if recorded:
		values.append_array([sound["recording"].md5_text(), float(sound["start"]), float(sound["end"]), float(sound["shift"])])
	var key := var_to_str(values)
	if not _cache.has(key):
		var stream := SoundClip.render(sound) if recorded else _render_made(sound)
		while _cache.size() >= CACHE_SIZE:
			_cache.erase(_cache.keys()[0])
		_cache[key] = stream
	return _cache[key]


static func _render_made(sound: Dictionary) -> AudioStreamWAV:
	var samples := render_samples(sound)
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(samples[i] * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_HZ
	stream.data = data
	if sound["loop"]:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream


## A made sound as samples from -1 to 1.
static func render_samples(sound: Dictionary) -> PackedFloat32Array:
	var loop: bool = sound["loop"]
	var length := SoundFormat.seconds(sound) if loop else maxf(SoundFormat.seconds(sound), 2.0 * MIN_RAMP)
	var blocks := maxi(2, ceili(length * SAMPLE_HZ / BLOCK))
	var frames := blocks * BLOCK
	var incs := _pitches(sound, blocks)
	var gains := _gains(sound, blocks)
	var mix := PackedFloat32Array()
	mix.resize(frames)
	var noise := float(sound["noise"])
	var tone := 1.0 - noise
	var bright := float(sound["bright"])
	var bright_end := float(sound["bright_end"])
	var low1 := 0.0
	var low2 := 0.0
	for keep in ([false, true] if loop else [true]):
		var phase := 0.0
		var clock := 0.0
		var reg := 1
		var held := 1.0
		for b in blocks:
			var inc := incs[b]
			var noise_inc := minf(inc * NOISE_CLOCK, 1.0)
			var at := b * BLOCK
			if tone > 0.0:
				_add_wave(mix, at, sound["wave"], phase, inc, tone)
				phase = fposmod(phase + inc * BLOCK, 1.0)
			if noise > 0.0:
				for i in range(at, at + BLOCK):
					clock += noise_inc
					if clock >= 1.0:
						clock -= 1.0
						reg = (reg >> 1) | (((reg ^ (reg >> 1)) & 1) << 14)
						held = noise if reg & 1 else -noise
					mix[i] += held
			var x := lerpf(bright, bright_end, b / float(blocks))
			if x < 0.995:
				var a := 1.0 - exp(-TAU * 60.0 * pow(2.0, x * 7.5) / SAMPLE_HZ)
				for i in range(at, at + BLOCK):
					low1 += (mix[i] - low1) * a
					low2 += (low1 - low2) * a
					mix[i] = low2
			else:
				low1 = mix[at + BLOCK - 1]
				low2 = low1
		if not keep:
			mix.fill(0.0)
	var peak := 0.0
	for b in blocks:
		var g := gains[b]
		var step := (gains[b + 1] - g) / BLOCK
		for i in range(b * BLOCK, (b + 1) * BLOCK):
			mix[i] *= g
			g += step
			peak = maxf(peak, absf(mix[i]))
	if peak > 0.0:
		var scale := float(sound["volume"]) / peak
		for i in frames:
			mix[i] *= scale
	return mix


## Wave cycles per sample, for every block.
static func _pitches(sound: Dictionary, blocks: int) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(blocks)
	var total := 0.0
	var wobble_speed := _speed(sound, "wobble_speed", blocks)
	for b in blocks:
		var t := b * BLOCK / float(SAMPLE_HZ)
		var note := lerpf(sound["pitch"], sound["pitch_end"], minf(t / float(sound["slide"]), 1.0))
		if t >= float(sound["jump_at"]):
			note += float(sound["jump"])
		note += sin(t * wobble_speed * TAU) * float(sound["wobble"])
		out[b] = minf(440.0 * pow(2.0, (note - 69.0) / 12.0) / SAMPLE_HZ, 0.49)
		total += out[b] * BLOCK
	if sound["loop"]:
		var fit := maxf(1.0, roundf(total)) / total
		for b in blocks:
			out[b] *= fit
	return out


## Volume at the start of every block, and at the end of the last one.
static func _gains(sound: Dictionary, blocks: int) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(blocks + 1)
	var end := blocks * BLOCK / float(SAMPLE_HZ)
	var attack := maxf(float(sound["attack"]), MIN_RAMP)
	var fade := maxf(float(sound["fade"]), MIN_RAMP)
	var swell := float(sound["swell"])
	var swell_speed := _speed(sound, "swell_speed", blocks)
	for b in blocks + 1:
		var t := b * BLOCK / float(SAMPLE_HZ)
		var g := 1.0
		if not sound["loop"]:
			# Fading in a curve sounds more natural than a straight line.
			g = minf(t / attack, 1.0) * pow(clampf((end - t) / fade, 0.0, 1.0), 2.0)
		out[b] = g * (1.0 - swell * (0.5 - 0.5 * cos(t * swell_speed * TAU)))
	return out


## A wobble or swell speed. In a loop it fits a whole number of times.
static func _speed(sound: Dictionary, key: String, blocks: int) -> float:
	var speed := float(sound[key])
	if not sound["loop"]:
		return speed
	var length := blocks * BLOCK / float(SAMPLE_HZ)
	return maxf(1.0, roundf(speed * length)) / length


static func _add_wave(mix: PackedFloat32Array, at: int, wave: String, ph: float, inc: float, g: float) -> void:
	match wave:
		"triangle":
			for i in range(at, at + BLOCK):
				mix[i] += g * (4.0 * absf(ph - 0.5) - 1.0)
				ph += inc
				if ph >= 1.0: ph -= 1.0
		"saw":
			for i in range(at, at + BLOCK):
				mix[i] += g * (2.0 * ph - 1.0)
				ph += inc
				if ph >= 1.0: ph -= 1.0
		"sine":
			for i in range(at, at + BLOCK):
				mix[i] += g * sin(ph * TAU)
				ph += inc
		_:
			var duty: float = {"square": 0.5, "pulse25": 0.25, "pulse12": 0.125}[wave]
			# Centred on zero, so narrow pulses do not thump when they start.
			var high := g * (2.0 - 2.0 * duty)
			var low := -g * 2.0 * duty
			for i in range(at, at + BLOCK):
				mix[i] += high if ph < duty else low
				ph += inc
				if ph >= 1.0: ph -= 1.0
