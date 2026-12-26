extends Control
## Standalone player for a teaser or an exported game: one Arcade design or pinball table
## (.gwgame), played through [ShooterRuntime] or [PinballRuntime] the same way
## the editor's playtest plays it. Adds what a published game needs around it: a
## title screen, pause, results with a best score kept in user storage, and play
## again. Pinball also gets touch controls, and a guide beside the table.
##
## The arcade screen is scaled by whole numbers so the pixels stay crisp. A
## pinball table is too tall for that, so it fills the height and a shader keeps
## its pixels sharp.

## The design this teaser plays. Set it in the teaser's scene.
@export_file("*.gwgame") var design_path := ""
## A design to play instead of a file, for trying a game out in the editor. Then
## nothing is stored, and the window keeps its title.
var document := {}
## Line under the title.
@export var tagline := ""
## What to do in the game, on the left of a pinball table. Wide windows only.
@export_multiline var guide := ""
## Teasers advertise the editor. An exported game shows its maker and guide instead.
@export var teaser := true
## Shows a teaser's pinball table tilted in 3D. An exported game's file says that itself.
@export var tilted := false

enum Screen { LOADING, TITLE, PLAYING, PAUSED, RESULTS, ERROR }

const BEST_FILE := "user://teaser_best.cfg"
## Results ignore input this long, so a held fire key doesn't skip them.
const RESULTS_LOCK_MS := 1200
## Big enough for a finger, small enough to stay out of the way.
const MUTE_BUTTON := 44.0
const PINBALL_FONT := preload("res://app/intro/VT323-Regular.ttf")
## Seconds the table takes to turn from 3D to flat, or back.
const TURN_TIME := 0.9

var runtime: GameRuntime
var screen := Screen.LOADING
var best := 0

var _game_id := ""
var _title := ""
var _view: TextureRect
var _overlay: ColorRect
var _big: Label
var _small: Label
var _hint: Label
var _side: Label
var _guide: Label
## Bus -> its button.
var _mutes := {}
## Switches between 3D and flat. Only for a table that is shown in 3D.
var _depth_button: DepthButton
var _turning: Tween
var _pinball := false
var _touch := PinballTouch.new()
var _results_at := 0
## Counts games started, so a late results screen never covers a new game.
var _run := 0


func _ready() -> void:
	_build_ui()
	_show(Screen.LOADING, "LOADING", "")
	# Let the loading text draw before the song renders.
	await get_tree().process_frame
	await get_tree().process_frame
	_load()


func _load() -> void:
	var errors := PackedStringArray()
	var doc := document.duplicate(true) if _is_trial() else GamePackage.read_file(design_path, errors)
	if not errors.is_empty():
		_fail(errors)
		return
	_pinball = GamePackage.genre_of(doc) == PinballFormat.GENRE
	var result := PinballFormat.prepare(doc) if _pinball else ArcadeFormat.prepare(doc)
	if not result.ok():
		_fail(result.errors)
		return
	_game_id = String(result.document["manifest"]["game_id"])
	_title = String(result.document["manifest"]["title"])
	if not teaser:
		_show_maker(result.document["manifest"])
	runtime = PinballRuntime.new() if _pinball else ShooterRuntime.new()
	if _pinball:
		(runtime as PinballRuntime).tilted_view = tilted if teaser else GamePackage.is_tilted(result.document["manifest"])
	add_child(runtime)
	runtime.assets = result.document.get("assets", {})
	errors = runtime.load_game(result.document["definition"], GameSession.new(_game_id, false))
	if not errors.is_empty():
		_fail(errors)
		return
	runtime.finished.connect(_on_finished)
	runtime.lifecycle_changed.connect(_on_lifecycle)
	_view.texture = runtime.get_screen_texture()
	if runtime is ShooterRuntime:
		(runtime as ShooterRuntime).pointer_provider = ArcadeControls.pointer_on.bind(_view)
	if _pinball:
		_dress_for_pinball()
	if _pinball and (runtime as PinballRuntime).tilted_view:
		_add_depth_button()
	_layout()
	best = _load_best()
	_load_mutes()
	_show_title()


func _is_trial() -> bool:
	return not document.is_empty()


func _show_maker(manifest: Dictionary) -> void:
	if not _is_trial():
		get_window().title = _title
	var author := str(manifest.get("author", ""))
	tagline = "BY %s" % author.to_upper() if author != "" else ""
	guide = str(manifest.get("guide", ""))


func _fail(errors: PackedStringArray) -> void:
	_show(Screen.ERROR, "CANNOT START", "\n".join(errors))


# --- Screens ---------------------------------------------------------------------

