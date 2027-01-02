class_name ShooterRuntime
extends GameRuntime
## Runtime of the arcade games: shooters, Wave Survival and beat 'em ups. Plays a definition without the editor: the
## browser editor's playtest, standalone itch.io exports and (later) café
## cabinets all host it the same way, through [GameRuntime].
##
## Renders into its own SubViewport at the game's native pixel resolution; the
## host shows [method get_screen_texture] wherever it likes (a panel, a cabinet screen).

## Debugger hooks: which rule ran, and rule programs stopped by the interpreter.
signal rule_fired(event_id: String, rule_index: int)
signal rule_error(message: String)
## A level is about to be loaded. [param carried]: what the player brings (see
## [method ShooterSim.carry_over]), empty at the start of a game. A host can still
## change the assets of the level here.
signal level_opening(id: String, carried: Dictionary)

## Controls source. Defaults to the shared input service; tests and replays swap it.
var controls_provider: Callable = ArcadeControls.read_controls
## Where the mouse is on the game's screen, for games aimed with it. The host
## sets this, because only it knows where it shows the screen: a Callable that
## returns {"pos": Vector2 (screen pixels), "fire": bool}, or {}.
var pointer_provider := Callable()
var _pointer_was := Vector2.INF
## The right stick was used last, so the mouse does not aim until it moves.
var _stick_aims := false
var sim: ShooterSim
var program: Dictionary = {}
var viewport: SubViewport
var view: ShooterView
## Turns the screen and the controls for side-scrollers.
var frame := ScrollFrame.new()
## Plays the level's song (pre-rendered at load). Null when it has no music.
var music: MusicPlayer
## Plays the game's sound effects (rendered at load). Null when it has none.
var sounds: ShooterSounds
## The id of the level being played, and its definition (GameLevels.level_definition).
var level_id := ""
var level: Dictionary = {}
## The level to start with, for the editor's playtest. "" is the first one.
var start_level := ""
## For hosts with saved games or level codes: where the next [method restart]
## begins instead, or {} for the start of the game.
##   level: the id of a level
##   carried: what the player brings (ShooterSim.carry_over)
##   unlocked: level id -> ids of exits that were opened there
##   npcs: level id -> what its NPCs remember (SimNpcs.memory)
##   helped: ids of the NPCs that got what they wanted
##   done: ids of the levels that were beaten, which the map shows as finished
##   switches: ids of the story switches that are on -> true
var start_with := {}
## The map between two levels while it shows, or null.
var map: LevelMapView
## The inventory while it is open, or null.
var bag: BagView
var _bag_held := false
## The item the bag was on last.
var _bag_at := ""
## The button that closed the bag must not also fire.
var _wait_for_release := false
## The conversation or cutscene that shows, or null.
var talk: StoryView
var scene: CutsceneView
## That one and those that come after it: [event type, id]. The game waits until
## they are over.
var _talks := []
## Cutscenes that were shown in this game: id -> true.
var _seen := {}
## The ticker that runs, or null, and those that come after it.
var ticker: TickerView
var _tickers := []
## Places whose story text has shown: level id -> ids of spots.
var _heard := {}
## A beaten level stays on the screen this long before the map comes.
const LEVEL_END_TICKS := 130
## The same after the player took an exit.
const EXIT_TICKS := 45
var _end_tick := 0
## Levels the player has been through, and the ways between them ([from, to] ids).
var _done := []
var _walked := []
## Levels that were beaten: id -> true. One that the player left by an exit is done, but not beaten.
var _beaten := {}
## In a playtest that starts in the middle: the levels that would have been played
## before, as level id -> the one before it. So makers can try walking back.
var _assumed := {}
## What items did in each level, which stays for the whole game: level id -> ids of
## placed items that were taken, and of exits that were opened.
var _taken := {}
var _unlocked := {}
## The same for NPCs (see SimNpcs.memory), and the ids of those who got what they
## wanted in any level.
var _npcs := {}
var _helped := []
## Story switches that are on, for the whole game: id -> true.
var _switches := {}
## Ticks played in the levels before.
var _ticks_before := 0


