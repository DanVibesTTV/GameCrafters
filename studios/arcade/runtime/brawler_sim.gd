class_name BrawlerSim
extends ShooterSim
## The simulation of a beat 'em up: a fighter walks along a stage of segments,
## and at the end of each one the screen stops until its waves are beaten.
##
## Score, lives, waves, healing, boss phases and rules are the shooter's own.
## This class replaces flying and shooting with walking, jumping, moves and
## combos. Like the shooter it is pure logic on a fixed timestep, so the same
## controls give the same game.
##
## Positions are where the feet are: x along the stage, y into the depth of the
## floor. How high something is in the air is kept apart ("z", up is positive).
## [member distance] is the left edge of the screen.
##
## Where the look of the stage changes, the screen stays until the player walks
## off to the right, and shows the next part when they come in from the left.
##
## Where walking back is allowed ([member walk_back]), all of this also works to
## the left: the screen follows the player back, and from the start of the stage
## they walk out into the level before, which they enter at its right end.

const SCREEN := Vector2(BrawlerFormat.SCREEN)
## Two bodies are on the same line if their depth differs by no more than this.
const DEPTH := 11.0
## Seconds without a hit until a streak of hits ends.
const STREAK_TICKS := 2 * TICK_RATE
const GRAVITY := 0.2
const JUMP_SPEED := 3.6
## A pressed button is remembered this long, so quick presses are not lost.
const PRESS_TICKS := 11
## How long the next move of the combo can follow after one has ended.
const COMBO_TICKS := 18
const HURT_TICKS := 18
const LIE_TICKS := 34
const RISE_TICKS := 16
const POWER_TICKS := 10 * TICK_RATE
const PIPE_SWINGS := 10
## Enemies on stage at once. The rest of a wave waits its turn.
const MAX_ON_STAGE := 10
## Enemies (without bosses) that attack at the same time. The others circle.
const MAX_ATTACKERS := 2
const BOTTLE_SPEED := 2.4
const BOTTLE_HEIGHT := 24.0
## Shown before each kind of attack, so that a player can react.
const WIND_TICKS := {"punch": 20, "lunge": 28, "throw": 30, "slam": 38}
const STRIKE_TICKS := {"punch": 16, "lunge": 24, "throw": 18, "slam": 30}
## From how far an enemy starts each kind of attack (a punch: its own reach).
const ATTACK_RANGE := {"lunge": 95.0, "throw": 230.0, "slam": 40.0}
const SLAM_RADIUS := 48.0
## How far outside the screen the player is when the next part of the stage comes.
const OUTSIDE := 24.0
## How far the player walks in by itself.
const WALK_IN := 56.0
const DARK_TICKS := 14
## Walking against an open exit for this long takes it.
const EXIT_TICKS := 8
## Walking against an enemy for this long grabs it.
const GRAB_TICKS := 5
## An enemy breaks free after this long.
const HOLD_TICKS := 100
## Knees in one hold. The next hit throws.
const HOLD_KNEES := 2
## How far in front of the fighter a held enemy stands.
const HOLD_DISTANCE := 17.0
## How high an enemy is lifted for a throw.
const LIFT := 26.0
## What a thrown enemy does to those it flies into.
const TOSS_DAMAGE := 8
## How much light damage makes a tough enemy stagger after all.
const TOUGHNESS := 24

## "free", "attack", "air", "hold", "hurt", "fall", "lie" or "rise".
var player_state := "free"
## Ticks in this state.
var player_tick := 0
## The move of "attack", the kick in the "air" or the knee in a "hold" ("" before it).
var player_move := ""
## 1.0: looks to the right, -1.0: to the left.
var player_facing := 1.0
var player_z := 0.0
var player_health := 100
var player_max_health := 100
var combo: Array = []
var special := "spin"
var grabs := true
## The enemy in the player's hands, or {}.
var held := {}
## Ticks left of double damage.
var power := 0
## Swings left with the pipe.
var pipe := 0
## Hits in a row.
var streak := 0
## The enemy hit last, for its health bar: {id, type, hp, max_hp, tick}
var last_hit := {}
## Crates and barrels: {id, type, pos, hp, holds, hit}
var props: Array[Dictionary] = []
## Index of the segment the player is in.
var segment := 0
## True while the screen is held for a fight.
var fighting := false
## True once a segment is cleared that the player has to walk out of.
var leaving := false
## The way from one part of the stage to the next: "" (not on it), "out" (walks
## off the screen), "dark" or "in" (walks in from the left).
var passage := ""
var passage_tick := 0
## Where that way leads: 1.0 to the right, -1.0 back to the left.
var passage_side := 1.0
## True while the player can go back to the left. Goes along into other levels.
var walk_back := false
## True if the player comes back into this level, at its right end. Set before setup,
## like [member level_before]: whether there is a level to go back to.
var from_end := false
var level_before := false

var _segments: Array = []
var _ends: Array[float] = []
## The part of the stage without a change of look that the player is in.
var _part_start := 0.0
var _part_end := 0.0
## Crates and barrels of the other parts.
var _props_ahead: Array[Dictionary] = []
## The first and last segment of that part.
var _part_first := 0
var _part_last := 0
## Segments that have begun, and those without a fight left: index -> true.
var _begun := {}
var _cleared := {}
var _all_cleared := false
## True in a beaten level that has no enemies any more, because players walk through it.
var _calm := false
## Where the player was a tick before.
var _was_x := 0.0
## Waves of the current segment still to come.
var _order: Array[String] = []
var _wave_next := 0
var _wave_tick := -1
## Enemies that still have to walk in: {tick, type, wave, side}
var _to_come: Array[Dictionary] = []
var _vz := 0.0
var _push := 0.0
var _combo_at := 0
var _combo_until := 0
var _connected := false
var _grab_push := 0
## Ticks the player has pushed into an exit.
var _exit_push := 0
var _hold_left := 0
var _knees := 0
## Where a lifted enemy was when the throw began, seen from the player.
var _lift_from := 0.0
var _already_hit := {}
var _streak_tick := 0
## Everything stands still for this many ticks after a hit, which makes it feel heavy.
var _freeze := 0
var _held := {"fire": false, "jump": false, "special": false}
var _wanted := {"fire": 0, "jump": 0, "special": 0}


func setup(p_definition: Dictionary, program: Dictionary) -> void:
	_segments = p_definition["segments"]
	for i in _segments.size():
		_ends.append(float(BrawlerFormat.segment_start(p_definition, i + 1)))
	var p: Dictionary = p_definition["player"]
	player_max_health = int(p["health"])
	player_health = player_max_health
	combo = p["combo"]
	special = p["special"]
	grabs = p.get("grab", true)
	var back: Dictionary = p_definition.get("walk_back", {})
	walk_back = carried.get("walk_back", back.get("start", false))
	_calm = beaten and walk_back and not back.get("enemies", false)
	if _calm:
		for i in _segments.size():
			_cleared[i] = true
		_all_cleared = true
	for item in p_definition["props"]:
		_props_ahead.append({"id": "prop-%d" % _props_ahead.size(), "type": item["type"], "pos": Vector2(item["x"], item["y"]), "hp": int(BrawlerBlocks.PROPS[item["type"]]["hp"]), "holds": item["holds"], "hit": 0})
	super.setup(p_definition, program)
	level_length = _ends.back()
	_open_part()


