class_name PinTable
extends RefCounted
## The test table: launcher lane, arch, three bumpers, two slingshots, two flippers.
## The same description fills either physics world, and the picture is drawn from it too.

const WIDTH := 514.0
const HEIGHT := 1067.0
const GRAVITY := 793.0 # 9.81 m/s² on a 6.5° slope, times 5/7 for a rolling ball
const LANE_X := 474.0
const LAUNCH := Vector2(495.0, 1030.0)
const PIVOTS: Array[Vector2] = [Vector2(145, 940), Vector2(329, 940)]
const BUMPERS: Array[Vector2] = [Vector2(165, 330), Vector2(309, 330), Vector2(237, 440)]
const BUMPER_RADIUS := 30.0
const BUMPER_KICK := 1800.0
const SLING_KICK := 1500.0
const WALL := 0.4
const THIN := 4.0

var walls: Array[PackedVector2Array] = [] # a, b per wall, all THIN thick
var slings: Array[PackedVector2Array] = []
var world: PinWorld
var balls: int = 0
var drains: int = 0
var hits: int = 0
var launches: int = 0
var escapes: int = 0
## Time since each flipper changed direction, and whether its button is down.
var held: Array[bool] = [false, false]
var amount: Array[float] = [0.0, 0.0]


func _init() -> void:
	for x: float in [0.0, WIDTH]:
		walls.append(PackedVector2Array([Vector2(x, 257), Vector2(x, HEIGHT)]))
	walls.append(PackedVector2Array([Vector2(LANE_X, 260), Vector2(LANE_X, HEIGHT)]))
	walls.append(PackedVector2Array([Vector2(LANE_X, 1050), Vector2(WIDTH, 1050)]))
	walls.append_array(arch(Vector2(257, 257), 257.0, 24))
	# Turns the ball off the arch and down into the bumpers.
	walls.append(PackedVector2Array([Vector2(75, 75), Vector2(118, 118)]))
	# Inlane guides down to the flippers.
	walls.append(PackedVector2Array([Vector2(40, 740), Vector2(40, 868)]))
	walls.append(PackedVector2Array([Vector2(40, 868), Vector2(137, 929)]))
	walls.append(PackedVector2Array([Vector2(434, 740), Vector2(434, 868)]))
	walls.append(PackedVector2Array([Vector2(434, 868), Vector2(337, 929)]))
	slings.append(PackedVector2Array([Vector2(82, 710), Vector2(82, 815), Vector2(135, 850)]))
	slings.append(PackedVector2Array([Vector2(392, 710), Vector2(392, 815), Vector2(339, 850)]))


static func arch(center: Vector2, radius: float, segments: int) -> Array[PackedVector2Array]:
	var list: Array[PackedVector2Array] = []
	for i in segments:
		var a := PI + PI * i / segments
		var b := PI + PI * (i + 1) / segments
		list.append(PackedVector2Array([center + Vector2.from_angle(a) * radius,
				center + Vector2.from_angle(b) * radius]))
	return list


func build(into: PinWorld, ball_count: int, ccd: PinWorld.Ccd) -> void:
	world = into
	world.set_gravity(GRAVITY)
	for w in walls:
		world.add_wall(w[0], w[1], THIN, WALL)
	for i in slings.size():
		world.add_polygon(slings[i], WALL, "sling%d" % i)
	for i in BUMPERS.size():
		world.add_circle(BUMPERS[i], BUMPER_RADIUS, WALL, "bumper%d" % i)
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		world.add_flipper(PinFlipper.outline(side), PIVOTS[i], PinFlipper.angle(side, 0.0))
	balls = ball_count
	for i in ball_count:
		# The first ball waits in the launcher, the others drop in from the top.
		if i == 0:
			world.add_ball(LAUNCH, _next_launch(), ccd, true)
		else:
			world.add_ball(Vector2(60 + 60 * i, 200), Vector2(100, 0), ccd, true)
	world.touched.connect(_on_touched)


func _on_touched(ball: int, part: String) -> void:
	if part.begins_with("bumper"):
		hits += 1
		var away := (world.ball_position(ball) - BUMPERS[part.trim_prefix("bumper").to_int()]).normalized()
		world.set_ball_velocity(ball, away * BUMPER_KICK)
	elif part.begins_with("sling"):
		var tri := slings[part.trim_prefix("sling").to_int()]
		var face := (tri[2] - tri[0]).normalized()
		var out := face.orthogonal()
		if out.y > 0.0:
			out = -out
		if (world.ball_position(ball) - tri[0]).dot(out) > PinWorld.BALL_RADIUS * 0.7:
			hits += 1
			world.set_ball_velocity(ball, out * SLING_KICK + face * world.ball_velocity(ball).dot(face))


## Every launch has another strength, in a fixed order, so runs differ but can be repeated.
func _next_launch() -> Vector2:
	launches += 1
	return Vector2(0, -1700.0 - (launches * 137) % 1300)


func launch(ball: int) -> void:
	world.place_ball(ball, LAUNCH, _next_launch())


## One tick: move the flippers, then send drained balls back to the launcher.
func tick(delta: float) -> void:
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		# Swing time runs up while the button is held and back down when it is released.
		amount[i] = clampf(amount[i] + (delta if held[i] else -delta * 0.6) / PinFlipper.SWING_TIME, 0.0, 1.0)
		world.turn_flipper(i, PinFlipper.angle(side, amount[i] * amount[i]))
	for b in balls:
		var p := world.ball_position(b)
		if p.y > HEIGHT + 40.0:
			drains += 1
			launch(b)
		elif p.x < -20.0 or p.x > WIDTH + 20.0 or p.y < -20.0 or not p.is_finite():
			escapes += 1
			launch(b)
		elif p.x > LANE_X and p.y > 1000.0 and world.ball_velocity(b).length() < 20.0:
			launch(b) # fell back into the lane


## Presses a flipper while a ball is close above it. Good enough to keep a demo going.
func autoplay() -> void:
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		held[i] = false
		for b in balls:
			var d := (world.ball_position(b) - PIVOTS[i]) * Vector2(side, 1)
			if d.x > 35.0 and d.x < 85.0 and d.y > -10.0 and d.y < 60.0:
				held[i] = true
