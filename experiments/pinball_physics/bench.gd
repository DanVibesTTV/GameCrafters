class_name PinBench
extends Node
## Runs every test on both engines and collects the numbers in `results`.
## The clock runs faster than real time while each physics step keeps its true length.

signal progress(text: String)
signal finished(results: Dictionary)

const SPEEDUP := 128
const RATES: Array[int] = [60, 120, 240, 480]
## The long suites leave out 480 Hz.
const UP_TO_240: Array[String] = ["cradle", "soak", "repeat"]
const REFERENCE_RATE := 1920
const CCD_NAMES: Array[String] = ["off", "ray", "shape"]
## The best setting of each engine: Godot 2D's ray cast stops balls that its shape cast lets through.
const BEST_CCD: Dictionary[String, int] = {"2d": 1, "jolt": 2}

var results: Dictionary = {}
var _world: PinWorld
var _room: SubViewport


func run(only: PackedStringArray = []) -> void:
	results = {"os": OS.get_name(), "godot": Engine.get_version_info()["string"], "threads": OS.has_feature("threads")}
	var suites: Dictionary[String, Callable] = {"wall": _wall, "flipper": _flipper, "arch": _arch,
			"cradle": _cradle, "soak": _soak, "repeat": _repeat, "speed": _speed}
	for suite in suites:
		var rows: Array[Dictionary] = []
		for engine: String in ["2d", "jolt"]:
			for rate in RATES:
				if rate > 240 and suite in UP_TO_240:
					continue
				# "soak@120" runs one rate only, so a desktop run can be split over processes.
				if not only.is_empty() and suite not in only and "%s@%d" % [suite, rate] not in only:
					continue
				progress.emit("%s, %s, %d Hz" % [suite, engine, rate])
				await suites[suite].call(engine, rate, rows)
		if not rows.is_empty():
			results[suite] = rows
	_stop()
	finished.emit(results)


## Each run gets a room with physics spaces of its own, as the arcade runtime does, unless
## `same_room` asks for the space the last run used.
func _start(engine: String, rate: int, same_room: bool = false) -> void:
	_stop()
	if _room != null and not same_room:
		_room.free()
	if not is_instance_valid(_room):
		_room = SubViewport.new()
		_room.own_world_3d = true
		_room.world_2d = World2D.new()
		_room.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_room)
	# Let the old bodies go before the next test fills the space.
	await get_tree().physics_frame
	await get_tree().physics_frame
	Engine.time_scale = SPEEDUP
	Engine.physics_ticks_per_second = rate * SPEEDUP
	# The engine reads the rate once per drawn frame, so ticks left in this one have the old length.
	await get_tree().process_frame
	await get_tree().physics_frame
	assert(is_equal_approx(get_physics_process_delta_time(), 1.0 / rate))
	_world = PinWorld.make(engine)
	_room.add_child(_world)


func _stop() -> void:
	if _world != null:
		_world.free()
		_world = null
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60


func _ccds(engine: String) -> Array[int]:
	return [0, 1, 2] if engine == "2d" else [0, 2]


func _ccd_name(engine: String, ccd: int) -> String:
	return CCD_NAMES[ccd] if engine == "2d" else ("off" if ccd == 0 else "on")


