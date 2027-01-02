class_name ArcadeFormat
extends RefCounted
## Versioned game definition for the arcade studio's games (shooters, Wave
## Survival and beat 'em ups), with migrations.
##
## Version history:
##   1  First draft format: fixed points per enemy type ("points_per_enemy").
##   2  Scoring and game rules as block graphs ("rules"); field and scroll settings.
##   3  Enemy waves: "waves" list, and an optional "wave" id on each enemy.
##   4  Wave behaviour (movement path, shot pattern, speed, gap between
##      enemies, "on cue" waves sent by a rule) and the ship's starting weapon.
##   5  Music: "music" names the game's song (a TrackerStudio song stored in the
##      package's assets) and the section it starts with.
##   6  Bosses: the "boss" enemy type, the "strafe" movement path, and the boss
##      blocks (Boss arrives, Boss phase begins, Boss phase is, A boss is on
##      screen, Boss fires, Set boss attack, Set boss speed). Waves get a
##      "shot_speed" (percent of the normal enemy shot speed).
##   7  Terrain: the "blocks" list (steel, brick and spike blocks on a grid),
##      the "Block destroyed" event and "Ship has passed distance" condition.
##      Waves get "terrain" (stopped by blocks, or fly through them) and
##      "wait_at" (hold position until the ship passes this distance).
##   8  Sections: "sections" names groups of blocks, and a block can carry a
##      "section" id. Rules get "Section passed", "Section is" and "Section
##      was passed". Waves get "wait_section" (wait for a section to be passed).
##   9  Own types: "enemy_types" and "block_types" give a PixelStudio sprite a
##      role in this game. Each has a name, a sprite and the built-in type it
##      behaves like, and is used by its id like a built-in type. player.sprite
##      changes the ship's look. Sprites are in the package's assets.
##  10  Hitpoints: "enemy_hp" sets the hitpoints of enemy types (type id ->
##      number). Rules get "Each second an enemy is on screen", "Cooldown",
##      "Enemy health at most" and "Add hitpoints".
##  11  Sound effects: "sounds" gives the game's moments (shots, hits,
##      explosions) a sound, and optional loops for the background, the moving
##      ship and enemy types. Rules get "Play sound", "Set background sound"
##      and "Stop the background sound". Sounds are in the package's assets.
##  12  Music that keeps the beat: "Play music section" has a "switch" setting
##      (right away, or at the next beat, bar or end of the pattern).
##  13  Scroll direction: "field.scroll" is "up", or "right" for a side-scroller.
##      Everything else keeps its meaning in both: "x" runs across the flight
##      path and "at" along it. [ScrollFrame] turns the field for the screen.
##      Own enemy types can have a "width" (of their art) next to "height".
##  14  Wave Survival: a second genre (GENRE_SURVIVAL) with "field.scroll"
##      "none": one square map that never scrolls. Its waves have "groups" of
##      enemies that come in around the ship instead of enemies placed on a map,
##      "arena" holds its own settings and "player.aim" how the ship aims.
##      Scrolling shooters are unchanged. Two optional settings for every game:
##      "player.inertia" (the ship drifts on, "none" if missing) and
##      "background" (see [GameBackground], the standard one if missing).
##      In Wave Survival "player.turns" and "turns" of an own enemy type let
##      their sprite turn to where it faces (false if missing).
##  15  Beat 'em ups: a third genre (GENRE_BRAWLER) with "field.scroll" "walk".
##      "segments" are the parts of its stage, each with a look, a length and
##      waves; "props" are crates and barrels; "player" has health, a combo and
##      a special attack. See [BrawlerFormat]. Other games are unchanged.
##  16  Several levels: "levels" and "map" (see [GameLevels]) are only there in
##      games with more than one. Rules get "Level begins" and can be marked
##      "level_only". Levels can have "exits" to other levels (see
##      [LevelExits]) with "Exit taken", "Exit is" and "Open exit", and the map
##      can be a grid with branches. Games can have own items and an
##      inventory (see [GameItems]), story texts (see [GameStory]), and NPCs with
##      "Set friendly fire" and "Set shots at friends" (see [GameNpcs]). Story
##      switches decide what is in a level (see [GameSwitches]), and players of a
##      beat 'em up can walk back ("walk_back", see [BrawlerFormat]). All of that
##      is optional, so games with one level are unchanged.
##  17  Cutscenes in beat 'em ups: "cutscenes" (see [GameCutscenes]) with "Play
##      cutscene", "Cutscene finished" and "Cutscene is". Optional as well.
##
## To change the format: bump CURRENT_VERSION, add a _migrate_vN_to_vN+1
## function, register it in MIGRATIONS, and add a fixture test. Never edit an
## old migration once it has shipped.

## Scrolling shooters.
const GENRE := "arcade.shooter"
## Wave Survival: enemies come in waves around the ship on a fixed square map.
const GENRE_SURVIVAL := "arcade.survival"
## Beat 'em ups: walk along a stage of segments and fight the waves in each.
const GENRE_BRAWLER := "arcade.brawler"
const GENRES := [GENRE, GENRE_SURVIVAL, GENRE_BRAWLER]
const CURRENT_VERSION := 17
const MAX_WAVES := 64
const MAX_BLOCKS := 4000
const MAX_SECTIONS := 64
const MAX_OWN_TYPES := 32
const MAX_HIT_RADIUS := 32
const FIELD_WIDTH := 240
const FIELD_HEIGHT := 320
## Wave Survival maps are square: 18 x 18 blocks. With the strip above it, the
## screen is 288 x 304, which shows at twice its size in a 1280 x 720 editor.
const ARENA_SIZE := 288
## Limits of a Wave Survival wave.
const MAX_GROUPS := 8
const MAX_GROUP_COUNT := 100


