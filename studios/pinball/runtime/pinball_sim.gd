class_name PinballSim
extends Node2D
## The table's simulation: the balls and everything they touch, the lamps, the
## score and the rules. Godot's 2D physics moves the balls; this node decides
## what a touch means. It draws nothing and only reports [GameEvent]s.
##
## Runs at [constant TICK_RATE] physics ticks a second (see
## experiments/pinball_physics for why). Bodies live on the collision layers
## below. Every ramp has a layer of its own, for its rails and the balls on it, so
## those pass over everything else.

const TICK_RATE := 240
const LAYER_TABLE := 1
const LAYER_BALL := 2
const LAYER_GATE := 4
## The first ramp's layer. The others follow.
const LAYER_RAMP := 8

## Pixels per second squared: 9.81 m/s² on a 6.5° slope, for a rolling ball.
const GRAVITY := 470.0
const MAX_SPEED := 1900.0
const FRICTION := 0.3
const WALL_BOUNCE := 0.4
const POST_BOUNCE := 0.7
const FLIPPER_BOUNCE := 0.3
const TARGET_BOUNCE := 0.35
const BUMPER_KICK := 620.0
const SLING_KICK := 560.0
const HOLE_KICK := 520.0
## A ball faster than this jumps over a hole.
const HOLE_SPEED := 900.0
const SWING_TIME := 0.035
const LAUNCH_MIN := 560.0
const LAUNCH_MAX := 1350.0
const CHARGE_TIME := 0.9
const MAX_BALLS := 5
const NEXT_BALL_TIME := 1.0
## A ball that lies still this long gets a push, so no table can trap it.
const STUCK_TIME := 3.0
const RAIL_BOUNCE := 0.2
## Speed a ball keeps when it drops off a ramp.
const DROP_SPEED := 0.7
## A ball that a ramp doesn't let go falls through it after this long.
const RAMP_TIME := 8.0


class Ball:
	var body: RigidBody2D
	## Where it was one tick ago, to notice what it rolled over in between.
	var before: Vector2
	## In the launcher lane, until it is past the gate. The gate lets it through.
	var in_lane := true
	## Launched by the table, not by the player.
	var auto := false
	var lane_ticks := 0
	var still_ticks := 0
	## The hole holding it (-1 = none) and the tick it leaves.
	var hole := -1
	var hole_until := 0
	## Rollovers and holes it is on now: part index -> true.
	var over := {}
	## The ramp it is on (part index, -1 = none), how far along, and since when.
	var ramp := -1
	var progress := 0.0
	var ramp_since := 0
	## Dropped off a ramp, but not down yet, because something is in the way.
	var flying := false


class Ramp:
	var path: RampPath
	var layer: int
	## What the climb takes from a ball's speed, in pixels per second squared.
	var pull: float


var tick := 0
var score := 0
var multiplier := 1.0
## Balls still to play, with the one in play.
var balls_left := 0
var balls: Array[Ball] = []
## What happened since the runtime last looked.
var events: Array[GameEvent] = []
var interpreter: BlockInterpreter
var parts: Array = []
var cabinet: PinballCabinet
## Per part index: lamps that are lit (and drop targets that are down).
var lit: Array[bool] = []
## Per part index: 0 at rest to 1 up, for flippers.
var swing: Array[float] = []
## How far the plunger is pulled back, 0 to 1.
var charge := 0.0
var outcome := ""

var _definition: Dictionary
var _rng := RandomNumberGenerator.new()
var _bodies := {}  # part index -> body
var _index := {}  # part id -> index
var _ramps := {}  # part index -> Ramp
var _groups := {}  # group id -> indices of its lamps
## Touches since the last tick: [ball, part index].
var _touches: Array = []
## Events for the rules, dispatched at the end of a tick, so rules never start rules in the middle.
var _raised: Array = []
var _flipper_down := {"left": false, "right": false}
var _launch_held := false
var _save_until := 0
var _to_launch := 0  # balls the table still has to serve
var _next_ball_at := -1


func setup(definition: Dictionary, program: Dictionary) -> void:
	_definition = definition
	parts = definition["parts"]
	balls_left = int(definition["balls"])
	_rng.seed = int(definition["seed"])
	cabinet = PinballCabinet.new(definition["table"])
	lit.resize(parts.size())
	swing.resize(parts.size())
	for g in definition["groups"]:
		_groups[g["id"]] = []
	for i in parts.size():
		_index[parts[i]["id"]] = i
		if PinballParts.has_lamp(parts[i]["type"]) and parts[i].has("group"):
			_groups[parts[i]["group"]].append(i)
		_build_part(i)
	for line in cabinet.walls():
		_add_line(line, -1)
	_add_line(cabinet.gate, -1).collision_layer = LAYER_GATE
	interpreter = BlockInterpreter.new(program, _queries(), _actions())
	_raise(PinballBlocks.EVENT_GAME_START)
	_serve_ball()


