class_name GameStory
extends RefCounted
## A game's story texts: conversations in speech bubbles, which stop the game
## until the player clicks them away, and tickers that scroll across the top or
## the bottom while the game goes on. They belong to the whole game and are
## optional in arcade format 16:
##   "story": [{"id", "name" (for the editor), "show" (SHOWS), "speed" (SPEEDS, of a
##     ticker), "lines": [{"who", "name" (shown to players, or ""), "text"}]}]
## "who" speaks: "" (nobody, a narrator), "player", an enemy type, an NPC ([GameNpcs]),
## or the id of a sprite. A bubble points at the speaker if that is on the screen, and shows its
## picture otherwise.
##
## The rule block "Show story text" shows one, so do NPCs, and places in each level:
##   "story_spots": [{"id", "story", "x", and "y" (beat 'em up) or "at" (shooters),
##     "again" (true: each time the level is played, not once in a game)}]
## In a level that scrolls, a spot is a line the player reaches. In Wave Survival
## it is a circle around the point.

const MAX_STORIES := 60
const MAX_LINES := 20
const MAX_SPOTS := 60
const MAX_NAME := 24
const MAX_TEXT := 160
const SHOWS := {"bubbles": "Speech bubbles", "top": "Ticker at the top", "bottom": "Ticker at the bottom"}
## Pixels a ticker moves in each tick.
const SPEEDS := {"slow": 0.5, "normal": 0.9, "fast": 1.5}
## How close the player must come to a spot in Wave Survival.
const REACH := 28.0


static func of(definition: Dictionary) -> Array:
	return definition.get("story", [])


static func find(definition: Dictionary, id: String) -> Dictionary:
	for s in of(definition):
		if s["id"] == id:
			return s
	return {}


## The names rules use for the texts.
static func names(definition: Dictionary) -> Dictionary:
	var out := {}
	for s in of(definition):
		out[s["id"]] = s["name"]
	return out


static func is_ticker(story: Dictionary) -> bool:
	return story["show"] != "bubbles"


## Speakers that are sprites, with the name of the text they speak in.
static func sprite_uses(definition: Dictionary) -> Array:
	var out := []
	var enemies := ShooterBlocks.enemy_catalog(definition)
	var npcs := GameNpcs.names(definition)
	for s in of(definition):
		for line in s["lines"]:
			if not line["who"] in ["", "player"] and not enemies.has(line["who"]) and not npcs.has(line["who"]):
				out.append({"name": "The speaker in \"%s\"" % s["name"], "sprite": line["who"]})
	return out


# --- Changing the list ----------------------------------------------------------------

static func _free_id(list: Array, prefix: String) -> String:
	var n := 1
	while list.any(func(s): return s["id"] == "%s-%d" % [prefix, n]):
		n += 1
	return "%s-%d" % [prefix, n]


## Adds a text with one line. Returns its id, or "" if there are too many.
static func add(definition: Dictionary) -> String:
	var list: Array = definition.get_or_add("story", [])
	if list.size() >= MAX_STORIES:
		return ""
	var id := _free_id(list, "story")
	list.append({"id": id, "name": "Text %s" % id.trim_prefix("story-"), "show": "bubbles", "speed": "normal", "lines": [new_line()]})
	return id


static func new_line() -> Dictionary:
	return {"who": "player", "name": "", "text": "Hello!"}


## Takes a text out of the game, with its spots in every level. Rules that name it
## stay, and the problems panel says so.
static func remove(definition: Dictionary, id: String) -> void:
	definition["story"] = of(definition).filter(func(s): return s["id"] != id)
	for part in GameLevels.parts(definition):
		if part.has("story_spots"):
			part["story_spots"] = part["story_spots"].filter(func(p): return p["story"] != id)
	GameNpcs.forget(definition, id, ["talk", "thanks"])


## Lets a text start at a point of the open level. Returns the index of the spot,
## or -1 if there are too many.
static func place(definition: Dictionary, story: String, pos: Vector2) -> int:
	var spots: Array = definition.get_or_add("story_spots", [])
	if spots.size() >= MAX_SPOTS:
		return -1
	spots.append({"id": _free_id(spots, "spot"), "story": story, "again": false})
	GameItems.put_piece(definition, spots[-1], pos)
	return spots.size() - 1


# --- Checks -------------------------------------------------------------------------

## Problems in the list of texts. Nothing that names one can be checked until this
## is empty.
static func check(definition: Dictionary) -> PackedStringArray:
	var broken := PackedStringArray(["The list of this game's story texts is broken or has more than %d." % MAX_STORIES])
	var list = definition.get("story", [])
	if typeof(list) != TYPE_ARRAY or list.size() > MAX_STORIES:
		return broken
	var seen := {}
	var errors := PackedStringArray()
	for s in list:
		if typeof(s) != TYPE_DICTIONARY or not ["id", "name", "show", "speed"].all(func(k): return typeof(s.get(k)) == TYPE_STRING) or s["id"] == "" \
				or seen.has(s["id"]) or not SHOWS.has(s["show"]) or not SPEEDS.has(s["speed"]) or typeof(s.get("lines")) != TYPE_ARRAY or s["lines"].size() > MAX_LINES:
			return broken
		seen[s["id"]] = true
		for line in s["lines"]:
			if typeof(line) != TYPE_DICTIONARY or not ["who", "name", "text"].all(func(k): return typeof(line.get(k)) == TYPE_STRING) or line["text"].length() > MAX_TEXT or line["name"].length() > MAX_NAME:
				return broken
		if not s["lines"].any(func(l): return l["text"].strip_edges() != ""):
			errors.append("The story text \"%s\" is empty." % s["name"])
	return errors


## Problems with the places in one level where texts start.
static func check_spots(definition: Dictionary) -> PackedStringArray:
	var broken := PackedStringArray(["The places where story texts start are broken, or there are more than %d." % MAX_SPOTS])
	var spots = definition.get("story_spots", [])
	if typeof(spots) != TYPE_ARRAY or spots.size() > MAX_SPOTS:
		return broken
	var known := names(definition)
	var seen := {}
	for p in spots:
		if typeof(p) != TYPE_DICTIONARY or typeof(p.get("id")) != TYPE_STRING or seen.has(p["id"]) or typeof(p.get("story")) != TYPE_STRING \
				or not known.has(p["story"]) or typeof(p.get("again")) != TYPE_BOOL or not GameItems.has_place(definition, p):
			return broken
		seen[p["id"]] = true
		if GameItems.is_outside(definition, p):
			return PackedStringArray(["The place where \"%s\" starts lies outside the level. Move or delete it." % known[p["story"]]])
	return PackedStringArray()


## Texts that never show. [param levels]: the definitions of all levels.
static func hints(levels: Array) -> PackedStringArray:
	var used := {}
	for level in levels:
		for p in level.get("story_spots", []):
			used[p["story"]] = true
		for p in level.get("placed_npcs", []):
			var npc: Dictionary = GameNpcs.catalog(level)[p["npc"]]
			used[p.get("talk", npc["talk"])] = true
			if npc["wants"] != "":
				used[npc["thanks"]] = true
		for r in level["rules"]:
			for a in r.get("actions", []):
				if a.get("block", "") == "show_story":
					used[a["params"]["story"]] = true
	var out := PackedStringArray()
	for s in of(levels[0]):
		if not used.has(s["id"]):
			out.append("Nothing shows the story text \"%s\" yet. Place it in a level, let an NPC say it, or use the action \"Show story text\" in a rule." % s["name"])
	return out
