extends SceneTree
## Headless test runner:  godot --headless --script res://tests/run_tests.gd
## Exits with code 1 if any test fails. Add names to run only those files:
##   ... run_tests.gd -- test_sounds test_tracker    ("core" is this file's own tests)

var _failures := 0
var _checks := 0
var _current := ""


func _initialize() -> void:
	ArcadeControls.register_actions()
	var only := OS.get_cmdline_user_args()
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
		"test_v3_waves_migrate_to_v4",
		"test_wave_settings_validated",
		"test_powerup_drop_and_collect",
		"test_shield_and_weapon_loss",
		"test_bomb_clears_shots",
		"test_on_cue_wave_sent_by_rule",
		"test_wave_gap_staggers_entry",
		"test_swoop_path_escapes_sideways",
		"test_fire_patterns",
		"test_chance_is_deterministic",
		"test_new_blocks_compile_in_rules",
	]:
		if not only.is_empty() and not "core" in only:
			break
		_current = t
		call(t)
	# The other tests live in their own files. They build editor UI, so they wait
	# for the first frame, when the scene tree is live.
	await process_frame
	for file in ["test_tracker", "test_teaser", "test_rule_editor", "test_midi_import", "test_terrain", "test_sprites", "test_reference_image", "test_hitpoints", "test_sounds", "test_recordings", "test_static_hive", "test_side_scroll", "test_survival", "test_brawler", "test_levels", "test_items", "test_story", "test_npcs", "test_switches", "test_cutscenes", "test_first_steps", "test_help", "test_piano_roll", "test_pinball", "test_pinball_touch", "test_pinball_start", "test_storm_relay", "test_midnight_circuit", "test_off_air", "test_game_export", "test_shared_studios"]:
		if only.is_empty() or file in only:
			await load("res://tests/%s.gd" % file).new().run(check, root, func(n): _current = n)
	print("\n%d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func check(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL [%s] %s" % [_current, what])


func test_all_scripts_compile() -> void:
	for dir in ["res://framework", "res://studios", "res://app", "res://showcase"]:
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
		{"event": "player_hit", "condition": {"block": "weapon_is", "params": {"weapon": "dragon"}}, "actions": [{"block": "win_game"}]},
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
	check(errors.contains("Rule %d names a wave" % def["rules"].size()), "rule names the missing wave: %s" % errors)


# --- Shooter blocks (format v4) -------------------------------------------------

func _run(sim: ShooterSim, ticks: int, controls := {"x": 0.0, "y": 0.0, "fire": false}) -> Array:
	var seen := []
	for t in ticks:
		if sim.is_over():
			break
		sim.step(controls)
		for ev in sim.events:
			seen.append(String(ev.type))
		sim.events.clear()
	return seen


func _blank_def() -> Dictionary:
	var def := ArcadeFormat.default_definition()
	def["rules"] = []
	return def


func test_v3_waves_migrate_to_v4() -> void:
	var doc := ArcadeFormat.new_document("Old")
	doc["format_version"] = 3
	doc["definition"]["player"].erase("weapon")
	doc["definition"]["waves"] = [{"id": "w1", "name": "Row"}]
	doc["definition"]["enemies"] = [{"type": "grunt", "x": 100, "at": 400, "wave": "w1"}]
	var result := ArcadeFormat.prepare(doc)
	check(result.ok(), "v3 design upgrades: %s" % ", ".join(result.errors))
	var w: Dictionary = result.document["definition"]["waves"][0]
	check(w["path"] == "default" and w["fire"] == "default" and w["speed"] == 100 and is_zero_approx(w["gap"]) and w["on_cue"] == false, "wave got default settings: %s" % w)
	check(w["id"] == "w1" and w["name"] == "Row", "wave keeps its id and name")
	check(result.document["definition"]["player"]["weapon"] == "single", "ship starts with a single shot")
	check(result.document["format_version"] == ArcadeFormat.CURRENT_VERSION, "now at the current version")