func _enter_tree() -> void:
	var space := get_viewport().find_world_2d().space
	PhysicsServer2D.area_set_param(space, PhysicsServer2D.AREA_PARAM_GRAVITY, GRAVITY * float(_definition["table"]["gravity"]) / 100.0)
	PhysicsServer2D.area_set_param(space, PhysicsServer2D.AREA_PARAM_GRAVITY_VECTOR, Vector2.DOWN)


func is_over() -> bool:
	return outcome != ""


func results() -> Dictionary:
	return {"score": score, "outcome": outcome, "ticks": tick}


# --- Building the table -----------------------------------------------------------------

func _build_part(i: int) -> void:
	var part: Dictionary = parts[i]
	match part["type"]:
		"wall":
			_add_line(PinballParts.wall_line(part), i)
		"ramp":
			_build_ramp(i)
		"flipper":
			var body := AnimatableBody2D.new()
			body.sync_to_physics = false
			_add_body(body, i, FLIPPER_BOUNCE)
			body.position = PinballParts.position(part)
			body.rotation = PinballParts.flipper_angle(part, 0.0)
			_add_shape(body, _convex(PinballParts.flipper_outline(part)))
		"bumper", "post":
			var circle := CircleShape2D.new()
			circle.radius = float(part["radius"])
			var body := _add_body(StaticBody2D.new(), i, WALL_BOUNCE if part["type"] == "bumper" else POST_BOUNCE)
			body.position = PinballParts.position(part)
			_add_shape(body, circle)
		"sling":
			_add_shape(_add_body(StaticBody2D.new(), i, WALL_BOUNCE), _convex(PinballParts.sling_points(part)))
		"target":
			_add_shape(_add_body(StaticBody2D.new(), i, TARGET_BOUNCE), _convex(PinballParts.target_outline(part)))


func _build_ramp(i: int) -> void:
	var ramp := Ramp.new()
	ramp.path = RampPath.new(parts[i])
	ramp.layer = LAYER_RAMP << _ramps.size()
	ramp.pull = GRAVITY * float(_definition["table"]["gravity"]) / 100.0 * float(parts[i]["climb"]) / ramp.path.climb_length
	_ramps[i] = ramp
	_add_line(ramp.path.foot(), -1)
	for rail in ramp.path.rails():
		var body := _add_line(rail, -1)
		body.collision_layer = ramp.layer
		var slick := _material(RAIL_BOUNCE)
		slick.friction = 0.0
		body.set("physics_material_override", slick)


## A wall along a line, with round ends and corners.
func _add_line(line: PackedVector2Array, i: int) -> PhysicsBody2D:
	var body := _add_body(StaticBody2D.new(), i, WALL_BOUNCE)
	for k in line.size() - 1:
		var length := line[k].distance_to(line[k + 1])
		if length < 0.5:
			continue
		var capsule := CapsuleShape2D.new()
		capsule.radius = PinballParts.WALL / 2.0
		capsule.height = length + PinballParts.WALL
		var shape := _add_shape(body, capsule)
		shape.position = (line[k] + line[k + 1]) / 2.0
		shape.rotation = (line[k + 1] - line[k]).angle() + PI / 2.0
	return body


func _add_body(body: PhysicsBody2D, i: int, bounce: float) -> PhysicsBody2D:
	body.collision_layer = LAYER_TABLE
	body.collision_mask = 0
	body.set("physics_material_override", _material(bounce))
	body.set_meta("part", i)
	add_child(body)
	if i >= 0:
		_bodies[i] = body
	return body


static func _add_shape(body: PhysicsBody2D, shape: Shape2D) -> CollisionShape2D:
	var node := CollisionShape2D.new()
	node.shape = shape
	body.add_child(node)
	return node


static func _convex(points: PackedVector2Array) -> ConvexPolygonShape2D:
	var shape := ConvexPolygonShape2D.new()
	shape.set_point_cloud(points)
	return shape


static func _material(bounce: float) -> PhysicsMaterial:
	var material := PhysicsMaterial.new()
	material.friction = FRICTION
	material.bounce = bounce
	return material


