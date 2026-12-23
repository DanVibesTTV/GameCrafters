extends RefCounted
## The pinball studio: format, rules on a real table, and the editor. Physics
## runs in real time, so the tables that need it run side by side.

const EDITOR := "res://studios/pinball/editor/pinball_editor.gd"

var _runtimes: Array[PinballRuntime] = []
var _root: Node


func run(check: Callable, root: Node, name: Callable) -> void:
	_root = root
	name.call("pinball_format")
	_test_format(check)
	name.call("pinball_machine")
	_test_machine(check)
	name.call("pinball_play")
	await _test_play(check)
	name.call("pinball_editor")
	await _test_editor(check)
	name.call("pinball_store")
	_test_store(check)


func _test_format(check: Callable) -> void:
	for kind in StarterTable.KINDS:
		var doc := StarterTable.new_document(kind)
		var result := PinballFormat.prepare(doc)
		check.call(result.ok(), "%s table is valid: %s" % [kind, " ".join(result.errors)])
		check.call(PinballFormat.hints(doc["definition"]).is_empty(), "%s table has no hints" % kind)
		check.call(doc["definition"]["rules"].all(func(r): return RuleRow.can_show(r, PinballBlocks.library())), "the editor shows every rule of %s" % kind)
		var errors := PackedStringArray()
		var back := PinballFormat.prepare(GamePackage.from_bytes(GamePackage.to_bytes(doc), errors))
		check.call(errors.is_empty() and back.ok(), "%s table survives being a file" % kind)
	var arcade := ArcadeFormat.prepare(StarterTable.new_document("empty"))
	check.call(not arcade.ok() and arcade.errors[0].contains("not a space shooter"), "the arcade refuses a table")
	var table := PinballFormat.prepare(ArcadeFormat.new_document())
	check.call(not table.ok() and table.errors[0].contains("not a pinball table"), "pinball refuses a shooter")

	var broken := func(change: Callable) -> String:
		var doc := StarterTable.new_document("classic")
		change.call(doc["definition"])
		return " ".join(PinballFormat.prepare(doc).errors)
	check.call(broken.call(func(d): d["parts"][0]["points"] = [[1, 2]]).contains("needs 2 to"), "a wall needs two points")
	check.call(broken.call(func(d): d["parts"][2]["x"] = 5000).contains("outside the table"), "parts stay on the table")
	check.call(broken.call(func(d): d["parts"][2]["length"] = 500).contains("Length"), "settings have limits")
	check.call(broken.call(func(d): d["parts"][2].erase("type")).contains("kind of part"), "a part without a type is reported")
	check.call(broken.call(func(d): d["groups"].pop_front()).contains("group"), "a missing group is reported")
	check.call(broken.call(func(d): d["parts"].assign(d["parts"].filter(func(p): return p["name"] != "Hole arrow"))).contains("a light that no longer exists"), "a rule about a removed light is reported")
	check.call(broken.call(func(d): d["parts"][2]["sprite"] = "gone").contains("missing"), "a missing sprite is reported")
	check.call(broken.call(func(d): d["table"] = 5) != "" and broken.call(func(d): d["parts"] = [null]) != "", "junk is refused without a crash")
	for type in PinballParts.TYPES:
		if not PinballParts.is_line(type):
			var part := PinballParts.make(type, "a", "A", Vector2(100, 100))
			check.call(PinballFormat.check_part(part, {}) == "" and PinballParts.distance(part, Vector2(100, 100)) < 1.0 or type == "sling", "a new %s is valid and where it was put" % type)


