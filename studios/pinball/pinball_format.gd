class_name PinballFormat
extends RefCounted
## The saved format of pinball tables: schema, validation and upgrades.
##
## Document: { "format_version", "manifest" (genre "pinball.table"), "definition", "assets" }
##    1  the first version
##    2  "table.shell" and "table.plunger", and the part "ramp"
##    3  flippers can be turned, slings turned and sized, and holes have "aim"
##    4  parts have a "layer", ramps "from" and "to", the parts "floor", "layer_hole" and "one_way",
##       lamps "start" and can blink, pictures can be turned, and the light blocks have a state
##    5  "nudge"
##    6  the part "text", and values in braces in messages (PinballText)
##    7  holes have an "exit", the parts "spinner" and "magnet", and rules change colors
##    8  "ball_weight"
##    9  "table" has "friction"
##
## Definition:
##   seed         random seed, so rules with a chance repeat
##   table        { "theme": PinballArt.THEMES, "gravity": percent of a normal table's slope,
##                  "friction": percent of a real table's friction (0 = perfectly smooth),
##                  "shell": { "points": [[x, y], ...], "round": corner radius, "color": "theme" or a part color },
##                  "plunger": { "x", "y": where a ball waits, "top": where its lane ends } }. See PinballCabinet.
##   balls        balls per game
##   ball_weight  percent of a normal ball's weight. Kicks and flippers move a heavy ball more slowly.
##   ball_save    seconds after a launch in which a lost ball comes back (0 = off)
##   nudge        { "strength": percent (0 = the table can't be nudged), "warnings": before a tilt }
##   parts        [{ "id", "type", "name", "x", "y", settings..., "group"?, "sprite"?,
##                   "sprite_lit"?, "sprite_blinking"?, "sprite_angle"? }]
##                Walls, ramps and floors have "points": [[x, y], ...] in place of x and y. See PinballParts.
##   groups       [{ "id", "name" }]; a group is complete when all its lamps are lit
##   rules        block graphs, see BlockCompiler and PinballBlocks
##   music        { "song", "start_section" }
##   sounds       { "moments": { moment: sound id }, "background": loop sound id or "" }
##
## Pinball counts its format versions apart from the arcade's.

const GENRE := "pinball.table"
const CURRENT_VERSION := 9
const MAX_PARTS := 300
## Of a ball, in percent.
const MIN_WEIGHT := 50
const MAX_WEIGHT := 300
## Of a table, in percent of a real one's.
const MAX_FRICTION := 200
const MAX_POINTS := 40
## Every ramp needs a collision layer of its own.
const MAX_RAMPS := 12
const MAX_GROUPS := 32
const MAX_NAME := 24
## Parts may reach this far over the edge, for walls that meet the cabinet.
const MARGIN := 20


## Source version -> function, one per step. Add one with every format change.
static func migrations() -> Dictionary:
	return {1: _v1_to_v2, 2: _v2_to_v3, 3: _v3_to_v4, 4: _v4_to_v5, 5: func(document): return document, 6: _v6_to_v7, 7: _v7_to_v8, 8: _v8_to_v9}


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


## Everything was on one layer, and lights were only on or off.
static func _v3_to_v4(document: Dictionary) -> Dictionary:
	var definition = document.get("definition")
	if typeof(definition) != TYPE_DICTIONARY:
		return document
	if typeof(definition.get("parts")) == TYPE_ARRAY:
		for part in definition["parts"]:
			if typeof(part) != TYPE_DICTIONARY or typeof(part.get("type")) != TYPE_STRING:
				continue
			part.merge({"from": "lower", "to": "lower"} if part["type"] == "ramp" else {"layer": "lower"})
			if PinballParts.has_lamp(part["type"]):
				part.merge({"start": "off"})
			if part["type"] == "picture":
				part.merge({"angle": 0})
	if typeof(definition.get("rules")) == TYPE_ARRAY:
		for block in rule_blocks(definition["rules"]):
			var now: Array = {"light": ["set_light", "lit"], "unlight": ["set_light", "off"], "light_on": ["light_is", "lit"]}.get(block.get("block"), [])
			if not now.is_empty() and typeof(block.get("params")) == TYPE_DICTIONARY:
				block["block"] = now[0]
				block["params"]["state"] = now[1]
	return document


static func _v4_to_v5(document: Dictionary) -> Dictionary:
	if typeof(document.get("definition")) == TYPE_DICTIONARY:
		document["definition"].merge({"nudge": {"strength": 100, "warnings": 2}})
	return document


## A ball always came out of the hole it fell in.
static func _v6_to_v7(document: Dictionary) -> Dictionary:
	var definition = document.get("definition")
	if typeof(definition) == TYPE_DICTIONARY and typeof(definition.get("parts")) == TYPE_ARRAY:
		for part in definition["parts"]:
			if typeof(part) == TYPE_DICTIONARY and typeof(part.get("type")) == TYPE_STRING and part["type"] == "hole":
				part.merge({"exit": PinballParts.NO_EXIT})
	return document


