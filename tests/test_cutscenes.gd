extends RefCounted
## Cutscenes: keyframes and the way between them, how they play in a game, and
## making them in CutSceneStudio. run_tests.gd runs every test_* method.

const EDITOR := preload("res://studios/arcade/editor/arcade_editor.gd")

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


## A beat 'em up that begins with a cutscene of two seconds: a grunt walks in from
## the right, says something at the end and turns a story switch on.
static func _game() -> Dictionary:
	var doc := ArcadeFormat.new_document("Scenes", ScrollFrame.WALK)
	var def: Dictionary = doc["definition"]
	StarterStage.fill(def)
	GameSwitches.add(def)
	GameCutscenes.add(def)
	var scene: Dictionary = def["cutscenes"][0]
	GameCutscenes.add_actor(scene, "thug", "Rocco")
	GameCutscenes.set_place(scene, 0, "actor-2", {"x": GameCutscenes.OFF_RIGHT, "y": 200})
	GameCutscenes.set_place(scene, 1, "actor-2", {"x": 200, "y": 200, "go": "walk"})
	scene["keys"][1]["boxes"] = [_box([_say("actor-2", "Hey, you!"), _do("set_switch", {"switch": "switch-1", "to": "on"}), _say("actor-1", "Me?")])]
	def["rules"].append({"event": "game_start", "actions": [_do("play_cutscene", {"cutscene": "cutscene-1"})]})
	def["rules"].append({"event": "cutscene_ended", "condition": _do("cutscene_is", {"cutscene": "cutscene-1"}), "actions": [_do("add_score", {"amount": 50})]})
	return doc


static func _box(actions: Array, condition = null) -> Dictionary:
	var box := {"event": GameCutscenes.EVENT, "actions": actions}
	if condition != null:
		box["condition"] = condition
	return box


static func _do(block: String, params := {}) -> Dictionary:
	return {"block": block, "params": params}


static func _say(who: String, text: String) -> Dictionary:
	return _do("say", {"who": who, "text": text})


func _prepared(doc: Dictionary) -> Dictionary:
	var ready := ArcadeFormat.prepare(GamePackage.from_bytes(GamePackage.to_bytes(doc), PackedStringArray()))
	check.call(ready.ok(), "the game is in order: %s" % ready.errors)
	return ready.document


func _runtime(doc: Dictionary) -> ShooterRuntime:
	var rt := ShooterRuntime.new()
	root.add_child(rt)
	rt.assets = doc.get("assets", {})
	var errors := rt.load_game(doc["definition"], GameSession.new("test", true))
	check.call(errors.is_empty(), "the game loads: %s" % errors)
	rt.start()
	rt.set_physics_process(false)
	return rt


## Steps until [param done] says so. Returns the ticks it took, or -1.
static func _until(rt: ShooterRuntime, done: Callable, most := 2000) -> int:
	for i in most:
		if done.call():
			return i
		rt.step_once({})
	return -1


## Reads a line to its end and clicks it away.
static func _press(rt: ShooterRuntime) -> void:
	for i in 40:
		rt.step_once({})
	rt.step_once({"fire": true})


# --- Keyframes ------------------------------------------------------------------------

func test_between_keyframes() -> void:
	var scene: Dictionary = _game()["definition"]["cutscenes"][0]
	var now := GameCutscenes.state(scene, "actor-2", 60)
	check.call(now["pos"] == Vector2((356 + 200) / 2.0, 200) and now["walking"] and now["face"] == -1.0, "half the time is half the way, walking to the left: %s" % now)
	check.call(not GameCutscenes.state(scene, "actor-1", 60)["moving"], "whoever has the same place in both stands still")
	check.call(not GameCutscenes.state(scene, "actor-2", 120)["moving"], "they stop at the last keyframe")
	check.call(not GameCutscenes.state(scene, "actor-2", 0, true)["walking"], "nobody walks while the time stands still")
	scene["keys"][1]["places"]["actor-2"]["go"] = "slide"
	now = GameCutscenes.state(scene, "actor-2", 60)
	check.call(now["moving"] and not now["walking"], "sliding moves without steps")
	scene["keys"][1]["places"]["actor-2"]["go"] = "cut"
	check.call(GameCutscenes.state(scene, "actor-2", 119)["pos"].x == 356.0 and GameCutscenes.state(scene, "actor-2", 120)["pos"].x == 200.0, "or they are there at once")