func _test_machine(check: Callable) -> void:
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/pinball_v1.json"))
	var upgraded := PinballFormat.prepare(old)
	check.call(upgraded.ok() and upgraded.was_migrated(), "a table from format 1 still opens: %s" % " ".join(upgraded.errors))
	var table: Dictionary = upgraded.document["definition"]["table"]
	var sling: Dictionary = upgraded.document["definition"]["parts"].filter(func(p): return p["type"] == "sling")[0]
	check.call(PinballParts.sling_points(sling)[0] == PinballParts.position(sling) + Vector2(-16, -41) and PinballParts.sling_out(sling).y < 0.0, "its slingshots are where they were")
	for side in ["left", "right"]:
		var upright := PinballParts.make("sling", "s", "S", Vector2(100, 100))
		upright["side"] = side
		var turned: Dictionary = upright.duplicate()
		turned["angle"] = 90
		turned["size"] = 200
		check.call(PinballParts.sling_out(turned).distance_to(PinballParts.sling_out(upright).rotated(PI / 2.0)) < 0.01, "a turned %s slingshot kicks where it points" % side)
		check.call(absf(PinballParts.bounds(turned).size.x - PinballParts.bounds(upright).size.y * 2.0) < 0.1, "and one of twice the size is twice as big")
	var cabinet := PinballCabinet.new(table)
	check.call(cabinet.launch == Vector2(303, 520) and cabinet.inner_x == 290.0 and cabinet.center_x == 147.0 and cabinet.gate[1].distance_to(Vector2(315, 140)) < 1.5, "with the plunger where it was")
	var arch := range(33).all(func(i): return absf(PinballParts.to_line(cabinet.shell, Vector2(160, 160) + Vector2.from_angle(PI + PI * i / 32.0) * 156.0)) < 0.1)
	check.call(arch and cabinet.walls().size() == 2, "and in the same shell")
	check.call(PinballCabinet.preset_of(table["shell"], PinballCabinet.SHELLS) == "round" and PinballCabinet.preset_of(table["plunger"], PinballCabinet.PLUNGERS) == "right", "which are the first presets")
	for shell in PinballCabinet.SHELLS:
		for plunger in PinballCabinet.PLUNGERS:
			var machine := {"shell": PinballCabinet.preset(PinballCabinet.SHELLS, shell), "plunger": PinballCabinet.preset(PinballCabinet.PLUNGERS, plunger)}
			PinballCabinet.fit_lane(machine)
			check.call(PinballCabinet.problem(machine) == "", "%s fits a plunger on the %s" % [shell, plunger])
	var broken := func(change: Callable) -> String:
		var doc := StarterTable.new_document("empty")
		change.call(doc["definition"])
		return " ".join(PinballFormat.prepare(doc).errors)
	check.call(broken.call(func(d): d["table"].erase("shell")).contains("shell is broken"), "a table needs a shell")
	check.call(broken.call(func(d): d["table"]["shell"]["points"] = [[4, 560], ["a", 4], [316, 560]]).contains("shell is broken"), "made of numbers")
	check.call(broken.call(func(d): d["table"]["shell"]["points"] = [[4, 560], [300, 300], [300, 4], [4, 300], [316, 560]]).contains("crosses itself"), "that doesn't cross itself")
	check.call(broken.call(func(d): d["table"]["plunger"]["y"] = null).contains("plunger is broken"), "a table needs a plunger")
	check.call(broken.call(func(d): d["table"]["plunger"]["x"] = 318).contains("doesn't fit"), "inside the shell")
	check.call(broken.call(func(d): d["parts"].append(PinballParts.make_line("ramp", "r", "R", [Vector2(100, 300), Vector2(100, 280)]))).contains("too short"), "a ramp needs a length")
	var ramps := func(d): for i in 13: d["parts"].append(PinballParts.make_line("ramp", "r%d" % i, "R", [Vector2(100, 300), Vector2(100, 100)]))
	check.call(broken.call(ramps).contains("up to 12 ramps"), "there is a limit to ramps")

	var bend := RampPath.new(PinballParts.make_line("ramp", "r", "R", [Vector2(100, 400), Vector2(100, 250), Vector2(160, 200), Vector2(220, 250), Vector2(220, 400)]))
	check.call(bend.rails().size() == 2, "a ramp has a rail on each side, open at both ends (%d)" % bend.rails().size())
	check.call(absf(bend.progress_of(bend.point(200.0), 190.0) - 200.0) < 0.5, "a ball's way along a ramp is measured")
	check.call(bend.entered(Vector2(105, 402), Vector2(105, 398)) and not bend.entered(Vector2(105, 398), Vector2(105, 402)) and not bend.entered(Vector2(130, 402), Vector2(130, 398)), "a ramp is entered through its mouth")


