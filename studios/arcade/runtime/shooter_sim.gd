class_name ShooterSim
extends RefCounted
## Fixed-timestep space-shooter simulation. Pure logic: no nodes, no drawing,
## no input reading. The runtime feeds it controls each tick and forwards the
## events it produces to the presentation layer.
##
## Coordinates are field pixels (240 x 320, y grows downward). Enemies are
## placed along the level by "at" (distance from the start, in pixels). An
## enemy enters at the top of the screen when the scroll reaches it.
##
## A side-scroller runs exactly the same way in here. Only the screen and the
## controls are turned (see [ScrollFrame]), so "up" always means forwards.

const TICK_RATE := 60
## How long a ship can still fly into an open exit once the level is beaten.
const FINISH_TICKS := 8 * TICK_RATE
## A locked exit says at most this often what it needs.
const REFUSE_TICKS := 90
const DT := 1.0 / TICK_RATE
const PLAYER_RADIUS := 4.0
## Half the size of the ship's box against terrain blocks.
const PLAYER_HALF := 3.5
const PLAYER_BULLET_SPEED := 260.0
const ENEMY_BULLET_SPEED := 110.0
const INVULNERABLE_TICKS := 90
const MAX_ENEMIES := 200
const MAX_BULLETS := 400
const MAX_PICKUPS := 32
## How far above the screen enemies come in. Taller own enemy types start higher.
const DEFAULT_MARGIN := 8.0
const PICKUP_SPEED := 35.0
const PICKUP_RADIUS := 9.0
const SHIELD_GRACE_TICKS := 60
## How far up a column must be free for the ship to restart there after a crush.
const RESTART_CLEAR_ROWS := 4
## How close the ship comes to an NPC to meet it, measured from its hull.
const MEET_REACH := 22.0
## Enemy paths that may leave the screen sideways (others stay inside).
const FREE_PATHS := ["swoop_left", "swoop_right", "loop"]

var definition: Dictionary
## The game's enemy and block types, built-in and its own.
var enemy_types: Dictionary = ShooterBlocks.ENEMY_TYPES
var block_types: Dictionary = ShooterBlocks.BLOCK_TYPES
## How far above the screen the tallest enemy type starts.
var _max_margin := DEFAULT_MARGIN
var interpreter: BlockInterpreter
var rng := RandomNumberGenerator.new()

var tick := 0
var distance := 0.0
var level_length := 1600.0
var scroll_speed := 30.0
var field := Vector2(240, 320)

var player_pos := Vector2.ZERO
var player_speed := 100.0
## Seconds the ship needs to drift to a stop from full speed. 0: it stops at once.
var player_drift := 0.0
## Speed and direction of a ship that drifts.
var player_velocity := Vector2.ZERO
## True while the player steers the ship.
var player_moving := false
## Where the ship points and shoots. Always ahead in a scrolling game.
var aim := Vector2.UP
var player_lives := 3
var player_invulnerable := 0
var fire_cooldown := 8
var _fire_timer := 0
## Current ship weapon (ShooterBlocks.WEAPONS). Falls back to the start weapon when hit.
var weapon := "single"
var start_weapon := "single"
## A shield takes the next hit instead of a life.
var shield := false

var score := 0
var multiplier := 1.0
## "" while playing, then "win" or "lose".
var outcome := ""
var level_complete_sent := false
## What the player brings from the level before (see [method carry_over]). Set
## before [method setup]; empty in the first level. What is missing in it is as at the start.
var carried := {}
## The game's own items (GameItems.catalog), and how many the player has: id -> count.
var item_types := {}
var items := {}
## Items with a use are kept for the bag. Otherwise they work right away.
var inventory := false
## Own items lying around in the level: {id, item, x, at or y}
var placed: Array[Dictionary] = []
## Ids of placed items that were taken and exits that were opened, in any earlier
## visit to this level. The runtime keeps both lists for the whole game.
var taken := []
var unlocked := []
## Places in the level where a story text starts: {id, story, x, at or y, again}.
## [member heard] are the ids of those that already did, kept by the runtime too.
var spots: Array[Dictionary] = []
var heard := []
var _refused_tick := -REFUSE_TICKS
## The level's NPCs, and those who follow the player.
var npcs := SimNpcs.new()
## The ways to other levels: {id, name, x, at, look, top, to, open, needs, keeps}
var exits: Array[Dictionary] = []
## The level that the exit the player took leads to, or "".
var exit_to := ""
## Ids of the story switches that are on -> true. The runtime keeps them for the
## whole game (see [GameSwitches]).
var switches := {}
## "Player moves on from the level" was sent.
var _moved_on := false
## Ticks until the beaten level ends, or -1 before that.
var finish_ticks := -1
## True if the player beat this level before.
var beaten := false
## False when another level follows, so winning this one does not end the game.
var last_level := true

## {type, pos: Vector2, hp, age, base_x, fire_timer, radius, margin, wave, path, speed,
##  id, seen (ticks on screen), healed,
##  terrain, waiting, wait_tick, fire, fire_every, heading, turned, hold, spin, max_hp, boss, phase, arrived, hit}
var enemies: Array[Dictionary] = []
## {pos: Vector2, vel: Vector2}
var player_bullets: Array[Dictionary] = []
## {pos: Vector2, vel: Vector2}
var enemy_bullets: Array[Dictionary] = []
## Power-ups falling down the screen: {kind, pos: Vector2}
var pickups: Array[Dictionary] = []
var _next_enemy_id := 1
## Terrain blocks still standing: grid cell (column, row) -> {type, hp, hit}.
## Row 0 is the bottom of the start screen. Read-only outside the simulation.
var blocks: Dictionary = {}
## Bricks broken since their event was last sent: their screen positions.
var _broken: Array[Vector2] = []
## How far the level scrolled in this tick.
var _scrolled := 0.0
## The furthest level distance the ship itself has reached.
var ship_reach := 0.0
## Sections of blocks: section id -> level distance at which the ship has passed it.
var _section_ends: Dictionary = {}
## Sections the ship has passed (id -> true).
var _sections_passed: Dictionary = {}
## Wave id -> level distance the wave waits for (only waves that wait).
var _wait_distances: Dictionary = {}
## Ticks until being crushed can cost another life.
var _crush_grace := 0
## Enemies from the definition not yet spawned, sorted by "at".
var _pending: Array = []
## Wave id -> wave settings (path, fire, speed, gap, on_cue).
var _waves: Dictionary = {}
## On-cue waves not sent yet: wave id -> their enemies.
var _cued: Dictionary = {}
## Enemies waiting for their turn because their wave has a gap: {tick, enemy}.
var _queued: Array = []
## Wave id -> first tick at which its next gapped enemy may enter.
var _wave_next_tick: Dictionary = {}
## Waves: wave id -> enemies of that wave still to resolve (spawned or not).
var _wave_left: Dictionary = {}
## Waves: wave id -> how many of its enemies escaped.
var _wave_escaped: Dictionary = {}
## Events produced during the current tick. The runtime drains these.
var events: Array[GameEvent] = []
## Errors from the rule interpreter (shown in the editor).
var rule_errors: PackedStringArray = PackedStringArray()


