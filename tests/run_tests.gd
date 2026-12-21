extends SceneTree
## Headless test runner:  godot --headless --script res://tests/run_tests.gd
## Exits with code 1 if any test fails.

var _failures := 0
var _checks := 0
var _current := ""


func _initialize() -> void:
	ArcadeControls.register_actions()
	for t in [
		"test_all_scripts_compile",
		"test_lifecycle_transitions",
		"test_migrator_refuses_newer_and_missing_versions",
		"test_v1_design_migrates_to_current",
		"test_new_document_is_valid",
		"test_compiler_reports_readable_errors",
		"test_compiled_conditions_and_actions",
		"test_interpreter_step_limit",
		"test_interpreter_rejects_unlisted_actions",
		"test_package_round_trip",
		"test_sim_scores_with_rules_and_wins",
		"test_sim_loses_when_out_of_lives",
		"test_runtime_lifecycle_and_results",
		"test_wave_destroyed_raises_multiplier",
		"test_wave_escape_and_reset",
		"test_wave_references_checked",
	]:
		_current = t
		call(t)
	# TrackerStudio and game-music tests live in their own file. They build
	# editor UI, so they wait for the first frame, when the scene tree is live.
	await process_frame
	load("res://tests/test_tracker.gd").new().run(check, root, func(n): _current = n)
	print("\n%d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func check(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL [%s] %s" % [_current, what])


func test_all_scripts_compile() -> void:
	for dir in ["res://framework", "res://studios", "res://app"]:
		for path in _scripts_in(dir):
			var script: GDScript = load(path)
			check(script != null and script.can_instantiate(), "%s compiles" % path)


func _scripts_in(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_scripts_in(dir.path_join(d)))
	return out


# --- Framework ----------------------------------------------------------------

func test_lifecycle_transitions() -> void:
	var lc := GameLifecycle.new()
	check(lc.transition(GameLifecycle.State.LOADING), "unloaded -> loading")
	check(not lc.transition(GameLifecycle.State.RUNNING), "loading -> running refused")
	check(lc.state == GameLifecycle.State.LOADING, "state unchanged after refusal")
	for s in [GameLifecycle.State.INITIALIZING, GameLifecycle.State.READY, GameLifecycle.State.RUNNING,
			GameLifecycle.State.PAUSED, GameLifecycle.State.RUNNING, GameLifecycle.State.FINISHED,
			GameLifecycle.State.UNLOADING, GameLifecycle.State.UNLOADED]:
		check(lc.transition(s), "transition to %s" % GameLifecycle.state_name(s))


func test_migrator_refuses_newer_and_missing_versions() -> void:
	var r := FormatMigrator.upgrade({"format_version": 99}, 2, {})
	check(not r.ok() and r.errors[0].contains("newer version"), "newer format refused")
	r = FormatMigrator.upgrade({}, 2, {})
	check(not r.ok(), "missing version refused")
	r = FormatMigrator.upgrade({"format_version": 1}, 3, {1: func(d): return d})
	check(not r.ok() and r.errors[0].contains("2 to 3"), "gap in migrations reported")


func test_v1_design_migrates_to_current() -> void:
	var doc = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/shooter_v1.json"))
	var r := ArcadeFormat.prepare(doc)
	check(r.ok(), "v1 fixture prepares: %s" % ", ".join(r.errors))
	check(r.was_migrated() and r.from_version == 1, "reports migration from v1")
	var def: Dictionary = r.document["definition"]
	check(r.document["format_version"] == ArcadeFormat.CURRENT_VERSION, "now at current version")
	check(not def.has("points_per_enemy"), "old field removed")
	check(def["field"]["level_length"] == 900, "level length carried over")
	check(def["rules"].size() == 3, "two scoring rules + win rule")
	check(def["waves"] == [], "v3 adds an empty wave list")
	check(doc["format_version"] == 1, "input document untouched")
	# The migrated game still scores what the old one did.
	var sim := _sim_for(def)
	sim._dispatch(ShooterBlocks.EVENT_ENEMY_DESTROYED, {"enemy_type": "tank"})
	check(sim.score == 1000, "migrated tank rule scores 1000 (got %d)" % sim.score)


func test_new_document_is_valid() -> void:
	var r := ArcadeFormat.prepare(ArcadeFormat.new_document("Test"))
	check(r.ok() and not r.was_migrated(), "fresh document valid: %s" % ", ".join(r.errors))


