extends RefCounted
## NPCs: meeting them, quests, protecting them, friendly fire, what stays when a
## player comes back to a level, and the editor's list. run_tests.gd runs every
## test_* method.

const SCROLLS := [ScrollFrame.UP, ScrollFrame.RIGHT, ScrollFrame.NONE, ScrollFrame.WALK]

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


## A game with an NPC "npc-1" in level 1, and an item "item-1" (Key). Nothing
## else happens in it. [param settings] are the NPC's.
static func _game(scroll: String, settings := {}, levels := 1) -> Dictionary:
	var doc := ArcadeFormat.new_document("NPCs", scroll)
	var def: Dictionary = doc["definition"]
	def["rules"].clear()
	GameItems.add(def)
	for i in levels - 1:
		GameLevels.add(def)
	for level in GameLevels.list(def).map(func(l): return l["id"]):
		GameLevels.open_level(def, level)
		def["waves"].clear()
		if scroll == ScrollFrame.NONE:
			# An enemy far in the future.
			def["waves"] = [ShooterBlocks.default_arena_wave("wave-1", "Wave 1").merged({"delay": 60}, true)]
		elif scroll == ScrollFrame.WALK:
			def["props"].clear()
			def["waves"] = [BrawlerBlocks.default_wave("wave-1", "Wave 1", def["segments"][0]["id"]).merged({"delay": 60}, true)]
	GameLevels.open_level(def, "level-1")
	GameNpcs.add(def)
	def["npcs"][0].merge(settings, true)
	GameNpcs.place(def, "npc-1", Vector2(100, 200))
	return doc


static func _add_text(def: Dictionary, text: String) -> String:
	var id := GameStory.add(def)
	def["story"][-1]["lines"][0].merge({"who": "npc-1", "text": text}, true)
	return id


func _runtime(document: Dictionary) -> ShooterRuntime:
	var rt := ShooterRuntime.new()
	root.add_child(rt)
	var errors := rt.load_game(document["definition"], GameSession.new("test", true))
	check.call(errors.is_empty(), "the game loads: %s" % errors)
	rt.start()
	rt.set_physics_process(false)
	return rt


static func _rule(event: String, block: String, params := {}, condition = null) -> Dictionary:
	var out := {"event": event, "actions": [{"block": block, "params": params}]}
	if condition != null:
		out["condition"] = condition
	return out


static func _is_npc() -> Dictionary:
	return {"block": "npc_is", "params": {"npc": "npc-1"}}


## Puts the player next to the first NPC for some ticks.
static func _visit(rt: ShooterRuntime, ticks := 2) -> void:
	for i in ticks:
		if rt._talks.is_empty():
			rt.sim.player_pos = rt.sim.npcs.list[0]["pos"] + Vector2(16, 0)
		rt.step_once({})


## Far away from the NPC.
static func _leave(rt: ShooterRuntime) -> void:
	rt.sim.player_pos = Vector2(rt.sim.player_pos.x, 280) if not rt.frame.walking else Vector2(260, 226)
	if not rt.frame.walking and rt.sim.player_pos.distance_to(rt.sim.npcs.list[0]["pos"]) < 60:
		rt.sim.player_pos.y = 40
	rt.step_once({})


## Clicks a conversation away and returns the texts that showed.
static func _read(rt: ShooterRuntime) -> Array:
	var out := []
	for i in 2000:
		if rt._talks.is_empty():
			break
		if not rt._talks[0][1] in out:
			out.append(rt._talks[0][1])
		rt.step_once({"fire": i % 2 == 0})
	rt.step_once({})
	return out


static func _to_next(rt: ShooterRuntime) -> void:
	for i in 400:
		if rt.sim.is_over():
			rt.step_once({"fire": i % 2 == 0})


static func _push(rt: ShooterRuntime) -> void:
	for i in 20:
		if not rt.sim.is_over():
			rt.sim.player_pos = rt.sim.exit_pos(rt.sim.exits[0])
			rt.step_once({"y": -1.0 if rt.frame.walking else 0.0})