func setup(p_definition: Dictionary, program: Dictionary) -> void:
	definition = p_definition
	enemy_types = ShooterBlocks.enemy_catalog(definition)
	block_types = ShooterBlocks.block_catalog(definition)
	for type in enemy_types:
		_max_margin = maxf(_max_margin, _margin(type))
	rng.seed = int(definition.get("seed", 1))
	var f: Dictionary = definition["field"]
	field = Vector2(f.get("width", 240), f.get("height", 320))
	level_length = float(f.get("level_length", 1600))
	scroll_speed = float(f.get("scroll_speed", 30))
	var p: Dictionary = definition["player"]
	player_pos = Vector2(p.get("x", field.x / 2), p.get("y", field.y - 30))
	_take_place()
	player_speed = float(p.get("speed", 100))
	player_drift = ShooterBlocks.INERTIA[p.get("inertia", "none")]
	player_lives = int(p.get("lives", 3))
	fire_cooldown = maxi(2, int(p.get("fire_cooldown", 8)))
	start_weapon = String(p.get("weapon", "single"))
	weapon = start_weapon
	for b in definition.get("blocks", []):
		var cell := Vector2i(int(b["x"]), int(b["at"])) / ShooterBlocks.BLOCK_SIZE
		blocks[cell] = {"type": b["type"], "hp": int(block_types[b["type"]]["hp"]), "hit": 0}
	# The scroll always takes the ship to the level end, so nothing waits for a
	# place beyond it.
	for s in definition.get("sections", []):
		var end := ArcadeFormat.section_end(definition, s["id"])
		if end >= 0:
			_section_ends[s["id"]] = minf(end + PLAYER_HALF, level_length)
	for w in definition.get("waves", []):
		var wait := ArcadeFormat.wait_distance(definition, w)
		if wait > 0:
			_wait_distances[w["id"]] = minf(wait + (PLAYER_HALF if w.get("wait_section", "") != "" else 0.0), level_length)
	_pending = definition["enemies"].duplicate(true)
	_pending.sort_custom(func(a, b): return float(a.get("at", 0)) < float(b.get("at", 0)))
	for w in definition.get("waves", []):
		_waves[w["id"]] = w
		_wave_left[w["id"]] = 0
		_wave_escaped[w["id"]] = 0
		if w.get("on_cue", false):
			_cued[w["id"]] = []
	for e in _pending:
		if _wave_left.has(e.get("wave", "")):
			_wave_left[e["wave"]] += 1
	for i in range(_pending.size() - 1, -1, -1):
		var wave_id: String = _pending[i].get("wave", "")
		if _cued.has(wave_id):
			_cued[wave_id].push_front(_pending[i])
			_pending.remove_at(i)
	interpreter = BlockInterpreter.new(program, _queries(), _actions())
	interpreter.runtime_error.connect(func(msg): rule_errors.append(msg))
	for e in definition.get("exits", []):
		exits.append(e.merged({"top": LevelExits.is_top(e), "open": e["open"] or e["id"] in unlocked}, true))
	item_types = GameItems.catalog(definition)
	inventory = GameItems.has_inventory(definition)
	placed.assign(definition.get("placed_items", []).filter(func(p): return not p["id"] in taken and GameSwitches.is_here(p, switches)))
	spots.assign(definition.get("story_spots", []).filter(func(s): return not s["id"] in heard and GameSwitches.is_here(s, switches)))
	for id in item_types:
		if item_types[id]["start"] > 0:
			items[id] = mini(int(item_types[id]["start"]), int(item_types[id]["max"]))
	npcs.setup(self, carried.get("friends", []))
	if carried.is_empty():
		_dispatch(ShooterBlocks.EVENT_GAME_START, {})
	else:
		score = carried.get("score", 0)
		multiplier = carried.get("multiplier", multiplier)
		player_lives = carried.get("lives", player_lives)
		weapon = carried.get("weapon", weapon)
		shield = carried.get("shield", shield)
		interpreter.variables = carried.get("variables", {}).duplicate()
		items = carried.get("items", {}).duplicate()
		npcs.friendly_fire = carried.get("friendly_fire", false)
		npcs.stops_shots = carried.get("stops_shots", false)
	_dispatch(ShooterBlocks.EVENT_LEVEL_START, {})


## For games where a level does not always begin at the player's start.
func _take_place() -> void:
	pass


## What goes along into the next level. Health is full again there.
func carry_over() -> Dictionary:
	return {"score": score, "multiplier": multiplier, "lives": maxi(1, player_lives), "weapon": weapon, "shield": shield,
		"variables": interpreter.variables, "items": items, "friends": npcs.leave(),
		"friendly_fire": npcs.friendly_fire, "stops_shots": npcs.stops_shots}


func is_over() -> bool:
	return outcome != ""


## Advances the game by one fixed tick. [param controls]: {x: float, y: float, fire: bool}.
func step(controls: Dictionary) -> void:
	if is_over():
		return
	tick += 1
	var before := distance
	distance = minf(distance + scroll_speed * DT, level_length)
	_scrolled = distance - before
	_move_player(controls)
	ship_reach = maxf(ship_reach, distance + field.y - player_pos.y)
	_report_passed_sections()
	_release_waiting()
	_spawn_due_enemies()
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
	if not level_complete_sent and distance >= level_length and _pending.is_empty() and _queued.is_empty() and enemies.is_empty():
		level_complete_sent = true
		_dispatch(ShooterBlocks.EVENT_LEVEL_COMPLETE, {})
	if level_complete_sent and not is_over():
		_finish()
	if not is_over() and player_lives <= 0:
		_end("lose")


func results() -> Dictionary:
	return {"score": score, "outcome": outcome, "ticks": tick}


# --- Exits --------------------------------------------------------------------

## Where an exit is on the field: its middle, or where a fighter walks into it.
## Those on the last screen of a level stay in sight until it is over.
func exit_pos(exit: Dictionary) -> Vector2:
	return _on_field(exit)


func _on_field(thing: Dictionary) -> Vector2:
	return Vector2(thing["x"], minf(distance, maxf(0.0, level_length - field.y)) + field.y - thing["at"])


## Ends the beaten level, on every tick until it is over. With an open exit in
## sight, the player first gets some time to take it instead of the way on.
func _finish() -> void:
	if finish_ticks < 0:
		finish_ticks = FINISH_TICKS if sees_open_exit() or _sees_items() or npcs.is_anyone_waiting(self) else 0
		if finish_ticks > 0:
			_event(&"way_choice", {})
	else:
		finish_ticks = finish_ticks - 1 if sees_open_exit() or _sees_items() or npcs.is_anyone_waiting(self) else 0
	if finish_ticks == 0:
		_end("win")


## The rule "Level complete: Win the game" is in every new game. It leaves the
## end to [method _finish], so that an exit or an item can still be taken.
func _win_by_rule() -> void:
	if exits.is_empty() and not _sees_items() and not npcs.is_anyone_waiting(self) and not can_turn_back() or not level_complete_sent:
		_end("win")


## True if the player may walk back from here, so that a beaten level waits for them.
func can_turn_back() -> bool:
	return false


func sees_open_exit() -> bool:
	return exits.any(func(e): return is_free(e) and _in_sight(exit_pos(e)))


## An own item, such as a key the last enemy dropped, that the player can still get.
func _sees_items() -> bool:
	return placed.any(func(p): return _can_take(p["item"]) and _in_sight(item_pos(p))) \
		or pickups.any(func(p): return item_types.has(p["kind"]) and _can_take(p["kind"]) and _in_sight(p["pos"]))


func _in_sight(pos: Vector2) -> bool:
	return pos.y >= 0 and pos.y <= field.y


## True for an exit that is open, or that the player has the item for.
func is_free(exit: Dictionary) -> bool:
	return exit["open"] or items.get(exit.get("needs", ""), 0) > 0


## True when nothing keeps the player from using this exit.
func can_leave(exit: Dictionary) -> bool:
	return is_free(exit)


