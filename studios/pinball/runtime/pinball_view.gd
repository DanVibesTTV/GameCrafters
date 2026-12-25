class_name PinballView
extends Node2D
## Shows a running table: the art, the lamps, flashes on hits and the
## score display. Only reads the simulation.

const FLASH_TIME := 0.18
const MESSAGE_TIME := 1.8
## A nudged table jumps this far, in pixels, and is back after this long.
const SHAKE := 4.0
const SHAKE_TIME := 0.16
const AMBER := Color("ffb02e")
const DISPLAY := Rect2(0, -PinballRuntime.DISPLAY_HEIGHT, PinballParts.SIZE.x, PinballRuntime.DISPLAY_HEIGHT)

## What a view shows. The 3D view ([PinballStage]) puts three together: FLAT ones
## for the table and the upper floor, and a DISPLAY for its backbox.
enum Show { ALL, FLAT, DISPLAY }

var sim: PinballSim
var art: PinballArt

## True for a FLAT view, which lies still. The 3D view shakes its camera.
var is_flat := false

var _definition: Dictionary
## Seconds since the view started, and when each part was hit last.
var _time := 0.0
var _hit_at := {}
var _nudged_at := -1.0
var _nudged_by := Vector2.ZERO
var _message := ""
var _message_until := 0.0
var _font := PinballText.FONT


## Draws through a function of the view, so each depth redraws on its own.
class Layer extends Node2D:
	var paint: Callable

	func _draw() -> void:
		paint.call(self)


## Pictures that move: animated ones, and those that rules turn. Part index -> true.
var _live_pictures := {}

## The layers, bottom to top. Those that move are redrawn every frame.
var _moving: Array[Layer] = []


## [param level]: the layer a FLAT view shows.
func setup(definition: Dictionary, assets: Dictionary, show := Show.ALL, level := 0) -> void:
	_definition = definition
	art = PinballArt.new(definition, assets)
	if show == Show.DISPLAY:
		_add_layer(_draw_display, true)
		return
	z_index = 1
	var used := PinballFormat.rule_names(definition["rules"], "var")
	for i in definition["parts"].size():
		var part: Dictionary = definition["parts"][i]
		if part["type"] == "picture" and art.sprites.has(part.get("sprite", "")) \
				and (art.sprites.frame_count(part["sprite"]) > 1 or PinballParts.variables(part).keys().any(func(v): return v in used)):
			_live_pictures[i] = true
	if show == Show.FLAT:
		is_flat = true
		_add_flat(level)
		return
	_add_level(0)
	if definition["parts"].any(func(p): return PinballParts.level(p) == 1 or p["type"] == "ramp" and p["to"] == "upper"):
		_add_level(1)
	_add_layer(func(c): _draw_parts(c, func(p): return p["type"] == "ramp"), false)
	_add_layer(_draw_top, true)


## The table (0) or the upper floor (1), with what stands on it and its balls.
func _add_level(level: int) -> void:
	_add_layer(func(c):
		if level == 0:
			c.draw_rect(Rect2(Vector2.ZERO, PinballParts.SIZE).grow(SHAKE), PinballArt.OUTLINE)
			art.draw_floor(c)
		_draw_parts(c, func(p): return p["type"] == "floor" and level == 1)
		_draw_pictures(c, level, false), false)
	_add_layer(func(c):
		_draw_pictures(c, level, true)
		_draw_parts(c, func(p): return PinballArt.is_flat(p) and p["type"] != "picture" and PinballParts.level(p) == level), true)
	_add_layer(func(c):
		for ball in sim.balls:
			if _is_down(ball) and ball.level == level:
				PinballArt.draw_ball_shadow(c, ball.body.position), true)
	_add_layer(func(c):
		_draw_parts(c, func(p): return p["type"] in ["wall", "post"] and PinballParts.level(p) == level)
		if level == 0:
			art.draw_cabinet(c)
		else:
			art.draw_shell(c), false)
	_add_layer(_draw_middle.bind(level), true)