func test_changing_keyframes() -> void:
	var scene: Dictionary = _game()["definition"]["cutscenes"][0]
	var keys: Array = scene["keys"]
	check.call(GameCutscenes.add_key(scene, 61) == 1 and keys[1]["at"] == 60, "a new keyframe stands on a tenth of a second")
	check.call(keys[1]["places"]["actor-2"]["x"] == 278 and keys[1]["places"]["actor-2"]["face"] == "left", "and everyone is where they were at that moment")
	check.call(GameCutscenes.add_key(scene, 60) == 2 and keys[2]["at"] == 66, "two never share a time")
	GameCutscenes.remove_key(scene, 2)
	check.call(GameCutscenes.move_key(scene, 1, 240) == 2 and keys[2]["at"] == 240 and keys[1]["at"] == 120, "a keyframe can move past another one")
	check.call(GameCutscenes.move_key(scene, 0, 100) == 0 and keys[0]["at"] == 0, "the first one stays at the start")
	GameCutscenes.remove_key(scene, 0)
	check.call(keys.size() == 2 and keys[0]["at"] == 0 and keys[1]["at"] == 120, "without the first one, the second is the start")
	GameCutscenes.remove_key(scene, 0)
	GameCutscenes.remove_key(scene, 0)
	check.call(keys.size() == 1, "one is always left")


func test_a_place_holds() -> void:
	var scene: Dictionary = _game()["definition"]["cutscenes"][0]
	GameCutscenes.add_key(scene, 180)
	var place := func(i): return scene["keys"][i]["places"]["actor-1"]
	GameCutscenes.set_place(scene, 0, "actor-1", {"x": 100, "y": 210})
	check.call(place.call(1)["x"] == 100 and place.call(2)["x"] == 100, "someone who stayed there goes along")
	GameCutscenes.set_place(scene, 1, "actor-1", {"x": 150, "pose": "win"})
	check.call(place.call(0)["x"] == 100 and place.call(2)["x"] == 150 and place.call(2)["pose"] == "win", "but not in the keyframes before")
	GameCutscenes.set_place(scene, 0, "actor-1", {"x": 40, "face": "left"})
	check.call(place.call(1)["x"] == 150 and place.call(2)["face"] == "left", "each part holds until it was changed")


func test_copy_and_paste() -> void:
	var def: Dictionary = _game()["definition"]
	var scene: Dictionary = def["cutscenes"][0]
	var copied := GameCutscenes.copy_key(scene, 1)
	GameCutscenes.paste_key(scene, 0, copied)
	check.call(scene["keys"][0]["places"]["actor-2"]["x"] == 200 and scene["keys"][0]["boxes"] == scene["keys"][1]["boxes"], "places and boxes come along")
	scene["keys"][0]["boxes"].clear()
	check.call(scene["keys"][1]["boxes"].size() == 1, "the copy is its own")
	GameCutscenes.add(def)
	var other: Dictionary = def["cutscenes"][1]
	GameCutscenes.add_actor(other, "slasher")
	GameCutscenes.add_actor(other, "thug")
	GameCutscenes.paste_key(other, 1, copied)
	var places: Dictionary = other["keys"][1]["places"]
	check.call(places["actor-3"]["x"] == 200 and places["actor-2"]["x"] != 200, "in another cutscene, the same character takes the place")
	check.call(other["keys"][1]["boxes"][0]["actions"][0]["params"]["who"] == "actor-3", "and says the same")
	GameCutscenes.remove_actor(other, "actor-3")
	check.call(other["keys"][1]["boxes"][0]["actions"][0]["params"]["who"] == GameCutscenes.NARRATOR, "what someone said is kept when they leave")
	check.call(GameCutscenes.check_shape(def).is_empty() and GameCutscenes.check(def).is_empty(), "nothing broke")


# --- Format ---------------------------------------------------------------------------

func test_format() -> void:
	var doc := _game()
	_prepared(doc)
	var old := doc.duplicate(true)
	old["definition"].erase("cutscenes")
	old["definition"]["rules"] = old["definition"]["rules"].slice(0, -2)
	old["format_version"] = 16
	var up := ArcadeFormat.prepare(old)
	check.call(up.ok() and up.to_version == ArcadeFormat.CURRENT_VERSION, "older games open: %s" % up.errors)
	var broken := func(change: Callable) -> bool:
		var copy := doc.duplicate(true)
		change.call(copy["definition"]["cutscenes"][0], copy["definition"])
		return not ArcadeFormat.prepare(copy).ok()
	check.call(broken.call(func(s, _d): s["keys"][0]["at"] = 6), "the first keyframe has to be at the start")
	check.call(broken.call(func(s, _d): s["keys"][1]["places"].erase("actor-1")), "everyone needs a place")
	check.call(broken.call(func(s, _d): s["keys"][1]["places"]["actor-1"]["x"] = 5000), "on or beside the screen")
	check.call(broken.call(func(s, _d): s["cast"][1]["who"] = "nobody"), "who has to be in the game")
	check.call(broken.call(func(s, _d): s["keys"][1]["boxes"][0]["actions"][0]["params"]["who"] = "actor-9"), "speakers have to be in the cast")
	check.call(broken.call(func(s, _d): s["keys"][1]["boxes"][0]["actions"][0]["params"]["text"] = " "), "and say something")
	check.call(broken.call(func(s, _d): s["keys"][1]["boxes"][0]["actions"][1]["params"]["switch"] = "switch-9"), "switches have to exist")
	check.call(broken.call(func(s, _d): s["keys"][1]["boxes"].append(_box([_do("win_game")]))), "boxes only do what cutscenes can")
	check.call(broken.call(func(_s, d): d["cutscenes"] = []), "a rule cannot play a cutscene that is gone")
	check.call(broken.call(func(_s, d): d["cutscenes"] = "x"), "and the list has to be one")
	var flying := ArcadeFormat.new_document("Fly", ScrollFrame.UP)
	flying["definition"]["cutscenes"] = doc["definition"]["cutscenes"]
	check.call(not ArcadeFormat.prepare(flying).ok(), "cutscenes are for beat 'em ups")
	var unused := doc.duplicate(true)
	unused["definition"]["rules"] = unused["definition"]["rules"].slice(0, -2)
	check.call("\n".join(ArcadeFormat.hints(ArcadeFormat.prepare(unused).document["definition"])).contains("Cutscene 1"), "a hint tells about a cutscene that never plays")


