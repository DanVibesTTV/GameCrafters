class_name GameCutscenes
extends RefCounted
## A beat 'em up's cutscenes: short scenes on one stage that play in place of the
## game. They belong to the whole game and are optional in arcade format 17:
##   "cutscenes": [{"id", "name" (for the editor), "look" (BrawlerBlocks.LOOKS),
##     "picture" (a stage from PixelStudio to show instead, or ""), "once" (it only
##     plays the first time in a game),
##     "cast": [{"id", "who", "name" (shown in speech bubbles, or ""), "layer" (LAYERS,
##       "street" if missing)}],
##     "keys": [{"at" (ticks from the start), "places": {actor id: place}, "boxes": [rule],
##       "fight" (optional, see [CutsceneFight])}],
##     "next" (optional): {"scene": id, "how" (LINKS)}}]
## "who" is "player", an enemy type, an NPC, an own item or the id of a sprite. The
## same one can be in the cast several times.
##
## A keyframe is a picture of the whole scene: where everyone is at that moment.
##   place: {"x", "y" (the feet, or the lower edge), "face" (FACES), "pose" (POSES),
##     "go" (GOES: how it gets here from the keyframe before)}
## Between two keyframes, everyone moves from one place to the next. Beside the
## screen, up to WING pixels to the left and right, they are out of sight. So
## walking in or out is a place there in one keyframe and on the screen in the next.
##
## "boxes" are rules of [method library] with the event EVENT. When the scene gets to
## the keyframe they run from top to bottom, one action after the other, and time
## stands still until the last speech bubble is clicked away.
##
## Someone on the layer "sky" moves behind the walls of the stage: a plane, birds, the
## moon. They cannot fight.
##
## With "next", another cutscene follows at once, usually on another stage. Together
## they are one scene in several parts: a rule plays the first one, and it is finished,
## or skipped, when the last one is. Each can only follow one other.
##
## The rule block "Play cutscene" shows one. [CutsceneView] plays it.

const EVENT := "keyframe"
## Speaks without being in the cast.
const NARRATOR := "narrator"
const MAX_SCENES := 40
const MAX_CAST := 12
const MAX_KEYS := 60
const MAX_BOXES := 20
const MAX_NAME := 24
## Two minutes, without the time spent reading.
const MAX_TICKS := 7200
## Keyframes stand on tenths of a second.
const STEP := 6
const WING := 48
## Where the buttons put someone who is out of sight. Half of the widest sprite is 32.
const OFF_LEFT := -36
const OFF_RIGHT := 356
const FACES := {"left": "Left", "right": "Right"}
## Poses of [FighterArt] that people can hold while they stand.
const POSES := {"stand": "Stands", "idle": "Ready to fight", "win": "Cheers", "hurt": "Is hurt", "rise": "Kneels", "lie": "Lies down"}
const LINKS := {"fade": "Fade out and in", "cut": "Cut at once"}
const LAYERS := {"street": "On the street", "sky": "Behind the walls"}
const GOES := {"walk": "Walks", "slide": "Slides", "cut": "Is there at once"}

static var _library: BlockLibrary


static func of(definition: Dictionary) -> Array:
	return definition.get("cutscenes", [])


static func find(definition: Dictionary, id: String) -> Dictionary:
	for s in of(definition):
		if s["id"] == id:
			return s
	return {}


## The cutscene that follows this one, or {}.
static func after(definition: Dictionary, scene: Dictionary) -> Dictionary:
	return find(definition, scene["next"]["scene"]) if scene.has("next") else {}


## The cutscene that this one follows, or {}.
static func before(definition: Dictionary, id: String) -> Dictionary:
	for s in of(definition):
		if s.has("next") and s["next"]["scene"] == id:
			return s
	return {}


## All parts of the scene that this cutscene belongs to, from first to last.
static func parts(definition: Dictionary, id: String) -> Array:
	var first := find(definition, id)
	while not before(definition, first["id"]).is_empty():
		first = before(definition, first["id"])
	var out := [first]
	while not after(definition, out[-1]).is_empty():
		out.append(after(definition, out[-1]))
	return out