# --- Balls --------------------------------------------------------------------------------

## A new ball in the launcher lane. An auto ball launches by itself.
func _serve_ball(auto := false) -> void:
	var ball := Ball.new()
	ball.auto = auto
	ball.before = cabinet.launch
	var body := RigidBody2D.new()
	body.mass = 0.08
	body.inertia = 0.4 * body.mass * PinballParts.BALL_RADIUS * PinballParts.BALL_RADIUS  # a rolling sphere
	body.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	body.angular_damp = 0.0
	body.can_sleep = false
	body.collision_layer = LAYER_BALL
	body.collision_mask = LAYER_TABLE | LAYER_BALL
	body.physics_material_override = _material(0.0)
	body.continuous_cd = RigidBody2D.CCD_MODE_CAST_RAY
	body.contact_monitor = true
	body.max_contacts_reported = 8
	body.position = cabinet.launch
	var circle := CircleShape2D.new()
	circle.radius = PinballParts.BALL_RADIUS
	_add_shape(body, circle)
	body.body_entered.connect(func(other: Node):
		if other.has_meta("part") and int(other.get_meta("part")) >= 0:
			_touches.append([ball, int(other.get_meta("part"))]))
	ball.body = body
	add_child(body)
	balls.append(ball)


## Puts a ball somewhere with a speed. Also for tests.
func place_ball(ball: Ball, at: Vector2, velocity: Vector2) -> void:
	PhysicsServer2D.body_set_state(ball.body.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(0.0, at))
	ball.body.position = at
	ball.body.linear_velocity = velocity
	ball.body.angular_velocity = 0.0
	ball.before = at
	ball.in_lane = cabinet.in_lane(at)
	ball.ramp = -1
	ball.flying = false
	_set_layers(ball)


## What a ball collides with: the table, or only the ramp it is on. The gate is
## a wall only for balls that are not in the lane.
func _set_layers(ball: Ball) -> void:
	if ball.flying:
		ball.body.collision_layer = 0
		ball.body.collision_mask = 0
	elif ball.ramp >= 0:
		ball.body.collision_layer = _ramps[ball.ramp].layer
		ball.body.collision_mask = _ramps[ball.ramp].layer
	else:
		ball.body.collision_layer = LAYER_BALL
		ball.body.collision_mask = LAYER_TABLE | LAYER_BALL | (0 if ball.in_lane else LAYER_GATE)


## True while a ball waits on the plunger.
func ball_ready() -> bool:
	return balls.any(_rests_on_plunger)


func _rests_on_plunger(ball: Ball) -> bool:
	return ball.in_lane and ball.body.position.y > cabinet.launch.y - 4.0


func _launch(ball: Ball, power: float) -> void:
	place_ball(ball, ball.body.position, Vector2(0, -lerpf(LAUNCH_MIN, LAUNCH_MAX, power)))
	if not ball.auto:
		_save_until = tick + int(_definition["ball_save"]) * TICK_RATE
	ball.auto = false
	_emit(&"launched", {"pos": ball.body.position})
	_raise(PinballBlocks.EVENT_BALL_LAUNCHED)


func _lose_ball(ball: Ball) -> void:
	balls.erase(ball)
	ball.body.queue_free()
	if tick < _save_until:
		_to_launch += 1
		_emit(&"ball_saved")
		_emit(&"message", {"text": "BALL SAVED"})
		return
	if not balls.is_empty() or _to_launch > 0:
		return
	balls_left -= 1
	_next_ball_at = tick + int(NEXT_BALL_TIME * TICK_RATE)
	_emit(&"ball_lost")
	_raise(PinballBlocks.EVENT_BALL_LOST)


# --- One tick -------------------------------------------------------------------------------

## [param controls]: {"left", "right", "launch"} as booleans. Call once per
## physics tick, before the physics server moves the balls.
func step(controls: Dictionary) -> void:
	if is_over():
		return
	tick += 1
	var delta := 1.0 / TICK_RATE
	_move_flippers(controls, delta)
	_handle_touches()
	for ball: Ball in balls.duplicate():
		_step_ball(ball)
	_step_plunger(controls.get("launch", false), delta)
	if _to_launch > 0 and balls.size() < MAX_BALLS and not balls.any(func(b): return b.in_lane):
		_to_launch -= 1
		_serve_ball(true)
	if tick == _next_ball_at:
		if balls_left <= 0:
			_end("lose")
			return
		_serve_ball()
	if tick % TICK_RATE == 0:
		_raise(PinballBlocks.EVENT_EVERY_SECOND)
	# Rules may raise more events. Those wait for the next tick, so a loop of rules cannot hang.
	var raised := _raised
	_raised = []
	for r in raised:
		if is_over():
			return
		interpreter.dispatch(r[0], r[1])


