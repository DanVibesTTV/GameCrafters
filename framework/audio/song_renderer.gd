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
	var sections: Array = song["sections"]
	var max_frames := int(MAX_SECONDS * sample_hz)
	var started_at := {}
	var data := PackedByteArray()
	var frames := 0
	var current := section_index
	while true:
		started_at[current] = frames
		var n := SongFormat.section_frames(song, current, sample_hz)
		if frames + n > max_frames:
			break
		data.append_array(synth.render_pcm16(n))
		frames += n
		var next := SongFormat.find_section(song, String(sections[current].get("next", "")))
		if next < 0:
			data.append_array(synth.render_pcm16(int(TAIL_SECONDS * sample_hz)))
			break
		if started_at.has(next):
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = started_at[next]
			stream.loop_end = frames
			break
		current = next
	stream.data = data
	return stream


static func clear_cache() -> void:
	_cache.clear()
	_cache_order.clear()
