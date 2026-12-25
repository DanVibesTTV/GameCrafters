class_name PinballRuntime
extends GameRuntime
## Plays a pinball table without the editor, through the same [GameRuntime]
## interface as the arcade games. Renders into its own SubViewport with a physics
## space of its own; the host shows [method get_screen_texture].

signal rule_fired(event_id: String, rule_index: int)
signal rule_error(message: String)

## A score display on top, and the table under it.
const DISPLAY_HEIGHT := 40
const SCREEN := Vector2i(320, 600)
## The flat view fades in over this last part of the way there.
const FADE := 0.3
## Every pixel keeps its size to within the screen's own, with a soft seam in
## between, so a table can be scaled by any amount without uneven pixels.
const SHARP_PIXELS := """
shader_type canvas_item;
uniform sampler2D screen : source_color, filter_linear;
uniform float shown = 1.0;
void fragment() {
	vec2 size = vec2(textureSize(screen, 0));
	vec2 at = UV * size;
	vec2 seam = floor(at + 0.5);
	at = seam + clamp((at - seam) / fwidth(at), -0.5, 0.5);
	COLOR = vec4(texture(screen, at / size).rgb, shown);
}
"""

## Show the table tilted, in 3D, the way exported games look. Set before loading.
var tilted_view := false
## How tilted a tilted view is now: 1 is the 3D view, 0 the flat one the editor shows.
var depth := 1.0
## The picture's size in game pixels. The 3D view is less tall.
var screen := SCREEN
## Controls source. Tests and tools swap it.
var controls_provider: Callable = read_controls
var sim: PinballSim
var program: Dictionary = {}
var viewport: SubViewport
## The whole table, or only the score display when [member stage] shows the table.
var view: PinballView
var stage: PinballStage
## The flat table over the [member stage], and the picture that fades it in.
var _flat_view: PinballView
var _tilted_screen := SCREEN
var _flat_picture: TextureRect
var music: MusicPlayer
var sounds: PinballSounds
var _active := false
## Tables running now, and the project's own physics speed, put back after the last one.
static var _running := 0
static var _host_rate := 60
static var _host_max_steps := 8


static func read_controls() -> Dictionary:
	return {
		"left": Input.is_action_pressed("arcade_left"),
		"right": Input.is_action_pressed("arcade_right"),
		"launch": Input.is_action_pressed("arcade_fire") or Input.is_action_pressed("arcade_down"),
		"nudge_left": Input.is_action_pressed("arcade_nudge_left"),
		"nudge_right": Input.is_action_pressed("arcade_nudge_right"),
		"nudge_up": Input.is_action_pressed("arcade_up"),
	}


func get_genre() -> String:
	return PinballFormat.GENRE


func get_screen_texture() -> ViewportTexture:
	return viewport.get_texture() if viewport else null


## How many pixels to draw the 3D view with: as many as it covers on the screen.
## The flat view always has one per game pixel.
func set_picture_size(pixels: Vector2) -> void:
	if not stage or pixels.x < 1.0 or pixels.y < 1.0:
		return
	var zoom := clampf(pixels.x / screen.x, 0.5, 5.0)
	viewport.size = Vector2i((Vector2(screen) * zoom).round())


## Turns a tilted view between 3D (1) and flat (0), and anywhere between. The
## picture's shape changes with it, so the host has to lay it out again.
func set_depth(amount: float) -> void:
	if not stage:
		return
	depth = clampf(amount, 0.0, 1.0)
	stage.set_depth(depth)
	screen = stage.screen_size()
	var shown := clampf(1.0 - depth / FADE, 0.0, 1.0)
	(_flat_picture.material as ShaderMaterial).set_shader_parameter("shown", smoothstep(0.0, 1.0, shown))
	_flat_picture.visible = shown > 0.0
	_flat_view.visible = shown > 0.0
	_flat_view.get_viewport().render_target_update_mode = SubViewport.UPDATE_ALWAYS if shown > 0.0 else SubViewport.UPDATE_DISABLED
	# A flat table costs no more than one that was never tilted.
	stage.set_shown(depth > 0.0)
	viewport.disable_3d = depth == 0.0


## The picture's size in the view that is widest for its height, whichever shows now.
func widest_screen() -> Vector2i:
	return _tilted_screen if stage else screen


## How far down the picture the score display reaches, in game pixels.
func display_bottom() -> float:
	return stage.display_bottom() if stage else float(DISPLAY_HEIGHT)


func _on_load(game_definition: Dictionary) -> PackedStringArray:
	var errors := PinballFormat.check_shape(game_definition)
	if not errors.is_empty():
		return errors
	var compiled := BlockCompiler.new(PinballBlocks.library()).compile(game_definition["rules"])
	if not compiled.ok():
		return compiled.errors
	program = compiled.program
	viewport = SubViewport.new()
	viewport.size = SCREEN
	viewport.world_2d = World2D.new()
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	viewport.snap_2d_transforms_to_pixel = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	viewport.canvas_transform = Transform2D(0.0, Vector2(0, DISPLAY_HEIGHT))
	view = PinballView.new()
	view.setup(game_definition, assets, PinballView.Show.DISPLAY if tilted_view else PinballView.Show.ALL)
	if not tilted_view:
		viewport.add_child(view)
	else:
		stage = PinballStage.new()
		stage.setup(game_definition, assets, view)
		screen = stage.screen_size()
		_tilted_screen = screen
		viewport.own_world_3d = true
		viewport.msaa_3d = Viewport.MSAA_4X
		viewport.add_child(stage)
		_add_flat_view(game_definition)
		set_depth(depth)
		set_picture_size(Vector2(screen) * 2.0)
	_load_music(game_definition["music"])
	if not PinballFormat.sound_uses(game_definition).is_empty():
		sounds = PinballSounds.new()
		add_child(sounds)
		if music:
			music.volume_db = SoundPlayer.VOLUME_DB
		for error in sounds.setup(game_definition, assets.get("sounds", {})):
			push_warning(error)
	return PackedStringArray()


