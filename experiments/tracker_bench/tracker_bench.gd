extends Control
## TrackerStudio performance test.
##
## 1. Offline: renders a few seconds of the demo song with each synth and
##    reports how much faster than real time it is (above 1x keeps up).
## 2. Live (after a click, since browsers start audio only after input):
##    plays the song through an AudioStreamGenerator for a few seconds per
##    setup, and counts buffer skips (audible dropouts) and fill time per frame.
##
## Run in the browser build, or from Godot: open this scene and press F6.

const OFFLINE_SECONDS := 4.0
const LIVE_SECONDS := 6.0

var _label: RichTextLabel
var _lines: PackedStringArray = PackedStringArray()
var _results: Array = []

var _live_queue: Array = []
var _live: Dictionary = {}
var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _waiting_for_click := false


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color("101225")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_label = RichTextLabel.new()
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.offset_left = 24
	_label.offset_top = 20
	_label.offset_right = -24
	_label.add_theme_font_size_override("normal_font_size", 16)
	_label.scroll_following = true
	add_child(_label)
	_say("[b]GameCrafters: TrackerStudio performance test[/b]   (%s, %s)" % [OS.get_name(), "web build" if OS.has_feature("web") else "native"])
	_say("Demo song: 16 rows, 125 BPM, square / pulse / triangle / noise drums, arpeggio and slide effects.")
	_say("")
	_run_offline.call_deferred()


func _say(line: String) -> void:
	_lines.append(line)
	_label.text = "\n".join(_lines)
	print(line.replace("[b]", "").replace("[/b]", ""))


# --- 1. Offline rendering --------------------------------------------------------

func _run_offline() -> void:
	_say("[b]1. Render ahead of time[/b] (what games would do: render once at load)")
	await get_tree().process_frame
	for setup in [
		["Direct port of the script", "naive", 22050, 4],
		["Direct port of the script", "naive", 44100, 4],
		["Optimized synth", "opt", 22050, 4],
		["Optimized synth", "opt", 44100, 4],
		["Optimized synth", "opt", 22050, 8],
	]:
		var synth = _make_synth(setup[1], setup[2], setup[3])
		var frames := int(OFFLINE_SECONDS * setup[2])
		var t0 := Time.get_ticks_usec()
		var rendered := 0
		while rendered < frames:
			synth.render(mini(4096, frames - rendered))
			rendered += 4096
		var cpu := (Time.get_ticks_usec() - t0) / 1e6
		var speedup := OFFLINE_SECONDS / maxf(cpu, 1e-6)
		var load := cpu / OFFLINE_SECONDS * 100.0
		_results.append({"phase": "offline", "synth": setup[1], "hz": setup[2], "channels": setup[3], "speedup": speedup, "cpu_percent": load})
		_say("  %-27s %5d Hz, %d ch:  %6.1fx real time  (%5.1f%% of one core while playing)" % [setup[0], setup[2], setup[3], speedup, load])
		await get_tree().process_frame
	_say("")
	_say("[b]2. Live playback[/b] through AudioStreamGenerator (what the editor would do)")
	# [name, synth, mix rate, channels, generator buffer seconds]
	_live_queue = [
		["Optimized synth", "opt", 22050, 4, 0.15],
		["Optimized synth", "opt", 22050, 8, 0.15],
		["Optimized synth", "opt", 22050, 8, 0.3],
		["Direct port of the script", "naive", 22050, 4, 0.15],
		["Direct port of the script", "naive", 22050, 4, 0.3],
	]
	if DisplayServer.get_name() == "headless":
		_say("  Skipped: no audio output in headless mode.")
		_finish()
		return
	_say("  Click anywhere (or press a key) to start the live test. It plays about %d seconds of sound." % int(LIVE_SECONDS * _live_queue.size()))
	_waiting_for_click = true


func _make_synth(kind: String, hz: int, channels: int):
	var pattern := TrackerDemoSong.pattern(channels)
	if kind == "naive":
		return NaiveTracker.new(pattern, hz)
	return BenchTrackerSynth.new(pattern, TrackerDemoSong.INSTRUMENTS, hz)