func _show_title() -> void:
	if _pinball:
		_overlay.color.a = 0.66
		_show(Screen.TITLE, _title.to_upper(), ("%s\n\nPRESS SPACE OR TAP TO START" % tagline).strip_edges())
		_hint.text = "Launch: hold and release Space\nFlippers: left and right arrows, or A and D\nNudge: Q, W and E   Pause: P or Esc%s\nTouch: hold to launch, tap to flip, swipe to nudge" % ("   View: V" if _depth_button else "")
		return
	_overlay.color.a = 0.9
	_show(Screen.TITLE, _title.to_upper(), ("%s\n\nPRESS SPACE OR ENTER TO START" % tagline).strip_edges())
	_hint.text = "Move: arrows or WASD   Fire: Space   Pause: P or Esc\nGamepad: D-pad, A, Start"
	if runtime and runtime.get_genre() == ArcadeFormat.GENRE_BRAWLER:
		_hint.text = "Walk: arrows or WASD   Hit: Space or J   Jump: X or K   Special: C or L\nPause: P or Esc   Gamepad: D-pad, A, B, X, Start"
	if runtime and GameItems.has_inventory(runtime.definition):
		_hint.text += "\nInventory: I, or Y on a gamepad"


func _start() -> void:
	if runtime.lifecycle.is_in(GameLifecycle.State.FINISHED):
		runtime.restart()
	runtime.start()
	_overlay.color.a = 0.72
	_touch.clear()
	_run += 1
	_show(Screen.PLAYING, "", "")
	_hint.text = ""


func _on_lifecycle(_from: GameLifecycle.State, to: GameLifecycle.State) -> void:
	if to == GameLifecycle.State.PAUSED:
		_touch.clear()
		_show(Screen.PAUSED, "PAUSED", "PRESS SPACE OR TAP TO GO ON" if _pinball else "PRESS P, ESC OR SPACE TO GO ON")
	elif to == GameLifecycle.State.RUNNING and screen == Screen.PAUSED:
		_show(Screen.PLAYING, "", "")


func _on_finished(results: Dictionary) -> void:
	var score := int(results.get("score", 0))
	var new_best := score > best
	if new_best:
		best = score
		_save_best()
	var head := "STAGE CLEAR" if results.get("outcome") == "win" else "GAME OVER"
	if results.has("level"):
		head = "ALL LEVELS CLEAR" if results.get("outcome") == "win" else "GAME OVER IN LEVEL %s" % results["level"]
	var lines := "SCORE %d\n%s\n\nPRESS SPACE OR ENTER TO PLAY AGAIN" % [score, "NEW BEST!" if new_best else "BEST %d" % best]
	if _pinball:
		lines = "SCORE %s\n%s\n\nPRESS SPACE OR TAP TO PLAY AGAIN" % [PinballView.commas(score), "NEW BEST!" if new_best else "BEST %s" % PinballView.commas(best)]
	_results_at = Time.get_ticks_msec()
	var run := _run
	# Let the last explosion and message play out before the overlay covers them.
	await get_tree().create_timer(1.5).timeout
	if screen == Screen.PLAYING and run == _run:
		_show(Screen.RESULTS, head, lines)


func _show(s: Screen, big: String, small: String) -> void:
	screen = s
	var covered := s != Screen.PLAYING
	_overlay.visible = covered
	_big.text = big
	_small.text = small
	_big.visible = covered
	_small.visible = covered
	_show_mutes()
	_refresh_side()


func _refresh_side() -> void:
	if _pinball:
		if not teaser:
			_side.text = "BEST\n%s\n\n\nMade with\nGameCrafters: Pinball" % PinballView.commas(best)
			return
		_side.text = "BEST\n%s\n\n\nThis whole table was\nbuilt in the upcoming\n\nGameCrafters: Pinball\n\nBuild your own table:\nplace parts, set rules,\ndraw art and compose\nthe music.\n\nComing soon" % PinballView.commas(best)
	elif _side:
		_side.text = "%s\n\nBEST\n%d\n\n\nMade with\nGameCrafters: Arcade\n\nEvery wave, power-up\nand boss phase is\nbuilt from editor blocks." % [_title.to_upper(), best]


# --- Input -----------------------------------------------------------------------

## Touch for pinball, see [PinballTouch]. The whole window counts, not only the table.
func _input(event: InputEvent) -> void:
	if not _pinball or screen != Screen.PLAYING:
		return
	var table := _view.get_rect()
	if event is InputEventScreenDrag:
		_touch.drag(event.index, make_input_local(event).position, table)
	elif event is InputEventScreenTouch:
		if event.pressed and _buttons().any(func(b): return b.visible and b.get_global_rect().has_point(event.position)):
			return
		var at: Vector2 = make_input_local(event).position
		if event.pressed and not Rect2(Vector2.ZERO, size).has_point(at):
			return
		get_viewport().set_input_as_handled()
		if event.pressed:
			_touch.press(event.index, at, table, runtime as PinballRuntime)
		else:
			_touch.lift(event.index)


