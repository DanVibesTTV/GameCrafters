class_name GameLevels
extends RefCounted
## Several levels in one arcade game, and the map between them (arcade format 16).
##
## A game with one level has neither "levels" nor "map" and is stored as it
## always was. A game with more has both:
##   "levels": [{"id", "name" (may be ""), "next": [ids of the levels it leads to],
##     "data": {...}}]
##   "map": {"numbering" (NUMBERINGS), "per_world"}
##
## Levels are points joined by "next". For now they have to form one line from
## the first to the last; a map with branches can later use the same data.
##
## One level is always "open": its parts (LEVEL_KEYS) are in the definition
## itself, as in a game with one level, and it has no "data". So the editor, and
## any tool that knows nothing about levels, works on that level. The others
## keep the same parts in their "data". Saved files have the first level open.
##
## Everything else in the definition belongs to the whole game. Rules do too,
## unless they are marked "level_only" or name something that only their level
## has (see [method is_own_rule]). The game's rules run before the level's own.

const MAX_LEVELS := 45
const MAX_NAME := 24
## "plain" counts 1, 2, 3. "worlds" counts 1-1, 1-2, and so on, then 2-1.
const NUMBERINGS := ["plain", "worlds"]
const MAX_PER_WORLD := 9
## The parts of a definition that each level has for itself. "start" (where the
## player begins) and "rules" are kept as well, see [method _take_out].
const LEVEL_KEYS := ["field", "enemies", "waves", "blocks", "sections", "segments", "props", "decor", "arena", "background", "music"]
## Settings of rule blocks that name a part of one level.
const LEVEL_PARAMS := ["wave", "block_section", "segment"]


static func has_levels(definition: Dictionary) -> bool:
	return definition.has("levels")


## The levels in the order they are played. A game with one level has one
## without a name.
static func list(definition: Dictionary) -> Array:
	return definition["levels"] if has_levels(definition) else [{"id": "level-1", "name": "", "next": []}]


static func index_of(definition: Dictionary, id: String) -> int:
	return list(definition).find_custom(func(l): return l["id"] == id)


## The id of the level whose parts are in the definition itself.
static func open_id(definition: Dictionary) -> String:
	for l in list(definition):
		if not l.has("data"):
			return l["id"]
	return ""


## The level that comes after this one, or "" after the last.
static func next_of(definition: Dictionary, id: String) -> String:
	var next: Array = list(definition)[index_of(definition, id)]["next"]
	return "" if next.is_empty() else next[0]


# --- Numbers ------------------------------------------------------------------------

static func default_map() -> Dictionary:
	return {"numbering": "worlds", "per_world": 3}


static func in_worlds(definition: Dictionary) -> bool:
	return definition.get("map", {}).get("numbering", "plain") == "worlds"


## How many levels one page of the map shows: a world, or nine levels.
static func per_page(definition: Dictionary) -> int:
	return int(definition["map"]["per_world"]) if in_worlds(definition) else 9


## "1-2" or "2".
static func number(definition: Dictionary, index: int) -> String:
	if not in_worlds(definition):
		return str(index + 1)
	var per_world := per_page(definition)
	return "%d-%d" % [index / per_world + 1, index % per_world + 1]


## "Level 1-2", with its name if it has one.
static func label(definition: Dictionary, index: int) -> String:
	var name: String = list(definition)[index]["name"]
	return "Level %s%s" % [number(definition, index), "" if name == "" else ": " + name]


# --- One level as a game of its own ---------------------------------------------------

## The definition of one level, ready to be checked or played like a game with
## one level. It shares its parts with [param definition], so don't change it.
static func level_definition(definition: Dictionary, id: String) -> Dictionary:
	if not has_levels(definition):
		return definition
	var out := definition.duplicate()
	out["levels"] = definition["levels"].map(func(l): return l.duplicate())
	open_level(out, id)
	out.erase("levels")
	out.erase("map")
	return out


## The definitions of all levels.
static func all(definition: Dictionary) -> Array:
	if not has_levels(definition):
		return [definition]
	# The same as level_definition for each, with the shared part made once.
	var open := definition.duplicate()
	sort_rules(open)
	open.erase("levels")
	open.erase("map")
	var shared := open.duplicate()
	_take_out(shared)
	return definition["levels"].map(func(l):
		if not l.has("data"):
			return open
		var level := shared.duplicate()
		_put_in(level, l["data"])
		return level)


## The dictionaries that hold the parts of each level, for changes that concern
## all of them (a type of the game's own is taken out).
static func parts(definition: Dictionary) -> Array:
	return [definition] + list(definition).filter(func(l): return l.has("data")).map(func(l): return l["data"])