# --- Playing ------------------------------------------------------------------------------------

## A running game on an empty table with some parts and rules.
func _table(parts: Array, rules: Array = [], change: Callable = Callable()) -> PinballRuntime:
	var def: Dictionary = PinballFormat.new_document()["definition"]
	def["groups"] = [{"id": "g", "name": "G"}]
	def["parts"] = parts
	def["rules"] = rules
	def["ball_save"] = 0
	if change.is_valid():
		change.call(def)
	var runtime := PinballRuntime.new()
	_root.add_child(runtime)
	runtime.controls_provider = func(): return {}
	var errors := runtime.load_game(def, GameSession.new("test", true))
	assert(errors.is_empty(), " ".join(errors))
	runtime.start()
	_runtimes.append(runtime)
	return runtime


static func _part(type: String, id: String, at: Vector2, settings: Dictionary = {}) -> Dictionary:
	var part := PinballParts.make(type, id, id, at)
	part.merge(settings, true)
	return part


static func _rule(event: String, block: String, params: Dictionary = {}, condition = null) -> Dictionary:
	var rule := {"event": event, "actions": [{"block": block, "params": params}]}
	if condition != null:
		rule["condition"] = condition
	return rule


## The first ball, dropped somewhere.
static func _drop(runtime: PinballRuntime, at: Vector2, velocity := Vector2.ZERO) -> PinballSim.Ball:
	var ball: PinballSim.Ball = runtime.sim.balls[0]
	runtime.sim.place_ball(ball, at, velocity)
	return ball


func _wait(seconds: float) -> void:
	for i in int(seconds * PinballSim.TICK_RATE):
		await _root.get_tree().physics_frame