func get_genre() -> String:
	if frame.walking:
		return ArcadeFormat.GENRE_BRAWLER
	return ArcadeFormat.GENRE_SURVIVAL if frame.still else ArcadeFormat.GENRE


func get_screen_texture() -> ViewportTexture:
	return viewport.get_texture() if viewport else null


func _on_load(game_definition: Dictionary) -> PackedStringArray:
	var errors := ArcadeFormat.validate_definition(game_definition)
	if not errors.is_empty():
		return errors
	viewport = SubViewport.new()
	frame = ScrollFrame.new(game_definition)
	viewport.size = Vector2i(frame.screen_size())
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	viewport.snap_2d_transforms_to_pixel = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	if start_level == "" or GameLevels.index_of(game_definition, start_level) < 0:
		start_level = GameLevels.list(game_definition)[0]["id"]
	_load_sounds()
	return _load_level(start_level, {})


## Compiles a level's rules, and gets its picture and music ready.
func _load_level(id: String, carried: Dictionary) -> PackedStringArray:
	level_opening.emit(id, carried)
	var wanted := GameLevels.level_definition(definition, id)
	var compiled := BlockCompiler.new(ShooterBlocks.library_for(wanted)).compile(wanted["rules"])
	if not compiled.ok():
		return compiled.errors
	level_id = id
	level = wanted
	program = compiled.program
	if view:
		view.queue_free()
	view = BrawlerView.new() if frame.walking else ShooterView.new()
	view.art = GameArt.new(level, assets)
	view.frame = frame
	viewport.add_child(view)
	_load_music(level.get("music", {}))
	return PackedStringArray()


func _load_music(settings: Dictionary) -> void:
	var song = assets.get("songs", {}).get(String(settings.get("song", "")))
	if typeof(song) != TYPE_DICTIONARY:
		_drop_music()
		return
	if music and music.song.get("song_id", "") == song.get("song_id"):
		return  # the levels share it, and all sections they need are rendered
	_drop_music()
	music = MusicPlayer.new()
	add_child(music)
	if sounds:
		music.volume_db = SoundPlayer.VOLUME_DB  # leaves room for explosions over the music
	var start := String(settings.get("start_section", ""))
	var errors := music.load_song(song, start, _music_sections_used(String(settings["song"])))
	if not errors.is_empty():
		push_warning("Music not loaded: %s" % " ".join(errors))
		_drop_music()


func _drop_music() -> void:
	if music:
		music.queue_free()
	music = null


func _load_sounds() -> void:
	if ArcadeFormat.sound_uses(definition).is_empty():
		return
	sounds = ShooterSounds.new()
	add_child(sounds)
	for error in sounds.setup(definition, assets.get("sounds", {})):
		push_warning(error)


## The sections of a song this game can start: the start section of each level
## that plays it, and those its rules play there.
func _music_sections_used(song: String) -> Array:
	var used := []
	for l in GameLevels.all(definition):
		var settings: Dictionary = l.get("music", {})
		if settings.get("song", "") != song:
			continue
		if not settings.get("start_section", "") in used:
			used.append(settings.get("start_section", ""))
		for r in l.get("rules", []):
			for a in r.get("actions", []):
				if a.get("block", "") == "play_music_section" and not a["params"]["section"] in used:
					used.append(a["params"]["section"])
	for section in GameCutscenes.music_sections(definition):
		if not section in used:
			used.append(section)
	return used


func _on_initialize() -> PackedStringArray:
	_close_map()
	_close_bag()
	_bag_at = ""
	_taken.clear()
	_heard.clear()
	_seen.clear()
	_ticks_before = 0
	_walked.clear()
	# After a game was played, the start is loaded anew, so nothing of it stays on the screen.
	var first: String = start_with.get("level", start_level)
	var carried: Dictionary = start_with.get("carried", {})
	_unlocked = start_with.get("unlocked", {}).duplicate(true)
	_npcs = start_with.get("npcs", {}).duplicate(true)
	_helped = start_with.get("helped", []).duplicate()
	_switches = start_with.get("switches", {}).duplicate()
	_done = start_with.get("done", []).duplicate()
	for i in range(1, _done.size()):
		_walked.append([_done[i - 1], _done[i]])
	_beaten.clear()
	for id in _done:
		_beaten[id] = true
	_assume_way_to(first if _done.is_empty() else "")
	if level_id != first or sim:
		var errors := _load_level(first, carried)
		if not errors.is_empty():
			return errors
	_begin_level(carried)
	return PackedStringArray()


