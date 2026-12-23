class_name PinballFormat
extends RefCounted
## The saved format of pinball tables: schema, validation and upgrades.
##
## Document: { "format_version", "manifest" (genre "pinball.table"), "definition", "assets" }
##    1  the first version
##    2  "table.shell" and "table.plunger", and the part "ramp"
##    3  flippers can be turned, slings turned and sized, and holes have "aim"
##
## Definition:
##   seed         random seed, so rules with a chance repeat
##   table        { "theme": PinballArt.THEMES, "gravity": percent of a normal table's slope,
##                  "shell": { "points": [[x, y], ...], "round": corner radius, "color": "theme" or a part color },
##                  "plunger": { "x", "y": where a ball waits, "top": where its lane ends } }. See PinballCabinet.
##   balls        balls per game
##   ball_save    seconds after a launch in which a lost ball comes back (0 = off)
##   parts        [{ "id", "type", "name", "x", "y", settings..., "group"?, "sprite"? }]
##                Walls and ramps have "points": [[x, y], ...] in place of x and y. See PinballParts.
##   groups       [{ "id", "name" }]; a group is complete when all its lamps are lit
##   rules        block graphs, see BlockCompiler and PinballBlocks
##   music        { "song", "start_section" }
##   sounds       { "moments": { moment: sound id }, "background": loop sound id or "" }
##
## Pinball counts its format versions apart from the arcade's.

const GENRE := "pinball.table"
const CURRENT_VERSION := 3
const MAX_PARTS := 300
const MAX_POINTS := 40
## Every ramp needs a collision layer of its own.
const MAX_RAMPS := 12
const MAX_GROUPS := 32
const MAX_NAME := 24
## Parts may reach this far over the edge, for walls that meet the cabinet.
const MARGIN := 20


## Source version -> function, one per step. Add one with every format change.
static func migrations() -> Dictionary:
	return {1: _v1_to_v2, 2: _v2_to_v3}


## Every table had this shell and plunger before they could be changed.
static func _v1_to_v2(document: Dictionary) -> Dictionary:
	var definition = document.get("definition")
	if typeof(definition) == TYPE_DICTIONARY and typeof(definition.get("table")) == TYPE_DICTIONARY:
		definition["table"].merge(_standard_machine())
	return document


## Older parts keep the angle and size they always had.
static func _v2_to_v3(document: Dictionary) -> Dictionary:
	var added := {"flipper": {"angle": 0}, "sling": {"angle": 0, "size": 100},
		"hole": {"aim": "one_way", "spread": 45, "variable": "counter", "turn": 45}}
	var definition = document.get("definition")
	if typeof(definition) == TYPE_DICTIONARY and typeof(definition.get("parts")) == TYPE_ARRAY:
		for part in definition["parts"]:
			if typeof(part) == TYPE_DICTIONARY and typeof(part.get("type")) == TYPE_STRING:
				part.merge(added.get(part["type"], {}))
	return document


static func _standard_machine() -> Dictionary:
	var shell := PinballCabinet.preset(PinballCabinet.SHELLS, "round")
	shell["color"] = "theme"
	return {"shell": shell, "plunger": PinballCabinet.preset(PinballCabinet.PLUNGERS, "right")}


static func new_document(title: String = "Untitled table") -> Dictionary:
	var table := {"theme": PinballArt.THEMES.keys()[0], "gravity": 100}
	table.merge(_standard_machine())
	return {
		"format_version": CURRENT_VERSION,
		"manifest": GamePackage.new_manifest(GENRE, title),
		"definition": {
			"seed": 1,
			"table": table,
			"balls": 3,
			"ball_save": 8,
			"parts": [],
			"groups": [],
			"rules": [],
			"music": {"song": "", "start_section": ""},
			"sounds": {"moments": {}, "background": ""},
		},
	}


## Upgrades and validates a loaded document. On success, result.document is
## ready for [PinballRuntime]. Errors are readable by players.
static func prepare(document: Dictionary) -> FormatMigrator.Result:
	var result := FormatMigrator.Result.new()
	var genre := GamePackage.genre_of(document)
	if genre != GENRE:
		result.errors.append("This is a \"%s\" game, not a pinball table." % (genre if genre != "" else "?"))
		return result
	result = FormatMigrator.upgrade(document, CURRENT_VERSION, migrations())
	if not result.ok():
		return result
	result.errors.append_array(GamePackage.validate_manifest(result.document["manifest"]))
	if not result.ok():
		return result
	var definition = result.document.get("definition")
	result.errors.append_array(check_shape(definition))
	if not result.ok():
		return result
	result.errors.append_array(_check_build(definition))
	result.errors.append_array(_check_rules(definition))
	if result.ok():
		result.errors.append_array(AssetChecks.check_music(result.document, PinballBlocks.library()))
		result.errors.append_array(AssetChecks.check_sprites(result.document, sprite_uses(definition), "Pick another look for it."))
		result.errors.append_array(AssetChecks.check_sounds(result.document, sound_uses(definition)))
	return result


