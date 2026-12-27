class_name ArenaSim
extends ShooterSim
## The simulation of Wave Survival games: a square map that never scrolls.
## Waves of enemies appear around the ship, one wave after the other, and hunt
## it down, finding their way around blocks.
##
## Weapons, damage, bosses, power-ups, blocks and rules are the shooter's own.
## This class replaces what scrolling did there: when and where enemies come in,
## how they move, and how the ship flies and aims. Like the shooter it is pure
## logic on a fixed timestep, so the same controls give the same game.

## A marker shows where an enemy is about to appear, for this long.
const ARRIVE_TICKS := 45
## Power-ups stay where they drop, and vanish after ten seconds.
const PICKUP_TICKS := 10 * TICK_RATE
## Enemies "around the ship" appear this far from it.
const RING_NEAR := 96.0
const RING_FAR := 150.0
## No enemy appears closer to the ship than this, if the map leaves the choice.
const SAFE_DISTANCE := 64.0
## Half size of the biggest body against blocks, so that every enemy fits
## through a gap of one block and none gets stuck.
const MAX_BODY := 7.0
## Enemies check this often (in ticks) whether they see the ship.
const LOOK_EVERY := 8
const NEIGHBOURS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
## Enemies compared with each other per grid square when they make room.
const MAX_CROWD := 12
## Enemies on the map at once. The rest of a wave waits, so browsers keep up.
const MAX_ON_MAP := 120

## Waves begun so far. Goes on counting when the waves repeat.
var wave_number := 0
## Waves that come by themselves (one time through).
var wave_total := 0
var endless := false
## Times the list of waves has begun: 1 the first time through.
var round_number := 1
## Enemies about to appear: {tick, type, pos: Vector2, wave}
var arriving: Array[Dictionary] = []

## Ids of the waves that come by themselves, in order.
var _order: Array[String] = []
var _wave_index := -1
var _wave_began := 0
## When the next wave begins, or -1 while the current one goes on.
var _next_wave_tick := -1
## Enemies that still have to come in: {tick, type, wave, from}
var _to_come: Array[Dictionary] = []
var _aim_mode := "free"
var _growth := 0.0
## Squares to walk from each grid square to the ship, or -1 where there is no way.
var _steps := PackedInt32Array()
var _cols := 0
var _rows := 0
var _map_ship := Vector2i(-1, -1)
## The same to each NPC that enemies go after: its id -> {cell, blocks, steps}
var _npc_maps := {}
var _map_blocks := -1


func setup(p_definition: Dictionary, program: Dictionary) -> void:
	var arena: Dictionary = p_definition["arena"]
	endless = arena["endless"]
	_growth = float(arena["growth"]) / 100.0
	_aim_mode = p_definition["player"]["aim"]
	_cols = int(p_definition["field"]["width"]) / ShooterBlocks.BLOCK_SIZE
	_rows = int(p_definition["field"]["height"]) / ShooterBlocks.BLOCK_SIZE
	for w in p_definition["waves"]:
		if not w.get("on_cue", false):
			_order.append(w["id"])
	wave_total = _order.size()
	super.setup(p_definition, program)
	_next_wave_tick = _break_ticks(0)


func step(controls: Dictionary) -> void:
	if is_over():
		return
	tick += 1
	_move_player(controls)
	_update_map()
	_run_waves()
	_bring_in_enemies()
	_move_enemies()
	_move_bullets()
	_move_pickups()
	_look_for_items()
	_look_for_spots()
	npcs.step(self)
	_report_broken_blocks()
	_collide()
	_look_for_exits(controls)
	_count_enemy_seconds()
	if tick % TICK_RATE == 0:
		_dispatch(ShooterBlocks.EVENT_EVERY_SECOND, {"seconds": tick / TICK_RATE})
	if not is_over() and player_lives <= 0:
		_end("lose")


func results() -> Dictionary:
	var out := super.results()
	out["wave"] = wave_number
	return out


## Seconds until the next wave begins, or 0 while one is on.
func seconds_to_wave() -> int:
	return ceili(float(_next_wave_tick - tick) / TICK_RATE) if _next_wave_tick > tick else 0


# --- Waves ----------------------------------------------------------------------

