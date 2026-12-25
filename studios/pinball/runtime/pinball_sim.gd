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
## The first ramp's layer. The others follow, up to PinballFormat.MAX_RAMPS.
const LAYER_RAMP := 8
## The upper floor has layers of its own for what stands on it and its balls.
const LAYER_UPPER := 1 << 16
const LAYER_UPPER_BALL := 1 << 17
## Speed a ball keeps when it drops through a layer hole: nearly straight down.
const LAYER_HOLE_KEEP := 0.1

## Pixels per second squared: 9.81 m/s² on a 6.5° slope, for a rolling ball.
const GRAVITY := 470.0
const MAX_SPEED := 1900.0
## The table's own friction, at 100%. It works on a ball in proportion to the force that
## presses it down: [constant WEIGHT_PULL] times the cosine of the slope, per unit of mass.
const WEIGHT_PULL := 5810.0  # 9.81 m/s² in pixels
const SLOPE_SINE := 0.1132  # of 6.5°
const SLIDE_FRICTION := 0.15
const ROLL_FRICTION := 0.005
const FRICTION := 0.3
const WALL_BOUNCE := 0.4
const POST_BOUNCE := 0.7
const FLIPPER_BOUNCE := 0.3
const TARGET_BOUNCE := 0.35
const BUMPER_KICK := 620.0
const SLING_KICK := 560.0
const HOLE_KICK := 520.0
## Two slingshots could play a ball back and forth forever. After this many kicks in a
## row, with nothing else touched, every further one has only this share of the last one's speed.
const SLING_ROW := 4
const SLING_FADE := 0.85
## A ball faster than this jumps over a hole.
const HOLE_SPEED := 900.0
## Speed a nudge gives the balls. Up is a push from the front of the machine.
const NUDGES := {"nudge_left": Vector2(-120, -40), "nudge_right": Vector2(120, -40), "nudge_up": Vector2(0, -140)}
## Every nudge adds 1 to the sway, which calms down by this much a second. More
## than [constant MAX_SWAY] is a warning, or a tilt when there are none left.
const SWAY_CALM := 0.85
const MAX_SWAY := 2.0
## How hard a magnet pulls at its middle, in pixels per second squared, and the
## part of that which is left at the edge of its reach.
const MAGNET_PULL := 1600.0
const MAGNET_EDGE := 0.4
## Share of its speed a ball loses each second in a magnet's field, so it comes to rest.
const MAGNET_DRAG := 4.0
## A magnet holds a ball that is this near and this slow.
const MAGNET_CATCH := 8.0
const MAGNET_SPEED := 160.0
## Half turns a second a spinner gets from a ball's speed (pixels per second), at
## most, and how it slows down: by a share of its speed, and by a fixed amount.
const SPIN_PER_SPEED := 0.03
const MAX_SPIN := 40.0
const SPIN_DRAG := 1.1
const SPIN_FRICTION := 2.0
## Most points one rule action adds, whatever a variable says.
const MAX_POINTS := 1000000000.0
const SWING_TIME := 0.035
const LAUNCH_MIN := 560.0
const LAUNCH_MAX := 1350.0
const CHARGE_TIME := 0.9
const MAX_BALLS := 5
const NEXT_BALL_TIME := 1.0
## A ball that lies still this long gets a push, so no table can trap it.
const STUCK_TIME := 3.0
const RAIL_BOUNCE := 0.2
## Even the lightest ball loses some speed when it bounces.
const MAX_BOUNCE := 0.9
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
	## The hole or magnet holding it (-1 = none) and the tick it leaves.
	var hole := -1
	var hole_until := 0
	## Rollovers and holes it is on now: part index -> true.
	var over := {}
	## The ramp it is on (part index, -1 = none), how far along, and since when.
	var ramp := -1
	var progress := 0.0
	var ramp_since := 0
	## Magnets that let it go, until it is out of their reach: part index -> true.
	var let_go := {}
	## One-way walls it may pass now: part index -> true.
	var open := {}
	## 0 on the table, 1 on the upper floor.
	var level := 0
	## Dropped off a ramp or a floor, but not down yet, because something is in the way.
	var flying := false
	## Slingshots that kicked it since it last touched anything else.
	var slung := 0
	## The velocity it would have if it rolled the way it spins now. A push changes only the
	## speed, so after one the ball slides until friction has made the two equal.
	var roll := Vector2.ZERO
	## Its velocity when the last tick was done.
	var velocity := Vector2.ZERO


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
## Per part index: what its lamp does (PinballParts.Lamp). A lit drop target is down.
var lamps: Array[int] = []
## Per part index: 0 at rest to 1 up, for flippers.
var swing: Array[float] = []
## Per part index: half turns a second, and half turns so far, for spinners.
var spin: Array[float] = []
var turned: Array[float] = []
## Per part index: true for a magnet that is on.
var magnets_on: Array[bool] = []
## Part index -> the color a rule gave it.
var colors := {}
## How far the plunger is pulled back, 0 to 1.
var charge := 0.0
var outcome := ""
## How fast kicks and flippers send the ball, and how much it bounces: 1 for a normal
## ball, less for a heavy one. The same push gives a ball of twice the weight
## 1 / sqrt(2) of the speed. Rolling down the slope doesn't depend on the weight.
var _ease := 1.0
## How fast the table's friction slows a sliding and a rolling ball, in pixels per second
## squared. Both are 0 on a table without friction. A ball's weight makes no difference:
## a heavy one is pressed down harder, but is also harder to slow down.
var _slide_drag := 0.0
var _roll_drag := 0.0
## Nudged too hard: flippers, kicks and scoring are off until the ball is lost.
var tilted := false
## Tilt warnings given on this ball.
var warnings := 0

