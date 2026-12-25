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
## Plays the game's song (pre-rendered at load). Null when the game has no music.
var music: MusicPlayer
## Plays the game's sound effects (rendered at load). Null when it has none.
var sounds: ShooterSounds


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
	var compiled := BlockCompiler.new(ShooterBlocks.library_for(game_definition)).compile(game_definition["rules"])
	if not compiled.ok():
		return compiled.errors
	program = compiled.program
	viewport = SubViewport.new()
	frame = ScrollFrame.new(game_definition)
	viewport.size = Vector2i(frame.screen_size())
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	viewport.snap_2d_transforms_to_pixel = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	view = BrawlerView.new() if frame.walking else ShooterView.new()
	view.art = GameArt.new(game_definition, assets)
	view.frame = frame
	viewport.add_child(view)
	_load_music(game_definition.get("music", {}))
	_load_sounds()
	return PackedStringArray()


func _load_music(settings: Dictionary) -> void:
	var song = assets.get("songs", {}).get(String(settings.get("song", "")))
	if typeof(song) != TYPE_DICTIONARY:
		return
	music = MusicPlayer.new()
	add_child(music)
	var start := String(settings.get("start_section", ""))
	var errors := music.load_song(song, start, _music_sections_used(start))
	if not errors.is_empty():
		push_warning("Music not loaded: %s" % " ".join(errors))
		music.queue_free()
		music = null


func _load_sounds() -> void:
	if ArcadeFormat.sound_uses(definition).is_empty():
		return
	sounds = ShooterSounds.new()
	add_child(sounds)
	if music:
		music.volume_db = SoundPlayer.VOLUME_DB  # leaves room for explosions over the music
	for error in sounds.setup(definition, assets.get("sounds", {})):
		push_warning(error)


## The song sections this game can start: its start section and those its rules play.
func _music_sections_used(start: String) -> Array:
	var used := [start]
	for r in definition.get("rules", []):
		for a in r.get("actions", []):
			if a.get("block", "") == "play_music_section" and not a["params"]["section"] in used:
				used.append(a["params"]["section"])
	return used


func _on_initialize() -> PackedStringArray:
	if music:
		# Rules on "Game starts" may pick another section before the music starts.
		music.reset()
		music.start_section = String(definition.get("music", {}).get("start_section", music.start_section))
	if sounds:
		sounds.reset()
	if frame.walking:
		sim = BrawlerSim.new()
	else:
		sim = ArenaSim.new() if frame.still else ShooterSim.new()
	sim.setup(definition, program)
	sim.interpreter.rule_fired.connect(func(e, i): rule_fired.emit(e, i))
	sim.interpreter.runtime_error.connect(func(m): rule_error.emit(m))
	if view:
		view.sim = sim
	_flush_events()
	return PackedStringArray()


func _on_start() -> void:
	if music:
		music.start()
	if sounds:
		sounds.start()


func _on_pause(paused: bool) -> void:
	if music:
		music.set_paused(paused)
	if sounds:
		sounds.player.set_paused(paused)


func _on_unload() -> void:
	if music:
		music.queue_free()
	music = null
	if sounds:
		sounds.queue_free()
	sounds = null
	if viewport:
		viewport.queue_free()
	viewport = null
	view = null
	sim = null


func _physics_process(_delta: float) -> void:
	if not lifecycle.is_in(GameLifecycle.State.RUNNING):
		return
	var controls: Dictionary = controls_provider.call()
	if frame.still and definition["player"]["aim"] == "free":
		_aim_with_pointer(controls)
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
	sim.step(frame.to_field_controls(controls))
	_flush_events()
	if sounds:
		sounds.after_tick(sim)
	if view:
		view.advance_effects()
	if sim.is_over() and lifecycle.is_in(GameLifecycle.State.RUNNING):
		_finish(sim.results())


func _flush_events() -> void:
	for ev in sim.events:
		if music and ev.type == &"music":
			music.handle_event(ev.data)
		if sounds:
			sounds.on_event(ev)
		if view:
			view.on_event(ev)
		_emit_event(ev)
	sim.events.clear()
