class_name GameItems
extends RefCounted
## A game's own items: keys, potions, coins. They belong to the whole game and go
## along from level to level. All of this is optional in arcade format 16:
##   "items": [{"id", "name", "look" (LOOKS), "sprite" (a sprite id, or "" for the
##     look), "use" (USES, or an item of the genre whose effect it has), "max" (how
##     many a player can carry), "start" (how many a new game begins with)}]
##   "inventory": true if players keep items with a use, and open a bag to use
##     them. Otherwise such an item works as soon as it is picked up.
## Each level can have some lying around:
##   "placed_items": [{"id", "item", "x", and "y" (beat 'em up) or "at" (shooters)}]
## Crates and barrels ("holds") can have them inside, rules can drop, give and take
## them, and an exit ("needs", see [LevelExits]) or an NPC ([GameNpcs]) can ask for one.

const MAX_ITEMS := 24
const MAX_PLACED := 100
const MAX_NAME := 16
const MAX_COUNT := 99
const LOOKS := {"key": "Key", "red_key": "Red key", "blue_key": "Blue key", "card": "Key card", "gem": "Gem", "coin": "Coin",
	"potion": "Potion", "star": "Star", "scroll": "Scroll", "battery": "Battery"}
## "": it is only carried. "rules": rules say what happens ("Own item used").
const USES := ["", "rules"]


static func of(definition: Dictionary) -> Array:
	return definition.get("items", [])


static func has_inventory(definition: Dictionary) -> bool:
	return definition.get("inventory", false)


## Item id -> item.
static func catalog(definition: Dictionary) -> Dictionary:
	var out := {}
	for item in of(definition):
		out[item["id"]] = item
	return out


## The built-in items whose effect an own one can have.
static func effects(definition: Dictionary) -> Array:
	return BrawlerBlocks.ITEMS if ScrollFrame.is_walking(definition) else ShooterBlocks.POWERUPS


## What the editor calls a use.
static func use_label(definition: Dictionary, use: String) -> String:
	match use:
		"": return "Carried only"
		"rules": return "Rules decide"
	return BrawlerBlocks.value_label(use) if ScrollFrame.is_walking(definition) else ShooterBlocks.value_label(use)


# --- Changing the list ----------------------------------------------------------------

## Adds an item with a look that is not taken yet. Returns its id, or "" if there
## are too many.
static func add(definition: Dictionary) -> String:
	var items: Array = definition.get_or_add("items", [])
	if items.size() >= MAX_ITEMS:
		return ""
	var n := 1
	while items.any(func(i): return i["id"] == "item-%d" % n):
		n += 1
	var free := LOOKS.keys().filter(func(l): return not items.any(func(i): return i["look"] == l))
	var look: String = "key" if free.is_empty() else free[0]
	items.append({"id": "item-%d" % n, "name": LOOKS[look] if not free.is_empty() else "Item %d" % n, "look": look, "sprite": "", "use": "", "max": 9, "start": 0})
	return "item-%d" % n


## Takes an item out of the game, with every one that was placed or put in a crate.
## Exits and rules that name it stay, and the problems panel says so.
static func remove(definition: Dictionary, id: String) -> void:
	definition["items"] = of(definition).filter(func(i): return i["id"] != id)
	for part in GameLevels.parts(definition):
		if part.has("placed_items"):
			part["placed_items"] = part["placed_items"].filter(func(p): return p["item"] != id)
		for prop in part.get("props", []):
			if prop["holds"] == id:
				prop["holds"] = ""
	GameNpcs.forget(definition, id, ["wants", "reward"])
	GameCutscenes.forget(definition, id)


## Puts an item into the open level: at x and "at" in a shooter, or at a point of
## the floor in a beat 'em up. Returns its index, or -1 if there are too many.
static func place(definition: Dictionary, item: String, pos: Vector2) -> int:
	var placed: Array = definition.get_or_add("placed_items", [])
	if placed.size() >= MAX_PLACED:
		return -1
	var n := 1
	while placed.any(func(p): return p["id"] == "placed-%d" % n):
		n += 1
	placed.append({"id": "placed-%d" % n, "item": item, "x": 0})
	put(definition, placed.size() - 1, pos)
	return placed.size() - 1


## Moves a placed item as close to [param pos] as it can be.
static func put(definition: Dictionary, index: int, pos: Vector2) -> void:
	put_piece(definition, definition["placed_items"][index], pos)