## Problems the editor cannot show or fix. A table without these can be opened,
## even if its rules or assets still have problems.
static func check_shape(definition) -> PackedStringArray:
	var errors := PackedStringArray()
	if typeof(definition) != TYPE_DICTIONARY:
		errors.append("The game definition is missing.")
		return errors
	for key: Array in [["table", TYPE_DICTIONARY], ["parts", TYPE_ARRAY], ["groups", TYPE_ARRAY], ["rules", TYPE_ARRAY], ["music", TYPE_DICTIONARY], ["sounds", TYPE_DICTIONARY]]:
		if typeof(definition.get(key[0])) != key[1]:
			errors.append("The table's \"%s\" is missing or broken." % key[0])
	if not errors.is_empty():
		return errors
	if not PinballArt.THEMES.has(definition["table"].get("theme")):
		errors.append("The table's colors are unknown.")
	if not _in_range(definition["table"].get("gravity"), 50, 200):
		errors.append("The table's slope must be between 50% and 200%.")
	errors.append_array(_check_machine(definition["table"]))
	if not _in_range(definition.get("balls"), 1, 9):
		errors.append("A game needs 1 to 9 balls.")
	if not _in_range(definition.get("ball_save"), 0, 60):
		errors.append("Balls can be saved for 0 to 60 seconds after a launch.")
	if not _in_range(definition.get("seed"), 0, 0xffffffff):
		errors.append("The table's random seed is broken.")
	if definition["parts"].size() > MAX_PARTS:
		errors.append("A table can have up to %d parts." % MAX_PARTS)
		return errors
	var music: Dictionary = definition["music"]
	if typeof(music.get("song")) != TYPE_STRING or typeof(music.get("start_section")) != TYPE_STRING:
		errors.append("The music settings are broken.")
	errors.append_array(_check_sound_settings(definition["sounds"]))
	var groups := {}
	if definition["groups"].size() > MAX_GROUPS:
		errors.append("A table can have up to %d groups." % MAX_GROUPS)
	for g in definition["groups"]:
		if typeof(g) != TYPE_DICTIONARY or typeof(g.get("id")) != TYPE_STRING or typeof(g.get("name")) != TYPE_STRING or groups.has(g["id"]):
			errors.append("A group is broken.")
			return errors
		groups[g["id"]] = true
	var ids := {}
	for i in definition["parts"].size():
		var part = definition["parts"][i]
		var problem := check_part(part, groups)
		if problem == "" and ids.has(part["id"]):
			problem = "shares its id with another part."
		if problem != "":
			var name = part.get("name") if typeof(part) == TYPE_DICTIONARY else null
			errors.append("%s %s" % ["\"%s\"" % name if typeof(name) == TYPE_STRING else "Part %d" % (i + 1), problem])
			continue
		ids[part["id"]] = true
	return errors


