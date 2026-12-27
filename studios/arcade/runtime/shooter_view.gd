class_name ShooterView
extends Node2D
## Presentation for [ShooterSim]: draws the current state and reacts to the
## simulation's events (explosions, floating scores, messages). It never
## changes the simulation.
##
## The simulation's positions are field positions. Everything drawn goes
## through [member frame], which turns them for side-scrollers. Effects
## (particles, floating texts) are kept in screen positions.

var sim: ShooterSim
## What the game's ship, enemies and blocks look like.
var art := GameArt.new()
var frame := ScrollFrame.new()
var _stars: Array[Vector3] = []
var _motion := SpriteMotion.new()
## {pos, vel, life, color}
var _particles: Array[Dictionary] = []
## {pos, text, life}
var _floaters: Array[Dictionary] = []
var _message := ""
var _message_life := 0
var _font: Font
var _flash := 0
## Ticks since the player took an exit.
var _leaving := 0
## Room a ticker takes under the bars at the top, and at the bottom.
var lowered := 0.0
var lifted := 0.0

const HEAL_COLOR := Color("7ae582")
const PICKUP_COLORS := {
	"double": Color("5fd3f3"), "spread": Color("ffd166"), "rapid": Color("ff8fab"),
	"shield": Color("06d6a0"), "life": Color("ef476f"), "bomb": Color("ffffff"),
}
const PICKUP_LETTERS := {"double": "D", "spread": "S", "rapid": "R", "shield": "O", "life": "+", "bomb": "B"}


func _ready() -> void:
	_font = ThemeDB.fallback_font
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 60:
		_stars.append(Vector3(rng.randf_range(0, 240), rng.randf_range(0, 320), rng.randf_range(0.3, 1.0)))


func on_event(event: GameEvent) -> void:
	match event.type:
		&"explosion":
			for i in int(6 + event.data.get("size", 6.0)):
				var angle := randf() * TAU
				_particles.append({
					"pos": frame.to_screen(event.data["pos"]), "vel": Vector2.from_angle(angle) * randf_range(20, 70),
					"life": randi_range(12, 30), "color": [Color("ffd166"), Color("ef476f"), Color.WHITE].pick_random(),
				})
		&"block_destroyed":
			for i in 10:
				_particles.append({
					"pos": frame.to_screen(event.data["pos"]) + Vector2(randf_range(-6, 6), randf_range(-6, 6)),
					"vel": Vector2(randf_range(-35, 35), randf_range(-30, 45)),
					"life": randi_range(12, 26), "color": BlockTiles.COLORS["brick"].lightened(randf() * 0.4),
				})
		&"score_changed":
			if event.data.get("amount", 0) != 0:
				_floaters.append({"pos": frame.to_screen(event.data.get("pos", Vector2(120, 160))), "text": "%+d" % event.data["amount"], "life": 40})
		&"enemy_healed":
			_floaters.append({"pos": frame.to_screen(event.data["pos"]) + Vector2(4, -6), "text": "+%d" % event.data["amount"], "life": 30, "color": HEAL_COLOR})
		&"npc_healed":
			_floaters.append({"pos": frame.to_screen(event.data["pos"]) + Vector2(4, -6), "text": "+%d" % event.data["amount"], "life": 30, "color": HEAL_COLOR})
		&"npc_hurt":
			for i in 26 if event.data["lost"] else 8:
				_particles.append({"pos": frame.to_screen(event.data["pos"]), "vel": Vector2.from_angle(randf() * TAU) * randf_range(20, 70),
					"life": randi_range(10, 30), "color": [Color("ffd166"), Color("ff8fab"), Color.WHITE].pick_random()})
		&"message":
			_message = event.data.get("text", "")
			_message_life = 90
		&"bomb":
			_flash = 10
		&"shield_lost":
			for i in 10:
				_particles.append({
					"pos": frame.to_screen(event.data["pos"]), "vel": Vector2.from_angle(TAU * i / 10.0) * 40.0,
					"life": 14, "color": Color("06d6a0"),
				})
		&"wave_started":
			_message = "WAVE %d" % event.data["number"]
			_message_life = 90
		&"exit_opened":
			_message = "EXIT OPEN"
			_message_life = 90
		&"level_over":
			_message = "" if event.data["exit"] else "LEVEL CLEAR"
			_message_life = 1 << 30
		&"game_over":
			_message = ("YOU SURVIVED" if frame.still else "STAGE CLEAR") if event.data.get("outcome") == "win" else "GAME OVER"
			_message_life = 1 << 30