static func migrations() -> Dictionary:
	return {1: _migrate_v1_to_v2, 2: _migrate_v2_to_v3, 3: _migrate_v3_to_v4, 4: _migrate_v4_to_v5, 5: _migrate_v5_to_v6, 6: _migrate_v6_to_v7, 7: _migrate_v7_to_v8, 8: _migrate_v8_to_v9, 9: _migrate_v9_to_v10, 10: _migrate_v10_to_v11, 11: _migrate_v11_to_v12, 12: _migrate_v12_to_v13, 13: _migrate_v13_to_v14, 14: _migrate_v14_to_v15, 15: _migrate_v15_to_v16, 16: _migrate_v16_to_v17}


## [param scroll]: ScrollFrame.UP, ScrollFrame.RIGHT for a side-scroller,
## ScrollFrame.NONE for Wave Survival, or ScrollFrame.WALK for a beat 'em up.
static func new_document(title: String = "Untitled shooter", scroll: String = ScrollFrame.UP) -> Dictionary:
	return {
		"format_version": CURRENT_VERSION,
		"manifest": GamePackage.new_manifest(genre_for(scroll), title),
		"definition": default_definition(scroll),
	}


## The genre of games with this scroll direction.
static func genre_for(scroll: String) -> String:
	return {ScrollFrame.NONE: GENRE_SURVIVAL, ScrollFrame.WALK: GENRE_BRAWLER}.get(scroll, GENRE)


static func default_definition(scroll: String = ScrollFrame.UP) -> Dictionary:
	if scroll == ScrollFrame.WALK:
		return BrawlerFormat.default_definition()
	var def := _shooter_definition(scroll)
	if scroll == ScrollFrame.NONE:
		def["field"] = {"width": ARENA_SIZE, "height": ARENA_SIZE, "scroll": scroll}
		def["player"].merge({"x": ARENA_SIZE / 2, "y": ARENA_SIZE / 2, "aim": "free"}, true)
		def["waves"] = [ShooterBlocks.default_arena_wave("wave-1", "Wave 1")]
		def["arena"] = default_arena()
	return def


## Wave Survival's own settings. "endless": after the last wave the first one
## comes again, each time with "growth" percent more enemies.
static func default_arena() -> Dictionary:
	return {"endless": false, "growth": 25}


## True for Wave Survival games.
static func is_arena(definition: Dictionary) -> bool:
	return ScrollFrame.is_still(definition)


static func field_size(definition: Dictionary) -> Vector2i:
	return Vector2i(ARENA_SIZE, ARENA_SIZE) if is_arena(definition) else Vector2i(FIELD_WIDTH, FIELD_HEIGHT)


static func _shooter_definition(scroll: String) -> Dictionary:
	return {
		"seed": 1,
		"field": {"width": FIELD_WIDTH, "height": FIELD_HEIGHT, "level_length": 1600, "scroll_speed": 30, "scroll": scroll},
		"player": {"x": 120, "y": 290, "lives": 3, "speed": 100, "fire_cooldown": 8, "weapon": "single", "sprite": "", "inertia": "none"},
		"background": GameBackground.default_settings(),
		"enemy_types": [],
		"block_types": [],
		"enemy_hp": {},
		"enemies": [],
		"waves": [],
		"blocks": [],
		"sections": [],
		"rules": default_rules(),
		"music": no_music(),
		"sounds": no_sounds(),
	}


## A game without music. One song per game: "song" is a song id in the
## document's assets ("assets": {"songs": {id: song}}).
static func no_music() -> Dictionary:
	return {"song": "", "start_section": ""}


## A game without sound effects. Every value is a sound id in the document's
## assets ("assets": {"sounds": {id: sound}}). "moments" maps
## ShooterBlocks.SOUND_MOMENTS to sounds that play once. The others are loops:
## "background" plays all the time, "ship" while the ship moves, and "enemies"
## (enemy type -> sound) while an enemy of that type is on screen.
static func no_sounds() -> Dictionary:
	return {"moments": {}, "background": "", "ship": "", "enemies": {}}


static func default_rules() -> Array:
	var rules := []
	for type in ShooterBlocks.enemy_type_ids():
		rules.append(points_rule(type, ShooterBlocks.DEFAULT_POINTS.get(type, 100)))
	rules.append({"event": ShooterBlocks.EVENT_LEVEL_COMPLETE, "actions": [{"block": "win_game"}]})
	return rules


static func points_rule(type: String, points: int) -> Dictionary:
	return {
		"event": ShooterBlocks.EVENT_ENEMY_DESTROYED,
		"condition": {"block": "enemy_type_is", "params": {"type": type}},
		"actions": [{"block": "add_score", "params": {"amount": points}}],
	}


## Upgrades and validates a loaded document. On success, result.document is
## ready for [ShooterRuntime]. Errors are readable by players.
static func prepare(document: Dictionary) -> FormatMigrator.Result:
	# Every genre counts its format versions on its own, so look at the genre first.
	var other := GamePackage.genre_of(document)
	if other != "" and not other.begins_with("arcade."):
		var refused := FormatMigrator.Result.new()
		refused.errors.append("This is a \"%s\" game, not an arcade game." % other)
		return refused
	var result := FormatMigrator.upgrade(document, CURRENT_VERSION, migrations())
	if not result.ok():
		return result
	var manifest = result.document.get("manifest", {})
	if typeof(manifest) != TYPE_DICTIONARY:
		result.errors.append("The design has no manifest.")
		return result
	result.errors.append_array(GamePackage.validate_manifest(manifest))
	if not manifest.get("genre", "") in GENRES:
		result.errors.append("This is a \"%s\" game, not an arcade game." % manifest.get("genre", "?"))
	if not result.ok():
		return result
	result.errors.append_array(validate_definition(result.document.get("definition", {})))
	if result.ok() and genre_for(result.document["definition"]["field"]["scroll"]) != manifest["genre"]:
		result.errors.append("The game's genre does not match its map.")
	if result.ok():
		result.errors.append_array(GameLevels.check_exits(result.document["definition"]))
		result.errors.append_array(_check_music(result.document))
		if result.ok():
			result.errors.append_array(GameCutscenes.check_music(result.document))
		result.errors.append_array(AssetChecks.check_sprites(result.document, sprite_uses(result.document["definition"]), "Remove it in My sprites and add it again."))
		result.errors.append_array(AssetChecks.check_sounds(result.document, sound_uses(result.document["definition"])))
	return result