## What lies flat on one layer, and what the standing parts leave around them.
func _add_flat(level: int) -> void:
	var here := func(p): return PinballParts.level(p) == level
	_add_layer(func(c):
		if level == 0:
			art.draw_floor(c)
		else:
			for part in _definition["parts"]:
				if part["type"] == "floor":
					art.draw_upper_floor(c, part, false)
		_draw_pictures(c, level, false)
		for i in _definition["parts"].size():
			var part: Dictionary = _definition["parts"][i]
			if part["type"] == "floor" and level == 0:
				art.draw_floor_shadow(c, part)
			elif PinballArt.is_fixed(part) and here.call(part) and not part["type"] in ["floor", "picture"]:
				art.draw_under(c, part, PinballArt.IDLE, 0), false)
	_add_layer(func(c):
		_draw_pictures(c, level, true)
		_draw_parts(c, func(p): return here.call(p) and (PinballArt.is_flat(p) and p["type"] != "picture" or p["type"] == "one_way"))
		for i in _definition["parts"].size():
			var part: Dictionary = _definition["parts"][i]
			if here.call(part) and not PinballArt.is_flat(part) and not PinballArt.is_fixed(part) and part["type"] != "one_way":
				art.draw_under(c, part, _state(i), tick())
		for ball in sim.balls:
			if ball.level == level and shows_ball(ball):
				PinballArt.draw_ball_shadow(c, ball.body.position), true)


func _draw_pictures(c: CanvasItem, level: int, live: bool) -> void:
	for i in _definition["parts"].size():
		var part: Dictionary = _definition["parts"][i]
		if part["type"] == "picture" and PinballParts.level(part) == level and _live_pictures.has(i) == live:
			art.draw_part(c, part, _state(i), int(_time * 60.0))


func _add_layer(paint: Callable, moving: bool) -> void:
	var layer := Layer.new()
	layer.paint = paint
	add_child(layer)
	if moving:
		_moving.append(layer)


## A new game on the same table.
func restart(p_sim: PinballSim) -> void:
	sim = p_sim
	_hit_at.clear()
	_nudged_at = -1.0
	_message = ""


func on_event(event: GameEvent) -> void:
	if event.data.has("part"):
		_hit_at[event.data["part"]] = _time
	if event.type == &"nudged":
		_nudged_at = _time
		_nudged_by = event.data["by"]
	if event.type == &"message":
		_message = event.data["text"]
		_message_until = _time + MESSAGE_TIME


func _process(delta: float) -> void:
	if sim == null:
		return
	if PhysicsServer2D.space_is_active(sim.get_viewport().find_world_2d().space) or sim.is_over():
		_time += delta
	for layer in _moving:
		layer.queue_redraw()
	if get_child_count() > 1 and not is_flat:
		for layer in get_children():
			layer.position = shake().round()


## How far a nudged table is from its place now.
func shake() -> Vector2:
	var left := clampf(1.0 - (_time - _nudged_at) / SHAKE_TIME, 0.0, 1.0) if _nudged_at >= 0.0 else 0.0
	return _nudged_by * SHAKE * left


## The view's clock for blinking lamps and animated sprites, 60 a second.
func tick() -> int:
	return int(_time * 60.0)


## A hole hides its ball, a magnet doesn't.
func shows_ball(ball: PinballSim.Ball) -> bool:
	return ball.hole < 0 or sim.parts[ball.hole]["type"] == "magnet"


func _draw_parts(c: CanvasItem, wanted: Callable) -> void:
	for i in _definition["parts"].size():
		var part: Dictionary = _definition["parts"][i]
		if wanted.call(part):
			art.draw_part(c, part, _state(i), int(_time * 60.0))


func _state(i: int) -> Dictionary:
	if sim == null:
		return PinballArt.IDLE
	var part: Dictionary = _definition["parts"][i]
	# A tilted table goes dark. Drop targets that are down stay down.
	var dark: bool = sim.tilted and not part.get("drop", false)
	var state := {"lamp": PinballParts.Lamp.OFF if dark else sim.lamps[i], "swing": sim.swing[i] * sim.swing[i],
		"flash": clampf(1.0 - (_time - _hit_at[i]) / FLASH_TIME, 0.0, 1.0) if _hit_at.has(i) else 0.0}
	var type: String = part["type"]
	if type == "text":
		state["text"] = "" if part["hide_zero"] and PinballText.is_all_zero(part["text"], sim) else PinballText.fill(part["text"], sim)
	if sim.colors.has(i):
		state["color"] = sim.colors[i]
	if type == "hole":
		var exit := sim.exit_of(i)
		if exit != i:
			state["exit"] = sim.color_of(exit)
	if type == "magnet":
		state["on"] = sim.magnets_on[i] and not sim.tilted
		state["pull"] = sim.value_of(i, "pull")
	if type == "spinner":
		state["turned"] = sim.turned[i]
	if type == "one_way":
		state["open"] = sim.is_open(i)
	if type in PinballParts.WITH_DIRECTION:
		state["angle"] = sim.hole_angle(i) if type == "hole" else sim.value_of(i, "direction")
	return state


