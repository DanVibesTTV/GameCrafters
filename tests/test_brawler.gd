extends RefCounted
## Tests for beat 'em ups (arcade format v15): the format, moves and combos,
## enemies, waves per segment, items, rules, the runtime and the editor.

var _check: Callable


func run(check: Callable, root: Node, name_test: Callable) -> void:
	_check = check
	for t in ["test_new_stage_is_valid", "test_old_games_upgrade_unchanged", "test_broken_stages_are_refused", "test_rules_name_segments",
			"test_blocks_fit_the_genre", "test_combo_chains_only_on_hits", "test_uppercut_throws_enemies_into_others", "test_tough_enemies_do_not_stagger",
			"test_only_the_same_line_is_hit", "test_jump_kick_and_jumping_over_bottles", "test_special_attacks", "test_grabs_and_throws", "test_props_and_items",
			"test_getting_hit_and_losing_lives", "test_enemy_attacks", "test_waves_and_segments", "test_walking_to_the_next_part", "test_on_cue_waves_and_spawns",
			"test_boss_phases", "test_streaks", "test_same_controls_same_game", "test_starter_stage_can_be_won", "test_editing_segments",
			"test_every_picture_can_be_drawn", "test_own_sprites_as_fighters"]:
		name_test.call(t)
		call(t)
	name_test.call("test_runtime_plays_a_stage")
	await _test_runtime(root)
	name_test.call("test_editor")
	await _test_editor(root)


static func _definition(changes := {}) -> Dictionary:
	var def := BrawlerFormat.default_definition()
	def["segments"][0]["length"] = 320
	def["waves"] = []
	def.merge(changes, true)
	return def


static func _sim(def: Dictionary) -> BrawlerSim:
	var sim := BrawlerSim.new()
	sim.setup(def, BlockCompiler.new(BrawlerBlocks.library()).compile(def["rules"]).program)
	return sim


## A sim whose fight never ends by itself, with these enemies: [type, x, y].
static func _arena(list: Array, changes := {}) -> BrawlerSim:
	var sim := _sim(_definition(changes))
	sim._begun[0] = true
	sim.fighting = true
	sim._wave_tick = 1 << 40  # the stage waits
	sim._order = ["none"]
	for one in list:
		sim._to_come.append({"tick": 0, "type": one[0], "wave": "", "side": "right"})
	sim._bring_in_enemies()
	for i in list.size():
		sim.enemies[i].merge({"pos": Vector2(list[i][1], list[i][2]), "arrived": true, "rest": 1 << 40, "path": "ambush"}, true)
	return sim


static func _wait(sim: BrawlerSim, ticks: int, controls := {}) -> Array:
	var seen := []
	for i in ticks:
		sim.step(controls)
		seen.append_array(sim.events)
		sim.events.clear()
	return seen


## Presses a button for one tick and waits.
static func _press(sim: BrawlerSim, button: String, wait: int, others := {}) -> Array:
	var c := {button: true}
	c.merge(others)
	var seen := _wait(sim, 1, c)
	seen.append_array(_wait(sim, wait))
	return seen


static func _count(events: Array, type: StringName) -> int:
	return events.filter(func(e): return e.type == type).size()


static func _moves(events: Array) -> Array:
	return events.filter(func(e): return e.type == &"player_swings").map(func(e): return e.data["move"])


# --- Format -------------------------------------------------------------------------

func test_new_stage_is_valid() -> void:
	var doc := ArcadeFormat.new_document("Fists", ScrollFrame.WALK)
	_check.call(doc["manifest"]["genre"] == "arcade.brawler", "a walking game is a beat 'em up")
	_check.call(ArcadeFormat.prepare(doc).ok(), "a new beat 'em up is valid: %s" % ArcadeFormat.prepare(doc).errors)
	StarterStage.fill(doc["definition"])
	SoundPanel.apply_default(doc)
	MusicPanel.apply_default(doc)
	var result := ArcadeFormat.prepare(doc)
	_check.call(result.ok(), "the starter stage is valid: %s" % result.errors)
	var errors := PackedStringArray()
	var again := ArcadeFormat.prepare(GamePackage.from_bytes(GamePackage.to_bytes(doc), errors))
	_check.call(errors.is_empty() and again.ok(), "it survives saving and opening: %s %s" % [errors, again.errors])
	_check.call(again.document["definition"]["segments"].size() == 4 and again.document["definition"]["props"].size() == 13, "nothing is lost on the way")
	_check.call(not ArcadeFormat.hints(_definition()).is_empty(), "a stage without waves gets a hint")


func test_old_games_upgrade_unchanged() -> void:
	for scroll in [ScrollFrame.UP, ScrollFrame.RIGHT, ScrollFrame.NONE]:
		var doc := ArcadeFormat.new_document("Old", scroll)
		doc["format_version"] = 14
		var result := ArcadeFormat.prepare(doc)
		_check.call(result.ok() and result.from_version == 14, "a v14 game opens (%s)" % scroll)
		_check.call(result.document["definition"] == doc["definition"], "and is unchanged (%s)" % scroll)


