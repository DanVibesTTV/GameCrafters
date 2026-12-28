class_name GameSwitches
extends RefCounted
## Story switches: yes/no notes the game remembers across its levels, such as "Rosa
## has left 1-3". They belong to the whole game and are optional in arcade format 16:
##   "switches": [{"id", "name"}]
## All are off when a game begins. The action "Set story switch" changes them, and
## the condition "Story switch is" asks for them.
##
## NPCs, items and story texts placed in a level can depend on them:
##   "when": [{"switch", "on"}]
## Such a piece is only there if every entry is true. That is decided when the level
## begins, so nothing appears or vanishes in front of the player.

const MAX_SWITCHES := 64
const MAX_NAME := 32
## Conditions of one placed piece.
const MAX_WHEN := 4
const STATES := ["on", "off"]
## The parts of a level whose pieces can have a "when".
const PLACED := ["placed_npcs", "placed_items", "story_spots"]


static func of(definition: Dictionary) -> Array:
	return definition.get("switches", [])


## The names rules use for them.
static func names(definition: Dictionary) -> Dictionary:
	var out := {}
	for s in of(definition):
		out[s["id"]] = s["name"]
	return out


## True if a placed piece is in the level. [param on]: ids of the switches that
## are on -> true.
static func is_here(piece: Dictionary, on: Dictionary) -> bool:
	return piece.get("when", []).all(func(w): return on.has(w["switch"]) == w["on"])


# --- Changing the list ----------------------------------------------------------------

## Adds one. Returns its id, or "" if there are too many.
static func add(definition: Dictionary, name := "") -> String:
	var list: Array = definition.get_or_add("switches", [])
	if list.size() >= MAX_SWITCHES:
		return ""
	var n := 1
	while list.any(func(s): return s["id"] == "switch-%d" % n):
		n += 1
	list.append({"id": "switch-%d" % n, "name": name.left(MAX_NAME) if name != "" else "Switch %d" % n})
	return "switch-%d" % n


## Takes one out of the game. What depended on it does not any more. Rules that
## name it stay, and the problems panel says so.
static func remove(definition: Dictionary, id: String) -> void:
	definition["switches"] = of(definition).filter(func(s): return s["id"] != id)
	for part in GameLevels.parts(definition):
		for key in PLACED:
			for piece in part.get(key, []):
				if piece.has("when"):
					set_when(piece, piece["when"].filter(func(w): return w["switch"] != id))


static func set_when(piece: Dictionary, when: Array) -> void:
	if when.is_empty():
		piece.erase("when")
	else:
		piece["when"] = when


## Lets an NPC of the open level be gone when the player comes back, once they
## have met and the player has moved on: a new switch, and the rule that turns it
## on. Returns the switch, or "" if there is no room for one.
static func move_on(definition: Dictionary, piece: Dictionary) -> String:
	if piece.get("when", []).size() >= MAX_WHEN:
		return ""
	var level := GameLevels.number(definition, GameLevels.index_of(definition, GameLevels.open_id(definition)))
	var end := " has left " + level
	var id := add(definition, String(GameNpcs.names(definition)[piece["npc"]]).left(MAX_NAME - end.length()) + end)
	if id == "":
		return ""
	piece["when"] = piece.get("when", []) + [{"switch": id, "on": false}]
	definition["rules"].append({"event": ShooterBlocks.EVENT_MOVED_ON, "level_only": true,
		"condition": {"block": "npc_was_met", "params": {"npc": piece["npc"]}},
		"actions": [{"block": "set_switch", "params": {"switch": id, "to": "on"}}]})
	return id


## True if something makes this piece go away: it is only there while a switch is off.
static func moves_on(piece: Dictionary) -> bool:
	return piece.get("when", []).any(func(w): return not w["on"])


# --- Checks -------------------------------------------------------------------------

## Problems in the list. Nothing that names a switch can be checked until this is empty.
static func check(definition: Dictionary) -> PackedStringArray:
	var broken := PackedStringArray(["The list of this game's story switches is broken or has more than %d." % MAX_SWITCHES])
	var list = definition.get("switches", [])
	if typeof(list) != TYPE_ARRAY or list.size() > MAX_SWITCHES:
		return broken
	var seen := {}
	for s in list:
		if typeof(s) != TYPE_DICTIONARY or typeof(s.get("id")) != TYPE_STRING or typeof(s.get("name")) != TYPE_STRING or s["id"] == "" or seen.has(s["id"]):
			return broken
		seen[s["id"]] = true
	return PackedStringArray()


## Problems with what the pieces placed in one level depend on. Expects that the
## pieces themselves are fine.
static func check_placed(definition: Dictionary) -> PackedStringArray:
	var known := names(definition)
	for key in PLACED:
		for piece in definition.get(key, []):
			var when = piece.get("when", [])
			if typeof(when) != TYPE_ARRAY or when.size() > MAX_WHEN or not when.all(func(w):
					return typeof(w) == TYPE_DICTIONARY and typeof(w.get("switch")) == TYPE_STRING and known.has(w["switch"]) and typeof(w.get("on")) == TYPE_BOOL):
				return PackedStringArray(["Something in the level depends on a story switch that no longer exists."])
	return PackedStringArray()


## Switches that nothing turns on, and pieces that can never be there.
## [param levels]: the definitions of all levels.
static func hints(levels: Array) -> PackedStringArray:
	var out := PackedStringArray()
	var turned_on := {}
	var used := {}
	for b in GameCutscenes.boxes(levels[0]):
		for a in b["box"]["actions"]:
			if a["block"] == "set_switch" and a["params"]["to"] == "on":
				turned_on[a["params"]["switch"]] = true
		_collect_used(b["box"].get("condition"), used)
	for level in levels:
		for r in level["rules"]:
			for a in r.get("actions", []):
				if a.get("block", "") == "set_switch" and a["params"]["to"] == "on":
					turned_on[a["params"]["switch"]] = true
			_collect_used(r.get("condition"), used)
		for key in PLACED:
			for piece in level.get(key, []):
				for w in piece.get("when", []):
					used[w["switch"]] = true
					if {"switch": w["switch"], "on": not w["on"]} in piece["when"]:
						var text := "Something can never be there: it needs \"%s\" to be on and off." % names(level)[w["switch"]]
						if not text in out:
							out.append(text)
	for s in of(levels[0]):
		if used.has(s["id"]) and not turned_on.has(s["id"]):
			out.append("Nothing turns on the story switch \"%s\" yet. Use the action \"Set story switch\" in a rule." % s["name"])
	return out


static func _collect_used(node, used: Dictionary) -> void:
	if typeof(node) != TYPE_DICTIONARY:
		return
	if node.get("block", "") == "switch_is":
		used[node["params"]["switch"]] = true
	for child in node.get("children", []):
		_collect_used(child, used)