func test_wave_settings_validated() -> void:
	var def := _blank_def()
	var w := ShooterBlocks.default_wave("w1", "Row")
	w.merge({"path": "teleport", "fire": "laser", "speed": 1000, "gap": -1}, true)
	def["waves"] = [w]
	def["player"]["weapon"] = "railgun"
	var errors := "\n".join(ArcadeFormat.validate_definition(def))
	for bit in ["unknown movement path", "unknown shot pattern", "speed must be", "gap must be", "starting weapon"]:
		check(errors.contains(bit), "reports %s" % bit)
	def = _blank_def()
	var cued := ShooterBlocks.default_wave("w1", "Late")
	cued["on_cue"] = true
	def["waves"] = [cued]
	check(ArcadeFormat.validate_definition(def).is_empty(), "an unsent on-cue wave is not an error")
	check(" ".join(ArcadeFormat.hints(def)).contains("no rule uses"), "but it is a hint")
	def["rules"] = [{"event": "game_start", "actions": [{"block": "send_wave", "params": {"wave": "w1"}}]}]
	check(ArcadeFormat.hints(def).is_empty(), "no hint once a rule sends it")
	def["rules"][0]["actions"][0]["params"]["wave"] = "gone"
	check("\n".join(ArcadeFormat.validate_definition(def)).contains("names a wave"), "send_wave to a missing wave is reported")


func test_powerup_drop_and_collect() -> void:
	var def := _blank_def()
	def["rules"] = [
		{"event": "enemy_destroyed", "actions": [{"block": "drop_powerup", "params": {"kind": "spread"}}]},
		{"event": "powerup_collected", "condition": {"block": "powerup_is", "params": {"kind": "spread"}},
			"actions": [{"block": "add_score", "params": {"amount": 7}}]},
	]
	var sim := _sim_for(def)
	sim._spawn("grunt", sim.player_pos.x, sim.player_pos.y - 4)
	sim.enemies[0]["hp"] = 0
	sim.player_invulnerable = 999
	sim._collide()
	check(sim.pickups.size() == 1 and sim.pickups[0]["kind"] == "spread", "enemy dropped a spread power-up")
	var seen := _run(sim, 2)
	check("powerup_collected" in seen, "flying over it collects it")
	check(sim.weapon == "spread" and sim.score == 7, "weapon is spread and the rule scored (score %d)" % sim.score)
	sim.player_bullets.clear()
	sim._fire_timer = 0
	sim.step({"fire": true})
	check(sim.player_bullets.size() == 3, "spread shot fires three bullets (got %d)" % sim.player_bullets.size())
	sim.weapon = "double"
	sim.player_bullets.clear()
	sim._fire_player_weapon()
	check(sim.player_bullets.size() == 2, "double shot fires two")


func test_shield_and_weapon_loss() -> void:
	var sim := _sim_for(_blank_def())
	sim._apply_powerup("rapid")
	sim._apply_powerup("shield")
	var lives := sim.player_lives
	sim._hit_player()
	check(sim.player_lives == lives and not sim.shield, "shield takes the hit")
	check(sim.weapon == "rapid", "weapon kept while the shield absorbed the hit")
	sim._hit_player()
	check(sim.player_lives == lives - 1 and sim.weapon == "single", "next hit costs a life and the weapon")
	sim._apply_powerup("life")
	check(sim.player_lives == lives, "extra life")


func test_bomb_clears_shots() -> void:
	var sim := _sim_for(_blank_def())
	sim._spawn("tank", 120, 60)
	sim._spawn("grunt", 60, 60)
	sim._fire_pattern("ring16", Vector2(120, 100), 50)
	check(sim.enemy_bullets.size() == 16, "ring16 fired 16 shots")
	sim._apply_powerup("bomb")
	sim._collide()
	check(sim.enemy_bullets.is_empty(), "bomb cleared the shots")
	check(sim.enemies.size() == 1 and sim.enemies[0]["hp"] == 2, "grunt destroyed, tank damaged by 3")


