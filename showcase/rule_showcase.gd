extends Control
## Plays the rule showcase level by itself, with the rule that is up next beside
## the game. When the rule fires, the game stops for a moment while the parts of
## the rule light up one after the other: When, If, Do.
##
## Made for recording. Run it from the editor (F6), or make the video with
##   godot --path . --resolution 1920x1080 --write-movie showcase.avi --fixed-fps 60 res://showcase/rule_showcase.tscn -- --quit
## Options after "--":  --quit  close at the end;  --stills=<folder>  save a
## picture of every step;  --tall  a 1080 x 1920 layout for phones, with the rule
## above the game (record it with --resolution 1080x1920).

const DESIGN := "res://showcase/rule_showcase.gwgame"
const SCRIPT_STEPS := preload("res://showcase/rule_showcase_design.gd").STEPS
const BOT := preload("res://tools/balance_bot.gd")

## Ticks (60 a second) the game stands still when a rule fires, and how long the
## rule stays afterwards, while its effect plays out.
const FREEZE := 200
const AFTER := 75
const START_AFTER := 60
const END_AFTER := 270
## Ticks after the rule fires at which "When", "If" and "Do" light up.
const LIGHT_AT := [8, 45, 85]

const GOLD := Color("ffd166")
const CYAN := Color("5fd3f3")
const GREEN := Color("7ae582")

## Set before the scene enters the tree, or with --tall.
var tall := false
var runtime: ShooterRuntime
var step := 0
## Steps that fired, with the tick: [{"step", "tick"}]. Tests read this.
var fired: Array = []
var done := false

# The wide layout. _use_tall_layout() has the other one.
var _canvas := Vector2i(1280, 720)
var _game_scale := 2
var _game_pos := Vector2(44, 56)
var _panel := Rect2(572, 56, 664, 640)
var _card_at := Vector2(572, 238)
var _card_font := 21
var _edit_width := 270

var _definition: Dictionary
var _fired_rules: Array = []
var _events: Array = []
var _freeze := 0
var _hold := 0
var _since_fired := -1
var _event_pos := Vector2.INF
var _wait := START_AFTER
var _end := 0
var _controls := {}
var _last_seen := {}

var _step_label: Label
var _title: Label
var _text: Label
var _state: Label
var _card_box: Control
var _card: RuleRow
var _card_lines: Array = []
var _chips: Array = []
var _overlay: Control
var _finish: Control


func _ready() -> void:
	if tall or "--tall" in OS.get_cmdline_user_args():
		_use_tall_layout()
	# The layout is made for one size and scales to any window or video size.
	get_window().content_scale_size = _canvas
	var errors := PackedStringArray()
	var result := ArcadeFormat.prepare(GamePackage.read_file(DESIGN, errors))
	if not errors.is_empty() or not result.ok():
		push_error("Showcase cannot start: %s" % " ".join(errors + result.errors))
		return
	_definition = result.document["definition"]
	runtime = ShooterRuntime.new()
	add_child(runtime)
	runtime.assets = result.document["assets"]
	runtime.rule_fired.connect(func(_event, index): _fired_rules.append(index))
	runtime.game_event.connect(func(ev): _events.append(ev))
	errors = runtime.load_game(_definition, GameSession.new("showcase", false))
	if not errors.is_empty():
		push_error("Showcase cannot start: %s" % " ".join(errors))
		return
	_build_ui()
	_show_step()
	runtime.start()
	# This scene steps the game itself, so it can hold it still.
	runtime.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	if runtime == null or done:
		return
	if _wait > 0:
		_wait -= 1
	elif _freeze > 0:
		_freeze -= 1
		if _freeze == 30:
			_save_still()
	else:
		_play_tick()
	if _since_fired >= 0:
		_since_fired += 1
		_light_card()
		if _freeze == 0:
			_hold -= 1
			if _hold <= 0:
				_next_step()
	if _end > 0:
		_end -= 1
		if _end == END_AFTER - 90:
			_finish.visible = true
		if _end == 0:
			done = true
			if "--quit" in OS.get_cmdline_user_args():
				get_tree().quit()
	_overlay.queue_redraw()


func _play_tick() -> void:
	_fired_rules.clear()
	_events.clear()
	if runtime.sim.is_over():
		runtime.view.advance_effects()
		return
	if runtime.sim.tick % 4 == 0:
		_controls = _pilot(runtime.sim)
	runtime.step_once(_controls)
	if step >= SCRIPT_STEPS.size() or _since_fired >= 0 or not step in _fired_rules:
		return
	var needs: String = SCRIPT_STEPS[step].get("needs", "")
	if needs != "" and not _events.any(func(ev): return String(ev.type) == needs):
		return
	_event_pos = Vector2.INF
	var event_type: String = _definition["rules"][step]["event"]
	for ev in _events:
		if String(ev.type) == event_type and ev.data.has("pos"):
			_event_pos = ev.data["pos"].clamp(Vector2(6, 16), Vector2(234, 314))
	fired.append({"step": step, "tick": runtime.sim.tick})
	_since_fired = 0
	_freeze = FREEZE
	_hold = AFTER
	_state.text = "THIS RULE RUNS NOW"
	_state.add_theme_color_override("font_color", GOLD)
	_refresh_chips()