func _at_exit(exit: Dictionary, _controls: Dictionary) -> bool:
	return player_pos.distance_to(exit_pos(exit)) <= LevelExits.SHIP_REACH


func _look_for_exits(controls: Dictionary) -> void:
	for exit in exits:
		if is_over() or player_lives <= 0:
			return
		if can_leave(exit) and _at_exit(exit, controls):
			if not exit["open"]:
				_unlock(exit)
			exit_to = exit["to"]
			_dispatch(ShooterBlocks.EVENT_EXIT_TAKEN, {"exit": exit["id"], "pos": exit_pos(exit)})
			_end("win")


		elif not is_free(exit) and exit.get("needs", "") != "" and _touches(exit, controls) and tick - _refused_tick >= REFUSE_TICKS:
			_refused_tick = tick
			_event(&"message", {"text": "NEEDS %s" % String(item_types[exit["needs"]]["name"]).to_upper()})


func _touches(exit: Dictionary, controls: Dictionary) -> bool:
	return _at_exit(exit, controls)


## Opens an exit with the item it needs, for the whole game.
func _unlock(exit: Dictionary) -> void:
	if not exit.get("keeps", false):
		_lose_item(exit["needs"], 1)
	_open_exit(exit["id"])


## Opens an exit for the whole game. It stays open when the player comes back,
## because what opened it (an item, a quest) may not happen a second time.
func _open_exit(id: String) -> void:
	for exit in exits:
		if exit["id"] == id and not exit["open"]:
			exit["open"] = true
			unlocked.append(id)
			_event(&"exit_opened", {"exit": id, "pos": exit_pos(exit)})


# --- Own items ----------------------------------------------------------------

## Where a placed item is on the field.
func item_pos(piece: Dictionary) -> Vector2:
	return _on_field(piece)


func _reaches(pos: Vector2) -> bool:
	return player_lives > 0 and pos.distance_to(player_pos) <= PICKUP_RADIUS


## Picks up placed items the player touches. They are gone for the whole game.
func _look_for_items() -> void:
	for i in range(placed.size() - 1, -1, -1):
		var piece: Dictionary = placed[i]
		if _reaches(item_pos(piece)) and _can_take(piece["item"]):
			placed.remove_at(i)
			taken.append(piece["id"])
			_collect(piece["item"], item_pos(piece))


func _works_at_once(id: String) -> bool:
	return not inventory and not item_types[id]["use"] in GameItems.USES


## False for an own item the player cannot carry any more of. It stays where it is.
func _can_take(kind: String) -> bool:
	return not item_types.has(kind) or _works_at_once(kind) or items.get(kind, 0) < int(item_types[kind]["max"])


## The player gets something that lay around: a power-up or an own item.
func _collect(kind: String, pos: Vector2) -> void:
	if not item_types.has(kind):
		_apply_powerup(kind)
		_dispatch(ShooterBlocks.EVENT_POWERUP_COLLECTED, {"powerup": kind, "pos": pos})
		return
	if not _works_at_once(kind):
		_get_item(kind, 1)
	_dispatch(ShooterBlocks.EVENT_ITEM_TAKEN, {"item": kind, "pos": pos})
	if _works_at_once(kind):
		_have_effect(kind)


func _get_item(id: String, count: int) -> void:
	items[id] = mini(items.get(id, 0) + count, int(item_types[id]["max"]))
	_event(&"message", {"text": String(item_types[id]["name"]).to_upper()})


func _lose_item(id: String, count: int) -> void:
	items[id] = maxi(0, items.get(id, 0) - count)


## The player uses an item from the bag. That uses it up.
func use_item(id: String) -> void:
	if is_over() or items.get(id, 0) <= 0 or item_types[id]["use"] == "":
		return
	_lose_item(id, 1)
	_have_effect(id)


func _have_effect(id: String) -> void:
	if not item_types[id]["use"] in GameItems.USES:
		_apply_powerup(item_types[id]["use"])
	_dispatch(ShooterBlocks.EVENT_ITEM_USED, {"item": id, "pos": player_pos})


## "Give own item". One that works at once does so [param count] times.
func _give_item(id: String, count: int) -> void:
	if not _works_at_once(id):
		_get_item(id, count)
		return
	for i in count:
		_have_effect(id)


## Something an NPC gives: an own item, or one of the genre that works at once.
func _collect_reward(kind: String) -> void:
	if item_types.has(kind):
		_give_item(kind, 1)
	else:
		_apply_powerup(kind)


# --- NPCs ---------------------------------------------------------------------
# What SimNpcs asks: how NPCs move and how close the player has to come.

func sees_npc(n: Dictionary) -> bool:
	return _in_sight(n["pos"])


## True while the player is next to an NPC.
func is_beside(n: Dictionary) -> bool:
	return player_lives > 0 and player_pos.distance_to(n["pos"]) <= n["radius"] + MEET_REACH


func can_talk() -> bool:
	return true


## Where the first, second, ... of those who follow flies: beside the ship.
func npc_place(index: int) -> Vector2:
	var row := index / 2
	return (player_pos + Vector2((18 + row * 14) * (-1 if index % 2 == 0 else 1), 10 + row * 12)).clamp(Vector2(8, 8), field - Vector2(8, 8))


func npc_follows(n: Dictionary, index: int) -> void:
	n["pos"] = n["pos"].move_toward(npc_place(index), player_speed * 1.15 * DT)


## [param by]: how far from its place it is now.
func npc_paces(n: Dictionary, by: float) -> Vector2:
	var at := item_pos(n["piece"])
	return Vector2(clampf(at.x + by, 8, field.x - 8), at.y)


## A place on the map that is at this point of the field now.
func npc_piece(pos: Vector2) -> Dictionary:
	return {"x": pos.x, "at": minf(distance, maxf(0.0, level_length - field.y)) + field.y - pos.y}


## Where the one is that an enemy goes after: the player, or a hunted NPC.
func _goal(e: Dictionary) -> Vector2:
	var npc := npcs.target_of(e)
	return player_pos if npc.is_empty() else npc["pos"]


## Shots and enemies against NPCs.
func _collide_npcs() -> void:
	for n in npcs.list.duplicate():
		if is_over() or not sees_npc(n):
			continue
		if npcs.friendly_fire and n["max_health"] > 0 or npcs.stops_shots:
			for i in range(player_bullets.size() - 1, -1, -1):
				var at: Vector2 = player_bullets[i]["pos"]
				if at.distance_to(n["pos"]) <= n["radius"] + 1.0:
					player_bullets.remove_at(i)
					if not npcs.friendly_fire or not npcs.hurt(self, n, 1, "player"):
						_event(&"block_hit", {"pos": at})
		if n["max_health"] == 0:
			continue
		for i in range(enemy_bullets.size() - 1, -1, -1):
			if npcs.can_be_hurt(n) and enemy_bullets[i]["pos"].distance_to(n["pos"]) <= n["radius"]:
				enemy_bullets.remove_at(i)
				npcs.hurt(self, n, 1, "enemies")
		for e in enemies.duplicate():
			if not npcs.can_be_hurt(n):
				break
			if e["hp"] <= 0 or e["pos"].distance_to(n["pos"]) > e["radius"] + n["radius"] * 0.7 or not enemies.has(e):
				continue
			if not e["boss"]:  # rammed, like with the ship
				enemies.erase(e)
				_event(&"explosion", {"pos": e["pos"], "size": e["radius"], "enemy_type": e["type"], "boss": false})
				_resolve_wave(e, false)
			npcs.hurt(self, n, 1, "enemies")