func test_broken_stages_are_refused() -> void:
	var broken := {
		"no segments": func(d): d["segments"] = [],
		"a segment that is too short": func(d): d["segments"][0]["length"] = 100,
		"an unknown look": func(d): d["segments"][0]["look"] = "moon",
		"two segments with one id": func(d): d["segments"].append(d["segments"][0].duplicate()),
		"a wave of a missing segment": func(d): d["waves"][0]["segment"] = "gone",
		"a wave without enemies": func(d): d["waves"][0]["groups"] = [],
		"a wave of unknown enemies": func(d): d["waves"][0]["groups"][0]["type"] = "grunt",
		"a wave from above": func(d): d["waves"][0]["spawn"] = "top",
		"a wave with a broken speed": func(d): d["waves"][0]["speed"] = "fast",
		"an empty combo": func(d): d["player"]["combo"] = [],
		"an unknown move": func(d): d["player"]["combo"] = ["pipe"],
		"a combo that is too long": func(d): d["player"]["combo"] = ["jab", "jab", "jab", "jab", "jab", "jab", "jab"],
		"an unknown special": func(d): d["player"]["special"] = "fireball",
		"no health": func(d): d["player"]["health"] = 0,
		"a start outside the floor": func(d): d["player"]["y"] = 20,
		"an unknown prop": func(d): d["props"] = [{"type": "car", "x": 50, "y": 200, "holds": ""}],
		"a prop with an unknown item": func(d): d["props"] = [{"type": "crate", "x": 50, "y": 200, "holds": "bomb"}],
		"a prop beyond the stage": func(d): d["props"] = [{"type": "crate", "x": 5000, "y": 200, "holds": ""}],
		"placed enemies": func(d): d["enemies"] = [{"type": "thug", "x": 10, "at": 10}],
		"a combo that is no list": func(d): d["player"]["combo"] = "jab",
		"waves that are no list": func(d): d["waves"] = {},
		"a segment that is no segment": func(d): d["segments"] = [3],
	}
	for what in broken:
		var doc := ArcadeFormat.new_document("Broken", ScrollFrame.WALK)
		broken[what].call(doc["definition"])
		_check.call(not ArcadeFormat.prepare(doc).ok(), "%s is refused" % what)
	var doc := ArcadeFormat.new_document("Mixed", ScrollFrame.WALK)
	doc["manifest"]["genre"] = "arcade.shooter"
	_check.call(not ArcadeFormat.prepare(doc).ok(), "the genre has to match")


func test_rules_name_segments() -> void:
	var doc := ArcadeFormat.new_document("Rules", ScrollFrame.WALK)
	var rule := {"event": "segment_cleared", "condition": {"block": "segment_is", "params": {"segment": "segment-1"}}, "actions": [{"block": "add_score", "params": {"amount": 5}}]}
	doc["definition"]["rules"].append(rule)
	_check.call(ArcadeFormat.prepare(doc).ok(), "a rule can name a segment: %s" % ArcadeFormat.prepare(doc).errors)
	rule["condition"]["params"]["segment"] = "gone"
	_check.call(not ArcadeFormat.prepare(doc).ok(), "but not one that is gone")
	rule.erase("condition")
	rule["actions"] = [{"block": "set_weapon", "params": {"weapon": "double"}}]
	_check.call(not ArcadeFormat.prepare(doc).ok(), "a fighter has no ship weapon")


func test_blocks_fit_the_genre() -> void:
	var lib := ShooterBlocks.library_for(_definition())
	_check.call(lib == BrawlerBlocks.library(), "a beat 'em up gets its own blocks")
	_check.call(not ShooterBlocks.library().events.has("combo_ended"), "shooters do not get them")
	_check.call(ShooterBlocks.library().actions["drop_powerup"]["params"]["kind"]["values"] == ShooterBlocks.POWERUPS, "shooters keep their power-ups")
	for kind in ["events", "conditions", "actions"]:
		for id in lib.get(kind):
			_check.call(lib.get(kind)[id]["label"] != "", "%s has a label" % id)
	var sim := _sim(_definition())
	var shared := BlockLibrary.new("test")  # blocks the interpreter runs itself
	for id in lib.conditions:
		if shared.conditions.has(id):
			continue
		_check.call(sim._queries().has(id), "the condition %s works in the game" % id)
	for id in lib.actions:
		if shared.actions.has(id):
			continue
		_check.call(sim._actions().has(id), "the action %s works in the game" % id)
	for moment in BrawlerBlocks.DEFAULT_SOUNDS:
		_check.call(BrawlerBlocks.SOUND_MOMENTS.has(moment) and not SoundLibrary.find(BrawlerBlocks.DEFAULT_SOUNDS[moment]).is_empty(), "the sound of %s exists" % moment)


# --- Fighting -----------------------------------------------------------------------

func test_combo_chains_only_on_hits() -> void:
	var sim := _arena([["boss", 84, 190]])
	var seen := []
	for i in 6:
		seen.append_array(_press(sim, "fire", 14))
	_check.call(_moves(seen).slice(0, 5) == ["jab", "jab", "hook", "uppercut", "jab"], "hits lead through the combo and back to its start: %s" % [_moves(seen)])
	sim = _arena([])
	seen = []
	for i in 3:
		seen.append_array(_press(sim, "fire", 14))
	_check.call(_moves(seen) == ["jab", "jab", "jab"], "a miss starts the combo again")
	sim = _arena([["boss", 84, 190]], {"player": _player({"combo": ["kick", "sweep"]})})
	seen = _press(sim, "fire", 24)
	seen.append_array(_press(sim, "fire", 24))
	_check.call(_moves(seen) == ["kick", "sweep"], "the game's own combo is used")
	sim = _arena([["boss", 84, 190]])
	seen = _wait(sim, 60, {"fire": true})
	_check.call(_moves(seen).size() == 1, "holding the button is one press")


