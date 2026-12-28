class_name GameNpcs
extends RefCounted
## A game's neutral and friendly characters: they give clues, ask for things, and
## may need protection. They belong to the whole game and are optional in arcade
## format 16:
##   "npcs": [{"id", "name", "look" (see [method looks]), "sprite" (a sprite id, or
##     "" for the look), "radius" (of the hit circle in shooters), "move" (MOVES),
##     "talk" (the story text shown when the player meets them, or ""),
##     "wants" (the own item they ask for, or ""), "count" (how many of it),
##     "thanks" (the story text shown when they get it, or ""),
##     "reward" (an own item or one of the genre that they give for it, or at the
##     first meeting if they want nothing, or ""),
##     "health" (0: nothing can hurt them. Shooters count hits, beat 'em ups the
##     same points as the player's health), "hunted" (about half of the enemies go
##     after them)}]
## Each level can have some:
##   "placed_npcs": [{"id", "npc", "x", and "y" (beat 'em up) or "at" (shooters),
##     "talk" (optional: what they say in this place instead of their usual text),
##     "when" (optional, see [GameSwitches])}]
##
## They can speak in story texts ("who" is their id, see [GameStory]). Whether the
## player's own shots hurt them, stop at them or pass through is set by rules, see
## "Set friendly fire" and "Set shots at friends" in [ShooterBlocks].

const MAX_NPCS := 24
const MAX_PLACED := 40
const MAX_NAME := 16
const MAX_HEALTH := 999
const MOVES := {"stay": "Stays", "pace": "Paces", "follow": "Follows"}
## What the built-in ones look like: ships in shooters, people in beat 'em ups.
const SPACE_LOOKS := {"freighter": "Freighter", "scout": "Scout", "pod": "Rescue pod", "station": "Station"}
const STREET_LOOKS := {"kid": "Kid", "granny": "Granny", "worker": "Worker", "shopkeeper": "Shopkeeper", "medic": "Medic"}
const RADIUS := {"freighter": 7, "scout": 5, "pod": 5, "station": 10}


static func of(definition: Dictionary) -> Array:
	return definition.get("npcs", [])


static func looks(definition: Dictionary) -> Dictionary:
	return STREET_LOOKS if ScrollFrame.is_walking(definition) else SPACE_LOOKS


## NPC id -> NPC.
static func catalog(definition: Dictionary) -> Dictionary:
	var out := {}
	for npc in of(definition):
		out[npc["id"]] = npc
	return out


## The names rules use for them.
static func names(definition: Dictionary) -> Dictionary:
	var out := {}
	for npc in of(definition):
		out[npc["id"]] = npc["name"]
	return out


# --- Changing the list ----------------------------------------------------------------

## Adds one with a look that is not taken yet. Returns its id, or "" if there are
## too many.
static func add(definition: Dictionary) -> String:
	var npcs: Array = definition.get_or_add("npcs", [])
	if npcs.size() >= MAX_NPCS:
		return ""
	var n := 1
	while npcs.any(func(i): return i["id"] == "npc-%d" % n):
		n += 1
	var all := looks(definition)
	var free := all.keys().filter(func(l): return not npcs.any(func(i): return i["look"] == l))
	var look: String = all.keys()[0] if free.is_empty() else free[0]
	npcs.append({"id": "npc-%d" % n, "name": all[look] if not free.is_empty() else "NPC %d" % n, "look": look, "sprite": "", "radius": RADIUS.get(look, 7),
		"move": "stay", "talk": "", "wants": "", "count": 1, "thanks": "", "reward": "", "health": 0, "hunted": false})
	return "npc-%d" % n


## Takes one out of the game, everywhere it was placed. What it said is said by
## nobody now. Rules that name it stay, and the problems panel says so.
static func remove(definition: Dictionary, id: String) -> void:
	definition["npcs"] = of(definition).filter(func(n): return n["id"] != id)
	for part in GameLevels.parts(definition):
		if part.has("placed_npcs"):
			part["placed_npcs"] = part["placed_npcs"].filter(func(p): return p["npc"] != id)
	GameCutscenes.forget(definition, id)
	for story in GameStory.of(definition):
		for line in story["lines"]:
			if line["who"] == id:
				line["who"] = ""


## Empties the settings that name an item or a text which is taken out of the game.
static func forget(definition: Dictionary, id: String, keys: Array) -> void:
	for npc in of(definition):
		for key in keys:
			if npc[key] == id:
				npc[key] = ""
	for part in GameLevels.parts(definition):
		for piece in part.get("placed_npcs", []):
			if piece.get("talk", "") == id and "talk" in keys:
				piece.erase("talk")


## Puts one into the open level, see [method GameItems.put_piece]. Returns its
## index, or -1 if there are too many.
static func place(definition: Dictionary, npc: String, pos: Vector2) -> int:
	var placed: Array = definition.get_or_add("placed_npcs", [])
	if placed.size() >= MAX_PLACED:
		return -1
	var n := 1
	while placed.any(func(p): return p["id"] == "npc-at-%d" % n):
		n += 1
	placed.append({"id": "npc-at-%d" % n, "npc": npc})
	GameItems.put_piece(definition, placed[-1], pos)
	return placed.size() - 1


## The rule "NPC is lost: Lose the game" for one of them.
static func loss_rule(id: String) -> Dictionary:
	return {"event": ShooterBlocks.EVENT_NPC_LOST, "condition": {"block": "npc_is", "params": {"npc": id}}, "actions": [{"block": "lose_game"}]}