## Cutscenes that can follow the scene this one belongs to.
static func can_follow(definition: Dictionary, id: String) -> Array:
	var mine := parts(definition, id)
	return of(definition).filter(func(s): return not s in mine and before(definition, s["id"]).is_empty())


## Adds a part at the end of a scene. Whoever is on the street at its end is in the
## new one as well. Returns its id, or "" if there are too many.
static func add_part(definition: Dictionary, id: String) -> String:
	var last: Dictionary = parts(definition, id)[-1]
	var new_id := add(definition)
	if new_id == "":
		return ""
	var scene := find(definition, new_id)
	scene["look"] = last["look"]
	scene["picture"] = last["picture"]
	var ends: Dictionary = last["keys"][-1]["places"]
	var stay: Array = last["cast"].filter(func(a):
		var place: Dictionary = ends[a["id"]]
		return layer_of(a) == "street" and place["pose"] != "lie" and place["x"] >= 0 and place["x"] <= BrawlerFormat.SCREEN.x)
	scene["cast"] = stay.duplicate(true)
	for key in scene["keys"]:
		key["places"] = {}
		for a in stay:
			key["places"][a["id"]] = ends[a["id"]].duplicate()
	last["next"] = {"scene": new_id, "how": "fade"}
	return new_id


## The names rules use for the cutscenes.
static func names(definition: Dictionary) -> Dictionary:
	var out := {}
	for s in of(definition):
		out[s["id"]] = s["name"]
	return out


## What the boxes of a keyframe can do and ask.
static func library() -> BlockLibrary:
	if _library:
		return _library
	var base := BrawlerBlocks.library()
	var lib := BlockLibrary.new("arcade.cutscene")
	lib.add_event(EVENT, "Keyframe")
	for id in ["switch_is", "has_own_item", "npc_was_helped", "level_was_beaten"]:
		lib.conditions[id] = base.conditions[id].duplicate(true)
	# "actor" params name someone in the scene's cast, or the narrator.
	lib.add_action("say", "Say", {"who": {"type": "actor"}, "text": {"type": "speech", "default": "Hello!"}})
	for id in ["play_sound", "set_switch", "give_own_item", "take_own_item", "play_music_section", "stop_music", "set_music_speed"]:
		lib.actions[id] = base.actions[id].duplicate(true)
	_library = lib
	return lib


## Every box of all cutscenes: [{"where" (for messages), "scene", "box"}].
static func boxes(definition: Dictionary) -> Array:
	var out := []
	for s in of(definition):
		for k in s["keys"].size():
			for box in s["keys"][k]["boxes"]:
				out.append({"where": "Cutscene \"%s\", keyframe %d" % [s["name"], k + 1], "scene": s, "box": box})
	return out


## Everything that has to be in the assets as a sprite.
static func sprite_uses(definition: Dictionary) -> Array:
	var out := []
	for s in of(definition):
		if s["picture"] != "":
			out.append({"name": "Cutscene \"%s\"" % s["name"], "sprite": s["picture"], "stage": true})
		for a in s["cast"]:
			if is_sprite(definition, a["who"]):
				out.append({"name": "Someone in the cutscene \"%s\"" % s["name"], "sprite": a["who"]})
	return out


## True if this is none of the game's characters and items, so it must be a sprite.
static func is_sprite(definition: Dictionary, who: String) -> bool:
	return who != "player" and not ShooterBlocks.enemy_catalog(definition).has(who) and not GameNpcs.names(definition).has(who) and not GameItems.names(definition).has(who)


## The music sections cutscenes play.
static func music_sections(definition: Dictionary) -> Array:
	var out := []
	for b in boxes(definition):
		for a in b["box"]["actions"]:
			if a["block"] == "play_music_section" and not a["params"]["section"] in out:
				out.append(a["params"]["section"])
	return out


# --- Where everyone is ----------------------------------------------------------------

