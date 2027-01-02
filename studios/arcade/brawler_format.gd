class_name BrawlerFormat
extends RefCounted
## The definition of a beat 'em up ("arcade.brawler", arcade format 15). It is
## part of [ArcadeFormat], which saves, upgrades and checks it like every
## arcade game; this holds what only beat 'em ups have.
##
## The stage is a row of segments, from left to right:
##   "segments": [{"id", "name", "look" (BrawlerBlocks.LOOKS), "length",
##     "picture"}]. "picture" is optional: a stage from PixelStudio to show
##     instead of the built-in look (a sprite id).
## The player walks along it. At the end of each segment the screen stops until
## the segment's waves are beaten. Neighbors with the same look join into one
## longer street; into another look the player walks off the screen to the right
## and comes in again from the left.
##   "waves": [BrawlerBlocks.default_wave()]. A wave belongs to a "segment", or
##   is "on_cue" and comes with "Send wave".
##   "props": [{"type" (BrawlerBlocks.PROPS), "x", "y", "holds" (an item, an own one's id, or "")}]
##   "decor_sprites" (optional): ids of the sprites used as decorations.
##   "decor" (optional): [{"sprite", "x", "y" (its lower edge), "place"
##   (DECOR_PLACES), "flip"}]. Pictures only, nobody bumps into them.
##   "player": lives, speed, health, combo (a list of BrawlerBlocks.MOVES),
##   special (BrawlerBlocks.SPECIALS), grab (whether walking into an enemy grabs
##   it; true if missing), x, y and sprite.
##   "walk_back" (optional): {"start", "enemies"}. "start": players can walk back
##   to the left, through a level and into the one before, from the start of the
##   game. Otherwise a rule can allow it ("Set walking back"). "enemies": they come
##   again in a level that was beaten, even while the player can walk back.
## "x" runs along the stage and "y" is where the feet are, from FLOOR_TOP at
## the back to FLOOR_BOTTOM at the front.

const SCREEN := Vector2i(320, 240)
const FLOOR_TOP := 146
const FLOOR_BOTTOM := 230
const MAX_SEGMENTS := 24
const MAX_LENGTH := 3200
const MAX_PROPS := 200
const MAX_DECOR := 300
const MAX_DECOR_SPRITES := 40
const DECOR_PLACES := {"behind": "behind the fighters", "between": "on the street", "front": "in front of the fighters"}


static func default_definition() -> Dictionary:
	var def := {
		"seed": 1,
		"field": {"width": SCREEN.x, "height": SCREEN.y, "scroll": ScrollFrame.WALK},
		"player": {"x": 60, "y": 190, "lives": 3, "speed": 85, "health": 100, "combo": BrawlerBlocks.DEFAULT_COMBO.duplicate(), "special": "spin", "grab": true, "sprite": ""},
		"background": GameBackground.default_settings(),
		"segments": [BrawlerBlocks.default_segment("segment-1", "Segment 1")],
		"props": [],
		"enemy_types": [], "block_types": [], "enemy_hp": {},
		"enemies": [], "blocks": [], "sections": [],
		"waves": [BrawlerBlocks.default_wave("wave-1", "Wave 1", "segment-1")],
		"rules": [],
		"music": ArcadeFormat.no_music(),
		"sounds": ArcadeFormat.no_sounds(),
	}
	for type in BrawlerBlocks.ENEMY_TYPES:
		def["rules"].append(ArcadeFormat.points_rule(type, BrawlerBlocks.DEFAULT_POINTS[type]))
	def["rules"].append({"event": ShooterBlocks.EVENT_LEVEL_COMPLETE, "actions": [{"block": "win_game"}]})
	return def


## Where a segment begins on the stage.
static func segment_start(definition: Dictionary, index: int) -> int:
	var at := 0
	for i in index:
		at += int(definition["segments"][i]["length"])
	return at


static func stage_length(definition: Dictionary) -> int:
	return segment_start(definition, definition["segments"].size())


## True if a segment runs on into the next one, because both look the same.
static func joins_next(segments: Array, index: int) -> bool:
	return index + 1 < segments.size() and look_of(segments[index]) == look_of(segments[index + 1])