func _test_play(check: Callable) -> void:
	var rate := Engine.physics_ticks_per_second
	var score := func(event: String, amount: int, condition = null): return _rule(event, "add_score", {"amount": amount}, condition)

	var bumper := _table([_part("bumper", "b", Vector2(100, 300))], [score.call("bumper_hit", 100)])
	var bounced := _drop(bumper, Vector2(103, 250))
	var kicked := [false]
	bumper.game_event.connect(func(e): kicked[0] = kicked[0] or e.type == &"bumper_hit" and bounced.body.linear_velocity.y < -400.0)

	var wall := _table([PinballParts.make_wall("w", "W", [Vector2(20, 400), Vector2(280, 400)])])
	var fast := _drop(wall, Vector2(150, 100), Vector2(0, PinballSim.MAX_SPEED))

	var bank := [_part("target", "t1", Vector2(60, 300), {"angle": 0, "length": 40, "drop": true, "group": "g"}),
		_part("target", "t2", Vector2(60, 360), {"angle": 0, "length": 40, "drop": true, "group": "g"})]
	var targets := _table(bank, [score.call("target_hit", 500), score.call("group_complete", 5000, {"block": "group_is", "params": {"group": "g"}}),
		_rule("group_complete", "add_multiplier", {"value": 1.0}), _rule("group_complete", "reset_group", {"group": "g"})])
	_drop(targets, Vector2(60, 240), Vector2(0, 200))
	var once := [0]
	targets.game_event.connect(func(e): once[0] += int(e.type == &"group_complete"))

	var hole := _table([_part("rollover", "r", Vector2(150, 250)), _part("hole", "h", Vector2(150, 300), {"angle": 0, "hold": 0.5})],
		[score.call("rollover", 10), score.call("hole_entered", 1000, {"block": "light_on", "params": {"part": "r"}})])
	var caught := _drop(hole, Vector2(150, 220), Vector2(0, 250))

	var lost := _table([], [_rule("ball_lost", "add_ball")], func(d): d["balls"] = 1)
	lost.sim.interpreter.program["handlers"]["ball_lost"] = []
	_drop(lost, Vector2(150, 540), Vector2(0, 300))

	var saved := _table([], [], func(d): d["ball_save"] = 5)
	saved.sim._launch(saved.sim.balls[0], 0.5)
	_drop(saved, Vector2(150, 540), Vector2(0, 300))

	var multi := _table([], [_rule("game_start", "add_ball", {"count": 2})])
	_drop(multi, Vector2(150, 100))

	var flip := _table([_part("flipper", "f", Vector2(93, 480)), PinballParts.make_wall("w", "W", [Vector2(30, 440), Vector2(88, 474)])])
	var shot := _drop(flip, Vector2(118, 478))
	var highest := [999.0]
	flip.controls_provider = func():
		highest[0] = minf(highest[0], shot.body.position.y if shot in flip.sim.balls else 999.0)
		return {"left": flip.sim.tick > 24}

	var launch := _table([])
	launch.controls_provider = func(): return {"launch": launch.sim.tick < 200}
	var top := [999.0, 999.0]
	launch.game_event.connect(func(e): top[1] = 0.0 if e.type == &"launched" else top[1])

	# From above, every way into the lane is closed: slow, fast and along the arch.
	var gates: Array[PinballRuntime] = []
	for from in [[Vector2(295, 118), Vector2.ZERO], [Vector2(295, 118), Vector2(0, 1500)], [Vector2(262, 60), Vector2(100, 100)], [Vector2(160, 16), Vector2(900, 0)]]:
		var gate := _table([])
		_drop(gate, from[0], from[1])
		gates.append(gate)
	var fell_in := [false]
	for gate in gates:
		gate.controls_provider = func():
			fell_in[0] = fell_in[0] or gate.sim.balls.any(func(b): return gate.sim.cabinet.in_lane(b.body.position)) and gate.sim.balls_left == 3
			return {}
	# A tap is too weak to leave the lane, so the ball comes back to the plunger.
	var weak := _table([])
	weak.sim._launch(weak.sim.balls[0], 0.0)
	var strong := _table([])
	strong.sim._launch(strong.sim.balls[0], 0.5)

	# A flipper that points down swings the ball aside. A sling turned upside down kicks down.
	var hung := _table([_part("flipper", "f", Vector2(200, 200), {"angle": 60})])
	var struck := _drop(hung, Vector2(196, 232))
	hung.controls_provider = func(): return {"left": hung.sim.tick > 4}
	var flat := _table([_part("sling", "s", Vector2(150, 200), {"angle": 180, "size": 150})], [score.call("sling_hit", 25)])
	var kick := PinballParts.sling_out(flat.sim.parts[0])
	var middle := (PinballParts.sling_points(flat.sim.parts[0])[0] + PinballParts.sling_points(flat.sim.parts[0])[2]) / 2.0
	_drop(flat, middle + kick * 30.0, -kick * 400.0)
	# Holes: every throw of a variable hole is one step further, and random ones stay in their range.
	var aimed := _table([_part("hole", "h", Vector2(150, 300), {"angle": 180, "hold": 0.2, "aim": "variable", "variable": "way", "turn": 90})], [_rule("hole_entered", "add_var", {"var": "way", "value": 1.0})])
	_drop(aimed, Vector2(150, 285), Vector2(0, 200))
	var thrown := [Vector2.ZERO]
	aimed.sim.interpreter.variables["way"] = 0.0
	aimed.game_event.connect(func(e): if e.type == &"hole_left": thrown[0] = aimed.sim.balls[0].body.linear_velocity)
	var random := _table([_part("hole", "h", Vector2(150, 300), {"angle": 270, "aim": "random", "spread": 60})])
	var ways: Array[float] = []
	for i in 60:
		random.sim.balls[0].hole = 0
		random.sim._leave_hole(random.sim.balls[0])
		ways.append(rad_to_deg(random.sim.balls[0].body.linear_velocity.angle_to(Vector2.UP)))
	check.call(ways.max() > 35.0 and ways.min() < -35.0 and ways.max() < 64.0 and ways.min() > -64.0, "a random hole throws anywhere in its range (%d to %d)" % [ways.min(), ways.max()])
	random.sim.balls[0].hole = -1

	# Ramps: up and over a wall, a ball that is too slow, one that passes under, and two ramps that cross.
	var over := [PinballParts.make_line("ramp", "r", "R", [Vector2(100, 400), Vector2(100, 200), Vector2(200, 200), Vector2(200, 260)]), PinballParts.make_wall("w", "W", [Vector2(60, 250), Vector2(140, 250)])]
	var made := _table(over.duplicate(true), [_rule("ramp_made", "add_score", {"amount": 3000}, {"block": "part_is", "params": {"part": "r"}})])
	var climber := _drop(made, Vector2(100, 440), Vector2(0, -750))
	var dropped := [Vector2.ZERO]
	made.game_event.connect(func(e): if e.type == &"ramp_made": dropped[0] = climber.body.position)
	var slow := _table(over.duplicate(true), [_rule("ramp_made", "add_score", {"amount": 3000})])
	var turned := _drop(slow, Vector2(100, 420), Vector2(0, -200))
	var tried := [false]
	slow.game_event.connect(func(e): tried[0] = tried[0] or e.type == &"ramp_entered")
	var under := _table([PinballParts.make_line("ramp", "r", "R", [Vector2(40, 300), Vector2(260, 300)])], [_rule("ramp_made", "add_score", {"amount": 1})])
	var passer := _drop(under, Vector2(200, 240), Vector2(0, 100))
	var cross := _table([PinballParts.make_line("ramp", "a", "A", [Vector2(40, 200), Vector2(260, 200)]), PinballParts.make_line("ramp", "b", "B", [Vector2(150, 380), Vector2(150, 60)])],
		[_rule("ramp_made", "add_score", {"amount": 1}, {"block": "part_is", "params": {"part": "a"}}), _rule("ramp_made", "add_score", {"amount": 10}, {"block": "part_is", "params": {"part": "b"}})])
	_drop(cross, Vector2(25, 200), Vector2(600, -40))
	cross.sim._serve_ball()
	cross.sim.place_ball(cross.sim.balls[1], Vector2(150, 400), Vector2(0, -900))
	# Launched from the left, and from a lane of its own in the middle of the table.
	var others: Array[PinballRuntime] = []
	for plunger in [PinballCabinet.preset(PinballCabinet.PLUNGERS, "left"), {"x": 100, "y": 440, "top": 340}, {"x": 220, "y": 520, "top": 300}]:
		var other := _table([], [], func(d): d["table"]["plunger"] = plunger)
		other.sim._launch(other.sim.balls[0], 0.4)
		others.append(other)
	var back_in := [false]
	for other in others:
		var out := [false]
		other.controls_provider = func():
			for b in other.sim.balls:
				out[0] = out[0] or not b.in_lane
				back_in[0] = back_in[0] or out[0] and b.in_lane and other.sim.balls_left == 3
			return {}

	check.call(Engine.physics_ticks_per_second == PinballSim.TICK_RATE, "a running table asks for 240 ticks")
	await _wait(0.4)
	bumper.pause()
	var still := bounced.body.position
	check.call(caught.hole >= 0 and caught.body.position.distance_to(Vector2(150, 300)) < 1.0, "the hole holds the ball")
	await _wait(0.6)
	check.call(bounced.body.position == still, "a paused table stands still")
	check.call(bumper.sim.score >= 100 and kicked[0], "the bumper kicks the ball up and scores")
	check.call(fast.body.position.y < 400.0, "the fastest ball does not pass a wall (y %d)" % fast.body.position.y)
	check.call(once[0] == 1 and targets.sim.score == 6000 and targets.sim.multiplier == 2.0, "both drop targets complete the group once (score %d)" % targets.sim.score)
	check.call(not true in targets.sim.lit, "reset group raises the targets")
	check.call(hole.sim.score == 1010 and caught.hole < 0, "rollover and hole score, and the hole lets go (score %d)" % hole.sim.score)
	check.call(shot in flip.sim.balls and highest[0] < 330.0, "the flipper shoots the ball up the table (to y %d)" % highest[0])
	check.call(top[1] == 0.0, "letting go of the plunger launches the ball")
	await _wait(0.6)
	check.call(flat.sim.score >= 25, "a turned slingshot kicks")
	check.call(absf(aimed.sim.hole_angle(0) - 270.0) < 0.1 and thrown[0].y < -200.0 and absf(thrown[0].x) < 80.0, "a rule turned the hole to throw up (%s)" % thrown[0])
	check.call(not struck in hung.sim.balls or struck.body.position.distance_to(Vector2(196, 232)) > 40.0, "a turned flipper strikes the ball")
	check.call(made.sim.score == 3000 and dropped[0].distance_to(Vector2(200, 262)) < 14.0, "a ball takes the ramp over a wall and drops off its end (%s, score %d)" % [dropped[0], made.sim.score])
	check.call(tried[0] and slow.sim.score == 0 and (not turned in slow.sim.balls or turned.ramp < 0 and turned.body.position.y > 395.0), "a ball that is too slow rolls back out")
	check.call(under.sim.score == 0 and (not passer in under.sim.balls or passer.body.position.y > 330.0), "a ball passes under a ramp")
	check.call(cross.sim.score == 11, "ramps cross without touching (score %d)" % cross.sim.score)
	check.call(others.all(func(o): return not o.sim.balls.any(func(b): return b.in_lane) or o.sim.balls_left < 3) and not back_in[0], "a ball leaves any lane, and never comes back in")
	check.call(not fell_in[0], "no ball falls back into the launcher lane")
	check.call(gates.all(func(g): return g.sim.balls.is_empty() or g.sim.balls[0].body.position.x < g.sim.cabinet.inner_x), "the gate leads balls onto the playfield")
	check.call(not strong.sim.balls[0].in_lane, "a launched ball passes the gate")
	check.call(weak.sim.balls[0].in_lane, "a ball launched too weakly stays in the lane")
	check.call(lost.lifecycle.is_in(GameLifecycle.State.FINISHED) and lost.session.results["outcome"] == "lose", "losing the last ball ends the game")
	check.call(saved.sim.balls_left == 3 and saved.sim.balls.size() == 1, "a ball lost right after the launch comes back")
	check.call(multi.sim.balls_left == 3 and multi.sim.tick > 300, "multiball serves balls without using them up")
	check.call(lost.restart() and lost.start() and lost.sim.balls_left == 1 and lost.sim.score == 0, "a finished table can be played again")
	for r in _runtimes:
		r.unload()
		r.queue_free()
	check.call(Engine.physics_ticks_per_second == rate, "the engine's own rate is back afterwards")


