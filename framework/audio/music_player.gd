class_name MusicPlayer
extends Node
## Plays a game's song from pre-rendered sections. Every runtime (arcade now,
## pinball later) hosts one. Game logic never touches it directly: rules emit
## "music" events and the runtime hands them to [method handle_event].
##
## Music events: {"op": "section", "section": name, "switch": one of SWITCH_TIMES},
## {"op": "stop"}, {"op": "speed", "percent": 50..200}.
##
## A switch can wait for the music: the old section then plays on to the end of
## its beat, bar or pattern, and the new one starts exactly there. The player
## does this by joining the two recordings into one stream, so the timing does
## not depend on the frame rate.

signal section_changed(section: String)

const SWITCH_TIMES := ["now", "beat", "bar", "pattern"]

var song: Dictionary = {}
## The section chosen last, or "" when silent. While a switch waits for its
## beat, bar or pattern, the one before is still heard (see [method is_switching]).
var current_section := ""
## The section to play when the game starts (or resumes after a switch while paused).
var start_section := ""
var volume_db := -4.0:
	set(v):
		volume_db = v
		if _player:
			_player.volume_db = v

var _streams: Dictionary = {}
var _player: AudioStreamPlayer
var _active := false
## Frame of the playing stream where current_section starts. Above 0 when the
## stream begins with the rest of the section before it.
var _join := 0
## Seconds of the stream played, by the system clock (see [method _seconds]).
var _clock := 0.0
var _clock_read_at := 0


func _ready() -> void:
	_ensure_player()


## Loads a song and renders its sections. Returns readable errors, or an empty list.
## [param used]: the sections the game can start, so the others need no
## rendering of their own ([] = all). A section a used one leads on to plays as
## part of it.
func load_song(p_song: Dictionary, p_start_section: String = "", used: Array = []) -> PackedStringArray:
	var result := SongFormat.prepare(p_song)
	if not result.ok():
		return result.errors
	song = result.document
	_streams = SongRenderer.render_all(song, SongRenderer.SAMPLE_HZ, used)
	start_section = p_start_section if _streams.has(p_start_section) else String(song["sections"][0]["name"])
	return PackedStringArray()


func has_song() -> bool:
	return not _streams.is_empty()


## Starts the music at [member start_section].
func start() -> void:
	_active = true
	play_section(start_section)


func play_section(section_name: String) -> void:
	if not _streams.has(section_name):
		return
	if not _active:
		# Before the game starts, a rule's choice becomes the starting section.
		start_section = section_name
		return
	_ensure_player()
	_play(section_name, _streams[section_name], 0)


## Goes on to a section at the next beat, bar or end of the pattern (see SWITCH_TIMES).
func switch_section(section_name: String, when: String) -> void:
	if not _streams.has(section_name):
		return
	if is_switching() and section_name == current_section and when != "now":
		return
	var at := -1
	if when != "now" and _active and current_section != "" and _player.playing:
		at = _next_switch_frame(when)
	if at < 0:
		play_section(section_name)
		return
	var from := _frame()
	var before: AudioStreamWAV = _player.stream
	var after: AudioStreamWAV = _streams[section_name]
	var joined := AudioStreamWAV.new()
	joined.format = after.format
	joined.mix_rate = after.mix_rate
	joined.stereo = after.stereo
	var data := before.data.slice(from * 2, at * 2)  # mono, 16 bits
	data.append_array(after.data)
	joined.data = data
	joined.loop_mode = after.loop_mode
	joined.loop_begin = after.loop_begin + at - from
	joined.loop_end = after.loop_end + at - from
	_play(section_name, joined, at - from)


## True while the section before is still playing on to its beat, bar or pattern end.
func is_switching() -> bool:
	return current_section != "" and _player != null and _player.playing and _frame() < _join


func _play(section_name: String, stream: AudioStreamWAV, join: int) -> void:
	current_section = section_name
	_join = join
	_player.stream = stream
	_player.play()
	_clock = 0.0
	_clock_read_at = Time.get_ticks_usec()
	section_changed.emit(section_name)


## Seconds the stream has played, at its own speed. Browsers report the
## position of a playing sample late, by up to 160 ms after the first sound, so
## web games go by the clock.
func _seconds() -> float:
	if not OS.has_feature("web"):
		return _player.get_playback_position()
	_advance_clock()
	return _clock


## Call before the speed or the pause changes.
func _advance_clock() -> void:
	var now := Time.get_ticks_usec()
	if _player and not _player.stream_paused:
		_clock += (now - _clock_read_at) / 1000000.0 * _player.pitch_scale
	_clock_read_at = now


## The playing stream's position in frames.
func _frame() -> int:
	var stream: AudioStreamWAV = _player.stream
	var frame := roundi(_seconds() * stream.mix_rate)
	if stream.loop_mode != AudioStreamWAV.LOOP_DISABLED and frame >= stream.loop_end:
		frame = stream.loop_begin + (frame - stream.loop_begin) % (stream.loop_end - stream.loop_begin)
	return frame


## Where in the playing stream a new section can start, or -1 for right away.
func _next_switch_frame(when: String) -> int:
	var frame := _frame()
	if frame < _join:
		return _join  # a switch is already waiting: take its place
	var at := SongRenderer.next_boundary(song, SongFormat.find_section(song, current_section), frame - _join, when)
	return at + _join if at >= 0 else -1


func stop() -> void:
	current_section = ""
	if _player:
		_player.stop()


func set_paused(paused: bool) -> void:
	if _player:
		_advance_clock()
		_player.stream_paused = paused


func set_speed_percent(percent: float) -> void:
	_ensure_player()
	_advance_clock()
	_player.pitch_scale = clampf(percent / 100.0, 0.5, 2.0)


## Resets to the starting state (stopped, normal speed), keeping the rendered song.
func reset() -> void:
	stop()
	_active = false
	if _player:
		_player.pitch_scale = 1.0
		_player.stream_paused = false


func handle_event(data: Dictionary) -> void:
	match String(data.get("op", "")):
		"section":
			switch_section(String(data.get("section", "")), String(data.get("switch", "now")))
		"stop":
			if _active:
				stop()
			else:
				start_section = ""
		"speed":
			set_speed_percent(float(data.get("percent", 100)))


func _ensure_player() -> void:
	if _player:
		return
	_player = AudioStreamPlayer.new()
	_player.volume_db = volume_db
	_player.bus = &"Music"
	add_child(_player)