func test_a_clue_and_a_quest() -> void:
	for scroll in SCROLLS:
		var doc := _game(scroll, {"wants": "item-1", "count": 2, "reward": "life"})
		var def: Dictionary = doc["definition"]
		def["npcs"][0].merge({"talk": _add_text(def, "Bring me two keys."), "thanks": _add_text(def, "Thank you!")}, true)
		def["rules"].append(_rule("npc_met", "add_score", {"amount": 10}, _is_npc()))
		def["rules"].append(_rule("npc_helped", "add_score", {"amount": 100}, _is_npc()))
		var ready := ArcadeFormat.prepare(GamePackage.from_bytes(GamePackage.to_bytes(doc), PackedStringArray()))
		check.call(ready.ok(), "an NPC can stand in the level (%s): %s" % [scroll, ready.errors])
		var rt := _runtime(ready.document)
		var sim := rt.sim
		rt.step_once({})
		check.call(rt._talks.is_empty() and sim.score == 0 and not sim.npcs.list[0]["met"], "it waits for the player (%s)" % scroll)
		var lives := sim.player_lives
		_visit(rt)
		check.call(rt._talks == [[&"story", "story-1"]] and sim.score == 10, "coming close starts the text (%s): %s" % [scroll, rt._talks])
		var tick := sim.tick
		rt.step_once({})
		check.call(sim.tick == tick, "and the game waits (%s)" % scroll)
		_read(rt)
		_visit(rt, 80)
		check.call(rt._talks.is_empty(), "it says it once while the player stays (%s)" % scroll)
		sim._give_item("item-1", 1)
		_leave(rt)
		_visit(rt, 5)
		check.call(rt._talks.is_empty() and not sim.npcs.list[0]["helped"], "one key is not enough (%s)" % scroll)
		_visit(rt, 60)
		check.call(rt._talks == [[&"story", "story-1"]] and sim.score == 10, "who waits there hears it again (%s)" % scroll)
		_read(rt)
		sim._give_item("item-1", 1)
		_visit(rt)
		check.call(rt._talks == [[&"story", "story-2"]] and sim.items["item-1"] == 0 and sim.score == 110, "two keys are handed over (%s): %s %s" % [scroll, rt._talks, sim.items])
		check.call(sim.player_lives == lives + 1, "and the reward comes (%s)" % scroll)
		_read(rt)
		sim._give_item("item-1", 2)
		_leave(rt)
		_visit(rt, 60)
		check.call(rt._talks == [[&"story", "story-2"]] and sim.items["item-1"] == 2, "once is enough, and later it only says thanks (%s)" % scroll)
		rt.restart()
		check.call(not rt.sim.npcs.list[0]["met"] and rt.sim.npcs.helped.is_empty(), "a new game begins anew (%s)" % scroll)
		rt.free()


func test_a_present() -> void:
	for scroll in SCROLLS:
		var doc := _game(scroll, {"reward": "item-1"})
		doc["definition"]["npcs"][0]["talk"] = _add_text(doc["definition"], "Take this key.")
		check.call(ArcadeFormat.prepare(doc).ok(), "an NPC can give without wanting something (%s)" % scroll)
		var rt := _runtime(doc)
		_visit(rt)
		check.call(rt.sim.items.get("item-1", 0) == 1, "the player gets it at the first meeting (%s)" % scroll)
		_read(rt)
		_leave(rt)
		_visit(rt, 80)
		_read(rt)
		check.call(rt.sim.items.get("item-1", 0) == 1 and rt.sim.npcs.helped.is_empty(), "and only then (%s)" % scroll)
		rt.free()


func test_a_quest_without_texts() -> void:
	for scroll in SCROLLS:
		var doc := _game(scroll, {"wants": "item-1"})
		var rt := _runtime(doc)
		var said := []
		rt.game_event.connect(func(e): said.append(e.data.get("text", "")))
		_visit(rt)
		check.call(said.has("WANTS KEY"), "it says what it wants (%s): %s" % [scroll, said])
		rt.sim._give_item("item-1", 1)
		_visit(rt)
		check.call(said.has("THANK YOU!") and rt.sim.npcs.list[0]["helped"], "and thanks for it (%s)" % scroll)
		rt.free()
		# With the item in the pocket, both texts come one after the other.
		var def: Dictionary = doc["definition"]
		def["items"][0]["start"] = 1
		def["npcs"][0].merge({"talk": _add_text(def, "I lost my key."), "thanks": _add_text(def, "You found it!"), "reward": "item-1"}, true)
		rt = _runtime(doc)
		_visit(rt)
		check.call(_read(rt) == ["story-1", "story-2"] and rt.sim.items["item-1"] == 1, "a player who has it already gets the whole story (%s)" % scroll)
		rt.free()


## The fetch quest across two levels: an NPC in level 1 wants the key from level 2,
## and then the way to level 3 opens.
## Hosts with saved games or level codes start in the middle (ShooterRuntime.start_with).
func test_starting_in_the_middle() -> void:
	for scroll in SCROLLS:
		var rt := _runtime(_game(scroll, {"wants": "item-1"}, 2))
		check.call(rt.restart() and not rt.sim.npcs.list[0]["met"], "a normal start knows nothing of the NPC (%s)" % scroll)
		rt.start_with = {"level": "level-1", "carried": {"items": {"item-1": 1}}, "npcs": {"level-1": {"npc-at-1": {"met": true, "helped": true}}}, "helped": ["npc-1"]}
		check.call(rt.restart(), "a game can start with what only older hosts bring (%s)" % scroll)
		rt.set_physics_process(false)
		check.call(rt.sim.npcs.list[0]["helped"] and rt.sim.npcs.helped == ["npc-1"], "the quest is done (%s)" % scroll)
		check.call(not rt.sim.npcs.friendly_fire and not rt.sim.npcs.stops_shots, "and friendly fire is as at the start (%s)" % scroll)
		_visit(rt)
		check.call(rt.sim.items.get("item-1", 0) == 1, "the NPC does not take the item again (%s)" % scroll)
		rt.start_with = {}
		rt.restart()
		check.call(not rt.sim.npcs.list[0]["met"] and rt.sim.npcs.helped.is_empty(), "a new game forgets it (%s)" % scroll)
		rt.free()