## A player who comes back walks in from the right, at the end of the stage.
func _take_place() -> void:
	if not from_end:
		return
	segment = _segments.size() - 1
	distance = _ends.back() - SCREEN.x
	passage_side = -1.0
	player_facing = -1.0
	player_pos.x = distance + SCREEN.x + OUTSIDE
	_set_passage("in")


func carry_over() -> Dictionary:
	return super.carry_over().merged({"walk_back": walk_back})


func step(controls: Dictionary) -> void:
	if is_over():
		return
	_read_buttons(controls)
	if _freeze > 0:
		_freeze -= 1
		return
	tick += 1
	_was_x = player_pos.x
	_move_player(controls)
	_move_camera()
	_run_stage()
	_bring_in_enemies()
	_move_enemies()
	_move_bullets()
	_move_pickups()
	_look_for_items()
	_look_for_spots()
	npcs.step(self)
	_count_streak()
	_look_for_exits(controls)
	_count_enemy_seconds()
	if tick % TICK_RATE == 0:
		_dispatch(ShooterBlocks.EVENT_EVERY_SECOND, {"seconds": tick / TICK_RATE})
	if not is_over() and player_lives <= 0:
		_end("lose")


func results() -> Dictionary:
	var out := super.results()
	out["segment"] = segment + 1
	return out


func _read_buttons(controls: Dictionary) -> void:
	for b in _held:
		var on: bool = controls.get(b, false)
		_wanted[b] = PRESS_TICKS if on and not _held[b] else maxi(0, _wanted[b] - 1)
		_held[b] = on


func _pressed(button: String) -> bool:
	if _wanted[button] == 0:
		return false
	_wanted[button] = 0
	return true


# --- The stage ---------------------------------------------------------------------

## Where the screen stops in the current segment.
func _lock() -> float:
	return _ends[segment] - SCREEN.x


func _move_camera() -> void:
	var low := distance
	var high := maxf(distance, _lock())
	if can_turn_back() and not fighting:
		# Up to the next fight on both sides, or to the ends of this part.
		low = _part_start if walk_back else distance
		high = _part_end - SCREEN.x
		for i in range(_part_first, _part_last + 1):
			if not _cleared.has(i):
				var stop := _ends[i] - SCREEN.x
				if stop <= distance + 0.5:
					low = maxf(low, stop)
				if stop >= distance - 0.5:
					high = minf(high, stop)
	var wish := clampf(player_pos.x - SCREEN.x * (0.42 if player_facing > 0.0 or not walk_back else 0.58), low, maxf(low, high))
	distance = move_toward(distance, wish, 3.0)


## Also true in a level that was entered at its end, if a rule forbids walking back there.
func can_turn_back() -> bool:
	return walk_back or from_end or _calm


## The first and last place of the stage that can be seen now.
func part_range() -> Vector2:
	return Vector2(_part_start, _part_end)


## Finds the ends of the part that the current segment is in, and puts its crates
## and barrels up. Those of the part before are kept for when the player comes back.
func _open_part() -> void:
	_part_first = segment
	while _part_first > 0 and BrawlerFormat.joins_next(_segments, _part_first - 1):
		_part_first -= 1
	_part_last = segment
	while BrawlerFormat.joins_next(_segments, _part_last):
		_part_last += 1
	_part_start = _ends[_part_first - 1] if _part_first > 0 else 0.0
	_part_end = _ends[_part_last]
	_props_ahead.append_array(props)
	props.clear()
	var others: Array[Dictionary] = []
	for p in _props_ahead:
		# One at the very end of the stage belongs to the last part.
		if p["pos"].x >= _part_start and (p["pos"].x < _part_end or _part_last == _segments.size() - 1):
			props.append(p)
		else:
			others.append(p)
	_props_ahead = others
	_find_next_fight()


## Makes the next segment of this part with a fight the current one: ahead of the
## player if there is one, or else behind. Without any, the last one is.
func _find_next_fight() -> void:
	leaving = _cleared.has(_part_last) and _part_last < _segments.size() - 1
	if not _cleared.has(segment):
		return
	var ahead := range(segment + 1, _part_last + 1).filter(func(i): return not _cleared.has(i))
	var behind := range(_part_first, segment).filter(func(i): return not _cleared.has(i))
	if not ahead.is_empty():
		segment = ahead[0]
	else:
		segment = _part_last if behind.is_empty() else behind.back()


## True when nothing keeps the player from walking out to the next part.
func way_is_open() -> bool:
	return leaving and distance >= _part_end - SCREEN.x - 0.5 and enemies.is_empty() and _to_come.is_empty()


## True when the player can walk out to the left: into the part before, or from the
## start of the stage into the level before.
func way_back_is_open() -> bool:
	return walk_back and not fighting and passage == "" and distance <= _part_start + 0.5 and (_part_first > 0 or level_before) \
		and enemies.is_empty() and _to_come.is_empty()


## One tick of the way to another part of the stage, which the player walks by itself.
func _walk_on() -> void:
	passage_tick += 1
	var pace := maxf(player_speed, 85.0) * DT
	player_facing = passage_side
	player_moving = true
	# How far the player is past the middle of the screen, in the direction of the way.
	var past := (player_pos.x - distance - SCREEN.x / 2.0) * passage_side
	match passage:
		"out":
			player_pos.x += pace * passage_side
			if past + pace >= SCREEN.x / 2.0 + OUTSIDE:
				if passage_side < 0.0 and _part_first == 0:
					outcome = "back"
				else:
					_set_passage("dark")
		"dark":
			if passage_tick >= DARK_TICKS:
				_enter_part()
		"in":
			player_pos.x += pace * passage_side
			if past + pace >= WALK_IN - SCREEN.x / 2.0:
				_set_passage("")


func _set_passage(step: String) -> void:
	passage = step
	passage_tick = 0


func _enter_part() -> void:
	segment = _part_last + 1 if passage_side > 0.0 else _part_first - 1
	_open_part()
	distance = _part_start if passage_side > 0.0 else _part_end - SCREEN.x
	player_pos.x = distance + SCREEN.x / 2.0 - passage_side * (SCREEN.x / 2.0 + OUTSIDE)
	npcs.gather(self)
	enemy_bullets.clear()
	player_bullets.clear()
	pickups.clear()
	_set_passage("in")
	_event(&"part_entered", {"segment": _segments[segment]["id"]})


