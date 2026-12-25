class_name BrawlerPilot
extends RefCounted
## A simple player for beat 'em ups, for balance checks, tests and pictures.

var _mode: String
var _react: int
var _rng := RandomNumberGenerator.new()
var _now := {}
var _calls := 0


func _init(mode := "human", p_seed := 0) -> void:
	_mode = mode
	_react = 4 if mode == "quick" else 12
	_rng.seed = p_seed + 1


## The controls for the next tick.
func controls(sim: BrawlerSim) -> Dictionary:
	if _calls % _react == 0:
		_now = _decide(sim)
	_calls += 1
	var out := _now.duplicate()
	for b in ["fire", "jump", "special"]:  # presses, not held buttons
		out[b] = out.get(b, false) and _calls % _react < maxi(2, _react / 2)
	return out


func _decide(sim: BrawlerSim) -> Dictionary:
	var me := sim.player_pos
	if sim.player_state == "hold":
		# A knee, then a throw to the side where more enemies are.
		var side := 0.0
		for e in sim.enemies:
			if not is_same(e, sim.held):
				side += signf(e["pos"].x - me.x)
		return {"fire": true, "x": (signf(side) if side != 0.0 else sim.player_facing) if _rng.randf() < 0.6 else 0.0}
	var near := {}
	var far := INF
	for e in sim.enemies:
		if e["state"] == "lie" or not e["arrived"]:
			continue
		var d := absf(e["pos"].x - me.x) + absf(e["pos"].y - me.y) * 2.0
		if d < far:
			far = d
			near = e
	if _mode != "masher":
		for b in sim.enemy_bullets:
			if absf(b["pos"].y - me.y) < 11 and absf(b["pos"].x - me.x) < 60 and signf(b["vel"].x) == signf(me.x - b["pos"].x):
				return {"y": -1.0 if me.y > 188 else 1.0}
		var close := 0
		for e in sim.enemies:
			var to: Vector2 = me - e["pos"]
			if absf(to.x) < 34 and absf(to.y) < 12 and e["state"] in ["walk", "wind", "strike"]:
				close += 1
			if e["state"] == "wind" and signf(to.x) == e["facing"] and absf(to.y) < 24 and absf(to.x) < 110 and _rng.randf() < 0.7:
				if e["attack"] == "slam":
					return {"x": signf(to.x), "y": -1.0 if me.y > 188 else 1.0}
				if absf(to.x) > 34 or sim.enemy_types[e["type"]].get("tough", false):
					return {"y": 1.0 if e["pos"].y < me.y and me.y < 218 or me.y < 156 else -1.0}
		if close >= 3 and sim.player_health > 25:
			return {"special": true}
	var goal := Vector2(sim.distance + 330, me.y)
	var want_item := sim.player_health < sim.player_max_health * 0.6
	for item in sim.pickups:
		if (near.is_empty() or want_item or far > 120) and (not item["kind"] in ["snack", "meal"] or sim.player_health < sim.player_max_health * 0.85):
			return _go(me, item["pos"], 4)
	if near.is_empty():
		for p in sim.props:
			if p["pos"].x > me.x - 20 and p["pos"].x < sim.distance + 310 and _mode != "masher":
				var to_prop: Vector2 = p["pos"] - me
				if absf(to_prop.x) < 28 and absf(to_prop.y) < 9:
					return {"fire": true, "x": signf(to_prop.x)}
				return _go(me, p["pos"] - Vector2(signf(to_prop.x) * 22, 0), 5)
		return _go(me, goal, 8)
	var to: Vector2 = near["pos"] - me
	if absf(to.x) < 30 and absf(to.y) < 9:
		if _mode != "masher" and near["state"] in ["walk", "hurt"] and _rng.randf() < 0.3:
			return {"x": signf(to.x)}  # into a grab
		return {"fire": true, "x": signf(to.x) if signf(to.x) != sim.player_facing else 0.0}
	return _go(me, near["pos"] - Vector2(signf(to.x) * 22, 0), 5)


static func _go(from: Vector2, to: Vector2, near: float) -> Dictionary:
	var way := to - from
	return {"x": signf(way.x) if absf(way.x) > near else 0.0, "y": signf(way.y) if absf(way.y) > near * 0.8 else 0.0}
