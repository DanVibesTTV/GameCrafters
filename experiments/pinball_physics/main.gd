extends Node2D
## Both tables side by side, playable with the same buttons. With "#bench" in the address (or
## suite names after "--" on the desktop) it runs the tests instead; see bench.gd.

const ENGINES: Array[String] = ["2d", "jolt"]
const NAMES: Array[String] = ["Godot 2D", "Jolt 3D"]
const TINTS: Array[Color] = [Color("4fb3e8"), Color("ff7a1a")]
const RATES: Array[int] = [60, 120, 240]
const INK := Color("10223a")
const PAPER := Color("f3f8fc")
const TOP := 24.0
const TRAIL := 40

var _tables: Array[PinTable] = []
var _rooms: Array[SubViewport] = []
var _trails: Array[PackedVector2Array] = []
var _rate: int = 240
var _ccd: bool = true
var _auto: bool = true
var _touches: Dictionary[int, bool] = {} # finger -> is it on the left half
var _bench: PinBench
var _label: Label


func _ready() -> void:
	RenderingServer.set_default_clear_color(PAPER)
	var args := OS.get_cmdline_user_args()
	var fragment := ""
	if OS.has_feature("web"):
		fragment = str(JavaScriptBridge.eval("location.hash", true))
		if fragment.begins_with("#bench="):
			args = fragment.trim_prefix("#bench=").split(",")
	_add_controls()
	if not args.is_empty() or fragment == "#bench":
		await _run_bench(args)
		if not OS.has_feature("web"):
			get_tree().quit()
		return
	_rebuild()


func _run_bench(suites: PackedStringArray) -> void:
	_clear()
	_bench = PinBench.new()
	add_child(_bench)
	_bench.progress.connect(func(text: String) -> void:
		_label.text = "Measuring: " + text)
	Engine.max_physics_steps_per_frame = 512
	await _bench.run(suites)
	var json := JSON.stringify(_bench.results)
	print("RESULT ", json)
	if OS.has_feature("web"):
		# The results page shows the numbers of a run it started in its frame.
		JavaScriptBridge.eval("window.benchResult = %s; parent.postMessage({ pinballBench: window.benchResult }, '*')" % json, true)
		_label.text = "Done"


func _add_controls() -> void:
	var row := HBoxContainer.new()
	row.position = Vector2(24, 1032)
	row.size = Vector2(1052, 56)
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	var rates := ButtonGroup.new()
	for rate in RATES:
		_button(row, "%d Hz" % rate, rate == _rate, rates).pressed.connect(func() -> void:
			_rate = rate
			_rebuild())
	_button(row, "Fast-ball protection", true).toggled.connect(func(on: bool) -> void:
		_ccd = on
		_rebuild())
	_button(row, "Plays by itself", true).toggled.connect(func(on: bool) -> void: _auto = on)
	_label = Label.new()
	_label.add_theme_color_override("font_color", INK)
	_label.add_theme_font_size_override("font_size", 22)
	row.add_child(_label)


func _button(row: Container, text: String, on: bool, group: ButtonGroup = null) -> Button:
	var button := Button.new()
	button.text = text
	button.toggle_mode = true
	button.button_group = group
	button.button_pressed = on
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 56
	button.add_theme_font_size_override("font_size", 22)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = INK if state.contains("pressed") else Color("d3e4f0")
		box.set_corner_radius_all(8)
		box.set_content_margin_all(12)
		button.add_theme_stylebox_override(state, box)
		button.add_theme_color_override("font_%s_color" % state if state != "normal" else "font_color",
				Color.WHITE if state.contains("pressed") else INK)
	row.add_child(button)
	return button


func _clear() -> void:
	_tables.clear()
	_trails.clear()
	for room in _rooms:
		room.queue_free()
	_rooms.clear()
	queue_redraw()


func _rebuild() -> void:
	if _bench != null:
		return
	_clear()
	Engine.physics_ticks_per_second = _rate
	Engine.max_physics_steps_per_frame = _rate / 15
	for engine in ENGINES:
		var room := SubViewport.new()
		room.own_world_3d = true
		room.world_2d = World2D.new()
		room.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(room)
		var world := PinWorld.make(engine)
		room.add_child(world)
		var table := PinTable.new()
		table.build(world, 1, (PinBench.BEST_CCD[engine] if _ccd else 0) as PinWorld.Ccd)
		_rooms.append(room)
		_tables.append(table)
		_trails.append(PackedVector2Array())


func _physics_process(delta: float) -> void:
	for table in _tables:
		if _auto:
			table.autoplay()
		else:
			table.held[0] = Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A) \
					or true in _touches.values()
			table.held[1] = Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D) \
					or false in _touches.values()
		table.tick(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_touches[touch.index] = touch.position.x < 550.0
		else:
			_touches.erase(touch.index)


func _process(_delta: float) -> void:
	for i in _tables.size():
		_trails[i].append(_tables[i].world.ball_position(0))
		if _trails[i].size() > TRAIL:
			_trails[i].remove_at(0)
	if not _tables.is_empty():
		queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	for i in _tables.size():
		var table := _tables[i]
		var zoom := 0.93
		draw_set_transform(Vector2(40 + i * 540, TOP), 0.0, Vector2(zoom, zoom))
		draw_rect(Rect2(0, 0, PinTable.WIDTH, PinTable.HEIGHT), Color(TINTS[i], 0.22))
		for wall in table.walls:
			draw_line(wall[0], wall[1], INK, PinTable.THIN + 2.0)
		for sling in table.slings:
			draw_colored_polygon(sling, INK)
		for bumper in PinTable.BUMPERS:
			draw_circle(bumper, PinTable.BUMPER_RADIUS, INK)
			draw_circle(bumper, PinTable.BUMPER_RADIUS * 0.6, TINTS[i])
		for f in 2:
			var side := 1.0 if f == 0 else -1.0
			draw_set_transform(Vector2(40 + i * 540, TOP) + PinTable.PIVOTS[f] * zoom,
					PinFlipper.angle(side, table.amount[f] * table.amount[f]), Vector2(zoom, zoom))
			draw_colored_polygon(PinFlipper.outline(side), INK)
		draw_set_transform(Vector2(40 + i * 540, TOP), 0.0, Vector2(zoom, zoom))
		for t in range(1, _trails[i].size()):
			if _trails[i][t].distance_to(_trails[i][t - 1]) < 300.0:
				draw_line(_trails[i][t - 1], _trails[i][t], Color(INK, 0.4 * t / TRAIL), 12.0)
		draw_circle(table.world.ball_position(0), PinWorld.BALL_RADIUS, Color.WHITE)
		draw_arc(table.world.ball_position(0), PinWorld.BALL_RADIUS, 0, TAU, 24, INK, 4.0)
		draw_string(font, Vector2(180, 590), NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 34, INK)
