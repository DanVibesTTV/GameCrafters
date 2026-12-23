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
		if type != "wall":
			var part := PinballParts.make(type, "a", "A", Vector2(100, 100))
			check.call(PinballFormat.check_part(part, {}) == "" and PinballParts.distance(part, Vector2(100, 100)) < 1.0 or type == "sling", "a new %s is valid and where it was put" % type)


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
			fell_in[0] = fell_in[0] or gate.sim.balls.any(func(b): return PinballSim._in_lane(b.body.position)) and gate.sim.balls_left == 3
			return {}
	# A tap is too weak to leave the lane, so the ball comes back to the plunger.
	var weak := _table([])
	weak.sim._launch(weak.sim.balls[0], 0.0)
	var strong := _table([])
	strong.sim._launch(strong.sim.balls[0], 0.5)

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
	check.call(not fell_in[0], "no ball falls back into the launcher lane")
	check.call(gates.all(func(g): return g.sim.balls.is_empty() or g.sim.balls[0].body.position.x < PinballParts.LANE_X), "the gate leads balls onto the playfield")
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
