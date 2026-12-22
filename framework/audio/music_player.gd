class_name MusicPlayer
extends Node
## Plays a game's song from pre-rendered sections. Every runtime (arcade now,
## pinball later) hosts one. Game logic never touches it directly: rules emit
## "music" events and the runtime hands them to [method handle_event].
##
## Music events: {"op": "section", "section": name}, {"op": "stop"},
## {"op": "speed", "percent": 50..200}.

signal section_changed(section: String)

var song: Dictionary = {}
## The section playing now, or "" when silent.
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
	current_section = section_name
	_player.stream = _streams[section_name]
	_player.play()
	section_changed.emit(section_name)


func stop() -> void:
	current_section = ""
	if _player:
		_player.stop()


func set_paused(paused: bool) -> void:
	if _player:
		_player.stream_paused = paused


func set_speed_percent(percent: float) -> void:
	_ensure_player()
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
			play_section(String(data.get("section", "")))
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
	add_child(_player)