# --- Story --------------------------------------------------------------------

## Starts the story texts whose place the player has reached.
func _look_for_spots() -> void:
	for i in range(spots.size() - 1, -1, -1):
		var spot: Dictionary = spots[i]
		if player_lives > 0 and _has_reached(spot):
			spots.remove_at(i)
			if not spot["again"]:
				heard.append(spot["id"])
			_event(&"story", {"story": spot["story"]})


func _has_reached(spot: Dictionary) -> bool:
	return ship_reach >= spot["at"]


## The runtime calls this when a text was clicked away or has gone by.
func story_ended(id: String) -> void:
	if not is_over():
		_dispatch(ShooterBlocks.EVENT_STORY_ENDED, {"story": id})


## The same for a cutscene.
func cutscene_ended(id: String) -> void:
	if not is_over():
		_dispatch(ShooterBlocks.EVENT_CUTSCENE_ENDED, {"cutscene": id})


# --- Simulation ---------------------------------------------------------------

func _move_player(controls: Dictionary) -> void:
	var dir := Vector2(float(controls.get("x", 0.0)), float(controls.get("y", 0.0)))
	if dir.length() > 1.0:
		dir = dir.normalized()
	player_moving = dir != Vector2.ZERO
	var from := player_pos
	var wanted := _player_motion(dir)
	var target := player_pos + wanted
	target.x = clampf(target.x, 6, field.x - 6)
	target.y = clampf(target.y, 20, field.y - 6)
	if player_invulnerable > 0:
		player_invulnerable -= 1
	if _crush_grace > 0:
		_crush_grace -= 1
	if blocks.is_empty():
		player_pos = target
	else:
		_move_player_past_blocks(target - player_pos)
	_stop_drift(wanted, player_pos - from)
	_shoot(controls.get("fire", false))


## How far the ship wants to move in this tick. With inertia it picks up speed
## quickly and keeps drifting for a while when the player lets go.
func _player_motion(dir: Vector2) -> Vector2:
	if player_drift <= 0.0:
		return dir * player_speed * DT
	var change := player_speed * DT / player_drift
	player_velocity = player_velocity.move_toward(dir * player_speed, change if dir == Vector2.ZERO else change * 2.0)
	return player_velocity * DT


## A drifting ship loses its speed against walls and the edge of the screen.
func _stop_drift(wanted: Vector2, moved: Vector2) -> void:
	for axis in 2:
		if absf(wanted[axis] - moved[axis]) > 0.001:
			player_velocity[axis] = 0.0


func _shoot(wanted: bool) -> void:
	if _fire_timer > 0:
		_fire_timer -= 1
	if wanted and _fire_timer == 0 and player_bullets.size() < MAX_BULLETS:
		_fire_player_weapon()
		_fire_timer = maxi(2, fire_cooldown / 2) if weapon == "rapid" else fire_cooldown
		_event(&"player_fired", {"pos": player_pos, "weapon": weapon})


## Blocks push the ship down as they scroll and stop it from flying into them.
func _move_player_past_blocks(motion: Vector2) -> void:
	var push := _push_down(player_pos, PLAYER_HALF)
	if push["pos"].y > field.y - 6 + 0.01:
		_crush_player()
		return
	var move := _slide(push["pos"], PLAYER_HALF, motion)
	player_pos = move["pos"]
	if (push["hurts"] or move["hurts"]) and player_invulnerable == 0:
		_hit_player()


## The ship is caught between a block and the bottom of the screen. A shield
## does not help. The ship restarts at the nearest open spot.
func _crush_player() -> void:
	if _crush_grace == 0:
		shield = false
		_hit_player()
		_crush_grace = INVULNERABLE_TICKS
	player_pos = _restart_spot()


## Nearest free square on screen, preferably one with open space above it.
func _restart_spot() -> Vector2:
	var size := ShooterBlocks.BLOCK_SIZE
	for clear_rows in [RESTART_CLEAR_ROWS, 0]:
		var best := Vector2.INF
		for row in range(floori(distance / size), ceili((distance + field.y) / size)):
			for col in int(field.x) / size:
				var spot := Vector2((col + 0.5) * size, _block_top(row) + size / 2.0)
				if spot.y < 20 or spot.y > field.y - 6 or spot.distance_to(player_pos) >= best.distance_to(player_pos):
					continue
				if range(clear_rows + 1).all(func(k): return not blocks.has(Vector2i(col, row + k))):
					best = spot
		if best.is_finite():
			return best
	return player_pos.min(Vector2(field.x - 6, field.y - 6))


func _fire_player_weapon() -> void:
	var muzzle := player_pos + aim * 6.0
	var up := aim * PLAYER_BULLET_SPEED
	var side := aim.orthogonal() * 3.0
	match weapon:
		"double":
			player_bullets.append({"pos": muzzle + side, "vel": up})
			player_bullets.append({"pos": muzzle - side, "vel": up})
		"spread":
			for angle in [-0.22, 0.0, 0.22]:
				player_bullets.append({"pos": muzzle, "vel": up.rotated(angle)})
		_:
			player_bullets.append({"pos": muzzle, "vel": up})


func _spawn_due_enemies() -> void:
	while not _pending.is_empty():
		var wave_id: String = _pending[0].get("wave", "")
		var waits := _wave_waits(wave_id)
		# Waiting enemies sit at their exact place on the map, so they are
		# added just before that place scrolls into view (and move with this
		# tick's scroll right after).
		if float(_pending[0].get("at", 0)) > distance + field.y + (_max_margin + 8.0 if waits else 0.0):
			break
		var e: Dictionary = _pending.pop_front()
		if waits:
			_spawn(String(e["type"]), float(e.get("x", field.x / 2)), field.y - (float(e.get("at", 0)) - distance) - _scrolled, wave_id, true)
			continue
		if _wave_gap_ticks(wave_id) > 0:
			_queue_gapped(e, wave_id)
			continue
		var screen_y := field.y - (float(e.get("at", 0)) - distance)
		_spawn(String(e["type"]), float(e.get("x", field.x / 2)), minf(screen_y, -_margin(e["type"])), wave_id)
	while not _queued.is_empty() and int(_queued[0]["tick"]) <= tick:
		var q: Dictionary = _queued.pop_front()
		_spawn(String(q["enemy"]["type"]), float(q["enemy"].get("x", field.x / 2)), -_margin(q["enemy"]["type"]), String(q["enemy"].get("wave", "")))


## Sends "Section passed" once for each section, when the whole ship is above it.
func _report_passed_sections() -> void:
	for id in _section_ends:
		if not _sections_passed.has(id) and ship_reach >= _section_ends[id] and not is_over():
			_sections_passed[id] = true
			_dispatch(ShooterBlocks.EVENT_SECTION_PASSED, {"section": id, "pos": player_pos})


## True while a wave holds its place until the ship passes its distance or section.
func _wave_waits(wave_id: String) -> bool:
	return ship_reach < float(_wait_distances.get(wave_id, 0.0))


## Lets waiting enemies go once the ship has passed their wave's distance, one
## by one if the wave has a gap.
func _release_waiting() -> void:
	for e in enemies:
		if not e["waiting"]:
			continue
		if e["wait_tick"] < 0 and not _wave_waits(e["wave"]):
			e["wait_tick"] = maxi(tick, int(_wave_next_tick.get(e["wave"], 0)))
			_wave_next_tick[e["wave"]] = e["wait_tick"] + _wave_gap_ticks(e["wave"])
		if e["wait_tick"] >= 0 and tick >= e["wait_tick"]:
			e["waiting"] = false