func test_coming_back_to_a_level() -> void:
	for scroll in SCROLLS:
		var doc := _game(scroll, {"wants": "item-1"}, 3)
		var def: Dictionary = doc["definition"]
		LevelExits.add(def, Vector2(200, 150))
		def["exits"][0].merge({"open": true, "to": "level-2"}, true)
		LevelExits.add(def, Vector2(40, 120))
		def["exits"][1].merge({"open": false, "to": "level-3"}, true)
		var second: String = def["exits"][1]["id"]
		GameItems.place(def, "item-1", Vector2(60, 220))
		def["items"][0]["max"] = 9
		def["rules"].append(_rule("npc_helped", "open_exit", {"exit": second}, _is_npc()))
		GameNpcs.add(def)
		def["npcs"][1]["health"] = 1
		GameNpcs.place(def, "npc-2", Vector2(140, 210))
		def["npcs"][0]["count"] = 2
		GameLevels.open_level(def, "level-2")
		GameItems.place(def, "item-1", Vector2(60, 200))
		LevelExits.add(def, Vector2(200, 150))
		def["exits"][0].merge({"open": true, "to": "level-1"}, true)
		def["rules"].append(_rule("level_start", "add_score", {"amount": 7}, {"block": "npc_was_helped", "params": {"npc": "npc-1"}}))
		GameLevels.open_level(def, "level-1")
		check.call(ArcadeFormat.prepare(doc).ok(), "the quest is fine (%s): %s" % [scroll, ArcadeFormat.prepare(doc).errors])
		check.call(ArcadeFormat.hints(def).is_empty(), "and without a hint (%s): %s" % [scroll, ArcadeFormat.hints(def)])
		var rt := _runtime(doc)
		_visit(rt)
		rt.sim.npcs.hurt(rt.sim, rt.sim.npcs.list[1], 5, "enemies")
		check.call(rt.sim.npcs.list.size() == 1, "one NPC is lost (%s)" % scroll)
		rt.sim.player_pos = rt.sim.item_pos(rt.sim.placed[0])
		rt.step_once({})
		_push(rt)
		_to_next(rt)
		check.call(rt.level_id == "level-2" and rt.sim.items == {"item-1": 1} and rt.sim.score == 0, "on to level 2 with one key (%s)" % scroll)
		rt.sim.player_pos = rt.sim.item_pos(rt.sim.placed[0])
		rt.step_once({})
		_push(rt)
		_to_next(rt)
		check.call(rt.level_id == "level-1" and rt.sim.items == {"item-1": 2} and rt.sim.placed.is_empty(), "back with both, and none lies there again (%s)" % scroll)
		check.call(rt.sim.npcs.list.size() == 1 and rt.sim.npcs.list[0]["met"] and not rt.sim.npcs.list[0]["helped"], "the NPC remembers the player, and the lost one stays lost (%s)" % scroll)
		_visit(rt)
		check.call(rt.sim.exits[1]["open"] and rt.sim.items == {"item-1": 0}, "the keys open the way (%s)" % scroll)
		_push(rt)
		_to_next(rt)
		check.call(rt.level_id == "level-2" and rt.sim.score == 7, "other levels know that it was helped (%s)" % scroll)
		_push(rt)
		_to_next(rt)
		check.call(rt.level_id == "level-1" and rt.sim.exits[1]["open"] and rt.sim.npcs.list[0]["helped"], "the way stays open and the quest done (%s)" % scroll)
		rt.restart()
		check.call(not rt.sim.exits[1]["open"] and rt.sim.npcs.list.size() == 2 and rt.sim.placed.size() == 1, "a new game locks everything again (%s)" % scroll)
		rt.free()