func _move_flippers(controls: Dictionary, delta: float) -> void:
	for s: String in _flipper_down:
		var down: bool = controls.get(s, false)
		if down and not _flipper_down[s]:
			_emit(&"flipper", {"side": s})
		_flipper_down[s] = down
	for i in parts.size():
		if parts[i]["type"] != "flipper":
			continue
		var time := delta if _flipper_down[parts[i]["side"]] else -delta * 0.6
		# The swing speeds up on the way: the angle grows with the square of the time.
		swing[i] = clampf(swing[i] + time / SWING_TIME, 0.0, 1.0)
		_bodies[i].rotation = PinballParts.flipper_angle(parts[i], swing[i] * swing[i])


func _handle_touches() -> void:
	var touches := _touches
	_touches = []
	for t in touches:
		var ball: Ball = t[0]
		var i: int = t[1]
		if not ball in balls or ball.hole >= 0:
			continue
		var part: Dictionary = parts[i]
		var body := ball.body
		match part["type"]:
			"bumper":
				var away := (body.position - PinballParts.position(part)).normalized()
				body.linear_velocity = away * BUMPER_KICK * _power(part)
				_part_event(&"bumper_hit", PinballBlocks.EVENT_BUMPER, i)
			"sling":
				var out := PinballParts.sling_out(part)
				var points := PinballParts.sling_points(part)
				if (body.position - points[0]).dot(out) < PinballParts.BALL_RADIUS * 0.7:
					continue  # touched one of the other sides
				var along := (points[2] - points[0]).normalized()
				body.linear_velocity = out * SLING_KICK * _power(part) + along * body.linear_velocity.dot(along)
				_part_event(&"sling_hit", PinballBlocks.EVENT_SLING, i)
			"target":
				if part["drop"] and lit[i]:
					continue
				_part_event(&"target_hit", PinballBlocks.EVENT_TARGET, i)
				_set_lit(i, true)


static func _power(part: Dictionary) -> float:
	return float(part["power"]) / 100.0


func _step_ball(ball: Ball) -> void:
	var body := ball.body
	if ball.hole >= 0:
		if tick >= ball.hole_until:
			_leave_hole(ball)
		return
	var at := body.position
	if not at.is_finite() or at.y > PinballParts.SIZE.y + PinballParts.BALL_RADIUS * 2.0 and not ball.in_lane \
			or not Rect2(Vector2.ZERO, PinballParts.SIZE).grow(60.0).has_point(at):
		_lose_ball(ball)
		return
	if body.linear_velocity.length() > MAX_SPEED:
		body.linear_velocity = body.linear_velocity.limit_length(MAX_SPEED)
	if ball.flying:
		_land(ball)
	elif ball.ramp >= 0:
		_step_ramp(ball, at)
	if ball.flying or ball.ramp >= 0:
		ball.before = at
		return
	if ball.in_lane != cabinet.in_lane(at) and (not ball.in_lane or cabinet.past_gate(at)):
		ball.in_lane = not ball.in_lane
		_set_layers(ball)
	if ball.in_lane and at.y > cabinet.launch.y and body.linear_velocity.y >= 0.0:
		# The plunger's tip carries it.
		place_ball(ball, cabinet.launch, Vector2.ZERO)
	ball.lane_ticks = ball.lane_ticks + 1 if _rests_on_plunger(ball) else 0
	if ball.auto and ball.lane_ticks > TICK_RATE / 2:
		_launch(ball, _rng.randf_range(0.6, 0.95))
	_roll_over(ball, at)
	_take_ramp(ball, at)
	_free_if_stuck(ball)
	ball.before = at


## Lights rollovers and falls into holes on the way since the last tick.
func _roll_over(ball: Ball, at: Vector2) -> void:
	for i in parts.size():
		var type: String = parts[i]["type"]
		if type != "rollover" and type != "hole":
			continue
		var center := PinballParts.position(parts[i])
		var distance := center.distance_to(Geometry2D.get_closest_point_to_segment(center, ball.before, at))
		var reach := PinballParts.ROLLOVER_RADIUS if type == "rollover" else PinballParts.HOLE_RADIUS * 0.8
		if ball.over.has(i):
			if distance > reach + 4.0:
				ball.over.erase(i)
			continue
		if distance > reach or type == "hole" and (ball.body.linear_velocity.length() > HOLE_SPEED or _hole_taken(i)):
			continue
		ball.over[i] = true
		if type == "rollover":
			_part_event(&"rollover", PinballBlocks.EVENT_ROLLOVER, i)
			_set_lit(i, true)
			continue
		ball.hole = i
		ball.hole_until = tick + int(float(parts[i]["hold"]) * TICK_RATE)
		place_ball(ball, center, Vector2.ZERO)
		ball.body.freeze = true
		_part_event(&"hole_entered", PinballBlocks.EVENT_HOLE, i)
		return


