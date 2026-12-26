extends RefCounted
## The studio switcher, tested through real clicks and keys, so the tests hold
## for any header. Only the four _switch_* helpers know how it is built.
## docs/features/shared-studios.md has the rules. run_tests.gd runs every test_*
## method here with its own check() and the scene tree root.

const ARCADE := 0
const TRACKER := 1
const PIXEL := 2
const PINBALL := 3
const EDITOR := preload("res://studios/arcade/editor/arcade_editor.gd")
## The smallest the app is ever laid out: the project stretches with "expand".
const SCREEN := Vector2i(1280, 720)
## The size of each work area at SCREEN before the header had two rows.
const WORK_AREAS := {ARCADE: Vector2(536, 615), TRACKER: Vector2(686, 494), PIXEL: Vector2(744, 484), PINBALL: Vector2(602, 615)}

var check: Callable
var root: Node
var _view: SubViewport


func run(p_check: Callable, p_root: Node, set_current: Callable) -> void:
	check = p_check
	root = p_root
	for m in get_method_list():
		var name: String = m["name"]
		if name.begins_with("test_"):
			set_current.call(name)
			await call(name)


# --- What the switcher looks like inside -------------------------------------------

## The header with two rows has one button per studio, by its index in STUDIOS.
func _switch_button(host: Control, index: int) -> Button:
	return host._studio_buttons[index] if "_studio_buttons" in host else null


func _switch_rect(host: Control, index: int) -> Rect2:
	var button := _switch_button(host, index)
	if button:
		return button.get_global_rect()
	var tab: Rect2 = host._tabs.get_tab_rect(index)
	return Rect2(host._tabs.global_position + tab.position, tab.size)


func _switch_locked(host: Control, index: int) -> bool:
	var button := _switch_button(host, index)
	return button.disabled if button else host._tabs.is_tab_disabled(index)


func _switch_tooltip(host: Control, index: int) -> String:
	var button := _switch_button(host, index)
	return button.tooltip_text if button else host._tabs.get_tab_tooltip(index)


## The studios the switcher marks as open. There must be exactly one.
func _switch_marked(host: Control) -> Array:
	return range(4).filter(func(i):
		var button := _switch_button(host, i)
		return button.button_pressed if button else host._tabs.current_tab == i)


# --- Helpers -----------------------------------------------------------------------

func _host(locked := false) -> Control:
	_view = SubViewport.new()
	_view.size = SCREEN
	_view.gui_embed_subwindows = true
	root.add_child(_view)
	var host: Control = load("res://app/main.tscn").instantiate()
	host.pinball_locked = locked
	_view.add_child(host)
	host._studios[ARCADE]._welcome.hide()  # it would take the clicks
	await _frames(3)
	return host


func _close() -> void:
	_view.free()


func _frames(n: int) -> void:
	for i in n:
		await root.get_tree().process_frame