func _run_stage() -> void:
	if _cleared.has(_segments.size() - 1) and _part_last == _segments.size() - 1:
		# A rule may have sent more enemies. The game ends after them.
		if not is_over() and not fighting and enemies.is_empty() and _to_come.is_empty():
			_finish()
	if _cleared.has(segment):
		return
	if not _begun.has(segment):
		_begun[segment] = true
		_dispatch(BrawlerBlocks.EVENT_SEGMENT_STARTED, {"segment": _segments[segment]["id"]})
	if is_over() or passage != "" or absf(distance - _lock()) > 0.5:
		return
	if not fighting:
		fighting = true
		_wave_next = 0
		_wave_tick = -1
		_order.clear()
		for w in definition["waves"]:
			if not w["on_cue"] and w["segment"] == _segments[segment]["id"]:
				_order.append(w["id"])
	if _wave_tick >= 0:
		if tick >= _wave_tick:
			_wave_tick = -1
			_wave_next += 1
			_line_up_wave(_order[_wave_next - 1])
			_dispatch(ShooterBlocks.EVENT_WAVE_STARTED, {"wave": _order[_wave_next - 1], "number": _wave_next})
		return
	var left := enemies.size() + _to_come.size()
	if _wave_next < _order.size():
		if _wave_next == 0 or left <= int(_waves[_order[_wave_next - 1]]["next_left"]):
			_wave_tick = tick + roundi(float(_waves[_order[_wave_next]]["delay"]) * TICK_RATE)
	elif left == 0:
		_clear_segment()


func _clear_segment() -> void:
	var id: String = _segments[segment]["id"]
	fighting = false
	_cleared[segment] = true
	_all_cleared = _cleared.size() == _segments.size()
	_find_next_fight()
	_dispatch(BrawlerBlocks.EVENT_SEGMENT_CLEARED, {"segment": id, "last": _all_cleared})
	if _all_cleared and not is_over():
		level_complete_sent = true
		_dispatch(ShooterBlocks.EVENT_LEVEL_COMPLETE, {})


func _line_up_wave(id: String) -> void:
	var at := tick
	for group in _waves[id]["groups"]:
		for i in int(group["count"]):
			_to_come.append({"tick": at, "type": String(group["type"]), "wave": id, "side": String(_waves[id]["spawn"])})
			_wave_left[id] += 1
			at += _wave_gap_ticks(id)


## "Send wave". A wave can come again once all of it is gone.
func _send_wave(wave_id: String) -> void:
	if _waves.has(wave_id) and _wave_left[wave_id] == 0:
		_line_up_wave(wave_id)


func _bring_in_enemies() -> void:
	var i := 0
	while i < _to_come.size() and enemies.size() < MAX_ON_STAGE:
		var next := _to_come[i]
		if tick < next["tick"]:
			i += 1
			continue
		_to_come.remove_at(i)
		var from_left: bool = next["side"] == "left" or (next["side"] == "both" and _next_enemy_id % 2 == 0)
		var y := rng.randf_range(BrawlerFormat.FLOOR_TOP + 6, BrawlerFormat.FLOOR_BOTTOM - 4)
		_spawn(next["type"], distance - 16.0 if from_left else distance + SCREEN.x + 16.0, y, next["wave"])
		var e: Dictionary = enemies.back()
		e.merge({"state": "walk", "st": 0, "z": 0.0, "vz": 0.0, "push": 0.0, "facing": 1.0 if from_left else -1.0,
			"rest": rng.randi_range(20, 60), "attack": "", "next": 0, "struck": false, "worn": 0, "thrown": false, "moving": true, "tossed": 0.0,
			"strength": float(_waves.get(next["wave"], {}).get("strength", 100)) / 100.0,
			# A third of them goes around to the player's other side.
			"side": (1.0 if e["id"] % 3 == 0 else -1.0) * (1.0 if from_left else -1.0)})


# --- Exits ---------------------------------------------------------------------------

func exit_pos(exit: Dictionary) -> Vector2:
	return LevelExits.foot(exit)


## With an open exit in sight, the player leaves the beaten stage on foot: through
## the exit, or to the right.
func _finish() -> void:
	if finish_ticks < 0:
		finish_ticks = 1 if sees_open_exit() or _sees_items() or npcs.is_anyone_waiting(self) or can_turn_back() else 0
		if finish_ticks > 0 and level_complete_sent:
			_event(&"way_choice", {})
	if finish_ticks == 0 or player_moving and player_facing > 0.0 and player_pos.x >= level_length - 17.0:
		_end("win")


func _in_sight(pos: Vector2) -> bool:
	return pos.x >= distance and pos.x <= distance + SCREEN.x


## Crates and barrels in front of an exit block it.
func can_leave(exit: Dictionary) -> bool:
	return is_free(exit) and not is_blocked(exit)


func is_blocked(exit: Dictionary) -> bool:
	return props.any(func(p):
		var away: Vector2 = (p["pos"] - exit_pos(exit)).abs()
		return away.x <= LevelExits.BLOCK_REACH.x and away.y <= LevelExits.BLOCK_REACH.y)


func _look_for_exits(controls: Dictionary) -> void:
	if exits.is_empty():
		return
	var at := exits.any(func(e): return can_leave(e) and _is_pushing(e, controls))
	_exit_push = _exit_push + 1 if at else 0
	super._look_for_exits(controls)


func _touches(exit: Dictionary, controls: Dictionary) -> bool:
	return _is_pushing(exit, controls) and not is_blocked(exit)


func _at_exit(exit: Dictionary, controls: Dictionary) -> bool:
	return _exit_push >= EXIT_TICKS and _is_pushing(exit, controls)


## True while the player stands at an exit and walks towards it.
func _is_pushing(exit: Dictionary, controls: Dictionary) -> bool:
	var away := (player_pos - exit_pos(exit)).abs()
	return player_state == "free" and passage == "" and away.x <= LevelExits.WALK_REACH and away.y <= 2.0 \
		and float(controls.get("y", 0.0)) * (-1.0 if exit["top"] else 1.0) > 0.3


# --- The player ----------------------------------------------------------------------

func _set_player(state: String, move := "") -> void:
	if not held.is_empty() and state != "hold" and move != "toss":
		_let_go()
	player_state = state
	player_tick = 0
	player_move = move
	_already_hit = {}
	_connected = false