## The document as it is saved: with the first level open. Shares everything
## with [param document].
static func saved(document: Dictionary) -> Dictionary:
	var definition: Dictionary = document["definition"]
	if not has_levels(definition) or open_id(definition) == definition["levels"][0]["id"]:
		return document
	var out := document.duplicate()
	var copy := definition.duplicate()
	copy["levels"] = definition["levels"].map(func(l): return l.duplicate())
	open_level(copy, copy["levels"][0]["id"])
	out["definition"] = copy
	return out


## Puts the parts of level [param id] into the definition, and those of the
## open level away into its "data".
static func open_level(definition: Dictionary, id: String) -> void:
	if not has_levels(definition):
		return
	var wanted: Dictionary = definition["levels"][index_of(definition, id)]
	if wanted.has("data"):
		var open: Dictionary = definition["levels"][index_of(definition, open_id(definition))]
		open["data"] = _take_out(definition)
		_put_in(definition, wanted["data"])
		wanted.erase("data")
	sort_rules(definition)


static func _take_out(definition: Dictionary) -> Dictionary:
	var data := {"start": {"x": definition["player"]["x"], "y": definition["player"]["y"]}}
	for key in LEVEL_KEYS:
		if definition.has(key):
			data[key] = definition[key]
			definition.erase(key)
	var lib := ShooterBlocks.library_for(data)
	data["rules"] = definition["rules"].filter(is_own_rule.bind(lib))
	definition["rules"] = definition["rules"].filter(func(r): return not is_own_rule(r, lib))
	return data


static func _put_in(definition: Dictionary, data: Dictionary) -> void:
	for key in LEVEL_KEYS:
		if data.has(key):
			definition[key] = data[key]
	definition["player"] = definition["player"].duplicate()
	definition["player"].merge(data["start"], true)
	definition["rules"] = definition["rules"] + data["rules"]


# --- Rules --------------------------------------------------------------------------

## True for a rule that belongs to one level: its maker said so, or it names a
## wave, section or segment.
static func is_own_rule(rule, lib: BlockLibrary) -> bool:
	return typeof(rule) == TYPE_DICTIONARY and (rule.get("level_only", false) or names_level_part(rule, lib))


static func names_level_part(rule: Dictionary, lib: BlockLibrary) -> bool:
	var blocks := []
	if typeof(rule.get("actions")) == TYPE_ARRAY:
		blocks.append_array(rule["actions"])
	blocks.append(rule.get("condition"))
	while not blocks.is_empty():
		var b = blocks.pop_back()
		if typeof(b) != TYPE_DICTIONARY:
			continue
		if typeof(b.get("children")) == TYPE_ARRAY:
			blocks.append_array(b["children"])
		var id := str(b.get("block", ""))
		var params: Dictionary = lib.conditions.get(id, lib.actions.get(id, {})).get("params", {})
		if params.values().any(func(p): return p.get("type", "") in LEVEL_PARAMS):
			return true
	return false


## The game's rules first, then those of the open level. Otherwise their order stays.
static func sort_rules(definition: Dictionary) -> void:
	if not has_levels(definition):
		return
	var lib := ShooterBlocks.library_for(definition)
	var rules: Array = definition["rules"]
	var own := rules.filter(is_own_rule.bind(lib))
	definition["rules"] = rules.filter(func(r): return not is_own_rule(r, lib)) + own


## How many of the open level's rules are the whole game's.
static func shared_rule_count(definition: Dictionary) -> int:
	var lib := ShooterBlocks.library_for(definition)
	return definition["rules"].filter(func(r): return not is_own_rule(r, lib)).size()


# --- Changing the list ----------------------------------------------------------------

## Adds an empty level after the open one, with the same music and background,
## and opens it. Returns its id, or "" if there is no room for more.
static func add(definition: Dictionary) -> String:
	var data := _take_out(ArcadeFormat.default_definition(definition["field"]["scroll"]))
	data["rules"] = []
	for key in ["music", "background"]:
		if definition.has(key):
			data[key] = definition[key].duplicate(true)
		else:
			data.erase(key)
	return _insert(definition, data)


## Adds a copy of the open level after it, with the level's own rules, and opens it.
static func copy(definition: Dictionary) -> String:
	var data := _take_out(definition.duplicate())
	return _insert(definition, data.duplicate(true))


static func _insert(definition: Dictionary, data: Dictionary) -> String:
	if list(definition).size() >= MAX_LEVELS:
		return ""
	if not has_levels(definition):
		definition["levels"] = list(definition)
		definition["map"] = default_map()
	var levels: Array = definition["levels"]
	var n := levels.size() + 1
	while index_of(definition, "level-%d" % n) >= 0:
		n += 1
	var id := "level-%d" % n
	levels.insert(index_of(definition, open_id(definition)) + 1, {"id": id, "name": "", "next": [], "data": data})
	_join(levels)
	open_level(definition, id)
	return id