func test_parts_of_the_game_that_go() -> void:
	var def: Dictionary = _game()["definition"]
	var npc := GameNpcs.add(def)
	GameCutscenes.add_actor(def["cutscenes"][0], npc)
	GameNpcs.remove(def, npc)
	check.call(def["cutscenes"][0]["cast"].size() == 2 and GameCutscenes.check_shape(def).is_empty(), "an NPC that is gone leaves the cast")


# --- In the game ----------------------------------------------------------------------

func test_plays_in_the_game() -> void:
	var rt := _runtime(_prepared(_game()))
	check.call(rt.scene != null, "the scene is there before the level shows")
	var start := rt.sim.tick
	check.call(_until(rt, func(): return rt.scene.talk != null) >= 120, "it takes two seconds until someone speaks")
	check.call(rt.scene.body("actor-2").get_center().x == 200.0 and rt.scene.talk.line()["name"] == "Rocco", "who walked in")
	check.call(not rt.sim.switches.has("switch-1"), "the switch comes after the first line")
	var at := rt.scene.tick
	for i in 200:
		rt.step_once({})
	check.call(rt.scene.tick == at and rt.scene.talk.line()["text"] == "Hey, you!", "time waits for the reader")
	_press(rt)
	check.call(rt.sim.switches.has("switch-1") and rt.scene.talk.line()["text"] == "Me?", "actions run one after the other")
	check.call(rt.sim.tick == start and rt.sim.score == 0, "the game stands still")
	_press(rt)
	check.call(_until(rt, func(): return rt.scene == null, 60) > 0, "it ends after the last keyframe")
	check.call(rt.sim.score == 50, "a rule notices the end")
	rt.step_once({})
	check.call(rt.sim.tick > start, "and the game goes on")
	# Once in a game.
	rt.sim._actions()["play_cutscene"].call({"cutscene": "cutscene-1"}, {})
	rt.step_once({})
	rt.step_once({})
	check.call(rt.scene == null and rt.sim.score == 100, "it does not show again, but rules after it still run")
	rt.restart()
	rt.start()
	rt.set_physics_process(false)
	check.call(rt.scene != null, "a new game shows it again")
	rt.unload()
	rt.queue_free()


func test_skipping() -> void:
	var doc := _game()
	var scene: Dictionary = doc["definition"]["cutscenes"][0]
	GameCutscenes.add_key(scene, 300)
	scene["keys"][2]["boxes"] = [_box([_do("set_var", {"var": "met", "value": 3})])]
	var rt := _runtime(_prepared(doc))
	for i in CutsceneView.SKIP_TICKS - 1:
		rt.step_once({"jump": true})
	rt.step_once({})
	check.call(rt.scene.tick < 60 and rt.scene._fade_out < 0, "a short press skips nothing")
	for i in CutsceneView.SKIP_TICKS + CutsceneView.FADE:
		rt.step_once({"jump": true})
	check.call(rt.scene == null and rt.sim.score == 50, "holding jump ends the scene")
	check.call(rt.sim.switches.has("switch-1") and rt.sim.interpreter.variables["met"] == 3, "and what it changes in the game still happens")
	rt.queue_free()