var _definition: Dictionary
var _rng := RandomNumberGenerator.new()
var _bodies := {}  # part index -> body
var _index := {}  # part id -> index
var _ramps := {}  # part index -> Ramp
var _groups := {}  # group id -> indices of its lamps
var _floors: Array[PackedVector2Array] = []
## Per part index: "kick", "hold" and "direction" -> the variable that holds it.
var _live: Array[Dictionary] = []
var _one_ways: Array[int] = []
var _spinners: Array[int] = []
var _magnets: Array[int] = []
## Hole index -> index of the hole its balls come out of.
var _exits := {}
## Points the running rule added so far.
var _added := 0
var _timers := {}  # name -> tick it runs out
## Lamps that rules set while they handle one event.
var _set_by_rules := {}
## Touches since the last tick: [ball, part index].
var _touches: Array = []
## Events for the rules: [event, context, part that lights up or -1]. Dispatched at the end of a tick, so rules never start rules in the middle.
var _raised: Array = []
var _flipper_down := {"left": false, "right": false}
var _launch_held := false
var _nudge_held := {}
var _sway := 0.0
var _save_until := 0
var _to_launch := 0  # balls the table still has to serve
var _next_ball_at := -1


func setup(definition: Dictionary, program: Dictionary) -> void:
	_definition = definition
	parts = definition["parts"]
	balls_left = int(definition["balls"])
	_ease = sqrt(100.0 / float(definition["ball_weight"]))
	var tilt := asin(minf(1.0, SLOPE_SINE * float(definition["table"]["gravity"]) / 100.0))
	var pressed := WEIGHT_PULL * cos(tilt) * float(definition["table"]["friction"]) / 100.0
	_slide_drag = SLIDE_FRICTION * pressed
	_roll_drag = ROLL_FRICTION * pressed
	_rng.seed = int(definition["seed"])
	cabinet = PinballCabinet.new(definition["table"])
	lamps.resize(parts.size())
	swing.resize(parts.size())
	spin.resize(parts.size())
	turned.resize(parts.size())
	magnets_on.resize(parts.size())
	for g in definition["groups"]:
		_groups[g["id"]] = []
	for i in parts.size():
		_index[parts[i]["id"]] = i
		if PinballParts.has_lamp(parts[i]["type"]) and parts[i].has("group"):
			_groups[parts[i]["group"]].append(i)
		_build_part(i)
		if PinballParts.has_lamp(parts[i]["type"]):
			_show_lamp(i, PinballParts.LAMP_STATES.find(parts[i]["start"]))
	for i in parts.size():
		if parts[i]["type"] == "hole":
			_exits[i] = _index.get(parts[i]["exit"], i)
	for line in cabinet.walls():
		_add_line(line, -1)
	_add_line(cabinet.shell, -1).collision_layer = LAYER_UPPER
	_add_line(cabinet.gate, -1).collision_layer = LAYER_GATE
	interpreter = BlockInterpreter.new(program, _queries(), _actions())
	interpreter.rule_fired.connect(func(_event, _rule): _added = 0)
	for part in parts:
		var own := {}
		var names := PinballParts.variables(part)
		for name: String in names:
			# Of parts with the same name, rules change the first.
			if not interpreter.variables.has(name):
				interpreter.variables[name] = float(part[names[name]])
				own[name.get_slice(".", 0)] = name
		_live.append(own)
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
		"one_way":
			_add_line(PinballParts.one_way_line(part), i)
			_one_ways.append(i)
		"spinner":
			_spinners.append(i)
		"magnet":
			_magnets.append(i)
			magnets_on[i] = part["on"]
		"floor":
			_floors.append(PinballParts.floor_outline(part))
			for rail in PinballParts.floor_rails(part):
				_add_line(rail, -1).collision_layer = LAYER_UPPER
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
	_add_line(ramp.path.foot(), -1).collision_layer = _table_layer(i)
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
	body.collision_layer = _table_layer(i)
	body.collision_mask = 0
	body.set("physics_material_override", _material(minf(bounce * _ease, MAX_BOUNCE)))
	body.set_meta("part", i)
	add_child(body)
	if i >= 0:
		_bodies[i] = body
	return body


