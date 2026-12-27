extends RefCounted
## The OFF AIR teaser: its design, and that nobody can get lost between the
## worlds when a quest sends the player back.

const GAME := "res://teasers/off_air/off-air.gwgame"

var _check: Callable


func run(check: Callable, _root: Node, name: Callable) -> void:
	_check = check
	name.call("off_air_design")
	var errors := PackedStringArray()
	var result := ArcadeFormat.prepare(GamePackage.read_file(GAME, errors))
	_check.call(errors.is_empty() and result.ok(), "the game is valid: %s %s" % [" ".join(errors), " ".join(result.errors)])
	if not result.ok():
		return
	_check.call(not result.was_migrated(), "saved at the current format")
	var def: Dictionary = result.document["definition"]
	_check.call(ArcadeFormat.hints(def).is_empty(), "no editor hints: %s" % ", ".join(ArcadeFormat.hints(def)))
	_check.call(GameLevels.list(def).size() == 21, "it has 21 levels")
	var song: Dictionary = result.document["assets"]["songs"]["oa-megacity"]
	for level in GameLevels.all(def):
		_check.call(level["music"]["start_section"] in SongFormat.section_names(song), "the song has %s" % level["music"]["start_section"])
	name.call("off_air_quests")
	# What the player brings, the level, the door that opens then, and where it leads.
	_test_door(def, "oa0", "shop", {"under": 1.0}, "shopkey", "r0")
	_test_door(def, "u0", "train-a", {"under": 1.0, "fused": 1.0}, "fuse", "u1")
	_test_door(def, "oa3", "yard", {"works": 1.0}, "pass", "r1")
	_test_door(def, "h0", "lift-a", {"works": 1.0, "fueled": 1.0}, "fuel", "h1")
	_test_door(def, "oa6", "letters", {"train": 1.0}, "badge", "r2")
	# The rooms and the starts of the quests lead where the player has to go.
	for way in [["u0", "oa0"], ["r0", "u0"], ["h0", "oa3"], ["r1", "h0"], ["r2", "u2"]]:
		_check.call(GameLevels.next_of(def, way[0]) == way[1], "%s leads to %s" % way)
	# Stairs down open for a player who came back, in each level where one can stray.
	for back in [["oa0", "under"], ["oa1", "under"], ["oa3", "works"], ["oa4", "works"], ["oa6", "train"], ["oa7", "train"]]:
		var first := _sim(def, back[0], {}, {})
		_check.call(not _exit(first, "down-a")["open"], "%s: no way down the first time" % back[0])
		var again := _sim(def, back[0], {back[1]: 1.0}, {})
		_check.call(_exit(again, "down-a")["open"], "%s: a way down when coming back" % back[0])

	name.call("off_air_people")
	for giver in [["u0", "odile", "shopkey", "oa0", "under"], ["h0", "wren", "pass", "oa3", "works"]]:
		var sim := _sim(def, giver[0], {}, {})
		_meet(sim, giver[1])
		_check.call(sim.items.get(giver[2], 0) == 1, "%s gives the %s" % [giver[1], giver[2]])
		_check.call(_sim(def, giver[3], {giver[4]: 1.0}, {}).items.get(giver[2], 0) == 1, "%s: the %s is there for whoever ran past" % [giver[3], giver[2]])
	var shop := _sim(def, "r0", {"under": 1.0}, {"shopkey": 1})
	var lives := shop.player_lives
	_meet(shop, "dial")
	_check.call(shop.items.get("fuse", 0) == 1 and shop.items.get("shopkey", 0) == 0 and shop.player_lives == lives + 1, "Dial takes the key for the fuse and a life")
	shop = _sim(def, "r0", {"under": 1.0}, {"shopkey": 1})
	shop.npcs.hurt(shop, shop.npcs.list[0], 999, "enemies")
	_check.call(shop.items.get("fuse", 0) == 1 and shop.player_lives == lives and shop.interpreter.variables.get("fused", 0) == 1, "without him there is still the fuse")
	var back := _sim(def, "u0", {"under": 1.0, "fused": 1.0}, {"fuse": 1})
	_meet(back, "odile")
	_check.call(back.items.get("fuse", 0) == 0 and back.is_free(_exit(back, "train-a")), "Odile starts the train with the fuse")

	name.call("off_air_codes")
	var codes := {}
	for level in GameLevels.list(def):
		_check.call(level["id"] in OffAirCode.LEVELS, "%s has codes" % level["id"])
		for quest in OffAirCode.Quest.size():
			for tape in OffAirCode.Tape.size():
				var tapes := (quest * 5 + tape * 3) % 16
				var from := OffAirCode._start(level["id"], quest, tape, tapes, quest % 5, tape % 2, quest % 5, tape)
				var code := OffAirCode.encode(level["id"], from["carried"])
				codes[code] = true
				if OffAirCode.decode(code) != from:
					_check.call(false, "%s: the code brings back %s" % [code, from])
	_check.call(codes.size() == OffAirCode.LEVELS.size() * OffAirCode.Quest.size() * OffAirCode.Tape.size(), "no two codes are the same")
	_check.call(OffAirCode.decode(codes.keys()[7].to_lower()) == OffAirCode.decode(codes.keys()[7]), "small letters work, too")
	for code in codes.keys().slice(0, 200):
		var misread: String = code.replace("8", "B").replace("5", "S").replace("2", "Z")
		if OffAirCode.decode(misread) != OffAirCode.decode(code):
			_check.call(false, "%s is read as %s" % [misread, code])
	for letter in OffAirCode.LETTERS:
		_check.call(OffAirCode.WHEEL.contains(letter), "%s can be entered" % letter)
	var wrong := 0
	for code in codes:
		for i in OffAirCode.LENGTH:
			var typo: String = code
			typo[i] = "C" if code[i] != "C" else "9"
			wrong += 0 if OffAirCode.decode(typo).is_empty() else 1
	_check.call(wrong < codes.size() * OffAirCode.LENGTH / 100, "typos are refused: %d got through" % wrong)
	for bad in ["", "CDF", "AAAAAA", "CDFGHJK"]:
		_check.call(OffAirCode.decode(bad).is_empty(), "'%s' is no code" % bad)
	for letter in OffAirCode.LETTERS:
		_check.call(OffAirBoard.GLYPHS.has(letter), "%s can be written on a wall" % letter)
	for level in GameLevels.all(def):
		_check.call(level["decor"].any(func(piece): return piece["sprite"].begins_with("oa-code-") and piece["x"] < 300), "a board hangs where %s starts" % level["segments"][0]["id"])


