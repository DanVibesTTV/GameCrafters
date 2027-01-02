class_name CutsceneFight
extends RefCounted
## Fights in cutscenes (see [GameCutscenes]). A keyframe can have one:
##   "fight": {"teams": [[actor ids], [actor ids]], "winner": WINNERS, "losers": LOSERS}
## It goes on until the next keyframe, which is how it ends: the losers' places
## there are filled in by [method GameCutscenes.set_fight], and can be changed.
##
## Nothing is left to chance. The whole fight is worked out in advance, always the
## same way for the same keyframes, so the studio can show any moment of it.
## The smaller team stands in the middle. Everyone of the other team goes for one of
## them, and in each round someone strikes. The hits that decide it are spread over
## the fight, so a horde goes down one after another.

const WINNERS := {"first": "Team 1 wins", "second": "Team 2 wins", "none": "Nobody wins yet"}
const LOSERS := {"lie": "Stay on the floor", "run": "Run away"}

## How far apart two people are when one hits the other.
const REACH := 26.0
## Pixels per tick of someone in a hurry.
const SPEED := 3.2
## One round, if there is time for it.
const ROUND := 34.0
const FALL := 26.0
## How long the flash of a hit shows.
const FLASH := 9
const HITS := ["jab", "hook", "kick", "knee"]
const LAST_HITS := ["uppercut", "spin_kick", "kick"]
const LEFT := 14.0
const RIGHT := 306.0
const MAX_KEPT := 16

static var _kept := {}


## True if people fight from this keyframe to the next.
static func is_on(scene: Dictionary, index: int) -> bool:
	return index >= 0 and index + 1 < scene["keys"].size() and scene["keys"][index].has("fight")


static func is_fighter(scene: Dictionary, index: int, actor: String) -> bool:
	return is_on(scene, index) and scene["keys"][index]["fight"]["teams"].any(func(t): return actor in t)


## The shortest time in which a fight of these teams can be followed.
static func time_for(fight: Dictionary) -> int:
	return 60 + 30 * maxi(2, maxi(fight["teams"][0].size(), fight["teams"][1].size()))


## True for the shape described above. [param street]: ids of who can fight.
static func is_fight(fight, street: Dictionary) -> bool:
	if typeof(fight) != TYPE_DICTIONARY or not WINNERS.has(fight.get("winner")) or not LOSERS.has(fight.get("losers")) \
			or typeof(fight.get("teams")) != TYPE_ARRAY or fight["teams"].size() != 2:
		return false
	var seen := {}
	for team in fight["teams"]:
		if typeof(team) != TYPE_ARRAY or team.is_empty():
			return false
		for id in team:
			if typeof(id) != TYPE_STRING or not street.has(id) or seen.has(id):
				return false
			seen[id] = true
	return true


## Who loses: actor ids.
static func losers(fight: Dictionary) -> Array:
	match fight["winner"]:
		"first": return fight["teams"][1]
		"second": return fight["teams"][0]
	return []


## Where the losers are at the end, if the maker does not decide otherwise:
## {actor id: {"x", "y", "pose"}}.
static func outcome(scene: Dictionary, index: int) -> Dictionary:
	var out := {}
	if not is_on(scene, index):
		return out
	var fight: Dictionary = scene["keys"][index]["fight"]
	var lost := losers(fight)
	for g in _groups(scene, index):
		for id in g["at"]:
			if not id in lost:
				continue
			var at: Vector2 = g["at"][id]
			var side: float = g["side"][id]
			if fight["losers"] == "run":
				out[id] = {"x": GameCutscenes.OFF_LEFT if side < 0.0 else GameCutscenes.OFF_RIGHT, "y": roundi(at.y), "pose": scene["keys"][index]["places"][id]["pose"]}
			else:
				out[id] = {"x": roundi(clampf(at.x + side * 24.0, LEFT + 10.0, RIGHT - 10.0)), "y": roundi(at.y), "pose": "lie"}
	return out


## Where everyone stands while they fight: {actor id: Vector2}.
static func spots(scene: Dictionary, index: int) -> Dictionary:
	var out := {}
	for g in _groups(scene, index):
		out.merge(g["at"])
	return out