func _break_ticks(index: int) -> int:
	return int(roundf(float(_waves[_order[index]]["delay"]) * TICK_RATE))


func _run_waves() -> void:
	if is_over():
		return
	if _next_wave_tick >= 0:
		if tick >= _next_wave_tick:
			_begin_next_wave()
		return
	var id := _order[_wave_index]
	if _wave_index + 1 < _order.size():
		var limit := int(roundf(float(_waves[id]["next_after"]) * TICK_RATE))
		if _wave_left[id] == 0:
			_next_wave_tick = tick + _break_ticks(_wave_index + 1)
		elif limit > 0 and tick - _wave_began >= limit:
			_next_wave_tick = tick
	elif enemies.is_empty() and arriving.is_empty() and _to_come.is_empty():
		if endless:
			round_number += 1
			_wave_index = -1
			_next_wave_tick = tick + _break_ticks(0)
		elif not level_complete_sent:
			level_complete_sent = true
			_dispatch(ShooterBlocks.EVENT_LEVEL_COMPLETE, {})
			# A rule may have sent more enemies. The game ends after them.
			if not is_over() and _to_come.is_empty():
				_finish()
		else:
			_finish()


func _begin_next_wave() -> void:
	_next_wave_tick = -1
	_wave_index += 1
	_wave_began = tick
	wave_number += 1
	var id := _order[_wave_index]
	_line_up_wave(id)
	_dispatch(ShooterBlocks.EVENT_WAVE_STARTED, {"wave": id, "number": wave_number})


## "Send wave". A wave can come again once all of it is gone.
func _send_wave(wave_id: String) -> void:
	if _waves.has(wave_id) and _wave_left[wave_id] == 0:
		_line_up_wave(wave_id)


func _line_up_wave(id: String) -> void:
	var wave: Dictionary = _waves[id]
	var at := tick
	for group in wave["groups"]:
		var count := roundi(int(group["count"]) * (1.0 + _growth * (round_number - 1)))
		for i in mini(count, MAX_ENEMIES):
			_to_come.append({"tick": at, "type": String(group["type"]), "wave": id, "from": String(wave["spawn"])})
			_wave_left[id] += 1
			at += _wave_gap_ticks(id)


# --- Enemies come in --------------------------------------------------------------

func _bring_in_enemies() -> void:
	# Enemies wait while the map is full, so none is lost and every wave ends.
	var i := 0
	while i < _to_come.size() and enemies.size() + arriving.size() < MAX_ON_MAP:
		var next := _to_come[i]
		if tick < next["tick"]:
			i += 1
			continue
		_to_come.remove_at(i)
		arriving.append({"tick": tick + ARRIVE_TICKS, "type": next["type"], "pos": _find_spot(next["from"]), "wave": next["wave"]})
	while not arriving.is_empty() and tick >= arriving[0]["tick"]:
		var a: Dictionary = arriving.pop_front()
		_spawn(a["type"], a["pos"].x, a["pos"].y, a["wave"])
		var e: Dictionary = enemies.back()
		e["path"] = ShooterBlocks.ARENA_MOVES.get(e["path"], e["path"])
		e["arrived"] = true
		e["sees"] = _sees(e, _goal(e))
		e["heading"] = (_goal(e) - e["pos"]).angle()
		if e["boss"]:
			_dispatch(ShooterBlocks.EVENT_BOSS_ARRIVES, {"wave": e["wave"], "pos": e["pos"], "enemy_id": e["id"]})


## Middle of a free square from which there is a way to the ship.
func _find_spot(from: String) -> Vector2:
	_update_map()
	if from == "around":
		for attempt in 12:
			var pos := player_pos + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(RING_NEAR, RING_FAR)
			if Rect2(Vector2.ZERO, field).has_point(pos) and _steps_at(_cell_at(pos)) >= 0:
				return _middle(_cell_at(pos))
	elif from == "edges":
		from = ["top", "bottom", "left", "right"][rng.randi_range(0, 3)]
	var on_edge: Array[Vector2] = []
	var anywhere: Array[Vector2] = []
	var furthest := player_pos
	for row in _rows:
		for col in _cols:
			var cell := Vector2i(col, row)
			if _steps_at(cell) < 0:
				continue
			var pos := _middle(cell)
			if pos.distance_to(player_pos) > furthest.distance_to(player_pos):
				furthest = pos
			if pos.distance_to(player_pos) < SAFE_DISTANCE:
				continue
			anywhere.append(pos)
			if (from == "bottom" and row == 0) or (from == "top" and row == _rows - 1) \
					or (from == "left" and col == 0) or (from == "right" and col == _cols - 1):
				on_edge.append(pos)
	var spots := anywhere if on_edge.is_empty() else on_edge
	return furthest if spots.is_empty() else spots[rng.randi_range(0, spots.size() - 1)]


