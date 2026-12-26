class_name LevelExits
extends RefCounted
## Exits: doors, stairs, gates and wormholes inside a level that lead to another
## level than winning does. A level has them in "exits" (missing: none):
##   {"id", "name", "look" (LOOKS), "to" (id of a level), "open" (from the start),
##    "x", and "at" (its place on the map of a shooter),
##    "needs" (id of an own item that opens it, or missing), "keeps" (true: the
##    player still has the item after that)}
##
## In a beat 'em up "x" runs along the stage. The look says whether the exit is
## at the back edge of the street or at the front one. Crates and barrels in
## front of it block it until they are smashed. In the shooters the ship flies
## into the middle of the exit, and terrain blocks can stand in its way.
##
## An exit that is not open waits for the "Open exit" block, or for a player who
## has the item it needs. What an item opened stays open for the whole game.

const MAX_EXITS := 12
const MAX_NAME := 24
## Looks at the edges of a street, and which edge each is at.
const STREET_LOOKS := {
	"door": {"label": "Door", "top": true}, "alley": {"label": "Side street", "top": true}, "stairs": {"label": "Stairs up", "top": true},
	"hatch": {"label": "Manhole", "top": false}, "stairs_down": {"label": "Stairs down", "top": false},
}
const SPACE_LOOKS := {"gate": {"label": "Gate"}, "wormhole": {"label": "Wormhole"}}
## How close the middle of the ship has to come.
const SHIP_REACH := 11.0
## How far to the side of an exit a fighter can still walk into it.
const WALK_REACH := 14.0
## Crates and barrels this close block an exit of a street.
const BLOCK_REACH := Vector2(26, 34)


static func looks(definition: Dictionary) -> Dictionary:
	return STREET_LOOKS if ScrollFrame.is_walking(definition) else SPACE_LOOKS


## True for an exit at the back edge of the street.
static func is_top(exit: Dictionary) -> bool:
	return STREET_LOOKS.get(exit["look"], {}).get("top", false)


## Where a fighter stands to walk into an exit of a street.
static func foot(exit: Dictionary) -> Vector2:
	return Vector2(exit["x"], BrawlerFormat.FLOOR_TOP if is_top(exit) else BrawlerFormat.FLOOR_BOTTOM)


## Adds an exit at a place of the open level: x and "at" in a shooter, a point
## of the stage in a beat 'em up. Returns its index, or -1 if there are too many.
static func add(definition: Dictionary, pos: Vector2) -> int:
	var exits: Array = definition.get_or_add("exits", [])
	if exits.size() >= MAX_EXITS:
		return -1
	var n := 1
	while exits.any(func(e): return e["id"] == "exit-%d" % n):
		n += 1
	var look := "gate"
	if ScrollFrame.is_walking(definition):
		look = "door" if pos.y < (BrawlerFormat.FLOOR_TOP + BrawlerFormat.FLOOR_BOTTOM) / 2.0 else "hatch"
	exits.append({"id": "exit-%d" % n, "name": "Exit %d" % n, "look": look, "to": _likely_target(definition), "open": true, "x": 0})
	put(definition, exits.size() - 1, pos)
	return exits.size() - 1


## Moves an exit as close to [param pos] as it can be. One of a street changes
## to the other edge when it is dragged there.
static func put(definition: Dictionary, index: int, pos: Vector2) -> void:
	var exit: Dictionary = definition["exits"][index]
	if ScrollFrame.is_walking(definition):
		exit["x"] = int(clampf(snappedf(pos.x, 2), 24, BrawlerFormat.stage_length(definition) - 24))
		var top := pos.y < (BrawlerFormat.FLOOR_TOP + BrawlerFormat.FLOOR_BOTTOM) / 2.0
		if top != is_top(exit):
			exit["look"] = "door" if top else "hatch"
		return
	var field := ArcadeFormat.field_size(definition)
	exit["x"] = int(clampf(snappedf(pos.x, 4), 16, field.x - 16))
	exit["at"] = int(clampf(snappedf(pos.y, 4), 16, float(definition["field"].get("level_length", field.y)) - 16))


## A new exit skips a level if it can.
static func _likely_target(definition: Dictionary) -> String:
	var here := GameLevels.open_id(definition)
	var next := GameLevels.next_of(definition, here)
	var after := GameLevels.next_of(definition, next) if next != "" else ""
	for id in [after, next] + GameLevels.list(definition).map(func(l): return l["id"]):
		if id != "" and id != here:
			return id
	return ""


## Problems in the exits of one level. Where they lead is checked for the whole
## game ([method GameLevels.check_exits]).
static func check(definition: Dictionary) -> PackedStringArray:
	var exits = definition.get("exits", [])
	if typeof(exits) != TYPE_ARRAY or exits.size() > MAX_EXITS:
		return PackedStringArray(["The exits are broken, or there are more than %d." % MAX_EXITS])
	var errors := PackedStringArray()
	var walking := ScrollFrame.is_walking(definition)
	var field := ArcadeFormat.field_size(definition)
	var seen := {}
	var items := GameItems.names(definition)
	for e in exits:
		if typeof(e) != TYPE_DICTIONARY or not ["id", "name", "look", "to"].all(func(k): return typeof(e.get(k)) == TYPE_STRING) \
				or typeof(e.get("needs", "")) != TYPE_STRING or typeof(e.get("keeps", false)) != TYPE_BOOL or typeof(e.get("open")) != TYPE_BOOL or not looks(definition).has(e["look"]) or seen.has(e["id"]) \
				or not (["x"] if walking else ["x", "at"]).all(func(k): return typeof(e.get(k)) in [TYPE_INT, TYPE_FLOAT] and e[k] >= 0):
			return PackedStringArray(["An exit is broken."])
		seen[e["id"]] = true
		if e.get("needs", "") != "" and not items.has(e["needs"]):
			errors.append("\"%s\" needs an item that no longer exists. Pick how it opens under Exits." % e["name"])
		var end := float(BrawlerFormat.stage_length(definition)) if walking else float(definition["field"].get("level_length", field.y))
		if e["x" if walking else "at"] > end or (not walking and e["x"] > field.x):
			errors.append("\"%s\" is outside the level. Move or delete it." % e["name"])
		elif not walking and Vector2(e["x"], e["at"]).distance_to(Vector2(definition["player"]["x"], field.y - definition["player"]["y"])) < SHIP_REACH * 2.0:
			errors.append("The ship starts inside \"%s\". Move one of them." % e["name"])
	return errors


## The names rules use for the exits of a level.
static func names(definition: Dictionary) -> Dictionary:
	var out := {}
	for e in definition.get("exits", []):
		out[e["id"]] = e["name"]
	return out