## What a segment looks like: its own picture, or else the built-in look.
static func look_of(segment: Dictionary) -> String:
	return segment["look"] if segment.get("picture", "") == "" else "own:" + segment["picture"]


## Index of the segment at a place of the stage.
static func segment_at(definition: Dictionary, x: float) -> int:
	var end := 0
	for i in definition["segments"].size():
		end += int(definition["segments"][i]["length"])
		if x < end:
			return i
	return definition["segments"].size() - 1


## Everything that stands on the stage: crates, barrels and decorations.
static func _things(definition: Dictionary) -> Array:
	return definition["props"] + definition.get("decor", []) + definition.get("exits", []) + definition.get("placed_items", []) + definition.get("story_spots", []) + definition.get("placed_npcs", [])


## Changes a segment's length. What stands behind it moves along, and what
## stood in a part that is cut off moves back into the segment.
static func set_segment_length(definition: Dictionary, index: int, length: int) -> void:
	length = clampi(length, SCREEN.x, MAX_LENGTH)
	var start := segment_start(definition, index)
	var old := int(definition["segments"][index]["length"])
	for p in _things(definition):
		if p["x"] >= start + old:
			p["x"] = int(p["x"]) + length - old
		elif p["x"] > start + length - 12:
			p["x"] = start + length - 12
	definition["segments"][index]["length"] = length


## Takes a segment out, with its waves and what stands in it.
static func remove_segment(definition: Dictionary, index: int) -> void:
	var start := segment_start(definition, index)
	var gone: Dictionary = definition["segments"][index]
	var end := start + int(gone["length"])
	for things: Array in [definition["props"], definition.get("decor", []), definition.get("exits", []), definition.get("placed_items", []), definition.get("story_spots", []), definition.get("placed_npcs", [])]:
		things.assign(things.filter(func(p): return p["x"] < start or p["x"] >= end))
	for p in _things(definition):
		if p["x"] >= end:
			p["x"] = int(p["x"]) - int(gone["length"])
	definition["waves"].assign(definition["waves"].filter(func(w): return w["on_cue"] or w["segment"] != gone["id"]))
	definition["segments"].remove_at(index)


## Swaps a segment with the next one, with everything that stands in them.
static func swap_segments(definition: Dictionary, index: int) -> void:
	var start := segment_start(definition, index)
	var one := int(definition["segments"][index]["length"])
	var two := int(definition["segments"][index + 1]["length"])
	for p in _things(definition):
		if p["x"] >= start and p["x"] < start + one:
			p["x"] = int(p["x"]) + two
		elif p["x"] >= start + one and p["x"] < start + one + two:
			p["x"] = int(p["x"]) - one
	definition["segments"].insert(index + 1, definition["segments"].pop_at(index))


## True if the parts that only beat 'em ups have can be shown in the editor.
static func can_show(definition: Dictionary) -> bool:
	return _check_shape(definition).is_empty()


static func _number(value, lo: float, hi: float) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= lo and value <= hi