# --- The way to the ship ------------------------------------------------------------

func _middle(cell: Vector2i) -> Vector2:
	return Vector2((cell.x + 0.5) * ShooterBlocks.BLOCK_SIZE, field.y - (cell.y + 0.5) * ShooterBlocks.BLOCK_SIZE)


func _steps_at(cell: Vector2i) -> int:
	return _steps_on(_steps, cell)


func _steps_on(map: PackedInt32Array, cell: Vector2i) -> int:
	if cell.x < 0 or cell.y < 0 or cell.x >= _cols or cell.y >= _rows:
		return -1
	return map[cell.y * _cols + cell.x]


## Counts the squares from everywhere to the ship. Only needed again when the
## ship is on another square or a block broke.
func _update_map() -> void:
	var ship := _cell_at(player_pos)
	if ship == _map_ship and blocks.size() == _map_blocks:
		return
	_map_ship = ship
	_map_blocks = blocks.size()
	_steps = _count_steps(ship)


func _count_steps(to: Vector2i) -> PackedInt32Array:
	var steps := PackedInt32Array()
	steps.resize(_cols * _rows)
	steps.fill(-1)
	steps[to.y * _cols + to.x] = 0
	var queue: Array[Vector2i] = [to]
	var i := 0
	while i < queue.size():
		var cell := queue[i]
		i += 1
		for k in 4:
			var next: Vector2i = cell + NEIGHBOURS[k]
			if next.x >= 0 and next.y >= 0 and next.x < _cols and next.y < _rows \
					and steps[next.y * _cols + next.x] < 0 and not blocks.has(next):
				steps[next.y * _cols + next.x] = steps[cell.y * _cols + cell.x] + 1
				queue.append(next)
	return steps


## The squares to walk to the one an enemy goes after.
func _map_for(e: Dictionary) -> PackedInt32Array:
	var npc := npcs.target_of(e)
	if npc.is_empty():
		return _steps
	var cell := _cell_at(npc["pos"])
	var map: Dictionary = _npc_maps.get(npc["id"], {})
	if map.is_empty() or map["cell"] != cell or map["blocks"] != blocks.size():
		map = {"cell": cell, "blocks": blocks.size(), "steps": _count_steps(cell)}
		_npc_maps[npc["id"]] = map
	return map["steps"]


static func _body(e: Dictionary) -> float:
	return minf(e["radius"] * 0.6, MAX_BODY)


## True if an enemy can go straight to [param goal].
func _sees(e: Dictionary, goal: Vector2) -> bool:
	if blocks.is_empty():
		return true
	var way: Vector2 = goal - e["pos"]
	var side := way.normalized().orthogonal() * _body(e)
	var parts := ceili(way.length() / 6.0)
	for i in range(1, parts):
		var at: Vector2 = e["pos"] + way * i / parts
		if blocks.has(_cell_at(at + side)) or blocks.has(_cell_at(at - side)):
			return false
	return true


## Direction to the ship, or to the NPC it goes after: straight, or square by
## square around the blocks.
func _way_to_goal(e: Dictionary) -> Vector2:
	var straight: Vector2 = (_goal(e) - e["pos"]).normalized()
	if e["terrain"] == "pass" or e["sees"]:
		return straight
	var cell := _cell_at(e["pos"])
	var map := _map_for(e)
	var best := _steps_on(map, cell)
	if best <= 0:
		return straight
	var target := cell
	for n: Vector2i in NEIGHBOURS:
		var steps := _steps_on(map, cell + n)
		if steps < 0 or steps >= best:
			continue
		# No cutting corners.
		if n.x != 0 and n.y != 0 and (blocks.has(cell + Vector2i(n.x, 0)) or blocks.has(cell + Vector2i(0, n.y))):
			continue
		best = steps
		target = cell + n
	return (_middle(target) - e["pos"]).normalized()