func test_conditions_and_every_time() -> void:
	var doc := _game()
	var def: Dictionary = doc["definition"]
	var scene: Dictionary = def["cutscenes"][0]
	scene["once"] = false
	scene["keys"][1]["boxes"].push_front(_box([_say(GameCutscenes.NARRATOR, "Again.")], _do("switch_is", {"switch": "switch-1", "state": "on"})))
	var rt := _runtime(_prepared(doc))
	_until(rt, func(): return rt.scene.talk != null)
	check.call(rt.scene.talk.line()["text"] == "Hey, you!", "a box with a condition that is not true does nothing")
	rt.scene.skip()
	_until(rt, func(): return rt.scene == null)
	rt.sim._actions()["play_cutscene"].call({"cutscene": "cutscene-1"}, {})
	rt.step_once({})
	rt.step_once({})
	check.call(rt.scene != null, "one that plays every time shows again")
	_until(rt, func(): return rt.scene.talk != null)
	check.call(rt.scene.talk.line()["text"] == "Again.", "and now the condition is true")
	rt.queue_free()


func test_a_game_with_levels() -> void:
	var doc := _game()
	var def: Dictionary = doc["definition"]
	var second := GameLevels.add(def)
	check.call(GameCutscenes.of(def).size() == 1, "cutscenes are the whole game's")
	var rt := _runtime(_prepared(doc))
	check.call(rt.scene != null and rt.definition["cutscenes"].size() == 1 and second != "", "they play in a game with levels")
	rt.queue_free()


# --- Fights and what is behind the walls ----------------------------------------------

## An NPC against five enemies who come in from the right, and the player beside them.
static func _horde() -> Dictionary:
	var doc := _game()
	var def: Dictionary = doc["definition"]
	var npc := GameNpcs.add(def)
	var scene: Dictionary = def["cutscenes"][0]
	scene["keys"][1]["boxes"] = []
	scene["keys"][1]["at"] = 360
	GameCutscenes.set_place(scene, 0, "actor-1", {"x": 40, "y": 190})
	GameCutscenes.add_actor(scene, npc)
	GameCutscenes.set_place(scene, 0, "actor-3", {"x": 130, "y": 190})
	for i in 4:
		GameCutscenes.add_actor(scene, ["thug", "slasher", "brute", "thrower"][i])
		GameCutscenes.set_place(scene, 0, "actor-%d" % (i + 4), {"x": 230 + i * 20, "y": 170 + i * 15, "face": "left"})
	GameCutscenes.set_fight(scene, 0, {"teams": [["actor-3"], ["actor-2", "actor-4", "actor-5", "actor-6", "actor-7"]], "winner": "first", "losers": "lie"})
	return doc


func test_a_fight_ends_as_wanted() -> void:
	for teams in [[["actor-3"], ["actor-2", "actor-4", "actor-5", "actor-6", "actor-7"]], [["actor-1", "actor-3"], ["actor-4", "actor-5", "actor-6"]], [["actor-1", "actor-2", "actor-3"], ["actor-4"]]]:
		for winner in CutsceneFight.WINNERS:
			for how in CutsceneFight.LOSERS:
				for long in [360, 60, 6]:
					_check_fight(teams, winner, how, long)


func _check_fight(teams: Array, winner: String, how: String, long: int) -> void:
	var name := "%s, %s, %s, %d ticks" % [teams, winner, how, long]
	var doc := _horde()
	var scene: Dictionary = doc["definition"]["cutscenes"][0]
	scene["keys"][1]["at"] = long
	GameCutscenes.set_fight(scene, 0, {"teams": teams.duplicate(true), "winner": winner, "losers": how})
	check.call(GameCutscenes.check_shape(doc["definition"]).is_empty(), "the outcome is in order: " + name)
	var lost := CutsceneFight.losers(scene["keys"][0]["fight"])
	var hits: Array = CutsceneFight.plan(scene, 0)["hits"]
	check.call(hits.filter(func(h): return h["heavy"]).size() == lost.size(), "one hit decides it for each loser: " + name)
	var smooth := true
	var early := false
	for id in teams[0] + teams[1]:
		var before := GameCutscenes.spot(scene["keys"][0]["places"][id])
		for t in range(0, long):
			var now := GameCutscenes.state(scene, id, t)
			if long == 360 and now["pos"].distance_to(before) > 13.0:
				smooth = false
			before = now["pos"]
			early = early or (now["pose"] in ["fall", "lie"] and not id in lost)
		var end: Dictionary = scene["keys"][1]["places"][id]
		var last := GameCutscenes.state(scene, id, long - 0.01)
		if long >= 60:
			check.call(id in lost and how == "run" or last["pos"].distance_to(GameCutscenes.spot(end)) < 14.0 or long == 60, "%s ends where the next keyframe says: %s, %s" % [id, last["pos"], name])
		if id in lost:
			check.call(end["pose"] == "lie" if how == "lie" else end["x"] in [GameCutscenes.OFF_LEFT, GameCutscenes.OFF_RIGHT], "losers lie or are gone: " + name)
	check.call(smooth, "nobody jumps about: " + name)
	check.call(not early, "only losers go down: " + name)