## Index of the keyframe the scene is in or has passed last at [param tick].
static func key_at(scene: Dictionary, tick: float) -> int:
	var at := 0
	for i in scene["keys"].size():
		if scene["keys"][i]["at"] <= tick:
			at = i
	return at


static func length(scene: Dictionary) -> int:
	return int(scene["keys"][-1]["at"])


static func spot(place: Dictionary) -> Vector2:
	return Vector2(place["x"], place["y"])


## Someone at a moment: {pos, face (1.0 or -1.0), pose, walking, moving, gone (pixels since
## the last keyframe)}. [param waiting]: the time stands still in a keyframe.
static func state(scene: Dictionary, actor: String, tick: float, waiting := false) -> Dictionary:
	var i := key_at(scene, tick)
	if not waiting and CutsceneFight.is_fighter(scene, i, actor):
		return CutsceneFight.state(scene, i, actor, tick - float(scene["keys"][i]["at"]))
	var from: Dictionary = scene["keys"][i]["places"][actor]
	var out := {"pos": spot(from), "face": -1.0 if from["face"] == "left" else 1.0, "pose": from["pose"], "walking": false, "moving": false, "gone": 0.0}
	if waiting or i + 1 >= scene["keys"].size():
		return out
	var next: Dictionary = scene["keys"][i + 1]
	var to: Dictionary = next["places"][actor]
	if to["go"] == "cut" or spot(to) == spot(from):
		return out
	var began := float(scene["keys"][i]["at"])
	out["pos"] = spot(from).lerp(spot(to), (tick - began) / (float(next["at"]) - began))
	out["moving"] = true
	out["walking"] = to["go"] == "walk"
	out["gone"] = out["pos"].distance_to(spot(from))
	if out["walking"] and to["x"] != from["x"]:
		out["face"] = signf(to["x"] - from["x"])
	return out


# --- Changing cutscenes ---------------------------------------------------------------

static func _free_id(list: Array, prefix: String) -> String:
	var n := 1
	while list.any(func(s): return s["id"] == "%s-%d" % [prefix, n]):
		n += 1
	return "%s-%d" % [prefix, n]


## Adds one that starts with the player on the stage of the open level. Returns its
## id, or "" if there are too many.
static func add(definition: Dictionary) -> String:
	var list: Array = definition.get_or_add("cutscenes", [])
	if list.size() >= MAX_SCENES:
		return ""
	var id := _free_id(list, "cutscene")
	var stage: Dictionary = definition["segments"][0]
	var scene := {"id": id, "name": "Cutscene %s" % id.trim_prefix("cutscene-"), "look": stage["look"], "picture": stage.get("picture", ""), "once": true, "cast": [],
		"keys": [{"at": 0, "places": {}, "boxes": []}, {"at": 120, "places": {}, "boxes": []}]}
	add_actor(scene, "player")
	list.append(scene)
	return id


## Takes one out of the game. Rules that play it stay, and the problems panel says so.
## What followed it follows the part before it.
static func remove(definition: Dictionary, id: String) -> void:
	var scene := find(definition, id)
	var last := before(definition, id)
	if not last.is_empty():
		last.erase("next")
		if scene.has("next"):
			last["next"] = scene["next"]
	definition["cutscenes"] = of(definition).filter(func(s): return s["id"] != id)
	if definition["cutscenes"].is_empty():
		definition.erase("cutscenes")


## Adds someone to the cast, in the same place in every keyframe. Returns the
## actor's id, or "" if there are too many.
static func add_actor(scene: Dictionary, who: String, name := "", go := "walk") -> String:
	var cast: Array = scene["cast"]
	if cast.size() >= MAX_CAST:
		return ""
	var id := _free_id(cast, "actor")
	# The first free place, from the left. Everyone looks to the middle.
	var x := 70
	while scene["keys"][0]["places"].values().any(func(p): return absf(p["x"] - x) < 20) and x < 270:
		x += 40
	cast.append({"id": id, "who": who, "name": name.left(MAX_NAME)})
	for key in scene["keys"]:
		key["places"][id] = {"x": x, "y": 190, "face": "right" if x < 160 else "left", "pose": "stand", "go": go}
	return id


