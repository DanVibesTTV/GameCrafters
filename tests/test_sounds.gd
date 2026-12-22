extends RefCounted
## Sound effects: the sound format and renderer, playing them in games (arcade
## format 11), and both editors. run_tests.gd runs every test_* method here with
## its own check() and the scene tree root.

const STILL := {"x": 0.0, "y": 0.0, "fire": false}

var check: Callable
var root: Node


func run(p_check: Callable, p_root: Node, set_current: Callable) -> void:
	check = p_check
	root = p_root
	for m in get_method_list():
		var name: String = m["name"]
		if name.begins_with("test_"):
			set_current.call(name)
			await call(name)


## A design with the starter sounds and one enemy straight ahead.
func _design() -> Dictionary:
	var doc := ArcadeFormat.new_document("Sounds")
	doc["definition"]["enemies"] = [{"type": "grunt", "x": 120, "at": 330}]
	SoundPanel.apply_default(doc)
	return doc


func _runtime(doc: Dictionary) -> ShooterRuntime:
	SoundPanel.sync_assets(doc)
	var result := ArcadeFormat.prepare(doc)
	check.call(result.ok(), "design is valid: %s" % ", ".join(result.errors))
	var runtime := ShooterRuntime.new()
	root.add_child(runtime)
	runtime.set_physics_process(false)
	runtime.assets = result.document.get("assets", {})
	var errors := runtime.load_game(result.document["definition"], GameSession.new("test", true))
	check.call(errors.is_empty(), "loads: %s" % ", ".join(errors))
	return runtime


## Ids of the one-shots a runtime's voices have been given.
func _heard(runtime: ShooterRuntime) -> Array:
	return runtime.sounds.player._voice_info.map(func(v): return v["id"]).filter(func(id): return id != "")


func _loud(samples: PackedFloat32Array, from: float, to: float) -> float:
	var sum := 0.0
	var a := int(from * samples.size())
	var b := int(to * samples.size())
	for i in range(a, b):
		sum += samples[i] * samples[i]
	return sqrt(sum / maxf(1.0, b - a))


# --- Format and renderer ---------------------------------------------------------------

func test_builtin_sounds_render() -> void:
	var ids := {}
	for s in BuiltinSounds.all():
		check.call(SoundFormat.validate(s).is_empty(), "%s is valid: %s" % [s["title"], ", ".join(SoundFormat.validate(s))])
		check.call(not ids.has(s["sound_id"]) and BuiltinSounds.by_id(s["sound_id"]) == s, "%s is found by its id" % s["title"])
		ids[s["sound_id"]] = true
		var samples := SoundRenderer.render_samples(s)
		var peak := 0.0
		for x in samples:
			peak = maxf(peak, absf(x))
		check.call(is_equal_approx(peak, s["volume"]), "%s peaks at its volume (%.3f)" % [s["title"], peak])
		if not s["loop"]:
			check.call(absf(samples[-1]) < 0.01 and samples[0] == 0.0, "%s starts and ends silent" % s["title"])
	for id in ShooterBlocks.DEFAULT_SOUNDS.values():
		check.call(ids.has(id) and not BuiltinSounds.by_id(id)["loop"], "starter sound %s exists and plays once" % id)
	for moment in ShooterBlocks.DEFAULT_SOUNDS:
		check.call(ShooterBlocks.SOUND_MOMENTS.has(moment), "starter moment %s exists" % moment)


## The jump from a loop's last sample to its first is like any other step in it.
func test_loops_have_no_seam() -> void:
	for wave in ["sine", "triangle"]:
		var s := SoundFormat.new_sound("Loop")
		s.merge({"loop": true, "wave": wave, "pitch": 61, "pitch_end": 61, "hold": 0.7, "wobble": 2.3, "wobble_speed": 3.3, "swell": 0.5, "bright": 0.5, "bright_end": 0.5}, true)
		var x := SoundRenderer.render_samples(s)
		var step := 0.0
		for i in range(1, x.size()):
			step = maxf(step, absf(x[i] - x[i - 1]))
		check.call(absf(x[0] - x[-1]) <= step * 1.01, "%s loop joins (%.4f, largest step %.4f)" % [wave, absf(x[0] - x[-1]), step])
	var wind := SoundRenderer.render(BuiltinSounds.by_id("builtin-space-wind"))
	check.call(wind.loop_mode == AudioStreamWAV.LOOP_FORWARD and wind.loop_end * 2 == wind.data.size(), "the stream loops over its whole length")