## Someone in the fight that begins at keyframe [param index], [param since] ticks
## later. Has everything [method GameCutscenes.state] has, and also "frame" and
## "part" of the pose, "z" (height above the floor) and "flash" (just hit).
static func state(scene: Dictionary, index: int, actor: String, since: float) -> Dictionary:
	var act := {}
	for a in plan(scene, index)["acts"][actor]:
		if a["from"] > since:
			break
		act = a
	var long: float = maxf(1.0, act["to"] - act["from"])
	var part := clampf((since - act["from"]) / long, 0.0, 1.0)
	var pos: Vector2 = act["a"].lerp(act["b"], part)
	var out := {"pos": pos, "face": act["face"], "pose": act["pose"], "walking": false, "moving": act["pose"] == "walk", "gone": pos.distance_to(act["a"]),
		"frame": 0, "part": -1.0, "z": 0.0, "flash": false}
	var gone := since - float(act["from"])
	match act["pose"]:
		"walk": out["frame"] = int(gone / 5.0) % 6
		"idle": out["frame"] = int(since / 24.0) % 2
		"hurt":
			out["frame"] = 0 if gone < 6.0 else 1
			out["part"] = part
			out["flash"] = gone < 4.0
		"fall":
			out["z"] = sin(part * PI) * 20.0
			out["part"] = part
			out["flash"] = gone < 4.0
		"lie": out["part"] = 1.0
		_:
			var hit: float = act["hit"]
			out["frame"] = 0 if since < hit - 2.0 else (1 if since < hit + 7.0 else 2)
			out["part"] = 0.5 * gone / maxf(1.0, hit - act["from"]) if since < hit else 0.5 + 0.5 * (since - hit) / maxf(1.0, act["to"] - hit)
			# A step into the hit, so a sprite without such a frame strikes as well.
			out["pos"].x += act["face"] * 5.0 * clampf(1.0 - absf(since - hit) / 6.0, 0.0, 1.0)
	return out


## The whole fight: {"acts": {actor id: [what they do, one after the other]},
## "hits": [{"at", "pos", "heavy"}]}. Times are ticks since the keyframe.
static func plan(scene: Dictionary, index: int) -> Dictionary:
	var from: Dictionary = scene["keys"][index]
	var next: Dictionary = scene["keys"][index + 1]
	var key: int = [scene["cast"], from["fight"], from["places"], next["places"], int(next["at"]) - int(from["at"])].hash()
	if not _kept.has(key):
		if _kept.size() >= MAX_KEPT:
			_kept.clear()
		_kept[key] = _make_plan(scene, index)
	return _kept[key]


## Splits the fight up: [{"hub": the one in the middle, "others": [ids], "at": {id: where
## they fight}, "side": {id: -1.0 or 1.0, where they are thrown}}].
static func _groups(scene: Dictionary, index: int) -> Array:
	var key: Dictionary = scene["keys"][index]
	var place := func(id: String) -> Vector2: return GameCutscenes.spot(key["places"][id])
	var few: Array = key["fight"]["teams"][0].duplicate()
	var many: Array = key["fight"]["teams"][1].duplicate()
	if few.size() > many.size():
		var other := few
		few = many
		many = other
	# From left to right, so that nobody has to cross the whole street.
	var by_x := func(a, b): return place.call(a).x < place.call(b).x or (place.call(a).x == place.call(b).x and a < b)
	few.sort_custom(by_x)
	many.sort_custom(by_x)
	var out := []
	for i in few.size():
		var others := many.slice(i * many.size() / few.size(), (i + 1) * many.size() / few.size())
		var middle: Vector2 = place.call(few[i])
		middle = Vector2(clampf(middle.x, 50.0, 270.0), clampf(middle.y, BrawlerFormat.FLOOR_TOP + 6.0, BrawlerFormat.FLOOR_BOTTOM))
		others.sort_custom(func(a, b):
			var x: float = place.call(a).distance_squared_to(middle)
			var y: float = place.call(b).distance_squared_to(middle)
			return x < y or (x == y and a < b))
		var at := {few[i]: middle}
		var side := {}
		var count := {-1.0: 0, 1.0: 0}
		for j in others.size():
			var s := -1.0 if place.call(others[j]).x < middle.x else 1.0
			# A crowd that comes from one side closes in from both, but not on somebody
			# who stands behind the one in the middle.
			if count[s] >= 2 and not _is_behind(scene, index, middle, -s) and count[-s] * 2 < count[s]:
				s = -s
			var n: int = count[s]
			count[s] = n + 1
			at[others[j]] = Vector2(clampf(middle.x + s * (40.0 + 19.0 * n), LEFT, RIGHT),
				clampf(middle.y + [0.0, -15.0, 13.0, -7.0, 20.0][(n * 2 + (0 if s > 0.0 else 1)) % 5], BrawlerFormat.FLOOR_TOP + 4.0, BrawlerFormat.FLOOR_BOTTOM))
			side[others[j]] = s
		side[few[i]] = -side[others[0]]
		out.append({"hub": few[i], "others": others, "at": at, "side": side})
	return out


