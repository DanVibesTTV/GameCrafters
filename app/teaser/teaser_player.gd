extends Control
## Standalone player for a teaser game: one Arcade design (.gwgame), played
## through [ShooterRuntime] the same way the editor's playtest plays it. Adds
## what a published game needs around it: a title screen, pause, results with
## a best score kept in user storage, and play again.
##
## The game screen is scaled by whole numbers so the pixels stay crisp.

## The design this teaser plays. Set it in the teaser's scene.
@export_file("*.gwgame") var design_path := ""
## Line under the title.
@export var tagline := ""

enum Screen { LOADING, TITLE, PLAYING, PAUSED, RESULTS, ERROR }

const BEST_FILE := "user://teaser_best.cfg"
## Results ignore input this long, so a held fire key doesn't skip them.
const RESULTS_LOCK_MS := 1200

var runtime: ShooterRuntime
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
	var doc := GamePackage.read_file(design_path, errors)
	if not errors.is_empty():
		_fail(errors)
		return
	var result := ArcadeFormat.prepare(doc)
	if not result.ok():
		_fail(result.errors)
		return
	_game_id = String(result.document["manifest"]["game_id"])
	_title = String(result.document["manifest"]["title"])
	runtime = ShooterRuntime.new()
	add_child(runtime)
	runtime.assets = result.document.get("assets", {})
	errors = runtime.load_game(result.document["definition"], GameSession.new(_game_id, false))
	if not errors.is_empty():
		_fail(errors)
		return
	runtime.finished.connect(_on_finished)
	runtime.lifecycle_changed.connect(_on_lifecycle)
	_view.texture = runtime.get_screen_texture()
	_layout()
	best = _load_best()
	_show_title()


func _fail(errors: PackedStringArray) -> void:
	_show(Screen.ERROR, "CANNOT START", "\n".join(errors))


# --- Screens ---------------------------------------------------------------------

func _show_title() -> void:
	_overlay.color.a = 0.9
	_show(Screen.TITLE, _title.to_upper(), "%s\n\nPRESS SPACE OR ENTER TO START" % tagline)
	_hint.text = "Move: arrows or WASD   Fire: Space   Pause: P or Esc\nGamepad: D-pad, A, Start"


func _start() -> void:
	if runtime.lifecycle.is_in(GameLifecycle.State.FINISHED):
		runtime.restart()
	runtime.start()
	_overlay.color.a = 0.72
	_run += 1
	_show(Screen.PLAYING, "", "")
	_hint.text = ""


func _on_lifecycle(_from: GameLifecycle.State, to: GameLifecycle.State) -> void:
	if to == GameLifecycle.State.PAUSED:
		_show(Screen.PAUSED, "PAUSED", "PRESS P, ESC OR SPACE TO GO ON")
	elif to == GameLifecycle.State.RUNNING and screen == Screen.PAUSED:
		_show(Screen.PLAYING, "", "")


func _on_finished(results: Dictionary) -> void:
	var score := int(results.get("score", 0))
	var new_best := score > best
	if new_best:
		best = score
		_save_best()
	var head := "STAGE CLEAR" if results.get("outcome") == "win" else "GAME OVER"
	var lines := "SCORE %d\n%s\n\nPRESS SPACE OR ENTER TO PLAY AGAIN" % [score, "NEW BEST!" if new_best else "BEST %d" % best]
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
	_refresh_side()


func _refresh_side() -> void:
	if _side:
		_side.text = "%s\n\nBEST\n%d\n\n\nMade with\nGameCrafters: Arcade\n\nEvery wave, power-up\nand boss phase is\nbuilt from editor blocks." % [_title.to_upper(), best]


# --- Input -----------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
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
	if cfg.load(BEST_FILE) != OK:
		return 0
	return int(cfg.get_value("best", _game_id, 0))


func _save_best() -> void:
	var cfg := ConfigFile.new()
	cfg.load(BEST_FILE)
	cfg.set_value("best", _game_id, best)
	cfg.save(BEST_FILE)


# --- Layout ----------------------------------------------------------------------

func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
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


## Biggest whole-number scale that fits, centred. A side panel shows in wide windows.
func _layout() -> void:
	var field := runtime.frame.screen_size() if runtime else ScrollFrame.FIELD
	var scale := maxf(1.0, floorf(minf(size.x / field.x, size.y / field.y)))
	if size.x < field.x or size.y < field.y:
		scale = minf(size.x / field.x, size.y / field.y)
	var game_size := field * scale
	_view.size = game_size
	_view.position = ((size - game_size) / 2.0).floor()
	var room := _view.position.x
	_side.visible = room >= 230
	_side.position = Vector2(_view.position.x + game_size.x + 32, 0)
	_side.size = Vector2(room - 48, size.y)
	_big.add_theme_font_size_override("font_size", clampi(int(scale * 18), 28, 96))
	_small.add_theme_font_size_override("font_size", clampi(int(scale * 5.5), 13, 30))
	_hint.add_theme_font_size_override("font_size", clampi(int(scale * 4.5), 11, 22))
	_side.add_theme_font_size_override("font_size", clampi(int(scale * 5.5), 14, 28))