func _assume_way_to(id: String) -> void:
	_assumed.clear()
	var levels := GameLevels.list(definition)
	while id != "" and id != levels[0]["id"] and not _assumed.has(id):
		var at := levels.find_custom(func(l): return l["next"] == [id])
		if at < 0:
			return
		_assumed[id] = levels[at]["id"]
		id = levels[at]["id"]


## The level that the player came from and can walk back to, or "".
func _level_before() -> String:
	for i in range(_walked.size() - 1, -1, -1):
		if _walked[i][1] == level_id and GameLevels.next_of(definition, _walked[i][0]) == level_id:
			return _walked[i][0]
	return _assumed.get(level_id, "")


## Sets up the simulation of the loaded level. [param carried]: what the player
## brings from the level before. [param from_end]: the player walks back into it.
func _begin_level(carried: Dictionary, from_end := false) -> void:
	_end_tick = 0
	_drop_story()
	if music:
		# Rules on "Game starts" may pick another section before the music starts.
		music.reset()
		music.start_section = String(level.get("music", {}).get("start_section", music.start_section))
	if sounds:
		sounds.reset()
	if frame.walking:
		sim = BrawlerSim.new()
	else:
		sim = ArenaSim.new() if frame.still else ShooterSim.new()
	sim.carried = carried
	sim.taken = _taken.get_or_add(level_id, [])
	sim.unlocked = _unlocked.get_or_add(level_id, [])
	sim.heard = _heard.get_or_add(level_id, [])
	sim.npcs.memory = _npcs.get_or_add(level_id, {})
	sim.npcs.helped = _helped
	sim.switches = _switches
	sim.beaten = _beaten.has(level_id) or level_id in _assumed.values()
	if sim is BrawlerSim:
		sim.from_end = from_end
		sim.level_before = _level_before() != ""
	sim.last_level = GameLevels.next_of(definition, level_id) == ""
	sim.setup(level, program)
	sim.interpreter.rule_fired.connect(func(e, i): rule_fired.emit(e, i))
	sim.interpreter.runtime_error.connect(func(m): rule_error.emit(m))
	if view:
		view.sim = sim
	_flush_events()


func _on_start() -> void:
	if music:
		music.start()
	if sounds:
		sounds.start()
	# At once, so the level does not show for a moment before its cutscene.
	if not _talks.is_empty() and _talks[0][0] == &"cutscene":
		_open_scene()


func _on_pause(paused: bool) -> void:
	if music:
		music.set_paused(paused)
	if sounds:
		sounds.player.set_paused(paused)


func _on_unload() -> void:
	_drop_music()
	if sounds:
		sounds.queue_free()
	sounds = null
	if viewport:
		viewport.queue_free()
	viewport = null
	view = null
	map = null
	bag = null
	talk = null
	scene = null
	ticker = null
	sim = null
	level_id = ""
	level = {}


func _physics_process(_delta: float) -> void:
	if not lifecycle.is_in(GameLifecycle.State.RUNNING):
		return
	var controls: Dictionary = controls_provider.call()
	if frame.still and definition["player"]["aim"] == "free":
		_aim_with_pointer(controls)
	if not _talks.is_empty() and pointer_provider.is_valid():
		controls["click"] = pointer_provider.call().get("fire", false)
	step_once(controls)