func test_on_cue_wave_sent_by_rule() -> void:
	var def := _blank_def()
	def["field"]["level_length"] = 400
	def["field"]["scroll_speed"] = 200
	var w := ShooterBlocks.default_wave("w1", "Late")
	w["on_cue"] = true
	def["waves"] = [w]
	def["enemies"] = [
		{"type": "grunt", "x": 80, "at": 350, "wave": "w1"},
		{"type": "grunt", "x": 160, "at": 380, "wave": "w1"},
	]
	def["rules"] = [{"event": "every_second", "condition": {"block": "var_compare", "params": {"var": "sent", "op": "==", "value": 0}},
		"actions": [{"block": "send_wave", "params": {"wave": "w1"}}, {"block": "set_var", "params": {"var": "sent", "value": 1}}]}]
	check(ArcadeFormat.validate_definition(def).is_empty(), "valid: %s" % ", ".join(ArcadeFormat.validate_definition(def)))
	var sim := _sim_for(def)
	_run(sim, 59)
	check(sim.enemies.is_empty(), "cued wave waits even though the scroll passed it")
	_run(sim, 1)
	check(sim.enemies.size() == 2, "rule sent the wave (got %d)" % sim.enemies.size())
	if sim.enemies.size() == 2:
		var dy: float = sim.enemies[0]["pos"].y - sim.enemies[1]["pos"].y
		check(is_equal_approx(dy, 30.0), "formation kept (dy %s)" % dy)
	# An unsent cued wave does not block the level from finishing.
	def["rules"] = []
	sim = _sim_for(def)
	var seen := _run(sim, 60 * 10)
	check("level_complete" in seen and sim.outcome == "win", "level completes without the unsent wave")


func test_wave_gap_staggers_entry() -> void:
	var def := _blank_def()
	var w := ShooterBlocks.default_wave("w1", "Line")
	w["gap"] = 0.5
	def["waves"] = [w]
	for i in 3:
		def["enemies"].append({"type": "grunt", "x": 60 + i * 40, "at": 330, "wave": "w1"})
	var sim := _sim_for(def)
	var counts := []
	for t in 100:
		sim.step({})
		sim.events.clear()
		counts.append(sim.enemies.size())
	var first: int = counts.find(1)
	check(first >= 0 and counts.find(2) == first + 30 and counts.find(3) == first + 60, "enemies enter 30 ticks apart: first %d, %d, %d" % [first, counts.find(2), counts.find(3)])


func test_swoop_path_escapes_sideways() -> void:
	var def := _blank_def()
	var w := ShooterBlocks.default_wave("w1", "Swoop")
	w.merge({"path": "swoop_left", "speed": 200}, true)
	def["waves"] = [w]
	def["enemies"] = [{"type": "grunt", "x": 120, "at": 330, "wave": "w1"}]
	var sim := _sim_for(def)
	var min_x := 999.0
	var seen := []
	for t in 60 * 8:
		sim.step({"x": 1.0, "y": 1.0})
		for e in sim.enemies:
			min_x = minf(min_x, e["pos"].x)
		for ev in sim.events:
			seen.append(String(ev.type))
		sim.events.clear()
		if "wave_escaped" in seen:
			break
	check(min_x < 0.0, "swooper left the screen on the left (min x %s)" % min_x)
	check("enemy_escaped" in seen and "wave_escaped" in seen, "and counts as escaped")
	var hover := ShooterBlocks.default_wave("h", "Hover")
	hover["path"] = "hover"
	def["waves"] = [hover]
	def["enemies"] = [{"type": "grunt", "x": 120, "at": 330, "wave": "h"}]
	sim = _sim_for(def)
	_run(sim, 200)
	var y1: float = sim.enemies[0]["pos"].y
	_run(sim, 60)
	check(is_equal_approx(sim.enemies[0]["pos"].y, y1), "hover holds still")