static func _player(changes: Dictionary) -> Dictionary:
	var p: Dictionary = BrawlerFormat.default_definition()["player"]
	p.merge(changes, true)
	return p


func test_uppercut_throws_enemies_into_others() -> void:
	var sim := _arena([["brute", 82, 190], ["thug", 120, 192]], {"player": _player({"combo": ["uppercut"]})})
	_press(sim, "fire", 12)
	_check.call(sim.enemies[0]["state"] == "fall" and sim.enemies[0]["z"] > 0.0, "an uppercut sends the enemy flying")
	_check.call(sim.enemies[0]["hp"] == 50, "and takes its damage")
	_wait(sim, 30)
	_check.call(sim.enemies[1]["hp"] < 24, "who flies hurts the ones in the way")
	_wait(sim, 120)
	_check.call(sim.enemies[0]["state"] == "walk" and sim.enemies[0]["z"] == 0.0, "the enemy lands and gets up")


func test_tough_enemies_do_not_stagger() -> void:
	var sim := _arena([["brute", 82, 190]])
	_press(sim, "fire", 6)
	_check.call(sim.enemies[0]["hp"] == 56 and sim.enemies[0]["state"] == "walk", "a jab does not stop a brute")
	sim = _arena([["thug", 82, 190]])
	_press(sim, "fire", 6)
	_check.call(sim.enemies[0]["state"] == "hurt", "but it staggers a thug")


func test_only_the_same_line_is_hit() -> void:
	var sim := _arena([["thug", 82, 210], ["thug", 40, 190], ["thug", 82, 194]])
	_press(sim, "fire", 6)
	_check.call(sim.enemies.map(func(e): return e["hp"]) == [24, 24, 20], "only the enemy in front and on the same line is hit")
	sim = _arena([["thug", 40, 190]])
	_press(sim, "fire", 6, {"x": -1.0})
	_check.call(sim.enemies[0]["hp"] == 20, "pressing a direction turns the fighter first")


func test_jump_kick_and_jumping_over_bottles() -> void:
	var sim := _arena([["thug", 86, 190]])
	_press(sim, "jump", 4, {"x": 1.0})
	_check.call(sim.player_state == "air" and sim.player_z > 0.0, "the fighter jumps")
	var seen := _press(sim, "fire", 30, {"x": 1.0})
	_check.call(_moves(seen) == ["jump_kick"] and sim.enemies[0]["hp"] == 16, "a jump kick hits once")
	_wait(sim, 20)
	_check.call(sim.player_z == 0.0 and sim.player_state == "free", "and the fighter lands")
	for jumps in [false, true]:
		sim = _arena([])
		sim.enemy_bullets.append({"pos": Vector2(100, 190), "z": 24.0, "vel": Vector2(-2.4, 0), "damage": 7})
		_press(sim, "jump" if jumps else "none", 30)
		_check.call(sim.player_health == (100 if jumps else 93), "a bottle hits, but not who jumps over it (%s)" % jumps)


func test_special_attacks() -> void:
	var sim := _arena([["thug", 82, 190], ["thug", 40, 190], ["thug", 200, 190]])
	_press(sim, "special", 16)
	_check.call(sim.enemies.map(func(e): return e["hp"]) == [10, 10, 24], "a spin attack hits everyone around")
	_check.call(sim.player_health == 100 - BrawlerBlocks.SPECIAL_COST, "it costs health once")
	sim = _arena([])
	_press(sim, "special", 40)
	_check.call(sim.player_health == 100, "but nothing when it misses")
	sim = _arena([["thug", 120, 190], ["thug", 170, 190]], {"player": _player({"special": "shockwave"})})
	_press(sim, "special", 80)
	_check.call(sim.enemies.all(func(e): return e["hp"] == 14), "a shockwave runs through everyone")
	sim = _arena([], {"player": _player({"special": "none"})})
	_check.call(_moves(_press(sim, "special", 20)).is_empty(), "a fighter can do without one")


## Walks to the right until the fighter holds someone.
static func _grab(sim: BrawlerSim) -> Array:
	return _wait(sim, 20, {"x": 1.0})