## Adds the mouse to the controls: the ship aims at it, and its button fires.
func _aim_with_pointer(controls: Dictionary) -> void:
	if Vector2(controls.get("aim_x", 0.0), controls.get("aim_y", 0.0)) != Vector2.ZERO:
		_stick_aims = true
		controls["fire"] = true  # as twin-stick shooters do
		return
	var pointer: Dictionary = pointer_provider.call() if pointer_provider.is_valid() else {}
	if pointer.is_empty():
		return
	if not pointer["pos"].is_equal_approx(_pointer_was):
		_pointer_was = pointer["pos"]
		_stick_aims = false
	if _stick_aims:
		return
	var aim := frame.to_field(pointer["pos"]) - sim.player_pos
	controls["aim_x"] = aim.x
	controls["aim_y"] = aim.y
	controls["fire"] = controls.get("fire", false) or pointer["fire"]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("arcade_pause"):
		if lifecycle.is_in(GameLifecycle.State.RUNNING):
			pause()
		elif lifecycle.is_in(GameLifecycle.State.PAUSED):
			resume()
		get_viewport().set_input_as_handled()


## One fixed simulation tick. Public so tests and replays can drive it.
## [param controls] are screen directions: x to the right, y down.
func step_once(controls: Dictionary) -> void:
	if map:
		map.step(controls)
		if map.done:
			_go_to_next_level()
		return
	if _step_talk(controls) or _step_bag(controls):
		return
	if _wait_for_release:
		_wait_for_release = controls.get("fire", false)
		controls = controls.merged({"fire": false}, true)
	sim.step(frame.to_field_controls(controls))
	_step_ticker()
	_flush_events()
	if sounds:
		sounds.after_tick(sim)
	if view:
		view.advance_effects()
	if not _talks.is_empty():
		return  # the end of the level waits, too
	if not sim.is_over() or not lifecycle.is_in(GameLifecycle.State.RUNNING):
		return
	if sim.outcome in ["win", "back"] and _next_level() != "":
		_end_tick += 1
		if sim.outcome == "back" or _end_tick >= (EXIT_TICKS if sim.exit_to != "" else LEVEL_END_TICKS):
			_open_map()
		return
	var results := sim.results()
	results["ticks"] += _ticks_before
	if GameLevels.has_levels(definition):
		results["level"] = GameLevels.number(definition, GameLevels.index_of(definition, level_id))
	_finish(results)


## Opens, runs and closes the inventory. True while it shows, and the game waits.
func _step_bag(controls: Dictionary) -> bool:
	var pressed: bool = controls.get("bag", false)
	if bag == null and pressed and not _bag_held and sim.inventory and not sim.is_over():
		bag = BagView.new()
		bag.setup(level, view.art, frame.screen_size(), sim.items, _bag_at)
		viewport.add_child(bag)
	_bag_held = pressed
	if bag == null:
		return false
	bag.step(controls)
	if bag.done:
		if bag.used != "":
			sim.use_item(bag.used)
			_flush_events()
			_wait_for_release = true
		_close_bag()
	return true


func _close_bag() -> void:
	if bag:
		_bag_at = bag.selected()
		bag.queue_free()
	bag = null


# --- Story ----------------------------------------------------------------------------

func _show_story(id: String) -> void:
	if GameStory.is_ticker(GameStory.find(definition, id)):
		if not id in _tickers:
			_tickers.append(id)
	elif not [&"story", id] in _talks:
		_talks.append([&"story", id])


func _show_cutscene(id: String) -> void:
	if not [&"cutscene", id] in _talks:
		_talks.append([&"cutscene", id])


## Runs a conversation. True while it shows, and the game waits.
func _step_talk(controls: Dictionary) -> bool:
	if _talks.is_empty():
		return false
	if _talks[0][0] == &"cutscene":
		_step_scene(controls)
		return true
	if talk == null:
		talk = StoryView.new()
		talk.setup(GameStory.find(definition, _talks[0][1]), view.art, frame.screen_size(), view.speaker_rect)
		viewport.add_child(talk)
	talk.step(controls)
	if talk.done:
		talk.queue_free()
		talk = null
		_wait_for_release = true
		sim.story_ended(_talks.pop_front()[1])
		_flush_events()
	return true