func _pinball_controls() -> Dictionary:
	return _touch.add_to(PinballRuntime.read_controls())


func _unhandled_input(event: InputEvent) -> void:
	if _depth_button and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_V:
		_depth_button.button_pressed = not _depth_button.button_pressed
		accept_event()
		return
	# A tap comes twice, first as a click. Taking the click would leave the tap
	# itself to the table: it would launch the ball, or pause again.
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var go: bool = event.is_action_pressed("arcade_fire") or event.is_action_pressed("ui_accept") \
		or (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed)
	match screen:
		Screen.TITLE:
			if go:
				_start()
				accept_event()
		Screen.RESULTS:
			if go and Time.get_ticks_msec() - _results_at > RESULTS_LOCK_MS:
				_start()
				accept_event()
		Screen.PAUSED:
			# P and Esc are handled by the runtime; fire or Enter resume too.
			if go and not event.is_action_pressed("arcade_pause"):
				runtime.resume()
				accept_event()


func _notification(what: int) -> void:
	# Pause when the browser tab or window loses focus.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and runtime and runtime.lifecycle.is_in(GameLifecycle.State.RUNNING):
		runtime.pause()


# --- Best score ------------------------------------------------------------------

func _load_best() -> int:
	var cfg := ConfigFile.new()
	if _is_trial() or cfg.load(BEST_FILE) != OK:
		return 0
	return int(cfg.get_value("best", _game_id, 0))


func _save_best() -> void:
	if _is_trial():
		return
	var cfg := ConfigFile.new()
	cfg.load(BEST_FILE)
	cfg.set_value("best", _game_id, best)
	cfg.save(BEST_FILE)


# --- Mute buttons -----------------------------------------------------------------

func _load_mutes() -> void:
	var cfg := ConfigFile.new()
	if _is_trial() or cfg.load(BEST_FILE) != OK:
		return
	for bus in _mutes:
		_mutes[bus].set_muted(bool(cfg.get_value("muted", bus, false)))


func _save_mutes() -> void:
	if _is_trial():
		return
	var cfg := ConfigFile.new()
	cfg.load(BEST_FILE)
	for bus in _mutes:
		cfg.set_value("muted", bus, _mutes[bus].is_muted())
	cfg.save(BEST_FILE)


## In the top right corner. When the game fills the window they would cover it,
## so they only show on the title, pause and results screens.
func _show_mutes() -> void:
	var buttons := _buttons()
	var beside := size.x - _view.position.x - _view.size.x >= MUTE_BUTTON * buttons.size()
	var above := _view.position.y >= MUTE_BUTTON
	var at := Vector2(size.x, 0)
	if not beside and not above and _pinball:
		at.y = _view.position.y + (runtime as PinballRuntime).display_bottom() * _view.size.y / (runtime as PinballRuntime).screen.y
	for button: PixelButton in buttons:
		at.x -= MUTE_BUTTON
		button.position = at
		button.size = Vector2.ONE * MUTE_BUTTON
		button.visible = beside or above or screen != Screen.PLAYING


func _buttons() -> Array:
	return _mutes.values() + ([_depth_button] if _depth_button else [])


# --- 3D or flat -------------------------------------------------------------------

func _add_depth_button() -> void:
	_depth_button = DepthButton.new()
	add_child(_depth_button)
	var cfg := ConfigFile.new()
	if not _is_trial() and cfg.load(BEST_FILE) == OK and bool(cfg.get_value("flat", _game_id, false)):
		_depth_button.set_flat_view(true)
		(runtime as PinballRuntime).set_depth(0.0)
	_depth_button.toggled.connect(_turn)


## Turns the table smoothly, from wherever it is now, also in the middle of a game.
func _turn(to_flat: bool) -> void:
	var table := runtime as PinballRuntime
	var target := 0.0 if to_flat else 1.0
	if _turning:
		_turning.kill()
	_turning = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_turning.tween_method(func(depth: float):
		table.set_depth(depth)
		_layout(), table.depth, target, TURN_TIME * absf(target - table.depth))
	if _is_trial():
		return
	var cfg := ConfigFile.new()
	cfg.load(BEST_FILE)
	cfg.set_value("flat", _game_id, to_flat)
	cfg.save(BEST_FILE)


# --- Layout ----------------------------------------------------------------------

