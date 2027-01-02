class_name SoundClip
extends RefCounted
## Recordings (WAV, MP3, OGG) as sounds. A file is turned into one kind of audio
## when it is imported, mono at 44.1 kHz and packed as QOA (about 18 KB a
## second), and that is what a sound carries in "recording", as Base64 text.
## Everything after that works the same for every kind of file.
##
## The engine does the work on whole recordings: it decodes, mixes to mono, finds
## the peak and packs. Script loops over samples would take seconds in a browser.

const SAMPLE_HZ := 44100
## The longest part of a recording that a sound can play and keep.
const MAX_SECONDS := 10.0
## Longer files are cut off here when they are opened, before trimming.
const MAX_IMPORT_SECONDS := 60.0
const MAX_IMPORT_BYTES := 40 * 1024 * 1024
const MIN_SECONDS := 0.02
## All recordings of one game together, so its file stays small (about 5 MB).
const MAX_GAME_SECONDS := 300.0
const AUDIO_EXTENSIONS := ["wav", "mp3", "ogg"]

## QOA: a file header, then frames of up to 5120 samples in slices of 20.
const QOA_MAGIC := "qoaf"
const QOA_HEADER := 8
const QOA_FRAME_SAMPLES := 5120
const QOA_FRAME_HEADER := 24
const QOA_SLICE_SAMPLES := 20
const QOA_SLICE_BYTES := 8
## Silent frames the engine's playback starts with, for its smoothing between samples.
const LEAD_IN := 2
## Quieter than this, compared to the loudest moment, counts as silence.
const SILENCE := 0.02

## Recording (as a short key) -> its seconds: editors check games on every edit.
static var _seconds: Dictionary = {}


## True if the bytes look like an audio file, whatever the file is called.
static func is_audio(bytes: PackedByteArray) -> bool:
	return _kind(bytes) != ""