func _move_player(controls: Dictionary) -> void:
	var dir := Vector2(float(controls.get("x", 0.0)), float(controls.get("y", 0.0))).limit_length(1.0)
	player_tick += 1
	player_moving = false
	if player_invulnerable > 0:
		player_invulnerable -= 1
	if power > 0:
		power -= 1
	if passage == "" and way_is_open() and player_state == "free" and dir.x > 0.1 and player_pos.x >= distance + SCREEN.x - 17.0:
		passage_side = 1.0
		_set_passage("out")
	elif player_state == "free" and dir.x < -0.1 and player_pos.x <= distance + 17.0 and way_back_is_open():
		passage_side = -1.0
		_set_passage("out")
	if passage != "" and player_state == "free":
		_walk_on()
		return
	var motion := Vector2.ZERO
	match player_state:
		"free":
			if _act(dir):
				return
			motion = _walk(dir)
			_try_to_grab(dir)
		"attack":
			if player_move == "toss":
				_throw_enemy()
			else:
				motion.x = _attack(dir)
		"hold":
			_hold(dir)
		"air":
			motion = Vector2(dir.x, dir.y * 0.5) * player_speed * DT
			if player_move == "" and _pressed("fire"):
				player_move = "jump_kick"
				_event(&"player_swings", {"move": "jump_kick", "pos": player_pos})
			if player_move != "":
				_strike("jump_kick")
			if _fly():
				_set_player("free")
		"hurt":
			motion.x = _push
			_push *= 0.85
			if player_tick >= HURT_TICKS:
				player_invulnerable = maxi(player_invulnerable, 24)
				_set_player("free")
		"fall":
			motion.x = _push
			if _fly():
				_event(&"player_lands", {"pos": player_pos})
				_set_player("lie")
		"lie":
			if player_tick >= LIE_TICKS + (24 if player_health <= 0 else 0):
				if player_health <= 0:
					_lose_life()
					if player_lives <= 0:
						return
				_set_player("rise")
		"rise":
			if player_tick >= RISE_TICKS:
				player_invulnerable = maxi(player_invulnerable, 60)
				_set_player("free")
	player_pos = _on_floor(player_pos + motion)


## Moves something in the air by one tick. True when it lands.
func _fly() -> bool:
	player_z += _vz
	_vz -= GRAVITY
	if player_z > 0.0:
		return false
	player_z = 0.0
	return true


## Keeps the player on the floor and, except on the way to the next part, on the screen.
func _on_floor(pos: Vector2) -> Vector2:
	var margin := 16.0 if passage == "" else -OUTSIDE
	return pos.clamp(Vector2(distance + margin, BrawlerFormat.FLOOR_TOP), Vector2(distance + SCREEN.x - margin, BrawlerFormat.FLOOR_BOTTOM))


func _walk(dir: Vector2) -> Vector2:
	player_moving = dir != Vector2.ZERO
	if absf(dir.x) > 0.1:
		player_facing = signf(dir.x)
	return Vector2(dir.x, dir.y * 0.65) * player_speed * DT


## Starts what the player pressed. False if it was nothing.
func _act(dir: Vector2) -> bool:
	if absf(dir.x) > 0.1 and (_wanted["fire"] > 0 or _wanted["special"] > 0):
		player_facing = signf(dir.x)
	if special != "none" and _pressed("special"):
		_begin_move(special)
	elif _pressed("jump"):
		_set_player("air")
		_vz = JUMP_SPEED
		_event(&"player_jumps", {"pos": player_pos})
	elif _pressed("fire"):
		if tick > _combo_until:
			_combo_at = 0
		_begin_move("pipe" if pipe > 0 else String(combo[_combo_at]))
	else:
		return false
	return true


func _begin_move(id: String) -> void:
	_set_player("attack", id)
	_event(&"player_swings", {"move": id, "pos": player_pos})


## One tick of a move. Returns how far it carries the fighter.
func _attack(dir: Vector2) -> float:
	var move := BrawlerBlocks.move(player_move)
	var hit_at: int = move["hit_at"]
	if player_tick == hit_at:
		if player_move == "shockwave":
			player_bullets.append({"pos": player_pos + Vector2(player_facing * 14, 0), "vel": Vector2(player_facing * 3.4, 0), "life": 55, "already": {}})
		_strike(player_move)
		if player_move == "pipe" and _connected:
			pipe -= 1
			if pipe == 0:
				_event(&"message", {"text": "THE PIPE BROKE"})
	elif player_tick > hit_at and _connected and player_move == combo[_combo_at]:
		# A move that hit can go straight into the next one.
		var next := (_combo_at + 1) % combo.size()
		if next > 0 and player_tick >= hit_at + 5 and _pressed("fire"):
			_combo_at = next
			if absf(dir.x) > 0.1:
				player_facing = signf(dir.x)
			_begin_move("pipe" if pipe > 0 else String(combo[_combo_at]))
			return 0.0
	if player_tick >= int(move["ticks"]):
		_combo_at = (_combo_at + 1) % combo.size() if _connected and player_move == combo[_combo_at] else 0
		_combo_until = tick + COMBO_TICKS
		_set_player("free")
	return player_facing * float(move["step"]) / hit_at if player_tick <= hit_at else 0.0


# --- Grabs and throws ------------------------------------------------------------------

## Walking against an enemy long enough takes hold of it. Tough ones have to
## stagger first, and nobody holds a boss.
func _try_to_grab(dir: Vector2) -> void:
	var near := {}
	if grabs and pipe == 0 and absf(dir.x) > 0.3:
		for e in enemies:
			var to: Vector2 = e["pos"] - player_pos
			var state: String = e["state"]
			if e["arrived"] and not e["boss"] and _can_be_hit(e) and (state == "hurt" or (state == "walk" and not enemy_types[e["type"]].get("tough", false))) \
					and to.x * signf(dir.x) > 0.0 and absf(to.x) < HOLD_DISTANCE + 1.0 and absf(to.y) <= 7.0:
				near = e
				break
	_grab_push = _grab_push + 1 if not near.is_empty() else 0
	if _grab_push < GRAB_TICKS:
		return
	_grab_push = 0
	_set_player("hold")
	held = near
	_hold_left = HOLD_TICKS
	_knees = 0
	player_moving = false
	_set_enemy(held, "held")
	held["facing"] = -player_facing
	held["thrown"] = false
	_event(&"player_grabs", {"pos": player_pos, "enemy_type": held["type"], "enemy_id": held["id"]})


## One tick with an enemy in the hands: Hit is a knee, and with a direction (or
## after enough knees) a throw. Jump and special let go of it.
func _hold(dir: Vector2) -> void:
	if held.is_empty() or held["hp"] <= 0:
		held = {}
		_set_player("free")
		return
	# Room for both of them on the screen.
	var middle := distance + SCREEN.x / 2.0
	if signf(player_pos.x - middle) == player_facing and absf(player_pos.x - middle) > SCREEN.x / 2.0 - 16.0 - HOLD_DISTANCE:
		player_pos.x -= player_facing * 2.0
	held["pos"] = player_pos + Vector2(player_facing * HOLD_DISTANCE, 0)
	if player_move == "hold_knee":
		var move := BrawlerBlocks.move(player_move)
		if player_tick == int(move["hit_at"]):
			var e := held
			_hit_with(e, player_move, player_facing)
			if e["hp"] <= 0:
				held = {}
			elif not held.is_empty():
				_set_enemy(e, "held")
		elif player_tick >= int(move["ticks"]):
			_set_player("hold")
		return
	_hold_left -= 1
	if _hold_left <= 0:
		_set_player("free")
	elif (special != "none" and _wanted["special"] > 0) or _wanted["jump"] > 0:
		_set_player("free")
		_act(dir)
	elif _pressed("fire"):
		if absf(dir.x) > 0.3 or _knees >= HOLD_KNEES:
			_lift_from = held["pos"].x - player_pos.x
			if absf(dir.x) > 0.3:
				player_facing = signf(dir.x)
			_begin_move("toss")
		else:
			_knees += 1
			_set_player("hold", "hold_knee")
			_event(&"player_swings", {"move": "hold_knee", "pos": player_pos})