func test_grabs_and_throws() -> void:
	var sim := _arena([["thug", 90, 190]])
	var seen := _grab(sim)
	_check.call(sim.player_state == "hold" and sim.enemies[0]["state"] == "held" and _count(seen, &"player_grabs") == 1, "walking into an enemy grabs it")
	seen = _press(sim, "fire", 24)
	_check.call(_moves(seen) == ["hold_knee"] and sim.enemies[0]["hp"] == 19 and sim.player_state == "hold", "a knee hurts it and keeps the hold")
	_press(sim, "fire", 24)
	seen = _press(sim, "fire", 90)
	_check.call(_moves(seen) == ["toss"] and _count(seen, &"player_throws") == 1 and sim.enemies[0]["hp"] == 4, "after two knees it is thrown (%d)" % sim.enemies[0]["hp"])
	_check.call(sim.enemies[0]["pos"].x > 150.0 and sim.held.is_empty() and sim.player_state == "free", "it lands further on")

	sim = _arena([["thug", 90, 190], ["thug", 20, 190], ["thug", 24, 215]])
	_grab(sim)
	sim.enemies[1]["pos"] = Vector2(30, 190)  # they walked around meanwhile
	sim.enemies[2]["pos"] = Vector2(30, 215)
	seen = _press(sim, "fire", 60, {"x": -1.0})
	_check.call(_count(seen, &"player_throws") == 1 and sim.enemies[0]["pos"].x < sim.player_pos.x and sim.enemies[0]["hp"] == 14, "a throw can go backwards over the head")
	_check.call(sim.enemies[1]["hp"] == 24 - BrawlerSim.TOSS_DAMAGE and sim.enemies[2]["hp"] == 24, "it takes down who stands in the way, on the same line")

	sim = _arena([["brute", 90, 190], ["boss", 90, 190]])
	_grab(sim)
	_check.call(sim.held.is_empty(), "brutes on their feet and bosses cannot be grabbed")
	sim = _arena([["brute", 86, 190]])
	sim._set_enemy(sim.enemies[0], "hurt")
	_grab(sim)
	_check.call(sim.player_state == "hold", "a staggering brute can be")
	sim = _arena([["thug", 90, 190]], {"player": _player({"grab": false})})
	_grab(sim)
	_check.call(sim.held.is_empty(), "a game can do without grabs")

	sim = _arena([["thug", 90, 190]])
	_grab(sim)
	_wait(sim, BrawlerSim.HOLD_TICKS + 5)
	_check.call(sim.held.is_empty() and sim.enemies[0]["state"] != "held" and sim.player_state == "free", "an enemy breaks free after a while")
	sim = _arena([["thug", 90, 190]])
	_grab(sim)
	sim._hurt_player(5, -1.0, false)
	_check.call(sim.held.is_empty() and sim.enemies[0]["state"] == "hurt", "a hit from someone else ends the hold")
	sim = _arena([["thug", 90, 190]])
	_grab(sim)
	_press(sim, "special", 16)
	_check.call(sim.held.is_empty() and sim.enemies[0]["hp"] == 10, "a special attack works out of a hold")
	sim = _arena([["thug", 90, 190]])
	_grab(sim)
	sim.enemies[0]["hp"] = 3
	_press(sim, "fire", 30)
	_check.call(sim.enemies.is_empty() and sim.held.is_empty() and sim.player_state == "free", "a knee can beat it")
	sim = _arena([["thug", 306, 190]])
	sim.player_pos.x = 290
	_grab(sim)
	_wait(sim, 10)
	_check.call(absf(sim.enemies[0]["pos"].x - sim.player_pos.x) >= 14.0, "at the edge of the screen there is room for both")

	sim = _arena([["thug", 90, 190]], {"rules": [{"event": "move_hits", "condition": {"block": "move_is", "params": {"move": "toss"}}, "actions": [{"block": "add_score", "params": {"amount": 9}}]}]})
	_grab(sim)
	_press(sim, "fire", 60, {"x": 1.0})
	_check.call(sim.score == 9, "rules hear about a throw")


func test_props_and_items() -> void:
	var sim := _arena([], {"props": [{"type": "crate", "x": 84, "y": 190, "holds": "pipe"}],
		"rules": [{"event": "prop_broken", "condition": {"block": "prop_is", "params": {"prop": "crate"}}, "actions": [{"block": "add_score", "params": {"amount": 7}}]}]})
	_press(sim, "fire", 16)
	_check.call(sim.props.size() == 1, "one jab does not break a crate")
	var seen := _press(sim, "fire", 16)
	_check.call(sim.props.is_empty() and sim.pickups.size() == 1, "the second one does, and it leaves its item")
	_check.call(sim.score == 7, "rules hear about it")
	seen = _wait(sim, 30, {"x": 1.0})
	_check.call(sim.pipe == BrawlerSim.PIPE_SWINGS and _count(seen, &"powerup_collected") == 1, "walking over an item picks it up")
	_check.call(_moves(_press(sim, "fire", 30)) == ["pipe"], "with a pipe the fighter swings it")
	sim = _arena([["boss", 90, 190]])
	sim._apply_powerup("power")
	_press(sim, "fire", 6)
	_check.call(sim.enemies[0]["hp"] == 252, "double damage doubles a jab")
	sim.player_health = 20
	sim._apply_powerup("snack")
	_check.call(sim.player_health == 50, "a snack heals a little")
	sim._apply_powerup("meal")
	_check.call(sim.player_health == 100, "a meal heals everything")
	sim._apply_powerup("life")
	_check.call(sim.player_lives == 4, "an extra life")


func test_getting_hit_and_losing_lives() -> void:
	var sim := _arena([], {"rules": [{"event": "life_lost", "actions": [{"block": "add_score", "params": {"amount": 3}}]}]})
	_check.call(sim._hurt_player(6, 1.0, false) and sim.player_state == "hurt" and sim.player_health == 94, "a punch hurts")
	_wait(sim, 30)
	sim.player_invulnerable = 0
	sim._hurt_player(14, 1.0, true)
	_check.call(sim.player_state == "fall" and not sim._hurt_player(10, 1.0, false), "a heavy hit knocks down, and nobody hits who lies down")
	_wait(sim, 200)
	sim.player_invulnerable = 0
	sim._hurt_player(500, 1.0, false)
	_wait(sim, 200)
	_check.call(sim.player_lives == 2 and sim.player_health == 100, "without health a life is lost, and the next one starts fresh")
	_check.call(sim.score == 3, "rules hear about it")
	for i in 2:
		sim.player_invulnerable = 0
		sim._hurt_player(500, 1.0, false)
		_wait(sim, 200)
	_check.call(sim.outcome == "lose", "without lives the game is lost")