func test_compiler_reports_readable_errors() -> void:
	var c := BlockCompiler.new(ShooterBlocks.library())
	var r := c.compile([
		{"event": "enemy_destroyed", "actions": [{"block": "add_score", "params": {"amount": "lots"}}]},
		{"event": "moon_landing", "actions": [{"block": "win_game"}]},
		{"event": "player_hit", "actions": []},
		{"event": "player_hit", "actions": [{"block": "run_gdscript", "params": {"code": "OS.execute()"}}]},
		{"event": "player_hit", "condition": {"block": "enemy_type_is", "params": {"type": "dragon"}}, "actions": [{"block": "win_game"}]},
	])
	check(not r.ok(), "invalid graph rejected")
	check(r.errors.size() == 5, "one error per broken rule (got %d)" % r.errors.size())
	var all := "\n".join(r.errors)
	check(all.contains("Rule 1 (When Enemy destroyed)") and all.contains("whole number"), "type error names rule and field")
	check(all.contains("\"moon_landing\" is not an event"), "unknown event")
	check(all.contains("has no actions"), "empty actions")
	check(all.contains("\"run_gdscript\" is not an action"), "unknown action refused")
	check(all.contains("must be one of"), "enum checked")


func test_compiled_conditions_and_actions() -> void:
	var rules := [{
		"event": "every_second",
		"condition": {"block": "all", "children": [
			{"block": "var_compare", "params": {"var": "combo", "op": "<", "value": 3}},
			{"block": "not", "children": [{"block": "score_at_least", "params": {"amount": 500}}]},
		]},
		"actions": [{"block": "add_var", "params": {"var": "combo", "value": 1}}, {"block": "add_score", "params": {"amount": 100}}],
	}]
	var r := BlockCompiler.new(ShooterBlocks.library()).compile(rules)
	check(r.ok(), "nested conditions compile: %s" % ", ".join(r.errors))
	var def := ArcadeFormat.default_definition()
	def["rules"] = rules
	var sim := _sim_for(def)
	for i in 5:
		sim._dispatch("every_second", {})
	check(sim.interpreter.variables.get("combo", 0.0) == 3.0, "var stops at 3 (got %s)" % sim.interpreter.variables.get("combo"))
	check(sim.score == 300, "score added three times (got %d)" % sim.score)


func test_interpreter_step_limit() -> void:
	# A hand-made program that loops forever: the interpreter must stop it.
	var program := {"handlers": {"loop": [["PUSH", false], ["JUMP_IF_FALSE", 0]]}}
	var interp := BlockInterpreter.new(program, {}, {})
	interp.step_limit = 1000
	var errors: Array = []
	interp.runtime_error.connect(func(m): errors.append(m))
	check(not interp.dispatch("loop"), "infinite loop stopped")
	check(errors.size() == 1 and errors[0].contains("ran too long"), "readable step-limit error")


func test_interpreter_rejects_unlisted_actions() -> void:
	var program := {"handlers": {"e": [["ACTION", "quit_game", {}]]}}
	var interp := BlockInterpreter.new(program, {}, {"add_score": func(_p, _c): pass})
	check(not interp.dispatch("e"), "unlisted action refused at run time")


func test_package_round_trip() -> void:
	var doc := ArcadeFormat.new_document("Round trip")
	doc["definition"]["enemies"].append({"type": "zigzag", "x": 80, "at": 600})
	var path := "user://test_round_trip.gwgame"
	check(GamePackage.write_file(path, doc) == OK, "package written")
	var errors := PackedStringArray()
	var loaded := GamePackage.read_file(path, errors)
	check(errors.is_empty(), "package read: %s" % ", ".join(errors))
	var r := ArcadeFormat.prepare(loaded)
	check(r.ok(), "loaded package valid")
	check(r.document["manifest"]["game_id"] == doc["manifest"]["game_id"], "game id kept")
	check(r.document["definition"]["enemies"][0]["type"] == "zigzag", "enemy kept")
	var bytes := GamePackage.to_bytes(doc)
	var again := GamePackage.from_bytes(bytes, errors)
	check(again.get("manifest", {}).get("title") == "Round trip", "bytes round trip")
	errors.clear()
	GamePackage.from_bytes("not a zip".to_utf8_buffer(), errors)
	check(not errors.is_empty(), "garbage refused")
	DirAccess.remove_absolute(path)


# --- Arcade studio --------------------------------------------------------------

func test_sim_scores_with_rules_and_wins() -> void:
	var def := ArcadeFormat.default_definition()
	def["field"]["level_length"] = 400
	def["field"]["scroll_speed"] = 120
	def["enemies"] = [{"type": "grunt", "x": 120, "at": 330}]
	var sim := _sim_for(def)
	# Sit under the grunt and keep firing.
	var guard := 0
	while not sim.is_over() and guard < 60 * 30:
		sim.step({"x": 0.0, "y": 0.0, "fire": true})
		guard += 1
	check(sim.outcome == "win", "level cleared (outcome %s)" % sim.outcome)
	check(sim.score == 100, "grunt worth 100 (got %d)" % sim.score)
	check(sim.rule_errors.is_empty(), "no rule errors")


func test_sim_loses_when_out_of_lives() -> void:
	var def := ArcadeFormat.default_definition()
	def["player"]["lives"] = 1
	def["enemies"] = [{"type": "tank", "x": 120, "at": 330}]
	var sim := _sim_for(def)
	var guard := 0
	while not sim.is_over() and guard < 60 * 30:
		sim.step({"x": 0.0, "y": 0.0, "fire": false})
		guard += 1
	check(sim.outcome == "lose", "player loses when hit with 1 life (outcome %s)" % sim.outcome)


