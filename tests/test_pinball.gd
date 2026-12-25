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
	check.call(not arcade.ok() and arcade.errors[0].contains("not an arcade game"), "the arcade refuses a table")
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
	check.call(broken.call(func(d): d["nudge"] = {"strength": 900, "warnings": 1}).contains("nudge"), "nudging has limits")
	check.call(broken.call(func(d): d["ball_weight"] = 900).contains("weight"), "and so has the ball's weight")
	check.call(broken.call(func(d): d["table"]["friction"] = -10).contains("friction"), "and the table's friction")
	check.call(broken.call(func(d): d["table"] = 5) != "" and broken.call(func(d): d["parts"] = [null]) != "", "junk is refused without a crash")
	var old := PinballFormat.prepare(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/pinball_v3.json")))
	check.call(old.ok() and old.was_migrated(), "a table from format 3 still opens: %s" % " ".join(old.errors))
	check.call(old.document["definition"]["parts"].filter(func(p): return p["type"] == "hole").all(func(p): return p["exit"] == "self"), "and its holes throw out themselves")
	check.call(broken.call(func(d): d["parts"].filter(func(p): return p["type"] == "hole")[0]["exit"] = "gone").contains("no longer exists"), "a hole that leads nowhere is reported")
	check.call(broken.call(func(d): d["rules"].append(_rule("bumper_hit", "set_magnet", {"magnet": "gone", "state": "on"}))).contains("a magnet that no longer exists"), "and so is a rule about a missing magnet")
	var last := PinballFormat.prepare(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/pinball_v4.json")))
	check.call(last.ok() and last.document["definition"]["nudge"]["warnings"] == 2, "a table from format 4 can be nudged: %s" % " ".join(last.errors))
	check.call(last.ok() and last.document["definition"]["ball_weight"] == 100 and last.document["definition"]["table"]["friction"] == 0, "and has a normal ball and no friction")
	var used := PinballFormat.rule_blocks(old.document["definition"]["rules"]).map(func(b): return b["block"])
	check.call("set_light" in used and "light_is" in used and not "light" in used and not "light_on" in used, "its light rules have the new blocks")
	var with := func(change: Callable) -> String:
		var doc := StarterTable.new_document("decks")
		change.call(doc["definition"])
		var result := PinballFormat.prepare(doc)
		return " ".join(result.errors) if not result.ok() else " ".join(PinballFormat.hints(doc["definition"]))
	var named := func(d, name): return d["parts"].filter(func(p): return p["name"] == name)[0]
	check.call(with.call(func(d): named.call(d, "Turning hole")["name"] = "Hole").contains("no part with that name has a direction"), "a rule about a setting of a missing part is reported")
	check.call(with.call(func(d): named.call(d, "Sky deck")["points"] = [[20, 100], [200, 200], [200, 100], [20, 200]]).contains("crosses itself"), "a floor must not cross itself")
	check.call(with.call(func(d): named.call(d, "Sky deck")["points"] = [[20, 100], [200, 200]]).contains("needs 3 to"), "a floor needs three corners")
	check.call(with.call(func(d): d["parts"].erase(named.call(d, "Sky deck"))).contains("no upper floor under"), "parts of layer 2 without a floor are pointed out")
	check.call(with.call(func(d): named.call(d, "Deck ramp")["to"] = "lower").contains("never get up there"), "and so is a floor no ramp leads to")
	check.call(with.call(func(d): d["rules"].append(_rule("timer_done", "add_score", {"amount": 1}, {"block": "timer_is", "params": {"timer": "x"}}))).contains("no rule starts it"), "and a timer nobody starts")
	check.call(with.call(func(d): named.call(d, "Jackpot time")["text"] = "{time.gone}").contains("shows {time.gone}"), "and a text with a value nobody sets")
	check.call(with.call(func(d): named.call(d, "Deck lane 1")["sprite_lit"] = "gone").contains("missing"), "a missing image for the lit state is reported")
	var deck := PinballParts.make_line("floor", "f", "F", [Vector2(20, 100), Vector2(200, 100), Vector2(200, 200), Vector2(20, 200)])
	var rail := PinballParts.floor_rails(deck)
	check.call(rail.size() == 1 and rail[0] == PackedVector2Array([Vector2(20, 200), Vector2(20, 100), Vector2(200, 100), Vector2(200, 200)]), "a floor's rail is open at the bottom")
	deck["points"].reverse()
	check.call(PinballParts.floor_rails(deck).size() == 1 and PinballParts.floor_rails(deck)[0].size() == 4 and PinballParts.floor_rails(deck)[0][0].y == 200.0, "whichever way round it was drawn")
	deck["edge"] = "closed"
	check.call(PinballParts.floor_rails(deck)[0].size() == 5, "or goes all around")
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
		[score.call("rollover", 10), score.call("hole_entered", 1000, {"block": "light_is", "params": {"part": "r", "state": "lit"}})])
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

	await _test_logic(check)
	# Layers: up a ramp and onto the floor, over what is below, through a layer hole, and off the open side.
	var deck := PinballParts.make_line("floor", "f", "F", [Vector2(60, 100), Vector2(240, 100), Vector2(240, 300), Vector2(60, 300)])
	var hole_in := func(at: Vector2) -> Array: return [deck.duplicate(true), _part("layer_hole", "l", at)]
	var up := _table([deck.duplicate(true), PinballParts.make_line("ramp", "r", "R", [Vector2(150, 480), Vector2(150, 260)]).merged({"to": "upper", "climb": 0}, true), _part("rollover", "above", Vector2(150, 200), {"layer": "upper"}), _part("rollover", "below", Vector2(150, 170))],
		[score.call("rollover", 10, {"block": "part_is", "params": {"part": "above"}}), score.call("rollover", 1000, {"block": "part_is", "params": {"part": "below"}})])
	var riser := _drop(up, Vector2(150, 500), Vector2(0, -900))
	var through := _table(hole_in.call(Vector2(150, 200)), [score.call("layer_hole", 100, {"block": "part_is", "params": {"part": "l"}})])
	var faller := through.sim.balls[0]
	faller.level = 1
	_drop(through, Vector2(150, 170), Vector2(0, 100))
	var fell_at := [Vector2.ZERO, false]
	through.game_event.connect(func(e): if e.type == &"layer_hole": fell_at[0] = faller.body.position; fell_at[1] = faller.level == 0)
	var off := _table([deck.duplicate(true)], [score.call("fell_down", 7)])
	off.sim.balls[0].level = 1
	_drop(off, Vector2(150, 250))
	var railed := _table([deck.merged({"edge": "closed"}, true)])
	railed.sim.balls[0].level = 1
	var kept := _drop(railed, Vector2(150, 200), Vector2(700, 300))
	var pass_over := _table([deck.duplicate(true), _part("bumper", "b", Vector2(150, 220))], [score.call("bumper_hit", 1)])
	pass_over.sim.balls[0].level = 1
	_drop(pass_over, Vector2(150, 150))
	var pass_under := _table([deck.duplicate(true), _part("bumper", "b", Vector2(150, 220), {"layer": "upper"})], [score.call("bumper_hit", 1)])
	_drop(pass_under, Vector2(150, 80))
	# One-way walls: with the arrow a ball passes, against it none does, however fast or slow.
	var one_way := func(angle: int, from: Vector2, velocity: Vector2) -> PinballRuntime:
		var t := _table([_part("one_way", "o", Vector2(150, 300), {"angle": angle, "length": 200})], [score.call("one_way_passed", 1)])
		_drop(t, from, velocity)
		return t
	var let_in: Array[PinballRuntime] = [one_way.call(90, Vector2(150, 250), Vector2.ZERO), one_way.call(90, Vector2(150, 200), Vector2(0, 1900)), one_way.call(45, Vector2(150, 250), Vector2.ZERO), one_way.call(270, Vector2(150, 340), Vector2(0, -900))]
	var kept_out: Array[PinballRuntime] = []
	for speed in [0.0, 200.0, 600.0, 1200.0, 1900.0]:
		kept_out.append(one_way.call(270, Vector2(150, 250), Vector2(0, speed)))
		kept_out.append(one_way.call(270, Vector2(150, 289.5), Vector2(0, speed)))
	var deepest := [0.0]
	for t in kept_out:
		t.controls_provider = func():
			for b in t.sim.balls:
				if absf(b.body.position.x - 150.0) < 95.0 and b.body.position.y < 400.0:
					deepest[0] = maxf(deepest[0], b.body.position.y)
			return {}
	# Two balls on different layers don't meet.
	var apart := _table([deck.duplicate(true)])
	_drop(apart, Vector2(150, 260), Vector2.ZERO)
	apart.sim._serve_ball()
	apart.sim.balls[1].level = 1
	apart.sim.place_ball(apart.sim.balls[1], Vector2(150, 260), Vector2.ZERO)
	# A kick that a rule made stronger.
	var kicker := _table([_part("bumper", "weak", Vector2(80, 300), {"power": 50})], [_rule("game_start", "set_var", {"var": "kick.weak", "value": 999.0})])
	_drop(kicker, Vector2(80, 270))
	var hardest := [0.0]
	kicker.game_event.connect(func(e): if e.type == &"bumper_hit": hardest[0] = kicker.sim.balls[0].body.linear_velocity.length())

	# A ball of four times the weight of another leaves the same bumper at half its speed.
	var by_weight := {}
	for weight in [75, 300]:
		var scale := _table([_part("bumper", "b", Vector2(80, 300))], [], func(d): d["ball_weight"] = weight)
		_drop(scale, Vector2(80, 270))
		scale.game_event.connect(func(e): if e.type == &"bumper_hit" and not weight in by_weight: by_weight[weight] = scale.sim.balls[0].body.linear_velocity.length())

	# A ball that was hit slides until it rolls: 0.3 seconds later it has 5/7 of its speed, if the table has friction.
	var slid := {}
	for friction in [0, 100]:
		var cloth := _table([], [], func(d): d["table"]["friction"] = friction)
		var ball := _drop(cloth, Vector2(50, 150), Vector2(560, 0))
		ball.roll = Vector2.ZERO
		cloth.controls_provider = func():
			if cloth.sim.tick == 72:
				slid[friction] = ball.body.linear_velocity.x
			return {}

	# Two slingshots that play a ball back and forth get tired of it.
	var pair := _table([_part("sling", "l", Vector2(90, 300)), _part("sling", "r", Vector2(204, 300), {"side": "right"})])
	var tired := _drop(pair, Vector2(150, 200))
	tired.slung = 20
	pair.sim._touches.append([tired, 0])
	var tired_at := [0.0]
	pair.game_event.connect(func(e): if e.type == &"sling_hit" and tired_at[0] == 0.0: tired_at[0] = tired.body.linear_velocity.length())

	# Teleporting: into one hole, out of the other, on its layer. Two balls swap places.
	var warp := _table([_part("hole", "a", Vector2(60, 300), {"exit": "b", "hold": 0.2}), _part("hole", "b", Vector2(240, 200), {"angle": 180, "hold": 0.2, "layer": "upper"}),
		PinballParts.make_line("floor", "f", "F", [Vector2(160, 100), Vector2(280, 100), Vector2(280, 300), Vector2(160, 300)])])
	_drop(warp, Vector2(60, 280), Vector2(0, 100))
	var came_out := [Vector2.ZERO, 0, 0.0]
	warp.game_event.connect(func(e): if e.type == &"hole_left": came_out[0] = warp.sim.balls[0].body.position; came_out[1] = warp.sim.balls[0].level; came_out[2] = warp.sim.balls[0].body.linear_velocity.x)
	var swap := _table([_part("hole", "a", Vector2(60, 300), {"exit": "b", "hold": 0.3}), _part("hole", "b", Vector2(240, 300), {"exit": "a", "hold": 0.2})])
	_drop(swap, Vector2(60, 285), Vector2(0, 100))
	swap.sim._serve_ball()
	swap.sim.place_ball(swap.sim.balls[1], Vector2(240, 285), Vector2(0, 100))
	var swapped := [0]
	swap.game_event.connect(func(e): swapped[0] += int(e.type == &"teleported"))
	# A spinner turns longer after a fast ball, and doesn't stop it.
	var spun := [80, 500, 1500].map(func(speed):
		var t := _table([_part("spinner", "s", Vector2(150, 300), {"length": 40})], [score.call("spinner_turned", 1)])
		_drop(t, Vector2(150, 290 if speed < 100 else 280), Vector2(0, speed))
		return t)
	var beside := _table([_part("spinner", "s", Vector2(150, 300), {"length": 40})], [score.call("spinner_turned", 1)])
	_drop(beside, Vector2(200, 280), Vector2(0, 500))
	# Magnets: one catches and lets go, one is off, one pushes away.
	var magnet := func(settings: Dictionary, rules: Array = []) -> PinballRuntime:
		var t := _table([_part("magnet", "m", Vector2(150, 300), settings)], [score.call("magnet_caught", 1)] + rules)
		_drop(t, Vector2(130, 240), Vector2(0, 100))
		return t
	var pulled: PinballRuntime = magnet.call({"hold": 0.3})
	var held := [Vector2.ZERO, false]
	pulled.game_event.connect(func(e): if e.type == &"magnet_caught": held[0] = pulled.sim.balls[0].body.position)
	var idle: PinballRuntime = magnet.call({"on": false})
	var pushed: PinballRuntime = magnet.call({"pull": -200})
	var switched: PinballRuntime = magnet.call({"hold": 10.0}, [_rule("magnet_caught", "set_magnet", {"magnet": "m", "state": "off"})])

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
	check.call(targets.sim.lamps == [0, 0], "reset group raises the targets")
	check.call(hole.sim.score == 1010 and caught.hole < 0, "rollover and hole score, and the hole lets go (score %d)" % hole.sim.score)
	check.call(shot in flip.sim.balls and highest[0] < 330.0, "the flipper shoots the ball up the table (to y %d)" % highest[0])
	check.call(top[1] == 0.0, "letting go of the plunger launches the ball")
	await _wait(0.6)
	check.call(up.sim.score >= 10 and up.sim.score < 1000, "a ramp leads onto the upper floor, where only its parts are hit (score %d, level %d)" % [up.sim.score, riser.level])
	check.call(let_in.all(func(t): return t.sim.score == 1), "a one-way wall lets balls through, at any speed (%s)" % str(let_in.map(func(t): return t.sim.score)))
	check.call(kept_out.all(func(t): return t.sim.score == 0) and deepest[0] < 300.0, "and none the other way (lowest at y %.1f)" % deepest[0])
	check.call(through.sim.score == 100 and fell_at[1] and fell_at[0].distance_to(Vector2(150, 200)) < 6.0, "a layer hole drops the ball straight down (%s)" % fell_at[0])
	check.call(off.sim.score == 7, "a ball rolls off the open side")
	check.call(kept.level == 1 and kept.body.position.y < 300.0 and kept.body.position.x < 240.0, "a closed rail keeps it up")
	check.call(pass_over.sim.score == 0 and pass_under.sim.score == 0, "balls pass over and under the other layer's bumpers")
	check.call(apart.sim.balls.size() < 2 or absf(apart.sim.balls[0].body.position.x - 150.0) < 1.0, "balls on two layers don't touch")
	check.call(absf(hardest[0] - PinballSim.BUMPER_KICK * 2.0) < 30.0, "a rule makes a bumper kick harder, up to its limit (%d)" % hardest[0])
	check.call(by_weight.size() == 2 and absf(by_weight[75] / by_weight[300] - 2.0) < 0.1, "a heavy ball leaves a bumper more slowly than a light one (%s)" % by_weight)
	check.call(absf(slid[0] - 560.0) < 1.0 and absf(slid[100] - 400.0) < 15.0, "friction makes a sliding ball roll, at 5/7 of its speed (%s)" % slid)
	check.call(tired_at[0] < PinballSim.SLING_KICK * 0.3, "slingshots kick a ball less that only they have touched for long (%d)" % tired_at[0])
	check.call(came_out[0].distance_to(Vector2(240, 200)) < 1.0 and came_out[1] == 1 and came_out[2] < -300.0, "a ball that falls in one hole is thrown out of the other, on its layer (%s)" % str(came_out))
	check.call(swapped[0] >= 2, "two balls in holes that lead to each other don't block them (%d)" % swapped[0])
	var turns := spun.map(func(t): return t.sim.score)
	check.call(turns[0] > 0 and turns[1] > turns[0] and turns[2] > turns[1] and beside.sim.score == 0, "a faster ball spins a spinner for longer (%s)" % str(turns))
	check.call(spun[2].sim.balls.is_empty() or spun[2].sim.balls[0].body.position.y > 320.0, "and rolls through it")
	check.call(pulled.sim.score == 1 and held[0].distance_to(Vector2(150, 300)) < 1.0 and (pulled.sim.balls.is_empty() or pulled.sim.balls[0].body.position.y > 330.0), "a magnet catches a ball once, and lets it go (score %d, %s)" % [pulled.sim.score, held[0]])
	check.call(idle.sim.score == 0 and pushed.sim.score == 0, "one that is off or pushes holds nothing")
	check.call(switched.sim.score == 1 and (switched.sim.balls.is_empty() or switched.sim.balls[0].hole < 0), "a rule that switches it off frees the ball")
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


## Lights, flipper buttons, timers and variables. Steps the simulation by hand, without physics.
func _test_logic(check: Callable) -> void:
	var OFF := PinballParts.Lamp.OFF
	var LIT := PinballParts.Lamp.LIT
	var BLINKING := PinballParts.Lamp.BLINKING
	var row := range(4).map(func(i): return _part("light" if i % 2 else "rollover", "l%d" % i, Vector2(60 + i * 40, 60), {"group": "g", "start": ["lit", "blinking", "off", "off"][i]}))
	row.append(_part("hole", "h", Vector2(200, 300), {"angle": 350, "hold": 1.0}))
	var runtime := _table(row, [
		_rule("left_pressed", "cycle_group", {"group": "g", "direction": "back"}),
		_rule("right_pressed", "cycle_group", {"group": "g", "direction": "next"}),
		_rule("rollover", "add_score", {"amount": 1000}, {"block": "light_is", "params": {"part": "l0", "state": "blinking"}}),
		_rule("rollover", "start_timer", {"timer": "T", "seconds": 0.5}),
		_rule("timer_done", "add_score", {"amount": 7}, {"block": "timer_is", "params": {"timer": "T"}}),
		_rule("timer_done", "add_score", {"amount": 100}, {"block": "timer_is", "params": {"timer": "other"}}),
		_rule("hole_entered", "add_var", {"var": "direction.h", "value": 30.0}),
		_rule("hole_entered", "add_var", {"var": "hold.h", "value": 99.0}),
		_rule("sling_hit", "set_group", {"group": "g", "state": "blinking"})])
	var sim := runtime.sim
	runtime.set_physics_process(false)
	check.call(sim.lamps.slice(0, 4) == [LIT, BLINKING, OFF, OFF], "lights start as they are set")
	sim.step({"right": true})
	sim.step({"right": true})
	check.call(sim.lamps.slice(0, 4) == [OFF, LIT, BLINKING, OFF], "a flipper button cycles the lights of a group, once per press")
	sim.step({})
	for i in 2:
		sim.step({"left": true})
		sim.step({})
	check.call(sim.lamps.slice(0, 4) == [BLINKING, OFF, OFF, LIT], "around the end, in both directions")
	sim._part_event(&"rollover", "rollover", 0)
	sim.step({})
	check.call(sim.score == 1000 and sim.lamps[0] == LIT, "a rule sees that a light blinked before the hit that lit it")
	check.call(sim.timers().has("T"), "a timer runs")
	for i in 125:
		sim.step({})
	check.call(sim.score == 1007 and sim.timers().is_empty(), "and runs out once, by its name (score %d)" % sim.score)
	sim._part_event(&"hole_entered", "hole_entered", 4)
	sim.step({})
	check.call(absf(sim.hole_angle(4) - 20.0) < 0.01 and sim.value_of(4, "hold") == 5.0, "rules turn a hole, and change its hold up to the limit")
	sim._raise("sling_hit")
	sim.step({})
	check.call(sim.lamps.slice(0, 4) == [BLINKING, BLINKING, BLINKING, BLINKING], "a whole group can blink")
	_test_tilt(check)
	_test_text(check)
	_test_new_actions(check)
	var own := {"type": "light", "sprite": "a"}
	var art := PinballArt.new(PinballFormat.new_document()["definition"])
	var sprites := {}
	for id in ["a", "b", "c"]:
		var sprite := SpriteFormat.new_sprite(id, 8, 8)
		var dot := SpriteFormat.new_image(8, 8)
		dot.fill(Color.RED)
		SpriteFormat.set_images(sprite, [dot, dot] if id == "c" else [dot])
		sprites[id] = sprite
	art.sprites = SpriteSet.new({"sprites": sprites})
	check.call(art._lamp_image(own, LIT, true) == ["a", false], "a light with one image only gets brighter")
	own.merge({"sprite_lit": "b", "sprite_blinking": "a"})
	check.call(art._lamp_image(own, OFF, false) == ["a", true] and art._lamp_image(own, LIT, true) == ["b", true], "an image for each state")
	own["sprite_blinking"] = "c"
	check.call(art._lamp_image(own, BLINKING, false) == ["c", true], "an animated image blinks by itself")


## Colors, exits and magnets that rules change, and points from a variable.
func _test_new_actions(check: Callable) -> void:
	var runtime := _table([_part("bumper", "b", Vector2(150, 300), {"color": "blue"}), _part("hole", "h1", Vector2(60, 200)), _part("hole", "h2", Vector2(200, 200)), _part("magnet", "m", Vector2(60, 60), {"on": false})], [
		_rule("game_start", "set_var", {"var": "jackpot", "value": 1500.0}),
		{"event": "bumper_hit", "actions": [{"block": "add_score", "params": {"amount": 100}}, {"block": "add_score_var", "params": {"var": "jackpot", "times": 2.0}},
			{"block": "set_var", "params": {"var": "jackpot", "value": 0.0}}, {"block": "show_message", "params": {"text": "Jackpot {added}"}}],
			"condition": {"block": "color_is", "params": {"part": "b", "color": "blue"}}},
		_rule("bumper_hit", "set_color", {"part": "b", "color": "red"}),
		_rule("bumper_hit", "set_exit", {"hole": "h1", "exit": "h2"}),
		_rule("bumper_hit", "set_magnet", {"magnet": "m", "state": "on"}),
		_rule("sling_hit", "set_var", {"var": "jackpot", "value": 1.0e300}), _rule("sling_hit", "add_score_var", {"var": "jackpot", "times": 1000000.0})])
	var sim := runtime.sim
	runtime.set_physics_process(false)
	sim.step({})
	sim.multiplier = 2.0
	check.call(sim.exit_of(1) == 1 and not sim.magnets_on[3], "holes lead to themselves and the magnet is off at the start")
	sim._part_event(&"bumper_hit", "bumper_hit", 0)
	sim.step({})
	check.call(sim.score == 6200, "a variable is added to the score, times the multiplier (%d)" % sim.score)
	check.call(sim.events.any(func(e): return e.type == &"message" and e.data["text"] == "Jackpot 6,200"), "a message shows the points, also after the variable went back to 0")
	check.call(sim.color_of(0) == "red" and runtime.view._state(0)["color"] == "red", "a rule changes a color")
	check.call(sim.exit_of(1) == 2 and sim.magnets_on[3], "and an exit, and switches a magnet on")
	sim._part_event(&"bumper_hit", "bumper_hit", 0)
	sim.step({})
	check.call(sim.score == 6200, "a rule can ask for a color")
	sim._raise("sling_hit")
	sim.step({})
	check.call(sim.score == 6200 + int(PinballSim.MAX_POINTS), "a huge variable doesn't break the score")
	check.call(runtime.restart() and runtime.sim.color_of(0) == "blue", "a new game starts with the old colors")


func _test_text(check: Callable) -> void:
	var runtime := _table([_part("bumper", "b", Vector2(150, 300)), _part("text", "x", Vector2(150, 200), {"text": "{time.T}", "hide_zero": true})], [
		_rule("game_start", "start_timer", {"timer": "T", "seconds": 5.0}), _rule("bumper_hit", "show_message", {"text": "{part}: {time.T} s, {n}"}),
		_rule("timer_done", "show_message", {"text": "{timer} is over"}), _rule("game_start", "set_var", {"var": "n", "value": 2.5})])
	var sim := runtime.sim
	runtime.set_physics_process(false)
	sim.step({})
	sim.score = 1234567
	check.call(PinballText.fill("{score} / {balls} / x{multiplier} / {nothing} / {", sim) == "1,234,567 / 3 / x1 / 0 / {", "a text shows the game's numbers")
	var said := func() -> String:
		var last := ""
		for e in sim.events:
			if e.type == &"message":
				last = e.data["text"]
		return last
	sim._part_event(&"bumper_hit", "bumper_hit", 0)
	sim.step({})
	check.call(PinballText.fill(said.call(), sim) == "b: 5 s, 2.5", "a message shows the part, a timer and a variable (%s)" % PinballText.fill(said.call(), sim))
	for i in 480:
		sim.step({})
	check.call(PinballText.fill(said.call(), sim) == "b: 3 s, 2.5", "and keeps counting")
	check.call(runtime.view._state(1)["text"] == "3", "a text on the table counts along")
	for i in 750:
		sim.step({})
	check.call(said.call() == "T is over" and runtime.view._state(1)["text"] == "", "a message can name the timer that ran out, and the text hides at 0")


func _test_tilt(check: Callable) -> void:
	var runtime := _table([_part("bumper", "b", Vector2(150, 300))], [
		_rule("bumper_hit", "add_score", {"amount": 100}), _rule("nudged", "add_score", {"amount": 1}),
		_rule("tilt_warning", "add_score", {"amount": 10}), _rule("tilted", "set_var", {"var": "t", "value": 1.0})], func(d): d["nudge"] = {"strength": 100, "warnings": 1})
	var sim := runtime.sim
	runtime.set_physics_process(false)
	var press := func(button: String):
		sim.step({button: true})
		sim.step({})
	press.call("nudge_left")
	check.call(sim.score == 0 and sim.balls[0].in_lane, "a ball on the plunger can't be nudged")
	var ball := _drop(runtime, Vector2(150, 100))
	press.call("nudge_left")
	check.call(ball.body.linear_velocity.x < -100.0 and sim.score == 1, "a nudge pushes the ball")
	for i in 300:
		sim.step({"nudge_left": true})
	check.call(sim.score == 2 and sim.warnings == 0, "holding the button is one nudge")
	for i in 3:
		press.call("nudge_right")
	check.call(sim.warnings == 1 and not sim.tilted and sim.score == 15, "nudging fast gives a warning (score %d)" % sim.score)
	press.call("nudge_up")
	press.call("nudge_up")
	check.call(sim.tilted and sim.interpreter.variables["t"] == 1.0, "and then a tilt")
	var before := sim.score
	sim._touches.append([ball, 0])
	sim.step({"left": true})
	check.call(sim.score == before and not sim._flipper_down["left"], "a tilted table has no flippers and no scoring")
	sim._save_until = sim.tick + 9999
	sim._lose_ball(ball)
	check.call(sim._to_launch == 0 and sim.balls_left == 2, "and no ball save")
	for i in 250:
		sim.step({})
	check.call(not sim.tilted and sim.warnings == 0 and sim.balls.size() == 1, "the next ball starts fresh")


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
	editor._definition()["rules"].append(_rule("target_hit", "set_light", {"part": target["id"], "state": "lit"}, {"block": "part_is", "params": {"part": target["id"]}}))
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
	var hole: Dictionary = parts.call()[-1]
	editor._definition()["rules"].append(_rule("ball_lost", "set_var", {"var": "kick.%s" % hole["name"], "value": 50.0}))
	var name_edit: LineEdit = editor._part_panel.get_children().filter(func(c): return c is LineEdit)[0]
	editor._definition()["rules"].append(_rule("ball_lost", "show_message", {"text": "Kick {kick.%s}" % hole["name"]}))
	name_edit.text_changed.emit("Kicker")
	check.call(editor._definition()["rules"].pop_back()["actions"][0]["params"]["text"] == "Kick {kick.Kicker}", "messages follow a part to its new name")
	check.call(hole["name"] == "Kicker" and editor._definition()["rules"][-1]["actions"][0]["params"]["var"] == "kick.Kicker", "rules follow a part to its new name")
	name_edit.text_changed.emit("Left flipper")
	check.call(hole["name"] == "Kicker", "a name that is taken is refused")
	check.call("hold.Kicker" in editor._suggestions()["var"], "rules offer the part's settings as variables")

	editor._sliders["ball_weight"].value = 180
	check.call(editor._definition()["ball_weight"] == 180 and editor._spins["ball_weight"].value == 180, "the slider changes the ball's weight")
	editor._spins["ball_weight"].value = 100
	check.call(editor._definition()["ball_weight"] == 100 and editor._sliders["ball_weight"].value == 100, "and follows the number beside it")
	editor._sliders["friction"].value = 60
	check.call(editor._definition()["table"]["friction"] == 60, "the friction has a slider too")

	var field := LineEdit.new()
	field.text = "TEXT"
	var menu := RuleRow.name_menu(["{score}", "{balls}"], field, "TEXT")
	menu.get_popup().index_pressed.emit(0)
	menu.get_popup().index_pressed.emit(1)
	check.call(field.text == "{score}{balls}", "picked values take the place of the first text, then add to it (%s)" % field.text)
	field.free()
	menu.free()

	editor._pick_tool("floor")
	check.call(canvas.level == 1 and editor._level_buttons[1].button_pressed, "the floor tool switches to layer 2")
	for at in [Vector2(60, 100), Vector2(200, 100), Vector2(200, 180), Vector2(60, 180)]:
		click.call(at)
	click.call(Vector2(60, 180), MOUSE_BUTTON_RIGHT)
	check.call(parts.call()[-1]["type"] == "floor" and parts.call()[-1]["points"].size() == 4, "clicks draw a floor")
	editor._pick_tool("light")
	click.call(Vector2(100, 160))
	var lamp: Dictionary = parts.call()[-1]
	check.call(lamp["layer"] == "upper", "a part goes on the layer that is worked on")
	editor._part_panel.use_sprite(sprite)
	editor._part_panel.use_sprite(sprite, "sprite_lit")
	check.call(PinballParts.turn_grip(lamp) != Vector2.INF, "a part with an image can be turned")
	PinballParts.turn(lamp, -90)
	check.call(lamp["sprite_angle"] == 270 and PinballFormat.check_part(lamp, {}) == "", "and its image stays turned")
	editor._part_panel.use_sprite({})
	check.call(not lamp.has("sprite_lit") and not lamp.has("sprite_angle"), "without its image the other images go too")
	check.call(canvas.pick(pivot) != flipper["id"], "parts of the other layer can't be picked")
	canvas.level = 0
	check.call(canvas.pick(pivot) == flipper["id"] and canvas.selection.is_empty(), "until its layer is worked on")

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

	editor.store.start_new(StarterTable.new_document("space"))
	var holes: Array = parts.call().filter(func(p): return p["type"] == "hole")
	canvas.select([holes[0]["id"]])
	var exit_pick: Array = editor._part_panel.find_children("*", "OptionButton", true, false).filter(func(o): return o.item_count == 2 and o.get_item_text(0) == "This hole")
	check.call(exit_pick.size() == 1 and exit_pick[0].get_item_text(exit_pick[0].selected) == "Green wormhole", "the panel shows where a hole leads")
	exit_pick[0].item_selected.emit(0)
	check.call(holes[0]["exit"] == "self", "and changes it")
	editor._start_playtest()
	check.call(editor._runtime != null, "the space table can be played")
	editor._stop_playtest()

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