func test_following_the_player() -> void:
	for scroll in SCROLLS:
		var doc := _game(scroll, {"move": "follow", "health": 50}, 2)
		var def: Dictionary = doc["definition"]
		LevelExits.add(def, Vector2(200, 150))
		def["exits"][0].merge({"open": true, "to": "level-2"}, true)
		GameLevels.open_level(def, "level-2")
		LevelExits.add(def, Vector2(200, 150))
		def["exits"][0].merge({"open": true, "to": "level-1"}, true)
		GameLevels.open_level(def, "level-1")
		var rt := _runtime(doc)
		rt.step_once({})
		check.call(not rt.sim.npcs.list[0]["with_player"], "it stays until it meets the player (%s)" % scroll)
		_visit(rt)
		for i in 90:
			rt.step_once({"x": 1.0 if i < 45 else 0.0, "y": 0.5 if i < 45 else 0.0})
		var n: Dictionary = rt.sim.npcs.list[0]
		check.call(n["with_player"] and n["pos"].distance_to(rt.sim.player_pos) < 45.0, "then it follows (%s): %s %s" % [scroll, n["pos"], rt.sim.player_pos])
		rt.sim.npcs.hurt(rt.sim, n, 20, "enemies")
		_push(rt)
		_to_next(rt)
		check.call(rt.level_id == "level-2" and rt.sim.npcs.list.size() == 1 and rt.sim.npcs.list[0]["health"] == 30, "it comes along, as it is (%s)" % scroll)
		rt.step_once({})
		check.call(rt.sim.npcs.list[0]["pos"].distance_to(rt.sim.player_pos) < 60.0, "right next to the player (%s)" % scroll)
		_push(rt)
		_to_next(rt)
		check.call(rt.level_id == "level-1" and rt.sim.npcs.list.size() == 1 and rt.sim.npcs.list[0]["with_player"], "and there is still only one of them (%s)" % scroll)
		rt.sim.npcs.set_move(rt.sim, "npc-1", "stay")
		var before: Vector2 = rt.sim.npcs.list[0]["pos"]
		rt.step_once({})
		check.call(rt.sim.npcs.list[0]["pos"].distance_to(before) < 1.0 and not rt.sim.npcs.list[0]["with_player"], "a rule can make it stay where it is (%s)" % scroll)
		rt.free()


## A follower goes along through the parts of a stage, and around blocks.
func test_following_past_obstacles() -> void:
	var doc := _game(ScrollFrame.NONE, {"move": "follow"})
	for row in 10:
		doc["definition"]["blocks"].append({"type": "steel", "x": 144, "at": 64 + row * 16})
	doc["definition"]["player"].merge({"x": 100, "y": 88}, true)
	var rt := _runtime(doc)
	_visit(rt)
	var sim := rt.sim
	sim.player_pos = Vector2(120, 100)
	for i in 300:
		# Over the wall, and down on its other side.
		rt.step_once({"y": -1.0} if sim.player_pos.x < 150 and sim.player_pos.y > 50 else ({"x": 1.0} if sim.player_pos.x < 180 else {"y": 1.0 if sim.player_pos.y < 150 else 0.0}))
		check.call(sim._blocks_under(sim.npcs.list[0]["pos"], 2.0).is_empty(), "never inside a wall")
	check.call(sim.player_pos.x >= 180 and sim.npcs.list[0]["pos"].distance_to(sim.player_pos) < 30.0, "it finds its way around: %s %s" % [sim.npcs.list[0]["pos"], sim.player_pos])
	rt.free()

	doc = _game(ScrollFrame.WALK, {"move": "follow"})
	doc["definition"]["segments"].append(BrawlerBlocks.default_segment("segment-9", "Next", "harbor"))
	doc["definition"]["waves"][0].merge({"on_cue": true}, true)
	rt = _runtime(doc)
	_visit(rt)
	for i in 1200:
		if (rt.sim as BrawlerSim).segment < doc["definition"]["segments"].size() - 1 or (rt.sim as BrawlerSim).passage != "":
			rt.step_once({"x": 1.0})
	check.call((rt.sim as BrawlerSim).segment > 0, "the player walked on")
	for i in 60:
		rt.step_once({})
	check.call(rt.sim.npcs.list[0]["pos"].distance_to(rt.sim.player_pos) < 45.0 and rt.sim.sees_npc(rt.sim.npcs.list[0]), "through the parts of a stage: %s %s" % [rt.sim.npcs.list[0]["pos"], rt.sim.player_pos])
	rt.free()


func test_walking_up_and_down() -> void:
	for scroll in SCROLLS:
		var doc := _game(scroll, {"move": "pace"})
		var rt := _runtime(doc)
		var places := []
		for i in 220:
			rt.step_once({})
			places.append(rt.sim.npcs.list[0]["pos"].x)
		check.call(places.max() - places.min() > 40.0 and places.max() - places.min() < 50.0, "it goes up and down (%s)" % scroll)
		rt.free()


## Hurts the first NPC the way enemies do, with a shot or a punch.
static func _attack(rt: ShooterRuntime) -> void:
	var sim := rt.sim
	var n: Dictionary = sim.npcs.list[0]
	n["safe"] = 0
	if sim is BrawlerSim:
		sim.enemy_bullets.append({"pos": n["pos"] - Vector2(6, 0), "z": 24.0, "vel": Vector2(1, 0), "damage": 20})
	else:
		sim.enemy_bullets.append({"pos": n["pos"], "vel": Vector2(1, 0), "inside": false})
	rt.step_once({})