# --- The editor -------------------------------------------------------------------------------------

func _test_editor(check: Callable) -> void:
	var editor: Control = load(EDITOR).new()
	editor.size = Vector2(1280, 690)
	_root.add_child(editor)
	await _root.get_tree().process_frame
	editor.store.start_new(StarterTable.new_document("empty"))
	await _root.get_tree().process_frame
	var canvas: TableCanvas = editor._canvas
	var parts := func() -> Array: return editor._definition()["parts"]
	var before: int = parts.call().size()
	var click := func(at: Vector2, button := MOUSE_BUTTON_LEFT, double := false):
		for pressed in [true, false]:
			var e := InputEventMouseButton.new()
			e.position = canvas._origin() + at * canvas.table_scale()
			e.button_index = button
			e.pressed = pressed
			e.double_click = double and pressed
			canvas._gui_input(e)
	editor._pick_tool("bumper")
	click.call(Vector2(100, 200))
	check.call(parts.call().size() == before + 1 and parts.call()[-1]["type"] == "bumper", "a click places a bumper")
	check.call(PinballParts.position(parts.call()[-1]) == Vector2(100, 200), "where the mouse is")
	editor._pick_tool("wall")
	click.call(Vector2(40, 200))
	click.call(Vector2(80, 240))
	click.call(Vector2(80, 300))
	click.call(Vector2(80, 300), MOUSE_BUTTON_RIGHT)
	check.call(parts.call()[-1]["type"] == "wall" and parts.call()[-1]["points"] == [[40, 200], [80, 240], [80, 300]], "clicks draw a wall")
	editor._pick_tool("drop")
	click.call(Vector2(200, 200))
	check.call(parts.call()[-1]["drop"], "the drop target tool sets its setting")

	editor._pick_tool("select")
	click.call(Vector2(200, 200))
	var target: Dictionary = parts.call()[-1]
	check.call(canvas.selection == [target["id"]], "a click selects")
	editor._part_panel._new_group()
	editor._part_panel.changed.emit(true)
	check.call(target["group"] == editor._definition()["groups"][0]["id"], "a part gets a group")
	var sprite := SpriteFormat.new_sprite("Dot", 8, 8)
	var dot := SpriteFormat.new_image(8, 8)
	dot.fill_rect(Rect2i(2, 2, 4, 4), Color.RED)
	SpriteFormat.set_images(sprite, [dot])
	editor._part_panel.use_sprite(sprite)
	check.call(editor.store.document["assets"]["sprites"].has(sprite["sprite_id"]), "a look travels with the table")
	editor._definition()["rules"].append(_rule("target_hit", "light", {"part": target["id"]}, {"block": "part_is", "params": {"part": target["id"]}}))
	editor._rebuild_rules()
	var edited := PinballFormat.prepare(editor.store.document)
	check.call(edited.ok(), "the edited table is valid: %s" % " ".join(edited.errors))

	editor._changed_at = 0
	click.call(Vector2(200, 200), MOUSE_BUTTON_RIGHT)
	check.call(not parts.call().any(func(p): return p["id"] == target["id"]), "a right click erases")
	check.call(not editor.store.document["assets"].has("sprites"), "an unused look goes with it")
	check.call(editor._problems.text.contains("no longer exists"), "the rule about it is reported")
	editor.undo()
	check.call(parts.call().any(func(p): return p["id"] == target["id"]) and editor.store.document["assets"].has("sprites"), "undo brings the part and its look back")
	editor.redo()
	check.call(not parts.call().any(func(p): return p["id"] == target["id"]), "redo erases it again")

	var drag := func(from: Vector2, to: Vector2):
		for step in [[from, true], [to, null], [to, false]]:
			var e: InputEventMouse = InputEventMouseMotion.new() if step[1] == null else InputEventMouseButton.new()
			e.position = canvas._origin() + step[0] * canvas.table_scale()
			if step[1] != null:
				e.button_index = MOUSE_BUTTON_LEFT
				e.pressed = step[1]
			canvas._gui_input(e)
	editor._pick_tool("flipper_left")
	click.call(Vector2(100, 160))
	editor._pick_tool("select")
	var flipper: Dictionary = parts.call()[-1]
	var pivot := PinballParts.position(flipper)
	drag.call(PinballParts.turn_grip(flipper), pivot + (PinballParts.turn_grip(flipper) - pivot).rotated(deg_to_rad(-90)))
	check.call(flipper["angle"] == -90, "the grip turns a flipper (%d)" % flipper["angle"])
	editor._pick_tool("hole")
	click.call(Vector2(240, 160))
	var rows := func() -> int: return editor._part_panel.get_child_count()
	var before_aim: int = rows.call()
	parts.call()[-1]["aim"] = "variable"
	editor._part_panel.show_parts(editor.store.document, canvas.selected_parts())
	check.call(rows.call() == before_aim + 2, "a hole's direction by variable shows its settings")
	check.call(" ".join(PinballFormat.hints(editor._definition())).contains("no rule changes it"), "a variable nobody changes is pointed out")
	editor._pick_tool("ramp")
	for at in [Vector2(120, 340), Vector2(120, 240), Vector2(180, 200)]:
		click.call(at)
	click.call(Vector2(180, 200), MOUSE_BUTTON_RIGHT)
	check.call(parts.call()[-1]["type"] == "ramp" and parts.call()[-1]["points"].size() == 3 and parts.call()[-1]["width"] == 26, "clicks draw a ramp")
	var machine := func() -> Dictionary: return editor._definition()["table"]
	editor._pick_tool("machine")
	drag.call(Vector2(4, 4), Vector2(40, 40))
	check.call(machine.call()["shell"]["points"][1] == [40, 40] and editor._shell_pick.get_item_text(editor._shell_pick.selected) == "Custom", "a corner of the shell can be dragged")
	click.call(Vector2(178, 22))
	check.call(machine.call()["shell"]["points"].size() == 5, "a click on the shell makes a new point")
	click.call(Vector2(178, 22), MOUSE_BUTTON_RIGHT)
	check.call(machine.call()["shell"]["points"].size() == 4, "a right click removes it")
	editor._use_shell("cut")
	drag.call(Vector2(303, 520), Vector2(200, 440))
	check.call(machine.call()["plunger"] == {"x": 200, "y": 440, "top": 165}, "the plunger can be dragged")
	drag.call(Vector2(200, 165), Vector2(200, 300))
	check.call(machine.call()["plunger"]["top"] == 300, "and so can the end of its lane")
	editor._use_plunger("right")
	var flipper_x: int = parts.call().filter(func(p): return p["type"] == "flipper")[0]["x"]
	editor._use_plunger("left")
	check.call(parts.call().filter(func(p): return p["type"] == "flipper")[0]["x"] == flipper_x + 26, "the parts move over for a plunger on the left")
	editor.undo()
	check.call(machine.call()["plunger"]["x"] != 17, "undo covers the machine")

	editor.store.start_new(StarterTable.new_document("classic"))
	editor._start_playtest()
	check.call(editor._runtime != null and editor._playtest_area.visible, "the playtest starts")
	editor.studio_hidden()
	check.call(editor._runtime == null and Engine.physics_ticks_per_second == 60, "leaving the studio stops it")
	editor.queue_free()