## Sets the place of anything that lies in the open level like an item.
static func put_piece(definition: Dictionary, piece: Dictionary, pos: Vector2) -> void:
	if ScrollFrame.is_walking(definition):
		piece["x"] = int(clampf(snappedf(pos.x, 2), 16, BrawlerFormat.stage_length(definition) - 16))
		piece["y"] = int(clampf(snappedf(pos.y, 2), BrawlerFormat.FLOOR_TOP + 2, BrawlerFormat.FLOOR_BOTTOM - 2))
		return
	var field := ArcadeFormat.field_size(definition)
	piece["x"] = int(clampf(snappedf(pos.x, 4), 8, field.x - 8))
	piece["at"] = int(clampf(snappedf(pos.y, 4), 8, float(definition["field"].get("level_length", field.y)) - 8))


# --- Checks -------------------------------------------------------------------------

static func is_whole(value, lo: int, hi: int) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= lo and value <= hi


## True if [method put_piece] could have set the place of this piece.
static func has_place(definition: Dictionary, p: Dictionary) -> bool:
	return is_whole(p.get("x"), 0, 1 << 30) and (is_whole(p.get("y"), BrawlerFormat.FLOOR_TOP, BrawlerFormat.FLOOR_BOTTOM) if ScrollFrame.is_walking(definition) \
		else is_whole(p.get("at"), 0, 1 << 30))


static func is_outside(definition: Dictionary, p: Dictionary) -> bool:
	if ScrollFrame.is_walking(definition):
		return p["x"] > BrawlerFormat.stage_length(definition)
	var field := ArcadeFormat.field_size(definition)
	return p["x"] > field.x or p["at"] > int(definition["field"].get("level_length", field.y))


## Problems in the list of items. Nothing that names an item can be checked until
## this is empty.
static func check(definition: Dictionary) -> PackedStringArray:
	var items = definition.get("items", [])
	if typeof(items) != TYPE_ARRAY or items.size() > MAX_ITEMS or typeof(definition.get("inventory", false)) != TYPE_BOOL:
		return PackedStringArray(["The list of this game's items is broken or has more than %d." % MAX_ITEMS])
	var seen := {}
	var known := effects(definition)
	for i in items:
		if typeof(i) != TYPE_DICTIONARY or not ["id", "name", "look", "sprite", "use"].all(func(k): return typeof(i.get(k)) == TYPE_STRING) \
				or i["id"] == "" or seen.has(i["id"]) or i["id"] in known or not LOOKS.has(i["look"]) \
				or not (i["use"] in USES or i["use"] in known) or not is_whole(i.get("max"), 1, MAX_COUNT) or not is_whole(i.get("start"), 0, MAX_COUNT):
			return PackedStringArray(["One of this game's items is broken."])
		seen[i["id"]] = true
	return PackedStringArray()


## Problems with the items that lie around in one level.
static func check_placed(definition: Dictionary) -> PackedStringArray:
	var broken := PackedStringArray(["The items placed in the level are broken, or there are more than %d." % MAX_PLACED])
	var placed = definition.get("placed_items", [])
	if typeof(placed) != TYPE_ARRAY or placed.size() > MAX_PLACED:
		return broken
	var known := catalog(definition)
	var seen := {}
	for p in placed:
		if typeof(p) != TYPE_DICTIONARY or typeof(p.get("id")) != TYPE_STRING or seen.has(p["id"]) or typeof(p.get("item")) != TYPE_STRING or not known.has(p["item"]) \
				or not has_place(definition, p):
			return broken
		seen[p["id"]] = true
		if is_outside(definition, p):
			return PackedStringArray(["\"%s\" lies outside the level. Move or delete it." % known[p["item"]]["name"]])
	return PackedStringArray()


## The names rules use for the items.
static func names(definition: Dictionary) -> Dictionary:
	var out := {}
	for item in of(definition):
		out[item["id"]] = item["name"]
	return out


## The items players can get somewhere: id -> true. [param levels]: the
## definitions of all levels.
static func findable(levels: Array) -> Dictionary:
	var found := {}
	for item in of(levels[0]):
		if item["start"] > 0:
			found[item["id"]] = true
	for level in levels:
		for p in level.get("placed_items", []):
			found[p["item"]] = true
		for p in level.get("props", []):
			found[p["holds"]] = true
		for r in level["rules"]:
			for a in r.get("actions", []):
				if a.get("block", "") in ["give_own_item", "drop_own_item"]:
					found[a["params"]["item"]] = true
		for p in level.get("placed_npcs", []):
			found[GameNpcs.catalog(level)[p["npc"]]["reward"]] = true
	return found


## Exits that ask for an item players can never get.
static func hints(levels: Array) -> PackedStringArray:
	var out := PackedStringArray()
	var found := findable(levels)
	var known := names(levels[0])
	for level in levels:
		for e in level.get("exits", []):
			var needs: String = e.get("needs", "")
			if needs != "" and not e["open"] and not found.has(needs):
				var text := "\"%s\" needs \"%s\", but players cannot find one. Place it, put it in a crate or let a rule give it." % [e["name"], known.get(needs, "?")]
				if not text in out:
					out.append(text)
	return out