func _add_flat_view(game_definition: Dictionary) -> void:
	var picture := SubViewport.new()
	picture.size = SCREEN
	picture.world_2d = World2D.new()
	picture.disable_3d = true
	picture.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	picture.snap_2d_transforms_to_pixel = true
	viewport.add_child(picture)
	picture.canvas_transform = Transform2D(0.0, Vector2(0, DISPLAY_HEIGHT))
	_flat_view = PinballView.new()
	_flat_view.setup(game_definition, assets)
	picture.add_child(_flat_view)
	var layer := CanvasLayer.new()
	viewport.add_child(layer)
	_flat_picture = TextureRect.new()
	_flat_picture.texture = picture.get_texture()
	_flat_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_flat_picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flat_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flat_picture.material = sharp_pixels(picture.get_texture())
	layer.add_child(_flat_picture)


static func sharp_pixels(picture: Texture2D) -> ShaderMaterial:
	var sharp := ShaderMaterial.new()
	sharp.shader = Shader.new()
	sharp.shader.code = SHARP_PIXELS
	sharp.set_shader_parameter("screen", picture)
	return sharp


func _load_music(settings: Dictionary) -> void:
	var song = assets.get("songs", {}).get(settings["song"])
	if typeof(song) != TYPE_DICTIONARY:
		return
	var used := [settings["start_section"]]
	for r in definition["rules"]:
		for a in r["actions"]:
			if a["block"] == "play_music_section" and not a["params"]["section"] in used:
				used.append(a["params"]["section"])
	music = MusicPlayer.new()
	add_child(music)
	var errors := music.load_song(song, settings["start_section"], used)
	if not errors.is_empty():
		push_warning("Music not loaded: %s" % " ".join(errors))
		music.queue_free()
		music = null


func _on_initialize() -> PackedStringArray:
	if music:
		music.reset()
		music.start_section = definition["music"]["start_section"]
	if sounds:
		sounds.player.reset()
	if sim:
		sim.free()
	sim = PinballSim.new()
	sim.setup(definition, program)
	sim.interpreter.rule_fired.connect(func(e, i): rule_fired.emit(e, i))
	sim.interpreter.runtime_error.connect(func(m): rule_error.emit(m))
	viewport.add_child(sim)
	view.restart(sim)
	if stage:
		stage.restart(sim)
		_flat_view.restart(sim)
	_set_active(false)
	return PackedStringArray()


func _on_start() -> void:
	_set_active(true)
	if music:
		music.start()
	if sounds:
		sounds.start()


func _on_pause(paused: bool) -> void:
	_set_active(not paused)
	if music:
		music.set_paused(paused)
	if sounds:
		sounds.player.set_paused(paused)


func _on_unload() -> void:
	if viewport:
		_set_active(false)
		viewport.queue_free()
	if music:
		music.queue_free()
	if sounds:
		sounds.queue_free()
	viewport = null
	view = null
	stage = null
	_flat_view = null
	_flat_picture = null
	sim = null
	music = null
	sounds = null


## Starts or stops the table's physics, and gives the engine the tick rate a
## fast ball needs while it runs.
func _set_active(on: bool) -> void:
	PhysicsServer2D.space_set_active(viewport.world_2d.space, on)
	if on == _active:
		return
	_active = on
	if on:
		if _running == 0:
			_host_rate = Engine.physics_ticks_per_second
			_host_max_steps = Engine.max_physics_steps_per_frame
			Engine.physics_ticks_per_second = PinballSim.TICK_RATE
			# Slow screens still get 15 pictures a second at full game speed.
			Engine.max_physics_steps_per_frame = PinballSim.TICK_RATE / 15
		_running += 1
		return
	_running -= 1
	if _running == 0:
		Engine.physics_ticks_per_second = _host_rate
		Engine.max_physics_steps_per_frame = _host_max_steps


func _exit_tree() -> void:
	if viewport:
		_set_active(false)


func _physics_process(_delta: float) -> void:
	if not lifecycle.is_in(GameLifecycle.State.RUNNING):
		return
	sim.step(controls_provider.call())
	_flush_events()
	if sounds:
		sounds.after_tick(sim.tick)
	if sim.is_over():
		_set_active(false)
		_finish(sim.results())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("arcade_pause"):
		if lifecycle.is_in(GameLifecycle.State.RUNNING):
			pause()
		elif lifecycle.is_in(GameLifecycle.State.PAUSED):
			resume()
		get_viewport().set_input_as_handled()


func _flush_events() -> void:
	for ev in sim.events:
		if music and ev.type == &"music":
			music.handle_event(ev.data)
		if sounds:
			sounds.on_event(ev)
		view.on_event(ev)
		if stage:
			stage.on_event(ev)
			_flat_view.on_event(ev)
		_emit_event(ev)
	sim.events.clear()
