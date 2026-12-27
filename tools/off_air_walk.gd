extends SceneTree
## Plays OFF AIR from the first level to the end with a simple fighter
## ([BrawlerPilot]) that also runs the quests, through the same runtime as the
## published game. Reports the way it took, time, health and lives.
##   godot --headless --path . --script res://tools/off_air_walk.gd -- [route] [runs]
## Routes: "full" (default) finds everything, "fast" takes every short way and
## leaves the optional quest, "miss" walks past the quest doors and the people the
## first time and never looks for tapes, "codes" is "full", but starts every level anew from
## its level code, as if the player had typed it in.

const GAME := "res://teasers/off_air/off-air.gwgame"
const TAPES := {"oa0": "reel0", "oa3": "reel1", "oa6": "reel2", "oa9": "reel3"}
## Doors of the quests: level -> [exit, what it needs].
const DOORS := {"oa0": ["shop", "shopkey"], "oa3": ["yard", "pass"], "oa6": ["letters", "badge"],
	"u0": ["train-a", "fuse"], "h0": ["lift-a", "fuel"], "u1": ["up-cold", "badge"]}
const MAX_TICKS := 60 * 60 * 90

var route := "full"
var rt: ShooterRuntime
var pilot: BrawlerPilot
var seen := {}
var way := []
var passed := {}
var failed := false
## In the route "codes": the code of the level that was just opened.
var code := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		route = args[0]
	var use_codes := route == "codes"
	if use_codes:
		route = "full"
	var runs := int(args[1]) if args.size() > 1 else 1
	var doc: Dictionary = ArcadeFormat.prepare(GamePackage.read_file(GAME, PackedStringArray())).document
	doc["definition"]["music"] = ArcadeFormat.no_music()  # rendering the song takes longer than playing
	for l in doc["definition"]["levels"]:
		if l.has("data"):
			l["data"]["music"] = ArcadeFormat.no_music()
	doc["definition"]["sounds"] = ArcadeFormat.no_sounds()
	await process_frame
	var wins := 0
	for run in runs:
		var definition: Dictionary = doc["definition"].duplicate()
		definition["seed"] = int(definition["seed"]) + run
		rt = ShooterRuntime.new()
		root.add_child(rt)
		rt.set_physics_process(false)
		rt.assets = {}
		var errors := rt.load_game(definition, GameSession.new("off-air-walk", false))
		if not errors.is_empty():
			printerr("\n".join(errors))
			quit(1)
			return
		rt.rule_error.connect(func(m): print("RULE ERROR ", m); failed = true)
		rt.game_event.connect(func(e): if e.type == &"npc_hurt": print("  ", e.data["npc"], " hurt", " and LOST" if e.data["lost"] else ""))
		rt.game_event.connect(func(e): if e.type == &"story": seen[e.data["story"]] = true)
		if use_codes:
			rt.level_opening.connect(func(id, carried): code = OffAirCode.encode(id, carried))
		rt.start()
		var won := _play(run)
		wins += 1 if won else 0
		print("run %d %s: %s after %d levels, score %d" % [run, route, "WON" if won else "LOST in %s" % rt.level_id, way.size(), rt.sim.score])
		print("  ", " > ".join(way))
		print("  items ", rt.sim.items, " variables ", rt.sim.interpreter.variables)
		rt.queue_free()
		await process_frame
	var unseen := GameStory.of(doc["definition"]).map(func(s): return s["id"]).filter(func(id): return not seen.has(id))
	print("%d / %d wins. Texts never shown: %s" % [wins, runs, unseen])
	quit(1 if failed else 0)