func _wave_gap_ticks(wave_id: String) -> int:
	if not _waves.has(wave_id):
		return 0
	return int(roundf(float(_waves[wave_id].get("gap", 0.0)) * TICK_RATE))


## A wave with a gap lets its enemies in one by one, [code]gap[/code] seconds apart.
func _queue_gapped(e: Dictionary, wave_id: String) -> void:
	var at_tick := maxi(tick, int(_wave_next_tick.get(wave_id, 0)))
	_wave_next_tick[wave_id] = at_tick + _wave_gap_ticks(wave_id)
	var entry := {"tick": at_tick, "enemy": e}
	var i := _queued.size()
	while i > 0 and int(_queued[i - 1]["tick"]) > at_tick:
		i -= 1
	_queued.insert(i, entry)


## Sends an on-cue wave in at the top of the screen, keeping its formation.
## Each wave can be sent once.
func _send_wave(wave_id: String) -> void:
	if not _cued.has(wave_id):
		return
	var members: Array = _cued[wave_id]
	_cued.erase(wave_id)
	if members.is_empty():
		return
	var first_at := float(members[0].get("at", 0))
	for e in members:
		if _wave_gap_ticks(wave_id) > 0:
			_queue_gapped(e, wave_id)
		else:
			_spawn(String(e["type"]), float(e.get("x", field.x / 2)), -_margin(e["type"]) - (float(e.get("at", 0)) - first_at), wave_id)
	_spawn_due_enemies()


func _margin(type: String) -> float:
	return maxf(DEFAULT_MARGIN, float(enemy_types.get(type, {}).get("length", 0)) / 2.0)


func _spawn(type: String, x: float, y: float = -DEFAULT_MARGIN, wave: String = "", waiting := false) -> void:
	if enemies.size() >= MAX_ENEMIES or not enemy_types.has(type):
		return
	var spec: Dictionary = enemy_types[type]
	var settings: Dictionary = _waves.get(wave, {})
	var path: String = settings.get("path", "default")
	if path == "default":
		path = spec["move"]
	var e := {
		"type": type, "pos": Vector2(x, y), "hp": int(spec["hp"]), "age": 0,
		"base_x": x, "fire_timer": int(spec["fire_every"]) / 2 + rng.randi_range(0, 30),
		"radius": float(spec["radius"]), "margin": _margin(type), "wave": wave,
		"path": path, "speed": float(spec["speed"]) * float(settings.get("speed", 100)) / 100.0,
		"fire": "none", "fire_every": 0, "heading": PI / 2, "turned": 0.0, "hold": 0, "spin": 0.0, "spin_x": 0.0,
		"shot_speed": ENEMY_BULLET_SPEED * float(settings.get("shot_speed", 100)) / 100.0,
		"id": _next_enemy_id, "seen": 0, "healed": false,
		"max_hp": int(spec["hp"]), "boss": spec.get("boss", false), "phase": 1, "arrived": false, "hit": 0,
		"terrain": "pass" if spec.get("boss", false) else String(settings.get("terrain", "blocked")),
		"waiting": waiting, "wait_tick": -1,
	}
	_set_attack(e, settings.get("fire", "default"))
	_next_enemy_id += 1
	enemies.append(e)


## Sets an enemy's shot pattern and how often it fires.
func _set_attack(e: Dictionary, fire: String) -> void:
	var fire_every := int(enemy_types[e["type"]]["fire_every"])
	if fire == "default":
		fire = "aimed" if fire_every > 0 else "none"
	elif fire != "none" and fire_every == 0:
		fire_every = 90
	if fire == "spiral":
		fire_every = maxi(8, fire_every / 5)
	e["fire"] = fire
	e["fire_every"] = fire_every


func _move_enemies() -> void:
	var i := enemies.size() - 1
	while i >= 0:
		var e: Dictionary = enemies[i]
		if e["hit"] > 0:
			e["hit"] -= 1
		if e["waiting"]:
			e["pos"].y += _scrolled
		else:
			e["age"] += 1
			_move_enemy(e)
		if not e["arrived"] and e["pos"].y > 0:
			e["arrived"] = true
			if e["boss"]:
				_dispatch(ShooterBlocks.EVENT_BOSS_ARRIVES, {"wave": e["wave"], "pos": e["pos"], "enemy_id": e["id"]})
		var free: bool = e["path"] in FREE_PATHS
		if not e["waiting"] and e["pos"].y > 0:
			_enemy_shoots(e)
		var edge: float = e["margin"] + 4.0
		var out: bool = e["pos"].y > field.y + edge or (free and (e["pos"].x < -edge or e["pos"].x > field.x + edge \
			or (e["arrived"] and e["pos"].y < -edge - 12.0)))
		if out:
			enemies.remove_at(i)
			_dispatch(ShooterBlocks.EVENT_ENEMY_ESCAPED, {"enemy_type": e["type"], "wave": e["wave"]})
			_resolve_wave(e, true)
		i -= 1


## Counts down to an enemy's next shot and fires it.
func _enemy_shoots(e: Dictionary) -> void:
	if e["fire"] == "none":
		return
	e["fire_timer"] -= 1
	if e["fire_timer"] > 0:
		return
	e["fire_timer"] = e["fire_every"]
	if e["fire"] == "spiral":
		e["spin"] += 0.45
		_fire_pattern("spiral", e["pos"], e["shot_speed"], e["spin"])
	else:
		_fire_pattern(e["fire"], e["pos"], e["shot_speed"], 0.0, _goal(e))


## Moves one enemy for one tick. Blocks stop it unless its wave flies through
## them. Once the scroll has stopped at the level end nothing is stopped any
## more, so no enemy can stay out of reach behind a block forever.
func _move_enemy(e: Dictionary) -> void:
	var stopped: bool = not blocks.is_empty() and e["terrain"] == "blocked" and distance < level_length
	var half: float = e["radius"] * 0.6
	if stopped:
		var push := _push_down(e["pos"], half)
		if push["pos"].y - e["pos"].y > _scrolled + 0.1:
			stopped = false  # placed inside a block: fly out of it first
		else:
			e["pos"] = push["pos"]
	var from: Vector2 = e["pos"]
	_move_on_path(e)
	if not e["path"] in FREE_PATHS:
		e["pos"].x = clampf(e["pos"].x, 4, field.x - 4)
	if stopped:
		e["pos"] = _slide(from, half, e["pos"] - from)["pos"]