## Takes someone out of the cast. What they said is said by the narrator now.
static func remove_actor(scene: Dictionary, id: String) -> void:
	_leave_fights(scene, id)
	scene["cast"] = scene["cast"].filter(func(a): return a["id"] != id)
	for key in scene["keys"]:
		key["places"].erase(id)
		_rename_speakers(key["boxes"], {id: NARRATOR})


## Without an opponent there is no fight.
static func _leave_fights(scene: Dictionary, id: String) -> void:
	for i in scene["keys"].size():
		var fight: Dictionary = scene["keys"][i].get("fight", {}).duplicate(true)
		if fight.get("teams", []).any(func(team): return id in team):
			for team in fight["teams"]:
				team.erase(id)
			set_fight(scene, i, fight)


static func layer_of(actor: Dictionary) -> String:
	return actor.get("layer", "street")


## Puts someone behind the walls, or back on the street. Nobody walks up there.
static func set_layer(scene: Dictionary, id: String, layer: String) -> void:
	var actor: Dictionary = scene["cast"][scene["cast"].find_custom(func(a): return a["id"] == id)]
	if layer == "street":
		actor.erase("layer")
		return
	_leave_fights(scene, id)
	actor["layer"] = layer
	for key in scene["keys"]:
		if key["places"][id]["go"] == "walk":
			key["places"][id]["go"] = "slide"


## Starts, changes or ends (with {}) the fight of a keyframe. The next keyframe gets
## the outcome: where the losers lie, or that they are gone.
static func set_fight(scene: Dictionary, index: int, fight: Dictionary) -> void:
	var key: Dictionary = scene["keys"][index]
	for id in _by_the_fight(scene, index):
		var place: Dictionary = key["places"][id]
		set_place(scene, index + 1, id, {"x": place["x"], "y": place["y"], "pose": place["pose"]})
	key.erase("fight")
	if fight.is_empty() or fight["teams"].any(func(t): return t.is_empty()):
		return
	key["fight"] = fight
	var ends := CutsceneFight.outcome(scene, index)
	for id in ends:
		set_place(scene, index + 1, id, ends[id])


## The losers whose places after the fight are still the ones it gave them.
static func _by_the_fight(scene: Dictionary, index: int) -> Array:
	var ends := CutsceneFight.outcome(scene, index)
	return ends.keys().filter(func(id): return ends[id].keys().all(func(p): return scene["keys"][index + 1]["places"][id][p] == ends[id][p]))


static func _rename_speakers(list: Array, by: Dictionary) -> void:
	for box in list:
		for a in box["actions"]:
			if a["block"] == "say" and by.has(a["params"]["who"]):
				a["params"]["who"] = by[a["params"]["who"]]


## Takes a character or item that is no longer in the game out of every cutscene.
static func forget(definition: Dictionary, who: String) -> void:
	for scene in of(definition):
		for a in scene["cast"].filter(func(c): return c["who"] == who):
			remove_actor(scene, a["id"])


## Changes a place in a keyframe. Whoever stayed there in the keyframes after it
## goes along: position, look direction and pose hold until the maker changed them.
static func set_place(scene: Dictionary, index: int, actor: String, change: Dictionary) -> void:
	var keys: Array = scene["keys"]
	var place: Dictionary = keys[index]["places"][actor]
	var before := place.duplicate()
	var falls := _by_the_fight(scene, index)
	place.merge(change, true)
	for part in [["x", "y"], ["face"], ["pose"]]:
		if not part.any(func(p): return change.has(p)):
			continue
		for i in range(index + 1, keys.size()):
			var later: Dictionary = keys[i]["places"][actor]
			if not part.all(func(p): return later[p] == before[p]):
				break
			for p in part:
				later[p] = place[p]
	if falls.is_empty():
		return
	var ends := CutsceneFight.outcome(scene, index)
	for id in falls:
		set_place(scene, index + 1, id, ends[id])