## Balls shot at thin walls: how many come out on the other side?
func _wall(engine: String, rate: int, rows: Array[Dictionary]) -> void:
	const SPEEDS: Array[float] = [2000.0, 4000.0, 6000.0, 8000.0, 10000.0]
	const OFFSETS := 16
	for ccd in _ccds(engine):
		await _start(engine, rate)
		var walls: Array[float] = []
		var speeds: Array[float] = []
		var cell := 0
		for thickness: float in [4.0, 12.0]:
			for speed in SPEEDS:
				for degrees: float in [0.0, 30.0, 60.0]:
					for o in OFFSETS:
						var at := Vector2(cell % 24 * 2500.0, floorf(cell / 24.0) * 1200.0)
						_world.add_wall(at - Vector2(1100, 0), at + Vector2(1100, 0), thickness, 0.4)
						var direction := Vector2.DOWN.rotated(-deg_to_rad(degrees))
						var start := at - Vector2(0, 100.0 + 170.0 * o / OFFSETS)
						_world.add_ball(start, direction * speed, ccd as PinWorld.Ccd)
						walls.append(at.y)
						speeds.append(speed)
						cell += 1
		var state := PackedByteArray() # 0 flying, 1 through, 2 bounced
		state.resize(cell)
		for t in int(0.4 * rate):
			await get_tree().physics_frame
			for i in cell:
				if state[i] != 0:
					continue
				var y := _world.ball_position(i).y - walls[i]
				if y > 0.0:
					state[i] = 1
				elif y < -30.0 and _world.ball_velocity(i).y < 0.0:
					state[i] = 2
				if state[i] != 0:
					_world.place_ball(i, Vector2(-9000.0 - 100.0 * i, 0), Vector2.ZERO)
		var per_speed: Dictionary = {}
		var half := cell / 2
		for i in cell:
			var key := "%s mm, %d m/s" % ["4" if i < half else "12", int(speeds[i] / 1000.0)]
			var row: Array = per_speed.get_or_add(key, [0, 0, 0])
			row[state[i]] += 1
		rows.append({"engine": engine, "hz": rate, "ccd": _ccd_name(engine, ccd), "shots": cell,
				"through": state.count(1), "stuck": state.count(0), "by": per_speed})


## The same shots off one flipper at every rate, against the same engine at a very high rate.
func _flipper(engine: String, rate: int, rows: Array[Dictionary]) -> void:
	if not results.has("reference_" + engine):
		results["reference_" + engine] = await _flipper_run(engine, REFERENCE_RATE, BEST_CCD[engine])
	var reference: Array = results["reference_" + engine]
	for ccd in _ccds(engine):
		var shots := await _flipper_run(engine, rate, ccd)
		var row := {"engine": engine, "hz": rate, "ccd": _ccd_name(engine, ccd)}
		for kind: String in ["roll", "drop"]:
			var through := 0
			var total := 0
			var angles: Array[float] = []
			var speeds: Array[float] = []
			for i in shots.size():
				if shots[i]["kind"] != kind:
					continue
				total += 1
				if shots[i]["through"]:
					through += 1
				elif not reference[i]["through"] and float(reference[i]["speed"]) > 500.0:
					angles.append(absf(angle_difference(shots[i]["angle"], reference[i]["angle"])))
					speeds.append(absf(float(shots[i]["speed"]) / float(reference[i]["speed"]) - 1.0))
			angles.sort()
			speeds.sort()
			row[kind] = {"shots": total, "through": through,
					"angle_median": rad_to_deg(_quantile(angles, 0.5)), "angle_p90": rad_to_deg(_quantile(angles, 0.9)),
					"speed_median": _quantile(speeds, 0.5), "speed_p90": _quantile(speeds, 0.9)}
		if ccd == BEST_CCD[engine]:
			row["shots"] = shots
		rows.append(row)


func _quantile(sorted: Array[float], q: float) -> float:
	return sorted[int(q * (sorted.size() - 1))] if not sorted.is_empty() else -1.0