## Moves one enemy along its path for one tick.
func _move_on_path(e: Dictionary) -> void:
	var speed: float = e["speed"]
	match e["path"]:
		"zigzag":
			e["pos"].y += speed * DT
			e["pos"].x = e["base_x"] + sin(e["age"] * 0.05) * 40.0
		"dive":
			e["pos"].y += speed * DT
			e["pos"].x = move_toward(e["pos"].x, _goal(e).x, 30.0 * speed / 70.0 * DT)
		"swoop_left", "swoop_right":
			# Come down to the upper third, then curve off to one side.
			if e["pos"].y > field.y * 0.3:
				var target := PI if e["path"] == "swoop_left" else 0.0
				e["heading"] = move_toward(e["heading"], target, 1.6 * DT)
			e["pos"] += Vector2.from_angle(e["heading"]) * speed * DT
		"loop":
			# Come down, fly one full circle, then carry on down. Once the
			# circle has begun it is finished, even where it rises above
			# the line it started on.
			if e["hold"] == 0 and e["pos"].y > field.y * 0.35:
				e["hold"] = 1
			if e["hold"] == 1 and e["turned"] < TAU:
				var turn := 2.4 * DT
				e["heading"] += turn
				e["turned"] += turn
			e["pos"] += Vector2.from_angle(e["heading"]) * speed * DT
		"hover":
			# Come down, hold still for three seconds, then leave.
			if e["hold"] == 0 and e["pos"].y >= field.y * 0.28:
				e["hold"] = 1
			if e["hold"] > 0 and e["hold"] <= 3 * TICK_RATE:
				e["hold"] += 1
			else:
				e["pos"].y += speed * DT
		"strafe":
			# Come down to the top fifth, then sway from side to side until destroyed.
			var top := field.y * 0.2
			if e["hold"] == 0:
				e["pos"].y += speed * DT
				if e["pos"].y >= top:
					e["hold"] = 1
					e["spin_x"] = asin(clampf((e["pos"].x - field.x / 2) / (field.x / 2 - 30.0), -1.0, 1.0))
			else:
				e["spin_x"] += speed / 30.0 * 0.9 * DT
				e["pos"].x = field.x / 2 + sin(e["spin_x"]) * (field.x / 2 - 30.0)
				e["pos"].y = top + sin(e["spin_x"] * 2.0) * 8.0
		_:
			e["pos"].y += speed * DT


## Fires an enemy shot pattern from [param origin], at the player if there is no
## other [param goal].
func _fire_pattern(pattern: String, origin: Vector2, speed: float, spin: float = 0.0, goal := Vector2.INF) -> void:
	var aim := ((goal if goal.is_finite() else player_pos) - origin).angle()
	var angles: Array = []
	match pattern:
		"down": angles = [PI / 2]
		"spread3": angles = [aim - 0.26, aim, aim + 0.26]
		"spread5": angles = [aim - 0.5, aim - 0.25, aim, aim + 0.25, aim + 0.5]
		"ring8", "ring16":
			var n := 8 if pattern == "ring8" else 16
			for k in n:
				angles.append(aim + TAU * k / n)
		"spiral": angles = [spin, spin + PI]
		_: angles = [aim]
	if enemy_bullets.size() < MAX_BULLETS:
		_event(&"enemy_fired", {"pos": origin, "pattern": pattern})
	for a in angles:
		if enemy_bullets.size() >= MAX_BULLETS:
			return
		# Shots fired from inside a block (by an enemy flying through) leave it first.
		enemy_bullets.append({"pos": origin, "vel": Vector2.from_angle(a) * speed, "inside": blocks.has(_cell_at(origin))})


func _move_bullets() -> void:
	var bounds := Rect2(Vector2(-8, -8), field + Vector2(16, 16))
	var i := player_bullets.size() - 1
	while i >= 0:
		var pb: Dictionary = player_bullets[i]
		pb["pos"] += pb["vel"] * DT
		if not bounds.has_point(pb["pos"]):
			player_bullets.remove_at(i)
		elif blocks.has(_cell_at(pb["pos"])):
			_event(&"block_hit", {"pos": pb["pos"]})
			_damage_block(_cell_at(pb["pos"]), 1)
			player_bullets.remove_at(i)
		i -= 1
	i = enemy_bullets.size() - 1
	while i >= 0:
		var b: Dictionary = enemy_bullets[i]
		b["pos"] += b["vel"] * DT
		if not bounds.has_point(b["pos"]):
			enemy_bullets.remove_at(i)
		elif not blocks.has(_cell_at(b["pos"])):
			b["inside"] = false
		elif not b["inside"]:
			enemy_bullets.remove_at(i)
		i -= 1


# --- Terrain blocks -------------------------------------------------------------

## Grid cell under a screen position.
func _cell_at(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x / ShooterBlocks.BLOCK_SIZE), floori((distance + field.y - pos.y) / ShooterBlocks.BLOCK_SIZE))


## Screen y of the upper edge of a grid row.
func _block_top(row: int) -> float:
	return distance + field.y - (row + 1) * ShooterBlocks.BLOCK_SIZE


