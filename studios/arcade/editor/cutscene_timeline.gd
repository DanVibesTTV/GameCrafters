class_name CutsceneTimeline
extends Control
## The timeline in CutSceneStudio. Keyframes are diamonds: click one to open it and
## drag it to another time. A click elsewhere shows that moment, and a double click
## makes a keyframe there.

signal key_picked(index: int)
## A keyframe is dragged. [param done]: the mouse button was let go.
signal key_moved(index: int, at: float, done: bool)
signal time_picked(at: float)
signal add_requested(at: float)

const LEFT := 24.0
const RULER := 26.0
const TRACK := 58.0
const REACH := 11.0

var scene: Dictionary
var key := -1
var tick := 0.0

## Ticks from the left to the right end. It stays the same while something is dragged.
var _span := 600.0
var _drag := ""


func _init() -> void:
	custom_minimum_size.y = 92
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func refresh() -> void:
	if _drag == "" and not scene.is_empty():
		_span = maxf(600.0, ceilf(GameCutscenes.length(scene) * 1.25 / 60.0) * 60.0)
	queue_redraw()


func x_of(at: float) -> float:
	return LEFT + at / _span * (size.x - LEFT * 2)


func time_at(x: float) -> float:
	return clampf((x - LEFT) / (size.x - LEFT * 2) * _span, 0.0, GameCutscenes.MAX_TICKS)


func key_near(at: Vector2) -> int:
	var found := -1
	var best := REACH
	for i in scene["keys"].size():
		var away := absf(x_of(scene["keys"][i]["at"]) - at.x)
		if away <= best and at.y > RULER:
			best = away
			found = i
	return found


func _gui_input(event: InputEvent) -> void:
	if scene.is_empty():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			if _drag == "moving":
				key_moved.emit(key, time_at(event.position.x), true)
			_drag = ""
			refresh()
			return
		var near := key_near(event.position)
		if near >= 0:
			key_picked.emit(near)
			_drag = "key"
		elif event.double_click:
			add_requested.emit(time_at(event.position.x))
		else:
			_drag = "time"
			time_picked.emit(time_at(event.position.x))
	elif event is InputEventMouseMotion and _drag != "":
		if _drag == "time":
			time_picked.emit(time_at(event.position.x))
		elif _drag == "moving" or absf(event.position.x - x_of(scene["keys"][key]["at"])) > 4:
			_drag = "moving"
			key_moved.emit(key, time_at(event.position.x), false)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0e1526"))
	if scene.is_empty():
		return
	var font := get_theme_default_font()
	var second := (size.x - LEFT * 2) / _span * 60.0
	var every := 1
	while second * every < 34:
		every += 1 if every == 1 else (3 if every == 2 else every)
	for s in range(0, int(_span / 60.0) + 1):
		var x := x_of(s * 60.0)
		var named := s % every == 0
		draw_line(Vector2(x, 18 if named else 22), Vector2(x, RULER), Color("45587a"), 1)
		if named:
			draw_string(font, Vector2(x - 20, 14), "%d s" % s, HORIZONTAL_ALIGNMENT_CENTER, 40, 11, StudioTheme.MUTED)
	var keys: Array = scene["keys"]
	draw_line(Vector2(x_of(0), TRACK), Vector2(x_of(keys[-1]["at"]), TRACK), Color("34425c"), 4)
	for i in range(1, keys.size()):
		var someone: bool = scene["cast"].any(func(a):
			var to: Dictionary = keys[i]["places"][a["id"]]
			return to["go"] != "cut" and GameCutscenes.spot(to) != GameCutscenes.spot(keys[i - 1]["places"][a["id"]]))
		if someone:
			draw_line(Vector2(x_of(keys[i - 1]["at"]), TRACK), Vector2(x_of(keys[i]["at"]), TRACK), Color("3f8f9c"), 4)
	for i in keys.size() - 1:
		if CutsceneFight.is_on(scene, i):
			draw_line(Vector2(x_of(keys[i]["at"]), TRACK), Vector2(x_of(keys[i + 1]["at"]), TRACK), Color("e5636b"), 8)
			draw_string(font, Vector2(x_of(keys[i]["at"]), TRACK - 14), "Fight", HORIZONTAL_ALIGNMENT_CENTER, x_of(keys[i + 1]["at"]) - x_of(keys[i]["at"]), 11, Color("ff9a9a"))
	for i in keys.size():
		var at := Vector2(x_of(keys[i]["at"]), TRACK)
		var r := 11.0 if i == key else 9.0
		var shape := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)])
		draw_colored_polygon(shape, StudioTheme.GOLD if i == key else StudioTheme.CYAN)
		draw_string(font, at + Vector2(-12, 4), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 24, 11, Color("081422"))
		# Something happens here: a small speech bubble.
		if not keys[i]["boxes"].is_empty():
			draw_rect(Rect2(at + Vector2(-6, 15), Vector2(12, 7)), StudioTheme.LILAC)
			draw_colored_polygon([at + Vector2(-3, 22), at + Vector2(1, 22), at + Vector2(-3, 26)], StudioTheme.LILAC)
	var now := x_of(tick)
	draw_line(Vector2(now, RULER - 8), Vector2(now, size.y), Color("ff8f8f"), 2)