func _open_scene() -> void:
	var id: String = _talks[0][1]
	var wanted := GameCutscenes.find(definition, id)
	if scene or (wanted["once"] and _seen.has(id)):
		return
	_seen[id] = true
	scene = CutsceneView.new()
	scene.setup(wanted, view.art, definition)
	scene.play(0.0, sim._queries(), sim._actions(), sim.interpreter.variables)
	viewport.add_child(scene)
	if sounds:
		sounds.stop_moving()
		scene.moment.connect(sounds.play_moment)


## Runs a cutscene. One that only plays once is over at once the next time, so
## rules that wait for its end still go on.
func _step_scene(controls: Dictionary) -> void:
	_open_scene()
	if scene:
		scene.step(controls)
		if sounds:
			sounds.player.advance()
		_flush_events()
		if not scene.done:
			return
		scene.queue_free()
		scene = null
		_wait_for_release = true
	sim.cutscene_ended(_talks.pop_front()[1])
	_flush_events()


func _step_ticker() -> void:
	if ticker == null and not _tickers.is_empty():
		var story := GameStory.find(definition, _tickers[0])
		var top: bool = story["show"] == "top"
		ticker = TickerView.new()
		ticker.setup(story, frame.screen_size(), view.hud_height() if top else frame.screen_size().y - TickerView.HEIGHT)
		viewport.add_child(ticker)
		view.lowered = TickerView.HEIGHT if top else 0.0
		view.lifted = 0.0 if top else TickerView.HEIGHT
	if ticker == null:
		return
	ticker.step()
	if ticker.done:
		_drop_ticker()
		sim.story_ended(_tickers.pop_front())


func _drop_ticker() -> void:
	if ticker:
		ticker.queue_free()
	ticker = null
	if view:
		view.lowered = 0.0
		view.lifted = 0.0


func _drop_story() -> void:
	_drop_ticker()
	if talk:
		talk.queue_free()
	talk = null
	if scene:
		scene.queue_free()
	scene = null
	_talks.clear()
	_tickers.clear()


# --- From level to level ------------------------------------------------------------

## Where the player goes from the level just finished, or "" if the game ends.
func _next_level() -> String:
	if sim.outcome == "back":
		return _level_before()
	return sim.exit_to if GameLevels.index_of(definition, sim.exit_to) >= 0 else GameLevels.next_of(definition, level_id)


func _open_map() -> void:
	if sounds:
		sounds.reset()
	var from := GameLevels.index_of(definition, level_id)
	var to := GameLevels.index_of(definition, _next_level())
	if sim.outcome == "win":
		if not level_id in _done:
			_done.append(level_id)
		if sim.exit_to == "" or sim.level_complete_sent:
			_beaten[level_id] = true
		# The way used last comes last.
		_walked.erase([level_id, _next_level()])
		_walked.append([level_id, _next_level()])
	map = LevelMapView.new()
	_drop_story()
	map.setup(definition, view.art, frame.screen_size(), from, to, {"score": sim.score, "lives": sim.player_lives}, _done, _walked)
	viewport.add_child(map)
	view.visible = false


func _close_map() -> void:
	if map:
		map.queue_free()
	map = null
	if view:
		view.visible = true


func _go_to_next_level() -> void:
	var carried := sim.carry_over()
	var back := sim.outcome == "back"
	_ticks_before += sim.tick
	_close_map()
	var errors := _load_level(_next_level(), carried)
	if not errors.is_empty():  # checked at the start, so this never happens
		rule_error.emit(" ".join(errors))
		_finish(sim.results())
		return
	_begin_level(carried, back)
	_on_start()


func _flush_events() -> void:
	for ev in sim.events:
		if ev.type == &"story":
			_show_story(ev.data["story"])
		if ev.type == &"cutscene":
			_show_cutscene(ev.data["cutscene"])
		if music and ev.type == &"music":
			music.handle_event(ev.data)
		if sounds:
			sounds.on_event(ev)
		if view:
			view.on_event(ev)
		_emit_event(ev)
	sim.events.clear()