func test_a_fight_follows_changes() -> void:
	var doc := _horde()
	var scene: Dictionary = doc["definition"]["cutscenes"][0]
	var keys: Array = scene["keys"]
	var ready := _prepared(doc)
	check.call(CutsceneFight.plan(ready["definition"]["cutscenes"][0], 0)["hits"].size() == CutsceneFight.plan(scene, 0)["hits"].size(), "a saved game shows the same fight")
	var before: Dictionary = keys[1]["places"]["actor-4"].duplicate()
	GameCutscenes.set_place(scene, 0, "actor-3", {"x": 100})
	check.call(keys[1]["places"]["actor-4"]["x"] == before["x"] - 30, "losers fall where the fight is")
	check.call(["actor-2", "actor-4", "actor-5", "actor-6", "actor-7"].all(func(id): return keys[1]["places"][id]["x"] > 100), "and not on somebody who is protected")
	GameCutscenes.set_place(scene, 1, "actor-4", {"x": 300})
	GameCutscenes.set_place(scene, 0, "actor-3", {"x": 130})
	check.call(keys[1]["places"]["actor-4"]["x"] == 300, "unless the maker moved them")
	check.call(GameCutscenes.add_key(scene, 180) == 1 and keys[0]["fight"]["winner"] == "none" and keys[1]["fight"]["winner"] == "first", "a keyframe in the middle is a break in the fight")
	check.call(keys[1]["places"]["actor-5"]["pose"] == "idle" and GameCutscenes.check_shape(doc["definition"]).is_empty(), "everyone still stands there")
	GameCutscenes.remove_key(scene, 1)
	check.call(keys.size() == 2 and keys[0]["fight"]["winner"] == "first", "without it, the fight is whole again")
	var copied := GameCutscenes.copy_key(scene, 0)
	GameCutscenes.set_fight(scene, 0, {})
	check.call(not keys[0].has("fight") and keys[1]["places"]["actor-5"]["pose"] == "stand" and keys[1]["places"]["actor-4"]["x"] == 300, "no fight, no losers")
	GameCutscenes.paste_key(scene, 0, copied)
	check.call(keys[0]["fight"]["teams"][1].size() == 5 and keys[1]["places"]["actor-5"]["pose"] == "lie", "a fight can be copied")
	for id in ["actor-2", "actor-4", "actor-5", "actor-6"]:
		GameCutscenes.remove_actor(scene, id)
	check.call(keys[0]["fight"]["teams"][1] == ["actor-7"], "whoever leaves the cast leaves the fight")
	GameCutscenes.set_layer(scene, "actor-7", "sky")
	check.call(not keys[0].has("fight") and keys[1]["places"]["actor-7"]["pose"] == "stand", "nobody fights behind the walls")
	check.call(GameCutscenes.check_shape(doc["definition"]).is_empty(), "nothing broke")


func test_broken_fights() -> void:
	var good := _horde()
	check.call(ArcadeFormat.prepare(good).ok(), "a fight is part of the format")
	for change in [{"winner": "x"}, {"losers": 3}, {"teams": [["actor-3"]]}, {"teams": [["actor-3"], []]}, {"teams": [["actor-3"], ["actor-3"]]}, {"teams": [["actor-3"], ["actor-99"]]}]:
		var copy := good.duplicate(true)
		copy["definition"]["cutscenes"][0]["keys"][0]["fight"].merge(change, true)
		check.call(not ArcadeFormat.prepare(copy).ok(), "not with %s" % change)
	var copy := good.duplicate(true)
	copy["definition"]["cutscenes"][0]["cast"][0]["layer"] = "moon"
	check.call(not ArcadeFormat.prepare(copy).ok(), "layers have to exist")
	copy = good.duplicate(true)
	copy["definition"]["cutscenes"][0]["cast"][2]["layer"] = "sky"
	check.call(not ArcadeFormat.prepare(copy).ok(), "nobody fights from behind the walls")


func test_a_fight_in_the_game() -> void:
	var rt := _runtime(_prepared(_horde()))
	var heard := []
	rt.scene.moment.connect(func(id): heard.append(id))
	var hits: Array = CutsceneFight.plan(rt.definition["cutscenes"][0], 0)["hits"]
	check.call(_until(rt, func(): return rt.scene == null) > 0, "it plays to the end")
	check.call(heard.count("heavy_hit") == 5 and heard.count("enemy_down") == 5 and heard.count("hit") == hits.size() - 5, "every hit is heard once: %s" % [heard])
	rt.queue_free()