static func _v7_to_v8(document: Dictionary) -> Dictionary:
	if typeof(document.get("definition")) == TYPE_DICTIONARY:
		document["definition"].merge({"ball_weight": 100})
	return document


static func _v8_to_v9(document: Dictionary) -> Dictionary:
	if typeof(document.get("definition")) == TYPE_DICTIONARY and typeof(document["definition"].get("table")) == TYPE_DICTIONARY:
		document["definition"]["table"].merge({"friction": 0})
	return document


## Every condition and action of the rules, also those inside others. Skips broken ones.
static func rule_blocks(rules: Array) -> Array:
	var out := []
	for rule in rules:
		if typeof(rule) != TYPE_DICTIONARY:
			continue
		var waiting := [rule.get("condition")]
		if typeof(rule.get("actions")) == TYPE_ARRAY:
			waiting.append_array(rule["actions"])
		while not waiting.is_empty():
			var block = waiting.pop_back()
			if typeof(block) != TYPE_DICTIONARY:
				continue
			out.append(block)
			if typeof(block.get("children")) == TYPE_ARRAY:
				waiting.append_array(block["children"])
	return out


## The texts that rules have in a setting, such as the names of all variables
## ("var"). [param blocks] narrows it down to some blocks.
static func rule_names(rules: Array, setting: String, blocks: Array = []) -> Array:
	var out := {}
	for block in rule_blocks(rules):
		var params = block.get("params")
		if typeof(params) == TYPE_DICTIONARY and typeof(params.get(setting)) == TYPE_STRING and (blocks.is_empty() or block.get("block") in blocks):
			out[params[setting]] = true
	return out.keys()


static func _standard_machine() -> Dictionary:
	var shell := PinballCabinet.preset(PinballCabinet.SHELLS, "round")
	shell["color"] = "theme"
	return {"shell": shell, "plunger": PinballCabinet.preset(PinballCabinet.PLUNGERS, "right")}