## Problems that make the stage unreadable.
static func _check_shape(definition: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	var player = definition.get("player")
	if typeof(player) != TYPE_DICTIONARY or typeof(player.get("combo")) != TYPE_ARRAY \
			or not ["x", "y", "lives", "speed", "health"].all(func(k): return typeof(player.get(k)) in [TYPE_INT, TYPE_FLOAT]):
		errors.append("The player's settings are broken.")
	var segments = definition.get("segments")
	if typeof(segments) != TYPE_ARRAY or segments.is_empty() or segments.size() > MAX_SEGMENTS:
		errors.append("The stage needs 1 to %d segments." % MAX_SEGMENTS)
	else:
		var seen := {}
		for s in segments:
			if typeof(s) != TYPE_DICTIONARY or typeof(s.get("id")) != TYPE_STRING or typeof(s.get("name")) != TYPE_STRING \
					or not _number(s.get("length"), SCREEN.x, MAX_LENGTH):
				errors.append("A segment is broken. Each one is %d to %d pixels long." % [SCREEN.x, MAX_LENGTH])
				break
			if seen.has(s["id"]):
				errors.append("Two segments share the id \"%s\"." % s["id"])
			seen[s["id"]] = true
	var waves = definition.get("waves")
	if typeof(waves) != TYPE_ARRAY or waves.size() > ArcadeFormat.MAX_WAVES:
		errors.append("The wave list is broken or has more than %d waves." % ArcadeFormat.MAX_WAVES)
	elif not waves.all(func(w):
			return typeof(w) == TYPE_DICTIONARY and ["id", "name", "segment"].all(func(k): return typeof(w.get(k)) == TYPE_STRING) \
				and typeof(w.get("groups")) == TYPE_ARRAY and w["groups"].size() <= ArcadeFormat.MAX_GROUPS and w["groups"].all(func(g):
					return typeof(g) == TYPE_DICTIONARY and typeof(g.get("type")) == TYPE_STRING and _number(g.get("count"), 1, ArcadeFormat.MAX_GROUP_COUNT))):
		errors.append("A wave is broken.")
	var props = definition.get("props")
	if typeof(props) != TYPE_ARRAY or props.size() > MAX_PROPS or not props.all(func(p):
			return typeof(p) == TYPE_DICTIONARY and BrawlerBlocks.PROPS.has(p.get("type")) and _number(p.get("x"), 0, INF) \
				and _number(p.get("y"), 0, SCREEN.y)):
		errors.append("The crates and barrels are broken, or there are more than %d." % MAX_PROPS)
	var kinds = definition.get("decor_sprites", [])
	if typeof(kinds) != TYPE_ARRAY or kinds.size() > MAX_DECOR_SPRITES or not kinds.all(func(id): return typeof(id) == TYPE_STRING):
		errors.append("The list of decorations is broken or has more than %d sprites." % MAX_DECOR_SPRITES)
	var decor = definition.get("decor", [])
	if typeof(decor) != TYPE_ARRAY or decor.size() > MAX_DECOR or not decor.all(func(d):
			return typeof(d) == TYPE_DICTIONARY and typeof(d.get("sprite")) == TYPE_STRING and _number(d.get("x"), 0, MAX_SEGMENTS * MAX_LENGTH) \
				and _number(d.get("y"), 0, SCREEN.y) and typeof(d.get("place")) == TYPE_STRING and DECOR_PLACES.has(d["place"]) and typeof(d.get("flip")) == TYPE_BOOL):
		errors.append("The decorations are broken, or there are more than %d." % MAX_DECOR)
	return errors


## Everything about a beat 'em up that ArcadeFormat has not checked yet.
static func check(definition: Dictionary, enemy_types: Dictionary) -> PackedStringArray:
	var errors := _check_shape(definition)
	if not errors.is_empty():
		return errors
	var player: Dictionary = definition["player"]
	if not _number(player["lives"], 1, 99):
		errors.append("The player needs at least one life.")
	if not _number(player["health"], 10, 999):
		errors.append("The player's health must be between 10 and 999.")
	if not _number(player["speed"], 20, 300):
		errors.append("The player's speed must be between 20 and 300.")
	if player["combo"].is_empty() or player["combo"].size() > BrawlerBlocks.MAX_COMBO \
			or not player["combo"].all(func(m): return BrawlerBlocks.MOVES.has(m)):
		errors.append("The combo needs 1 to %d moves." % BrawlerBlocks.MAX_COMBO)
	if not player.get("special") in BrawlerBlocks.SPECIALS:
		errors.append("The special attack is unknown.")
	if typeof(player.get("grab", true)) != TYPE_BOOL:
		errors.append("The player's \"grab\" setting is broken.")
	if not _number(player["x"], 10, SCREEN.x - 10) or not _number(player["y"], FLOOR_TOP, FLOOR_BOTTOM):
		errors.append("The player starts outside the first screen's floor.")
	if not definition["enemies"] is Array or not definition["enemies"].is_empty() or not definition["blocks"] is Array or not definition["blocks"].is_empty():
		errors.append("Enemies of a beat 'em up belong in waves, and it has no blocks.")
	if not definition["block_types"].is_empty():
		errors.append("A beat 'em up has no block types.")
	var segment_names := {}
	for s in definition["segments"]:
		segment_names[s["id"]] = s["name"]
		if not BrawlerBlocks.LOOKS.has(s.get("look")):
			errors.append("Segment \"%s\" has an unknown look." % s["name"])
		if typeof(s.get("picture", "")) != TYPE_STRING:
			errors.append("Segment \"%s\" has a broken picture." % s["name"])
	var wave_names := {}
	for w in definition["waves"]:
		if wave_names.has(w["id"]):
			errors.append("Two waves share the id \"%s\"." % w["id"])
		wave_names[w["id"]] = w["name"]
		errors.append_array(_check_wave(w, enemy_types, segment_names))
	for p in definition["props"]:
		if not p.get("holds") in [""] + BrawlerBlocks.ITEMS + GameItems.names(definition).keys():
			errors.append("A %s holds an unknown item." % p["type"])
		if p["x"] > stage_length(definition) or p["y"] < FLOOR_TOP or p["y"] > FLOOR_BOTTOM:
			errors.append("A %s stands outside the stage's floor." % p["type"])
	var back = definition.get("walk_back", {})
	if typeof(back) != TYPE_DICTIONARY or typeof(back.get("start", false)) != TYPE_BOOL or typeof(back.get("enemies", false)) != TYPE_BOOL:
		errors.append("The settings for walking back are broken.")
	var broken_scenes := GameCutscenes.check_shape(definition)
	if not broken_scenes.is_empty():
		return errors + broken_scenes
	errors.append_array(GameCutscenes.check(definition))
	errors.append_array(GameItems.check_placed(definition))
	errors.append_array(GameStory.check_spots(definition))
	errors.append_array(GameNpcs.check_placed(definition))
	if errors.is_empty():
		errors.append_array(GameSwitches.check_placed(definition))
	var broken_exits := LevelExits.check(definition)
	errors.append_array(broken_exits)
	if not broken_exits.is_empty():
		return errors
	var lib := BrawlerBlocks.library()
	var compiled := BlockCompiler.new(lib).compile(definition["rules"])
	errors.append_array(compiled.errors)
	if compiled.ok():
		errors.append_array(AssetChecks.check_names(definition["rules"], lib,
			{"wave": wave_names, "segment": segment_names, "enemy_type": enemy_types, "exit": LevelExits.names(definition), "item": GameItems.names(definition), "story": GameStory.names(definition), "npc": GameNpcs.names(definition), "switch": GameSwitches.names(definition), "cutscene": GameCutscenes.names(definition)},
			{"wave": "a wave", "segment": "a segment", "enemy_type": "an enemy", "exit": "an exit", "item": "an item", "story": "a story text", "npc": "an NPC", "switch": "a story switch", "cutscene": "a cutscene"}))
	return errors


static func _check_wave(w: Dictionary, enemy_types: Dictionary, segments: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	var name: String = w["name"]
	if typeof(w.get("on_cue")) != TYPE_BOOL:
		errors.append("Wave \"%s\" has a broken \"on cue\" setting." % name)
	elif not w["on_cue"] and not segments.has(w["segment"]):
		errors.append("Wave \"%s\" belongs to a segment that no longer exists." % name)
	if not w.get("spawn") in BrawlerBlocks.SPAWN_PLACES:
		errors.append("Wave \"%s\" comes from an unknown side." % name)
	if not w.get("path") in BrawlerBlocks.PATHS:
		errors.append("Wave \"%s\" fights in an unknown way." % name)
	for limit in [["delay", 0, 60, "a break between 0 and 60 seconds"], ["next_left", 0, 50, "a number of enemies left between 0 and 50"],
			["speed", 25, 300, "a speed between 25% and 300%"], ["strength", 10, 500, "a strength between 10% and 500%"],
			["gap", 0, 10, "a gap between 0 and 10 seconds"]]:
		if not _number(w.get(limit[0]), limit[1], limit[2]):
			errors.append("Wave \"%s\" needs %s." % [name, limit[3]])
	if w["groups"].is_empty():
		errors.append("Wave \"%s\" has no enemies. Add some, or delete the wave." % name)
	for g in w["groups"]:
		if not enemy_types.has(g["type"]):
			errors.append("Wave \"%s\" has an enemy of an unknown type." % name)
	return errors


## Things that play, but are probably mistakes.
static func hints(definition: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if not definition["waves"].any(func(w): return not w["on_cue"]):
		out.append("No segment has a wave, so the player only walks to the end.")
	return out