## One tick of a throw: up over the head, then away.
func _throw_enemy() -> void:
	var move := BrawlerBlocks.move("toss")
	if not held.is_empty():
		var part := float(player_tick) / float(move["hit_at"])
		held["pos"] = player_pos + Vector2(lerpf(_lift_from, player_facing * 8.0, part), 0)
		held["z"] = LIFT * sin(part * PI / 2.0)
		if player_tick >= int(move["hit_at"]):
			var e := held
			held = {}
			_knock_down(e, player_facing, 2.2, true)
			e["push"] = player_facing * 3.0
			e["tossed"] = player_facing
			_event(&"player_throws", {"pos": player_pos, "enemy_type": e["type"], "enemy_id": e["id"]})
	if player_tick >= int(move["ticks"]):
		_set_player("free")


## The held enemy is on its own feet again.
func _let_go() -> void:
	var e := held
	held = {}
	if e["hp"] <= 0 or e["state"] != "held":
		return
	if e["z"] > 0.0:
		_knock_down(e, player_facing, 0.0, false)
	else:
		_set_enemy(e, "hurt")
		e["push"] = player_facing * 1.5


## True while nothing can hurt the player: the start of a spin attack, for example.
func _is_safe() -> bool:
	return player_invulnerable > 0 or passage != "" or player_state in ["fall", "lie", "rise"] \
		or player_move == "toss" \
		or (player_state == "attack" and player_move in BrawlerBlocks.SPECIALS and player_tick < 22)


## Everything a move of the player reaches right now takes its hit.
func _strike(id: String) -> void:
	var move := BrawlerBlocks.move(id)
	for e in enemies.duplicate():
		if not _already_hit.has(e["id"]) and _can_be_hit(e) and absf(e["z"] - player_z) < 36.0 and _in_reach(move, e["pos"], e["radius"]) and not _is_covered(e["pos"]):
			_already_hit[e["id"]] = true
			_hit_with(e, id, signf(e["pos"].x - player_pos.x) if move.get("around", false) else player_facing)
			if id in BrawlerBlocks.SPECIALS and not _connected:
				player_health = maxi(1, player_health - BrawlerBlocks.SPECIAL_COST)
			_connected = true
	if npcs.friendly_fire:
		for n in npcs.list.duplicate():
			if not _already_hit.has(n["id"]) and player_z < 36.0 and _in_reach(move, n["pos"], 7.0):
				_already_hit[n["id"]] = true
				npcs.hurt(self, n, int(move["damage"]) * (2 if power > 0 else 1), "player", signf(n["pos"].x - player_pos.x))
	for prop in props.duplicate():
		if not _already_hit.has(prop["id"]) and _in_reach(move, prop["pos"], 9.0) and player_z < 26.0:
			_already_hit[prop["id"]] = true
			_hit_prop(prop, 1 if move["effect"] == "stagger" else 2)
			_connected = true


## True if a friend stands between the player and this place, and attacks stop there.
func _is_covered(pos: Vector2) -> bool:
	if not npcs.stops_shots or npcs.friendly_fire:
		return false
	var to := pos.x - player_pos.x
	return npcs.list.any(func(n):
		var away: Vector2 = n["pos"] - player_pos
		return absf(away.y) <= DEPTH and away.x * signf(to) > 0.0 and absf(away.x) < absf(to))


func _in_reach(move: Dictionary, pos: Vector2, radius: float) -> bool:
	var away := (pos - player_pos) * Vector2(player_facing, 1)
	if absf(away.y) > DEPTH:
		return false
	if move.get("around", false):
		return absf(away.x) <= float(move["reach"]) + radius * 0.6
	return away.x >= -8.0 and away.x <= float(move["reach"]) + radius * 0.6


func _hit_prop(prop: Dictionary, amount: int) -> void:
	prop["hp"] -= amount
	prop["hit"] = tick
	_freeze = maxi(_freeze, 3)
	if prop["hp"] > 0:
		_event(&"prop_hit", {"pos": prop["pos"], "prop": prop["type"]})
		return
	props.erase(prop)
	if prop["holds"] != "":
		_drop_powerup(prop["holds"], prop["pos"])
	_dispatch(BrawlerBlocks.EVENT_PROP_BROKEN, {"prop": prop["type"], "pos": prop["pos"]})


## The player takes a hit from an enemy. Heavy ones knock over.
func _hurt_player(amount: int, dir: float, heavy: bool) -> bool:
	if _is_safe() or is_over():
		return false
	_end_streak()
	player_health = maxi(0, player_health - amount)
	_freeze = 7 if heavy else 4
	player_facing = -dir if dir != 0.0 else player_facing
	if heavy or player_health <= 0 or player_z > 0.0:
		_knock_player_down(dir)
	else:
		_set_player("hurt")
		_push = dir * 1.6
	_dispatch(ShooterBlocks.EVENT_PLAYER_HIT, {"lives": player_lives, "health": player_health, "amount": amount, "pos": player_pos})
	return true


func _knock_player_down(dir: float) -> void:
	_set_player("fall")
	_vz = 2.6
	_push = dir * 1.7
	pipe = 0


func _lose_life() -> void:
	player_lives -= 1
	power = 0
	if player_lives > 0:
		# Back on the feet with full health, and some room to breathe.
		player_health = player_max_health
		player_invulnerable = 120
		for e in enemies:
			if _can_be_hit(e) and not e["boss"]:
				_knock_down(e, signf(e["pos"].x - player_pos.x), 2.4, false)
	_dispatch(BrawlerBlocks.EVENT_LIFE_LOST, {"lives": player_lives, "pos": player_pos})


# --- Streaks of hits ---------------------------------------------------------------------

func _count_streak() -> void:
	if streak > 0 and tick - _streak_tick > STREAK_TICKS:
		_end_streak()


func _end_streak() -> void:
	var hits := streak
	streak = 0
	if hits > 1:
		_dispatch(BrawlerBlocks.EVENT_COMBO_ENDED, {"hits": hits, "pos": player_pos})


# --- Enemies ----------------------------------------------------------------------------

func _on_screen(e: Dictionary) -> bool:
	return e["pos"].x > distance + 2 and e["pos"].x < distance + SCREEN.x - 2


func _can_be_hit(e: Dictionary) -> bool:
	return e["hp"] > 0 and not e["state"] in ["lie", "rise"] and _on_screen(e)