func _flipper_run(engine: String, rate: int, ccd: int) -> Array[Dictionary]:
	await _start(engine, rate)
	_world.set_gravity(PinTable.GRAVITY)
	var shots: Array[Dictionary] = []
	var normal := Vector2.UP.rotated(PinFlipper.REST)
	var along := Vector2.from_angle(PinFlipper.REST)
	# Rolling down a resting flipper, pressed when the ball is at a given spot.
	for i in 24:
		var d := 22.0 + 50.0 * i / 23.0
		shots.append({"kind": "roll", "at": d, "press": 3.0 / 60.0, "through": false,
				"start": along * (d - 15.0) + normal * (PinWorld.BALL_RADIUS + 10.3), "velocity": along * 300.0})
	# Dropping onto the flipper as it goes up.
	for speed: float in [1000.0, 2000.0, 3500.0, 5000.0]:
		for d: float in [25.0, 35.0, 45.0, 55.0, 65.0]:
			for early in 8:
				# Sub-tick spread of the ball; presses stay on 1/60 s, as inputs do.
				var time := 6.0 / 60.0 + early / 240.0
				var hit := along * d + normal * (PinWorld.BALL_RADIUS + 9.0)
				shots.append({"kind": "drop", "at": d, "press": 6.0 / 60.0, "through": false,
						"start": hit - Vector2(0, speed * time), "velocity": Vector2(0, speed)})
	var points := PinFlipper.outline(1.0)
	var sides: Array[Vector2] = []
	for i in shots.size():
		var pivot := _pivot(i)
		_world.add_flipper(points, pivot, PinFlipper.angle(1.0, 0.0))
		_world.add_ball(pivot + shots[i]["start"], shots[i]["velocity"], ccd as PinWorld.Ccd)
		sides.append(Vector2(0, -1))
	for t in int(0.3 * rate):
		await get_tree().physics_frame
		for i in shots.size():
			var angle := PinFlipper.angle(1.0, PinFlipper.swing(float(t) / rate - float(shots[i]["press"])))
			# The ball's place as the flipper sees it: did it change sides within the flipper's length?
			var before := PinFlipper.angle(1.0, PinFlipper.swing(float(t - 1) / rate - float(shots[i]["press"])))
			var local := (_world.ball_position(i) - _pivot(i)).rotated(-before)
			if sides[i].y < 0.0 and local.y >= 0.0 and local.x > 0.0 and local.x < PinFlipper.LENGTH:
				shots[i]["through"] = true
			sides[i] = local
			_world.turn_flipper(i, angle)
			if t == int(0.25 * rate):
				var velocity := _world.ball_velocity(i)
				shots[i]["speed"] = velocity.length()
				shots[i]["angle"] = velocity.angle()
	for shot in shots:
		shot.erase("start")
		shot.erase("velocity")
	return shots


func _pivot(i: int) -> Vector2:
	return Vector2(i % 16 * 4000.0, floorf(i / 16.0) * 4000.0)


## The launch lane's arch is made of 24 straight pieces. How much speed does the ball keep?
func _arch(engine: String, rate: int, rows: Array[Dictionary]) -> void:
	const SPEEDS := 16
	await _start(engine, rate)
	for i in SPEEDS:
		var at := Vector2(i * 1500.0, 0)
		for piece in PinTable.arch(at + Vector2(257, 257), 257.0, 24):
			_world.add_wall(piece[0], piece[1], 4.0, 0.4)
		_world.add_ball(at + Vector2(498, 400), Vector2(0, -2000.0 - 200.0 * i), BEST_CCD[engine] as PinWorld.Ccd)
	var kept: Array[float] = []
	kept.resize(SPEEDS)
	kept.fill(0.0)
	var through := 0
	var done: Array[bool] = []
	done.resize(SPEEDS)
	for t in int(1.2 * rate):
		await get_tree().physics_frame
		for i in SPEEDS:
			if done[i]:
				continue
			var p := _world.ball_position(i) - Vector2(i * 1500.0, 0)
			if p.y < 257.0 and p.distance_to(Vector2(257, 257)) > 262.0:
				through += 1
				done[i] = true
			elif p.x < 257.0 and p.y > 257.0:
				kept[i] = _world.ball_velocity(i).length() / (2000.0 + 200.0 * i)
				done[i] = true
	kept.sort()
	rows.append({"engine": engine, "hz": rate, "through": through, "kept_min": kept[0],
			"kept_median": kept[SPEEDS / 2], "kept_max": kept[-1]})


## A ball held still between a raised flipper and the lane guide. Does it stay still?
func _cradle(engine: String, rate: int, rows: Array[Dictionary]) -> void:
	await _start(engine, rate)
	_world.set_gravity(PinTable.GRAVITY)
	_world.add_flipper(PinFlipper.outline(1.0), Vector2.ZERO, PinFlipper.UP)
	_world.add_wall(Vector2(-105, -72), Vector2(-8, -11), 4.0, 0.4)
	_world.add_ball(Vector2(12, -45), Vector2.ZERO, BEST_CCD[engine] as PinWorld.Ccd)
	var low := Vector2(INF, INF)
	var high := -low
	var fastest := 0.0
	for t in 13 * rate:
		await get_tree().physics_frame
		if t >= 3 * rate:
			var p := _world.ball_position(0)
			low = low.min(p)
			high = high.max(p)
			fastest = maxf(fastest, _world.ball_velocity(0).length())
	rows.append({"engine": engine, "hz": rate, "moves_mm": low.distance_to(high), "fastest_mm_s": fastest,
			"x": high.x, "y": high.y})