func test_enemy_attacks() -> void:
	for one in [["thug", 90, 94], ["slasher", 120, 92], ["thrower", 180, 93]]:
		var sim := _arena([[one[0], one[1], 190]])
		sim.enemies[0].merge({"rest": 0, "path": "brawl"}, true)
		var seen := []
		for i in 150:
			seen.append_array(_wait(sim, 1))
			if sim.player_health < 100:
				break
		_check.call(sim.player_health == one[2], "a %s hits (health %d)" % [one[0], sim.player_health])
		_check.call(_count(seen, &"enemy_attacks") >= 1, "after a warning")
	var sim := _arena([["thug", 90, 190], ["thug", 92, 194], ["thug", 30, 190], ["thug", 28, 186]])
	for e in sim.enemies:
		e.merge({"rest": 0, "path": "brawl"}, true)
	var most := 0
	for i in 200:
		_wait(sim, 1)
		most = maxi(most, sim.enemies.filter(func(e): return e["state"] in ["wind", "strike"]).size())
	_check.call(most == BrawlerSim.MAX_ATTACKERS, "a crowd takes turns (%d at once)" % most)


# --- The stage ----------------------------------------------------------------------

func test_waves_and_segments() -> void:
	var def := _definition({"segments": [BrawlerBlocks.default_segment("a", "A"), BrawlerBlocks.default_segment("b", "B", "alley")]})
	for w in [["w1", "a", 2], ["w2", "a", 1], ["w3", "b", 1]]:
		var wave := BrawlerBlocks.default_wave(w[0], w[0], w[1])
		wave.merge({"groups": [{"type": "thug", "count": w[2]}], "gap": 0.0, "delay": 0}, true)
		def["waves"].append(wave)
	def["rules"] = [{"event": "wave_started", "actions": [{"block": "add_score", "params": {"amount": 1}}]},
		{"event": "segment_cleared", "condition": {"block": "segment_is", "params": {"segment": "a"}}, "actions": [{"block": "add_score", "params": {"amount": 100}}]}]
	var sim := _sim(def)
	_wait(sim, 60)
	_check.call(sim.enemies.is_empty() and not sim.fighting, "no enemy comes before the player gets there")
	_wait(sim, 400, {"x": 1.0})
	_check.call(sim.fighting and sim.enemies.size() == 2 and is_equal_approx(sim.distance, 160.0), "the screen stops at the segment's end for its first wave")
	_check.call(sim.player_pos.x <= 480.0, "the player cannot leave")
	_beat_all(sim)
	_wait(sim, 5)
	_check.call(sim.enemies.size() == 1 and sim.score == 2, "then the next wave comes")
	_beat_all(sim)
	_wait(sim, 5)
	_check.call(sim.segment == 0 and sim.way_is_open() and sim.score == 102 and not sim.fighting, "after the last one the way is free")
	sim.player_invulnerable = 1 << 30
	_wait(sim, 700, {"x": 1.0})
	_check.call(is_equal_approx(sim.distance, 640.0) and sim.enemies.size() == 1, "the second segment has its own fight")
	_beat_all(sim)
	_wait(sim, 5)
	_check.call(sim.outcome == "win", "the last segment wins the game")
	def["waves"][0]["next_left"] = 1
	sim = _sim(def)
	_wait(sim, 500, {"x": 1.0})
	sim._beat(sim.enemies[0], 1.0)
	_wait(sim, 5)
	_check.call(sim.enemies.size() == 2, "a wave can let the next one in early")


static func _beat_all(sim: BrawlerSim) -> void:
	for e in sim.enemies.duplicate():
		e["hp"] = 0
		sim._beat(e, 1.0)


func test_on_cue_waves_and_spawns() -> void:
	var def := _definition()
	var wave := BrawlerBlocks.default_wave("cue", "Cue", "")
	wave.merge({"on_cue": true, "groups": [{"type": "slasher", "count": 2}], "gap": 0.0, "spawn": "left"}, true)
	def["waves"] = [wave]
	def["rules"] = [{"event": "game_start", "actions": [{"block": "send_wave", "params": {"wave": "cue"}}, {"block": "spawn_enemy", "params": {"type": "brute", "count": 1, "from": "right"}}]}]
	_check.call(ArcadeFormat.validate_definition(def).is_empty(), "a wave on cue needs no segment: %s" % ArcadeFormat.validate_definition(def))
	var sim := _sim(def)
	_wait(sim, 3)
	_check.call(sim.enemies.size() == 3, "rules send waves and single enemies")
	_check.call(sim.enemies.filter(func(e): return e["pos"].x < 0).size() == 2, "from the side the wave says")
	_check.call(sim.outcome == "", "the game does not end while they are there")
	_beat_all(sim)
	_wait(sim, 3)
	_check.call(sim.outcome == "win", "but after them")


func test_boss_phases() -> void:
	var sim := _arena([["boss", 90, 190]], {"rules": [{"event": "boss_phase", "actions": [{"block": "add_score", "params": {"amount": 1}}]}]})
	sim._take(sim.enemies[0], 200, "stagger", 1.0)
	_check.call(sim.score == 2 and sim.enemies[0]["phase"] == 3, "a boss changes its phase (%d)" % sim.score)
	sim._take(sim.enemies[0], 10, "launch", 1.0)
	_check.call(sim.enemies[0]["state"] == "hurt", "a boss is never thrown")