func test_runtime_lifecycle_and_results() -> void:
	var rt := ShooterRuntime.new()
	root.add_child(rt)
	var def := ArcadeFormat.default_definition()
	def["field"]["level_length"] = 320
	def["field"]["scroll_speed"] = 200
	var errors := rt.load_game(def, GameSession.new("g", true))
	check(errors.is_empty(), "runtime loads: %s" % ", ".join(errors))
	check(rt.lifecycle.is_in(GameLifecycle.State.READY), "ready after load")
	check(rt.start(), "starts")
	var got := {}
	rt.finished.connect(func(res): got.merge(res))
	for i in 600:
		if not rt.lifecycle.is_in(GameLifecycle.State.RUNNING):
			break
		rt.step_once({"x": 0.0, "y": 0.0, "fire": false})
	check(rt.lifecycle.is_in(GameLifecycle.State.FINISHED), "finished")
	check(got.get("outcome") == "win" and rt.session.results.get("outcome") == "win", "results reported")
	check(rt.restart() and rt.lifecycle.is_in(GameLifecycle.State.READY), "restart to ready")
	rt.unload()
	check(rt.lifecycle.is_in(GameLifecycle.State.UNLOADED), "unloaded")
	var bad := ArcadeFormat.default_definition()
	bad["rules"] = [{"event": "nope", "actions": []}]
	check(not rt.load_game(bad, GameSession.new("g")).is_empty(), "invalid definition refused")
	check(rt.lifecycle.is_in(GameLifecycle.State.UNLOADED), "back to unloaded after refusal")
	rt.free()


func _wave_def() -> Dictionary:
	var def := ArcadeFormat.default_definition()
	def["field"]["level_length"] = 600
	def["field"]["scroll_speed"] = 200
	def["waves"] = [{"id": "w1", "name": "Row"}]
	def["enemies"] = [
		{"type": "grunt", "x": 100, "at": 340, "wave": "w1"},
		{"type": "grunt", "x": 140, "at": 340, "wave": "w1"},
	]
	def["rules"] = ArcadeFormat.default_rules() + [
		{"event": "wave_destroyed", "condition": {"block": "wave_is", "params": {"wave": "w1"}},
			"actions": [{"block": "add_multiplier", "params": {"value": 0.5}}]},
		{"event": "enemy_escaped", "actions": [{"block": "reset_multiplier"}]},
	]
	return def


func test_wave_destroyed_raises_multiplier() -> void:
	var def := _wave_def()
	check(ArcadeFormat.validate_definition(def).is_empty(), "wave definition valid: %s" % ", ".join(ArcadeFormat.validate_definition(def)))
	var sim := _sim_for(def)
	var fired := []
	sim.interpreter.rule_fired.connect(func(e, _i): fired.append(e))
	# Kill both members directly through the sim's destroy path.
	for k in 2:
		sim._spawn_due_enemies()
	sim.distance = 100
	sim._spawn_due_enemies()
	check(sim.enemies.size() == 2, "both wave members spawned (got %d)" % sim.enemies.size())
	for e in sim.enemies:
		e["hp"] = 0
	sim._collide()
	check("wave_destroyed" in fired, "wave_destroyed fired")
	check(is_equal_approx(sim.multiplier, 1.5), "multiplier raised to 1.5 (got %s)" % sim.multiplier)


func test_wave_escape_and_reset() -> void:
	var def := _wave_def()
	var sim := _sim_for(def)
	sim.multiplier = 2.0
	var seen := []
	var guard := 0
	while not sim.is_over() and guard < 60 * 40:
		sim.step({"x": -1.0, "y": 0.0, "fire": false})  # hide at the left edge, never shoot
		for ev in sim.events:
			seen.append(String(ev.type))
		sim.events.clear()
		guard += 1
	check("wave_escaped" in seen and not "wave_destroyed" in seen, "wave escaped, not destroyed")
	check(is_equal_approx(sim.multiplier, 1.0), "escape reset the multiplier (got %s)" % sim.multiplier)


func test_wave_references_checked() -> void:
	var def := _wave_def()
	def["waves"] = []
	var errors := "\n".join(ArcadeFormat.validate_definition(def))
	check(errors.contains("wave that no longer exists"), "dangling enemy and rule wave refs reported")
	def = _wave_def()
	def["rules"].append({"event": "wave_escaped", "condition": {"block": "wave_is", "params": {"wave": "gone"}}, "actions": [{"block": "reset_multiplier"}]})
	errors = "\n".join(ArcadeFormat.validate_definition(def))
	check(errors.contains("Rule 8 names a wave"), "rule names the missing wave: %s" % errors)


func _sim_for(def: Dictionary) -> ShooterSim:
	var compiled := BlockCompiler.new(ShooterBlocks.library()).compile(def["rules"])
	var sim := ShooterSim.new()
	sim.setup(def, compiled.program)
	return sim