## The collision layer of what stands beside a part, on the table or the upper floor.
func _table_layer(i: int) -> int:
	return LAYER_UPPER if i >= 0 and PinballParts.level(parts[i]) == 1 else LAYER_TABLE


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
	for i in _one_ways:
		_open_one_way(ball, i, _beyond(i, cabinet.launch).x < 0.0)
	balls.append(ball)


## Puts a ball somewhere on its level with a speed. Also for tests.
func place_ball(ball: Ball, at: Vector2, velocity: Vector2) -> void:
	PhysicsServer2D.body_set_state(ball.body.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(0.0, at))
	ball.body.position = at
	ball.body.linear_velocity = velocity
	ball.body.angular_velocity = 0.0
	ball.roll = velocity
	ball.velocity = velocity
	ball.before = at
	ball.in_lane = ball.level == 0 and cabinet.in_lane(at)
	ball.ramp = -1
	ball.flying = false
	for i in _one_ways:
		_open_one_way(ball, i, _beyond(i, at).x < 0.0)
	_set_layers(ball)


## Where a place is, seen from a one-way wall: x is how far beyond it in the
## direction it lets balls through, y how far from its middle to the side.
func _beyond(i: int, at: Vector2) -> Vector2:
	return (at - PinballParts.position(parts[i])).rotated(-deg_to_rad(parts[i]["angle"]))


func _open_one_way(ball: Ball, i: int, open: bool) -> void:
	if ball.open.has(i) == open:
		return
	if open:
		ball.open[i] = true
		ball.body.add_collision_exception_with(_bodies[i])
	else:
		ball.open.erase(i)
		ball.body.remove_collision_exception_with(_bodies[i])


## A one-way wall is not there for a ball behind it, and closes once the ball is
## all the way through. One that only touches the front never opens it.
func _pass_one_ways(ball: Ball, at: Vector2) -> void:
	for i in _one_ways:
		var seen := _beyond(i, at)
		if not ball.open.has(i):
			_open_one_way(ball, i, seen.x < 0.0)
			continue
		var room := PinballParts.BALL_RADIUS + PinballParts.WALL / 2.0
		var beside := absf(seen.y) - float(parts[i]["length"]) / 2.0
		if seen.x < room and (seen.x < 0.0 or beside < room):
			continue
		_open_one_way(ball, i, false)
		if beside < 0.0 and PinballParts.level(parts[i]) == ball.level and not ball.flying and ball.ramp < 0:
			_part_event(&"one_way_passed", PinballBlocks.EVENT_ONE_WAY, i)


## True while a ball is on its way through a one-way wall.
func is_open(i: int) -> bool:
	return balls.any(func(b):
		var seen := _beyond(i, b.body.position)
		return b.open.has(i) and b.level == PinballParts.level(parts[i]) and b.ramp < 0 and seen.x > -PinballParts.BALL_RADIUS - 4.0 and absf(seen.y) < float(parts[i]["length"]) / 2.0)


## What a ball collides with: the table or the upper floor, or only the ramp it is on. The gate is
## a wall only for balls that are not in the lane.
func _set_layers(ball: Ball) -> void:
	if ball.flying:
		ball.body.collision_layer = 0
		ball.body.collision_mask = 0
	elif ball.ramp >= 0:
		ball.body.collision_layer = _ramps[ball.ramp].layer
		ball.body.collision_mask = _ramps[ball.ramp].layer
	elif ball.level == 1:
		ball.body.collision_layer = LAYER_UPPER_BALL
		ball.body.collision_mask = LAYER_UPPER | LAYER_UPPER_BALL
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
	if tick < _save_until and not tilted:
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
	_nudge(controls, delta)
	_move_flippers({} if tilted else controls, delta)
	_handle_touches()
	_turn_spinners(delta)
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
		tilted = false
		warnings = 0
		_sway = 0.0
		_serve_ball()
	if tick % TICK_RATE == 0:
		_raise(PinballBlocks.EVENT_EVERY_SECOND)
	for timer in _timers.keys():
		if tick >= _timers[timer]:
			_timers.erase(timer)
			_emit(&"timer_done", {"text": timer})
			_raise(PinballBlocks.EVENT_TIMER, {"timer": timer})
	# Rules may raise more events. Those wait for the next tick, so a loop of rules cannot hang.
	var raised := _raised
	_raised = []
	for r in raised:
		if is_over():
			return
		_set_by_rules.clear()
		interpreter.dispatch(r[0], r[1])
		_tidy_variables()
		# A hit lights its lamp only now, so rules can ask how it was before, and decide otherwise.
		if r[2] >= 0 and not _set_by_rules.has(r[2]):
			_set_lamp(r[2], PinballParts.Lamp.LIT)