func _sim(def: Dictionary, id: String, variables: Dictionary, items: Dictionary) -> BrawlerSim:
	var level := GameLevels.level_definition(def, id)
	var sim := BrawlerSim.new()
	sim.carried = {"score": 0, "multiplier": 1.0, "lives": 3, "weapon": sim.weapon, "shield": 0, "variables": variables, "items": items}
	sim.last_level = false
	sim.setup(level, BlockCompiler.new(ShooterBlocks.library_for(level)).compile(level["rules"]).program)
	return sim


## Puts the player next to someone, with nobody left to fight.
func _meet(sim: BrawlerSim, npc: String) -> void:
	var them: Dictionary = sim.npcs.list.filter(func(n): return n["npc"] == npc)[0]
	sim.enemies.clear()
	sim._to_come.clear()
	sim.player_pos = them["pos"]
	sim.npcs._look_for_player(sim, them)


func _exit(sim: BrawlerSim, id: String) -> Dictionary:
	return sim.exits.filter(func(e): return e["id"] == id)[0]


func _test_door(def: Dictionary, id: String, door: String, variables: Dictionary, item: String, to: String) -> void:
	var locked := _sim(def, id, {}, {})
	_check.call(not locked.is_free(_exit(locked, door)), "%s: %s is locked without %s" % [id, door, item])
	var sim := _sim(def, id, variables, {item: 1})
	_check.call(sim.can_leave(_exit(sim, door)), "%s: %s opens with %s" % [id, door, item])
	_check.call(_exit(sim, door)["to"] == to, "%s: %s leads to %s" % [id, door, to])
