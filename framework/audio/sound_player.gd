class_name SoundPlayer
extends Node
## Plays a game's sound effects over its music. Every runtime (arcade now,
## pinball later) hosts one, next to its [MusicPlayer].
##
## One-shots share a fixed number of voices. A sound that starts again within a
## few ticks is skipped, one sound can only take a few voices, and when all are
## busy the oldest gives way, so a screen full of explosions stays clear.
## Loops each have a named place ("background", "ship") and fade in and out.

const VOICES := 12
const VOICES_PER_SOUND := 3
## A repeated sound waits at least this many game ticks (60 a second).
const REPEAT_TICKS := 3
## As loud as [MusicPlayer], which leaves room for both at once without clipping.
const VOLUME_DB := -5.5

## Sound id -> {stream, vary, attack, fade}
var _sounds: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
## What each voice plays: {id, order}
var _voice_info: Array[Dictionary] = []
var _order := 0
var _tick := 0
var _last_tick: Dictionary = {}
## Place -> {id, player, on, level}
var _loops: Dictionary = {}
var _active := false
## One-shots asked for before the game starts.
var _waiting: Array = []
var _paused := false


## Renders the sounds a game uses. [param assets]: sound id -> sound. Broken
## sounds are left out and named in the returned list.
func load_sounds(assets: Dictionary, ids: Array) -> PackedStringArray:
	var errors := PackedStringArray()
	for id in ids:
		if typeof(assets.get(id)) != TYPE_DICTIONARY:
			errors.append("Sound \"%s\" is missing." % id)
			continue
		var result := SoundFormat.prepare(assets[id])
		if not result.ok():
			errors.append("Sound \"%s\": %s" % [id, result.errors[0]])
			continue
		var sound := result.document
		_sounds[id] = {"stream": SoundRenderer.render(sound), "loop": sound["loop"], "vary": float(sound["vary"]),
			"attack": float(sound["attack"]), "fade": float(sound["fade"])}
	return errors


func has_sound(id: String) -> bool:
	return _sounds.has(id)


## Starts taking sounds. Those asked for before are played now.
func start() -> void:
	_active = true
	for id in _waiting:
		play(id)
	_waiting.clear()


## Counts one game tick. The runtime calls this, so a held or fast-forwarded
## game spaces its sounds by game time.
func advance() -> void:
	_tick += 1


## Plays a one-shot. Returns false if it was skipped.
func play(id: String) -> bool:
	if not _sounds.has(id) or _sounds[id]["loop"]:
		return false
	if not _active:
		if not id in _waiting:
			_waiting.append(id)
		return false
	if _last_tick.has(id) and _tick - int(_last_tick[id]) < REPEAT_TICKS:
		return false
	_last_tick[id] = _tick
	var v := _free_voice(id)
	_order += 1
	_voice_info[v] = {"id": id, "order": _order}
	var player := _voices[v]
	player.stream = _sounds[id]["stream"]
	var vary: float = _sounds[id]["vary"]
	player.pitch_scale = pow(2.0, randf_range(-vary, vary) / 12.0)
	player.play()
	return true


## Turns a looping sound on or off in one place. A different sound replaces the
## one playing there. Safe to call every tick.
func set_loop(place: String, id: String, on: bool = true) -> void:
	on = on and _sounds.has(id) and _sounds[id]["loop"]
	var entry: Dictionary = _loops.get(place, {})
	if on and entry.get("id", "") != id:
		_drop_loop(place)
		var player := AudioStreamPlayer.new()
		player.stream = _sounds[id]["stream"]
		player.volume_db = -80.0
		player.bus = &"Sounds"
		add_child(player)
		entry = {"id": id, "player": player, "on": true, "level": 0.0}
		_loops[place] = entry
	if entry.is_empty():
		return
	entry["on"] = on


func is_looping(place: String) -> bool:
	return _loops.has(place) and _loops[place]["on"]


## Lets every loop fade out (the game is over).
func stop_loops() -> void:
	for place in _loops:
		_loops[place]["on"] = false


func set_paused(paused: bool) -> void:
	_paused = paused
	for player: AudioStreamPlayer in _voices + _loops.values().map(func(l): return l["player"]):
		player.stream_paused = paused


## Back to silence, keeping the rendered sounds.
func reset() -> void:
	_active = false
	set_paused(false)
	_waiting.clear()
	_last_tick.clear()
	for player in _voices:
		player.stop()
	for place in _loops.keys():
		_drop_loop(place)


func _process(delta: float) -> void:
	if _paused or not _active:
		return
	for place in _loops.keys():
		var l: Dictionary = _loops[place]
		var player: AudioStreamPlayer = l["player"]
		var time: float = maxf(_sounds[l["id"]]["attack" if l["on"] else "fade"], 0.02)
		var target := 1.0 if l["on"] else 0.0
		if l["level"] == target:
			continue
		l["level"] = move_toward(l["level"], target, delta / time)
		if l["level"] <= 0.0:
			_drop_loop(place)
			continue
		player.volume_db = VOLUME_DB + linear_to_db(l["level"])
		if not player.playing:
			player.play()


func _drop_loop(place: String) -> void:
	if _loops.has(place):
		_loops[place]["player"].stop()
		_loops[place]["player"].queue_free()
		_loops.erase(place)


## A silent voice, or the oldest one: of this sound if it already has its
## share, otherwise of all.
func _free_voice(id: String) -> int:
	if _voices.is_empty():
		for i in VOICES:
			_voices.append(AudioStreamPlayer.new())
			_voices[i].volume_db = VOLUME_DB
			_voices[i].bus = &"Sounds"
			_voice_info.append({"id": "", "order": 0})
			add_child(_voices[i])
	var busy := range(VOICES).filter(func(i): return _voices[i].playing)
	var same := busy.filter(func(i): return _voice_info[i]["id"] == id)
	if same.size() < VOICES_PER_SOUND:
		if busy.size() < VOICES:
			return range(VOICES).filter(func(i): return not i in busy)[0]
		same = busy
	return same.reduce(func(a, b): return a if _voice_info[a]["order"] < _voice_info[b]["order"] else b)
