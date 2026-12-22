class_name SongRenderer
extends RefCounted
## Pre-renders songs for games. Games never synthesize live: when a game loads,
## each section of its song is rendered once into an AudioStreamWAV, with its
## loop point set so the music repeats without gaps.
##
## A section renders together with the sections that follow it ("next"), until
## the chain comes back to a section it already played. That section becomes
## the loop start. So "intro -> loop -> loop" renders intro + loop and loops the
## second part, and "boss -> boss" renders boss and loops all of it.

const SAMPLE_HZ := 22050
## Longest stretch rendered for one section chain.
const MAX_SECONDS := 300.0
## Silence after a section that stops, so the last notes can fade.
const TAIL_SECONDS := 0.5
const CACHE_SIZE := 4

## song hash -> { section name: AudioStreamWAV }
static var _cache: Dictionary = {}
static var _cache_order: Array = []


## Renders a prepared song's sections, or just the ones named in [param only].
## Returns { section name: AudioStreamWAV }. Results are cached, so replaying the
## same song (a playtest restart) is instant.
static func render_all(song: Dictionary, sample_hz: int = SAMPLE_HZ, only: Array = []) -> Dictionary:
	var key := "%d:%d:%s" % [hash(JSON.stringify(song)), sample_hz, only]
	if _cache.has(key):
		return _cache[key]
	var out := {}
	for i in song["sections"].size():
		var name := String(song["sections"][i]["name"])
		if only.is_empty() or name in only:
			out[name] = render_section(song, i, sample_hz)
	_cache[key] = out
	_cache_order.append(key)
	while _cache_order.size() > CACHE_SIZE:
		_cache.erase(_cache_order.pop_front())
	return out


static func render_section(song: Dictionary, section_index: int, sample_hz: int = SAMPLE_HZ) -> AudioStreamWAV:
	var synth := TrackerSynth.new(song, sample_hz)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_hz
	stream.stereo = false
	if not synth.play_section(section_index):
		return stream
	var chain := _chain(song, section_index, sample_hz)
	var data := synth.render_pcm16(chain["frames"])
	if chain["loop_begin"] >= 0:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = chain["loop_begin"]
		stream.loop_end = chain["frames"]
	elif chain["ends"]:
		data.append_array(synth.render_pcm16(int(TAIL_SECONDS * sample_hz)))
	stream.data = data
	return stream


## The sections a rendered stream plays, starting with [param section_index]:
## {"sections": indices, "frames": length, "loop_begin": frame or -1,
## "ends": true when the music stops by itself}.
static func _chain(song: Dictionary, section_index: int, sample_hz: int) -> Dictionary:
	var out := {"sections": [], "frames": 0, "loop_begin": -1, "ends": false}
	var started_at := {}
	var current := section_index
	while true:
		var n := SongFormat.section_frames(song, current, sample_hz)
		if out["frames"] + n > int(MAX_SECONDS * sample_hz):
			return out
		started_at[current] = out["frames"]
		out["sections"].append(current)
		out["frames"] += n
		current = SongFormat.find_section(song, String(song["sections"][current].get("next", "")))
		if current < 0:
			out["ends"] = true
			return out
		if started_at.has(current):
			out["loop_begin"] = started_at[current]
			return out
	return out


## The first frame after [param frame] where a new beat, bar or pattern starts
## in the stream rendered for a section, or where the music ends. Returns -1
## past the end.
static func next_boundary(song: Dictionary, section_index: int, frame: int, unit: String, sample_hz: int = SAMPLE_HZ) -> int:
	var row := SongFormat.row_frames(song, sample_hz)
	var start := 0
	for s in _chain(song, section_index, sample_hz)["sections"]:
		for p in song["sections"][s]["order"]:
			var length := SongFormat.pattern_rows(song, p) * row
			if frame < start + length:
				# Beats and bars count from the pattern's first row, as in the grid.
				var step: int = {"beat": SongFormat.ROWS_PER_BEAT * row, "bar": SongFormat.ROWS_PER_BAR * row}.get(unit, length)
				return start + mini(((frame - start) / step + 1) * step, length)
			start += length
	return -1


static func clear_cache() -> void:
	_cache.clear()
	_cache_order.clear()