func test_renderer_follows_the_sliders() -> void:
	var s := SoundFormat.new_sound("Test")
	s.merge({"hold": 0.0, "fade": 0.4}, true)
	var x := SoundRenderer.render_samples(s)
	check.call(absf(x.size() / 22050.0 - 0.4) < 0.01, "length is hold plus fades")
	check.call(_loud(x, 0.0, 0.2) > 4.0 * _loud(x, 0.7, 0.9), "it fades out")
	s.merge({"attack": 0.4, "fade": 0.01}, true)
	x = SoundRenderer.render_samples(s)
	check.call(_loud(x, 0.0, 0.2) < 0.4 * _loud(x, 0.7, 0.9), "it fades in")
	var crossings := func(sound: Dictionary) -> int:
		var data := SoundRenderer.render_samples(sound)
		var n := 0
		for i in range(1, data.size()):
			n += int(signf(data[i]) != signf(data[i - 1]))
		return n
	s.merge({"noise": 1.0}, true)
	var hiss: int = crossings.call(s)
	s.merge({"bright": 0.3, "bright_end": 0.3}, true)
	check.call(crossings.call(s) < hiss / 4, "low brightness takes the hiss out of noise")
	check.call(SoundRenderer.render_samples(s) == SoundRenderer.render_samples(s), "a sound renders the same every time")


func test_broken_sounds_are_refused() -> void:
	for bad in [["sound_id", "../x", "id is broken"], ["title", " ", "needs a name"], ["loop", 1, "loops"], ["wave", "kazoo", "unknown wave"],
			["pitch", 500, "Start pitch"], ["hold", 1e9, "Hold"], ["volume", NAN, "Volume"], ["fade", "x", "Fade out"], ["format", 5, "not a GameCrafters sound"]]:
		var s := SoundFormat.new_sound()
		s[bad[0]] = bad[1]
		check.call("\n".join(SoundFormat.validate(s)).contains(bad[2]), "%s = %s is refused" % [bad[0], bad[1]])
	var errors := PackedStringArray()
	var back := SoundLibrary.from_text(SoundLibrary.to_text(BuiltinSounds.by_id("builtin-laser")), errors)
	check.call(errors.is_empty() and SoundRenderer.render(back) == SoundRenderer.render(BuiltinSounds.by_id("builtin-laser")), "a sound survives being a file")


# --- Games ---------------------------------------------------------------------------

func test_v10_design_migrates_without_sounds() -> void:
	var doc := ArcadeFormat.new_document("Old")
	doc["format_version"] = 10
	doc["definition"].erase("sounds")
	var r := ArcadeFormat.prepare(doc)
	check.call(r.ok() and r.document["definition"]["sounds"] == ArcadeFormat.no_sounds(), "v10 design upgrades and stays silent: %s" % ", ".join(r.errors))
	var runtime := _runtime(r.document)
	check.call(runtime.sounds == null, "and nothing is rendered for it")
	runtime.queue_free()


func test_sound_settings_are_checked() -> void:
	var wants := func(change: Callable, text: String):
		var doc := _design()
		change.call(doc)
		var errors := "\n".join(ArcadeFormat.prepare(doc).errors)
		check.call(errors.contains(text), "refused with \"%s\" (%s)" % [text, errors])
	wants.call(func(d): d["definition"]["sounds"]["moments"]["win"] = "nope", "uses a sound that is missing")
	wants.call(func(d): d["definition"]["sounds"]["moments"]["sneeze"] = "builtin-hit", "moment that does not exist")
	wants.call(func(d): d["definition"]["sounds"]["enemies"]["ghost"] = "builtin-hit", "enemy type that does not exist")
	wants.call(func(d): d["definition"]["sounds"]["background"] = "builtin-hit", "needs a sound that loops")
	wants.call(func(d): d["definition"]["sounds"] = 3, "sound settings are broken")
	wants.call(func(d): d["definition"]["sounds"]["ship"] = null, "sound settings are broken")
	wants.call(func(d):
		d["definition"]["sounds"]["moments"]["win"] = "builtin-rain"
		SoundPanel.sync_assets(d), "needs a sound that plays once")
	wants.call(func(d): d["definition"]["rules"].append({"event": "player_hit", "actions": [{"block": "play_sound", "params": {"sound": "gone"}}]}), "uses a sound that is missing")