## An enemy takes a hit from the player's move.
func _hit_with(e: Dictionary, id: String, dir: float) -> void:
	var move := BrawlerBlocks.move(id)
	var amount := int(move["damage"]) * (2 if power > 0 else 1)
	streak += 1
	_streak_tick = tick
	_freeze = maxi(_freeze, 3 if move["effect"] == "stagger" else 6)
	_event(&"enemy_hurt", {"pos": e["pos"], "z": e["z"], "effect": move["effect"], "amount": amount, "enemy_id": e["id"], "enemy_type": e["type"]})
	_take(e, amount, move["effect"], dir if dir != 0.0 else 1.0)
	_dispatch(BrawlerBlocks.EVENT_MOVE_HITS, {"move": id, "hits": streak, "enemy_type": e["type"], "wave": e["wave"], "pos": e["pos"], "enemy_id": e["id"]})


func _take(e: Dictionary, amount: int, effect: String, dir: float) -> void:
	_damage(e, amount)
	last_hit = {"id": e["id"], "type": e["type"], "hp": maxi(0, e["hp"]), "max_hp": e["max_hp"], "tick": tick}
	e["hit"] = 6
	if e["path"] == "ambush":
		e["path"] = "brawl"
	if e["hp"] <= 0:
		_beat(e, dir)
		return
	var tough: bool = enemy_types[e["type"]].get("tough", false)
	if tough and effect == "stagger":
		e["worn"] += amount
		if e["worn"] < TOUGHNESS:
			return
	e["worn"] = 0
	if effect != "stagger" and not e["boss"]:
		_knock_down(e, dir, 3.6 if effect == "launch" else 2.4, effect == "launch")
	else:
		_set_enemy(e, "fall" if e["z"] > 0.0 else "hurt")
		e["push"] = dir * 1.3
		e["facing"] = -dir


func _knock_down(e: Dictionary, dir: float, up: float, thrown: bool) -> void:
	_set_enemy(e, "fall")
	e["vz"] = up
	e["push"] = dir * (2.4 if thrown else 1.6)
	e["thrown"] = thrown
	e["facing"] = -dir if dir != 0.0 else e["facing"]


## The enemy is gone. The view shows it falling.
func _beat(e: Dictionary, dir: float) -> void:
	enemies.erase(e)
	_dispatch(ShooterBlocks.EVENT_ENEMY_DESTROYED, {"enemy_type": e["type"], "wave": e["wave"], "pos": e["pos"], "z": e["z"], "dir": dir, "boss": e["boss"], "enemy_id": e["id"]})
	_resolve_wave(e, false)


func _set_enemy(e: Dictionary, state: String) -> void:
	e["state"] = state
	e["st"] = 0
	e["struck"] = false


func _move_enemies() -> void:
	var attackers := 0
	for e in enemies:
		if e["state"] in ["wind", "strike"] and not e["boss"]:
			attackers += 1
	for e in enemies.duplicate():
		if e["hp"] <= 0 or is_over():
			continue
		if e["hit"] > 0:
			e["hit"] -= 1
		e["age"] += 1
		e["st"] += 1
		if e["rest"] > 0:
			e["rest"] -= 1
		var motion := Vector2.ZERO
		match e["state"]:
			"walk":
				motion = _think(e, attackers)
				if e["state"] == "wind" and not e["boss"]:
					attackers += 1
			"wind":
				if e["st"] >= int(WIND_TICKS[e["attack"]] / (1.0 + 0.2 * (e["phase"] - 1))):
					_set_enemy(e, "strike")
					_event(&"enemy_attacks", {"attack": e["attack"], "pos": e["pos"], "enemy_type": e["type"]})
			"strike":
				motion.x = _enemy_strikes(e)
			"hurt":
				motion.x = e["push"]
				e["push"] *= 0.85
				if e["st"] >= 24:
					_set_enemy(e, "walk")
			"fall":
				motion.x = e["push"]
				_enemy_falls(e)
			"lie":
				if e["st"] >= LIE_TICKS:
					_set_enemy(e, "rise")
			"rise":
				if e["st"] >= RISE_TICKS:
					_set_enemy(e, "walk")
					e["rest"] = maxi(e["rest"], 25)
		e["pos"] += motion
		e["moving"] = motion.length() > 0.15
		if not e["arrived"] and e["pos"].x > distance + 14 and e["pos"].x < distance + SCREEN.x - 14:
			e["arrived"] = true
			if e["boss"]:
				_dispatch(ShooterBlocks.EVENT_BOSS_ARRIVES, {"wave": e["wave"], "pos": e["pos"], "enemy_id": e["id"]})
		if e["arrived"]:
			e["pos"].x = clampf(e["pos"].x, distance + 14, distance + SCREEN.x - 14)
		e["pos"].y = clampf(e["pos"].y, BrawlerFormat.FLOOR_TOP, BrawlerFormat.FLOOR_BOTTOM)


func _enemy_falls(e: Dictionary) -> void:
	e["z"] += e["vz"]
	e["vz"] -= GRAVITY
	if e["thrown"]:
		# Who flies takes others down.
		for other in enemies.duplicate():
			if other["id"] != e["id"] and other["state"] in ["walk", "wind", "hurt"] and not other["boss"] and _on_screen(other) \
					and absf(other["pos"].x - e["pos"].x) < 14.0 and absf(other["pos"].y - e["pos"].y) < DEPTH:
				var dir := signf(e["push"])
				var amount := TOSS_DAMAGE if e["tossed"] != 0.0 else 4
				_event(&"enemy_hurt", {"pos": other["pos"], "z": 0.0, "effect": "down", "amount": amount, "enemy_id": other["id"], "enemy_type": other["type"]})
				_take(other, amount, "down", dir if dir != 0.0 else 1.0)
	if e["z"] <= 0.0:
		e["z"] = 0.0
		e["thrown"] = false
		_event(&"enemy_lands", {"pos": e["pos"], "enemy_type": e["type"]})
		if e["tossed"] != 0.0:
			# A throw hurts where it ends, and the enemy bounces once more.
			var dir: float = e["tossed"]
			e["tossed"] = 0.0
			_hit_with(e, "toss", dir)
		else:
			_set_enemy(e, "lie")


