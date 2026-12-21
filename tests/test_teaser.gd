extends RefCounted
## Boss blocks (arcade format 6) and the Comet Crown teaser. run_tests.gd runs
## every test_* method here with its own check() and the scene tree root.

const TEASER := "res://teasers/comet_crown/comet_crown.gwgame"
const BOT := preload("res://tools/balance_bot.gd")

var check: Callable
var root: Node


func run(p_check: Callable, p_root: Node, set_current: Callable) -> void:
	check = p_check
	root = p_root
	for m in get_method_list():
		var name: String = m["name"]
		if name.begins_with("test_"):
			set_current.call(name)
			await call(name)


func _def(rules: Array = []) -> Dictionary:
	var def := ArcadeFormat.default_definition()
	def["rules"] = rules
	return def


func _sim(def: Dictionary) -> ShooterSim:
	var compiled := BlockCompiler.new(ShooterBlocks.library()).compile(def["rules"])
	check.call(compiled.ok(), "rules compile: %s" % ", ".join(compiled.errors))
	var sim := ShooterSim.new()
	sim.setup(def, compiled.program)
	return sim


func _boss(sim: ShooterSim) -> Dictionary:
	for e in sim.enemies:
		if e["boss"]:
			return e
	return {}


func _steps(sim: ShooterSim, ticks: int) -> Array:
	var seen := []
	for t in ticks:
		sim.step({"x": 0.0, "y": 0.0, "fire": false})
		for ev in sim.events:
			seen.append(ev)
		sim.events.clear()
	return seen


# --- Boss blocks -------------------------------------------------------------------

func test_boss_strafes_and_stays() -> void:
	var sim := _sim(_def([{"event": "boss_arrives", "actions": [{"block": "add_score", "params": {"amount": 7}}]}]))
	sim.player_pos = Vector2(10, 300)
	sim.player_lives = 99
	sim._spawn("boss", 120)
	var seen := _steps(sim, 60 * 20)
	var boss := _boss(sim)
	check.call(not boss.is_empty(), "boss still there after 20 s")
	check.call(boss.get("pos", Vector2.ZERO).y > 40 and boss.get("pos", Vector2.ZERO).y < 90, "boss holds the top of the screen")
	check.call(sim.score == 7, "Boss arrives fired once (score %d)" % sim.score)
	var xs := []
	for i in 240:
		sim.step({})
		xs.append(_boss(sim)["pos"].x)
	check.call(xs.max() - xs.min() > 60, "boss sways from side to side")
	check.call(seen.any(func(ev): return ev.type == &"boss_arrives"), "boss_arrives event")


func test_boss_phases_and_attacks() -> void:
	var rules := [
		{"event": "boss_phase", "condition": {"block": "boss_phase_is", "params": {"phase": 2}},
			"actions": [{"block": "set_boss_attack", "params": {"fire": "ring16"}}]},
		{"event": "boss_phase", "condition": {"block": "boss_phase_is", "params": {"phase": 3}},
			"actions": [{"block": "add_score", "params": {"amount": 3}}, {"block": "set_boss_speed", "params": {"percent": 200}}]},
		{"event": "every_second", "condition": {"block": "boss_on_screen"},
			"actions": [{"block": "add_score", "params": {"amount": 1}}]},
	]
	var sim := _sim(_def(rules))
	sim._spawn("boss", 120, 60)
	_steps(sim, 2)
	var boss := _boss(sim)
	var hp: int = boss["max_hp"]
	sim._damage(boss, int(hp * 0.4))
	check.call(boss["phase"] == 2 and boss["fire"] == "ring16", "phase 2 at 60 percent health changes the attack")
	sim._damage(boss, int(hp * 0.4))
	check.call(boss["phase"] == 3 and sim.score == 3, "phase 3 at 20 percent health (score %d)" % sim.score)
	check.call(is_equal_approx(boss["speed"], ShooterBlocks.ENEMY_TYPES["boss"]["speed"] * 2.0), "boss speed doubled")
	_steps(sim, 60)
	check.call(sim.score == 4, "A boss is on screen (score %d)" % sim.score)
	# A big hit straight to phase 3 still sends phase 2 first.
	sim = _sim(_def(rules))
	sim._spawn("boss", 120, 60)
	_steps(sim, 2)
	var events := []
	sim._damage(_boss(sim), int(hp * 0.8))
	for ev in sim.events:
		if ev.type == &"boss_phase":
			events.append(ev.data["phase"])
	check.call(events == [2, 3], "phases in order (%s)" % [events])