## Keeps the variables of parts within what their settings allow.
func _tidy_variables() -> void:
	for i in _live.size():
		for kind in _live[i]:
			var name: String = _live[i][kind]
			var value: float = interpreter.variables[name]
			if kind == "direction":
				interpreter.variables[name] = fposmod(value, 360.0)
				continue
			var spec: Dictionary = PinballParts.TYPES[parts[i]["type"]]["settings"][PinballParts.LIVE[kind]]
			interpreter.variables[name] = clampf(value, spec["min"], spec["max"])


## A part's "kick", "hold" or "direction" as it is now.
func value_of(i: int, kind: String) -> float:
	return float(interpreter.variables[_live[i][kind]] if _live[i].has(kind) else parts[i][PinballParts.LIVE[kind]])


## A press of a nudge button pushes every ball that is rolling.
func _nudge(controls: Dictionary, delta: float) -> void:
	_sway = maxf(0.0, _sway - SWAY_CALM * delta)
	var strength := float(_definition["nudge"]["strength"]) / 100.0
	for button: String in NUDGES:
		var down: bool = controls.get(button, false)
		var pressed: bool = down and not _nudge_held.get(button, false)
		_nudge_held[button] = down
		var rolling := balls.filter(func(b): return not b.in_lane and b.hole < 0)
		if not pressed or tilted or strength <= 0.0 or rolling.is_empty():
			continue
		for ball in rolling:
			ball.body.linear_velocity += NUDGES[button] * strength
		_emit(&"nudged", {"by": NUDGES[button].normalized()})
		_raise(PinballBlocks.EVENT_NUDGED)
		_sway += 1.0
		if _sway <= MAX_SWAY:
			continue
		# A warning gives a moment to stop.
		_sway = 1.0
		if warnings < int(_definition["nudge"]["warnings"]):
			warnings += 1
			_emit(&"tilt_warning")
			_emit(&"message", {"text": "Danger"})
			_raise(PinballBlocks.EVENT_WARNING)
			continue
		tilted = true
		charge = 0.0
		_to_launch = 0
		for ball in balls:
			ball.auto = ball.auto or ball.in_lane
		_emit(&"tilted")
		_raise(PinballBlocks.EVENT_TILTED)


func _move_flippers(controls: Dictionary, delta: float) -> void:
	for s: String in _flipper_down:
		var down: bool = controls.get(s, false)
		if down and not _flipper_down[s]:
			_emit(&"flipper", {"side": s})
			_raise(PinballBlocks.EVENT_LEFT if s == "left" else PinballBlocks.EVENT_RIGHT)
		_flipper_down[s] = down
	for i in parts.size():
		if parts[i]["type"] != "flipper":
			continue
		var time := delta if _flipper_down[parts[i]["side"]] else -delta * 0.6
		# The swing speeds up on the way: the angle grows with the square of the time.
		swing[i] = clampf(swing[i] + time * _ease / SWING_TIME, 0.0, 1.0)
		_bodies[i].rotation = PinballParts.flipper_angle(parts[i], swing[i] * swing[i])


func _handle_touches() -> void:
	var touches := _touches
	_touches = []
	if tilted:
		return
	for t in touches:
		var ball: Ball = t[0]
		var i: int = t[1]
		if not ball in balls or ball.hole >= 0:
			continue
		var part: Dictionary = parts[i]
		var body := ball.body
		if part["type"] != "sling":
			ball.slung = 0
		match part["type"]:
			"bumper":
				var away := (body.position - PinballParts.position(part)).normalized()
				body.linear_velocity = away * BUMPER_KICK * _power(i) * _ease
				_part_event(&"bumper_hit", PinballBlocks.EVENT_BUMPER, i)
			"sling":
				var out := PinballParts.sling_out(part)
				var points := PinballParts.sling_points(part)
				if (body.position - points[0]).dot(out) < PinballParts.BALL_RADIUS * 0.7:
					continue  # touched one of the other sides
				var along := (points[2] - points[0]).normalized()
				ball.slung += 1
				var fade := pow(SLING_FADE, maxi(0, ball.slung - SLING_ROW))
				body.linear_velocity = out * SLING_KICK * _power(i) * _ease * fade + along * body.linear_velocity.dot(along)
				_part_event(&"sling_hit", PinballBlocks.EVENT_SLING, i)
			"target":
				if part["drop"] and is_lit(i):
					continue
				_part_event(&"target_hit", PinballBlocks.EVENT_TARGET, i)


func _power(i: int) -> float:
	return value_of(i, "kick") / 100.0


