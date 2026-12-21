extends RefCounted
## Enemy hitpoints and healing (arcade format 10). run_tests.gd runs every
## test_* method here with its own check() and the scene tree root.

const STILL := {"x": 0.0, "y": 0.0, "fire": false}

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


func _heal_rule(who: String, to: String, amount: int, cooldown: int, more: Array = []) -> Dictionary:
	return {"event": "enemy_second", "condition": {"block": "all", "children": [
		{"block": "enemy_type_is", "params": {"type": who}}, {"block": "cooldown", "params": {"seconds": cooldown}}] + more},
		"actions": [{"block": "add_hitpoints", "params": {"to": to, "amount": amount}}]}


func _sim(rules: Array, hp: Dictionary = {}, waves: Array = []) -> ShooterSim:
	var def := ArcadeFormat.default_definition()
	def["rules"] = rules
	def["enemy_hp"] = hp
	def["waves"] = waves
	var errors := ArcadeFormat.validate_definition(def)
	check.call(errors.is_empty(), "test level is valid: %s" % ", ".join(errors))
	var sim := ShooterSim.new()
	sim.setup(def, BlockCompiler.new(ShooterBlocks.library()).compile(def["rules"]).program)
	sim.player_pos = Vector2(8, 312)
	sim.player_lives = 99
	return sim


## Adds an enemy that stays in place on screen.
func _put(sim: ShooterSim, type: String, pos: Vector2, hp: int, wave := "") -> Dictionary:
	sim._spawn(type, pos.x, pos.y, wave)
	var e: Dictionary = sim.enemies.back()
	e["speed"] = 0.0
	e["path"] = "straight"
	e["fire"] = "none"
	e["hp"] = hp
	return e


func _seconds(sim: ShooterSim, seconds: int) -> void:
	for t in 60 * seconds:
		sim.step(STILL)


func test_v9_design_migrates() -> void:
	var doc := ArcadeFormat.new_document("Old")
	doc["format_version"] = 9
	doc["definition"].erase("enemy_hp")
	var r := ArcadeFormat.prepare(doc)
	check.call(r.ok() and r.document["definition"]["enemy_hp"] == {}, "v9 design upgrades: %s" % ", ".join(r.errors))


func test_hitpoints_per_type() -> void:
	var sim := _sim([], {"grunt": 4})
	var grunt := _put(sim, "grunt", Vector2(120, 100), 4)
	check.call(grunt["max_hp"] == 4, "a type's hitpoints can be set")
	for shot in 4:
		check.call(sim.enemies.size() == 1, "it stands before shot %d" % (shot + 1))
		sim.player_bullets.append({"pos": grunt["pos"], "vel": Vector2.ZERO})
		sim.step(STILL)
	check.call(sim.enemies.is_empty(), "and is gone after four")
	check.call(ShooterBlocks.ENEMY_TYPES["grunt"]["hp"] == 1, "other games keep the normal hitpoints")
	for bad in [[{"grunt": 0}, "between 1 and"], [{"grunt": 5000}, "between 1 and"], [{"dragon": 3}, "does not exist"], [[], "are broken"], [{"grunt": "x"}, "between 1 and"]]:
		var def := ArcadeFormat.default_definition()
		def["enemy_hp"] = bad[0]
		var errors := "\n".join(ArcadeFormat.validate_definition(def))
		check.call(errors.contains(bad[1]), "%s is refused: %s" % [bad[0], errors])


func test_boss_heals_itself_on_cooldown() -> void:
	var sim := _sim([_heal_rule("boss", "this", 10, 3)])
	var boss := _put(sim, "boss", Vector2(120, 60), 120)
	sim._damage(boss, 90)
	check.call(boss["phase"] == 3, "the boss is in phase 3")
	_seconds(sim, 2)
	check.call(boss["hp"] == 30, "no healing before the cooldown is over")
	_seconds(sim, 1)
	check.call(boss["hp"] == 40, "then it heals (%d)" % boss["hp"])
	_seconds(sim, 27)
	check.call(boss["hp"] == 120 and boss["phase"] == 3, "never above its full health, and it stays in its phase (%d)" % boss["hp"])


