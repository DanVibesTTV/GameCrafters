class_name CutsceneStage
extends Control
## The stage in CutSceneStudio: one moment of a cutscene, with the room to its left
## and right where nobody sees who is there. Drag someone to another place. While
## the scene plays, clicks go on with the text.

## Someone was clicked, or nobody ("").
signal picked(actor: String)
## Someone is dragged to a place. [param done]: the mouse button was let go.
signal moved(actor: String, x: int, y: int, done: bool)

const WING := float(GameCutscenes.WING)
const ROOM := Vector2(BrawlerFormat.SCREEN) + Vector2(WING * 2, 0)

var scene: Dictionary
var view: CutsceneView
## Who is picked.
var actor := ""
## The keyframe that is picked, or -1 between two of them.
var key := -1
## The mouse button is down while the scene plays.
var pressed := false

var _viewport := SubViewport.new()
var _dragged := false
## From the mouse to the feet of whoever is dragged.
var _grab := Vector2.ZERO


func _init() -> void:
	custom_minimum_size = Vector2(416, 240)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	_viewport.size = Vector2i(ROOM)
	_viewport.transparent_bg = true
	_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	visibility_changed.connect(func():
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED)


## Shows a cutscene from its start, or as it is at [param tick].
func show_scene(p_scene: Dictionary, art: GameArt, tick := 0.0, definition := {}) -> void:
	clear()
	scene = p_scene
	view = CutsceneView.new()
	view.setup(scene, art, definition)
	view.tick = tick
	view.position.x = WING
	_viewport.add_child(view)
	queue_redraw()


func clear() -> void:
	if view:
		view.free()  # at once, or it would draw what is gone
	view = null
	_dragged = false
	pressed = false


func redraw() -> void:
	queue_redraw()
	if view:
		view.queue_redraw()


## Where the picture is in this control, and how big one of its pixels is.
func _picture() -> Rect2:
	var fit := ROOM * minf(size.x / ROOM.x, size.y / ROOM.y)
	return Rect2(((size - fit) / 2.0).floor(), fit)


func to_scene(at: Vector2) -> Vector2:
	var area := _picture()
	return (at - area.position) * ROOM.x / area.size.x - Vector2(WING, 0)


func to_control(at: Vector2) -> Vector2:
	var area := _picture()
	return area.position + (at + Vector2(WING, 0)) * area.size.x / ROOM.x


func _area_of(who: String) -> Rect2:
	var body := view.body(who)
	return Rect2(to_control(body.position), body.size * _picture().size.x / ROOM.x)


## Whoever is in front at a point of the scene, or "".
func actor_at(at: Vector2) -> String:
	var found := ""
	var front := -INF
	for a in scene["cast"]:
		var body := view.body(a["id"])
		# The picked one is on top, so it can be dragged out from behind others.
		var y := INF if a["id"] == actor else body.end.y - (1000.0 if GameCutscenes.layer_of(a) == "sky" else 0.0)
		if body.grow(3).has_point(at) and y >= front:
			found = a["id"]
			front = y
	return found


func _gui_input(event: InputEvent) -> void:
	if view == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if view.playing:
			pressed = event.pressed
			return
		if event.pressed:
			var found := actor_at(to_scene(event.position))
			_grab = GameCutscenes.state(scene, found, view.tick)["pos"] - to_scene(event.position) if found != "" else Vector2.ZERO
			picked.emit(found)
		elif _dragged:
			_dragged = false
			_move(event.position, true)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT and actor != "" and not view.playing:
		if _dragged or (event.relative != Vector2.ZERO and actor_at(to_scene(event.position - event.relative)) == actor):
			_dragged = true
			_move(event.position, false)


func _move(at: Vector2, done: bool) -> void:
	var to := to_scene(at) + _grab
	moved.emit(actor, clampi(roundi(to.x), -GameCutscenes.WING, BrawlerFormat.SCREEN.x + GameCutscenes.WING), clampi(roundi(to.y), 0, BrawlerFormat.SCREEN.y), done)


func _draw() -> void:
	if view == null:
		return
	var area := _picture()
	var one := area.size.x / ROOM.x
	draw_rect(area, Color("0b0f1e"))
	var font := get_theme_default_font()
	for side in [0.0, ROOM.x - WING]:
		var wing := Rect2(area.position + Vector2(side * one, 0), Vector2(WING * one, area.size.y))
		draw_rect(wing, Color("182038"))
		draw_string(font, wing.position + Vector2(0, 18), "Out of sight", HORIZONTAL_ALIGNMENT_CENTER, wing.size.x, 11, StudioTheme.MUTED)
	draw_texture_rect(_viewport.get_texture(), area, false)
	draw_rect(Rect2(to_control(Vector2.ZERO), Vector2(BrawlerFormat.SCREEN) * one), Color("5c8cb8"), false, 1)
	if view.playing or actor == "" or not scene["cast"].any(func(a): return a["id"] == actor):
		return
	# The way here from the keyframe before, and on to the next one.
	var here := maxi(key, 0)
	for i in [here, here + 1] if key >= 0 else []:
		if i < 1 or i >= scene["keys"].size():
			continue
		var from := GameCutscenes.spot(scene["keys"][i - 1]["places"][actor])
		var to := GameCutscenes.spot(scene["keys"][i]["places"][actor])
		if from != to:
			_draw_way(to_control(from), to_control(to), StudioTheme.CYAN if i > here else StudioTheme.MUTED, scene["keys"][i]["places"][actor]["go"] == "cut")
	draw_rect(_area_of(actor).grow(3), StudioTheme.GOLD, false, 2)


func _draw_way(from: Vector2, to: Vector2, color: Color, jumps: bool) -> void:
	draw_dashed_line(from, to, color, 2, 3 if jumps else 9)
	draw_circle(from, 3, color)
	var back := from.direction_to(to) * -10
	draw_colored_polygon([to, to + back.rotated(0.5), to + back.rotated(-0.5)], color)