## What an enemy on its feet does: rest, circle, close in or begin an attack.
## Returns how far it walks in this tick.
func _think(e: Dictionary, attackers: int) -> Vector2:
	var spec: Dictionary = enemy_types[e["type"]]
	var goal := _goal(e)
	var to: Vector2 = goal - e["pos"]
	if e["arrived"] or absf(to.x) > 8.0:
		e["facing"] = signf(to.x) if to.x != 0.0 else e["facing"]
	if not e["arrived"]:
		return Vector2(signf(distance + SCREEN.x / 2.0 - e["pos"].x) * e["speed"] * 1.2 * DT, 0)
	if e["path"] == "ambush":
		if absf(to.x) > 105.0:
			return Vector2.ZERO
		e["path"] = "brawl"
	var attacks: Array = spec["attacks"]
	var attack: String = attacks[e["next"] % attacks.size()]
	var from: float = ATTACK_RANGE.get(attack, spec["reach"])
	var its_turn: bool = e["rest"] == 0 and (e["boss"] or attackers < MAX_ATTACKERS) and (not player_state in ["fall", "lie", "rise"] or goal != player_pos)
	if its_turn and absf(to.x) <= from and absf(to.y) <= 6.0:
		e["attack"] = attack
		e["next"] += 1
		_set_enemy(e, "wind")
		return Vector2.ZERO
	# Where it would like to stand, next to the player.
	var side := -signf(to.x) if to.x != 0.0 else 1.0
	if absf(to.x) < 90.0 and e["path"] == "brawl":
		side = e["side"]
	var stand := from - 6.0 if attack in ["punch", "slam"] else (72.0 if attack == "lunge" else 125.0)
	var depth := 0.0
	var hurry := 1.0
	if not its_turn and e["path"] != "rush":
		stand = (118.0 if e["path"] == "keep_away" else 58.0) + (e["id"] % 3) * 12.0
		depth = ((e["id"] * 2) % 5 - 2) * 15.0
		hurry = 0.6
	# No running off the screen, and no hiding behind its edge.
	var x := goal.x + side * stand
	if x < distance + 12 or x > distance + SCREEN.x - 12:
		x = goal.x - side * stand if e["path"] == "keep_away" else clampf(x, distance + 12, distance + SCREEN.x - 12)
	var target := Vector2(x, clampf(goal.y + depth, BrawlerFormat.FLOOR_TOP + 2, BrawlerFormat.FLOOR_BOTTOM - 2))
	# Around the player, not through.
	if signf(target.x - goal.x) != signf(e["pos"].x - goal.x) and absf(to.y) < 16.0 and absf(to.x) < 40.0:
		target.y = goal.y + (24.0 if goal.y < (BrawlerFormat.FLOOR_TOP + BrawlerFormat.FLOOR_BOTTOM) / 2.0 else -24.0)
	var way: Vector2 = target - e["pos"]
	var motion := way.limit_length(e["speed"] * hurry * DT) if way.length() > 1.5 else Vector2.ZERO
	motion.y *= 0.8
	return motion + _room(e)


## Keeps enemies from standing inside each other.
func _room(e: Dictionary) -> Vector2:
	var push := Vector2.ZERO
	for other in enemies:
		if other["id"] == e["id"] or other["state"] != "walk":
			continue
		var apart: Vector2 = e["pos"] - other["pos"]
		if absf(apart.x) < 16.0 and absf(apart.y) < 9.0:
			push += Vector2(signf(apart.x) * 0.2, (signf(apart.y) if apart.y != 0.0 else (1.0 if e["id"] > other["id"] else -1.0)) * 0.35)
	return push.limit_length(0.5)


## One tick of an enemy's attack. Returns how far it carries it.
func _enemy_strikes(e: Dictionary) -> float:
	var spec: Dictionary = enemy_types[e["type"]]
	var away: Vector2 = (player_pos - e["pos"]) * Vector2(e["facing"], 1)
	var amount := maxi(1, roundi(float(spec["damage"]) * e["strength"]))
	var heavy: bool = amount >= 12 or e["attack"] == "slam"
	var motion := 0.0
	match e["attack"]:
		"punch":
			if e["st"] == 3 and absf(away.y) <= DEPTH and away.x >= -6.0 and away.x <= float(spec["reach"]) + 6.0 and player_z < 22.0:
				_hurt_player(amount, e["facing"], heavy)
			if e["st"] == 3:
				_hurt_npcs(amount, e["facing"], func(to): return absf(to.y) <= DEPTH and to.x >= -6.0 and to.x <= float(spec["reach"]) + 6.0, e)
		"lunge":
			if e["st"] <= 18:
				motion = e["facing"] * 3.6
				if not e["struck"] and absf(away.y) <= DEPTH and absf(away.x) <= 15.0 and player_z < 18.0:
					e["struck"] = _hurt_player(amount, e["facing"], heavy)
				if not e["struck"]:
					e["struck"] = _hurt_npcs(amount, e["facing"], func(to): return absf(to.y) <= DEPTH and absf(to.x) <= 15.0, e)
		"throw":
			if e["st"] == 2:
				enemy_bullets.append({"pos": e["pos"] + Vector2(e["facing"] * 10, 0), "z": BOTTLE_HEIGHT, "vel": Vector2(e["facing"] * BOTTLE_SPEED, 0), "damage": amount})
		"slam":
			if e["st"] == 2:
				_event(&"slam", {"pos": e["pos"] + Vector2(e["facing"] * 12, 0), "radius": SLAM_RADIUS})
				# A jump gets the player over it.
				if absf(away.x - 12.0) <= SLAM_RADIUS and absf(away.y) <= 22.0 and player_z < 5.0:
					_hurt_player(amount, signf(player_pos.x - e["pos"].x), heavy)
				_hurt_npcs(amount, e["facing"], func(to): return absf(to.x - 12.0) <= SLAM_RADIUS and absf(to.y) <= 22.0, e)
	if e["st"] >= STRIKE_TICKS[e["attack"]]:
		_set_enemy(e, "walk")
		var rest: float = float(spec["rest"]) * rng.randf_range(0.7, 1.3) / (1.0 + 0.4 * (e["phase"] - 1))
		e["rest"] = int(rest * (0.7 if e["path"] == "rush" else 1.0))
	return motion


## An enemy hits every NPC that [param reached] says yes to. It gets where they
## are, seen from the enemy. True if it hurt one.
func _hurt_npcs(amount: int, dir: float, reached: Callable, e: Dictionary) -> bool:
	var any := false
	for n in npcs.list.duplicate():
		if passage == "" and sees_npc(n) and reached.call((n["pos"] - e["pos"]) * Vector2(e["facing"], 1)):
			any = npcs.hurt(self, n, amount, "enemies", dir) or any
	return any


# --- NPCs -----------------------------------------------------------------------------------

func is_beside(n: Dictionary) -> bool:
	return player_state == "free" and absf(n["pos"].x - player_pos.x) <= 30.0 and absf(n["pos"].y - player_pos.y) <= 14.0


## Nobody chats in the middle of a fight.
func can_talk() -> bool:
	return passage == "" and enemies.is_empty() and _to_come.is_empty()


## Those who follow walk behind the player.
func npc_place(index: int) -> Vector2:
	return player_pos + Vector2(-player_facing * (28.0 + index * 18.0), 0)