func test_healer_heals_others_nearby() -> void:
	var sim := _sim([_heal_rule("diver", "near", 2, 1)])
	var healer := _put(sim, "diver", Vector2(120, 100), 1)
	healer["max_hp"] = 9
	var near := _put(sim, "tank", Vector2(150, 100), 1)
	var far := _put(sim, "tank", Vector2(220, 200), 1)
	_seconds(sim, 1)
	check.call(near["hp"] == 3 and far["hp"] == 1 and healer["hp"] == 1, "only others close by are healed (%d, %d, %d)" % [near["hp"], far["hp"], healer["hp"]])
	sim._damage(healer, 1)
	_seconds(sim, 2)
	check.call(near["hp"] == 3, "and nobody once the healer is gone")


func test_wave_all_and_boss_targets() -> void:
	for case in [["wave", [2, 2, 1, 50]], ["all", [2, 2, 2, 51]], ["bosses", [1, 1, 1, 51]]]:
		var sim := _sim([_heal_rule("tank", case[0], 1, 1)], {}, [ShooterBlocks.default_wave("w1", "Guards")])
		var all := [_put(sim, "tank", Vector2(60, 100), 1, "w1"), _put(sim, "zigzag", Vector2(200, 200), 1, "w1"),
			_put(sim, "zigzag", Vector2(100, 200), 1), _put(sim, "boss", Vector2(120, 60), 50)]
		_seconds(sim, 1)
		check.call(all.map(func(e): return e["hp"]) == case[1], "\"%s\" heals the right enemies: %s" % [case[0], all.map(func(e): return e["hp"])])


func test_heal_when_health_is_low() -> void:
	var sim := _sim([_heal_rule("tank", "this", 1, 1, [{"block": "enemy_health", "params": {"percent": 40}}])])
	var tank := _put(sim, "tank", Vector2(120, 100), 1)
	_seconds(sim, 5)
	check.call(tank["hp"] == 3, "it heals while at 40%% or less (%d)" % tank["hp"])


func test_cooldowns_run_per_enemy() -> void:
	var sim := _sim([_heal_rule("tank", "this", 1, 2)])
	var first := _put(sim, "tank", Vector2(60, 100), 1)
	_seconds(sim, 1)
	var second := _put(sim, "tank", Vector2(180, 100), 1)
	_seconds(sim, 1)
	check.call(first["hp"] == 2 and second["hp"] == 1, "each enemy counts from when it appears")


func test_heal_target_hint() -> void:
	var def := ArcadeFormat.default_definition()
	def["rules"] = [{"event": "every_second", "actions": [{"block": "add_hitpoints", "params": {"to": "this", "amount": 1}}]}]
	check.call(ArcadeFormat.validate_definition(def).is_empty() and "\n".join(ArcadeFormat.hints(def)).contains("Rule 1 adds hitpoints"), "healing \"this enemy\" without one is a hint")
	def["rules"][0]["actions"][0]["params"]["to"] = "all"
	check.call(ArcadeFormat.hints(def).is_empty(), "healing all enemies is fine")


func test_editor_sets_hitpoints_and_adds_healing() -> void:
	var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
	root.add_child(editor)
	await root.get_tree().process_frame
	var def: Dictionary = editor.document["definition"]
	var spin: SpinBox = editor._hitpoints_grid.get_child(1)
	spin.value = 6
	check.call(def["enemy_hp"] == {"grunt": 6} and editor.dirty, "the number is stored: %s" % def["enemy_hp"])
	spin.value = 1
	check.call(def["enemy_hp"] == {}, "the normal number is not")
	editor._add_healing_rule()
	check.call(editor._validate().is_empty() and ArcadeFormat.hints(def).is_empty(), "the healing rule is valid: %s" % ", ".join(editor._validate()))
	check.call(def["rules"].back()["condition"]["children"][0]["params"]["type"] == "boss", "it starts with the boss")
	var sprite := StarterSprite.build()
	var id: String = editor._sprite_panel.add_role(sprite, "enemy", "tank")
	check.call(editor._hitpoints_grid.get_child_count() == 12, "own types are listed too")
	editor._set_hitpoints(id, 20)
	editor._add_healing_rule()
	check.call(def["rules"].back()["condition"]["children"][0]["params"]["type"] == id and editor._validate().is_empty(), "with own types, the newest is the healer")
	def["rules"].pop_back()
	editor._sprite_panel.remove_type("enemy_types", id)
	check.call(def["enemy_hp"] == {} and editor._validate().is_empty(), "a removed type takes its hitpoints along: %s" % ", ".join(editor._validate()))
	editor.queue_free()
	await root.get_tree().process_frame