func _step_ball(ball: Ball) -> void:
	var body := ball.body
	if ball.hole >= 0:
		if parts[ball.hole]["type"] == "magnet":
			if tick >= ball.hole_until or not _pulls(ball.hole):
				_let_go(ball)
		elif tick >= ball.hole_until and not _must_wait(ball):
			_leave_hole(ball)
		return
	var at := body.position
	if not at.is_finite() or at.y > PinballParts.SIZE.y + PinballParts.BALL_RADIUS * 2.0 and not ball.in_lane \
			or not Rect2(Vector2.ZERO, PinballParts.SIZE).grow(60.0).has_point(at):
		_lose_ball(ball)
		return
	if body.linear_velocity.length() > MAX_SPEED:
		body.linear_velocity = body.linear_velocity.limit_length(MAX_SPEED)
	_pass_one_ways(ball, at)
	if ball.flying:
		_land(ball)
	elif ball.ramp >= 0:
		_step_ramp(ball, at)
	if ball.flying or ball.ramp >= 0:
		_rub(ball)
		ball.before = at
		return
	if ball.level == 1 and not _on_floor(at):
		_drop(ball, DROP_SPEED)
		_emit(&"fell_down", {"pos": at})
		_raise(PinballBlocks.EVENT_FELL)
		ball.before = at
		return
	if ball.level == 0 and ball.in_lane != cabinet.in_lane(at) and (not ball.in_lane or cabinet.past_gate(at)):
		ball.in_lane = not ball.in_lane
		_set_layers(ball)
	if ball.in_lane and at.y > cabinet.launch.y and body.linear_velocity.y >= 0.0:
		# The plunger's tip carries it.
		place_ball(ball, cabinet.launch, Vector2.ZERO)
	ball.lane_ticks = ball.lane_ticks + 1 if _rests_on_plunger(ball) else 0
	if ball.auto and ball.lane_ticks > TICK_RATE / 2:
		_launch(ball, _rng.randf_range(0.6, 0.95))
	_spin_spinners(ball, at)
	_roll_over(ball, at)
	_take_ramp(ball, at)
	_attract(ball, at)
	_free_if_stuck(ball)
	_rub(ball)
	ball.before = at


## The table's friction. A ball that slides, because a flipper or a bumper just hit it, loses
## speed to its spin until it rolls: a solid ball without spin ends up with 5/7 of its speed.
## A ball that still spins the way it came from loses more. A rolling ball hardly slows down.
func _rub(ball: Ball) -> void:
	if _slide_drag <= 0.0 or ball.hole >= 0:
		return
	var velocity := ball.body.linear_velocity
	if ball.flying:
		ball.velocity = velocity
		return
	var delta := 1.0 / TICK_RATE
	if ball.in_lane or ball.ramp >= 0:
		ball.roll = velocity  # guided on both sides, and launches are aimed
	else:
		# The slope makes a ball roll by itself, which GRAVITY already counts.
		var fallen := GRAVITY * float(_definition["table"]["gravity"]) / 100.0 * delta
		ball.roll.y += clampf(velocity.y - ball.velocity.y, 0.0, fallen)
		# Friction turns speed into spin. For a solid ball the spin gains 5/2 of what the speed loses.
		var lost := (velocity - ball.roll).limit_length(_slide_drag * delta * 3.5) / 3.5
		velocity -= lost
		ball.roll += lost * 2.5
	if not ball.in_lane:
		velocity = velocity.move_toward(Vector2.ZERO, _roll_drag * delta)
		ball.roll = ball.roll.move_toward(Vector2.ZERO, _roll_drag * delta)
	ball.body.linear_velocity = velocity
	ball.velocity = velocity


## Lights rollovers and falls into holes on the way since the last tick.
func _roll_over(ball: Ball, at: Vector2) -> void:
	for i in parts.size():
		var type: String = parts[i]["type"]
		if not type in ["rollover", "hole", "layer_hole"] or PinballParts.level(parts[i]) != ball.level:
			continue
		var center := PinballParts.position(parts[i])
		var distance := center.distance_to(Geometry2D.get_closest_point_to_segment(center, ball.before, at))
		var reach := PinballParts.ROLLOVER_RADIUS if type == "rollover" else PinballParts.HOLE_RADIUS * 0.8
		if ball.over.has(i):
			if distance > reach + 4.0:
				ball.over.erase(i)
			continue
		if distance > reach or type != "rollover" and (ball.body.linear_velocity.length() > HOLE_SPEED or _hole_taken(i)):
			continue
		ball.over[i] = true
		if type == "rollover":
			_part_event(&"rollover", PinballBlocks.EVENT_ROLLOVER, i)
			continue
		if type == "layer_hole":
			place_ball(ball, center, ball.body.linear_velocity * LAYER_HOLE_KEEP)
			_part_event(&"layer_hole", PinballBlocks.EVENT_LAYER_HOLE, i)
			_drop(ball, 1.0)
			return
		_hold(ball, i)
		_part_event(&"hole_entered", PinballBlocks.EVENT_HOLE, i)
		return