func test_behind_the_walls() -> void:
	var scene: Dictionary = _game()["definition"]["cutscenes"][0]
	GameCutscenes.set_layer(scene, "actor-2", "sky")
	check.call(scene["keys"][1]["places"]["actor-2"]["go"] == "slide", "nobody walks in the sky")
	GameCutscenes.set_layer(scene, "actor-2", "street")
	check.call(not scene["cast"][1].has("layer"), "and back")


func test_a_fight_in_the_studio() -> void:
	var editor := await _editor()
	var studio: CutsceneStudio = editor._cutscene_studio
	editor._cutscenes.add_scene()
	var scene: Dictionary = editor.document["definition"]["cutscenes"][0]
	studio.add_actor({"who": "thug"})
	studio.add_actor({"who": "brute"})
	studio.open_key(1)
	studio.add_fight()
	check.call(scene["keys"].size() == 3 and scene["keys"][1]["fight"]["teams"] == [["actor-1"], ["actor-2", "actor-3"]], "the player against the enemies, until a new keyframe")
	studio._set_team("actor-1", "")
	check.call(scene["keys"][1]["fight"]["teams"][0] == ["actor-1"], "a team is never empty")
	studio._set_team("actor-3", "0")
	studio._set_team("actor-1", "")
	studio._change_fight({"winner": "second"})
	check.call(scene["keys"][1]["fight"]["teams"] == [["actor-3"], ["actor-2"]] and scene["keys"][2]["places"]["actor-3"]["pose"] == "lie" and scene["keys"][2]["places"]["actor-2"]["pose"] == "stand", "the maker picks teams and the outcome")
	await root.get_tree().process_frame
	check.call(editor._validate().is_empty(), "it is in order: %s" % editor._validate())
	studio.show_time(200)
	studio.play()
	for i in 400:
		studio._physics_process(0.0)
		if not studio.is_playing():
			break
	check.call(not studio.is_playing(), "the preview plays it")
	editor.queue_free()
	await root.get_tree().process_frame


# --- Several parts --------------------------------------------------------------------

## The cutscene of _game goes on in the harbor and then on a rooftop.
static func _journey() -> Dictionary:
	var doc := _game()
	var def: Dictionary = doc["definition"]
	for look in ["harbor", "rooftop"]:
		var scene := GameCutscenes.find(def, GameCutscenes.add_part(def, "cutscene-1"))
		scene["look"] = look
		scene["keys"][1]["boxes"] = [_box([_do("set_var", {"var": look, "value": 1})])]
	return doc


func test_parts() -> void:
	var def: Dictionary = _journey()["definition"]
	var ids := func(id): return GameCutscenes.parts(def, id).map(func(s): return s["id"])
	check.call(ids.call("cutscene-2") == ["cutscene-1", "cutscene-2", "cutscene-3"], "parts follow each other")
	check.call(GameCutscenes.find(def, "cutscene-2")["cast"].size() == 2 and GameCutscenes.find(def, "cutscene-2")["keys"][0]["places"]["actor-2"]["x"] == 200, "whoever was there is in the next part")
	check.call(GameCutscenes.hints([def]).is_empty(), "a rule for the first one is enough")
	check.call(GameCutscenes.can_follow(def, "cutscene-3").is_empty(), "nothing can follow itself")
	GameCutscenes.remove(def, "cutscene-2")
	check.call(ids.call("cutscene-3") == ["cutscene-1", "cutscene-3"] and GameCutscenes.check_shape(def).is_empty(), "without the middle, the rest still belongs together")
	var last := GameCutscenes.find(def, "cutscene-3")
	last["keys"][-1]["places"]["actor-2"]["pose"] = "lie"
	check.call(GameCutscenes.find(def, GameCutscenes.add_part(def, "cutscene-1"))["cast"].size() == 1, "whoever lies on the floor stays behind")


func test_broken_parts() -> void:
	_prepared(_journey())
	for next in [3, {}, {"scene": "cutscene-9", "how": "fade"}, {"scene": "cutscene-3", "how": "x"}, {"scene": "cutscene-1", "how": "fade"}, {"scene": "cutscene-2", "how": "cut"}]:
		for at in [0, 2]:
			var doc := _journey()
			doc["definition"]["cutscenes"][at]["next"] = next
			if at == 0 and next is Dictionary and next.get("scene") == "cutscene-2":
				continue
			check.call(not ArcadeFormat.prepare(doc).ok(), "not with %s in part %d" % [next, at + 1])