## Flies the ship: dodges like the balance bot when something is close, and
## otherwise lines up with where the lowest bug will be when the shot arrives.
func _pilot(sim: ShooterSim) -> Dictionary:
	var ship := sim.player_pos
	var seen := {}
	for e in sim.enemies:
		seen[e["id"]] = e["pos"]
	var last := _last_seen
	_last_seen = seen
	for b in sim.enemy_bullets:
		if b["pos"].distance_to(ship) < 45.0:
			return BOT._controls(sim, 14)
	var want := Vector2(ship.x, 285.0)
	var lowest := -INF
	for e in sim.enemies:
		var pos: Vector2 = e["pos"]
		if pos.y > lowest and pos.y > 0 and pos.y < ship.y - 20:
			lowest = pos.y
			var drift: float = (pos.x - last.get(e["id"], pos).x) / 4.0
			want.x = clampf(pos.x + drift * (ship.y - pos.y) / ShooterSim.PLAYER_BULLET_SPEED * 60.0, 20, 220)
	for pk in sim.pickups:
		want = Vector2(pk["pos"].x, 285.0 if pk["pos"].y < 200 else pk["pos"].y)
	want.x = BOT._way_through(sim, want.x).x
	return {"x": clampf((want.x - ship.x) / 8.0, -1, 1), "y": clampf((want.y - ship.y) / 8.0, -1, 1), "fire": true}


func _next_step() -> void:
	_since_fired = -1
	_event_pos = Vector2.INF
	step += 1
	if step < SCRIPT_STEPS.size():
		_show_step()
	else:
		_refresh_chips()
		_state.text = ""
		_end = END_AFTER


# --- The rule panel ----------------------------------------------------------------

func _show_step() -> void:
	var s: Dictionary = SCRIPT_STEPS[step]
	_step_label.text = "RULE %d OF %d" % [step + 1, SCRIPT_STEPS.size()]
	_title.text = s["title"]
	_text.text = s["text"]
	_state.text = "WAITING FOR ITS EVENT"
	_state.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
	if _card:
		_card.queue_free()
	# The editor's own rule row, so this is what players see and edit.
	_card = RuleRow.new()
	_card.block_sections = _definition["sections"]
	_card.music_sections = SongFormat.section_names(runtime.music.song) if runtime.music else []
	_card.enemy_types = ShooterBlocks.enemy_catalog(_definition)
	var bigger := Theme.new()
	bigger.default_font_size = _card_font
	_card.theme = bigger
	_card.setup(_definition["rules"][step].duplicate(true), ShooterBlocks.library(), step, _definition["waves"])
	_card.custom_minimum_size.x = _panel.size.x
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_box.add_child(_card)
	_collect_lines()
	_light_card()
	_refresh_chips()


## Sorts the rule's lines into When, If and Do, and hides its edit buttons.
func _collect_lines() -> void:
	_card_lines = [[], [], []]
	var part := 0
	for line in _card._content.get_children():
		var label := line.find_children("*", "Label", true, false)
		var text: String = label[0].text if not label.is_empty() else ""
		if text == "If":
			part = 1
		elif text == "Do":
			part = 2
		_card_lines[part].append(line)
	for b in _card.find_children("*", "Button", true, false):
		if b.flat:
			b.visible = false
		b.focus_mode = Control.FOCUS_NONE
	for edit in _card.find_children("*", "LineEdit", true, false):
		if not edit.get_parent() is SpinBox:
			edit.custom_minimum_size.x = _edit_width


func _light_card() -> void:
	for part in 3:
		var on: bool = _since_fired >= LIGHT_AT[part]
		for line in _card_lines[part]:
			line.modulate = Color(1.25, 1.12, 0.62) if on else Color(1, 1, 1, 0.8)
	var style: StyleBoxFlat = _card.get_theme_stylebox("panel")
	style.set_border_width_all(2)
	style.border_color = GOLD if _since_fired >= 0 else Color(1, 1, 1, 0.12)


func _refresh_chips() -> void:
	for i in _chips.size():
		var chip: Label = _chips[i]
		var passed: bool = i < step or (i == step and _since_fired >= 0)
		chip.add_theme_color_override("font_color", GREEN if i < step else (GOLD if passed else (Color.WHITE if i == step else Color(1, 1, 1, 0.35))))