## A hole or a magnet keeps a ball for its time.
func _hold(ball: Ball, i: int) -> void:
	ball.hole = i
	ball.hole_until = tick + int(value_of(i, "hold") * TICK_RATE)
	place_ball(ball, PinballParts.position(parts[i]), Vector2.ZERO)
	ball.body.freeze = true


## A ball that rolls through a spinner sets how fast it turns.
func _spin_spinners(ball: Ball, at: Vector2) -> void:
	for i in _spinners:
		if PinballParts.level(parts[i]) != ball.level:
			continue
		var line := PinballParts.spinner_line(parts[i])
		if Geometry2D.segment_intersects_segment(ball.before, at, line[0], line[1]) == null:
			continue
		var across := (line[1] - line[0]).normalized().orthogonal()
		var speed := ball.body.linear_velocity.dot(across) * SPIN_PER_SPEED * float(parts[i]["ease"]) / 100.0
		if absf(speed) > absf(spin[i]):
			spin[i] = clampf(speed, -MAX_SPIN, MAX_SPIN)


func _turn_spinners(delta: float) -> void:
	for i in _spinners:
		if spin[i] == 0.0:
			# It hangs down again.
			turned[i] = move_toward(turned[i], roundf(turned[i]), delta * 4.0)
			continue
		var before := roundf(turned[i])
		turned[i] += spin[i] * delta
		if roundf(turned[i]) != before:
			_part_event(&"spinner_turned", PinballBlocks.EVENT_SPINNER, i)
		spin[i] = move_toward(spin[i], 0.0, (absf(spin[i]) * SPIN_DRAG + SPIN_FRICTION) * delta)


## True for a magnet that is on and pulls balls in, or [param push]es them away.
func _pulls(i: int, push := false) -> bool:
	var pull := value_of(i, "pull")
	return magnets_on[i] and not tilted and (pull < 0.0 if push else pull > 0.0)


func _attract(ball: Ball, at: Vector2) -> void:
	if ball.hole >= 0 or ball.in_lane or ball.flying or ball.ramp >= 0:
		return
	for i in _magnets:
		if PinballParts.level(parts[i]) != ball.level:
			continue
		var to := PinballParts.position(parts[i]) - at
		var far := to.length() / float(parts[i]["reach"])
		if far >= 1.0:
			ball.let_go.erase(i)
			continue
		var pulls := _pulls(i)
		if ball.let_go.has(i) or not pulls and not _pulls(i, true):
			continue
		if pulls and to.length() < MAGNET_CATCH and ball.body.linear_velocity.length() < MAGNET_SPEED and not _hole_taken(i):
			_hold(ball, i)
			_part_event(&"magnet_caught", PinballBlocks.EVENT_MAGNET, i)
			return
		var strength := value_of(i, "pull") / 100.0
		# Weaker right at the middle, where the direction flips.
		var force := MAGNET_PULL * strength * lerpf(1.0, MAGNET_EDGE, far) * minf(1.0, to.length() / 5.0)
		ball.body.linear_velocity += to.normalized() * force / TICK_RATE
		if pulls:
			ball.body.linear_velocity *= 1.0 - MAGNET_DRAG * minf(strength, 1.0) / TICK_RATE


## A magnet lets its ball go, and leaves it alone until it is out of reach.
func _let_go(ball: Ball) -> void:
	var i := ball.hole
	ball.hole = -1
	ball.let_go[i] = true
	ball.body.freeze = false
	var power := 0.0 if tilted else _power(i)
	place_ball(ball, ball.body.position, Vector2.from_angle(_rng.randf_range(0.0, TAU)) * HOLE_KICK * power)


func _take_ramp(ball: Ball, at: Vector2) -> void:
	if ball.hole >= 0 or ball.in_lane or ball.flying:
		return
	for i in _ramps:
		if PinballParts.level(parts[i]) == ball.level and _ramps[i].path.entered(ball.before, at):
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
		ball.over.clear()
		body.linear_velocity *= DROP_SPEED
		_set_layers(ball)
		if not fell:
			ball.level = int(parts[i]["to"] == "upper")
			_part_event(&"ramp_made", PinballBlocks.EVENT_RAMP, i)
		_land(ball)
		return
	ball.still_ticks = ball.still_ticks + 1 if body.linear_velocity.length() < 12.0 and ball.progress >= path.climb_length else 0
	if ball.still_ticks > TICK_RATE / 2:
		ball.still_ticks = 0
		body.linear_velocity = along * 200.0