func test_package_carries_only_used_sounds() -> void:
	var doc := _design()
	var errors := PackedStringArray()
	var back := GamePackage.from_bytes(GamePackage.to_bytes(doc), errors)
	check.call(errors.is_empty() and back["assets"]["sounds"].size() == ShooterBlocks.DEFAULT_SOUNDS.size(), "sounds travel with the game")
	check.call(ArcadeFormat.prepare(back).ok(), "and still work")
	doc["definition"]["sounds"]["moments"] = {"win": "builtin-coin"}
	SoundPanel.sync_assets(doc)
	check.call(doc["assets"]["sounds"].keys() == ["builtin-coin"], "unused sounds are dropped")


func test_shots_hits_and_explosions_are_heard() -> void:
	var runtime := _runtime(_design())
	runtime.start()
	runtime.sim.player_invulnerable = 0
	var all := {}
	while not runtime.sim.is_over() and runtime.sim.tick < 1200:
		runtime.step_once({"x": 0.0, "y": 0.0, "fire": true})
		for id in _heard(runtime):
			all[id] = true
		if runtime.sim.tick > 400 and runtime.sim.enemies.is_empty():
			break
	for id in ["builtin-pulse-shot", "builtin-hit", "builtin-explosion"]:
		check.call(all.has(id), "%s is heard (%s)" % [id, all.keys()])
	check.call(not all.has("builtin-ship-hit"), "the ship was not hit")
	runtime.sim._hit_player()
	runtime.step_once(STILL)
	check.call("builtin-ship-hit" in _heard(runtime), "a hit on the ship is heard")
	runtime.queue_free()


func test_moments_match_simulation_events() -> void:
	var moments := {}
	for ev in [GameEvent.new(&"enemy_fired", 0, {}), GameEvent.new(&"block_hit", 0, {}), GameEvent.new(&"block_destroyed", 0, {}),
			GameEvent.new(&"explosion", 0, {"size": 5}), GameEvent.new(&"explosion", 0, {"enemy_type": "boss", "boss": true}),
			GameEvent.new(&"explosion", 0, {"enemy_type": "tank", "boss": false}), GameEvent.new(&"enemy_damaged", 0, {}), GameEvent.new(&"player_hit", 0, {}),
			GameEvent.new(&"shield_lost", 0, {}), GameEvent.new(&"powerup_collected", 0, {}), GameEvent.new(&"bomb", 0, {}), GameEvent.new(&"enemy_healed", 0, {}),
			GameEvent.new(&"game_over", 0, {"outcome": "win"}), GameEvent.new(&"game_over", 0, {"outcome": "lose"}), GameEvent.new(&"every_second", 0, {})]:
		moments[ShooterSounds.moment_of(ev)] = true
	for w in ShooterBlocks.WEAPONS:
		moments[ShooterSounds.moment_of(GameEvent.new(&"player_fired", 0, {"weapon": w}))] = true
	moments.erase("")
	check.call(moments.size() == ShooterBlocks.SOUND_MOMENTS.size() and moments.has_all(ShooterBlocks.SOUND_MOMENTS.keys()), "every moment has an event (%s)" % [moments.keys()])