func test_streaks() -> void:
	var sim := _arena([["boss", 84, 190]], {"rules": [{"event": "combo_ended", "condition": {"block": "hits_at_least", "params": {"hits": 3}}, "actions": [{"block": "add_score", "params": {"amount": 9}}]}]})
	for i in 2:
		_press(sim, "fire", 14)
	_wait(sim, 150)
	_check.call(sim.streak == 0 and sim.score == 0, "two hits are a short streak")
	sim.enemies[0]["pos"] = Vector2(84, 190)  # it walked away meanwhile
	for i in 3:
		_press(sim, "fire", 14)
	_check.call(sim.streak == 3, "hits are counted")
	_wait(sim, 150)
	_check.call(sim.score == 9, "a longer one scores when it ends")


## A stage without waves: two streets that join, then an alley.
func _three_segments() -> Dictionary:
	var def := _definition({"segments": [BrawlerBlocks.default_segment("a", "A"), BrawlerBlocks.default_segment("b", "B"), BrawlerBlocks.default_segment("c", "C", "alley")]})
	for s in def["segments"]:
		s["length"] = 400
	def["props"] = [{"type": "crate", "x": 700, "y": 160, "holds": ""}, {"type": "crate", "x": 804, "y": 190, "holds": ""}, {"type": "crate", "x": 1200, "y": 200, "holds": ""}]
	return def


func test_walking_to_the_next_part() -> void:
	var sim := _sim(_three_segments())
	_check.call(sim.part_range() == Vector2(0, 800) and sim.props.size() == 1, "segments with the same look are one part, with its own crates")
	var steps := []
	var last := 0.0
	var jumped := false
	for i in 700:
		sim.step({"x": 1.0})
		jumped = jumped or (sim.segment < 2 and sim.distance - last > 3.01)
		last = sim.distance
		if sim.passage != "" and not steps.has(sim.passage):
			steps.append(sim.passage)
			if sim.passage == "out":
				_check.call(sim.segment == 1 and is_equal_approx(sim.distance, 480.0), "the screen stays at the end of a part while the player walks out")
			elif sim.passage == "in":
				_check.call(sim.segment == 2 and is_equal_approx(sim.distance, 800.0) and sim.player_pos.x < 800.0, "the next part begins with the player outside, on the left")
				_check.call(sim.props.size() == 2 and sim.part_range() == Vector2(800, 1200), "the crates of the next part are there")
				break
	_check.call(steps == ["out", "dark", "in"] and not jumped, "out, dark, in, and no jump before (%s)" % [steps])
	_check.call(not sim._hurt_player(10, 1.0, false), "nothing hurts the player on the way")
	_wait(sim, 80, {"x": -1.0})
	_check.call(sim.passage == "" and sim.player_pos.x >= 816.0 and sim.player_pos.x < 850.0, "then the player has the controls again")

	sim = _sim(_three_segments())
	while not sim.leaving:
		sim.step({"x": 1.0})
	_wait(sim, 300)
	_check.call(sim.passage == "" and sim.segment == 1, "the player decides when to go")
	sim._to_come.append({"tick": 0, "type": "thug", "wave": "", "side": "right"})
	sim.player_invulnerable = 1 << 30
	_wait(sim, 200, {"x": 1.0})
	_check.call(sim.segment == 1 and not sim.way_is_open() and sim.player_pos.x <= 784.0, "enemies sent by a rule have to be beaten first")
	_beat_all(sim)
	_wait(sim, 200, {"x": 1.0})
	_check.call(sim.segment == 2, "after them the way is open")


func test_same_controls_same_game() -> void:
	var ends := []
	for i in 2:
		var def := BrawlerFormat.default_definition()
		StarterStage.fill(def)
		var sim := _sim(def)
		var pilot := BrawlerPilot.new("human", 3)
		for k in 2400:
			sim.step(pilot.controls(sim))
			sim.events.clear()
		ends.append([sim.player_pos, sim.score, sim.player_health, sim.enemies.map(func(e): return [e["pos"], e["hp"]])])
	_check.call(ends[0] == ends[1], "the same controls give the same game")


func test_starter_stage_can_be_won() -> void:
	var def := BrawlerFormat.default_definition()
	StarterStage.fill(def)
	var wins := 0
	for run in 3:
		def["seed"] = run + 1
		var sim := _sim(def)
		var pilot := BrawlerPilot.new("human", run)
		while not sim.is_over() and sim.tick < 60 * 400:
			sim.step(pilot.controls(sim))
			sim.events.clear()
		_check.call(sim.is_over() and sim.rule_errors.is_empty(), "a run comes to an end without rule errors")
		wins += 1 if sim.outcome == "win" else 0
	_check.call(wins >= 1, "a simple player wins the starter stage (%d of 3)" % wins)