## Cells of the blocks that a square body (half its size = [param half]) overlaps.
func _blocks_under(pos: Vector2, half: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var reach := Vector2(half - 0.01, half - 0.01)  # touching is not overlapping
	var low := _cell_at(pos + Vector2(-reach.x, reach.y))
	var high := _cell_at(pos + Vector2(reach.x, -reach.y))
	for row in range(low.y, high.y + 1):
		for col in range(low.x, high.x + 1):
			if blocks.has(Vector2i(col, row)):
				out.append(Vector2i(col, row))
	return out


func _any_hurts(cells: Array[Vector2i]) -> bool:
	return cells.any(func(c): return block_types[blocks[c]["type"]]["hurts"])


## Moves a body down out of blocks that scrolled into it. Returns {pos, hurts}.
func _push_down(pos: Vector2, half: float) -> Dictionary:
	var hit := _blocks_under(pos, half)
	for c in hit:
		pos.y = maxf(pos.y, _block_top(c.y) + ShooterBlocks.BLOCK_SIZE + half)
	return {"pos": pos, "hurts": _any_hurts(hit)}


## Moves a body by [param motion], first sideways and then up or down, and
## stops each direction at the first block in the way. Returns {pos, hurts}.
func _slide(pos: Vector2, half: float, motion: Vector2) -> Dictionary:
	var size := ShooterBlocks.BLOCK_SIZE
	var hurts := false
	for axis in 2:
		var left: float = motion[axis]
		while absf(left) > 0.0001:
			var part := clampf(left, -4.0, 4.0)  # short steps cannot skip a block
			left -= part
			pos[axis] += part
			var hit := _blocks_under(pos, half)
			if hit.is_empty():
				continue
			hurts = hurts or _any_hurts(hit)
			for c in hit:
				var near := float(c.x * size) if axis == 0 else _block_top(c.y)
				pos[axis] = minf(pos[axis], near - half) if part > 0 else maxf(pos[axis], near + size + half)
			break
	return {"pos": pos, "hurts": hurts}


func _damage_block(cell: Vector2i, amount: int) -> void:
	var b: Dictionary = blocks[cell]
	if int(block_types[b["type"]]["hp"]) == 0:
		return
	b["hp"] -= amount
	b["hit"] = tick
	if b["hp"] <= 0:
		blocks.erase(cell)
		_broken.append(Vector2((cell.x + 0.5) * ShooterBlocks.BLOCK_SIZE, _block_top(cell.y) + ShooterBlocks.BLOCK_SIZE / 2.0))


## Sends "Block destroyed" for each broken brick. Kept apart from the damage, so
## a rule that breaks more bricks (a bomb) does not run inside itself.
func _report_broken_blocks() -> void:
	while not _broken.is_empty() and not is_over():
		_dispatch(ShooterBlocks.EVENT_BLOCK_DESTROYED, {"pos": _broken.pop_front()})


func _move_pickups() -> void:
	for i in range(pickups.size() - 1, -1, -1):
		var pk: Dictionary = pickups[i]
		pk["pos"].y += PICKUP_SPEED * DT
		if _reaches(pk["pos"]) and _can_take(pk["kind"]):
			pickups.remove_at(i)
			_collect(pk["kind"], pk["pos"])
		elif pk["pos"].y > field.y + 8:
			pickups.remove_at(i)


## Where things happen that a rule starts under an event without a place.
func _default_spot() -> Vector2:
	return Vector2(field.x / 2, 16)


func _drop_powerup(kind: String, pos: Vector2) -> void:
	if pickups.size() < MAX_PICKUPS and (kind in ShooterBlocks.POWERUPS or item_types.has(kind)):
		pickups.append({"kind": kind, "pos": Vector2(clampf(pos.x, 8, field.x - 8), maxf(pos.y, 16.0))})


func _apply_powerup(kind: String) -> void:
	match kind:
		"shield":
			shield = true
		"life":
			player_lives = mini(player_lives + 1, 99)
			_event(&"lives_changed", {"lives": player_lives})
		"bomb":
			enemy_bullets.clear()
			for e in enemies:
				if e["pos"].y > 0:
					_damage(e, 3)
			for cell in blocks.keys():
				if _block_top(cell.y) > -ShooterBlocks.BLOCK_SIZE and _block_top(cell.y) < field.y:
					_damage_block(cell, 3)
			_event(&"bomb", {"pos": player_pos})
		_:
			if kind in ShooterBlocks.WEAPONS:
				weapon = kind
	_event(&"message", {"text": ShooterBlocks.value_label(kind).to_upper()})


func _collide() -> void:
	if not npcs.list.is_empty():
		_collide_npcs()
	# Player bullets vs enemies.
	var bi := player_bullets.size() - 1
	while bi >= 0:
		var hit := false
		for e in enemies:
			if e["hp"] > 0 and player_bullets[bi]["pos"].distance_to(e["pos"]) <= e["radius"] + 2.0:
				_damage(e, 1)
				hit = true
				_event(&"enemy_damaged", {"pos": e["pos"], "enemy_type": e["type"]})
				break
		if hit:
			player_bullets.remove_at(bi)
		bi -= 1
	var ei := enemies.size() - 1
	while ei >= 0:
		var e: Dictionary = enemies[ei]
		if e["hp"] <= 0:
			enemies.remove_at(ei)
			_event(&"explosion", {"pos": e["pos"], "size": e["radius"], "enemy_type": e["type"], "boss": e["boss"]})
			_dispatch(ShooterBlocks.EVENT_ENEMY_DESTROYED, {"enemy_type": e["type"], "wave": e["wave"], "pos": e["pos"]})
			_resolve_wave(e, false)
		elif player_invulnerable == 0 and e["pos"].distance_to(player_pos) <= e["radius"] + PLAYER_RADIUS:
			if e["boss"]:
				# Bosses survive ramming; the ship does not.
				_hit_player()
				ei -= 1
				continue
			enemies.remove_at(ei)
			_event(&"explosion", {"pos": e["pos"], "size": e["radius"], "enemy_type": e["type"], "boss": e["boss"]})
			_resolve_wave(e, false)  # rammed: gone, and it did not escape
			_hit_player()
		ei -= 1
	if player_invulnerable == 0:
		for i in range(enemy_bullets.size() - 1, -1, -1):
			if enemy_bullets[i]["pos"].distance_to(player_pos) <= PLAYER_RADIUS:
				enemy_bullets.remove_at(i)
				_hit_player()
				break


func _damage(e: Dictionary, amount: int) -> void:
	e["hp"] -= amount
	e["hit"] = 4
	if not e["boss"] or e["hp"] <= 0:
		return
	var fraction := float(e["hp"]) / maxf(1.0, float(e["max_hp"]))
	var phase := 1
	for limit in ShooterBlocks.BOSS_PHASES:
		if fraction <= limit:
			phase += 1
	while e["phase"] < phase:
		e["phase"] += 1
		_dispatch(ShooterBlocks.EVENT_BOSS_PHASE, {"phase": e["phase"], "wave": e["wave"], "pos": e["pos"], "enemy_id": e["id"]})


func _bosses() -> Array:
	return enemies.filter(func(e): return e["boss"] and e["arrived"])


## Sends "Each second an enemy is on screen", for each enemy on its own clock.
## Without a rule that listens, only the clocks run.
func _count_enemy_seconds() -> void:
	var listening := interpreter.has_handler(ShooterBlocks.EVENT_ENEMY_SECOND)
	for e in enemies.duplicate():  # a rule may spawn more
		if e["waiting"] or not e["arrived"]:
			continue
		e["seen"] += 1
		if listening and e["seen"] % TICK_RATE == 0 and not is_over():
			_dispatch(ShooterBlocks.EVENT_ENEMY_SECOND, {"enemy_type": e["type"], "wave": e["wave"],
				"seconds": e["seen"] / TICK_RATE, "pos": e["pos"], "enemy_id": e["id"]})


## The living enemy an event is about, or {}.
func _enemy_of(ctx: Dictionary) -> Dictionary:
	for e in enemies:
		if e["id"] == ctx.get("enemy_id", 0) and e["hp"] > 0:
			return e
	return {}


## Gives hitpoints back to damaged enemies on screen, up to what they started
## with. A boss stays in the phase it has reached.
func _heal(to: String, amount: int, ctx: Dictionary) -> void:
	for e in enemies:
		if e["hp"] <= 0 or e["hp"] >= e["max_hp"] or not e["arrived"]:
			continue
		var is_this: bool = e["id"] == ctx.get("enemy_id", 0)
		var chosen := false
		match to:
			"this": chosen = is_this
			"near": chosen = not is_this and ctx.has("pos") and e["pos"].distance_to(ctx["pos"]) <= ShooterBlocks.HEAL_RANGE
			"wave": chosen = e["wave"] != "" and e["wave"] == ctx.get("wave", "")
			"all": chosen = true
			"bosses": chosen = e["boss"]
		if chosen:
			var added := mini(amount, e["max_hp"] - e["hp"])
			e["hp"] += added
			e["healed"] = true
			_event(&"enemy_healed", {"enemy_type": e["type"], "amount": added, "pos": e["pos"]})


## Counts one wave member as gone. When the last one is gone, the wave is
## "destroyed" if none escaped, otherwise it "escapes".
func _resolve_wave(e: Dictionary, escaped: bool) -> void:
	var wave: String = e.get("wave", "")
	if not _wave_left.has(wave) or _wave_left[wave] <= 0:
		return
	_wave_left[wave] -= 1
	if escaped:
		_wave_escaped[wave] += 1
	if _wave_left[wave] == 0:
		var event_id := ShooterBlocks.EVENT_WAVE_ESCAPED if _wave_escaped[wave] > 0 else ShooterBlocks.EVENT_WAVE_DESTROYED
		_dispatch(event_id, {"wave": wave, "escaped": _wave_escaped[wave], "pos": e["pos"]})


func _hit_player() -> void:
	if is_over():
		return
	if shield:
		shield = false
		player_invulnerable = SHIELD_GRACE_TICKS
		_event(&"shield_lost", {"pos": player_pos})
		return
	weapon = start_weapon
	player_lives -= 1
	player_invulnerable = INVULNERABLE_TICKS
	_event(&"explosion", {"pos": player_pos, "size": 10.0})
	_dispatch(ShooterBlocks.EVENT_PLAYER_HIT, {"lives": player_lives})


func _end(result: String) -> void:
	if is_over():
		return
	if result == "win" and not _moved_on:
		_moved_on = true
		_dispatch(ShooterBlocks.EVENT_MOVED_ON, {})
		if is_over():
			return  # a rule ended it
	outcome = result
	if result == "win" and (not last_level or exit_to != ""):
		_event(&"level_over", {"score": score, "exit": exit_to != ""})
	else:
		_event(&"game_over", {"outcome": result, "score": score})


func _event(type: StringName, data: Dictionary) -> void:
	events.append(GameEvent.new(type, tick, data))


## Sends a simulation event both to presentation and to the player's rules.
func _dispatch(event_id: String, data: Dictionary) -> void:
	_event(StringName(event_id), data)
	if interpreter.has_handler(event_id):
		interpreter.dispatch(event_id, data)


# --- Block implementations (the allowlist handed to the interpreter) ---------

func _queries() -> Dictionary:
	return {
		"enemy_type_is": func(p, ctx): return ctx.get("enemy_type", "") == p["type"],
		"cooldown": func(p, ctx): return int(ctx.get("seconds", 0)) > 0 and int(ctx["seconds"]) % int(p["seconds"]) == 0,
		"enemy_health": func(p, ctx):
			var e := _enemy_of(ctx)
			return not e.is_empty() and e["hp"] * 100 <= e["max_hp"] * int(p["percent"]),
		"wave_is": func(p, ctx): return ctx.get("wave", "") == p["wave"],
		"score_at_least": func(p, _ctx): return score >= int(p["amount"]),
		"lives_at_most": func(p, _ctx): return player_lives <= int(p["amount"]),
		"powerup_is": func(p, ctx): return ctx.get("powerup", "") == p["kind"],
		"chance": func(p, _ctx): return rng.randi_range(1, 100) <= int(p["percent"]),
		"section_is": func(p, ctx): return ctx.get("section", "") == p["section"],
		"section_was_passed": func(p, _ctx): return _sections_passed.has(p["section"]),
		"own_item_is": func(p, ctx): return ctx.get("item", "") == p["item"],
		"has_own_item": func(p, _ctx): return items.get(p["item"], 0) >= int(p["count"]),
		"story_is": func(p, ctx): return ctx.get("story", "") == p["story"],
		"cutscene_is": func(p, ctx): return ctx.get("cutscene", "") == p["cutscene"],
		"npc_is": func(p, ctx): return ctx.get("npc", "") == p["npc"],
		"hit_by_is": func(p, ctx): return ctx.get("hit_by", "") == p["by"],
		"npc_is_there": func(p, _ctx): return npcs.is_there(p["npc"]),
		"npc_was_helped": func(p, _ctx): return p["npc"] in npcs.helped,
		"npc_was_met": func(p, _ctx): return npcs.was_met(p["npc"]),
		"level_was_beaten": func(_p, _ctx): return beaten,
		"switch_is": func(p, _ctx): return switches.has(p["switch"]) == (p["state"] == "on"),
		"exit_is": func(p, ctx): return ctx.get("exit", "") == p["exit"],
		"ship_passed": func(p, _ctx): return ship_reach >= float(p["distance"]),
		"weapon_is": func(p, _ctx): return weapon == p["weapon"],
		"boss_phase_is": func(p, ctx): return int(ctx.get("phase", 0)) == int(p["phase"]),
		"boss_on_screen": func(_p, _ctx): return not _bosses().is_empty(),
	}


func _actions() -> Dictionary:
	return {
		"add_score": func(p, ctx):
			var amount := int(roundf(int(p["amount"]) * multiplier))
			score = maxi(0, score + amount)
			_event(&"score_changed", {"amount": amount, "score": score, "pos": ctx.get("pos", player_pos)}),
		"add_lives": func(p, _ctx):
			player_lives = clampi(player_lives + int(p["amount"]), 0, 99)
			_event(&"lives_changed", {"lives": player_lives}),
		"add_multiplier": func(p, _ctx):
			multiplier = clampf(multiplier + float(p["value"]), 0.0, 10.0)
			_event(&"message", {"text": "x%s" % str(snappedf(multiplier, 0.01))}),
		"reset_multiplier": func(_p, _ctx):
			if not is_equal_approx(multiplier, 1.0):
				multiplier = 1.0
				_event(&"message", {"text": "x1"}),
		"set_multiplier": func(p, _ctx):
			multiplier = float(p["value"])
			_event(&"message", {"text": "x%s" % str(multiplier)}),
		"spawn_enemy": func(p, _ctx): _spawn(String(p["type"]), float(p["x"]), -_margin(p["type"])),
		"add_hitpoints": func(p, ctx): _heal(String(p["to"]), int(p["amount"]), ctx),
		"drop_powerup": func(p, ctx): _drop_powerup(String(p["kind"]), ctx["pos"] if ctx.has("pos") else _default_spot()),
		"give_powerup": func(p, _ctx): _apply_powerup(String(p["kind"])),
		"set_weapon": func(p, _ctx): weapon = String(p["weapon"]),
		"fire_bullets": func(p, ctx):
			_fire_pattern(String(p["pattern"]), ctx["pos"] if ctx.has("pos") else _default_spot(), float(p["speed"])),
		"boss_fires": func(p, _ctx):
			for b in _bosses():
				_fire_pattern(String(p["pattern"]), b["pos"], float(p["speed"])),
		"set_boss_attack": func(p, _ctx):
			for b in _bosses():
				_set_attack(b, String(p["fire"])),
		"set_boss_speed": func(p, _ctx):
			for b in _bosses():
				b["speed"] = float(enemy_types[b["type"]]["speed"]) * int(p["percent"]) / 100.0,
		"clear_bullets": func(_p, _ctx): enemy_bullets.clear(),
		"send_wave": func(p, _ctx): _send_wave(String(p["wave"])),
		"open_exit": func(p, _ctx): _open_exit(String(p["exit"])),
		"show_story": func(p, _ctx): _event(&"story", {"story": String(p["story"])}),
		"play_cutscene": func(p, _ctx): _event(&"cutscene", {"cutscene": String(p["cutscene"])}),
		"set_switch": func(p, _ctx):
			if p["to"] == "on":
				switches[String(p["switch"])] = true
			else:
				switches.erase(p["switch"]),
		"set_friendly_fire": func(p, _ctx): npcs.friendly_fire = p["fire"] == "on",
		"set_friend_shots": func(p, _ctx): npcs.stops_shots = p["shots"] == "stop",
		"set_npc_move": func(p, _ctx): npcs.set_move(self, String(p["npc"]), String(p["move"])),
		"heal_npc": func(p, _ctx): npcs.heal(self, String(p["npc"]), int(p["amount"])),
		"drop_own_item": func(p, ctx): _drop_powerup(String(p["item"]), ctx["pos"] if ctx.has("pos") else _default_spot()),
		"give_own_item": func(p, _ctx): _give_item(String(p["item"]), int(p["count"])),
		"take_own_item": func(p, _ctx): _lose_item(String(p["item"]), int(p["count"])),
		"set_scroll_speed": func(p, _ctx): scroll_speed = float(p["speed"]),
		"show_message": func(p, _ctx): _event(&"message", {"text": String(p["text"]).left(32)}),
		"win_game": func(_p, _ctx): _win_by_rule(),
		"lose_game": func(_p, _ctx): _end("lose"),
		# Music blocks only send events; the runtime's MusicPlayer acts on them.
		"play_music_section": func(p, _ctx): _event(&"music", {"op": "section", "section": String(p["section"]), "switch": p["switch"]}),
		"stop_music": func(_p, _ctx): _event(&"music", {"op": "stop"}),
		"set_music_speed": func(p, _ctx): _event(&"music", {"op": "speed", "percent": int(p["percent"])}),
		# Sound blocks too: ShooterSounds acts on them.
		"play_sound": func(p, _ctx): _event(&"sound", {"op": "play", "sound": String(p["sound"])}),
		"set_background_sound": func(p, _ctx): _event(&"sound", {"op": "background", "sound": String(p["sound"])}),
		"stop_background_sound": func(_p, _ctx): _event(&"sound", {"op": "background", "sound": ""}),
	}