## The closest time to [param at] where a keyframe can be, or -1. [param except]:
## a keyframe that may be in the way, because it is the one that moves.
static func free_time(scene: Dictionary, at: float, except := -1) -> int:
	var taken := {}
	for i in scene["keys"].size():
		if i != except:
			taken[int(scene["keys"][i]["at"])] = true
	var wanted := clampi(roundi(at / STEP) * STEP, STEP, MAX_TICKS)
	for by in range(0, MAX_TICKS, STEP):
		for t in [wanted + by, wanted - by]:
			if t >= STEP and t <= MAX_TICKS and not taken.has(t):
				return t
	return -1


## Adds a keyframe that changes nothing yet: everyone is where they are at that
## moment. A fight is split in two: the new keyframe is a break in it, and the
## second part has the outcome. Returns its index, or -1 if there is no room.
static func add_key(scene: Dictionary, at: float) -> int:
	var keys: Array = scene["keys"]
	var time := free_time(scene, at)
	if keys.size() >= MAX_KEYS or time < 0:
		return -1
	var before := key_at(scene, time)
	var places := {}
	for a in scene["cast"]:
		var now := state(scene, a["id"], time)
		var place: Dictionary = keys[before]["places"][a["id"]].duplicate()
		if now["moving"]:
			place.merge({"x": roundi(now["pos"].x), "y": roundi(now["pos"].y), "go": keys[before + 1]["places"][a["id"]]["go"]}, true)
			if now["walking"]:
				place["face"] = "left" if now["face"] < 0.0 else "right"
		places[a["id"]] = place
	var key := {"at": time, "places": places, "boxes": []}
	if CutsceneFight.is_on(scene, before):
		var spots := CutsceneFight.spots(scene, before)
		for id in spots:
			places[id] = keys[before]["places"][id].duplicate()
			places[id].merge({"x": roundi(spots[id].x), "y": roundi(spots[id].y), "pose": "idle"}, true)
		key["fight"] = keys[before]["fight"].duplicate(true)
		keys[before]["fight"]["winner"] = "none"
	keys.insert(before + 1, key)
	return before + 1


## A scene keeps at least one keyframe, and one at its very start.
static func remove_key(scene: Dictionary, index: int) -> void:
	var keys: Array = scene["keys"]
	if keys.size() < 2:
		return
	# The two parts of a split fight are one again.
	if index > 0 and keys[index].has("fight") and keys[index - 1].has("fight") and keys[index - 1]["fight"]["winner"] == "none" \
			and keys[index - 1]["fight"]["teams"] == keys[index]["fight"]["teams"]:
		keys[index - 1]["fight"] = keys[index]["fight"]
	keys.remove_at(index)
	var first := int(keys[0]["at"])
	for key in keys:
		key["at"] = int(key["at"]) - first


## Moves a keyframe to another time, also past others. The first one stays at the
## start. Returns its new index.
static func move_key(scene: Dictionary, index: int, at: float) -> int:
	var time := free_time(scene, at, index)
	if index == 0 or time < 0:
		return index
	var keys: Array = scene["keys"]
	var key: Dictionary = keys[index]
	key["at"] = time
	keys.sort_custom(func(a, b): return a["at"] < b["at"])
	return keys.find_custom(func(k): return is_same(k, key))


## What is in a keyframe, to be pasted into another one, also of another cutscene.
static func copy_key(scene: Dictionary, index: int) -> Dictionary:
	var cast := {}
	for a in scene["cast"]:
		cast[a["id"]] = a["who"]
	var key: Dictionary = scene["keys"][index]
	var out := {"cast": cast, "places": key["places"].duplicate(true), "boxes": key["boxes"].duplicate(true)}
	if key.has("fight"):
		out["fight"] = key["fight"].duplicate(true)
	return out