## True if someone who does not fight is near [param middle] on that side.
static func _is_behind(scene: Dictionary, index: int, middle: Vector2, side: float) -> bool:
	return scene["cast"].any(func(a):
		var x: float = scene["keys"][index]["places"][a["id"]]["x"]
		return GameCutscenes.layer_of(a) == "street" and not is_fighter(scene, index, a["id"]) and x >= 0.0 and x <= BrawlerFormat.SCREEN.x \
			and (x - middle.x) * side > 0.0 and absf(x - middle.x) < 130.0)


static func _make_plan(scene: Dictionary, index: int) -> Dictionary:
	var from: Dictionary = scene["keys"][index]
	var fight: Dictionary = from["fight"]
	var out := {"acts": {}, "hits": []}
	var rng := RandomNumberGenerator.new()
	rng.seed = fight["teams"].hash()
	var groups := _groups(scene, index)
	for i in groups.size():
		_plan_group(scene, index, groups[i], i, rng, out)
	out["hits"].sort_custom(func(a, b): return a["at"] < b["at"])
	return out


static func _plan_group(scene: Dictionary, index: int, group: Dictionary, number: int, rng: RandomNumberGenerator, out: Dictionary) -> void:
	var from: Dictionary = scene["keys"][index]
	var ends: Dictionary = scene["keys"][index + 1]["places"]
	var fight: Dictionary = from["fight"]
	var whole := float(scene["keys"][index + 1]["at"] - from["at"])
	var hub: String = group["hub"]
	var standing: Array = group["others"].duplicate()
	var lost := losers(fight)
	var acts: Dictionary = out["acts"]
	var pos := {}

	# Everyone goes to where they fight.
	var far := 0.0
	for id in group["at"]:
		pos[id] = GameCutscenes.spot(from["places"][id])
		far = maxf(far, pos[id].distance_to(group["at"][id]))
	var start := minf(far / SPEED, whole * 0.3)
	for id in group["at"]:
		acts[id] = []
		var to: Vector2 = group["at"][id]
		_go(acts[id], 0.0, start, pos[id], to, _side(to.x - pos[id].x, _side(group["at"][hub].x - pos[id].x, 1.0)))
		pos[id] = to

	# The rounds.
	var tail := minf(66.0 if fight["losers"] == "run" else 46.0, whole * 0.35)
	var end := maxf(start + 1.0, whole - tail - number * minf(14.0, whole * 0.04))
	var hub_wins: bool = not hub in lost and not lost.is_empty()
	var crowd := standing.size()
	var rounds := maxi(crowd if hub_wins else 1, roundi((end - start) / ROUND))
	var long := (end - start) / rounds
	var beaten := 0
	for r in rounds:
		var t := start + r * long
		var down := false  # this hit decides it for someone
		var hub_strikes := rng.randf() < (0.6 if hub_wins else (0.35 if hub in lost else 0.5))
		var other: String = standing[0]
		if hub_wins:
			down = r == (beaten + 1) * rounds / crowd - 1
			hub_strikes = hub_strikes or down
		elif hub in lost and r == rounds - 1:
			down = true
			hub_strikes = false
		if not hub_strikes:
			other = standing[rng.randi() % standing.size()]
		var striker := hub if hub_strikes else other
		var victim := other if hub_strikes else hub
		# The striker steps up to the victim, on the side they come from.
		var side := _side(pos[striker].x - pos[victim].x, 1.0)
		if pos[victim].x + side * REACH < LEFT or pos[victim].x + side * REACH > RIGHT:
			side = -side
		var spot: Vector2 = pos[victim] + Vector2(side * REACH, 1.0)
		var hit := t + long * 0.6
		var ready := maxf(t + long * 0.35, hit - 10.0)
		_go(acts[striker], t, minf(ready, t + maxf(6.0, pos[striker].distance_to(spot) / SPEED)), pos[striker], spot, -side)
		pos[striker] = spot
		acts[striker].append({"from": ready, "to": minf(t + long, hit + 16.0), "a": spot, "b": spot, "face": -side, "hit": hit,
			"pose": (LAST_HITS if down else HITS)[rng.randi() % (LAST_HITS if down else HITS).size()]})
		_wait(acts[striker], minf(t + long, hit + 16.0), spot, -side)
		_wait(acts[victim], t, pos[victim], side)
		out["hits"].append({"at": hit, "pos": pos[victim] + Vector2(side * 6.0, -26.0), "heavy": down})
		if down:
			_fall(acts[victim], hit, whole, pos[victim], ends[victim], side, fight["losers"])
			standing.erase(victim)
			beaten += 1
		else:
			var pushed: Vector2 = pos[victim] - Vector2(side * 6.0, 0.0)
			pushed.x = clampf(pushed.x, LEFT, RIGHT)
			var over := minf(t + long, hit + 20.0)
			acts[victim].append({"from": hit, "to": over, "a": pos[victim], "b": pushed, "face": side, "pose": "hurt"})
			pos[victim] = pushed
			_wait(acts[victim], over, pushed, side)
		# The others go back to their places around the middle.
		for id in standing:
			if id == other:
				continue
			var home: Vector2 = group["at"][id]
			var look := _side(pos[hub].x - home.x, 1.0)
			_go(acts[id], t, t + minf(long * 0.6, maxf(8.0, pos[id].distance_to(home) / SPEED)), pos[id], home, look)
			pos[id] = home
			_wait(acts[id], t + long * 0.6, home, look)

	# Whoever still stands goes to their place in the next keyframe.
	for id in group["at"]:
		if id in lost:
			continue
		var to := GameCutscenes.spot(ends[id])
		var go := minf(end + 14.0, whole)
		var there := minf(whole, go + pos[id].distance_to(to) / 1.6)
		_go(acts[id], go, there, pos[id], to, _side(to.x - pos[id].x, 1.0))
		_wait(acts[id], there, to, -1.0 if ends[id]["face"] == "left" else 1.0)