func _take_ramp(ball: Ball, at: Vector2) -> void:
	if ball.hole >= 0 or ball.in_lane:
		return
	for i in _ramps:
		if _ramps[i].path.entered(ball.before, at):
			ball.ramp = i
			ball.progress = 0.0
			ball.ramp_since = tick
			_set_layers(ball)
			_emit(&"ramp_entered", {"part": i, "pos": at})
			return


## On a ramp the rails guide the ball. The climb slows it down, so a ball that
## is too slow rolls back out of the mouth.
func _step_ramp(ball: Ball, at: Vector2) -> void:
	var ramp: Ramp = _ramps[ball.ramp]
	var path := ramp.path
	var i := ball.ramp
	var body := ball.body
	ball.progress = path.progress_of(at, ball.progress)
	var along := path.direction(ball.progress)
	if ball.progress < path.climb_length:
		if (at - path.line[0]).dot(path.direction(0.0)) < 0.0:
			ball.ramp = -1
			_set_layers(ball)
			return
		body.linear_velocity -= along * ramp.pull / TICK_RATE
	var fell := at.distance_to(path.point(ball.progress)) > path.half + PinballParts.BALL_RADIUS or tick - ball.ramp_since > RAMP_TIME * TICK_RATE
	if fell or (at - path.line[-1]).dot(path.direction(path.length)) > 0.0 and ball.progress > path.length - 1.0:
		ball.ramp = -1
		ball.flying = true
		body.linear_velocity *= DROP_SPEED
		_set_layers(ball)
		if not fell:
			_part_event(&"ramp_made", PinballBlocks.EVENT_RAMP, i)
		_land(ball)
		return
	ball.still_ticks = ball.still_ticks + 1 if body.linear_velocity.length() < 12.0 and ball.progress >= path.climb_length else 0
	if ball.still_ticks > TICK_RATE / 2:
		ball.still_ticks = 0
		body.linear_velocity = along * 200.0


## Puts a ball that dropped off a ramp on the table, as soon as it has room.
func _land(ball: Ball) -> void:
	var room := PhysicsShapeQueryParameters2D.new()
	room.shape_rid = PhysicsServer2D.body_get_shape(ball.body.get_rid(), 0)
	room.transform = Transform2D(0.0, ball.body.position)
	room.collision_mask = LAYER_TABLE | LAYER_BALL
	if get_world_2d().direct_space_state.intersect_shape(room, 1).is_empty():
		ball.flying = false
		ball.in_lane = cabinet.in_lane(ball.body.position)
		_set_layers(ball)


func _hole_taken(i: int) -> bool:
	return balls.any(func(b): return b.hole == i)


## Where a hole throws to now, in degrees. Rules can turn it with a variable.
func hole_angle(i: int) -> float:
	var part := parts[i] as Dictionary
	var turned := 0.0
	if part["aim"] == "variable":
		turned = float(interpreter.variables.get(part["variable"], 0.0)) * float(part["turn"])
	return fposmod(float(part["angle"]) + turned, 360.0)


func _leave_hole(ball: Ball) -> void:
	var part: Dictionary = parts[ball.hole]
	var angle := hole_angle(ball.hole) + _rng.randf_range(-3.0, 3.0)
	if part["aim"] == "random":
		angle += _rng.randf_range(-1.0, 1.0) * float(part["spread"])
	ball.body.freeze = false
	place_ball(ball, PinballParts.position(part), Vector2.from_angle(deg_to_rad(angle)) * HOLE_KICK * _power(part))
	_emit(&"hole_left", {"part": ball.hole, "pos": ball.body.position})
	ball.hole = -1


func _free_if_stuck(ball: Ball) -> void:
	var held: bool = _flipper_down["left"] or _flipper_down["right"]
	if ball.in_lane or held or ball.body.linear_velocity.length() > 12.0:
		ball.still_ticks = 0
		return
	ball.still_ticks += 1
	if ball.still_ticks > STUCK_TIME * TICK_RATE:
		ball.still_ticks = 0
		ball.body.linear_velocity = Vector2.from_angle(_rng.randf_range(-PI, 0.0)) * 260.0