# --- 2. Live playback -----------------------------------------------------------

func _input(event: InputEvent) -> void:
	if _waiting_for_click and (event is InputEventMouseButton or event is InputEventKey) and event.is_pressed():
		_waiting_for_click = false
		_next_live()


func _next_live() -> void:
	if _player:
		_player.stop()
		_player.queue_free()
		_player = null
	if _live_queue.is_empty():
		_finish()
		return
	var setup: Array = _live_queue.pop_front()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = setup[2]
	gen.buffer_length = setup[4]
	_player = AudioStreamPlayer.new()
	# Web builds default to "sample" playback, which generators cannot use.
	_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	_player.stream = gen
	_player.volume_db = -6.0
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback()
	_live = {
		"name": setup[0], "kind": setup[1], "hz": setup[2], "channels": setup[3], "buffer": setup[4],
		"synth": _make_synth(setup[1], setup[2], setup[3]),
		"start": Time.get_ticks_msec(), "fill_usec": 0, "max_fill_usec": 0,
		"frames": 0, "max_frame_ms": 0.0, "startup_skips": -1, "last_frame": Time.get_ticks_usec(), "pushed": 0,
	}


func _process(_delta: float) -> void:
	if _live.is_empty() or _playback == null:
		return
	var now := Time.get_ticks_usec()
	var frame_ms := (now - int(_live["last_frame"])) / 1000.0
	_live["last_frame"] = now
	if _live["frames"] > 5:
		_live["max_frame_ms"] = maxf(_live["max_frame_ms"], frame_ms)
	var t0 := Time.get_ticks_usec()
	var available := _playback.get_frames_available()
	if available > 0:
		_playback.push_buffer(_live["synth"].render(available))
		_live["pushed"] += available
	var spent := Time.get_ticks_usec() - t0
	_live["fill_usec"] += spent
	_live["max_fill_usec"] = maxi(_live["max_fill_usec"], spent)
	_live["frames"] += 1
	# Skips during the first half second are start-up (the buffer starts empty), not dropouts.
	if _live["startup_skips"] < 0 and Time.get_ticks_msec() - int(_live["start"]) >= 500:
		_live["startup_skips"] = _playback.get_skips()
	if Time.get_ticks_msec() - int(_live["start"]) >= LIVE_SECONDS * 1000:
		var skips: int = _playback.get_skips() - maxi(_live["startup_skips"], 0)
		var seconds := (Time.get_ticks_msec() - int(_live["start"])) / 1000.0
		var avg_fill: float = _live["fill_usec"] / 1000.0 / maxf(_live["frames"], 1)
		var fps: float = _live["frames"] / seconds
		_results.append({"phase": "live", "synth": _live["kind"], "hz": _live["hz"], "channels": _live["channels"], "buffer_s": _live["buffer"],
			"skips": skips, "avg_fill_ms": avg_fill, "max_fill_ms": _live["max_fill_usec"] / 1000.0, "fps": fps,
			"max_frame_ms": _live["max_frame_ms"], "audio_seconds": _live["pushed"] / float(_live["hz"])})
		_say("  %-27s %5d Hz, %d ch, %3d ms buffer:  %s,  fill %.2f ms avg / %.2f ms max per frame,  %.0f FPS (worst frame %.1f ms)" % [
			_live["name"], _live["hz"], _live["channels"], int(_live["buffer"] * 1000),
			"no dropouts" if skips == 0 else "%d buffer skips (audible dropouts)" % skips,
			avg_fill, _live["max_fill_usec"] / 1000.0, fps, _live["max_frame_ms"]])
		_live = {}
		_next_live.call_deferred()


func _finish() -> void:
	_say("")
	_say("Done.")
	print("TRACKER_BENCH_RESULTS " + JSON.stringify(_results))
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.trackerBenchResults = %s;" % JSON.stringify(_results), true)
	if DisplayServer.get_name() == "headless":
		get_tree().quit()