# --- Movement -----------------------------------------------------------------------

func _move_enemies() -> void:
	var crowd := {}  # grid square -> enemies on it
	for e in enemies:
		crowd.get_or_add(_cell_at(e["pos"]), []).append(e)
	for e in enemies:
		if e["hit"] > 0:
			e["hit"] -= 1
		e["age"] += 1
		if (e["age"] + e["id"]) % LOOK_EVERY == 0:
			e["sees"] = _sees(e, _goal(e))
		var motion := _steer(e) * DT
		if (e["age"] + e["id"]) % 3 == 0:
			motion += _make_room(e, crowd)
		var from: Vector2 = e["pos"]
		if e["terrain"] == "pass" or blocks.is_empty():
			e["pos"] += motion
		else:
			e["pos"] = _slide(from, _body(e), motion)["pos"]
		var edge := _body(e)
		e["pos"] = e["pos"].clamp(Vector2(edge, edge), field - Vector2(edge, edge))
		if e["path"] == "wander" and e["pos"].distance_to(from) < motion.length() * 0.5:
			e["heading"] = rng.randf() * TAU  # ran into something
		_enemy_shoots(e)


## Speed and direction of an enemy in this tick. Its "heading" is where it faces.
func _steer(e: Dictionary) -> Vector2:
	var speed: float = e["speed"]
	var way := _way_to_goal(e)
	var far: float = e["pos"].distance_to(_goal(e))
	match e["path"]:
		"weave":
			way = way.rotated(sin(e["age"] * 0.08) * 0.9)
		"charge":
			# Close in, stop and take aim, dash, then catch breath.
			if e["hold"] == 0 and e["sees"] and far < 100.0:
				e["hold"] = 1
			if e["hold"] > 0:
				e["hold"] += 1
				if e["hold"] <= 30:
					e["heading"] = way.angle()
					return Vector2.ZERO
				if e["hold"] <= 60:
					return Vector2.from_angle(e["heading"]) * speed * 3.0
				if e["hold"] > 110:
					e["hold"] = 0
				speed *= 0.4
		"keep_away":
			if e["sees"] and far < 80.0:
				way = -way
			elif e["sees"] and far < 120.0:
				way = way.orthogonal() * (1.0 if e["id"] % 2 == 0 else -1.0)
				e["heading"] = (_goal(e) - e["pos"]).angle()
				return way * speed
		"wander":
			if e["age"] % 90 == 1:
				e["heading"] = rng.randf() * TAU
			way = Vector2.from_angle(e["heading"])
	e["heading"] = way.angle()
	return way * speed


## Keeps enemies from piling up on one spot.
func _make_room(e: Dictionary, crowd: Dictionary) -> Vector2:
	var push := Vector2.ZERO
	var cell := _cell_at(e["pos"])
	for x in range(-1, 2):
		for y in range(-1, 2):
			var others: Array = crowd.get(cell + Vector2i(x, y), [])
			for i in mini(others.size(), MAX_CROWD):
				var other: Dictionary = others[i]
				if other["id"] == e["id"]:
					continue
				var apart: Vector2 = e["pos"] - other["pos"]
				var room: float = (e["radius"] + other["radius"]) * 0.9
				var gap := apart.length()
				if gap < room:
					push += (apart / gap if gap > 0.01 else Vector2.from_angle(e["id"])) * (room - gap)
	return (push * 0.5).limit_length(1.5)


func _move_player(controls: Dictionary) -> void:
	var dir := Vector2(float(controls.get("x", 0.0)), float(controls.get("y", 0.0))).limit_length(1.0)
	player_moving = dir != Vector2.ZERO
	if player_invulnerable > 0:
		player_invulnerable -= 1
	var edge := Vector2(6, 6)
	var from := player_pos
	var wanted := _player_motion(dir)
	var motion := (player_pos + wanted).clamp(edge, field - edge) - player_pos
	if blocks.is_empty():
		player_pos += motion
	else:
		var move := _slide(player_pos, PLAYER_HALF, motion)
		player_pos = move["pos"]
		if move["hurts"] and player_invulnerable == 0:
			_hit_player()
	_stop_drift(wanted, player_pos - from)
	var fire: bool = controls.get("fire", false)
	var wish := dir
	if _aim_mode == "free":
		var pointed := Vector2(float(controls.get("aim_x", 0.0)), float(controls.get("aim_y", 0.0)))
		if pointed.length() > 0.01:
			wish = pointed
	elif _aim_mode == "auto":
		var target := _nearest_enemy()
		fire = not target.is_empty()
		if fire:
			wish = target["pos"] - player_pos
	if wish.length() > 0.01:
		aim = wish.normalized()
	_shoot(fire)