func _step_plunger(held: bool, delta: float) -> void:
	if held:
		if ball_ready():
			charge = minf(1.0, charge + delta / CHARGE_TIME)
	elif _launch_held and charge > 0.0:
		for ball in balls:
			if _rests_on_plunger(ball):
				_launch(ball, charge)
				break
		charge = 0.0
	_launch_held = held


# --- Lamps, groups and events ------------------------------------------------------------------

func _set_lit(i: int, on: bool) -> void:
	if lit[i] == on:
		return
	var group: String = parts[i].get("group", "")
	lit[i] = on
	if parts[i]["type"] == "target" and parts[i]["drop"]:
		_bodies[i].collision_layer = 0 if on else LAYER_TABLE
	if on and group != "" and _group_lit(group):
		_emit(&"group_complete", {"group": group})
		_raise(PinballBlocks.EVENT_GROUP, {"group": group})


func _group_lit(group: String) -> bool:
	return not _groups[group].is_empty() and _groups[group].all(func(i): return lit[i])


func _part_event(type: StringName, rule_event: String, i: int) -> void:
	_emit(type, {"part": i, "pos": PinballParts.position(parts[i])})
	_raise(rule_event, {"part": parts[i]["id"], "group": parts[i].get("group", "")})


func _emit(type: StringName, data: Dictionary = {}) -> void:
	events.append(GameEvent.new(type, tick, data))


func _raise(event_id: String, context: Dictionary = {}) -> void:
	_raised.append([event_id, context])


func _end(p_outcome: String) -> void:
	outcome = p_outcome
	for ball in balls:
		ball.body.queue_free()
	balls.clear()
	_emit(&"game_over", results())


# --- What rules can ask and do -------------------------------------------------------------------

func _queries() -> Dictionary:
	return {
		"part_is": func(p, c): return c.get("part", "") == p["part"],
		"group_is": func(p, c): return c.get("group", "") == p["group"],
		"light_on": func(p, _c): return lit[_index[p["part"]]],
		"group_lit": func(p, _c): return _group_lit(p["group"]),
		"score_at_least": func(p, _c): return score >= p["amount"],
		"balls_in_play": func(p, _c): return balls.size() >= p["amount"],
		"balls_left": func(p, _c): return balls_left <= p["amount"],
		"chance": func(p, _c): return _rng.randi_range(1, 100) <= p["percent"],
	}


func _actions() -> Dictionary:
	return {
		"add_score": func(p, _c): score = maxi(0, score + roundi(p["amount"] * multiplier)),
		"add_multiplier": func(p, _c): multiplier = clampf(multiplier + p["value"], 1.0, 99.0),
		"reset_multiplier": func(_p, _c): multiplier = 1.0,
		"light": func(p, _c): _set_lit(_index[p["part"]], true),
		"unlight": func(p, _c): _set_lit(_index[p["part"]], false),
		"light_next": _light_next,
		"reset_group": func(p, _c):
			for i in _groups[p["group"]]:
				_set_lit(i, false),
		"add_ball": func(p, _c): _to_launch = mini(_to_launch + p["count"], MAX_BALLS),
		"extra_ball": func(_p, _c):
			balls_left = mini(balls_left + 1, 9)
			_emit(&"extra_ball"),
		"save_ball": func(p, _c): _save_until = maxi(_save_until, tick + p["seconds"] * TICK_RATE),
		"show_message": func(p, _c): _emit(&"message", {"text": p["text"]}),
		"win_game": func(_p, _c): _end("win"),
		"end_game": func(_p, _c): _end("lose"),
		"play_music_section": func(p, _c): _emit(&"music", {"op": "section", "section": p["section"], "switch": p["switch"]}),
		"stop_music": func(_p, _c): _emit(&"music", {"op": "stop"}),
		"set_music_speed": func(p, _c): _emit(&"music", {"op": "speed", "percent": p["percent"]}),
		"play_sound": func(p, _c): _emit(&"sound", {"sound": p["sound"]}),
	}


func _light_next(p: Dictionary, _c: Dictionary) -> void:
	for i in _groups[p["group"]]:
		if not lit[i]:
			_set_lit(i, true)
			return


## Seconds left in which a lost ball comes back.
func save_seconds() -> int:
	return maxi(0, ceili(float(_save_until - tick) / TICK_RATE))