func test_parts_in_the_game() -> void:
	var doc := _journey()
	doc["definition"]["cutscenes"][1]["next"]["how"] = "cut"
	var rt := _runtime(_prepared(doc))
	_until(rt, func(): return rt.scene.talk != null)
	_press(rt)
	_press(rt)
	check.call(_until(rt, func(): return rt.scene.scene()["look"] == "harbor", 60) > 0 and rt.scene._fade_in > 0, "the second part comes out of the dark")
	check.call(rt.sim.score == 0, "the scene is not over yet")
	check.call(_until(rt, func(): return rt.scene.scene()["look"] == "rooftop", 300) >= 120 and rt.scene._fade_in == 0, "or follows at once")
	check.call(_until(rt, func(): return rt.scene == null, 300) >= 120, "it ends after the last part")
	check.call(rt.sim.score == 50 and rt.sim.interpreter.variables["rooftop"] == 1, "a rule notices it once")
	rt.queue_free()
	rt = _runtime(_prepared(doc))
	for i in CutsceneView.SKIP_TICKS + CutsceneView.FADE + 1:
		rt.step_once({"jump": true})
	check.call(rt.scene == null and rt.sim.score == 50, "skipping skips every part")
	check.call(rt.sim.interpreter.variables.get("harbor") == 1 and rt.sim.interpreter.variables.get("rooftop") == 1, "but what they change happens")
	rt.queue_free()


func test_parts_in_the_studio() -> void:
	var editor := await _editor()
	var studio: CutsceneStudio = editor._cutscene_studio
	editor._cutscenes.add_scene()
	studio.add_part()
	var def: Dictionary = editor.document["definition"]
	check.call(studio.open_id() == "cutscene-2" and not studio._once.visible and not studio._starts.visible, "a new part opens, and only the first has to be played")
	studio.pick_stage({"look": "harbor"})
	editor._cutscenes.add_scene()
	studio.append_scene("cutscene-1")
	await root.get_tree().process_frame
	check.call(GameCutscenes.parts(def, "cutscene-1").size() == 3 and GameCutscenes.parts(def, "cutscene-1")[0]["id"] == "cutscene-3", "a cutscene that is there can follow")
	check.call(editor._cutscenes._rows.get_child_count() == 3 and editor._validate().is_empty(), "it is in order: %s" % editor._validate())
	studio.play()
	var seen := {}
	for i in 1200:
		studio._physics_process(0.0)
		seen[studio._timeline.scene["id"]] = true
		if not studio.is_playing():
			break
	check.call(not studio.is_playing() and seen.size() == 3 and studio._timeline.scene["id"] == "cutscene-3", "the preview plays all parts and comes back: %s" % [seen.keys()])
	studio._set_link(GameCutscenes.find(def, "cutscene-3"), "")
	await root.get_tree().process_frame
	check.call(GameCutscenes.parts(def, "cutscene-3").size() == 1, "parts can be taken apart")
	editor.queue_free()
	await root.get_tree().process_frame


# --- CutSceneStudio -------------------------------------------------------------------

func _editor() -> Control:
	var editor: Control = EDITOR.new()
	editor.size = Vector2(1280, 720)
	root.add_child(editor)
	await root.get_tree().process_frame
	editor._new_document(ScrollFrame.WALK)
	return editor