static func _is_down(ball: PinballSim.Ball) -> bool:
	return ball.ramp < 0 and not ball.flying


func _draw_middle(c: CanvasItem, level: int) -> void:
	if level == 0:
		art.draw_plunger(c, sim.charge)
		art.draw_gate(c, sim.balls.any(func(b): return b.in_lane and b.body.position.y < art.cabinet.lane_top + 20.0))
	for ball in sim.balls:
		if shows_ball(ball) and _is_down(ball) and ball.level == level:
			art.draw_ball(c, ball.body.position.round())
	_draw_parts(c, func(p): return not PinballArt.is_flat(p) and not PinballArt.is_fixed(p) and PinballParts.level(p) == level)


## What is above the ramps: their balls, and the display.
func _draw_top(c: CanvasItem) -> void:
	# A ramp only changes while it flashes, so only then it is drawn again.
	_draw_parts(c, func(p): return p["type"] == "ramp" and _flashes(p))
	for ball in sim.balls:
		if not _is_down(ball):
			PinballArt.draw_ball_shadow(c, ball.body.position)
			art.draw_ball(c, ball.body.position.round())
	# The display hangs still while the table shakes.
	c.draw_set_transform(-(c as Node2D).position)
	_draw_display(c)
	c.draw_set_transform(Vector2.ZERO)


func _flashes(part: Dictionary) -> bool:
	return _hit_at.keys().any(func(i): return is_same(_definition["parts"][i], part) and _time - _hit_at[i] < FLASH_TIME)


## The score in amber dots, as on machines of the nineties.
func _draw_display(c: CanvasItem) -> void:
	c.draw_rect(DISPLAY, Color("120a04"))
	var at := DISPLAY.position
	if sim.tilted and not sim.is_over():
		c.draw_string(_font, at + Vector2(4, 28), "T I L T", HORIZONTAL_ALIGNMENT_CENTER, DISPLAY.size.x - 8, 32, AMBER)
	elif _message != "" and _time < _message_until:
		var message := PinballText.fill(_message, sim).to_upper()
		c.draw_string(_font, at + Vector2(4, 28), message, HORIZONTAL_ALIGNMENT_CENTER, DISPLAY.size.x - 8, 32 if message.length() <= 22 else 16, AMBER)
	elif sim.is_over():
		c.draw_string(_font, at + Vector2(0, 15), "GAME OVER" if sim.outcome == "lose" else "YOU WIN", HORIZONTAL_ALIGNMENT_CENTER, DISPLAY.size.x, 16, AMBER)
		c.draw_string(_font, at + Vector2(0, 36), commas(sim.score), HORIZONTAL_ALIGNMENT_CENTER, DISPLAY.size.x, 32, AMBER)
	else:
		c.draw_string(_font, at + Vector2(8, 29), commas(sim.score), HORIZONTAL_ALIGNMENT_LEFT, -1, 32, AMBER)
		c.draw_string(_font, at + Vector2(0, 16), "BALLS %d" % sim.balls_left, HORIZONTAL_ALIGNMENT_RIGHT, DISPLAY.size.x - 8, 16, AMBER)
		var note := "BALL SAVE %d" % sim.save_seconds() if sim.save_seconds() > 0 else ("x%s" % str(snappedf(sim.multiplier, 0.1)) if sim.multiplier > 1.0 else "")
		if sim.ball_ready() and sim.charge == 0.0:
			note = "SPACE: LAUNCH"
		c.draw_string(_font, at + Vector2(0, 32), note, HORIZONTAL_ALIGNMENT_RIGHT, DISPLAY.size.x - 8, 16, AMBER)
	# Dark lines between the dots.
	for x in range(0, int(DISPLAY.size.x), 2):
		c.draw_rect(Rect2(at + Vector2(x, 0), Vector2(1, DISPLAY.size.y)), Color(0, 0, 0, 0.18))
	c.draw_rect(Rect2(at + Vector2(0, DISPLAY.size.y - 2), Vector2(DISPLAY.size.x, 2)), art.theme["trim"])


## 1234567 -> "1,234,567"
static func commas(number: int) -> String:
	var text := str(number)
	for i in range(text.length() - 3, 0, -3):
		text = text.insert(i, ",")
	return text