func _test_store(check: Callable) -> void:
	var store := DesignStore.new("test_store", PinballFormat.prepare, func(_d): return false)
	_root.add_child(store)
	var said := [""]
	store.status.connect(func(t): said[0] = t)
	store.start_new(StarterTable.new_document("empty"))
	var id: String = store.document["manifest"]["game_id"]
	store.document["definition"]["balls"] = 7
	store.dirty = true
	check.call(store.has_unsaved() and not store.has_draft(), "a change waits for its draft")
	store.flush()
	check.call(store.has_draft(), "the draft is written")
	store.document = {}
	check.call(store.restore() and store.document["definition"]["balls"] == 7 and store.dirty, "the draft comes back")
	store.save()
	check.call(not store.dirty and not store.has_draft(), "saving clears the draft")
	check.call(store.restore() and store.document["manifest"]["game_id"] == id, "without a draft the saved design opens")
	store.open_imported(GamePackage.to_bytes(store.document), "copy.gwgame")
	check.call(store.document["manifest"]["game_id"] != id and store.dirty, "importing a design that is here makes a copy")
	store.open_imported(GamePackage.to_bytes(ArcadeFormat.new_document()), "shooter.gwgame")
	check.call(said[0].contains("not a pinball table"), "a shooter is refused")
	DirAccess.remove_absolute(store._path(id))
	DirAccess.remove_absolute(store._draft)
	DirAccess.remove_absolute(store._dir)
	store.queue_free()