func test_boss_fires_and_survives_ramming() -> void:
	var sim := _sim(_def([{"event": "every_second", "actions": [{"block": "boss_fires", "params": {"pattern": "ring8", "speed": 90}}]}]))
	sim._spawn("boss", 120, 60)
	var boss := _boss(sim)
	boss["fire"] = "none"
	_steps(sim, 60)
	check.call(sim.enemy_bullets.size() == 8, "Boss fires a ring of 8 (got %d)" % sim.enemy_bullets.size())
	check.call(sim.enemy_bullets[0]["pos"].distance_to(boss["pos"]) < 10.0, "shots come from the boss")
	sim.enemy_bullets.clear()
	sim.player_pos = boss["pos"]
	var lives := sim.player_lives
	sim._collide()
	check.call(not _boss(sim).is_empty() and sim.player_lives == lives - 1, "ramming hurts the ship, not the boss")


func test_loop_path_completes() -> void:
	var def := _def()
	var w := ShooterBlocks.default_wave("w", "Loopers")
	w.merge({"path": "loop", "speed": 140}, true)
	def["waves"] = [w]
	var sim := _sim(def)
	sim.player_pos = Vector2(10, 300)
	sim._spawn("grunt", 120, -8, "w")
	var seen := _steps(sim, 60 * 20)
	check.call(sim.enemies.is_empty(), "a looping enemy finishes its circle and leaves")
	check.call(seen.any(func(ev): return ev.type == &"enemy_escaped"), "and counts as escaped")


func test_wave_shot_speed() -> void:
	var def := _def()
	var w := ShooterBlocks.default_wave("w", "Fast")
	w.merge({"fire": "down", "shot_speed": 200}, true)
	def["waves"] = [w]
	var sim := _sim(def)
	sim._spawn("grunt", 120, 40, "w")
	_steps(sim, 130)
	check.call(not sim.enemy_bullets.is_empty(), "wave shoots")
	if not sim.enemy_bullets.is_empty():
		check.call(is_equal_approx(sim.enemy_bullets[0]["vel"].y, ShooterSim.ENEMY_BULLET_SPEED * 2.0), "shots fly at 200%")
	w["shot_speed"] = 400
	check.call("\n".join(ArcadeFormat.validate_definition(def)).contains("shot speed"), "shot speed range checked")


func test_v5_designs_upgrade_to_v6() -> void:
	var doc := ArcadeFormat.new_document("Old")
	doc["format_version"] = 5
	doc["definition"]["waves"] = [{"id": "w1", "name": "Row", "path": "default", "fire": "default", "speed": 100, "gap": 0.0, "on_cue": false}]
	var r := ArcadeFormat.prepare(doc)
	check.call(r.ok() and r.was_migrated() and r.from_version == 5, "v5 design upgrades: %s" % ", ".join(r.errors))
	check.call(r.document["definition"]["waves"][0]["shot_speed"] == 100, "old waves keep the normal shot speed")


# --- Comet Crown teaser ------------------------------------------------------------

func _teaser() -> FormatMigrator.Result:
	var errors := PackedStringArray()
	var doc := GamePackage.read_file(TEASER, errors)
	check.call(errors.is_empty(), "teaser package reads: %s" % ", ".join(errors))
	return ArcadeFormat.prepare(doc)