func test_protecting_someone() -> void:
	for scroll in SCROLLS:
		var walks: bool = scroll == ScrollFrame.WALK
		var doc := _game(scroll, {"health": 40 if walks else 2})
		var def: Dictionary = doc["definition"]
		def["rules"].append(_rule("npc_hit", "add_score", {"amount": 5}, {"block": "hit_by_is", "params": {"by": "enemies"}}))
		def["rules"].append(GameNpcs.loss_rule("npc-1"))
		check.call(ArcadeFormat.prepare(doc).ok() and GameNpcs.has_loss_rule(def, "npc-1"), "a game can be lost without someone (%s): %s" % [scroll, ArcadeFormat.prepare(doc).errors])
		var rt := _runtime(doc)
		rt.step_once({})
		_attack(rt)
		var n: Dictionary = rt.sim.npcs.list[0]
		check.call(n["health"] == n["max_health"] / 2 and rt.sim.score == 5 and rt.sim.enemy_bullets.is_empty(), "an enemy's shot hurts it (%s)" % scroll)
		n["safe"] = 20
		check.call(not rt.sim.npcs.hurt(rt.sim, n, 1, "enemies"), "not twice at once (%s)" % scroll)
		rt.sim.npcs.heal(rt.sim, "npc-1", 100)
		check.call(n["health"] == n["max_health"], "it can be healed (%s)" % scroll)
		_attack(rt)
		check.call(not rt.sim.is_over(), "it holds on (%s)" % scroll)
		_attack(rt)
		check.call(rt.sim.outcome == "lose" and not rt.sim.npcs.is_there("npc-1"), "and is lost in the end (%s)" % scroll)
		rt.free()
		def["npcs"][0]["health"] = 0
		rt = _runtime(doc)
		rt.step_once({})
		for i in 3:
			_attack(rt)
		check.call(rt.sim.npcs.is_there("npc-1") and rt.sim.score == 0, "without health nothing hurts it (%s)" % scroll)
		rt.free()


func test_enemies_run_into_npcs() -> void:
	for scroll in [ScrollFrame.UP, ScrollFrame.RIGHT, ScrollFrame.NONE]:
		var rt := _runtime(_game(scroll, {"health": 5}))
		rt.step_once({})
		var sim := rt.sim
		var at: Vector2 = sim.npcs.list[0]["pos"]
		sim.player_pos = at + Vector2(0, 80)
		sim._spawn("grunt", at.x, at.y)
		sim.enemies[-1].merge({"sees": true, "arrived": true, "path": "chase" if sim is ArenaSim else "straight"}, true)
		rt.step_once({})
		check.call(sim.enemies.is_empty() and sim.npcs.list[0]["health"] == 4, "an enemy that rams it is gone (%s)" % scroll)
		sim.npcs.list[0]["safe"] = 0
		sim._spawn("boss", at.x, at.y)
		sim.enemies[-1].merge({"sees": true, "arrived": true, "path": "chase" if sim is ArenaSim else "straight"}, true)
		rt.step_once({})
		check.call(sim.enemies.size() == 1 and sim.npcs.list[0]["health"] == 3, "a boss is not (%s)" % scroll)
		rt.free()
	# In a beat 'em up they punch, dash and slam.
	for attack in ["punch", "lunge", "slam"]:
		var rt := _runtime(_game(ScrollFrame.WALK, {"health": 100}))
		var sim: BrawlerSim = rt.sim
		rt.step_once({})
		sim.player_pos = Vector2(280, 230)
		sim._to_come.append({"tick": 0, "type": "boss", "wave": "", "side": "left"})
		rt.step_once({})
		var e: Dictionary = sim.enemies[0]
		e.merge({"pos": sim.npcs.list[0]["pos"] - Vector2(16, 0), "arrived": true, "facing": 1.0, "attack": attack, "state": "strike", "st": 0, "struck": false}, true)
		for i in 10:
			rt.step_once({})
		check.call(sim.npcs.list[0]["health"] == 100 - int(sim.enemy_types["boss"]["damage"]), "a %s hits it: %d" % [attack, sim.npcs.list[0]["health"]])
		rt.free()


func test_enemies_go_after_the_hunted() -> void:
	for scroll in SCROLLS:
		var walks: bool = scroll == ScrollFrame.WALK
		for hunted in [false, true]:
			var doc := _game(scroll, {"health": 500, "hunted": hunted})
			var rt := _runtime(doc)
			var sim := rt.sim
			rt.step_once({})
			sim.player_pos = Vector2(130, 234) if walks else sim.npcs.list[0]["pos"] + Vector2(90, 60)
			for i in 2:
				if walks:
					sim._to_come.append({"tick": 0, "type": "thug", "wave": "", "side": "left"})
				else:
					sim._spawn("diver", 60, 60)
					sim.enemies[-1].merge({"sees": true, "arrived": true, "path": "chase" if sim is ArenaSim else "dive"}, true)
			rt.step_once({})
			var goals: Array = sim.enemies.map(func(e): return sim._goal(e))
			check.call(goals.count(sim.player_pos) == (1 if hunted else 2), "every second enemy goes after a hunted one (%s, %s): %s" % [scroll, hunted, goals])
			if walks and hunted:
				for i in 400:
					sim.player_health = 100
					rt.step_once({})
				check.call(sim.npcs.list[0]["health"] < 500, "and reaches it")
			rt.free()
	# Around a wall as well.
	var doc := _game(ScrollFrame.NONE, {"health": 5, "hunted": true})
	for i in 12:
		doc["definition"]["blocks"].append({"type": "steel", "x": 16 + i * 16, "at": 160})
	doc["definition"]["player"].merge({"x": 270, "y": 270}, true)
	var rt := _runtime(doc)
	rt.step_once({})
	rt.sim._next_enemy_id = 2
	rt.sim._spawn("grunt", 104, 40)
	rt.sim.enemies[0].merge({"arrived": true, "path": "chase", "sees": false}, true)
	for i in 900:
		rt.step_once({})
	check.call(rt.sim.npcs.list[0]["health"] == 4, "an enemy finds its way around blocks to it")
	rt.free()