func npc_follows(n: Dictionary, index: int) -> void:
	var far := 28.0 + index * 18.0
	var side := signf(n["pos"].x - player_pos.x) if n["pos"].x != player_pos.x else -player_facing
	if passage == "" and not _in_sight(Vector2(player_pos.x + side * far, 0)):
		side = -side
	var to := player_pos + Vector2(side * far, 5.0 if index % 2 == 0 else -5.0)
	to.y = clampf(to.y, BrawlerFormat.FLOOR_TOP, BrawlerFormat.FLOOR_BOTTOM)
	# Only when the player has gone a little way, so it does not twitch along.
	if n["pos"].distance_to(to) > (2.0 if n["moving"] else 14.0):
		n["pos"] = n["pos"].move_toward(to, maxf(player_speed, 85.0) * 1.1 * DT)


func npc_paces(n: Dictionary, by: float) -> Vector2:
	return item_pos(n["piece"]) + Vector2(by, 0)


func npc_piece(pos: Vector2) -> Dictionary:
	return {"x": pos.x, "y": pos.y}


# --- Bottles, shockwaves and items ---------------------------------------------------------

func _move_bullets() -> void:
	for i in range(enemy_bullets.size() - 1, -1, -1):
		var b: Dictionary = enemy_bullets[i]
		b["pos"] += b["vel"]
		var hits: bool = absf(b["pos"].y - player_pos.y) <= DEPTH - 2.0 and absf(b["pos"].x - player_pos.x) < 9.0 and player_z < b["z"]
		if hits and _hurt_player(b["damage"], signf(b["vel"].x), false):
			_event(&"bottle_breaks", {"pos": b["pos"], "z": b["z"]})
			enemy_bullets.remove_at(i)
		elif _bottle_hits_npc(b):
			_event(&"bottle_breaks", {"pos": b["pos"], "z": b["z"]})
			enemy_bullets.remove_at(i)
		elif b["pos"].x < distance - 12 or b["pos"].x > distance + SCREEN.x + 12:
			enemy_bullets.remove_at(i)
	for i in range(player_bullets.size() - 1, -1, -1):
		var w: Dictionary = player_bullets[i]
		w["pos"] += w["vel"]
		w["life"] -= 1
		for e in enemies.duplicate():
			if not w["already"].has(e["id"]) and _can_be_hit(e) and e["z"] < 20.0 and absf(e["pos"].x - w["pos"].x) < 12.0 and absf(e["pos"].y - w["pos"].y) <= DEPTH + 3.0:
				if w["already"].is_empty():
					player_health = maxi(1, player_health - BrawlerBlocks.SPECIAL_COST)
				w["already"][e["id"]] = true
				_hit_with(e, "shockwave", signf(w["vel"].x))
		if w["life"] <= 0 or _wave_stops(w):
			player_bullets.remove_at(i)


func _bottle_hits_npc(b: Dictionary) -> bool:
	for n in npcs.list:
		if absf(b["pos"].y - n["pos"].y) <= DEPTH - 2.0 and absf(b["pos"].x - n["pos"].x) < 9.0 and npcs.hurt(self, n, b["damage"], "enemies", signf(b["vel"].x)):
			return true
	return false


## The shockwave ends at a friend that it hurts, or that attacks stop at.
func _wave_stops(w: Dictionary) -> bool:
	if not npcs.friendly_fire and not npcs.stops_shots:
		return false
	for n in npcs.list:
		if absf(n["pos"].x - w["pos"].x) < 12.0 and absf(n["pos"].y - w["pos"].y) <= DEPTH + 3.0:
			if npcs.friendly_fire:
				npcs.hurt(self, n, int(BrawlerBlocks.move("shockwave")["damage"]), "player", signf(w["vel"].x))
				return n["max_health"] > 0
			return true
	return false


func _move_pickups() -> void:
	if not walk_back:
		pickups = pickups.filter(func(item): return item["pos"].x > distance - 20.0)  # left behind for good
	for i in range(pickups.size() - 1, -1, -1):
		var item: Dictionary = pickups[i]
		if _reaches(item["pos"]) and _can_take(item["kind"]):
			pickups.remove_at(i)
			_collect(item["kind"], item["pos"])


func _has_reached(spot: Dictionary) -> bool:
	if from_end:
		# Only those the player passes, whichever way.
		return (_was_x - spot["x"]) * (player_pos.x - spot["x"]) <= 0.0
	return player_pos.x >= spot["x"]


func item_pos(piece: Dictionary) -> Vector2:
	return Vector2(piece["x"], piece["y"])


func _reaches(pos: Vector2) -> bool:
	return player_z <= 0.0 and not player_state in ["fall", "lie"] and absf(pos.x - player_pos.x) < 13.0 and absf(pos.y - player_pos.y) < 10.0


func _default_spot() -> Vector2:
	return player_pos + Vector2(player_facing * 40.0, 0)


func _drop_powerup(kind: String, pos: Vector2) -> void:
	if pickups.size() < MAX_PICKUPS and (kind in BrawlerBlocks.ITEMS or item_types.has(kind)):
		# Always where the player can get it.
		pickups.append({"kind": kind, "pos": pos.clamp(Vector2(distance + 14, BrawlerFormat.FLOOR_TOP + 2), Vector2(distance + SCREEN.x - 14, BrawlerFormat.FLOOR_BOTTOM - 2))})


func _apply_powerup(kind: String) -> void:
	match kind:
		"snack": _add_health(BrawlerBlocks.SNACK_HEALTH)
		"meal": _add_health(player_max_health)
		"life":
			player_lives = mini(player_lives + 1, 99)
			_event(&"lives_changed", {"lives": player_lives})
		"power": power = POWER_TICKS
		"pipe": pipe = PIPE_SWINGS
	_event(&"message", {"text": BrawlerBlocks.value_label(kind).to_upper()})


func _add_health(amount: int) -> void:
	if player_health <= 0:
		return  # already going down
	player_health = clampi(player_health + amount, 0, player_max_health)
	if player_health == 0:
		_end_streak()
		_knock_player_down(-player_facing)


# --- Blocks that work differently here --------------------------------------------------

func _queries() -> Dictionary:
	var out := super._queries()
	out.merge({
		"move_is": func(p, ctx): return ctx.get("move", "") == p["move"],
		"hits_at_least": func(p, ctx): return int(ctx.get("hits", 0)) >= int(p["hits"]),
		"segment_is": func(p, ctx): return ctx.get("segment", "") == p["segment"],
		"prop_is": func(p, ctx): return ctx.get("prop", "") == p["prop"],
		"health_at_most": func(p, _ctx): return player_health * 100 <= player_max_health * int(p["percent"]),
	})
	return out


func _actions() -> Dictionary:
	var out := super._actions()
	out["set_walk_back"] = func(p, _ctx): walk_back = p["walk"] == "on"
	out["add_health"] = func(p, _ctx): _add_health(int(p["amount"]))
	out["spawn_enemy"] = func(p, _ctx):
		for i in mini(int(p["count"]), MAX_ENEMIES - _to_come.size()):
			_to_come.append({"tick": tick + i * 20, "type": String(p["type"]), "wave": "", "side": String(p["from"])})
	return out