## From the upper floor down to the table, keeping some of the speed.
func _drop(ball: Ball, keep: float) -> void:
	ball.level = 0
	ball.flying = true
	ball.over.clear()
	ball.body.linear_velocity *= keep
	_set_layers(ball)
	_land(ball)


func _on_floor(at: Vector2) -> bool:
	return _floors.any(func(f): return Geometry2D.is_point_in_polygon(at, f))


## Puts a ball that dropped off a ramp or a floor down, as soon as it has room.
func _land(ball: Ball) -> void:
	if ball.level == 1 and not _on_floor(ball.body.position):
		ball.level = 0
	var room := PhysicsShapeQueryParameters2D.new()
	room.shape_rid = PhysicsServer2D.body_get_shape(ball.body.get_rid(), 0)
	room.transform = Transform2D(0.0, ball.body.position)
	room.collision_mask = LAYER_UPPER | LAYER_UPPER_BALL if ball.level == 1 else LAYER_TABLE | LAYER_BALL
	if get_world_2d().direct_space_state.intersect_shape(room, 1).is_empty():
		ball.flying = false
		ball.in_lane = ball.level == 0 and cabinet.in_lane(ball.body.position)
		_set_layers(ball)


func _hole_taken(i: int) -> bool:
	return balls.any(func(b): return b.hole == i)


## Where a hole throws to now, in degrees. Rules can turn it with a variable.
func hole_angle(i: int) -> float:
	var part := parts[i] as Dictionary
	var turned := 0.0
	if part["aim"] == "variable":
		turned = float(interpreter.variables.get(part["variable"], 0.0)) * float(part["turn"])
	return fposmod(value_of(i, "direction") + turned, 360.0)


## True while the ball's exit still holds another one. Balls that wait for each
## other in a ring all go at once.
func _must_wait(ball: Ball) -> bool:
	var asked: Array[Ball] = []
	while not ball in asked:
		asked.append(ball)
		var exit: int = _exits[ball.hole]
		var there := balls.filter(func(b): return b.hole == exit)
		if there.is_empty():
			return false
		ball = there[0]
		if tick < ball.hole_until:
			return true
	return false


func _leave_hole(ball: Ball) -> void:
	var exit: int = _exits[ball.hole]
	if exit != ball.hole:
		ball.hole = exit
		ball.level = PinballParts.level(parts[exit])
		# It must leave the exit before it can fall in there.
		ball.over = {exit: true}
		ball.let_go.clear()
		_emit(&"teleported", {"part": exit, "pos": PinballParts.position(parts[exit])})
	var part: Dictionary = parts[ball.hole]
	var angle := hole_angle(ball.hole) + _rng.randf_range(-3.0, 3.0)
	if part["aim"] == "random":
		angle += _rng.randf_range(-1.0, 1.0) * float(part["spread"])
	ball.body.freeze = false
	place_ball(ball, PinballParts.position(part), Vector2.from_angle(deg_to_rad(angle)) * HOLE_KICK * _power(ball.hole))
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

func is_lit(i: int) -> bool:
	return lamps[i] == PinballParts.Lamp.LIT


## Changes a lamp without telling the rules. A lit drop target is down.
func _show_lamp(i: int, state: int) -> void:
	lamps[i] = state
	if parts[i]["type"] == "target" and parts[i]["drop"]:
		_bodies[i].collision_layer = 0 if is_lit(i) else _table_layer(i)


func _set_lamp(i: int, state: int) -> void:
	if lamps[i] == state:
		return
	_show_lamp(i, state)
	var group: String = parts[i].get("group", "")
	if is_lit(i) and group != "" and _group_lit(group):
		_emit(&"group_complete", {"group": group})
		_raise(PinballBlocks.EVENT_GROUP, {"group": group})


func _group_lit(group: String) -> bool:
	return not _groups[group].is_empty() and _groups[group].all(is_lit)


func _part_event(type: StringName, rule_event: String, i: int) -> void:
	if tilted:
		return
	_emit(type, {"part": i, "pos": PinballParts.position(parts[i])})
	_raise(rule_event, {"part": parts[i]["id"], "group": parts[i].get("group", "")}, i if PinballParts.has_lamp(parts[i]["type"]) else -1)


func _emit(type: StringName, data: Dictionary = {}) -> void:
	events.append(GameEvent.new(type, tick, data))


func _raise(event_id: String, context: Dictionary = {}, lights: int = -1) -> void:
	_raised.append([event_id, context, lights])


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
		"timer_is": func(p, c): return c.get("timer", "") == p["timer"],
		"timer_running": func(p, _c): return _timers.has(p["timer"]),
		"light_is": func(p, _c): return lamps[_index[p["part"]]] == PinballParts.LAMP_STATES.find(p["state"]),
		"group_lit": func(p, _c): return _group_lit(p["group"]),
		"color_is": func(p, _c): return color_of(_index[p["part"]]) == p["color"],
		"magnet_on": func(p, _c): return magnets_on[_index[p["magnet"]]],
		"score_at_least": func(p, _c): return score >= p["amount"],
		"balls_in_play": func(p, _c): return balls.size() >= p["amount"],
		"balls_left": func(p, _c): return balls_left <= p["amount"],
		"chance": func(p, _c): return _rng.randi_range(1, 100) <= p["percent"],
	}


