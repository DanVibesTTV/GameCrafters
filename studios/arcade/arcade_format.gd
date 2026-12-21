class_name ArcadeFormat
extends RefCounted
## Versioned game definition for the arcade space shooter, with migrations.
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
##
## To change the format: bump CURRENT_VERSION, add a _migrate_vN_to_vN+1
## function, register it in MIGRATIONS, and add a fixture test. Never edit an
## old migration once it has shipped.

const GENRE := "arcade.shooter"
const CURRENT_VERSION := 6
const MAX_WAVES := 64
const FIELD_WIDTH := 240
const FIELD_HEIGHT := 320


static func migrations() -> Dictionary:
	return {1: _migrate_v1_to_v2, 2: _migrate_v2_to_v3, 3: _migrate_v3_to_v4, 4: _migrate_v4_to_v5, 5: _migrate_v5_to_v6}


static func new_document(title: String = "Untitled shooter") -> Dictionary:
	return {
		"format_version": CURRENT_VERSION,
		"manifest": GamePackage.new_manifest(GENRE, title),
		"definition": default_definition(),
	}


static func default_definition() -> Dictionary:
	return {
		"seed": 1,
		"field": {"width": FIELD_WIDTH, "height": FIELD_HEIGHT, "level_length": 1600, "scroll_speed": 30},
		"player": {"x": 120, "y": 290, "lives": 3, "speed": 100, "fire_cooldown": 8, "weapon": "single"},
		"enemies": [],
		"waves": [],
		"rules": default_rules(),
		"music": no_music(),
	}


## A game without music. One song per game: "song" is a song id in the
## document's assets ("assets": {"songs": {id: song}}).
static func no_music() -> Dictionary:
	return {"song": "", "start_section": ""}


static func default_rules() -> Array:
	var rules := []
	for type in ShooterBlocks.enemy_type_ids():
		var points: int = {"grunt": 100, "zigzag": 150, "diver": 200, "tank": 500, "boss": 10000}.get(type, 100)
		rules.append(_points_rule(type, points))
	rules.append({"event": ShooterBlocks.EVENT_LEVEL_COMPLETE, "actions": [{"block": "win_game"}]})
	return rules


static func _points_rule(type: String, points: int) -> Dictionary:
	return {
		"event": ShooterBlocks.EVENT_ENEMY_DESTROYED,
		"condition": {"block": "enemy_type_is", "params": {"type": type}},
		"actions": [{"block": "add_score", "params": {"amount": points}}],
	}


## Upgrades and validates a loaded document. On success, result.document is
## ready for [ShooterRuntime]. Errors are readable by players.
static func prepare(document: Dictionary) -> FormatMigrator.Result:
	var result := FormatMigrator.upgrade(document, CURRENT_VERSION, migrations())
	if not result.ok():
		return result
	var manifest = result.document.get("manifest", {})
	if typeof(manifest) != TYPE_DICTIONARY:
		result.errors.append("The design has no manifest.")
		return result
	result.errors.append_array(GamePackage.validate_manifest(manifest))
	if manifest.get("genre", "") != GENRE:
		result.errors.append("This is a \"%s\" game, not a space shooter." % manifest.get("genre", "?"))
	if not result.ok():
		return result
	result.errors.append_array(validate_definition(result.document.get("definition", {})))
	if result.ok():
		result.errors.append_array(_check_music(result.document))
	return result