static func _check_machine(table: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	var shell = table.get("shell")
	var points = shell.get("points") if typeof(shell) == TYPE_DICTIONARY else null
	if typeof(points) != TYPE_ARRAY or points.size() < PinballCabinet.MIN_POINTS or points.size() > PinballCabinet.MAX_POINTS \
			or not points.all(func(p): return typeof(p) == TYPE_ARRAY and p.size() == 2 and _in_range(p[0], 0, PinballParts.SIZE.x) and _in_range(p[1], 0, PinballParts.SIZE.y)) \
			or not _in_range(shell.get("round"), 0, PinballCabinet.MAX_ROUND) \
			or not (typeof(shell.get("color")) == TYPE_STRING and (shell["color"] == "theme" or PinballParts.COLORS.has(shell["color"]))):
		errors.append("The table's shell is broken.")
	var plunger = table.get("plunger")
	if typeof(plunger) != TYPE_DICTIONARY or not ["x", "y", "top"].all(func(k): return _in_range(plunger.get(k), 0, PinballParts.SIZE.x if k == "x" else PinballParts.SIZE.y)):
		errors.append("The table's plunger is broken.")
	return errors


## Problems of shapes that the editor can show and the player can fix there.
static func _check_build(definition: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	var problem := PinballCabinet.problem(definition["table"])
	if problem != "":
		errors.append(problem)
	var ramps: Array = definition["parts"].filter(func(p): return p["type"] == "ramp")
	if ramps.size() > MAX_RAMPS:
		errors.append("A table can have up to %d ramps." % MAX_RAMPS)
	for ramp in ramps:
		if RampPath.new(ramp).length < RampPath.MIN_LENGTH:
			errors.append("\"%s\" is too short for a ramp." % ramp["name"])
	return errors


## What is wrong with one part, or "".
static func check_part(part, groups: Dictionary) -> String:
	if typeof(part) != TYPE_DICTIONARY or typeof(part.get("id")) != TYPE_STRING or typeof(part.get("name")) != TYPE_STRING:
		return "is broken."
	if typeof(part.get("type")) != TYPE_STRING or not PinballParts.TYPES.has(part["type"]):
		return "is a kind of part this version doesn't know."
	if PinballParts.is_line(part["type"]):
		var points = part.get("points")
		if typeof(points) != TYPE_ARRAY or points.size() < 2 or points.size() > MAX_POINTS:
			return "needs 2 to %d points." % MAX_POINTS
		for p in points:
			if typeof(p) != TYPE_ARRAY or p.size() != 2 or not _on_table(p[0], p[1]):
				return "has a point outside the table."
	elif not _on_table(part.get("x"), part.get("y")):
		return "is outside the table."
	var specs := PinballParts.settings(part["type"])
	for s in specs:
		var problem := BlockLibrary.check_param(specs[s]["label"], specs[s], part.get(s))
		if problem != "":
			return "has a wrong setting: %s" % problem
	if part.has("group") and not groups.has(part["group"]):
		return "is in a group that no longer exists."
	if typeof(part.get("sprite", "")) != TYPE_STRING:
		return "has a broken sprite."
	return ""


static func _check_sound_settings(sounds: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	if typeof(sounds.get("moments")) != TYPE_DICTIONARY or typeof(sounds.get("background")) != TYPE_STRING \
			or not sounds["moments"].values().all(func(v): return typeof(v) == TYPE_STRING):
		errors.append("The sound settings are broken.")
		return errors
	for moment in sounds["moments"]:
		if not PinballBlocks.SOUND_MOMENTS.has(moment):
			errors.append("A sound is set for a moment that does not exist (\"%s\")." % moment)
	return errors


static func _check_rules(definition: Dictionary) -> PackedStringArray:
	var compiled := BlockCompiler.new(PinballBlocks.library()).compile(definition["rules"])
	if not compiled.ok():
		return compiled.errors
	var parts := {}
	var lamps := {}
	for p in definition["parts"]:
		parts[p["id"]] = true
		if PinballParts.has_lamp(p["type"]):
			lamps[p["id"]] = true
	var groups := {}
	for g in definition["groups"]:
		groups[g["id"]] = true
	return AssetChecks.check_names(definition["rules"], PinballBlocks.library(),
		{"part": parts, "lamp": lamps, "group": groups},
		{"part": "a part", "lamp": "a light", "group": "a group"})


## Things that are allowed, but probably not meant.
static func hints(definition: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for side in ["left", "right"]:
		if not definition["parts"].any(func(p): return p["type"] == "flipper" and p["side"] == side):
			out.append("There is no %s flipper." % side)
	var cabinet := PinballCabinet.new(definition["table"])
	for p in definition["parts"]:
		if not PinballParts.is_line(p["type"]) and not cabinet.contains(PinballParts.position(p)):
			out.append("\"%s\" is outside the shell." % p["name"])
		elif p["type"] == "ramp" and not cabinet.contains(RampPath.new(p).line[-1]):
			out.append("\"%s\" ends outside the shell, so balls that take it are lost." % p["name"])
	for g in definition["groups"]:
		if not definition["parts"].any(func(p): return p.get("group", "") == g["id"] and PinballParts.has_lamp(p["type"])):
			out.append("Group \"%s\" has nothing that can be lit, so it is never complete." % g["name"])
	var changed := {}
	for r in definition["rules"]:
		for a in r.get("actions", []):
			if a.get("block", "") in ["set_var", "add_var"]:
				changed[a["params"]["var"]] = true
	for p in definition["parts"]:
		if p["type"] == "hole" and p["aim"] == "variable" and not changed.has(p["variable"]):
			out.append("\"%s\" throws by the variable \"%s\", but no rule changes it." % [p["name"], p["variable"]])
		if p["type"] == "picture" and p.get("sprite", "") == "":
			out.append("\"%s\" has no sprite yet." % p["name"])
	return out


## Every use of a sprite: [{"name", "sprite"}].
static func sprite_uses(definition: Dictionary) -> Array:
	return definition["parts"].filter(func(p): return p.get("sprite", "") != "").map(
		func(p): return {"name": "\"%s\"" % p["name"], "sprite": p["sprite"]})


## Every use of a sound: [{"name", "sound", "loop"}].
static func sound_uses(definition: Dictionary) -> Array:
	var uses := []
	var sounds: Dictionary = definition["sounds"]
	for moment in sounds["moments"]:
		uses.append({"name": "\"%s\"" % PinballBlocks.SOUND_MOMENTS.get(moment, moment), "sound": sounds["moments"][moment], "loop": false})
	if sounds["background"] != "":
		uses.append({"name": "The background", "sound": sounds["background"], "loop": true})
	for i in definition["rules"].size():
		for a in definition["rules"][i].get("actions", []):
			if a.get("block", "") == "play_sound":
				uses.append({"name": "Rule %d" % (i + 1), "sound": String(a.get("params", {}).get("sound", "")), "loop": false})
	return uses


static func _on_table(x, y) -> bool:
	return _in_range(x, -MARGIN, PinballParts.SIZE.x + MARGIN) and _in_range(y, -MARGIN, PinballParts.SIZE.y + MARGIN)


static func _in_range(value, lo: float, hi: float) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= lo and value <= hi