func _play(run: int) -> bool:
	way.clear()
	passed.clear()
	var level: BrawlerSim = null
	var ticks := 0
	var lives := 0
	var count := 0
	while rt.lifecycle.is_in(GameLifecycle.State.RUNNING) and count < MAX_TICKS:
		count += 1
		var sim: BrawlerSim = rt.sim
		if not is_same(sim, level):
			if code != "":
				var before := [rt.level_id, _kept(sim.items)]
				rt.start_with = OffAirCode.decode(code)
				if rt.start_with.is_empty():
					print("BAD CODE ", code, " in ", rt.level_id)
					failed = true
					return false
				rt.restart()
				rt.start()
				sim = rt.sim
				if [rt.level_id, _kept(sim.items)] != before:
					print("CODE %s starts %s with %s, not %s with %s" % [code, rt.level_id, sim.items, before[0], before[1]])
					failed = true
			level = sim
			ticks = 0
			lives = sim.player_lives
			pilot = BrawlerPilot.new("human", run * 100 + way.size())
		if rt.map or not rt._talks.is_empty():
			rt.step_once({"fire": count % 2 == 0})
			continue
		if sim.is_over() and ticks >= 0:
			way.append("%s %ds %dhp%s" % [GameLevels.number(rt.definition, GameLevels.index_of(rt.definition, rt.level_id)), ticks / 60,
				sim.player_health, "" if lives == sim.player_lives else " %+d life" % (sim.player_lives - lives)])
			ticks = -1000000
		ticks += 1
		if ticks > 60 * 300:
			print("STUCK in %s at %s, camera %s, items %s" % [rt.level_id, sim.player_pos, sim.distance, sim.items])
			failed = true
			return false
		rt.step_once(_controls(sim))
	return rt.sim.outcome == "win"


## The items the player still has: used ones stay in the list with 0.
func _kept(items: Dictionary) -> Dictionary:
	var kept := {}
	for id in items:
		if items[id] > 0:
			kept[id] = items[id]
	return kept


func _walk(from: Vector2, to: Vector2) -> Dictionary:
	return {"x": signf(to.x - from.x) if absf(to.x - from.x) > 4.0 else 0.0, "y": signf(to.y - from.y) if absf(to.y - from.y) > 3.0 else 0.0}


func _take_exit(sim: BrawlerSim, id: String) -> Dictionary:
	for e in sim.exits:
		if e["id"] == id and sim.can_leave(e) and sim._in_sight(sim.exit_pos(e)):
			var out := _walk(sim.player_pos, sim.exit_pos(e))
			if out["x"] == 0.0:
				out["y"] = -1.0 if e["top"] else 1.0
			return out
	return {}


func _controls(sim: BrawlerSim) -> Dictionary:
	var me := sim.player_pos
	var id := rt.level_id
	var calm := sim.enemies.is_empty() and sim._to_come.is_empty()
	if calm and sim.passage == "":
		var wanted: Array = [TAPES.get(id, "")] if route != "miss" else []
		if id == "u1" and route == "full":
			wanted.append("badge")
		if id == "oa1" and route == "full":
			wanted.append("heart")
		for item in wanted.filter(func(i): return i != "" and sim.items.get(i, 0) == 0):
			for p in sim.placed + sim.pickups:
				var at: Vector2 = p["pos"] if p.has("pos") else sim.item_pos(p)
				if (p["kind"] if p.has("kind") else p["item"]) == item and sim._in_sight(at):
					return _walk(me, at)
			for p in sim.props:
				if p["holds"] == item and sim._in_sight(p["pos"]):
					if absf(p["pos"].x - me.x) < 28 and absf(p["pos"].y - me.y) < 8:
						return {"x": signf(p["pos"].x - me.x), "fire": sim.tick % 6 < 3}
					return _walk(me, p["pos"] - Vector2(20, 0))
		for n in sim.npcs.list:
			if sim.npcs.is_waiting(sim, n) and sim.sees_npc(n) and (route != "miss" or n["npc"] == "dial"):
				return _walk(me, n["pos"] - Vector2(16, 0)) if not sim.is_beside(n) else {}
		var out := {}
		var door: Array = DOORS.get(id, ["", ""])
		if sim.items.get(door[1], 0) > 0 and (route != "miss" or passed.has(id)):
			out = _take_exit(sim, door[0])
		if out.is_empty() and route == "miss" and door[1] != "" and sim.items.get(door[1], 0) > 0 and sim.finish_ticks >= 0:
			passed[id] = true
			out = _take_exit(sim, "down-b" if id.begins_with("oa") else door[0].replace("-a", "-b"))
		if out.is_empty() and route == "fast" and TAPES.has(id):
			var tape: String = TAPES[id]
			if sim.items.get(tape, 0) > 0 and sim.items.get(door[1], 0) == 0:
				out = _take_exit(sim, "lift-%d" % (int(id.trim_prefix("oa")) / 3))
		if not out.is_empty():
			return out
		if sim._all_cleared or not sim.fighting:
			return {"x": 1.0}
	return pilot.controls(sim)