static func has_loss_rule(definition: Dictionary, id: String) -> bool:
	return definition["rules"].any(func(r):
		return r.get("event", "") == ShooterBlocks.EVENT_NPC_LOST and r.get("actions", []).any(func(a): return a.get("block", "") == "lose_game") \
			and (not r.has("condition") or r["condition"].get("params", {}).get("npc", "") == id))


# --- Checks -------------------------------------------------------------------------

## Problems in the list. Nothing that names one can be checked until this is
## empty. Expects that the items and story texts are fine.
static func check(definition: Dictionary) -> PackedStringArray:
	var npcs = definition.get("npcs", [])
	if typeof(npcs) != TYPE_ARRAY or npcs.size() > MAX_NPCS:
		return PackedStringArray(["The list of this game's NPCs is broken or has more than %d." % MAX_NPCS])
	var seen := {}
	var taken := ShooterBlocks.enemy_catalog(definition)
	for n in npcs:
		if typeof(n) != TYPE_DICTIONARY or not ["id", "name", "look", "sprite", "move", "talk", "wants", "thanks", "reward"].all(func(k): return typeof(n.get(k)) == TYPE_STRING) \
				or n["id"] in ["", "player"] or seen.has(n["id"]) or taken.has(n["id"]) or not looks(definition).has(n["look"]) or not MOVES.has(n["move"]) \
				or not GameItems.is_whole(n.get("radius"), 1, ArcadeFormat.MAX_HIT_RADIUS) or not GameItems.is_whole(n.get("count"), 1, GameItems.MAX_COUNT) \
				or not GameItems.is_whole(n.get("health"), 0, MAX_HEALTH) or typeof(n.get("hunted")) != TYPE_BOOL:
			return PackedStringArray(["One of this game's NPCs is broken."])
		seen[n["id"]] = true
	var errors := PackedStringArray()
	var items := GameItems.catalog(definition)
	var texts := GameStory.names(definition)
	for n in npcs:
		for key in ["talk", "thanks"]:
			if n[key] != "" and not texts.has(n[key]):
				errors.append("\"%s\" shows a story text that no longer exists." % n["name"])
		if n["wants"] != "" and not items.has(n["wants"]):
			errors.append("\"%s\" wants an item that no longer exists." % n["name"])
		elif n["wants"] != "" and n["count"] > items[n["wants"]]["max"]:
			errors.append("\"%s\" wants %d of \"%s\", but the player can only carry %d." % [n["name"], n["count"], items[n["wants"]]["name"], items[n["wants"]]["max"]])
		if n["reward"] != "" and not items.has(n["reward"]) and not n["reward"] in GameItems.effects(definition):
			errors.append("\"%s\" gives an item that no longer exists." % n["name"])
	return errors


## Problems with those placed in one level.
static func check_placed(definition: Dictionary) -> PackedStringArray:
	var broken := PackedStringArray(["The NPCs placed in the level are broken, or there are more than %d." % MAX_PLACED])
	var placed = definition.get("placed_npcs", [])
	if typeof(placed) != TYPE_ARRAY or placed.size() > MAX_PLACED:
		return broken
	var known := names(definition)
	var texts := GameStory.names(definition)
	var seen := {}
	for p in placed:
		if typeof(p) != TYPE_DICTIONARY or typeof(p.get("id")) != TYPE_STRING or seen.has(p["id"]) or typeof(p.get("npc")) != TYPE_STRING or not known.has(p["npc"]) \
				or typeof(p.get("talk", "")) != TYPE_STRING or p.get("talk", "") != "" and not texts.has(p["talk"]) \
				or not GameItems.has_place(definition, p):
			return broken
		seen[p["id"]] = true
		if GameItems.is_outside(definition, p):
			return PackedStringArray(["\"%s\" stands outside the level. Move or delete it." % known[p["npc"]]])
	return PackedStringArray()


## The sprites NPCs look like.
static func sprite_uses(definition: Dictionary) -> Array:
	return of(definition).filter(func(n): return n["sprite"] != "").map(func(n): return {"name": "\"%s\"" % n["name"], "sprite": n["sprite"]})


## NPCs that play, but probably not as meant. [param levels]: the definitions of
## all levels.
static func hints(levels: Array) -> PackedStringArray:
	var out := PackedStringArray()
	if of(levels[0]).is_empty():
		return out
	var placed := {}
	for level in levels:
		for p in level.get("placed_npcs", []):
			placed[p["npc"]] = true
	# Some are only there to play a part in a cutscene.
	for scene in GameCutscenes.of(levels[0]):
		for actor in scene["cast"]:
			placed[actor["who"]] = true
	var found := GameItems.findable(levels)
	var items := GameItems.catalog(levels[0])
	for n in of(levels[0]):
		if not placed.has(n["id"]):
			out.append("\"%s\" is not in the game yet. Pick the NPC in the list and click on the map." % n["name"])
			continue
		if n["wants"] != "" and not found.has(n["wants"]):
			out.append("\"%s\" wants \"%s\", but players cannot find one. Place it, put it in a crate or let a rule give it." % [n["name"], items[n["wants"]]["name"]])
		elif n["wants"] != "" and not GameItems.has_inventory(levels[0]) and not items[n["wants"]]["use"] in GameItems.USES:
			out.append("\"%s\" wants \"%s\", but that is used up as soon as it is picked up. Set its use to \"Carried only\"." % [n["name"], items[n["wants"]]["name"]])
		if n["hunted"] and n["health"] == 0:
			out.append("Enemies go after \"%s\", but nothing can hurt them. Give them some health." % n["name"])
	return out