func test_fire_patterns() -> void:
	var sim := _sim_for(_blank_def())
	var expect := {"aimed": 1, "down": 1, "spread3": 3, "spread5": 5, "ring8": 8, "ring16": 16, "spiral": 2}
	for pattern in expect:
		sim.enemy_bullets.clear()
		sim._fire_pattern(pattern, Vector2(120, 40), 100)
		check(sim.enemy_bullets.size() == expect[pattern], "%s fires %d" % [pattern, expect[pattern]])
	sim.enemy_bullets.clear()
	sim._fire_pattern("down", Vector2(120, 40), 100)
	check(sim.enemy_bullets[0]["vel"].is_equal_approx(Vector2(0, 100)), "down goes straight down")
	# A wave can make a non-shooting type shoot.
	var def := _blank_def()
	var w := ShooterBlocks.default_wave("w1", "Gunners")
	w["fire"] = "spread3"
	def["waves"] = [w]
	sim = _sim_for(def)
	sim._spawn("grunt", 120, 40, "w1")
	_run(sim, 130)
	check(not sim.enemy_bullets.is_empty(), "grunts in a spread3 wave shoot")
	w["fire"] = "none"
	sim = _sim_for(def)
	sim._spawn("tank", 120, 40, "w1")
	_run(sim, 130)
	check(sim.enemy_bullets.is_empty(), "tanks in a no-shots wave hold fire")


func test_chance_is_deterministic() -> void:
	var def := _blank_def()
	def["rules"] = [{"event": "every_second", "condition": {"block": "chance", "params": {"percent": 50}},
		"actions": [{"block": "add_score", "params": {"amount": 1}}]}]
	var a := _sim_for(def)
	var b := _sim_for(def)
	_run(a, 60 * 20)
	_run(b, 60 * 20)
	check(a.score == b.score and a.score > 0 and a.score < 20, "same seed, same luck (score %d)" % a.score)


func test_new_blocks_compile_in_rules() -> void:
	var def: Dictionary = ArcadeFormat.new_document()["definition"]
	def["waves"] = [ShooterBlocks.default_wave("w1", "Row")]
	def["rules"] = [
		{"event": "game_start", "actions": [
			{"block": "give_powerup", "params": {"kind": "shield"}},
			{"block": "set_weapon", "params": {"weapon": "rapid"}},
			{"block": "set_scroll_speed", "params": {"speed": 60}},
			{"block": "fire_bullets", "params": {"pattern": "spread5", "speed": 120}},
			{"block": "clear_bullets"},
			{"block": "send_wave", "params": {"wave": "w1"}},
		]},
		{"event": "player_hit", "condition": {"block": "weapon_is", "params": {"weapon": "single"}},
			"actions": [{"block": "drop_powerup", "params": {"kind": "bomb"}}]},
	]
	check(ArcadeFormat.validate_definition(def).is_empty(), "all new blocks valid: %s" % ", ".join(ArcadeFormat.validate_definition(def)))
	var sim := _sim_for(def)
	check(sim.shield and sim.weapon == "rapid" and is_equal_approx(sim.scroll_speed, 60.0) and sim.enemy_bullets.is_empty(), "game_start actions ran")
	check(sim.rule_errors.is_empty(), "no runtime errors: %s" % ", ".join(sim.rule_errors))
	var lib := ShooterBlocks.library()
	check(not lib.condition_fits("powerup_is", "enemy_destroyed") and lib.condition_fits("powerup_is", "powerup_collected"), "power-up condition only under power-up events")
	check(lib.condition_fits("chance", "every_second"), "chance fits anywhere")


func _sim_for(def: Dictionary) -> ShooterSim:
	var compiled := BlockCompiler.new(ShooterBlocks.library()).compile(def["rules"])
	var sim := ShooterSim.new()
	sim.setup(def, compiled.program)
	return sim