## Finds out which state each own sprite shows now.
func _watch_motion() -> void:
	if sim == null:
		return
	# In the field's own directions, so it is the same for every scroll direction.
	var states := art.player_states()
	if not states.is_empty():
		var front := sim.aim if art.player_turns() else Vector2.UP
		_motion.watch("player", sim.player_pos, front, front.rotated(PI / 2), sim.aim.angle(), states)
	for e in sim.enemies:
		states = art.enemy_states(e["type"])
		if states.is_empty():
			continue
		if art.enemy_turns(e["type"]):
			var front := Vector2.from_angle(e["heading"])
			_motion.watch(e["id"], e["pos"], front, front.rotated(PI / 2), e["heading"], states)
		else:
			# Enemies of a scrolling game face the ship.
			_motion.watch(e["id"], e["pos"], Vector2.UP if frame.still else Vector2.DOWN, Vector2.RIGHT, e["heading"], states)
	for n in sim.npcs.list:
		if not art.npc_states(n["npc"]).is_empty():
			_motion.watch(n["id"], n["pos"], Vector2.UP, Vector2.RIGHT, 0.0, art.npc_states(n["npc"]))
	_motion.next_tick()


func advance_effects() -> void:
	_watch_motion()
	if sim and sim.exit_to != "":
		_leaving += 1
	for i in range(_particles.size() - 1, -1, -1):
		var p := _particles[i]
		p["pos"] += p["vel"] / 60.0
		p["life"] -= 1
		if p["life"] <= 0:
			_particles.remove_at(i)
	for i in range(_floaters.size() - 1, -1, -1):
		var f := _floaters[i]
		f["pos"].y -= 0.5
		f["life"] -= 1
		if f["life"] <= 0:
			_floaters.remove_at(i)
	if _message_life > 0:
		_message_life -= 1
	if _flash > 0:
		_flash -= 1
	queue_redraw()


## Where the exit is that the player took.
func _exit_taken() -> Vector2:
	var near := sim.player_pos
	var way := INF
	for exit in sim.exits:
		if exit["to"] == sim.exit_to and sim.player_pos.distance_to(sim.exit_pos(exit)) < way:
			near = sim.exit_pos(exit)
			way = sim.player_pos.distance_to(near)
	return near


## Draws the blocks in the rows that are on screen.
func _draw_blocks() -> void:
	if sim.blocks.is_empty():
		return
	var size := ShooterBlocks.BLOCK_SIZE
	for row in range(floori(sim.distance / size), ceili((sim.distance + sim.field.y) / size)):
		var y := floorf(sim.distance + sim.field.y - (row + 1) * size)
		for col in int(sim.field.x) / size:
			var b = sim.blocks.get(Vector2i(col, row))
			if b == null:
				continue
			var hits: int = maxi(0, int(sim.block_types[b["type"]]["hp"]) - int(b["hp"]))
			var flash: bool = hits > 0 and sim.tick - int(b["hit"]) < 3
			var at := frame.rect_to_screen(Rect2(col * size, y, size, size)).position
			draw_texture(art.block_texture(b["type"], hits, sim.tick), at, Color(1.6, 1.6, 1.6) if flash else Color.WHITE)


## A small health bar over a damaged enemy, where it tells the player
## something: its hitpoints were set in this design, or it has been healed.
## Bosses have their own bar at the top.
func _draw_health(e: Dictionary) -> void:
	if e["boss"] or e["hp"] >= e["max_hp"] or not (e["healed"] or sim.enemy_types[e["type"]].get("own_hp", false)):
		return
	var above: float = maxf(ShooterSim.DEFAULT_MARGIN, sim.enemy_types[e["type"]].get("height", 0) / 2.0)
	var top := (frame.to_screen(e["pos"]) - Vector2(7, above + 4)).floor()
	draw_rect(Rect2(top, Vector2(14, 2)), Color(0, 0, 0, 0.7))
	draw_rect(Rect2(top, Vector2(maxf(1.0, roundf(14.0 * e["hp"] / e["max_hp"])), 2)), HEAL_COLOR)