## Every level's song has to be there and fit the level's own rules. A rule of
## the whole game may play a section that only some of the songs have: levels
## with another song go on with theirs.
static func _check_music(document: Dictionary) -> PackedStringArray:
	var definition: Dictionary = document["definition"]
	var lib := ShooterBlocks.library_for(definition)
	if not GameLevels.has_levels(definition):
		return AssetChecks.check_music(document, lib)
	var songs := {}
	var levels := GameLevels.all(definition)
	for level in levels:
		songs[level["music"]["song"]] = level["music"]
	var checked := {}
	var check := func(level: Dictionary, only: Callable) -> PackedStringArray:
		var doc := document.duplicate()
		doc["definition"] = level.duplicate()
		doc["definition"]["rules"] = level["rules"].map(func(r): return r if only.call(r) else {})
		return AssetChecks.check_music(doc, lib, checked)
	var errors := GameLevels.in_each(definition, check.bind(GameLevels.is_own_rule.bind(lib)))
	if not errors.is_empty():
		return errors
	var shared: Array = levels[0]["rules"].filter(func(r): return not GameLevels.is_own_rule(r, lib))
	for i in shared.size():
		var problems := PackedStringArray()
		for music in songs.values():
			problems = check.call({"music": music, "rules": shared}, func(r): return is_same(r, shared[i]))
			if problems.is_empty():
				break
		errors.append_array(problems)
	return errors


## Every use of a sprite in the game: [{"name", "sprite"}].
static func sprite_uses(definition: Dictionary) -> Array:
	var uses := []
	if GameLevels.has_levels(definition):
		for level in GameLevels.all(definition):
			for use in sprite_uses(level):
				if not use in uses:
					uses.append(use)
		return uses
	if definition["player"].get("sprite", "") != "":
		uses.append({"name": "The player" if ScrollFrame.is_walking(definition) else "The player ship", "sprite": definition["player"]["sprite"]})
	if GameBackground.settings_of(definition)["sprite"] != "":
		uses.append({"name": "The background", "sprite": definition["background"]["sprite"]})
	for t in definition["enemy_types"] + definition["block_types"]:
		uses.append({"name": "\"%s\"" % t["name"], "sprite": t["sprite"]})
	uses.append_array(GameStory.sprite_uses(definition))
	uses.append_array(GameNpcs.sprite_uses(definition))
	uses.append_array(GameCutscenes.sprite_uses(definition))
	for i in GameItems.of(definition):
		if i["sprite"] != "":
			uses.append({"name": "\"%s\"" % i["name"], "sprite": i["sprite"]})
	for s in definition.get("segments", []):
		if s.get("picture", "") != "":
			uses.append({"name": "Segment \"%s\"" % s["name"], "sprite": s["picture"], "stage": true})
	var decor := {}
	for id in definition.get("decor_sprites", []) + definition.get("decor", []).map(func(d): return d["sprite"]):
		decor[id] = true
	for id in decor:
		uses.append({"name": "A decoration", "sprite": id})
	return uses


## Every use of a sound in the game: [{"name", "sound", "loop"}]. "loop" is
## whether that place needs a looping sound.
static func sound_uses(definition: Dictionary) -> Array:
	var uses := []
	if GameLevels.has_levels(definition):
		for level in GameLevels.all(definition):
			for use in sound_uses(level):
				if not use in uses:
					uses.append(use)
		return uses
	var sounds: Dictionary = definition["sounds"]
	var labels := ShooterBlocks.sound_moments(definition)
	for moment in sounds["moments"]:
		uses.append({"name": "\"%s\"" % labels.get(moment, moment), "sound": sounds["moments"][moment], "loop": false})
	if sounds["background"] != "":
		uses.append({"name": "The background", "sound": sounds["background"], "loop": true})
	if sounds["ship"] != "":
		uses.append({"name": "The moving player", "sound": sounds["ship"], "loop": true})
	for type in sounds["enemies"]:
		uses.append({"name": "The movement of an enemy", "sound": sounds["enemies"][type], "loop": true})
	for b in GameCutscenes.boxes(definition):
		for a in b["box"]["actions"]:
			if a["block"] == "play_sound":
				uses.append({"name": b["where"], "sound": String(a.get("params", {}).get("sound", "")), "loop": false})
	var rules: Array = definition["rules"]
	var lib := ShooterBlocks.library_for(definition)
	for i in rules.size():
		for a in rules[i].get("actions", []):
			var params: Dictionary = lib.actions.get(a.get("block", ""), {}).get("params", {})
			for pname in params:
				if params[pname].get("type") in ["sound", "loop_sound"]:
					uses.append({"name": "Rule %d" % (i + 1), "sound": String(a.get("params", {}).get(pname, "")), "loop": params[pname]["type"] == "loop_sound"})
	return uses