static func _side(way: float, else_side: float) -> float:
	return signf(way) if absf(way) > 0.5 else else_side


## Walks there, or stands if it is no way.
static func _go(acts: Array, t: float, to: float, a: Vector2, b: Vector2, face: float) -> void:
	if a.distance_to(b) < 2.0 or to <= t:
		_wait(acts, t, b, face)
		return
	acts.append({"from": t, "to": to, "a": a, "b": b, "face": _side(b.x - a.x, face), "pose": "walk"})
	_wait(acts, to, b, face)


static func _wait(acts: Array, t: float, at: Vector2, face: float) -> void:
	acts.append({"from": t, "to": t, "a": at, "b": at, "face": face, "pose": "idle"})


## Someone goes down for good, or has had enough.
static func _fall(acts: Array, t: float, whole: float, at: Vector2, place: Dictionary, face: float, how: String) -> void:
	var to := GameCutscenes.spot(place)
	if how == "run":
		acts.append({"from": t, "to": t + 14.0, "a": at, "b": at - Vector2(face * 8.0, 0), "face": face, "pose": "hurt"})
		var off := at - Vector2(face * 8.0, 0)
		_go(acts, t + 14.0, minf(whole, t + 14.0 + off.distance_to(to) / SPEED), off, to, face)
		return
	acts.append({"from": t, "to": minf(whole, t + FALL), "a": at, "b": to, "face": face, "pose": "fall"})
	acts.append({"from": minf(whole, t + FALL), "to": whole, "a": to, "b": to, "face": face, "pose": "lie"})