static func _mouse(control: Control, at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = at
	control._gui_input(event)


static func _drag(control: Control, from: Vector2, to: Vector2) -> void:
	_mouse(control, from, true)
	for part in [0.5, 1.0]:
		var event := InputEventMouseMotion.new()
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
		event.position = from.lerp(to, part)
		event.relative = (to - from) / 2.0
		control._gui_input(event)
	_mouse(control, to, false)


func test_the_studio() -> void:
	var editor := await _editor()
	var studio: CutsceneStudio = editor._cutscene_studio
	check.call(editor._cutscenes.visible, "beat 'em ups have cutscenes")
	editor._cutscenes.add_scene()
	check.call(studio.is_visible_in_tree() and not editor._body.visible, "a new one opens in CutSceneStudio")
	await root.get_tree().process_frame
	var def: Dictionary = editor.document["definition"]
	var scene: Dictionary = def["cutscenes"][0]
	studio.add_actor({"who": "thug"})
	check.call(studio._actor == "actor-2", "someone new is selected")
	var stage := studio._stage
	var feet := func(actor): return stage.to_control(GameCutscenes.state(scene, actor, studio._tick)["pos"] - Vector2(0, 10))
	# Out of sight in the first keyframe, on the stage in the last one.
	studio.open_key(1)
	_drag(stage, feet.call("actor-2"), stage.to_control(Vector2(220, 190)))
	check.call(scene["keys"][1]["places"]["actor-2"]["x"] == 220 and scene["keys"][1]["places"]["actor-2"]["y"] == 200, "dragging changes the place in this keyframe: %s" % scene["keys"][1]["places"]["actor-2"])
	studio.open_key(0)
	_drag(stage, feet.call("actor-2"), stage.to_control(Vector2(900, 190)))
	check.call(scene["keys"][0]["places"]["actor-2"]["x"] == 320 + GameCutscenes.WING, "no further than beside the screen")
	check.call(editor._validate().is_empty(), "it is in order: %s" % editor._validate())
	# Time.
	var line := studio._timeline
	_mouse(line, Vector2(line.x_of(60), CutsceneTimeline.TRACK), true)
	_mouse(line, Vector2(line.x_of(60), CutsceneTimeline.TRACK), false)
	check.call(studio._key == -1 and absf(studio._tick - 60) < 2, "a click on the timeline shows that moment")
	_drag(stage, feet.call("actor-1"), feet.call("actor-1") + Vector2(0, -20))
	check.call(scene["keys"].size() == 3 and studio._key == 1, "moving someone there makes a keyframe")
	_drag(line, Vector2(line.x_of(120), CutsceneTimeline.TRACK), Vector2(line.x_of(300), CutsceneTimeline.TRACK))
	check.call(scene["keys"][2]["at"] == 300 and studio._key == 2, "keyframes can be dragged to another time: %s" % scene["keys"][2]["at"])
	# Boxes.
	await studio.add_box()
	var box: Dictionary = scene["keys"][2]["boxes"][0]
	check.call(box["actions"][0]["params"]["who"] == "actor-1", "a new box lets the selected one speak")
	var row: RuleRow = studio._inspector.find_children("*", "RuleRow", true, false)[0]
	var field: TextEdit = row.find_children("*", "TextEdit", true, false)[0]
	field.text = "x".repeat(200)
	field.text_changed.emit()
	check.call(box["actions"][0]["params"]["text"].length() == GameStory.MAX_TEXT, "what is said has a limit")
	studio.copy_key()
	studio.open_key(1)
	studio.paste_key()
	check.call(scene["keys"][1]["boxes"] == scene["keys"][2]["boxes"] and scene["keys"][1]["places"] == scene["keys"][2]["places"], "copy and paste")
	studio.remove_key()
	check.call(scene["keys"].size() == 2, "delete")
	# Rules.
	check.call(studio._starts.visible, "nothing plays it yet")
	studio._starts.pressed.emit()
	check.call(not studio._starts.visible and def["rules"][-1]["actions"][0]["params"]["cutscene"] == "cutscene-1", "one click adds the rule")
	# Preview.
	studio.play()
	for i in 700:
		studio._physics_process(0.0)
		stage.pressed = stage.view.talk != null and i % 2 == 0
		if not studio.is_playing():
			break
	check.call(not studio.is_playing() and studio._tick == 0.0, "the preview plays to the end and goes back")
	editor._close_cutscene()
	check.call(editor._body.visible, "and back to the level")
	check.call(editor._validate().is_empty(), "the game is in order: %s" % editor._validate())
	editor._cutscenes.remove_scene("cutscene-1")
	check.call(not def.has("cutscenes") and not editor._validate().is_empty(), "the rule of a removed cutscene is a problem")
	editor.queue_free()
	await root.get_tree().process_frame


func test_other_games_have_none() -> void:
	var editor := await _editor()
	editor._new_document(ScrollFrame.UP)
	check.call(not editor._cutscenes.visible, "scrolling shooters have no cutscenes yet")
	editor.queue_free()
	await root.get_tree().process_frame


func test_own_sprites_in_the_cast() -> void:
	var editor := await _editor()
	var sprite := SpriteFormat.new_sprite("Parrot")
	var drawing := SpriteFormat.new_image(16, 16)
	drawing.fill(Color.GREEN)
	SpriteFormat.set_images(sprite, [drawing])
	editor._sprite_panel._saved = [sprite]
	var studio: CutsceneStudio = editor._cutscene_studio
	editor._cutscenes.add_scene()
	studio.add_actor(studio._people()[-1])
	var doc: Dictionary = editor.document
	var actor: Dictionary = doc["definition"]["cutscenes"][0]["cast"][-1]
	check.call(actor["who"] == sprite["sprite_id"] and doc["assets"]["sprites"].has(sprite["sprite_id"]), "a sprite can play a part and travels with the game")
	check.call(studio._stage.view.body(actor["id"]).size == Vector2(16, 16) and studio.label_of(actor) == "Parrot", "it is as big as it was drawn")
	check.call(editor._validate().is_empty(), "the game is in order: %s" % editor._validate())
	studio.remove_actor(actor["id"])
	check.call(not doc.get("assets", {}).get("sprites", {}).has(sprite["sprite_id"]), "a sprite nothing uses is dropped")
	# An NPC with a part is in the game without a place on the map.
	var npc := GameNpcs.add(doc["definition"])
	check.call(not GameNpcs.hints([doc["definition"]]).is_empty(), "an NPC who is nowhere gets a hint")
	studio.add_actor({"who": npc})
	check.call(GameNpcs.hints([doc["definition"]]).is_empty(), "but not one in a cutscene")
	editor.queue_free()
	await root.get_tree().process_frame