## What the player's own attacks do: {hurts the NPC, reach an enemy behind it}
func _shoot_at(scroll: String, fire: String, shots: String) -> Array:
	var walks: bool = scroll == ScrollFrame.WALK
	var doc := _game(scroll, {"health": 100})
	if fire != "":
		doc["definition"]["rules"].append(_rule("game_start", "set_friendly_fire", {"fire": fire}))
	if shots != "":
		doc["definition"]["rules"].append(_rule("game_start", "set_friend_shots", {"shots": shots}))
	check.call(ArcadeFormat.prepare(doc).ok(), "the rules are fine: %s" % ArcadeFormat.prepare(doc).errors)
	var rt := _runtime(doc)
	var sim := rt.sim
	rt.step_once({})
	var n: Dictionary = sim.npcs.list[0]
	n["met"] = true
	var reached := [false]
	if walks:
		var b: BrawlerSim = sim
		b._to_come.append({"tick": 0, "type": "brute", "wave": "", "side": "right"})
		rt.step_once({})
		b.player_pos = n["pos"] - Vector2(14, 0)
		b.player_facing = 1.0
		b.enemies[0].merge({"pos": n["pos"] + Vector2(12, 0), "arrived": true, "rest": 999}, true)
		b._begin_move("kick")
		for i in 9:
			b.enemies[0]["pos"] = n["pos"] + Vector2(12, 0)
			rt.step_once({})
		reached[0] = b.enemies[0]["hp"] < b.enemies[0]["max_hp"]
	else:
		sim.player_pos = n["pos"] + Vector2(0, 60)
		sim.aim = Vector2.UP
		sim.player_bullets.append({"pos": n["pos"] + Vector2(0, 30), "vel": Vector2(0, -260)})
		for i in 12:
			rt.step_once({})
		reached[0] = not sim.player_bullets.is_empty()
	var out := [n["health"] < 100, reached[0]]
	rt.free()
	return out


func test_friendly_fire() -> void:
	for scroll in SCROLLS:
		check.call(_shoot_at(scroll, "", "") == [false, true], "attacks pass through friends at first (%s): %s" % [scroll, _shoot_at(scroll, "", "")])
		check.call(_shoot_at(scroll, "off", "stop") == [false, false], "they can stop at them (%s): %s" % [scroll, _shoot_at(scroll, "off", "stop")])
		check.call(_shoot_at(scroll, "off", "through") == [false, true], "or go through (%s)" % scroll)
		var hit := _shoot_at(scroll, "on", "through")
		check.call(hit[0], "with friendly fire they hurt (%s)" % scroll)
		if scroll != ScrollFrame.WALK:
			check.call(not hit[1], "and the shot is gone (%s)" % scroll)
	# Shockwaves run on, or end there.
	for stops in [false, true]:
		for fire in [false, true]:
			var rt := _runtime(_game(ScrollFrame.WALK, {"health": 50}))
			rt.step_once({})
			rt.sim.npcs.stops_shots = stops
			rt.sim.npcs.friendly_fire = fire
			var n: Dictionary = rt.sim.npcs.list[0]
			rt.sim.player_bullets.append({"pos": n["pos"] - Vector2(20, 0), "vel": Vector2(3.4, 0), "life": 55, "already": {}})
			for i in 14:
				rt.step_once({})
			check.call(rt.sim.player_bullets.is_empty() == (stops or fire) and (n["health"] < 50) == fire, "a shockwave does the same (%s, %s)" % [stops, fire])
			rt.free()


func test_friendly_fire_goes_along() -> void:
	var doc := _game(ScrollFrame.UP, {}, 2)
	var def: Dictionary = doc["definition"]
	def["rules"].append(_rule("game_start", "set_friendly_fire", {"fire": "on"}))
	def["rules"].append(_rule("game_start", "set_friend_shots", {"shots": "stop"}))
	var rt := _runtime(doc)
	rt.sim._end("win")
	_to_next(rt)
	check.call(rt.level_id == "level-2" and rt.sim.npcs.friendly_fire and rt.sim.npcs.stops_shots, "the settings last until a rule changes them")
	rt.free()


