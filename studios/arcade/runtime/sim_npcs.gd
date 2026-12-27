class_name SimNpcs
extends RefCounted
## The NPCs of a running level (see [GameNpcs]): who is there, how they move, what
## they say and ask for, and what hurts them. One of these belongs to each
## [ShooterSim]. What differs between the genres, such as how close the player
## must come, is asked from the simulation, which is handed in with each call so
## that the two do not keep each other alive.
##
## Nothing in here draws a random number, so a game without NPCs plays exactly as
## it did before there were any.

## Someone met before speaks again when the player waits next to them this long.
const WAIT_TICKS := 40
## No second hit lands this soon after one.
const HURT_TICKS := 40
## How far "pace" goes to each side, and how fast.
const PACE := 24.0
const PACE_SPEED := 0.03

## NPC id -> settings (GameNpcs.catalog).
var types := {}
## Those in the level: {id, npc, piece (its place on the map), pos: Vector2, move,
## with_player (it was met and follows), met, helped, health, max_health, radius,
## safe (ticks until the next hit can land), hit (tick of the last one), facing,
## moving, near, waited, fresh (may speak again), age, way, talk (the text it says here)}
var list: Array[Dictionary] = []
## What happened to them in this level, which stays for the whole game: id of the
## placed one -> {met, helped, gone}. The runtime keeps it.
var memory := {}
## Ids of the NPCs that got what they wanted, in any level. Kept by the runtime too.
var helped := []
## NPCs met in this level: id -> true.
var _met := {}
var friendly_fire := false
## True if the player's own shots stop at NPCs, instead of passing through.
var stops_shots := false
## Those in sight that enemies go after.
var prey: Array[Dictionary] = []


## Puts the level's NPCs in their places. [param friends] came along from the
## level before (see [method leave]).
func setup(sim: ShooterSim, friends: Array) -> void:
	types = GameNpcs.catalog(sim.definition)
	for piece in sim.definition.get("placed_npcs", []):
		var known: Dictionary = memory.get(piece["id"], {})
		if known.get("met", false):
			_met[piece["npc"]] = true
		if known.get("gone", false) or not GameSwitches.is_here(piece, sim.switches):
			continue
		var n := _new(piece["id"], piece["npc"])
		n["piece"] = piece
		n["pos"] = sim.item_pos(piece)
		n["met"] = known.get("met", false)
		n["helped"] = known.get("helped", false)
		n["talk"] = piece.get("talk", types[piece["npc"]]["talk"])
		list.append(n)
	for i in friends.size():
		var f: Dictionary = friends[i]
		if types.has(f["npc"]):
			list.append(_new("friend-%d" % i, f["npc"]).merged(f, true).merged({"with_player": true, "move": "follow"}, true))
			gather(sim)


func _new(id: String, npc: String) -> Dictionary:
	var spec: Dictionary = types[npc]
	return {"id": id, "npc": npc, "piece": {}, "pos": Vector2.ZERO, "move": spec["move"], "with_player": false, "met": false, "helped": false,
		"health": int(spec["health"]), "max_health": int(spec["health"]), "radius": float(spec["radius"]), "safe": 0, "hit": -HURT_TICKS,
		"facing": -1.0, "moving": false, "near": false, "waited": 0, "fresh": true, "age": 0, "way": [], "talk": spec["talk"]}


## Those who follow go along when the player leaves the level, and are not there
## any more when it is played again.
func leave() -> Array:
	var out := []
	for n in list:
		if n["with_player"]:
			_remember(n, "gone")
			out.append({"npc": n["npc"], "met": true, "helped": n["helped"], "health": n["health"]})
	return out


## Puts everyone who follows right next to the player.
func gather(sim: ShooterSim) -> void:
	var place := 0
	for n in list:
		if n["with_player"]:
			n["pos"] = sim.npc_place(place)
			n["way"].clear()
			place += 1