## The game's song must be in its assets, play, and have the sections its rules name.
static func _check_music(document: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	var definition: Dictionary = document["definition"]
	var music: Dictionary = definition.get("music", no_music())
	var song_id := String(music.get("song", ""))
	var sections := []
	if song_id != "":
		var songs = document.get("assets", {}).get("songs", {})
		var song = songs.get(song_id) if typeof(songs) == TYPE_DICTIONARY else null
		if typeof(song) != TYPE_DICTIONARY:
			errors.append("The game's song is missing. Pick a song in Music.")
			return errors
		var prepared := SongFormat.prepare(song)
		if not prepared.ok():
			errors.append("The game's song is broken: %s" % prepared.errors[0])
			return errors
		songs[song_id] = prepared.document
		sections = SongFormat.section_names(prepared.document)
		if not String(music.get("start_section", "")) in sections:
			errors.append("Music starts with a section the song does not have. Pick another start section.")
	var rules: Array = definition["rules"]
	var lib := ShooterBlocks.library()
	for i in rules.size():
		for a in rules[i].get("actions", []):
			var spec: Dictionary = lib.actions.get(a.get("block", ""), {})
			for pname in spec.get("params", {}):
				if spec["params"][pname].get("type") != "section":
					continue
				var wanted := String(a.get("params", {}).get(pname, ""))
				if song_id == "":
					errors.append("Rule %d plays music, but the game has no song. Pick one in Music." % (i + 1))
				elif not wanted in sections:
					errors.append("Rule %d plays music section \"%s\", which the song does not have." % [i + 1, wanted])
	return errors


static func validate_definition(definition) -> PackedStringArray:
	var errors := PackedStringArray()
	if typeof(definition) != TYPE_DICTIONARY:
		errors.append("The game definition is missing.")
		return errors
	for key in ["field", "player", "enemies", "waves", "rules"]:
		if not definition.has(key):
			errors.append("The game definition is missing \"%s\"." % key)
	if not errors.is_empty():
		return errors
	var music = definition.get("music", no_music())
	if typeof(music) != TYPE_DICTIONARY or typeof(music.get("song")) != TYPE_STRING or typeof(music.get("start_section")) != TYPE_STRING:
		errors.append("The music settings are broken.")
		return errors
	var player: Dictionary = definition["player"]
	if int(player.get("lives", 0)) < 1:
		errors.append("The player needs at least one life.")
	if not player.get("weapon", "single") in ShooterBlocks.WEAPONS:
		errors.append("The ship's starting weapon is unknown.")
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
		errors.append_array(_check_wave_settings(w))
	var enemies: Array = definition["enemies"]
	for i in enemies.size():
		var e = enemies[i]
		if typeof(e) != TYPE_DICTIONARY or not ShooterBlocks.ENEMY_TYPES.has(e.get("type", "")):
			errors.append("Enemy %d has an unknown type." % (i + 1))
		elif e.has("wave") and not wave_names.has(e["wave"]):
			errors.append("Enemy %d belongs to a wave that no longer exists." % (i + 1))
	var compiled := BlockCompiler.new(ShooterBlocks.library()).compile(definition["rules"])
	errors.append_array(compiled.errors)
	if compiled.ok():
		errors.append_array(_check_wave_refs(definition["rules"], wave_names))
	return errors


## Rule blocks that name a wave must name one that exists.
static func _check_wave_refs(rules: Array, wave_names: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	var lib := ShooterBlocks.library()
	for i in rules.size():
		var blocks: Array = rules[i].get("actions", []).duplicate()
		var stack: Array = [rules[i].get("condition")] if rules[i].get("condition") != null else []
		while not stack.is_empty():
			var c: Dictionary = stack.pop_back()
			blocks.append(c)
			stack.append_array(c.get("children", []))
		for b in blocks:
			var id: String = b.get("block", "")
			var spec: Dictionary = lib.conditions.get(id, lib.actions.get(id, {}))
			for pname in spec.get("params", {}):
				if spec["params"][pname].get("type") == "wave" and not wave_names.has(b.get("params", {}).get(pname, "")):
					errors.append("Rule %d names a wave that no longer exists. Pick another wave." % (i + 1))
	return errors


static func _check_wave_settings(w: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	var name: String = w["name"]
	if not w.get("path", "default") in ShooterBlocks.PATHS:
		errors.append("Wave \"%s\" has an unknown movement path." % name)
	if not w.get("fire", "default") in ShooterBlocks.FIRE_PATTERNS:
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
	if typeof(w.get("on_cue", false)) != TYPE_BOOL:
		errors.append("Wave \"%s\" has a broken \"on cue\" setting." % name)
	return errors


## Waves that wait for a cue but no rule ever sends. Not an error (the design
## still plays), so the editor shows these as hints.
static func hints(definition: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var sent := {}
	for r in definition.get("rules", []):
		for a in r.get("actions", []):
			if a.get("block", "") == "send_wave":
				sent[a.get("params", {}).get("wave", "")] = true
	for w in definition.get("waves", []):
		if w.get("on_cue", false) and not sent.has(w["id"]):
			out.append("Wave \"%s\" waits for its cue, but no rule uses \"Send wave\" on it." % w["name"])
	return out


# --- Migrations ---------------------------------------------------------------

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
		rules.append(_points_rule(type, int(points[type])))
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