func _draw() -> void:
	var screen := frame.screen_size()
	draw_rect(Rect2(Vector2.ZERO, screen), GameBackground.BASE)
	if sim == null:
		return
	_draw_background(screen)
	if frame.still:
		_draw_floor()
	for s in _stars:
		if frame.still or not art.background.is_standard():
			break
		var y := fposmod(s.y + sim.distance * s.z * 1.5, 320.0)
		draw_rect(frame.rect_to_screen(Rect2(floorf(s.x), floorf(y), 1, 1)), Color(1, 1, 1, s.z * 0.8))
	for exit in sim.exits:
		ExitArt.draw(self, exit["look"], frame.to_screen(sim.exit_pos(exit)).floor(), 1.0, exit["open"], sim.tick + _leaving)
		_draw_needed(exit, Vector2.ZERO)
	for piece in sim.placed:
		_draw_own_item(piece["item"], sim.item_pos(piece))
	_draw_blocks()
	if sim is ArenaSim:
		_draw_arriving(sim)
	for b in sim.player_bullets:
		if frame.still:  # shots fly every way
			for back in 3:
				draw_rect(Rect2((frame.to_screen(b["pos"]) - b["vel"].normalized() * back).floor(), Vector2.ONE), Color("fff3b0"))
			continue
		draw_rect(frame.rect_to_screen(Rect2(b["pos"].x - 0.5, b["pos"].y - 3, 1, 4)), Color("fff3b0"))
	for pk in sim.pickups:
		if sim.item_types.has(pk["kind"]):
			_draw_own_item(pk["kind"], pk["pos"])
			continue
		if pk.get("age", 0) > ArenaSim.PICKUP_TICKS - 180 and (sim.tick / 6) % 2 == 0:
			continue  # about to vanish
		var c: Color = PICKUP_COLORS.get(pk["kind"], Color.WHITE)
		var blink := 0.6 if (sim.tick / 8) % 2 == 0 else 1.0
		var r := Rect2(frame.to_screen(pk["pos"]).floor() - Vector2(4, 4), Vector2(9, 9))
		draw_rect(r, Color(c, 0.35 * blink))
		draw_rect(r, Color(c, blink), false, 1.0)
		draw_string(_font, r.position + Vector2(2, 8), PICKUP_LETTERS.get(pk["kind"], "?"), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, c)
	for n in sim.npcs.list:
		if sim.sees_npc(n):
			var at := frame.to_screen(n["pos"])
			art.draw_npc(self, n["npc"], at, 1.0, npc_tint(n), sim.tick, _motion.state_of(n["id"]))
			_draw_npc_marks(n, at.floor() - Vector2(0, roundf(art.npc_size(n["npc"]).y / 2.0)))
	for e in sim.enemies:
		var tint := Color(3, 3, 3) if e.get("hit", 0) > 0 and (e.get("hit", 0) % 2 == 1) else Color.WHITE
		art.draw_enemy(self, e["type"], frame.to_screen(e["pos"]), 1.0, tint, sim.tick, _motion.state_of(e["id"]), e["heading"])
		_draw_health(e)
	for b in sim.enemy_bullets:
		draw_rect(Rect2(frame.to_screen(b["pos"]) - Vector2(1, 1), Vector2(2, 2)), Color("ff8fab"))
	if sim.player_lives > 0 and (sim.player_invulnerable == 0 or (sim.tick / 4) % 2 == 0):
		var ship := frame.to_screen(sim.player_pos)
		var size := 1.0
		if _leaving > 0:  # into the exit
			size = maxf(0.05, 1.0 - _leaving / 24.0)
			ship = ship.lerp(frame.to_screen(_exit_taken()), 1.0 - size)
		art.draw_player(self, ship, size, sim.tick, sim.aim.angle(), _motion.state_of("player"))
		if frame.still:  # a dot shows exactly where the ship aims
			draw_rect(Rect2((ship + sim.aim * 11.0 - Vector2(0.5, 0.5)).floor(), Vector2(2, 2)), Color("5fd3f3", 0.8))
		if sim.shield:
			draw_arc(ship.floor() + Vector2(0.5, 0.5), 7.0, 0, TAU, 16, Color("06d6a0", 0.8), 1.0)
	for p in _particles:
		draw_rect(Rect2(p["pos"].floor(), Vector2.ONE), p["color"])
	for f in _floaters:
		draw_string(_font, f["pos"] - Vector2(8, 0), f["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, f.get("color", Color("ffd166")))
	_draw_hud(screen)
	if _flash > 0:
		draw_rect(Rect2(Vector2.ZERO, screen), Color(1, 1, 1, _flash / 20.0))
	if _message_life > 0 and not _message.is_empty():
		draw_string(_font, Vector2(0, screen.y / 2), _message, HORIZONTAL_ALIGNMENT_CENTER, screen.x, 16, Color.WHITE)


## An NPC that was just hit flashes.
func npc_tint(n: Dictionary) -> Color:
	var since: int = sim.tick - n["hit"]
	if since < 4:
		return Color(2.5, 2.5, 2.5)
	return Color(1.5, 0.8, 0.8) if n["safe"] > 0 and (sim.tick / 4) % 2 == 0 else Color.WHITE


## Over an NPC: its health if it was hurt, and a bubble with "!" if it has
## something to say, or with the item it wants. [param top]: just above its head.
func _draw_npc_marks(n: Dictionary, top: Vector2) -> void:
	if n["health"] < n["max_health"]:
		var bar := Rect2(top - Vector2(8, 4), Vector2(16, 2))
		draw_rect(bar.grow(1), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(bar.position, Vector2(maxf(1.0, roundf(16.0 * n["health"] / n["max_health"])), 2)), HEAL_COLOR)
		top.y -= 6
	var spec: Dictionary = sim.npcs.types[n["npc"]]
	var wants: bool = n["met"] and sim.npcs.wants_something(n)
	if not wants and (n["met"] or not sim.npcs.is_waiting(sim, n)):
		return
	# Not over the edge of the screen: then it hangs below.
	var below := top.y < hud_height() + 18
	var middle := top + Vector2(0, art.npc_size(n["npc"]).y + 11 if below else -11.0)
	if not wants:
		middle.y += roundf(sin(sim.tick / 10.0))
	var wide := 9.0 if wants and spec["count"] > 1 else 7.0
	var box := Rect2(middle - Vector2(wide, 7), Vector2(wide * 2, 14))
	draw_rect(box.grow(1), Color("15172b"))
	draw_rect(box, Color("f4f7ff"))
	var tip := middle + Vector2(0, -10 if below else 10)
	draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(3, 4 if below else -4), tip + Vector2(-3, 4 if below else -4)]), Color("f4f7ff"))
	if not wants:
		draw_rect(Rect2(middle + Vector2(-1, -5), Vector2(3, 6)), Color("e5484d"))
		draw_rect(Rect2(middle + Vector2(-1, 3), Vector2(3, 2)), Color("e5484d"))
		return
	art.draw_item(self, spec["wants"], middle, 1.0, 11.0)
	if spec["count"] > 1:
		var text := "%d/%d" % [mini(sim.items.get(spec["wants"], 0), spec["count"]), spec["count"]]
		draw_string_outline(_font, middle + Vector2(-20, 9), text, HORIZONTAL_ALIGNMENT_CENTER, 40, 8, 4, Color("15172b"))
		draw_string(_font, middle + Vector2(-20, 9), text, HORIZONTAL_ALIGNMENT_CENTER, 40, 8, Color.WHITE)