func step(sim: ShooterSim) -> void:
	var place := 0
	for n in list.duplicate():  # a rule may change the list
		n["age"] += 1
		if n["safe"] > 0:
			n["safe"] -= 1
		var from: Vector2 = n["pos"]
		if n["with_player"]:
			sim.npc_follows(n, place)
			place += 1
		elif n["move"] == "pace":
			n["pos"] = sim.npc_paces(n, sin(n["age"] * PACE_SPEED) * PACE)
		else:
			n["pos"] = sim.item_pos(n["piece"])
		n["moving"] = n["pos"].distance_to(from) > 0.15 and (n["with_player"] or n["move"] == "pace")
		_face(sim, n, from)
	for n in list.duplicate():
		if sim.is_over():
			return
		_look_for_player(sim, n)
	prey.assign(list.filter(func(n): return types[n["npc"]]["hunted"] and n["max_health"] > 0 and sim.sees_npc(n)))


func _face(sim: ShooterSim, n: Dictionary, from: Vector2) -> void:
	var way: float = n["pos"].x - from.x
	if n["moving"] and absf(way) > 0.1:
		n["facing"] = signf(way)
	elif not n["moving"] and sim.player_pos.x != n["pos"].x:
		n["facing"] = signf(sim.player_pos.x - n["pos"].x)


# --- Meeting them ---------------------------------------------------------------------

func _look_for_player(sim: ShooterSim, n: Dictionary) -> void:
	if not sim.is_beside(n):
		n["near"] = false
		n["fresh"] = true
		n["waited"] = 0
		return
	n["near"] = true
	if not sim.can_talk():
		return
	n["waited"] = 0 if sim.player_moving else n["waited"] + 1
	var first: bool = not n["met"]
	if first:
		n["met"] = true
		n["fresh"] = false
		_remember(n, "met")
		n["with_player"] = n["move"] == "follow"
		_speak(sim, n)
		if types[n["npc"]]["wants"] == "":
			_give_reward(sim, n)
		sim._dispatch(ShooterBlocks.EVENT_NPC_MET, {"npc": n["npc"], "pos": n["pos"]})
	if can_help(sim, n):
		_help(sim, n)
	elif n["fresh"] and n["waited"] >= WAIT_TICKS:
		n["fresh"] = false
		_speak(sim, n)


## Says what there is to say now, or at least what is missing.
func _speak(sim: ShooterSim, n: Dictionary) -> void:
	var spec: Dictionary = types[n["npc"]]
	var text: String = spec["thanks"] if n["helped"] else n["talk"]
	if text != "":
		sim._event(&"story", {"story": text})
	elif wants_something(n):
		sim._event(&"message", {"text": "WANTS %s%s" % ["%d " % spec["count"] if spec["count"] > 1 else "", String(sim.item_types[spec["wants"]]["name"]).to_upper()]})


## True while an NPC still waits for its item.
func wants_something(n: Dictionary) -> bool:
	return types[n["npc"]]["wants"] != "" and not n["helped"]


## True if the player has what this one wants.
func can_help(sim: ShooterSim, n: Dictionary) -> bool:
	var spec: Dictionary = types[n["npc"]]
	return wants_something(n) and sim.items.get(spec["wants"], 0) >= int(spec["count"])


func _help(sim: ShooterSim, n: Dictionary) -> void:
	var spec: Dictionary = types[n["npc"]]
	sim._lose_item(spec["wants"], int(spec["count"]))
	n["helped"] = true
	n["fresh"] = false
	_remember(n, "helped")
	if not n["npc"] in helped:
		helped.append(n["npc"])
	if spec["thanks"] != "":
		sim._event(&"story", {"story": spec["thanks"]})
	elif spec["reward"] == "":
		sim._event(&"message", {"text": "THANK YOU!"})
	_give_reward(sim, n)
	sim._dispatch(ShooterBlocks.EVENT_NPC_HELPED, {"npc": n["npc"], "pos": n["pos"]})