func _click(at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		_view.push_input(event, true)


func _pick(host: Control, index: int) -> void:
	_click(_switch_rect(host, index).get_center())
	await _frames(3)
	if index == PINBALL and not host.pinball_locked:
		host._studios[PINBALL]._welcome.hide()  # it would take the clicks
		await _frames(1)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		_view.push_input(event, true)


## Exactly one studio is visible, processing and marked.
func _check_open(host: Control, index: int, what: String) -> void:
	for i in 4:
		var studio: Control = host._studios[i]
		check.call(studio.visible == (i == index), "%s: studio %d visible" % [what, i])
		check.call(studio.process_mode == (Node.PROCESS_MODE_INHERIT if i == index else Node.PROCESS_MODE_DISABLED), "%s: studio %d processing" % [what, i])
	check.call(_switch_marked(host) == [index], "%s: marked %s" % [what, _switch_marked(host)])


# --- Tests -------------------------------------------------------------------------

func test_clicks_open_studios_by_index() -> void:
	var host := await _host()
	check.call(host.STUDIOS.map(func(s): return s[0]) == ["Arcade", "TrackerStudio", "PixelStudio", "Pinball"] and host.PINBALL == PINBALL, "studios keep their indices")
	_check_open(host, ARCADE, "start")
	check.call(host._started == [ARCADE], "only the first studio's session starts with the app")
	# Every way between two studios, within a row and across rows.
	for index in [PINBALL, ARCADE, TRACKER, PIXEL, TRACKER, PINBALL, PIXEL, ARCADE]:
		await _pick(host, index)
		_check_open(host, index, "click %d" % index)
	check.call(host._started == [ARCADE, PINBALL], "a game studio's session starts when it is first seen, once")
	for index in [TRACKER, PINBALL, PIXEL, ARCADE]:
		host.show_studio(index)
		_check_open(host, index, "show_studio(%d)" % index)
	_close()


func test_locked_pinball_does_not_open() -> void:
	var host := await _host(true)
	check.call(_switch_locked(host, PINBALL) and _switch_tooltip(host, PINBALL) == "Upcoming feature", "Pinball shows as upcoming")
	check.call([ARCADE, TRACKER, PIXEL].all(func(i): return not _switch_locked(host, i)), "the other studios are open")
	for from in [ARCADE, TRACKER]:
		await _pick(host, from)
		await _pick(host, PINBALL)
		_check_open(host, from, "locked click from %d" % from)
	check.call(not PINBALL in host._started, "its session never starts")
	_close()


func test_switching_ends_playtests_and_sound() -> void:
	var host := await _host()
	var arcade: Control = host._studios[ARCADE]
	arcade._start_playtest()
	check.call(arcade._runtime != null, "arcade plays")
	await _pick(host, ARCADE)
	check.call(arcade._runtime != null, "clicking the open studio changes nothing")
	await _pick(host, TRACKER)
	check.call(arcade._runtime == null and arcade._editor_area.visible, "leaving stops the arcade playtest")
	var songs: TrackerEditor = host._studios[TRACKER].songs
	songs._play_pattern()
	check.call(songs._player.synth.playing, "a pattern plays")
	await _pick(host, PINBALL)
	check.call(not songs._player.synth.playing, "leaving stops the music")
	var pinball: Control = host._studios[PINBALL]
	pinball._start_playtest()
	check.call(pinball._runtime != null, "pinball plays")
	await _pick(host, ARCADE)
	check.call(pinball._runtime == null and pinball._canvas.visible, "leaving stops the pinball playtest")
	_close()


func test_keys_reach_only_the_open_studio() -> void:
	var host := await _host()
	var arcade: Control = host._studios[ARCADE]
	var pinball: Control = host._studios[PINBALL]
	await _pick(host, PINBALL)
	_key(KEY_F5)
	check.call(pinball._runtime != null and arcade._runtime == null, "F5 plays the open studio's game")
	check.call(_view.gui_get_focus_owner() == null, "a playtest has the keyboard to itself")
	_key(KEY_F5)
	check.call(pinball._runtime == null, "F5 again stops it")
	await _pick(host, PIXEL)
	_key(KEY_F5)
	check.call(pinball._runtime == null and arcade._runtime == null, "F5 does nothing in PixelStudio")
	_key(KEY_E)
	check.call(host._studios[PIXEL]._canvas.tool == "eraser", "E picks the eraser")
	await _pick(host, TRACKER)
	var grid: PatternGrid = host._studios[TRACKER].songs._grid
	grid.grab_focus()
	await _pick(host, TRACKER)
	check.call(_view.gui_get_focus_owner() == grid, "the switcher never takes the focus")
	var row := grid.cursor_row
	_key(KEY_DOWN)
	check.call(grid.cursor_row == row + 1 and _switch_marked(host) == [TRACKER], "arrow keys move in the pattern, not in the switcher")
	_close()


func test_switching_keeps_unsaved_work() -> void:
	var host := await _host()
	var arcade: Control = host._studios[ARCADE]
	arcade._new_document()
	arcade._title_edit.text = "Half done"
	arcade._title_edit.text_changed.emit("Half done")
	check.call(arcade.has_unsaved(), "the change is not written yet")
	await _pick(host, PIXEL)
	check.call(EDITOR.has_draft() and not arcade.has_unsaved(), "leaving writes the draft")
	host._studios[PIXEL]._add_frame()
	await _pick(host, ARCADE)
	check.call(arcade.document["manifest"]["title"] == "Half done" and arcade.dirty and not arcade._welcome.visible, "the design is still there")
	await _pick(host, PIXEL)
	check.call(host._studios[PIXEL].frames.size() == 3 and host._studios[PIXEL].has_unsaved(), "and so is the sprite")
	arcade.dirty = false  # clears the draft
	_close()


func test_work_areas_keep_their_size() -> void:
	var host := await _host()
	for index: int in WORK_AREAS:
		await _pick(host, index)
		var studio: Control = host._studios[index]
		var canvas: Control = studio.songs._grid if index == TRACKER else studio._canvas
		var want: Vector2 = WORK_AREAS[index]
		check.call(canvas.size.x >= want.x and canvas.size.y >= want.y, "studio %d: %s, at least %s" % [index, canvas.size, want])
		check.call(Rect2(Vector2.ZERO, SCREEN).encloses(canvas.get_global_rect()), "studio %d: on the screen" % index)
	_close()


func test_guide_can_outline_the_header_buttons() -> void:
	var host := await _host()
	var arcade: Control = host._studios[ARCADE]
	arcade.start_guide()
	await _frames(3)
	# The guide draws only inside its marker.
	var reach: Rect2 = arcade._guide.marker.get_global_rect()
	for button: Button in [arcade._playtest_button, arcade._save_button]:
		check.call(button.is_visible_in_tree() and reach.encloses(button.get_global_rect()), "\"%s\" at %s is inside %s" % [button.text, button.get_global_rect(), reach])
	_click(arcade._playtest_button.get_global_rect().get_center())
	await _frames(3)
	check.call(arcade._runtime != null and arcade._guide.step == 1, "clicking Playtest moves the guide on")
	_close()


func test_builder_and_tool_rows_keep_one_document_bar() -> void:
	var host := await _host()
	var top := _switch_rect(host, ARCADE)
	var bottom := _switch_rect(host, TRACKER)
	check.call(top.end.y <= bottom.position.y, "shared tools sit below game builders")
	check.call(_switch_rect(host, PINBALL).position.y == top.position.y, "builders share one row")
	check.call(_switch_rect(host, PIXEL).position.y == bottom.position.y, "tools share one row")
	var tracker: TrackerStudio = host._studios[TRACKER]
	var editors := [host._studios[ARCADE], tracker.songs, tracker.sounds, host._studios[PIXEL], host._studios[PINBALL]]
	for index in [ARCADE, TRACKER, TRACKER, PIXEL, PINBALL, TRACKER]:
		await _pick(host, index)
		if index == TRACKER and tracker.songs.visible:
			tracker.show_page(1)
		elif index == TRACKER:
			tracker.show_page(0)
		await _frames(3)
		var count := 0
		for editor in editors:
			var bar: StudioBar = editor.document_bar
			check.call(bar.is_visible_in_tree() == editor.is_visible_in_tree(), "only the visible document exposes actions")
			if bar.is_visible_in_tree():
				count += 1
				check.call(bar.global_position.x >= _switch_rect(host, PIXEL).end.x, "actions clear the switcher")
				check.call(Rect2(Vector2.ZERO, SCREEN).encloses(bar.get_global_rect()), "actions fit the screen: %s" % bar.get_global_rect())
		check.call(count == 1, "there is exactly one document bar")
	_close()


func test_built_in_sprites_keep_their_shape() -> void:
	for id: String in PixelSprites.SPRITES:
		var rows: Array = PixelSprites.SPRITES[id]
		var img := PixelSprites.make_image(id, 1)
		check.call(img.get_size() == Vector2i(PixelSprites.size_of(id)), "%s keeps its size" % id)
		var same := true
		for y in rows.size():
			for x in rows[y].length():
				same = same and img.get_pixel(x, y).a == (1.0 if rows[y][x] == "#" else 0.0)
		check.call(same, "%s keeps its outline, without soft edges" % id)
		var turned := PixelSprites.make_image(id, 1)
		turned.rotate_90(CLOCKWISE)
		check.call(PixelSprites.make_image(id, 1, true).get_data() == turned.get_data(), "%s sideways is the same picture, turned" % id)