## Takes a level out. The last one left makes it a game with one level again.
static func remove(definition: Dictionary, id: String) -> void:
	var levels: Array = definition["levels"]
	var i := index_of(definition, id)
	if open_id(definition) == id:
		open_level(definition, levels[i + 1 if i + 1 < levels.size() else i - 1]["id"])
	levels.remove_at(i)
	_join(levels)
	if levels.size() == 1:
		definition.erase("levels")
		definition.erase("map")
		for r in definition["rules"]:
			r.erase("level_only")


## Moves a level one place up (-1) or down (1) the list.
static func move(definition: Dictionary, id: String, by: int) -> void:
	var levels: Array = definition["levels"]
	var i := index_of(definition, id)
	if i + by < 0 or i + by >= levels.size():
		return
	levels.insert(i + by, levels.pop_at(i))
	_join(levels)


## Makes the list one line: each level leads to the one after it.
static func _join(levels: Array) -> void:
	for i in levels.size():
		levels[i]["next"] = [levels[i + 1]["id"]] if i + 1 < levels.size() else []


# --- Checks -------------------------------------------------------------------------

## Problems that make the levels unreadable. Nothing else here can be used on a
## definition until this is empty.
static func check_shape(definition: Dictionary) -> PackedStringArray:
	var broken := PackedStringArray(["The list of levels is broken."])
	var levels = definition.get("levels")
	if typeof(levels) != TYPE_ARRAY or levels.is_empty() or levels.size() > MAX_LEVELS \
			or typeof(definition.get("player")) != TYPE_DICTIONARY or typeof(definition.get("rules")) != TYPE_ARRAY \
			or typeof(definition.get("field")) != TYPE_DICTIONARY:
		return broken
	var seen := {}
	var open := 0
	for l in levels:
		if typeof(l) != TYPE_DICTIONARY or typeof(l.get("id")) != TYPE_STRING or l["id"] == "" or seen.has(l["id"]) \
				or typeof(l.get("name")) != TYPE_STRING or typeof(l.get("next")) != TYPE_ARRAY:
			return broken
		seen[l["id"]] = true
		if not l.has("data"):
			open += 1
			continue
		var data = l["data"]
		if typeof(data) != TYPE_DICTIONARY or typeof(data.get("rules")) != TYPE_ARRAY or typeof(data.get("start")) != TYPE_DICTIONARY \
				or not ["x", "y"].all(func(k): return typeof(data["start"].get(k)) in [TYPE_INT, TYPE_FLOAT]) \
				or typeof(data.get("field")) != TYPE_DICTIONARY:
			return broken
		if data["field"].get("scroll") != definition["field"].get("scroll"):
			return PackedStringArray(["All levels of a game must be the same kind of game."])
	if open != 1 or not ["x", "y"].all(func(k): return typeof(definition["player"].get(k)) in [TYPE_INT, TYPE_FLOAT]):
		return broken
	for i in levels.size():
		if levels[i]["next"] != ([levels[i + 1]["id"]] if i + 1 < levels.size() else []):
			return PackedStringArray(["The levels must follow each other in one line."])
	var map = definition.get("map")
	if typeof(map) != TYPE_DICTIONARY or not map.get("numbering") in NUMBERINGS or not typeof(map.get("per_world")) in [TYPE_INT, TYPE_FLOAT] \
			or map["per_world"] < 1 or map["per_world"] > MAX_PER_WORLD:
		return PackedStringArray(["The settings of the level map are broken."])
	return PackedStringArray()


## Runs [param check] (definition of a level -> PackedStringArray) on every
## level. What is said about all of them is said once, the rest names its level.
static func in_each(definition: Dictionary, check: Callable) -> PackedStringArray:
	var found := all(definition).map(check)
	var out := PackedStringArray()
	for i in found.size():
		for text in found[i]:
			if found.all(func(f): return text in f):
				if not text in out:
					out.append(text)
			else:
				out.append("%s: %s" % ["Level " + number(definition, i), text])
	return out


## Things that play, but are probably mistakes.
static func hints(definition: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var levels := all(definition)
	var lib := ShooterBlocks.library_for(definition)
	for i in levels.size():
		if i > 0 and levels[i]["rules"].any(func(r): return r["event"] == ShooterBlocks.EVENT_GAME_START and is_own_rule(r, lib)):
			out.append("Level %s: \"Game starts\" only happens in the first level. Use \"Level begins\" here." % number(definition, i))
		if i + 1 < levels.size() and levels[i].get("arena", {}).get("endless", false):
			out.append("Level %s is endless, so the levels after it are never reached." % number(definition, i))
	return out