func _give_reward(sim: ShooterSim, n: Dictionary) -> void:
	var reward: String = types[n["npc"]]["reward"]
	if reward == "":
		return
	if sim._can_take(reward):
		sim._collect_reward(reward)
	else:  # no room for it: it stays there until there is
		sim._drop_powerup(reward, n["pos"])


## True if the player should not miss this one: it was not met yet, or it can get
## what it wants now.
func is_waiting(sim: ShooterSim, n: Dictionary) -> bool:
	var spec: Dictionary = types[n["npc"]]
	return can_help(sim, n) or not n["met"] and (n["talk"] != "" or spec["wants"] != "" or spec["reward"] != "" or n["move"] == "follow")


## True if one of them in sight still has something for the player.
func is_anyone_waiting(sim: ShooterSim) -> bool:
	return list.any(func(n): return sim.sees_npc(n) and is_waiting(sim, n))


func _remember(n: Dictionary, what: String) -> void:
	if what == "met":
		_met[n["npc"]] = true
	if not n["piece"].is_empty():
		memory.get_or_add(n["id"], {})[what] = true


# --- Harm -----------------------------------------------------------------------------

## True if a hit would hurt this one now.
func can_be_hurt(n: Dictionary) -> bool:
	return n["max_health"] > 0 and n["health"] > 0 and n["safe"] == 0


## [param by]: one of ShooterBlocks.HIT_BY. False if it does not hurt.
func hurt(sim: ShooterSim, n: Dictionary, amount: int, by: String, dir := 0.0) -> bool:
	if not can_be_hurt(n) or sim.is_over():
		return false
	n["health"] = maxi(0, n["health"] - amount)
	n["safe"] = HURT_TICKS
	n["hit"] = sim.tick
	sim._event(&"npc_hurt", {"npc": n["npc"], "pos": n["pos"], "amount": amount, "lost": n["health"] == 0})
	sim._dispatch(ShooterBlocks.EVENT_NPC_HIT, {"npc": n["npc"], "hit_by": by, "pos": n["pos"]})
	if n["health"] > 0 or not list.has(n):
		return true
	list.erase(n)
	prey.erase(n)
	_remember(n, "gone")
	sim._event(&"message", {"text": "%s IS LOST" % String(types[n["npc"]]["name"]).to_upper()})
	sim._dispatch(ShooterBlocks.EVENT_NPC_LOST, {"npc": n["npc"], "hit_by": by, "pos": n["pos"], "dir": dir, "radius": n["radius"]})
	return true


## Whom an enemy goes after: one of the hunted NPCs for every second one, or {}
## for the player.
func target_of(e: Dictionary) -> Dictionary:
	if prey.is_empty() or int(e["id"]) % 2 == 1:
		return {}
	return prey[int(e["id"]) / 2 % prey.size()]


# --- Rules ------------------------------------------------------------------------------

func is_there(npc: String) -> bool:
	return list.any(func(n): return n["npc"] == npc)


## True if the player has met one of them in this level, now or on an earlier visit.
func was_met(npc: String) -> bool:
	return _met.has(npc)


func set_move(sim: ShooterSim, npc: String, move: String) -> void:
	for n in list:
		if n["npc"] != npc or n["move"] == move and n["with_player"] == (move == "follow"):
			continue
		if n["with_player"] and move != "follow":
			# From now on this is its place.
			n["piece"] = sim.npc_piece(n["pos"]).merged(n["piece"])
		n["move"] = move
		n["with_player"] = move == "follow"
		n["age"] = 0
		n["way"].clear()


func heal(sim: ShooterSim, npc: String, amount: int) -> void:
	for n in list:
		var added := mini(amount, n["max_health"] - n["health"])
		if n["npc"] == npc and added > 0:
			n["health"] += added
			sim._event(&"npc_healed", {"npc": npc, "pos": n["pos"], "amount": added})