func test_teaser_design_is_valid() -> void:
	var r := _teaser()
	check.call(r.ok(), "teaser design valid: %s" % ", ".join(r.errors))
	if not r.ok():
		return
	check.call(not r.was_migrated(), "teaser saved at the current format")
	var def: Dictionary = r.document["definition"]
	check.call(ArcadeFormat.hints(def).is_empty(), "no editor hints: %s" % ", ".join(ArcadeFormat.hints(def)))
	check.call(def["waves"].size() >= 20, "many waves (%d)" % def["waves"].size())
	check.call(def["enemies"].any(func(e): return e["type"] == "boss"), "has a boss")
	var song: Dictionary = r.document["assets"]["songs"][def["music"]["song"]]
	var sections := SongFormat.section_names(song)
	for s in ["intro", "loop", "warning", "boss", "victory", "defeat"]:
		check.call(s in sections, "song has %s" % s)
	var errors := PackedStringArray()
	var gwsong := SongLibrary.read_file("res://teasers/comet_crown/comet_crown.gwsong", errors)
	check.call(errors.is_empty() and gwsong.get("song_id") == song["song_id"], "comet_crown.gwsong is the game's song")


## A dodging bot that cannot be hit must reach the boss, beat it, and win, with
## no rule errors. Guards against designs that cannot be finished.
func test_teaser_can_be_finished() -> void:
	var r := _teaser()
	if not r.ok():
		return
	var def: Dictionary = r.document["definition"]
	var sim := _sim(def)
	var music := []
	var boss_seen := false
	while not sim.is_over() and sim.tick < 60 * 400:
		sim.player_invulnerable = 2
		sim.step(BOT._controls(sim, 10))
		for ev in sim.events:
			if ev.type == &"music":
				music.append(ev.data.get("section", ev.data.get("op")))
			if ev.type == &"boss_arrives":
				boss_seen = true
		sim.events.clear()
	check.call(sim.outcome == "win", "bot wins (outcome %s at %ds)" % [sim.outcome, sim.tick / 60])
	check.call(boss_seen, "boss arrived")
	check.call(sim.tick < 60 * 300, "finished within 5 minutes (%ds)" % (sim.tick / 60))
	check.call("warning" in music and "victory" in music, "music switches to warning and victory (%s)" % [music])
	check.call(sim.rule_errors.is_empty(), "no rule errors: %s" % ", ".join(sim.rule_errors))


func test_teaser_player_starts_and_restarts() -> void:
	var scene: Node = load("res://teasers/comet_crown/comet_crown.tscn").instantiate()
	root.add_child(scene)
	for i in 4:
		await root.get_tree().process_frame
	check.call(scene.screen == scene.Screen.TITLE, "title screen after loading (%s)" % scene.screen)
	check.call(scene.runtime != null and scene.runtime.music != null, "game and music loaded")
	scene._start()
	check.call(scene.runtime.lifecycle.is_in(GameLifecycle.State.RUNNING), "playing")
	check.call(scene.runtime.music.current_section == "intro", "intro music plays")
	for i in 30:
		scene.runtime.step_once({"x": 0.0, "y": 0.0, "fire": true})
	scene.runtime.pause()
	check.call(scene.screen == scene.Screen.PAUSED, "pause overlay")
	scene.runtime.resume()
	check.call(scene.screen == scene.Screen.PLAYING, "back to playing")
	scene.runtime.sim.player_lives = 0
	scene.runtime.sim._end("lose")
	scene.runtime.step_once({})
	check.call(scene.runtime.lifecycle.is_in(GameLifecycle.State.FINISHED), "finished")
	scene._start()
	check.call(scene.runtime.lifecycle.is_in(GameLifecycle.State.RUNNING) and scene.runtime.sim.tick == 0, "play again starts fresh")
	scene.queue_free()