## Problems in the shape of the sound settings.
static func check_sound_settings(sounds, enemy_types: Dictionary, moments: Dictionary = ShooterBlocks.SOUND_MOMENTS) -> PackedStringArray:
	var errors := PackedStringArray()
	if typeof(sounds) != TYPE_DICTIONARY or typeof(sounds.get("moments")) != TYPE_DICTIONARY or typeof(sounds.get("enemies")) != TYPE_DICTIONARY \
			or typeof(sounds.get("background")) != TYPE_STRING or typeof(sounds.get("ship")) != TYPE_STRING \
			or not (sounds["moments"].values() + sounds["enemies"].values()).all(func(v): return typeof(v) == TYPE_STRING):
		errors.append("The sound settings are broken.")
		return errors
	for moment in sounds["moments"]:
		if not moments.has(moment):
			errors.append("A sound is set for a moment that does not exist (\"%s\")." % moment)
	for type in sounds["enemies"]:
		if not enemy_types.has(type):
			errors.append("A movement sound is set for an enemy type that does not exist (\"%s\")." % type)
	return errors


## Problems in the game's own enemy and block types. Nothing else in the
## definition can be read safely until this is empty.
static func check_own_types(definition: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	if typeof(definition.get("player")) != TYPE_DICTIONARY or typeof(definition["player"].get("sprite", "")) != TYPE_STRING \
			or typeof(definition["player"].get("turns", false)) != TYPE_BOOL:
		errors.append("The player's settings are broken.")
	var builtin := ShooterBlocks.builtin_enemies(definition)
	for kind in [["enemy_types", builtin, "enemy"], ["block_types", ShooterBlocks.BLOCK_TYPES, "block"]]:
		var types = definition.get(kind[0])
		if typeof(types) != TYPE_ARRAY or types.size() > MAX_OWN_TYPES:
			errors.append("The list of this game's own %s types is broken or has more than %d." % [kind[2], MAX_OWN_TYPES])
			continue
		var seen := {}
		for t in types:
			if typeof(t) != TYPE_DICTIONARY or not ["id", "name", "sprite", "base"].all(func(k): return typeof(t.get(k)) == TYPE_STRING):
				errors.append("One of this game's own %s types is broken." % kind[2])
				continue
			if t["id"].is_empty() or seen.has(t["id"]) or kind[1].has(t["id"]):
				errors.append("Two %s types share the id \"%s\"." % [kind[2], t["id"]])
			seen[t["id"]] = true
			if not kind[1].has(t["base"]):
				errors.append("\"%s\" behaves like an unknown %s type." % [t["name"], kind[2]])
			if typeof(t.get("turns", false)) != TYPE_BOOL:
				errors.append("The settings of \"%s\" are broken." % t["name"])
			if kind[2] == "enemy" and not (_in_range(t.get("radius"), 1, MAX_HIT_RADIUS) and _in_range(t.get("height"), 1, SpriteFormat.MAX_SIZE) \
					and _in_range(t.get("width", 1), 1, SpriteFormat.MAX_SIZE)):
				errors.append("\"%s\" needs a hit size between 1 and %d." % [t["name"], MAX_HIT_RADIUS])
	var hitpoints = definition.get("enemy_hp")
	if typeof(hitpoints) != TYPE_DICTIONARY:
		errors.append("The hitpoints of this game's enemies are broken.")
	elif errors.is_empty():
		for type in hitpoints:
			if not builtin.has(type) and not definition["enemy_types"].any(func(t): return t["id"] == type):
				errors.append("Hitpoints are set for an enemy type that does not exist (\"%s\")." % type)
			elif not _in_range(hitpoints[type], 1, ShooterBlocks.MAX_HITPOINTS):
				errors.append("Enemy hitpoints must be between 1 and %d." % ShooterBlocks.MAX_HITPOINTS)
	return errors


static func _in_range(value, lo: float, hi: float) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= lo and value <= hi


static func validate_definition(definition) -> PackedStringArray:
	var errors := PackedStringArray()
	if typeof(definition) != TYPE_DICTIONARY:
		errors.append("The game definition is missing.")
		return errors
	if definition.has("levels"):
		errors = GameLevels.check_shape(definition)
		return errors if not errors.is_empty() else GameLevels.in_each(definition, validate_definition)
	for key in ["field", "player", "enemies", "waves", "blocks", "sections", "rules", "enemy_types", "block_types", "enemy_hp"]:
		if not definition.has(key):
			errors.append("The game definition is missing \"%s\"." % key)
	if not errors.is_empty():
		return errors
	if typeof(definition["field"]) != TYPE_DICTIONARY or not definition["field"].get("scroll") in ScrollFrame.SCROLLS:
		errors.append("The game's scroll direction is unknown.")
		return errors
	errors.append_array(check_own_types(definition))
	errors.append_array(GameBackground.check(definition))
	errors.append_array(GameItems.check(definition))
	errors.append_array(GameStory.check(definition))
	errors.append_array(GameSwitches.check(definition))
	if not errors.is_empty():
		return errors
	errors.append_array(GameNpcs.check(definition))
	if not errors.is_empty():
		return errors
	var enemy_types := ShooterBlocks.enemy_catalog(definition)
	var music = definition.get("music", no_music())
	if typeof(music) != TYPE_DICTIONARY or typeof(music.get("song")) != TYPE_STRING or typeof(music.get("start_section")) != TYPE_STRING:
		errors.append("The music settings are broken.")
		return errors
	errors.append_array(check_sound_settings(definition.get("sounds"), enemy_types, ShooterBlocks.sound_moments(definition)))
	if not errors.is_empty():
		return errors
	if ScrollFrame.is_walking(definition):
		return BrawlerFormat.check(definition, enemy_types)
	var player: Dictionary = definition["player"]
	if int(player.get("lives", 0)) < 1:
		errors.append("The player needs at least one life.")
	if not player.get("weapon", "single") in ShooterBlocks.WEAPONS:
		errors.append("The ship's starting weapon is unknown.")
	if not ShooterBlocks.INERTIA.has(player.get("inertia", "none")):
		errors.append("The ship's inertia setting is unknown.")
	var arena := is_arena(definition)
	if arena:
		errors.append_array(_check_arena(definition))
		if not errors.is_empty():
			return errors
	else:
		var field: Dictionary = definition["field"]
		if int(field.get("level_length", 0)) < FIELD_HEIGHT:
			errors.append("The level must be at least %d pixels long." % FIELD_HEIGHT)
		if float(field.get("scroll_speed", 0)) <= 0.0:
			errors.append("The scroll speed must be above zero.")
	var wave_names := {}
	var waves = definition["waves"]
	if typeof(waves) != TYPE_ARRAY or waves.size() > MAX_WAVES:
		errors.append("The wave list is broken or has more than %d waves." % MAX_WAVES)
		return errors
	for w in waves:
		if typeof(w) != TYPE_DICTIONARY or typeof(w.get("id")) != TYPE_STRING or typeof(w.get("name")) != TYPE_STRING:
			errors.append("A wave is broken.")
			return errors
		if wave_names.has(w["id"]):
			errors.append("Two waves share the id \"%s\"." % w["id"])
		wave_names[w["id"]] = w["name"]
		errors.append_array(_check_wave_settings(w, arena))
		if arena:
			errors.append_array(_check_arena_wave(w, enemy_types))
	var enemies: Array = definition["enemies"]
	for i in enemies.size():
		var e = enemies[i]
		if typeof(e) != TYPE_DICTIONARY or not enemy_types.has(e.get("type", "")):
			errors.append("Enemy %d has an unknown type." % (i + 1))
		elif e.has("wave") and not wave_names.has(e["wave"]):
			errors.append("Enemy %d belongs to a wave that no longer exists." % (i + 1))
	var section_names := {}
	var sections = definition["sections"]
	if typeof(sections) != TYPE_ARRAY or sections.size() > MAX_SECTIONS:
		errors.append("The section list is broken or has more than %d sections." % MAX_SECTIONS)
		return errors
	for s in sections:
		if typeof(s) != TYPE_DICTIONARY or typeof(s.get("id")) != TYPE_STRING or typeof(s.get("name")) != TYPE_STRING:
			errors.append("A section is broken.")
			return errors
		if section_names.has(s["id"]):
			errors.append("Two sections share the id \"%s\"." % s["id"])
		section_names[s["id"]] = s["name"]
	for w in waves:
		if w.get("wait_section", "") != "" and not section_names.has(w["wait_section"]):
			errors.append("Wave \"%s\" waits for a section that no longer exists." % w["name"])
	errors.append_array(_check_blocks(definition, section_names))
	errors.append_array(GameItems.check_placed(definition))
	errors.append_array(GameStory.check_spots(definition))
	errors.append_array(GameNpcs.check_placed(definition))
	if errors.is_empty():
		errors.append_array(GameSwitches.check_placed(definition))
	var broken_exits := LevelExits.check(definition)
	errors.append_array(broken_exits)
	if not broken_exits.is_empty():
		return errors
	var compiled := BlockCompiler.new(ShooterBlocks.library_for(definition)).compile(definition["rules"])
	errors.append_array(compiled.errors)
	if compiled.ok():
		errors.append_array(AssetChecks.check_names(definition["rules"], ShooterBlocks.library_for(definition),
			{"wave": wave_names, "block_section": section_names, "enemy_type": enemy_types, "exit": LevelExits.names(definition), "item": GameItems.names(definition), "story": GameStory.names(definition), "npc": GameNpcs.names(definition), "switch": GameSwitches.names(definition)},
			{"wave": "a wave", "block_section": "a section", "enemy_type": "an enemy", "exit": "an exit", "item": "an item", "story": "a story text", "npc": "an NPC", "switch": "a story switch"}))
	return errors


## Wave Survival's own settings.
static func _check_arena(definition: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	var arena = definition.get("arena")
	if typeof(arena) != TYPE_DICTIONARY or typeof(arena.get("endless")) != TYPE_BOOL or not _in_range(arena.get("growth"), 0, 200):
		errors.append("The settings for repeating the waves are broken.")
	if not definition["player"].get("aim") in ShooterBlocks.AIM_MODES:
		errors.append("The way the ship aims is unknown.")
	if not _in_range(definition["player"].get("x"), 0, ARENA_SIZE) or not _in_range(definition["player"].get("y"), 0, ARENA_SIZE):
		errors.append("The ship starts outside the map.")
	if typeof(definition["enemies"]) != TYPE_ARRAY or not definition["enemies"].is_empty():
		errors.append("Wave Survival enemies belong in waves, not on the map.")
	var waves = definition["waves"]
	if typeof(waves) == TYPE_ARRAY and not waves.any(func(w): return typeof(w) == TYPE_DICTIONARY and not w.get("on_cue", false)):
		errors.append("Add a wave that does not wait for \"Send wave\".")
	return errors


static func _check_arena_wave(w: Dictionary, enemy_types: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	var name: String = w["name"]
	if not w.get("spawn") in ShooterBlocks.SPAWN_PLACES:
		errors.append("Wave \"%s\" comes from an unknown place." % name)
	if not _in_range(w.get("delay"), 0, 60):
		errors.append("Wave \"%s\" needs a break between 0 and 60 seconds." % name)
	if not _in_range(w.get("next_after"), 0, 300):
		errors.append("Wave \"%s\" must send the next one after 0 to 300 seconds." % name)
	var groups = w.get("groups")
	if typeof(groups) != TYPE_ARRAY or groups.size() > MAX_GROUPS:
		errors.append("The enemies of wave \"%s\" are broken, or there are more than %d kinds." % [name, MAX_GROUPS])
	elif groups.is_empty():
		errors.append("Wave \"%s\" has no enemies. Add some, or delete the wave." % name)
	else:
		for g in groups:
			if typeof(g) != TYPE_DICTIONARY or not enemy_types.has(g.get("type")):
				errors.append("Wave \"%s\" has an enemy of an unknown type." % name)
			elif not _in_range(g.get("count"), 1, MAX_GROUP_COUNT):
				errors.append("Wave \"%s\" needs 1 to %d enemies of each kind." % [name, MAX_GROUP_COUNT])
	return errors


static func _check_wave_settings(w: Dictionary, arena := false) -> PackedStringArray:
	var errors := PackedStringArray()
	var name: String = w["name"]
	if not w.get("path", "default") in (ShooterBlocks.ARENA_PATHS if arena else ShooterBlocks.PATHS):
		errors.append("Wave \"%s\" has an unknown movement path." % name)
	if not w.get("fire", "default") in (ShooterBlocks.ARENA_FIRE_PATTERNS if arena else ShooterBlocks.FIRE_PATTERNS):
		errors.append("Wave \"%s\" has an unknown shot pattern." % name)
	var speed = w.get("speed", 100)
	if not typeof(speed) in [TYPE_INT, TYPE_FLOAT] or speed < 25 or speed > 300:
		errors.append("Wave \"%s\" speed must be between 25%% and 300%%." % name)
	var gap = w.get("gap", 0.0)
	if not typeof(gap) in [TYPE_INT, TYPE_FLOAT] or gap < 0 or gap > 10:
		errors.append("Wave \"%s\" gap must be between 0 and 10 seconds." % name)
	var shot_speed = w.get("shot_speed", 100)
	if not typeof(shot_speed) in [TYPE_INT, TYPE_FLOAT] or shot_speed < 50 or shot_speed > 250:
		errors.append("Wave \"%s\" shot speed must be between 50%% and 250%%." % name)
	if not w.get("terrain", "blocked") in ShooterBlocks.TERRAIN_MODES:
		errors.append("Wave \"%s\" has an unknown setting for blocks." % name)
	var wait_at = w.get("wait_at", 0)
	if not typeof(wait_at) in [TYPE_INT, TYPE_FLOAT] or wait_at < 0:
		errors.append("Wave \"%s\" must wait for a distance of 0 or more." % name)
	if typeof(w.get("on_cue", false)) != TYPE_BOOL:
		errors.append("Wave \"%s\" has a broken \"on cue\" setting." % name)
	return errors


## Blocks sit on the grid ("x" and "at" are the block's left and lower edge),
## one per square, and leave room for the ship's start position.
static func _check_blocks(definition: Dictionary, section_names: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	var blocks = definition["blocks"]
	if typeof(blocks) != TYPE_ARRAY or blocks.size() > MAX_BLOCKS:
		errors.append("The block list is broken or has more than %d blocks." % MAX_BLOCKS)
		return errors
	var size := ShooterBlocks.BLOCK_SIZE
	var player: Dictionary = definition["player"]
	var field := field_size(definition)
	var ship := Vector2(player.get("x", field.x / 2.0), field.y - float(player.get("y", field.y - 30)))
	var ship_box := Rect2(ship, Vector2.ZERO).grow(ShooterSim.PLAYER_HALF)
	var seen := {}
	var block_types := ShooterBlocks.block_catalog(definition)
	for i in blocks.size():
		var b = blocks[i]
		if typeof(b) != TYPE_DICTIONARY or not block_types.has(b.get("type", "")):
			errors.append("Block %d has an unknown type." % (i + 1))
			continue
		if not _on_grid(b.get("x")) or not _on_grid(b.get("at")) or b["x"] > field.x - size \
				or (is_arena(definition) and b["at"] > field.y - size):
			errors.append("Block %d is not on the grid." % (i + 1))
			continue
		if b.has("section") and not section_names.has(b["section"]):
			errors.append("Block %d belongs to a section that no longer exists." % (i + 1))
		var cell := Vector2i(int(b["x"]) / size, int(b["at"]) / size)
		if seen.has(cell):
			errors.append("Two blocks share the same place (block %d)." % (i + 1))
		seen[cell] = true
		if ship_box.intersects(Rect2(cell * size, Vector2(size, size))):
			errors.append("The ship starts inside a block. Move the ship or erase the block.")
	return errors


static func _on_grid(value) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= 0 and is_zero_approx(fmod(value, ShooterBlocks.BLOCK_SIZE))


## Upper edge of a section's highest block, as a level distance. The ship has
## passed the section once it is above this. -1 when the section has no blocks.
static func section_end(definition: Dictionary, id: String) -> int:
	var end := -1
	for b in definition.get("blocks", []):
		if b.get("section", "") == id:
			end = maxi(end, int(b["at"]) + ShooterBlocks.BLOCK_SIZE)
	return end


## Level distance a wave waits for the ship to pass: its section's end if it
## names one, else its own "wait_at". 0 or less = does not wait.
static func wait_distance(definition: Dictionary, wave: Dictionary) -> int:
	if wave.get("on_cue", false):
		return 0
	if wave.get("wait_section", "") != "":
		return section_end(definition, wave["wait_section"])
	return int(wave.get("wait_at", 0))


## Level distance of the first place where steel and spike blocks close the
## whole path, or -1 when the ship can get through. Bricks count as open,
## because the ship can shoot them.
static func blocked_at(definition: Dictionary) -> int:
	var size := ShooterBlocks.BLOCK_SIZE
	var full := (1 << (FIELD_WIDTH / size)) - 1
	var player: Dictionary = definition["player"]
	var start := int((FIELD_HEIGHT - float(player["y"])) / size)
	var walls := {}  # row -> bit mask of closed columns
	var top := start
	var block_types := ShooterBlocks.block_catalog(definition)
	for b in definition.get("blocks", []):
		if int(block_types[b["type"]]["hp"]) > 0:
			continue
		var row := int(b["at"]) / size
		walls[row] = int(walls.get(row, 0)) | (1 << (int(b["x"]) / size))
		top = maxi(top, row)
	var reach := {start: 1 << (int(player["x"]) / size)}
	var queue := [start]
	var highest := start
	while not queue.is_empty():
		var row: int = queue.pop_back()
		var open: int = full & ~int(walls.get(row, 0))
		var mask: int = int(reach[row]) & open
		var grown := (mask | (mask << 1) | (mask >> 1)) & open
		while grown != mask:
			mask = grown
			grown = (mask | (mask << 1) | (mask >> 1)) & open
		reach[row] = mask
		if mask != 0:
			highest = maxi(highest, row)
		for next: int in [row - 1, row + 1]:
			if next < 0 or next > top:
				continue
			var before: int = reach.get(next, 0)
			var after := before | (mask & full & ~int(walls.get(next, 0)))
			if after != before:
				reach[next] = after
				queue.append(next)
	return -1 if highest >= top else (highest + 1) * size


## Things that still play but are probably mistakes: waves waiting for a cue
## that never comes, waves waiting too long, and blocks that close the path.
## The editor shows these as hints. Expects a valid definition.
static func hints(definition: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if GameLevels.has_levels(definition):
		out = GameLevels.in_each(definition, _level_hints)
		out.append_array(GameLevels.hints(definition))
		out.append_array(GameItems.hints(GameLevels.all(definition)))
	else:
		out = _level_hints(definition)
	out.append_array(GameStory.hints(GameLevels.all(definition)))
	out.append_array(GameNpcs.hints(GameLevels.all(definition)))
	out.append_array(GameSwitches.hints(GameLevels.all(definition)))
	out.append_array(GameCutscenes.hints(GameLevels.all(definition)))
	return out


static func _level_hints(definition: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if ScrollFrame.is_walking(definition):
		out.append_array(BrawlerFormat.hints(definition))
	var sent := {}
	var rules: Array = definition.get("rules", [])
	for i in rules.size():
		var r: Dictionary = rules[i]
		var provides: Array = ShooterBlocks.library_for(definition).events[r["event"]]["provides"]
		for a in r.get("actions", []):
			if a.get("block", "") == "add_hitpoints":
				var to: String = a["params"]["to"]
				var needs: Array = {"this": ["enemy"], "near": ["enemy", "enemy_type"], "wave": ["wave"]}.get(to, [])
				if not needs.is_empty() and not needs.any(func(n): return n in provides):
					out.append("Rule %d adds hitpoints to \"%s\", but its event is not about a living enemy. Use \"Each second an enemy is on screen\", or pick \"All enemies\"." % [i + 1, ShooterBlocks.value_label(to)])
			if a.get("block", "") == "send_wave":
				sent[a.get("params", {}).get("wave", "")] = true
	for w in definition.get("waves", []):
		if w.get("on_cue", false) and not sent.has(w["id"]):
			out.append("Wave \"%s\" waits for its cue, but no rule uses \"Send wave\" on it." % w["name"])
			continue
		var wait_until := wait_distance(definition, w)
		if wait_until > 0:
			for e in definition.get("enemies", []):
				if e.get("wave", "") == w["id"] and float(e["at"]) < wait_until:
					out.append("Wave \"%s\" waits until %d, which is past its own enemies. They may leave the screen before they move." % [w["name"], wait_until])
					break
	for s in definition.get("sections", []):
		if section_end(definition, s["id"]) < 0:
			out.append("Section \"%s\" has no blocks, so it is never passed." % s["name"])
	if is_arena(definition) or ScrollFrame.is_walking(definition):
		return out
	var closed := blocked_at(definition)
	if closed >= 0:
		out.append("The blocks close the whole path near %d. Leave a gap or use brick blocks, or the ship will be crushed." % closed)
	return out


# --- Migrations ---------------------------------------------------------------

## v17 adds cutscenes. Older games have none.
static func _migrate_v16_to_v17(doc: Dictionary) -> Dictionary:
	return doc


## v16 adds games with several levels. Games with one level stay as they are.
static func _migrate_v15_to_v16(doc: Dictionary) -> Dictionary:
	return doc


## v15 adds beat 'em ups. Nothing changes for the other genres.
static func _migrate_v14_to_v15(doc: Dictionary) -> Dictionary:
	return doc


## v14 adds Wave Survival. Nothing changes for scrolling shooters.
static func _migrate_v13_to_v14(doc: Dictionary) -> Dictionary:
	return doc


## v13 adds the scroll direction. Older games all scroll up.
static func _migrate_v12_to_v13(doc: Dictionary) -> Dictionary:
	var def: Dictionary = doc.get("definition", {})
	var field = def.get("field")
	if typeof(field) == TYPE_DICTIONARY and not field.has("scroll"):
		field["scroll"] = ScrollFrame.UP
	return doc


## v12 adds "switch" to "Play music section". Older games change their music at
## the next bar now. Sections that play once (win and lose tunes) still cut in.
static func _migrate_v11_to_v12(doc: Dictionary) -> Dictionary:
	var def: Dictionary = doc.get("definition", {})
	var once := {}
	var songs = doc.get("assets", {}).get("songs", {})
	var song = songs.get(def.get("music", {}).get("song", "")) if typeof(songs) == TYPE_DICTIONARY else null
	if typeof(song) == TYPE_DICTIONARY:
		for s in song.get("sections", []):
			if typeof(s) == TYPE_DICTIONARY and s.get("next", "") == "":
				once[s.get("name", "")] = true
	for r in def.get("rules", []):
		if typeof(r) != TYPE_DICTIONARY:
			continue
		for a in r.get("actions", []):
			if typeof(a) == TYPE_DICTIONARY and a.get("block", "") == "play_music_section":
				var params: Dictionary = a.get_or_add("params", {})
				if not params.has("switch"):
					params["switch"] = "now" if once.has(params.get("section", "")) else "bar"
	return doc


## v11 adds sound effects. Older designs stay as they were, without any.
static func _migrate_v10_to_v11(doc: Dictionary) -> Dictionary:
	var def: Dictionary = doc.get("definition", {})
	if not def.has("sounds"):
		def["sounds"] = no_sounds()
	doc["definition"] = def
	return doc


## v10 adds hitpoints per enemy type. Older designs keep the normal ones.
static func _migrate_v9_to_v10(doc: Dictionary) -> Dictionary:
	var def: Dictionary = doc.get("definition", {})
	if not def.has("enemy_hp"):
		def["enemy_hp"] = {}
	doc["definition"] = def
	return doc


## v9 adds a game's own enemy and block types and the ship's sprite. Older
## designs have none and look as before.
static func _migrate_v8_to_v9(doc: Dictionary) -> Dictionary:
	var def: Dictionary = doc.get("definition", {})
	def.merge({"enemy_types": [], "block_types": []})
	if typeof(def.get("player")) == TYPE_DICTIONARY and not def["player"].has("sprite"):
		def["player"]["sprite"] = ""
	doc["definition"] = def
	return doc


## v4 adds wave behaviour settings and the ship's starting weapon. Old waves
## keep moving and shooting the way their enemy types always did.
static func _migrate_v3_to_v4(doc: Dictionary) -> Dictionary:
	var def: Dictionary = doc.get("definition", {})
	var waves: Array = def.get("waves", [])
	for i in waves.size():
		var w = waves[i]
		if typeof(w) != TYPE_DICTIONARY:
			continue
		var filled := ShooterBlocks.default_wave(String(w.get("id", "")), String(w.get("name", "")))
		filled.merge(w, true)
		waves[i] = filled
	var player: Dictionary = def.get("player", {})
	if not player.has("weapon"):
		player["weapon"] = "single"
	def["player"] = player
	doc["definition"] = def
	return doc


## v5 adds music. Older designs have none.
static func _migrate_v4_to_v5(doc: Dictionary) -> Dictionary:
	var def: Dictionary = doc.get("definition", {})
	if not def.has("music"):
		def["music"] = no_music()
	doc["definition"] = def
	return doc


## v6 adds bosses as new block and enemy choices, and a shot speed per wave.
## Older waves keep the normal shot speed.
static func _migrate_v5_to_v6(doc: Dictionary) -> Dictionary:
	var def: Dictionary = doc.get("definition", {})
	for w in def.get("waves", []):
		if typeof(w) == TYPE_DICTIONARY and not w.has("shot_speed"):
			w["shot_speed"] = 100
	doc["definition"] = def
	return doc


## v7 adds terrain blocks. Older designs have none, so their waves play as before.
static func _migrate_v6_to_v7(doc: Dictionary) -> Dictionary:
	var def: Dictionary = doc.get("definition", {})
	if not def.has("blocks"):
		def["blocks"] = []
	for w in def.get("waves", []):
		if typeof(w) == TYPE_DICTIONARY:
			w.merge({"terrain": "blocked", "wait_at": 0})
	doc["definition"] = def
	return doc


## v8 adds sections of blocks. Older designs have none.
static func _migrate_v7_to_v8(doc: Dictionary) -> Dictionary:
	var def: Dictionary = doc.get("definition", {})
	if not def.has("sections"):
		def["sections"] = []
	for w in def.get("waves", []):
		if typeof(w) == TYPE_DICTIONARY and not w.has("wait_section"):
			w["wait_section"] = ""
	doc["definition"] = def
	return doc


## v3 adds enemy waves. Older designs have none.
static func _migrate_v2_to_v3(doc: Dictionary) -> Dictionary:
	var def: Dictionary = doc.get("definition", {})
	if not def.has("waves"):
		def["waves"] = []
	doc["definition"] = def
	return doc


## v1 stored fixed points per enemy type; v2 expresses scoring as rules and adds field settings.
static func _migrate_v1_to_v2(doc: Dictionary) -> Dictionary:
	var def: Dictionary = doc.get("definition", {})
	var rules := []
	var points: Dictionary = def.get("points_per_enemy", {})
	for type in points:
		rules.append(points_rule(type, int(points[type])))
	rules.append({"event": ShooterBlocks.EVENT_LEVEL_COMPLETE, "actions": [{"block": "win_game"}]})
	def.erase("points_per_enemy")
	def["rules"] = rules
	def["field"] = {
		"width": FIELD_WIDTH,
		"height": FIELD_HEIGHT,
		"level_length": int(def.get("level_length", 1600)),
		"scroll_speed": 30,
	}
	def.erase("level_length")
	if not def.has("seed"):
		def["seed"] = 1
	var player: Dictionary = def.get("player", {})
	player["fire_cooldown"] = int(player.get("fire_cooldown", 8))
	def["player"] = player
	doc["definition"] = def
	return doc