func _save_still() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stills="):
			var folder := arg.trim_prefix("--stills=")
			DirAccess.make_dir_recursive_absolute(folder)
			var name := "%02d-%s.png" % [step + 1, String(SCRIPT_STEPS[step]["short"]).to_lower().replace(" ", "-")]
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(folder.path_join(name))


# --- Layout ------------------------------------------------------------------------

## Phone apps put their own buttons over the video: tabs at the top, a column at
## the right and the caption at the bottom. Everything that matters stays clear.
func _use_tall_layout() -> void:
	tall = true
	_canvas = Vector2i(1080, 1920)
	_game_scale = 3
	_game_pos = Vector2(120, 660)
	_panel = Rect2(50, 130, 980, 518)
	_card_at = Vector2(50, 250)
	_card_font = 32
	_edit_width = 420


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # smooth text; the game screen stays crisp
	var bg := ColorRect.new()
	bg.color = Color("12142a")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	if not tall:
		_label(self, Vector2(44, 14), 20, CYAN).text = "The game"
		_label(self, Vector2(_panel.position.x, 14), 20, CYAN).text = "The rule behind it, as it looks in the editor"
	var view := TextureRect.new()
	view.texture = runtime.get_screen_texture()
	view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view.position = _game_pos
	view.size = Vector2(ArcadeFormat.FIELD_WIDTH, ArcadeFormat.FIELD_HEIGHT) * _game_scale
	view.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(view)
	_step_label = _label(self, _panel.position, 18, Color(1, 1, 1, 0.55))
	_title = _label(self, _panel.position + Vector2(0, 24), 34, Color.WHITE)
	_text = _label(self, _panel.position + Vector2(0, 76), 21, Color(1, 1, 1, 0.8))
	_text.size.x = _panel.size.x
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_state = _label(self, _panel.position + Vector2(0, 152), 18, GOLD)
	_card_box = Control.new()
	_card_box.position = _card_at
	add_child(_card_box)
	var chips := HBoxContainer.new()
	chips.position = _panel.position + Vector2(0, _panel.size.y - 26)
	chips.add_theme_constant_override("separation", 20)
	add_child(chips)
	for s in SCRIPT_STEPS:
		var chip := _label(chips, Vector2.ZERO, 16, Color.WHITE)
		chip.text = s["short"]
		_chips.append(chip)
	if tall:
		_step_label.add_theme_font_size_override("font_size", 28)
		_title.position.y = _panel.position.y + 34
		_title.add_theme_font_size_override("font_size", 54)
		_state.position = _panel.position + Vector2(230, 0)
		_state.add_theme_font_size_override("font_size", 28)
		_text.visible = false  # the title and the rule are enough to read on a phone
		chips.visible = false
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_build_finish()


func _build_finish() -> void:
	_finish = ColorRect.new()
	_finish.color = Color("12142a")
	_finish.position = _panel.position - Vector2(8, 8)
	_finish.size = _panel.size + Vector2(16, 16)
	_finish.visible = false
	add_child(_finish)
	_label(_finish, Vector2(8, 200), 40, GOLD).text = "Eight rules. No code."
	var more := _label(_finish, Vector2(8, 264), 24, Color.WHITE)
	more.text = "Made with GameCrafters: Arcade"
	if tall:
		for l: Label in _finish.get_children():
			l.size.x = _finish.size.x - 16
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.add_theme_font_size_override("font_size", 40 if l == more else 76)
		more.position.y = 310


func _label(parent: Node, at: Vector2, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.position = at
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


## A frame around the game, and a line from the event to the rule it starts.
func _draw_overlay() -> void:
	var frame := Rect2(_game_pos, Vector2(ArcadeFormat.FIELD_WIDTH, ArcadeFormat.FIELD_HEIGHT) * _game_scale).grow(2)
	_overlay.draw_rect(frame, GOLD if _freeze > 0 else Color(1, 1, 1, 0.2), false, 2.0)
	if _since_fired < 0 or _freeze == 0:
		return
	var card_edge := _card_box.position + Vector2(0, 62)
	if not _event_pos.is_finite():
		return
	if tall:
		card_edge = _card_box.position + Vector2(_card.size.x / 2, _card.size.y)
	var from := _game_pos + _event_pos * _game_scale
	var grow := clampf(_since_fired / 14.0, 0.0, 1.0)
	_overlay.draw_arc(from, 22.0, 0.0, TAU, 40, GOLD, 2.0, true)
	var start := from + (card_edge - from).normalized() * 22.0
	_overlay.draw_line(start, start.lerp(card_edge, grow), GOLD, 2.0, true)