static func new_document(title: String = "Untitled table") -> Dictionary:
	var table := {"theme": PinballArt.THEMES.keys()[0], "gravity": 100, "friction": 0}
	table.merge(_standard_machine())
	return {
		"format_version": CURRENT_VERSION,
		"manifest": GamePackage.new_manifest(GENRE, title),
		"definition": {
			"seed": 1,
			"table": table,
			"balls": 3,
			"ball_weight": 100,
			"ball_save": 8,
			"nudge": {"strength": 100, "warnings": 2},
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
	if not _in_range(definition["table"].get("friction"), 0, MAX_FRICTION):
		errors.append("The table's friction must be between 0%% and %d%%." % MAX_FRICTION)
	errors.append_array(_check_machine(definition["table"]))
	if not _in_range(definition.get("balls"), 1, 9):
		errors.append("A game needs 1 to 9 balls.")
	if not _in_range(definition.get("ball_weight"), MIN_WEIGHT, MAX_WEIGHT):
		errors.append("The ball's weight must be between %d%% and %d%%." % [MIN_WEIGHT, MAX_WEIGHT])
	if not _in_range(definition.get("ball_save"), 0, 60):
		errors.append("Balls can be saved for 0 to 60 seconds after a launch.")
	var nudge = definition.get("nudge")
	if typeof(nudge) != TYPE_DICTIONARY or not _in_range(nudge.get("strength"), 0, 200) or not _in_range(nudge.get("warnings"), 0, 5):
		errors.append("The table's nudge settings are broken.")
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
	for part in definition["parts"]:
		if part["type"] == "hole" and part["exit"] != PinballParts.NO_EXIT \
				and not definition["parts"].any(func(p): return p["type"] == "hole" and p["id"] == part["exit"]):
			errors.append("The hole that \"%s\" leads to no longer exists. Pick another one." % part["name"])
		if part["type"] == "floor" and Geometry2D.triangulate_polygon(PinballParts.floor_outline(part)).is_empty():
			errors.append("The edge of \"%s\" crosses itself. Drag its points apart." % part["name"])
	return errors


## What is wrong with one part, or "".
static func check_part(part, groups: Dictionary) -> String:
	if typeof(part) != TYPE_DICTIONARY or typeof(part.get("id")) != TYPE_STRING or typeof(part.get("name")) != TYPE_STRING:
		return "is broken."
	if typeof(part.get("type")) != TYPE_STRING or not PinballParts.TYPES.has(part["type"]):
		return "is a kind of part this version doesn't know."
	if PinballParts.is_line(part["type"]):
		var points = part.get("points")
		var least := 3 if part["type"] == "floor" else 2
		if typeof(points) != TYPE_ARRAY or points.size() < least or points.size() > MAX_POINTS:
			return "needs %d to %d points." % [least, MAX_POINTS]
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
	if PinballParts.SPRITE_KEYS.any(func(k): return typeof(part.get(k, "")) != TYPE_STRING) or not _in_range(part.get("sprite_angle", 0), 0, 359):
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
	var holes := {}
	var magnets := {}
	var colored := {}
	for p in definition["parts"]:
		parts[p["id"]] = true
		if PinballParts.has_lamp(p["type"]):
			lamps[p["id"]] = true
		if p["type"] == "hole":
			holes[p["id"]] = true
		if p["type"] == "magnet":
			magnets[p["id"]] = true
		if p["type"] in PinballParts.WITH_COLOR:
			colored[p["id"]] = true
	var groups := {}
	for g in definition["groups"]:
		groups[g["id"]] = true
	var live := {}
	for p in definition["parts"]:
		live.merge(PinballParts.variables(p))
	var errors := PackedStringArray()
	for i in definition["rules"].size():
		for name in rule_names([definition["rules"][i]], "var"):
			if PinballParts.is_live(name) and not live.has(name):
				errors.append("Rule %d uses \"%s\", but no part with that name has a %s." % [i + 1, name, name.get_slice(".", 0)])
	errors.append_array(AssetChecks.check_names(definition["rules"], PinballBlocks.library(),
		{"part": parts, "lamp": lamps, "group": groups, "hole": holes, "magnet": magnets, "colored": colored},
		{"part": "a part", "lamp": "a light", "group": "a group", "hole": "a hole", "magnet": "a magnet", "colored": "a part"}))
	return errors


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
	_layer_hints(definition, out)
	var changed := rule_names(definition["rules"], "var", ["set_var", "add_var"])
	var started := rule_names(definition["rules"], "timer", ["start_timer"])
	for name in rule_names(definition["rules"], "timer", ["timer_is", "timer_running"]):
		if not name in started:
			out.append("Rules wait for the timer \"%s\", but no rule starts it." % name)
	var known := rule_names(definition["rules"], "var") + PinballText.GAME
	for p in definition["parts"]:
		known.append_array(PinballParts.variables(p).keys())
	for timer in started:
		known.append(PinballText.TIME + timer)
	for p in definition["parts"]:
		if p["type"] == "text":
			_text_hints("\"%s\"" % p["name"], p["text"], known, out)
	for i in definition["rules"].size():
		for text in rule_names([definition["rules"][i]], "text", ["show_message"]):
			_text_hints("Rule %d" % (i + 1), text, known + PinballText.FROM_RULE, out)
	for p in definition["parts"]:
		if p["type"] == "hole" and p["aim"] == "variable" and not p["variable"] in changed:
			out.append("\"%s\" throws by the variable \"%s\", but no rule changes it." % [p["name"], p["variable"]])
		if p["type"] == "magnet" and not p["on"] and rule_names(definition["rules"], "magnet", ["set_magnet"]).find(p["id"]) < 0:
			out.append("\"%s\" is off, and no rule switches it on." % p["name"])
		if p["type"] == "picture" and p.get("sprite", "") == "":
			out.append("\"%s\" has no sprite yet." % p["name"])
	return out


static func _text_hints(who: String, text: String, known: Array, out: PackedStringArray) -> void:
	for name in PinballText.names(text):
		if not name in known:
			out.append("%s shows {%s}, but no rule sets it, so it stays 0." % [who, name])


static func _layer_hints(definition: Dictionary, out: PackedStringArray) -> void:
	var parts: Array = definition["parts"]
	var floors := parts.filter(func(p): return p["type"] == "floor")
	var outlines := floors.map(PinballParts.floor_outline)
	var on_floor := func(at: Vector2): return outlines.any(func(o): return Geometry2D.is_point_in_polygon(at, o))
	var ramps := parts.filter(func(p): return p["type"] == "ramp")
	for p in parts:
		if p["type"] == "ramp":
			var line := RampPath.new(p).line
			if p["from"] == "upper" and not on_floor.call(line[0]):
				out.append("\"%s\" starts on layer 2, but there is no upper floor under its start." % p["name"])
			if p["to"] == "upper" and not on_floor.call(line[-1]):
				out.append("\"%s\" ends on layer 2, but there is no upper floor under its end." % p["name"])
		elif PinballParts.level(p) == 1 and p["type"] != "floor" and not on_floor.call(PinballParts.position(p)):
			out.append("\"%s\" is on layer 2, but there is no upper floor under it." % p["name"])
	if not floors.is_empty() and not ramps.any(func(r): return r["to"] == "upper"):
		out.append("No ramp ends on layer 2, so balls never get up there.")
	for i in floors.size():
		var inside := func(at: Vector2): return Geometry2D.is_point_in_polygon(at, outlines[i])
		if floors[i]["edge"] == "closed" and not ramps.any(func(r): return r["from"] == "upper" and inside.call(RampPath.new(r).line[0])) \
				and not parts.any(func(p): return p["type"] == "layer_hole" and inside.call(PinballParts.position(p))):
			out.append("Balls can't leave \"%s\". Open its rail, or add a layer hole or a ramp down." % floors[i]["name"])


## Every use of a sprite: [{"name", "sprite"}].
static func sprite_uses(definition: Dictionary) -> Array:
	var uses := []
	for p in definition["parts"]:
		for key in PinballParts.SPRITE_KEYS:
			if p.get(key, "") != "":
				uses.append({"name": "\"%s\"" % p["name"], "sprite": p[key]})
	return uses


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