func test_the_end_waits_for_someone() -> void:
	for scroll in SCROLLS:
		for met in [false, true]:
			var doc := _game(scroll)
			doc["definition"]["npcs"][0]["talk"] = _add_text(doc["definition"], "Wait!")
			var rt := _runtime(doc)
			var sim := rt.sim
			rt.step_once({})
			sim.npcs.list[0]["met"] = met
			sim.level_complete_sent = true
			sim._win_by_rule()
			sim._finish()
			check.call(sim.is_over() == met, "a level does not end over someone's head (%s, %s)" % [scroll, met])
			rt.free()


func test_nobody_chats_in_a_fight() -> void:
	var doc := _game(ScrollFrame.WALK)
	doc["definition"]["npcs"][0]["talk"] = _add_text(doc["definition"], "Hi!")
	var rt := _runtime(doc)
	var sim: BrawlerSim = rt.sim
	sim._to_come.append({"tick": 0, "type": "thug", "wave": "", "side": "right"})
	_visit(rt, 5)
	check.call(rt._talks.is_empty(), "no talk while enemies are around")
	sim.enemies.clear()
	_visit(rt)
	check.call(rt._talks == [[&"story", "story-1"]], "but after the fight")
	rt.free()


func test_broken_npcs_are_refused() -> void:
	var broken := {
		"a list that is none": func(d): d["npcs"] = {},
		"two with one id": func(d): d["npcs"].append(d["npcs"][0]),
		"an unknown look": func(d): d["npcs"][0]["look"] = "granny",
		"an unknown movement": func(d): d["npcs"][0]["move"] = "fly",
		"one without health": func(d): d["npcs"][0].erase("health"),
		"the id of an enemy": func(d): d["npcs"][0]["id"] = "grunt",
		"a wish for an unknown item": func(d): d["npcs"][0]["wants"] = "item-9",
		"a wish for too many": func(d): d["npcs"][0].merge({"wants": "item-1", "count": 50}, true),
		"an unknown reward": func(d): d["npcs"][0]["reward"] = "meal",
		"an unknown text": func(d): d["npcs"][0]["talk"] = "story-9",
		"a missing sprite": func(d): d["npcs"][0]["sprite"] = "nothing",
		"an unknown one in the level": func(d): d["placed_npcs"][0]["npc"] = "npc-9",
		"one without a place": func(d): d["placed_npcs"][0].erase("at"),
		"one far away": func(d): d["placed_npcs"][0]["at"] = 99999,
		"a rule about an unknown one": func(d): d["rules"].append(GameNpcs.loss_rule("npc-9")),
	}
	for what in broken:
		var doc := _game(ScrollFrame.UP)
		check.call(ArcadeFormat.prepare(doc).ok(), "fine before: %s" % ArcadeFormat.prepare(doc).errors)
		broken[what].call(doc["definition"])
		check.call(not ArcadeFormat.prepare(doc).ok(), "%s is refused" % what)


func test_taking_things_out() -> void:
	var doc := _game(ScrollFrame.WALK, {"wants": "item-1", "reward": "item-1"}, 2)
	var def: Dictionary = doc["definition"]
	var text := _add_text(def, "Hi!")
	def["npcs"][0]["talk"] = text
	check.call("\n".join(ArcadeFormat.hints(def)).contains("players cannot find one") == false, "a gift counts as found")
	def["npcs"][0]["reward"] = ""
	check.call("\n".join(ArcadeFormat.hints(def)).contains("wants \"Key\", but players cannot find one"), "a wish nobody can fulfil is a hint")
	GameItems.remove(def, "item-1")
	check.call(def["npcs"][0]["wants"] == "" and ArcadeFormat.prepare(doc).ok(), "without the item there is no wish")
	GameNpcs.remove(def, "npc-1")
	check.call(def["placed_npcs"].is_empty() and def["story"][0]["lines"][0]["who"] == "" and ArcadeFormat.prepare(doc).ok(), "a removed NPC is gone everywhere: %s" % ArcadeFormat.prepare(doc).errors)
	GameNpcs.add(def)
	def["npcs"][0]["talk"] = text
	check.call("\n".join(ArcadeFormat.hints(def)).contains("not in the game yet"), "one that stands nowhere is a hint")
	GameStory.remove(def, text)
	check.call(def["npcs"][0]["talk"] == "", "a removed text is not said any more")
	GameNpcs.place(def, "npc-1", Vector2(400, 200))
	BrawlerFormat.set_segment_length(def, 0, 360)
	check.call(def["placed_npcs"][0]["x"] < 360, "it moves along when a segment gets shorter")


