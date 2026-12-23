class_name PinballView
extends Node2D
## Shows a running table: the art, the lamps, flashes on hits and the
## score display. Only reads the simulation.

const FLASH_TIME := 0.18
const MESSAGE_TIME := 1.8
const AMBER := Color("ffb02e")
const DISPLAY := Rect2(0, -PinballRuntime.DISPLAY_HEIGHT, PinballParts.SIZE.x, PinballRuntime.DISPLAY_HEIGHT)

var sim: PinballSim
var art: PinballArt

var _definition: Dictionary
## Seconds since the view started, and when each part was hit last.
var _time := 0.0
var _hit_at := {}
var _message := ""
var _message_until := 0.0
var _font: Font = preload("res://app/intro/VT323-Regular.ttf")


## Draws through a function of the view, so each depth redraws on its own.
class Layer extends Node2D:
	var paint: Callable

	func _draw() -> void:
		paint.call(self)


## The layers, bottom to top. Those that move are redrawn every frame.
var _moving: Array[Layer] = []


func setup(definition: Dictionary, assets: Dictionary) -> void:
	_definition = definition
	art = PinballArt.new(definition, assets)
	z_index = 1
	_add_layer(func(c):
		art.draw_floor(c)
		_draw_parts(c, func(p): return p["type"] == "picture"), false)
	_add_layer(func(c): _draw_parts(c, func(p): return PinballArt.is_flat(p) and p["type"] != "picture"), true)
	_add_layer(func(c):
		for ball in sim.balls.filter(_is_down):
			PinballArt.draw_ball_shadow(c, ball.body.position), true)
	_add_layer(func(c):
		_draw_parts(c, func(p): return p["type"] in ["wall", "post"])
		art.draw_cabinet(c), false)
	_add_layer(_draw_middle, true)
	_add_layer(func(c): _draw_parts(c, func(p): return p["type"] == "ramp"), false)
	_add_layer(_draw_top, true)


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
	_message = ""


func on_event(event: GameEvent) -> void:
	if event.data.has("part"):
		_hit_at[event.data["part"]] = _time
	if event.type == &"message":
		_message = String(event.data["text"]).to_upper()
		_message_until = _time + MESSAGE_TIME


func _process(delta: float) -> void:
	if sim == null:
		return
	if PhysicsServer2D.space_is_active(get_viewport().find_world_2d().space) or sim.is_over():
		_time += delta
	for layer in _moving:
		layer.queue_redraw()


func _draw_parts(c: CanvasItem, wanted: Callable) -> void:
	for i in _definition["parts"].size():
		var part: Dictionary = _definition["parts"][i]
		if wanted.call(part):
			art.draw_part(c, part, _state(i), int(_time * 60.0))


func _state(i: int) -> Dictionary:
	if sim == null:
		return PinballArt.IDLE
	return {"angle": sim.hole_angle(i) if _definition["parts"][i]["type"] == "hole" else 0.0, "lit": sim.lit[i], "swing": sim.swing[i] * sim.swing[i],
		"flash": clampf(1.0 - (_time - _hit_at[i]) / FLASH_TIME, 0.0, 1.0) if _hit_at.has(i) else 0.0}


static func _is_down(ball: PinballSim.Ball) -> bool:
	return ball.ramp < 0 and not ball.flying


func _draw_middle(c: CanvasItem) -> void:
	art.draw_plunger(c, sim.charge)
	art.draw_gate(c, sim.balls.any(func(b): return b.in_lane and b.body.position.y < art.cabinet.lane_top + 20.0))
	for ball in sim.balls:
		if ball.hole < 0 and _is_down(ball):
			art.draw_ball(c, ball.body.position.round())
	_draw_parts(c, func(p): return not PinballArt.is_flat(p) and not PinballArt.is_fixed(p))


## What is above the ramps: their balls, and the display.
func _draw_top(c: CanvasItem) -> void:
	# A ramp only changes while it flashes, so only then it is drawn again.
	_draw_parts(c, func(p): return p["type"] == "ramp" and _flashes(p))
	for ball in sim.balls:
		if not _is_down(ball):
			PinballArt.draw_ball_shadow(c, ball.body.position)
			art.draw_ball(c, ball.body.position.round())
	_draw_display(c)


func _flashes(part: Dictionary) -> bool:
	return _hit_at.keys().any(func(i): return is_same(_definition["parts"][i], part) and _time - _hit_at[i] < FLASH_TIME)


## The score in amber dots, as on machines of the nineties.
func _draw_display(c: CanvasItem) -> void:
	c.draw_rect(DISPLAY, Color("120a04"))
	var at := DISPLAY.position
	if _message != "" and _time < _message_until:
		c.draw_string(_font, at + Vector2(4, 28), _message, HORIZONTAL_ALIGNMENT_CENTER, DISPLAY.size.x - 8, 32 if _message.length() <= 22 else 16, AMBER)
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