func _actions() -> Dictionary:
	return {
		"add_score": func(p, _c): _add_score(p["amount"]),
		"add_score_var": func(p, _c): _add_score(float(interpreter.variables.get(p["var"], 0.0)) * p["times"]),
		"add_multiplier": func(p, _c): multiplier = clampf(multiplier + p["value"], 1.0, 99.0),
		"reset_multiplier": func(_p, _c): multiplier = 1.0,
		"set_light": func(p, _c): _rule_sets(_index[p["part"]], PinballParts.LAMP_STATES.find(p["state"])),
		"set_group": func(p, _c):
			for i in _groups[p["group"]]:
				_rule_sets(i, PinballParts.LAMP_STATES.find(p["state"])),
		"light_next": _light_next,
		"reset_group": func(p, _c):
			for i in _groups[p["group"]]:
				_rule_sets(i, PinballParts.Lamp.OFF),
		"cycle_group": _cycle_group,
		"set_color": func(p, _c): colors[_index[p["part"]]] = p["color"],
		"set_magnet": func(p, _c): magnets_on[_index[p["magnet"]]] = p["state"] == "on",
		"set_exit": func(p, _c): _exits[_index[p["hole"]]] = _index[p["exit"]],
		"start_timer": func(p, _c): _timers[p["timer"]] = tick + roundi(p["seconds"] * TICK_RATE),
		"stop_timer": func(p, _c): _timers.erase(p["timer"]),
		"add_ball": func(p, _c):
			if not tilted:
				_to_launch = mini(_to_launch + p["count"], MAX_BALLS),
		"extra_ball": func(_p, _c):
			balls_left = mini(balls_left + 1, 9)
			_emit(&"extra_ball"),
		"save_ball": func(p, _c): _save_until = maxi(_save_until, tick + p["seconds"] * TICK_RATE),
		"show_message": func(p, c): _emit(&"message", {"text": PinballText.from_rule(p["text"], _names_in(c))}),
		"win_game": func(_p, _c): _end("win"),
		"end_game": func(_p, _c): _end("lose"),
		"play_music_section": func(p, _c): _emit(&"music", {"op": "section", "section": p["section"], "switch": p["switch"]}),
		"stop_music": func(_p, _c): _emit(&"music", {"op": "stop"}),
		"set_music_speed": func(p, _c): _emit(&"music", {"op": "speed", "percent": p["percent"]}),
		"play_sound": func(p, _c): _emit(&"sound", {"sound": p["sound"]}),
	}


func _add_score(points: float) -> void:
	if tilted and points >= 0.0 or not is_finite(points):
		return
	var before := score
	score = maxi(0, score + roundi(clampf(points * multiplier, -MAX_POINTS, MAX_POINTS)))
	_added += score - before


## The color of a part now.
func color_of(i: int) -> String:
	return colors.get(i, parts[i]["color"])


## The hole that balls in a hole come out of. The same one if it doesn't teleport.
func exit_of(i: int) -> int:
	return _exits[i]


## What a rule's message can name: its part, its timer, and the points it added.
func _names_in(context: Dictionary) -> Dictionary:
	var out := {"timer": context.get("timer", ""), "added": PinballView.commas(_added)}
	if _index.has(context.get("part", "")):
		out["part"] = parts[_index[context["part"]]]["name"]
	return out


func _rule_sets(i: int, state: int) -> void:
	_set_by_rules[i] = true
	_set_lamp(i, state)


func _light_next(p: Dictionary, _c: Dictionary) -> void:
	for i in _groups[p["group"]]:
		if not is_lit(i):
			_rule_sets(i, PinballParts.Lamp.LIT)
			return


## Every lamp of a group takes over the state of its neighbour. As many are lit
## as before, so this never completes a group.
func _cycle_group(p: Dictionary, _c: Dictionary) -> void:
	var group: Array = _groups[p["group"]]
	var before := group.map(func(i): return lamps[i])
	var by := 1 if p["direction"] == "next" else -1
	for k in group.size():
		_show_lamp(group[(k + by + group.size()) % group.size()], before[k])


## Running timers: name -> seconds left.
func timers() -> Dictionary:
	var out := {}
	for name in _timers:
		out[name] = float(_timers[name] - tick) / TICK_RATE
	return out


## Seconds left in which a lost ball comes back.
func save_seconds() -> int:
	return 0 if tilted else maxi(0, ceili(float(_save_until - tick) / TICK_RATE))