func test_every_look_has_a_picture() -> void:
	for look in GameNpcs.STREET_LOOKS:
		for pose in ["stand", "stroll", "hurt", "fall", "lie"]:
			check.call(FighterArt.make_image(look, pose, 0).get_used_rect().get_area() > 200, "%s in %s" % [look, pose])
	for look in GameNpcs.SPACE_LOOKS:
		check.call(PixelSprites.SPRITES.has(look) and GameNpcs.RADIUS.has(look), "%s has a picture and a size" % look)


func test_npcs_in_the_editor() -> void:
	for scroll in SCROLLS:
		var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
		root.add_child(editor)
		editor._new_document(scroll)
		await root.get_tree().process_frame
		var def: Dictionary = editor.document["definition"]
		var canvas: LevelCanvas = editor._canvas
		var panel: NpcPanel = editor._npcs
		canvas.size = Vector2(700, 600)
		panel.add_npc()
		check.call(def["npcs"].size() == 1 and canvas.tool == "npc" and canvas.npc == "npc-1", "a new NPC is ready to place (%s)" % scroll)
		var at: Vector2 = canvas.stage_to_screen(Vector2(150, 200)) if canvas is StageCanvas else canvas.level_to_screen(60, 60)
		_mouse(canvas, at, true)
		_mouse(canvas, at, false)
		check.call(def["placed_npcs"].size() == 1 and canvas.placed_npc == 0 and editor._validate().is_empty(), "a click places it (%s): %s" % [scroll, editor._validate()])
		editor._use_select_tool()
		var was: int = def["placed_npcs"][0]["x"]
		_mouse(canvas, at - Vector2(0, 5), true)
		var move := InputEventMouseMotion.new()
		move.position = at + Vector2(30, 25)
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		canvas._gui_input(move)
		_mouse(canvas, move.position, false)
		check.call(def["placed_npcs"][0]["x"] > was, "it can be dragged (%s)" % scroll)
		canvas.queue_redraw()
		await root.get_tree().process_frame

		editor._items.add_item()
		panel.select("npc-1")
		panel.say("talk", NpcPanel.NEW_TEXT)
		check.call(def["npcs"][0]["talk"] == "story-1" and def["story"][0]["lines"][0]["who"] == "npc-1" and editor._story_dialog.visible, "a new text opens for writing, and the NPC speaks (%s)" % scroll)
		check.call(editor._story_dialog._speakers.any(func(s): return s["who"] == "npc-1"), "it is among the speakers (%s)" % scroll)
		editor._story_dialog.hide()
		panel._rename("Sam")
		check.call(def["story"][0]["lines"][0]["name"] == "Sam", "the name in the bubble goes along (%s)" % scroll)
		panel._wants.item_selected.emit(1)
		check.call(def["npcs"][0]["wants"] == "item-1" and panel._wish_rows[0].visible, "it can want an item (%s)" % scroll)
		var rules: int = def["rules"].size()
		check.call(not panel._add_rule.visible, "nothing can hurt it at first (%s)" % scroll)
		panel._health.value = 3
		panel._add_rule.pressed.emit()
		check.call(def["rules"].size() == rules + 1 and not panel._add_rule.visible and editor._validate().is_empty(), "one click makes it count (%s): %s" % [scroll, editor._validate()])
		await root.get_tree().process_frame
		var rows: Array = editor._rules_box.find_children("*", "RuleRow", true, false).filter(func(r): return not r.is_queued_for_deletion())
		check.call(rows[0].choices["npc"] == [{"id": "npc-1", "label": "Sam"}], "rules can name it (%s)" % scroll)
		def["rules"].pop_back()
		panel.remove_npc("npc-1")
		check.call(def["placed_npcs"].is_empty() and canvas.tool == "select" and editor._validate().is_empty(), "a removed one is gone from the map (%s): %s" % [scroll, editor._validate()])
		editor.queue_free()
		await root.get_tree().process_frame


func test_own_sprites_as_npcs() -> void:
	var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
	root.add_child(editor)
	editor._new_document(ScrollFrame.UP)
	var sprite := SpriteFormat.new_sprite("Tug")
	var img := SpriteFormat.new_image(24, 24)
	img.fill(Color.RED)
	SpriteFormat.set_images(sprite, [img])
	editor._sprite_panel._saved = [sprite]
	editor._npcs.add_npc()
	editor._npcs._pick_look(GameNpcs.SPACE_LOOKS.size())
	var def: Dictionary = editor.document["definition"]
	check.call(def["npcs"][0]["sprite"] == sprite["sprite_id"] and def["npcs"][0]["radius"] == 12, "an own sprite with its size")
	check.call(editor.document["assets"]["sprites"].has(sprite["sprite_id"]) and editor._validate().is_empty(), "it is in the game: %s" % editor._validate())
	editor._npcs._pick_look(0)
	check.call(not editor.document["assets"].get("sprites", {}).has(sprite["sprite_id"]), "and gone when nothing uses it")
	editor.queue_free()


static func _mouse(canvas: Control, at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = down
	canvas._gui_input(event)