## Ten minutes of play per setting: how often does the ball pass through a wall of the table?
func _soak(engine: String, rate: int, rows: Array[Dictionary]) -> void:
	for ccd in _ccds(engine):
		await _start(engine, rate)
		var table := PinTable.new()
		table.build(_world, 1, ccd as PinWorld.Ccd)
		var leaks := 0
		var fastest := 0.0
		var stuck := 0
		var still := 0
		var rest := Vector2.INF
		var last := _world.ball_position(0)
		var launches := table.launches
		for t in 600 * rate:
			await get_tree().physics_frame
			var p := _world.ball_position(0)
			fastest = maxf(fastest, _world.ball_velocity(0).length())
			if table.launches == launches: # a launch moves the ball on purpose
				for w in table.walls:
					if Geometry2D.segment_intersects_segment(last, p, w[0], w[1]) != null:
						leaks += 1
						table.launch(0)
						p = PinTable.LAUNCH
						break
			last = p
			launches = table.launches
			if t % (5 * rate) == 0:
				# Two checks in a row, because a moving ball can be at the same spot by chance.
				still = still + 1 if p.distance_to(rest) < 15.0 else 0
				if still == 2:
					stuck += 1
					still = 0
					table.launch(0)
				rest = p
			table.autoplay()
			table.tick(1.0 / rate)
		rows.append({"engine": engine, "hz": rate, "ccd": _ccd_name(engine, ccd), "leaks": leaks, "stuck": stuck,
				"escapes": table.escapes, "drains": table.drains, "hits": table.hits, "fastest": fastest})


## The same button presses three times over: is every position the same to the last bit?
func _repeat(engine: String, rate: int, rows: Array[Dictionary]) -> void:
	for same_room: bool in [false, true]:
		await _repeat_runs(engine, rate, same_room, rows)


func _repeat_runs(engine: String, rate: int, same_room: bool, rows: Array[Dictionary]) -> void:
	var hashes: Array[String] = []
	var tracks: Array = []
	for attempt in 3:
		await _start(engine, rate, same_room and attempt > 0)
		var table := PinTable.new()
		table.build(_world, 3, BEST_CCD[engine] as PinWorld.Ccd)
		var context := HashingContext.new()
		context.start(HashingContext.HASH_SHA256)
		var track: Array[String] = []
		for t in 60 * rate:
			await get_tree().physics_frame
			var bytes := PackedVector2Array([_world.ball_position(0), _world.ball_position(1),
					_world.ball_position(2)]).to_byte_array()
			context.update(bytes)
			if t % rate == 0:
				track.append(bytes.hex_encode())
			var beat := t * 60 / rate
			table.held[0] = beat % 47 < 12
			table.held[1] = beat % 61 < 12
			table.tick(1.0 / rate)
		hashes.append(context.finish().hex_encode().left(16))
		tracks.append(track)
	var same_seconds := 60
	for attempt in [1, 2]:
		for s in 60:
			if tracks[attempt][s] != tracks[0][s]:
				same_seconds = mini(same_seconds, s)
				break
	rows.append({"engine": engine, "hz": rate, "new_space": not same_room, "hashes": hashes, "same_seconds": same_seconds, "track": tracks[0]})


## Time from the end of our code in one tick to the start of the next: the physics step itself.
func _speed(engine: String, rate: int, rows: Array[Dictionary]) -> void:
	for balls: int in [0, 1, 6]:
		await _start(engine, rate)
		var table := PinTable.new()
		if balls > 0:
			table.build(_world, balls, BEST_CCD[engine] as PinWorld.Ccd)
		var total := 0
		var count := 0
		var worst := 0
		var left := 0
		var frame := -1
		for t in 40 * 240:
			await get_tree().physics_frame
			var now := Time.get_ticks_usec()
			# Ticks in different drawn frames have the drawing between them.
			if Engine.get_process_frames() == frame and t > 240:
				total += now - left
				count += 1
				worst = maxi(worst, now - left)
			frame = Engine.get_process_frames()
			if balls > 0:
				table.autoplay()
				table.tick(1.0 / rate)
			left = Time.get_ticks_usec()
		rows.append({"engine": engine, "hz": rate, "balls": balls, "usec": float(total) / maxi(count, 1),
				"worst_usec": worst, "ticks": count})