## Replaces what is in a keyframe. In another cutscene, the same characters take
## the places. Whoever is not in the copy stays where they are.
static func paste_key(scene: Dictionary, index: int, copied: Dictionary) -> void:
	var key: Dictionary = scene["keys"][index]
	var speakers := {}
	for id in copied["cast"]:
		speakers[id] = NARRATOR
	var left: Dictionary = copied["cast"].duplicate()
	for exact in [true, false]:
		for a in scene["cast"]:
			if a["id"] in speakers.values():
				continue
			var from: String = a["id"] if exact else String(left.keys().reduce(func(got, id): return id if got == "" and left[id] == a["who"] else got, ""))
			if left.get(from, "") != a["who"]:
				continue
			key["places"][a["id"]] = copied["places"][from].duplicate()
			speakers[from] = a["id"]
			left.erase(from)
	key["boxes"] = copied["boxes"].duplicate(true)
	_rename_speakers(key["boxes"], speakers)
	var fight := {}
	if copied.has("fight"):
		fight = copied["fight"].duplicate(true)
		var street := _street(scene)
		fight["teams"] = fight["teams"].map(func(team): return team.map(func(id): return speakers[id]).filter(func(id): return street.has(id)))
	set_fight(scene, index, fight)


## Everyone who is not behind the walls: {actor id: true}.
static func _street(scene: Dictionary) -> Dictionary:
	var out := {}
	for a in scene["cast"]:
		if layer_of(a) == "street":
			out[a["id"]] = true
	return out


# --- Checks -------------------------------------------------------------------------

## Problems in the list. Nothing can use the cutscenes until this is empty.
static func check_shape(definition: Dictionary) -> PackedStringArray:
	var broken := PackedStringArray(["The list of this game's cutscenes is broken or has more than %d." % MAX_SCENES])
	var list = definition.get("cutscenes", [])
	if typeof(list) != TYPE_ARRAY or list.size() > MAX_SCENES:
		return broken
	var seen := {}
	for s in list:
		if typeof(s) != TYPE_DICTIONARY or not ["id", "name", "look", "picture"].all(func(k): return typeof(s.get(k)) == TYPE_STRING) or s["id"] == "" or seen.has(s["id"]) \
				or not BrawlerBlocks.LOOKS.has(s["look"]) or typeof(s.get("once")) != TYPE_BOOL:
			return broken
		seen[s["id"]] = true
		if not _is_scene(s):
			return PackedStringArray(["The cutscene \"%s\" is broken." % s["name"]])
	var followed := {}
	for s in list:
		if s.has("next"):
			var next = s["next"]
			if typeof(next) != TYPE_DICTIONARY or not seen.has(next.get("scene")) or not LINKS.has(next.get("how")) or followed.has(next["scene"]):
				return PackedStringArray(["What follows the cutscene \"%s\" is broken." % s["name"]])
			followed[next["scene"]] = true
	# Nothing follows itself: every part can be reached from one that follows nobody.
	var reached := 0
	for s in list:
		if not followed.has(s["id"]):
			var part: Dictionary = s
			while not part.is_empty():
				reached += 1
				part = after(definition, part)
	if reached < list.size():
		return PackedStringArray(["Some cutscenes follow each other in a circle."])
	return PackedStringArray()