func _build_ui() -> void:
	# Or clicks and taps would end here, and never reach _unhandled_input.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# With the offsets: anchors alone would keep the size of 0 it has now, in a parent that has one.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("05060f")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_view = TextureRect.new()
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	_overlay = ColorRect.new()
	_overlay.color = Color(0.02, 0.02, 0.07, 0.72)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(_overlay)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(box)
	_big = _label(48, Color("ffd166"))
	box.add_child(_big)
	_small = _label(20, Color.WHITE)
	box.add_child(_small)
	_hint = _label(16, Color(1, 1, 1, 0.65))
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -64
	_view.add_child(_hint)
	_side = _label(18, Color(1, 1, 1, 0.7))
	_side.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_side.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_side)
	for bus: StringName in [&"Sounds", &"Music"]:
		var button := MuteButton.new(bus)
		button.toggled.connect(func(_on): _save_mutes())
		add_child(button)
		_mutes[bus] = button
	resized.connect(_layout)
	_layout()


func _label(font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## The pinball look: the font of the score display, sharp pixels at any size, and
## the guide on the left.
func _dress_for_pinball() -> void:
	(runtime as PinballRuntime).controls_provider = _pinball_controls
	_view.material = PinballRuntime.sharp_pixels(_view.texture)
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_guide = _label(18, Color("bce8ff"))
	_guide.text = guide
	# Or it keeps the height its text needed while the label was still narrow.
	_guide.clip_text = true
	_guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_guide.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_guide)
	for label in [_big, _small, _hint, _side, _guide]:
		label.add_theme_font_override("font", PINBALL_FONT)


## A table as tall as the window, with text on both sides if there is room.
func _layout_pinball() -> void:
	var table := runtime as PinballRuntime
	var field := Vector2(table.screen)
	var zoom := minf(size.x / field.x, size.y / field.y)
	_view.size = (field * zoom).floor()
	_view.position = ((size - _view.size) / 2.0).floor()
	table.set_picture_size(_view.size * get_viewport().get_final_transform().get_scale())
	# On a phone the table moves down a little when that makes room for the mute buttons.
	if size.y - _view.size.y >= MUTE_BUTTON:
		_view.position.y = maxf(_view.position.y, MUTE_BUTTON)
	_show_mutes()
	# Beside the 3D view, which is wider, also while the flat one shows. So the text stays where it is.
	var widest := Vector2(table.widest_screen())
	var room := floorf((size.x - widest.x * minf(size.x / widest.x, size.y / widest.y)) / 2.0)
	var font_size := clampi(int(minf(room / 11.5, size.y / 30.0)), 16, 40)
	for label: Label in [_guide, _side]:
		label.visible = room >= 180.0
		label.size = Vector2(maxf(0.0, room - 40.0), size.y)
		label.add_theme_font_size_override("font_size", font_size)
	# A long guide gets smaller letters until all of it fits.
	while _guide.visible and font_size > 10 and _guide.get_line_count() * _guide.get_line_height() > size.y:
		font_size -= 1
		_guide.add_theme_font_size_override("font_size", font_size)
	_guide.position = Vector2(20, 0)
	_side.position = Vector2(size.x - room + 24.0, 0)
	_big.add_theme_font_size_override("font_size", int(zoom * 56))
	_small.add_theme_font_size_override("font_size", int(zoom * 20))
	_hint.add_theme_font_size_override("font_size", int(zoom * 15))
	_hint.offset_top = -zoom * 86.0


## Biggest whole-number scale that fits, centred. A side panel shows in wide windows.
func _layout() -> void:
	if _guide:
		_layout_pinball()
		return
	var field := (runtime as ShooterRuntime).frame.screen_size() if runtime is ShooterRuntime else ScrollFrame.FIELD
	var scale := maxf(1.0, floorf(minf(size.x / field.x, size.y / field.y)))
	if size.x < field.x or size.y < field.y:
		scale = minf(size.x / field.x, size.y / field.y)
	var game_size := field * scale
	_view.size = game_size
	_view.position = ((size - game_size) / 2.0).floor()
	_show_mutes()
	var room := _view.position.x
	_side.visible = room >= 230
	_side.position = Vector2(_view.position.x + game_size.x + 32, 0)
	_side.size = Vector2(room - 48, size.y)
	_big.add_theme_font_size_override("font_size", clampi(int(scale * 18), 28, 96))
	_small.add_theme_font_size_override("font_size", clampi(int(scale * 5.5), 13, 30))
	_hint.add_theme_font_size_override("font_size", clampi(int(scale * 4.5), 11, 22))
	_side.add_theme_font_size_override("font_size", clampi(int(scale * 5.5), 14, 28))