func test_loops_follow_the_game() -> void:
	var doc := _design()
	doc["definition"]["sounds"].merge({"background": "builtin-space-wind", "ship": "builtin-ship-engine", "enemies": {"grunt": "builtin-bug-buzz"}}, true)
	doc["definition"]["rules"].append({"event": "enemy_escaped", "actions": [{"block": "set_background_sound", "params": {"sound": "builtin-rain"}}]})
	var runtime := _runtime(doc)
	var player := runtime.sounds.player
	check.call(not player.is_looping("background"), "silent before the start")
	runtime.start()
	check.call(player.is_looping("background"), "the background starts with the game")
	player._process(0.1)
	check.call(player._loops["background"]["player"].playing and player._loops["background"]["level"] < 0.2, "fading in")
	runtime.step_once({"x": 1.0, "y": 0.0, "fire": false})
	check.call(player.is_looping("ship") and not player.is_looping("enemy:grunt"), "the ship is heard moving")
	runtime.step_once(STILL)
	check.call(not player.is_looping("ship"), "and not when it stands still")
	runtime.sim.player_pos.x = 20.0
	while runtime.sim.enemies.is_empty() or not runtime.sim.enemies[0]["arrived"]:
		runtime.step_once(STILL)
	check.call(player.is_looping("enemy:grunt"), "an enemy on screen is heard")
	while not runtime.sim.enemies.is_empty():
		runtime.step_once(STILL)
	runtime.step_once(STILL)
	check.call(not player.is_looping("enemy:grunt"), "until it is gone")
	check.call(player._loops["background"]["id"] == "builtin-rain", "a rule changes the background")
	player._process(0.1)
	runtime.pause()
	check.call(player._loops["background"]["player"].stream_paused, "pausing holds the loops")
	runtime.resume()
	runtime.sim._end("lose")
	runtime._flush_events()
	check.call(not player.is_looping("background"), "loops fade out when the game ends")
	runtime.restart()
	check.call(player._loops.is_empty() and runtime.sounds._background == "builtin-space-wind", "a restart begins fresh")
	runtime.queue_free()


func test_rule_plays_a_sound_at_the_start() -> void:
	var doc := _design()
	doc["definition"]["rules"].append({"event": "game_start", "actions": [{"block": "play_sound", "params": {"sound": "builtin-alarm"}}]})
	var runtime := _runtime(doc)
	check.call(_heard(runtime).is_empty(), "loading is silent")
	runtime.start()
	check.call(_heard(runtime) == ["builtin-alarm"], "the sound plays when the game starts")
	runtime.queue_free()


func test_player_limits_voices() -> void:
	var player := SoundPlayer.new()
	root.add_child(player)
	var assets := {}
	for s in BuiltinSounds.all():
		assets[s["sound_id"]] = s
	check.call(player.load_sounds(assets, assets.keys()).is_empty(), "all sounds load")
	check.call(player.load_sounds({}, ["gone"]).size() == 1, "a missing sound is reported")
	player.start()
	check.call(player.play("builtin-explosion") and not player.play("builtin-explosion"), "the same sound does not start twice at once")
	for i in 40:
		for k in SoundPlayer.REPEAT_TICKS:
			player.advance()
		player.play("builtin-explosion")
	check.call(player._voices.size() == SoundPlayer.VOICES, "voices are not added without end")
	check.call(player._voice_info.filter(func(v): return v["id"] == "builtin-explosion").size() <= SoundPlayer.VOICES_PER_SOUND, "one sound takes a few voices")
	check.call(not player.play("builtin-rain"), "a loop cannot be played as a one-shot")
	player.queue_free()


# --- Editors -------------------------------------------------------------------------