## Opens an audio file: {"recording", "start", "end", "cut"}. Start and end
## leave out the silence around the sound, and "cut" says that the file was
## longer than [constant MAX_IMPORT_SECONDS]. {} if it can't be opened; the
## reason goes to [param errors].
static func import_file(bytes: PackedByteArray, errors: PackedStringArray) -> Dictionary:
	if bytes.size() > MAX_IMPORT_BYTES:
		errors.append("The file is bigger than %d MB." % (MAX_IMPORT_BYTES / 1024 / 1024))
		return {}
	var stream: AudioStream
	match _kind(bytes):
		"wav":
			stream = AudioStreamWAV.load_from_buffer(_plain_wav(bytes))
			if stream:
				(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_DISABLED
		"mp3":
			stream = AudioStreamMP3.load_from_buffer(bytes)
		"ogg":
			if _find(bytes, "OpusHead", 256) >= 0:
				errors.append("This is an Opus recording. Save it as WAV, MP3 or OGG Vorbis and try again.")
				return {}
			stream = AudioStreamOggVorbis.load_from_buffer(bytes)
		_:
			errors.append("Only WAV, MP3 and OGG files can be opened.")
			return {}
	var length := stream.get_length() if stream else 0.0
	if length < MIN_SECONDS:
		errors.append("There is no sound in this file, or its kind of audio is not supported. Try to save it as a normal WAV or MP3 file.")
		return {}
	var frames := _decode(stream, minf(length, MAX_IMPORT_SECONDS))
	var plain := _to_wav(frames, true, false)
	var loud := _loud_part(plain.data)
	if loud == Vector2i.ZERO:
		errors.append("This file is silent.")
		return {}
	var total := plain.data.size() / 2 / float(SAMPLE_HZ)
	var start := snappedf(maxf(0.0, loud.x / float(SAMPLE_HZ) - 0.005), 0.001)
	var end := minf(total, loud.y / float(SAMPLE_HZ) + 0.05)
	end = snappedf(clampf(end, start + MIN_SECONDS, start + MAX_SECONDS), 0.001)
	if end > total:
		end = total
		start = maxf(0.0, minf(start, end - MIN_SECONDS))
	return {"recording": Marshalls.raw_to_base64(_to_wav(frames, true, true).data), "start": start, "end": end,
		"cut": length > MAX_IMPORT_SECONDS}


## Seconds of audio in a recording, trimmed parts included. 0 if it is broken:
## games come from other people, and the engine trusts the numbers in the data.
static func seconds(recording: String) -> float:
	var key := Vector2i(recording.hash(), recording.length())
	if not _seconds.has(key):
		_seconds[key] = _checked_frames(Marshalls.base64_to_raw(recording)) / float(SAMPLE_HZ) if _is_base64(recording) else 0.0
	return _seconds[key]


## The recording as 16-bit samples, trimmed parts included, for the waveform.
static func samples(recording: String) -> PackedByteArray:
	return _to_wav(_open(recording), false, false).data


## The part of a recording a sound plays, with its fades, at its volume. Its
## pitch is the speed it plays at, so a higher one is also shorter.
static func render(sound: Dictionary) -> AudioStreamWAV:
	var frames := _part(sound["recording"], sound["start"], sound["end"])
	if not sound["loop"]:
		_fade(frames, float(sound["attack"]), float(sound["fade"]))
	# Twice through the engine: once to bring the peak to full, once to the volume.
	var full := _to_wav(frames, true, false)
	var volume := float(sound["volume"])
	var stream := _to_wav(Transform2D(Vector2(volume, 0), Vector2(0, volume), Vector2.ZERO) * _exact(full, full.data.size() / 2), false, false)
	stream.mix_rate = roundi(SAMPLE_HZ * speed(sound))
	if sound["loop"]:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = stream.data.size() / 2
	return stream


## How many times faster than recorded a sound plays.
static func speed(sound: Dictionary) -> float:
	return pow(2.0, float(sound["shift"]) / 12.0)


## Drops what was trimmed off a recording that is too long to keep. Shorter
## ones stay whole, so their trim can still be changed later.
static func fit(sound: Dictionary) -> void:
	if seconds(sound["recording"]) <= MAX_SECONDS:
		return
	var part := _to_wav(_part(sound["recording"], sound["start"], sound["end"]), true, true)
	sound["recording"] = Marshalls.raw_to_base64(part.data)
	sound["start"] = 0.0
	sound["end"] = seconds(sound["recording"])


static func _part(recording: String, start: float, end: float) -> PackedVector2Array:
	var frames := _open(recording)
	return frames.slice(roundi(start * SAMPLE_HZ), roundi(end * SAMPLE_HZ))


static func _open(recording: String) -> PackedVector2Array:
	var data := Marshalls.base64_to_raw(recording)
	var count := _checked_frames(data)
	if count == 0:
		return PackedVector2Array([Vector2.ZERO])
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_QOA
	stream.mix_rate = SAMPLE_HZ
	stream.data = data
	return _exact(stream, count)


## Every frame of a recording at [constant SAMPLE_HZ], exactly. Playback starts with
## [constant LEAD_IN] silent frames and stops as many short of the end, which left a
## gap in loops. So this skips them, and lets the stream repeat to get to its end.
static func _exact(stream: AudioStreamWAV, count: int) -> PackedVector2Array:
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = count
	return _decode(stream, (count + LEAD_IN) / float(SAMPLE_HZ)).slice(LEAD_IN)


## Any stream as frames at [constant SAMPLE_HZ].
static func _decode(stream: AudioStream, length: float) -> PackedVector2Array:
	var playback := stream.instantiate_playback()
	playback.start(0.0)
	# Playback works at the device's rate, so the scale brings it to ours. A hair
	# more keeps rounding from making it a tiny bit too slow.
	return playback.mix_audio(AudioServer.get_mix_rate() / SAMPLE_HZ * 1.000001, roundi(length * SAMPLE_HZ))


## Frames as a mono recording. [param loudest]: scaled so its peak is full.
static func _to_wav(frames: PackedVector2Array, loudest: bool, pack: bool) -> AudioStreamWAV:
	var data := frames.to_byte_array()
	var head := StreamPeerBuffer.new()
	head.put_data("RIFF".to_ascii_buffer())
	head.put_u32(36 + data.size())
	head.put_data("WAVEfmt ".to_ascii_buffer())
	head.put_u32(16)
	head.put_u16(3)  # floats
	head.put_u16(2)
	head.put_u32(SAMPLE_HZ)
	head.put_u32(SAMPLE_HZ * 8)
	head.put_u16(8)
	head.put_u16(32)
	head.put_data("data".to_ascii_buffer())
	head.put_u32(data.size())
	return AudioStreamWAV.load_from_buffer(head.data_array + data, {
		"force/mono": true, "edit/normalize": loudest, "edit/trim": false,
		"edit/loop_mode": 1, "compress/mode": 2 if pack else 0})


## Fades in and out, with at least the shortest ramps against clicks.
static func _fade(frames: PackedVector2Array, attack: float, fade: float) -> void:
	var size := frames.size()
	var rise := maxi(1, roundi(maxf(attack, SoundRenderer.MIN_RAMP) * SAMPLE_HZ))
	for i in mini(rise, size):
		frames[i] *= i / float(rise)
	var fall := maxi(1, roundi(maxf(fade, SoundRenderer.MIN_RAMP) * SAMPLE_HZ))
	for i in mini(fall, size):
		var g := i / float(fall)
		frames[size - 1 - i] *= g * g


## First and last sample that is not silent, or zero.
static func _loud_part(data: PackedByteArray) -> Vector2i:
	const STEP := 4
	var limit := int(SILENCE * 32767.0)
	var count := data.size() / 2
	for i in range(0, count, STEP):
		if absi(data.decode_s16(i * 2)) > limit:
			for j in range(count - 1, i - 1, -STEP):
				if absi(data.decode_s16(j * 2)) > limit:
					return Vector2i(i, j + 1)
			return Vector2i(i, i + 1)
	return Vector2i.ZERO


## Samples in a packed recording, or 0 if any of its sizes is off.
static func _checked_frames(data: PackedByteArray) -> int:
	if data.size() < QOA_HEADER or not _has(data, 0, QOA_MAGIC):
		return 0
	var total := _big_endian(data, 4, 4)
	var at := QOA_HEADER
	var left := total
	while left > 0:
		var count := mini(left, QOA_FRAME_SAMPLES)
		var bytes := QOA_FRAME_HEADER + ceili(count / float(QOA_SLICE_SAMPLES)) * QOA_SLICE_BYTES
		if at + bytes > data.size() or data[at] != 1 or _big_endian(data, at + 1, 3) != SAMPLE_HZ \
				or _big_endian(data, at + 4, 2) != count or _big_endian(data, at + 6, 2) != bytes:
			return 0
		at += bytes
		left -= count
	return total if at == data.size() else 0


static func _big_endian(data: PackedByteArray, at: int, count: int) -> int:
	var n := 0
	for i in count:
		n = n << 8 | data[at + i]
	return n


static func _is_base64(text: String) -> bool:
	return not text.is_empty() and text.length() % 4 == 0


static func _kind(bytes: PackedByteArray) -> String:
	if bytes.size() < 12:
		return ""
	if _has(bytes, 0, "RIFF") and _has(bytes, 8, "WAVE"):
		return "wav"
	if _has(bytes, 0, "OggS"):
		return "ogg"
	# MP3: a tag, or straight away a frame of layer 3.
	if _has(bytes, 0, "ID3") or (bytes[0] == 0xff and bytes[1] & 0xe6 == 0xe2):
		return "mp3"
	return ""


## Many programs save WAV files with an "extensible" header, which the engine
## refuses although the audio inside is ordinary. This names the kind inside.
static func _plain_wav(bytes: PackedByteArray) -> PackedByteArray:
	var at := 12
	while at + 8 <= bytes.size():
		var size := bytes.decode_u32(at + 4)
		if _has(bytes, at, "fmt "):
			if size >= 40 and at + 34 <= bytes.size() and bytes.decode_u16(at + 8) == 0xfffe:
				var out := bytes.duplicate()
				out.encode_u16(at + 8, bytes.decode_u16(at + 32))
				return out
			break
		at += 8 + size + size % 2
	return bytes


static func _has(bytes: PackedByteArray, at: int, text: String) -> bool:
	return bytes.slice(at, at + text.length()) == text.to_ascii_buffer()


static func _find(bytes: PackedByteArray, text: String, within: int) -> int:
	return bytes.slice(0, within).hex_encode().find(text.to_ascii_buffer().hex_encode())