static func _is_scene(s: Dictionary) -> bool:
	if typeof(s.get("cast")) != TYPE_ARRAY or s["cast"].size() > MAX_CAST or typeof(s.get("keys")) != TYPE_ARRAY or s["keys"].is_empty() or s["keys"].size() > MAX_KEYS:
		return false
	var actors := {}
	for a in s["cast"]:
		if typeof(a) != TYPE_DICTIONARY or not ["id", "who", "name"].all(func(k): return typeof(a.get(k)) == TYPE_STRING) or a["id"] in ["", NARRATOR] or a["who"] == "" \
				or a["name"].length() > MAX_NAME or actors.has(a["id"]) or not LAYERS.has(layer_of(a)):
			return false
		actors[a["id"]] = true
	var last := -1
	for key in s["keys"]:
		if typeof(key) != TYPE_DICTIONARY or not GameItems.is_whole(key.get("at"), 0, MAX_TICKS) or key["at"] <= last or (last < 0 and key["at"] != 0) \
				or typeof(key.get("places")) != TYPE_DICTIONARY or key["places"].size() != actors.size() \
				or typeof(key.get("boxes")) != TYPE_ARRAY or key["boxes"].size() > MAX_BOXES:
			return false
		if key.has("fight") and not CutsceneFight.is_fight(key["fight"], _street(s)):
			return false
		last = int(key["at"])
		for id in actors:
			var p = key["places"].get(id)
			if typeof(p) != TYPE_DICTIONARY or not GameItems.is_whole(p.get("x"), -WING, BrawlerFormat.SCREEN.x + WING) or not GameItems.is_whole(p.get("y"), 0, BrawlerFormat.SCREEN.y + WING) \
					or not FACES.has(p.get("face")) or not POSES.has(p.get("pose")) or not GOES.has(p.get("go")):
				return false
		for box in key["boxes"]:
			if typeof(box) != TYPE_DICTIONARY or box.get("event") != EVENT or typeof(box.get("actions")) != TYPE_ARRAY \
					or not box["actions"].all(func(a): return typeof(a) == TYPE_DICTIONARY and typeof(a.get("block")) == TYPE_STRING and typeof(a.get("params", {})) == TYPE_DICTIONARY):
				return false
			for a in box["actions"]:
				var params: Dictionary = a.get("params", {})
				if a["block"] == "say" and not (typeof(params.get("who")) == TYPE_STRING and typeof(params.get("text")) == TYPE_STRING and params["text"].length() <= GameStory.MAX_TEXT):
					return false
				if a["block"] == "play_music_section" and typeof(params.get("section")) != TYPE_STRING:
					return false
	return true


## Problems in what the boxes do. Expects that [method check_shape] found nothing.
static func check(definition: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var lib := library()
	var compiler := BlockCompiler.new(lib)
	for s in of(definition):
		var actors := {NARRATOR: true}
		for a in s["cast"]:
			actors[a["id"]] = true
		for k in s["keys"].size():
			var list: Array = s["keys"][k]["boxes"]
			var where := "Cutscene \"%s\", keyframe %d: " % [s["name"], k + 1]
			if list.any(func(box): return box["actions"].any(func(a): return a["block"] == "say" and a["params"]["text"].strip_edges() == "")):
				out.append(where + "someone says nothing. Write a text, or remove the action.")
				continue
			var found := compiler.compile(list).errors
			if found.is_empty():
				found = AssetChecks.check_names(list, lib,
					{"actor": actors, "switch": GameSwitches.names(definition), "item": GameItems.names(definition), "npc": GameNpcs.names(definition)},
					{"actor": "someone in the cast", "switch": "a story switch", "item": "an item", "npc": "an NPC"})
			for text in found:
				out.append(where + text.replace("Rule ", "box ").replace(" (When Keyframe)", ""))
	return out


## The music sections in the boxes must be in one of the game's songs. A level with
## another song goes on with its own.
static func check_music(document: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var definition: Dictionary = document["definition"]
	var known := []
	var songs = document.get("assets", {}).get("songs", {})
	for level in GameLevels.all(definition):
		if level["music"]["song"] != "":
			known.append_array(SongFormat.section_names(songs[level["music"]["song"]]))
	for section in music_sections(definition):
		if known.is_empty():
			return PackedStringArray(["A cutscene plays music, but the game has no song. Pick one in Music."])
		if not section in known:
			out.append("A cutscene plays the music section \"%s\", which no song of the game has." % section)
	return out


## Cutscenes that never play. [param levels]: the definitions of all levels.
static func hints(levels: Array) -> PackedStringArray:
	var used := {}
	for level in levels:
		for r in level["rules"]:
			for a in r.get("actions", []):
				if a.get("block", "") == "play_cutscene":
					var part := find(levels[0], a["params"]["cutscene"])
					while not part.is_empty():
						used[part["id"]] = true
						part = after(levels[0], part)
	var out := PackedStringArray()
	for s in of(levels[0]):
		if not used.has(s["id"]) and before(levels[0], s["id"]).is_empty():
			out.append("Nothing plays the cutscene \"%s\" yet. Use the action \"Play cutscene\" in a rule, for example when a level begins." % s["name"])
	return out