func test_sounds_page() -> void:
	var studio := TrackerStudio.new()
	root.add_child(studio)
	studio.show_page(1)
	var ed := studio.sounds
	check.call(ed.visible and not studio.songs.visible and studio.songs.process_mode == Node.PROCESS_MODE_DISABLED, "the Sounds page shows")
	check.call(ed.sound["title"] == "Laser" and not ed.sound["sound_id"].begins_with("builtin-"), "a pre-made sound opens as a copy")
	ed._sliders["pitch"].value = 60
	check.call(ed.sound["pitch"] == 60 and ed.dirty, "a slider changes the sound")
	ed._undo_step(ed._undo, ed._redo, "undo")
	check.call(ed.sound["pitch"] == 98 and ed._sliders["pitch"].value == 98, "undo brings it back")
	var rng := RandomNumberGenerator.new()
	for i in 200:
		rng.seed = i
		ed.change_a_bit(rng)
		var errors := SoundFormat.validate(ed.sound)
		if not errors.is_empty():
			check.call(false, "a changed sound stays valid: %s" % ", ".join(errors))
			break
	ed._title_edit.text_changed.emit("Test zap")
	ed._save()
	var id: String = ed.sound["sound_id"]
	check.call(SoundLibrary.find(id).get("title", "") == "Test zap", "it is saved")
	ed._import_text("{}", "bad.gwsound")
	check.call(ed.sound["sound_id"] == id, "a broken file leaves the sound alone")
	ed._import_text(SoundLibrary.to_text(BuiltinSounds.by_id("builtin-coin")), "coin.gwsound")
	check.call(ed.sound["title"] == "Coin" and not ed.sound["sound_id"].begins_with("builtin-"), "an imported pre-made sound gets its own id")
	DirAccess.remove_absolute(SoundLibrary.saved_path(id))
	studio.queue_free()


func test_arcade_editor_uses_saved_sounds() -> void:
	var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
	root.add_child(editor)
	var doc: Dictionary = editor.document
	check.call(doc["definition"]["sounds"]["moments"] == ShooterBlocks.DEFAULT_SOUNDS and doc["definition"]["sounds"]["background"] == "", "a new design has sounds, without loops")
	check.call(ArcadeFormat.prepare(doc).ok(), "and is valid")
	var zap := SoundFormat.new_sound("Zap")
	SoundLibrary.save(zap)
	var panel: SoundPanel = editor._sound_panel
	panel._moments_button.button_pressed = true
	var pick: OptionButton = panel._moments_box.get_child(1).get_child(0)
	var names := range(pick.item_count).map(func(i): return pick.get_item_text(i))
	check.call(pick.get_item_text(pick.selected) == "Pulse shot" and "Zap" in names and not "Rain" in names, "the picker lists one-shots, own ones included")
	pick.item_selected.emit(names.find("Zap"))
	doc = editor.document
	check.call(doc["definition"]["sounds"]["moments"]["shot_single"] == zap["sound_id"] and doc["assets"]["sounds"].has(zap["sound_id"]), "picking a sound copies it into the game")
	zap["pitch"] = 90
	SoundLibrary.save(zap)
	editor.studio_shown()
	check.call(doc["assets"]["sounds"][zap["sound_id"]]["pitch"] == 90, "saving it again updates the open design")
	editor._add_rule()
	var rule: Dictionary = doc["definition"]["rules"].back()
	var row := RuleRow.new()
	row.sounds = SoundPanel.choices(doc)
	row.setup(rule, ShooterBlocks.library(), 0)
	row._action_ui(rule["actions"], 0)
	rule["actions"][0] = row._new_block("play_sound", ShooterBlocks.library().actions["play_sound"])
	editor._on_changed()
	check.call(ArcadeFormat.prepare(doc).ok() and doc["assets"]["sounds"].has("builtin-alarm"), "a new \"Play sound\" block works at once")
	row.free()
	DirAccess.remove_absolute(SoundLibrary.saved_path(zap["sound_id"]))
	editor.queue_free()


## Both teasers have sounds for what happens in them. Their songs bring the win and lose tunes.
func test_teasers_have_sounds() -> void:
	for path in ["res://teasers/comet_crown/comet_crown.gwgame", "res://teasers/static_hive/static_hive.gwgame"]:
		var errors := PackedStringArray()
		var r := ArcadeFormat.prepare(GamePackage.read_file(path, errors))
		check.call(r.ok(), "%s is valid" % path)
		var def: Dictionary = r.document["definition"]
		var moments: Dictionary = def["sounds"]["moments"]
		for moment in ShooterBlocks.DEFAULT_SOUNDS:
			check.call(moments.has(moment) == (moment != "lose"), "%s: %s" % [path.get_file(), moment])
		var rt := ShooterRuntime.new()
		root.add_child(rt)
		rt.assets = r.document["assets"]
		check.call(rt.load_game(def, GameSession.new("g", true)).is_empty() and rt.sounds != null and rt.music != null, "%s loads music and sounds" % path.get_file())
		rt.unload()
		rt.free()