## The enemy to aim at by itself: the nearest one in plain sight, or {}.
func _nearest_enemy() -> Dictionary:
	var best := {}
	var best_far := INF
	for e in enemies:
		var far: float = e["pos"].distance_squared_to(player_pos)
		if far < best_far and (e["sees"] if npcs.target_of(e).is_empty() else _sees(e, player_pos)):
			best_far = far
			best = e
	return best


# --- Power-ups ----------------------------------------------------------------------

func _move_pickups() -> void:
	for i in range(pickups.size() - 1, -1, -1):
		var pk: Dictionary = pickups[i]
		pk["age"] = int(pk.get("age", 0)) + 1
		if _reaches(pk["pos"]) and _can_take(pk["kind"]):
			pickups.remove_at(i)
			_collect(pk["kind"], pk["pos"])
		elif pk["age"] > PICKUP_TICKS and not item_types.has(pk["kind"]):  # own items stay
			pickups.remove_at(i)


## Power-ups that no enemy drops appear at a random place the ship can reach.
func _default_spot() -> Vector2:
	return _find_spot("anywhere")


## Power-ups dropped over a block move to the nearest place the ship can reach.
func _drop_powerup(kind: String, pos: Vector2) -> void:
	_update_map()
	if _steps_at(_cell_at(pos)) < 0:
		var best := player_pos
		var best_far := INF
		for row in _rows:
			for col in _cols:
				var spot := _middle(Vector2i(col, row))
				if _steps_at(Vector2i(col, row)) >= 0 and spot.distance_to(pos) < best_far:
					best_far = spot.distance_to(pos)
					best = spot
		pos = best
	super._drop_powerup(kind, pos)


# --- Blocks that work differently here --------------------------------------------------

func _queries() -> Dictionary:
	var out := super._queries()
	out["wave_number"] = func(p, _ctx): return wave_number >= int(p["number"])
	return out


func _actions() -> Dictionary:
	var out := super._actions()
	out["spawn_enemy"] = func(p, _ctx):
		for i in mini(int(p["count"]), MAX_ENEMIES - _to_come.size()):
			_to_come.append({"tick": tick, "type": String(p["type"]), "wave": "", "from": String(p["from"])})
	return out


func _has_reached(spot: Dictionary) -> bool:
	return player_pos.distance_to(item_pos(spot)) <= GameStory.REACH


# --- NPCs -----------------------------------------------------------------------------

func npc_place(_index: int) -> Vector2:
	return player_pos


## Goes where the ship went, so it never gets stuck behind a block.
func npc_follows(n: Dictionary, index: int) -> void:
	var way: Array = n["way"]
	var gap := 20.0 + index * 14.0
	if way.is_empty() or way[-1].distance_to(player_pos) >= 4.0:
		way.append(player_pos)
	if n["pos"].distance_to(player_pos) <= gap:
		if _sees({"pos": n["pos"], "radius": PLAYER_HALF}, player_pos):
			way.clear()  # no need to walk every loop of the ship
		return
	var left := player_speed * 1.2 * DT
	while left > 0.001 and not way.is_empty():
		var step := minf(left, n["pos"].distance_to(way[0]))
		n["pos"] = n["pos"].move_toward(way[0], step)
		left -= step
		if n["pos"].is_equal_approx(way[0]):
			way.pop_front()


func npc_paces(n: Dictionary, by: float) -> Vector2:
	return _slide(n["pos"], PLAYER_HALF, item_pos(n["piece"]) + Vector2(by, 0) - n["pos"])["pos"].clamp(Vector2(8, 8), field - Vector2(8, 8))