## An own item that lies around.
func _draw_own_item(id: String, pos: Vector2) -> void:
	art.draw_item(self, id, frame.to_screen(pos) + Vector2(0, roundf(sin(sim.tick / 12.0) * 1.5)), 1.0, 0.0,
		Color(1.25, 1.25, 1.25) if (sim.tick / 10) % 3 == 0 else Color.WHITE, sim.tick)


## Over a locked exit: the item that opens it.
func _draw_needed(exit: Dictionary, by: Vector2) -> void:
	if exit["open"] or exit.get("needs", "") == "":
		return
	var at := (frame.to_screen(sim.exit_pos(exit)) + by).floor()
	draw_circle(at, 9.0, Color("10142b", 0.85))
	art.draw_item(self, exit["needs"], at, 1.0, 12.0, Color.WHITE, sim.tick)


## What the player carries, in rows of [param columns] that end at [param right].
func _draw_items(right: Vector2, columns: int, up := false) -> void:
	var n := 0
	for id in sim.items:
		if sim.items[id] <= 0 or n >= columns * 2:
			continue
		var at := right - Vector2(8 + n % columns * 18, 0) + Vector2(0, n / columns * (-16 if up else 16))
		draw_rect(Rect2(at - Vector2(9, 8), Vector2(18, 16)), Color("10142b", 0.6))
		art.draw_item(self, id, at, 1.0, 13.0)
		if sim.items[id] > 1:
			draw_string_outline(_font, at + Vector2(1, 8), str(sim.items[id]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 3, Color.BLACK)
			draw_string(_font, at + Vector2(1, 8), str(sim.items[id]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color.WHITE)
		n += 1


func _draw_background(screen: Vector2) -> void:
	if art.background.is_standard():
		return
	if frame.still:
		art.background.draw(self, frame.rect_to_screen(Rect2(Vector2.ZERO, sim.field)), Vector2.ZERO, sim.player_pos - sim.field / 2.0, 1.0, sim.tick)
	else:
		var travel := Vector2(-sim.distance, 0) if frame.sideways else Vector2(0, sim.distance + sim.field.y)
		art.background.draw(self, Rect2(Vector2.ZERO, screen), travel, Vector2.ZERO, 1.0, sim.tick)


## The Wave Survival map: a faint grid with a border, so movement is easy to see.
func _draw_floor() -> void:
	var map := frame.rect_to_screen(Rect2(Vector2.ZERO, sim.field))
	for i in range(1, int(sim.field.x) / 32 if art.background.is_standard() else 0):
		var at := i * 32.0
		draw_rect(Rect2(map.position + Vector2(at, 0), Vector2(1, map.size.y)), Color(1, 1, 1, 0.045))
		draw_rect(Rect2(map.position + Vector2(0, at), Vector2(map.size.x, 1)), Color(1, 1, 1, 0.045))
	draw_rect(map.grow(-0.5), Color("5fd3f3", 0.35), false, 1.0)


## A closing ring where an enemy is about to appear.
func _draw_arriving(arena: ArenaSim) -> void:
	for a in arena.arriving:
		var left := clampf(float(a["tick"] - arena.tick) / ArenaSim.ARRIVE_TICKS, 0.0, 1.0)
		var c := art.enemy_color(a["type"])
		var at := frame.to_screen(a["pos"]).floor()
		draw_arc(at, 4.0 + 10.0 * left, 0, TAU, 16, Color(c, 0.9 - 0.5 * left), 1.0)
		draw_rect(Rect2(at - Vector2(1, 1), Vector2(2, 2)), c)


## Where a ticker at the top begins.
func hud_height() -> float:
	return ScrollFrame.STRIP if frame.still else 12


## Where a speaker is on the screen, or an empty rectangle if it is not there.
## Of several enemies or NPCs of a kind, the one nearest to the player speaks.
func speaker_rect(who: String) -> Rect2:
	var r := Rect2()
	if who == "player":
		r = _speaker_box("", sim.player_pos) if sim.player_lives > 0 else r
	else:
		var near := INF
		for n in sim.npcs.list:
			var box := _speaker_box(who, n["pos"])
			if n["npc"] == who and n["pos"].distance_to(sim.player_pos) < near and _is_on_screen(box):
				near = n["pos"].distance_to(sim.player_pos)
				r = box
		for e in sim.enemies:
			var box := _speaker_box(who, e["pos"])
			if e["type"] == who and e["pos"].distance_to(sim.player_pos) < near and _is_on_screen(box):
				near = e["pos"].distance_to(sim.player_pos)
				r = box
	return r if _is_on_screen(r) else Rect2()


func _is_on_screen(r: Rect2) -> bool:
	return Rect2(Vector2.ZERO, frame.screen_size()).has_point(r.get_center())


## [param type] "" is the player.
func _speaker_box(type: String, pos: Vector2) -> Rect2:
	return Rect2(frame.to_screen(pos), Vector2.ZERO).grow(9.0 if type == "" else float(sim.enemy_types.get(type, {}).get("radius", 8)) + 2)


func _draw_hud(screen: Vector2) -> void:
	# In a side-scroller the ship can fly along the top edge, so nothing there
	# may hide the level: no dark bar, and outlined text instead.
	if not frame.sideways:
		draw_rect(Rect2(0, 0, screen.x, ScrollFrame.STRIP if frame.still else 12), Color("15172b") if frame.still else Color(0, 0, 0, 0.6))
	_hud_text(Vector2(4, 9), "SCORE %07d" % sim.score, Color.WHITE)
	if not is_equal_approx(sim.multiplier, 1.0):
		_hud_text(Vector2(84, 9), "x%s" % str(snappedf(sim.multiplier, 0.01)), Color("ffd166"))
	for i in mini(sim.player_lives, 8):
		art.draw_life(self, Vector2(screen.x - 8 - i * 10, 6))
	var bar_y := (20 if frame.still else 14) + lowered
	var low := screen.y - lifted
	for e in sim.enemies:
		if e.get("boss", false) and e.get("arrived", false):
			var frac := clampf(float(e["hp"]) / maxf(1.0, float(e["max_hp"])), 0.0, 1.0)
			var bar := Rect2(screen.x / 2 - 100, bar_y, 200, 4)
			draw_rect(bar, Color(0, 0, 0, 0.7))
			draw_rect(Rect2(bar.position, Vector2(200 * frac, 4)), Color("f15bb5") if e["phase"] < 3 else Color("ff5a5a"))
			draw_rect(bar, Color(1, 1, 1, 0.5), false, 1.0)
			bar_y += 7
	_draw_items(Vector2(screen.x - 8, low - 12), 6, true)
	if sim.finish_ticks > 0 and not sim.is_over():
		draw_string(_font, Vector2(screen.x / 2 - 100, screen.y / 2), ("EXIT OPEN %d" if sim.sees_open_exit() else ("PICK IT UP %d" if sim._sees_items() else "SOMEONE WAITS %d")) % (sim.finish_ticks / ShooterSim.TICK_RATE + 1), HORIZONTAL_ALIGNMENT_CENTER, 200, 16, Color("5fd3f3"))
	if sim is ArenaSim:
		var arena: ArenaSim = sim
		var wait := arena.seconds_to_wave()
		var text := "NEXT WAVE IN %d" % wait if wait > 0 and wait <= 60 else ("WAVE %d" % arena.wave_number if arena.endless else "WAVE %d / %d" % [arena.wave_number, arena.wave_total])
		draw_string(_font, Vector2(screen.x / 2 - 60, 9), text, HORIZONTAL_ALIGNMENT_CENTER, 120, 8, Color("5fd3f3"))
		if sim.weapon != "single":
			_hud_text(Vector2(4, low - 4), ShooterBlocks.value_label(sim.weapon).to_upper(), Color(1, 1, 1, 0.6))
		return
	# How far through the level: up the right edge, or along the bottom.
	var progress := sim.distance / maxf(sim.level_length, 1.0)
	if frame.sideways:
		draw_rect(Rect2(10, low - 3, 300, 2), Color(1, 1, 1, 0.15))
		draw_rect(Rect2(10 + 298 * progress, low - 3, 2, 2), Color("5fd3f3"))
	else:
		draw_rect(Rect2(237, 14, 2, 300), Color(1, 1, 1, 0.15))
		draw_rect(Rect2(237, 14 + 300 * (1.0 - progress), 2, 2), Color("5fd3f3"))
	if sim.weapon != "single":
		_hud_text(Vector2(4, low - (6 if frame.sideways else 2)), ShooterBlocks.value_label(sim.weapon).to_upper(), Color(1, 1, 1, 0.6))


func _hud_text(at: Vector2, text: String, color: Color) -> void:
	if frame.sideways:
		draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 3, Color(0, 0, 0, 0.8))
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, color)