func test_editing_segments() -> void:
	var def := BrawlerFormat.default_definition()
	StarterStage.fill(def)
	var second: Array = def["props"].filter(func(p): return p["x"] >= 600 and p["x"] < 1280).map(func(p): return p["x"])
	BrawlerFormat.set_segment_length(def, 0, 700)
	_check.call(def["props"].filter(func(p): return p["x"] >= 700 and p["x"] < 1380).map(func(p): return p["x"] - 100) == second, "crates behind a longer segment move along")
	BrawlerFormat.set_segment_length(def, 0, 400)
	_check.call(def["props"].all(func(p): return p["x"] >= 0) and def["props"].filter(func(p): return p["x"] < 400).size() == 3, "crates of a part that is cut off stay in the segment")
	BrawlerFormat.set_segment_length(def, 0, 10)
	_check.call(def["segments"][0]["length"] == 320, "a segment is at least one screen long")
	var before: Array = def["props"].map(func(p): return [p["type"], p["x"], p["y"]])
	BrawlerFormat.swap_segments(def, 1)
	_check.call(def["segments"][1]["look"] == "harbor", "segments change places")
	BrawlerFormat.swap_segments(def, 1)
	_check.call(def["props"].map(func(p): return [p["type"], p["x"], p["y"]]) == before, "and back, with everything in them")
	BrawlerFormat.remove_segment(def, 2)
	_check.call(def["segments"].size() == 3 and not def["waves"].any(func(w): return w["segment"] == "segment-3"), "a segment goes with its waves")
	_check.call(ArcadeFormat.validate_definition(def).is_empty(), "and the stage stays valid: %s" % ArcadeFormat.validate_definition(def))


# --- Pictures -----------------------------------------------------------------------

func test_every_picture_can_be_drawn() -> void:
	for look in ["player"] + BrawlerBlocks.ENEMY_TYPES.keys():
		_check.call(FighterArt.LOOKS.has(look), "%s has a look" % look)
	for move in BrawlerBlocks.MOVES.keys() + BrawlerBlocks.OTHER_MOVES.keys():
		_check.call(FighterArt.POSES.has(move), "%s has a pose" % move)
	for pose in FighterArt.POSES:
		var img := FighterArt.make_image("player", pose, FighterArt.frames(pose) - 1)
		_check.call(img.get_used_rect().get_area() > 200, "%s shows a fighter" % pose)
	for look in BrawlerBlocks.LOOKS:
		_check.call(StageArt.make_image(look, "near", 1).get_pixel(10, 200).a == 1.0, "%s has a floor" % look)
	for id in BrawlerBlocks.ITEMS + BrawlerBlocks.PROPS.keys():
		_check.call(ItemArt.make_image(id).get_used_rect().has_area(), "%s has a picture" % id)


func test_own_sprites_as_fighters() -> void:
	var def := _definition({"enemy_types": [{"id": "my-enemy-1", "name": "Ninja", "sprite": "x", "base": "slasher", "radius": 8, "width": 24, "height": 44}]})
	var types := ShooterBlocks.enemy_catalog(def)
	_check.call(types["my-enemy-1"]["attacks"] == ["lunge"] and types["my-enemy-1"]["hp"] == 18, "an own enemy fights like its built-in type")
	def["waves"] = [BrawlerBlocks.default_wave("w", "W", "segment-1")]
	def["waves"][0]["groups"] = [{"type": "my-enemy-1", "count": 2}]
	var sim := _sim(def)
	_wait(sim, 130)
	_check.call(sim.enemies.size() == 2 and sim.enemies[0]["type"] == "my-enemy-1", "and comes in waves")


# --- Runtime and editor -----------------------------------------------------------------

func _test_runtime(root: Node) -> void:
	var doc := ArcadeFormat.new_document("Run", ScrollFrame.WALK)
	StarterStage.fill(doc["definition"])
	SoundPanel.apply_default(doc)
	var runtime := ShooterRuntime.new()
	root.add_child(runtime)
	runtime.assets = doc["assets"]
	var errors := runtime.load_game(doc["definition"], GameSession.new("test", true))
	_check.call(errors.is_empty(), "the runtime loads a stage: %s" % errors)
	_check.call(runtime.get_genre() == "arcade.brawler" and runtime.sim is BrawlerSim and runtime.view is BrawlerView, "as a beat 'em up")
	_check.call(runtime.viewport.size == Vector2i(320, 240), "on a wide screen")
	var pilot := BrawlerPilot.new("human", 1)
	runtime.start()
	for i in 1500:
		runtime.step_once(pilot.controls(runtime.sim))
		if i % 300 == 0:
			await root.get_tree().process_frame  # draws it, too
	_check.call(runtime.sim.score > 0, "it plays")
	_check.call(ArcadeControls.read_controls().has("jump") and InputMap.has_action("arcade_special"), "the controls have jump and special")
	runtime.unload()
	runtime.queue_free()
	await root.get_tree().process_frame


func _test_editor(root: Node) -> void:
	var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
	editor.size = Vector2(1280, 640)
	root.add_child(editor)
	await root.get_tree().process_frame
	editor._new_document(ScrollFrame.WALK)
	await root.get_tree().process_frame
	var def: Dictionary = editor.document["definition"]
	var canvas: StageCanvas = editor._stage_canvas
	_check.call(editor._canvas == canvas and canvas.visible and not editor._level_canvas.visible, "the stage map shows")
	_check.call(editor._validate().is_empty(), "a new beat 'em up has no problems: %s" % editor._validate())
	_check.call(editor._tool_buttons["crate"].visible and not editor._tool_buttons["steel"].visible and not editor._tool_buttons["grunt"].visible, "with its own tools")
	_check.call(not editor._weapon_pick.is_visible_in_tree() and editor._fighter.visible, "and fighter settings instead of the ship's")
	# Crates.
	var count: int = def["props"].size()
	canvas.tool = "crate"
	_click(canvas, canvas.stage_to_screen(Vector2(120, 200)))
	_check.call(def["props"].size() == count + 1 and Vector2(def["props"].back()["x"], def["props"].back()["y"]).distance_to(Vector2(120, 200)) < 3, "a click places a crate")
	canvas.tool = "select"
	_drag(canvas, canvas.stage_to_screen(Vector2(120, 190)), canvas.stage_to_screen(Vector2(160, 200)))
	_check.call(absi(int(def["props"].back()["x"]) - 160) <= 2, "dragging moves it")
	editor._stage._prop_box.get_child(1).item_selected.emit(1)
	_check.call(def["props"].back()["holds"] == "snack", "it can hold an item")
	canvas._erase(canvas.stage_to_screen(Vector2(160, 200)))
	_check.call(def["props"].size() == count, "a right click removes it")
	# Segments.
	canvas.show_segment(0)
	canvas.view_bottom = 400
	_drag(canvas, canvas.stage_to_screen(Vector2(600, 100)), canvas.stage_to_screen(Vector2(660, 100)))
	_check.call(def["segments"][0]["length"] == 660, "dragging its end makes a segment longer (%d)" % def["segments"][0]["length"])
	editor._stage.add_wave()
	_check.call(def["segments"].size() == 5 and def["waves"].back()["segment"] == def["segments"][4]["id"], "a new segment comes with a wave")
	_check.call(editor._validate().is_empty(), "and is valid: %s" % editor._validate())
	editor._stage.remove_segment(4)
	_check.call(def["segments"].size() == 4, "a segment can be deleted")
	var order: Array = def["waves"].map(func(w): return w["id"])
	editor._stage.move_wave(2, 1)
	_check.call(def["waves"][2]["id"] == order[3] and def["waves"][3]["id"] == order[2], "waves change places in their segment")
	_check.call(not editor._stage._can_move(3, 1), "but do not leave it")
	editor._stage.open_segment(1)
	for w in def["waves"]:
		editor._stage._open[w["id"]] = true
	editor._stage._reshaped_view()
	_check.call(editor._stage._rows.get_child_count() > 6, "all of it unfolds")
	# Combo.
	editor._fighter.add_move()
	_check.call(def["player"]["combo"].size() == 5 and def["player"]["combo"].back() == "kick", "the combo grows")
	editor._fighter.remove_move(0)
	_check.call(def["player"]["combo"] == ["jab", "hook", "uppercut", "kick"], "and shrinks")
	editor._set_hitpoints("thug", 40)
	_check.call(def["enemy_hp"] == {"thug": 40}, "hitpoints can be set")
	editor._set_hitpoints("thug", 24)
	_check.call(def["enemy_hp"].is_empty(), "the normal number is not stored")
	# Own sprites.
	_check.call(editor._sprite_panel._role_pick.is_item_disabled(1), "blocks are no role here")
	var sprite := SpriteFormat.new_sprite("Ninja", 32, 48)
	var picture := SpriteFormat.new_image(32, 48)
	picture.fill_rect(Rect2i(4, 2, 24, 44), Color.RED)
	SpriteFormat.set_images(sprite, [picture])
	var id: String = editor._sprite_panel.add_role(sprite, "enemy", "slasher")
	editor._sprite_panel.add_role(sprite, "player", "")
	_check.call(def["enemy_types"][0]["radius"] == 8 and def["rules"].back() == ArcadeFormat.points_rule(id, 150), "an own enemy is as wide as its body and scores")
	def["waves"][0]["groups"] = [{"type": id, "count": 2}]
	editor._on_changed()
	_check.call(editor._validate().is_empty(), "it can be in a wave: %s" % editor._validate())
	editor._add_healing_rule()
	_check.call(editor._validate().is_empty(), "a healing rule fits: %s" % editor._validate())
	# Saving, playing, and going back to a shooter.
	_check.call(editor._is_editable(editor.document), "it can be opened again")
	var broken: Dictionary = editor.document.duplicate(true)
	broken["definition"]["segments"] = "?"
	_check.call(not editor._is_editable(broken), "a broken stage is refused")
	editor._start_playtest()
	_check.call(editor._runtime != null and editor._runtime.sim is BrawlerSim, "the playtest runs")
	var pilot := BrawlerPilot.new("human", 1)
	for i in 900:
		editor._runtime.step_once(pilot.controls(editor._runtime.sim))
		if i % 90 == 0:
			await root.get_tree().process_frame  # draws the own sprites, too
	_check.call(editor._playtest_info.text.contains(" / 4\nHealth:"), "and says where the player is")
	editor._stop_playtest()
	editor._new_document(ScrollFrame.UP)
	await root.get_tree().process_frame
	_check.call(editor._canvas == editor._level_canvas and editor._tool_buttons["grunt"].visible and not editor._stage.visible, "a shooter gets its own editor back")
	editor.queue_free()
	await root.get_tree().process_frame


static func _mouse(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	return ev


static func _click(canvas: Control, pos: Vector2) -> void:
	canvas._gui_input(_mouse(pos, true))
	canvas._gui_input(_mouse(pos, false))


static func _drag(canvas: Control, from: Vector2, to: Vector2) -> void:
	canvas._gui_input(_mouse(from, true))
	var move := InputEventMouseMotion.new()
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.position = to
	canvas._gui_input(move)
	canvas._gui_input(_mouse(to, false))
