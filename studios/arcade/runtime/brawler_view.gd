class_name BrawlerView
extends ShooterView
## Presentation for [BrawlerSim]: the stage, everyone on it sorted by depth,
## hit effects and the bars at the top. Like [ShooterView] it never changes the
## simulation.

const HEALTH_COLOR := Color("7ae582")
const LOW_COLOR := Color("ff5a5a")
const BAR_COLOR := Color("ffb84d")
## How long a beaten enemy stays visible.
const BEATEN_TICKS := 75
## Middle of a fighter above its feet, for effects.
const CHEST := Vector2(0, -26)

## Beaten enemies: {type, pos, z, vz, push, facing, age}
var _beaten: Array[Dictionary] = []
## Hit flashes and rings on the floor: {kind, pos (on the stage), life, full, big}
var _marks: Array[Dictionary] = []
var _shake := 0
var _go := 0


func on_event(event: GameEvent) -> void:
	match event.type:
		&"enemy_hurt":
			var heavy: bool = event.data["effect"] != "stagger"
			_mark("hit", event.data["pos"] + CHEST - Vector2(0, event.data["z"]), 9 if heavy else 6, heavy)
			if heavy:
				_shake = maxi(_shake, 5)
		&"player_hit":
			_mark("ouch", event.data["pos"] + CHEST, 8, true)
			_shake = maxi(_shake, 6)
		&"slam":
			_mark("ring", event.data["pos"], 18, true)
			_shake = 14
		&"enemy_lands", &"player_lands":
			_dust(event.data["pos"], 5)
		&"enemy_destroyed":
			_beaten.append({"type": event.data["enemy_type"], "pos": event.data["pos"], "z": event.data.get("z", 0.0), "vz": 3.0,
				"push": float(event.data.get("dir", 1.0)) * 1.7, "facing": -float(event.data.get("dir", 1.0)), "age": 0})
			if event.data["boss"]:
				_flash = 10
				_shake = 20
		&"npc_hurt":
			_mark("ouch", event.data["pos"] + CHEST, 8, false)
		&"npc_lost":
			_beaten.append({"type": event.data["npc"], "pos": event.data["pos"], "z": 0.0, "vz": 2.6, "push": float(event.data["dir"]) * 1.5, "facing": -float(event.data["dir"]) if event.data["dir"] != 0.0 else 1.0, "age": 0})
		&"npc_healed":
			_floaters.append({"pos": frame.to_screen(event.data["pos"]) + Vector2(4, -50), "text": "+%d" % event.data["amount"], "life": 30, "color": HEAL_COLOR})
		&"prop_hit":
			_mark("hit", event.data["pos"] + Vector2(0, -14), 6, false)
		&"prop_broken":
			_mark("hit", event.data["pos"] + Vector2(0, -14), 8, true)
			var color := Color("cc9455") if event.data["prop"] == "crate" else Color("5a8fd0")
			for i in 14:
				_bit(event.data["pos"] + Vector2(randf_range(-9, 9), randf_range(-22, -2)), Vector2(randf_range(-60, 60), randf_range(-90, 10)), color.lightened(randf_range(-0.3, 0.3)))
		&"bottle_breaks":
			for i in 10:
				_bit(event.data["pos"] - Vector2(0, event.data["z"]), Vector2(randf_range(-50, 50), randf_range(-60, 20)), [Color("7ae582"), Color("3a9a55")].pick_random())
		&"segment_cleared":
			_go = 0 if event.data["last"] else 1
		&"way_choice":
			_go = 1
		&"part_entered":
			# Nothing of the part before stays in the air.
			_beaten.clear()
			_marks.clear()
			_particles.clear()
			_floaters.clear()
			_go = 0
			_shake = 0
		&"combo_ended":
			if event.data["hits"] >= 5:
				_floaters.append({"pos": frame.to_screen(event.data["pos"]) + Vector2(0, -52), "text": "%d HITS" % event.data["hits"], "life": 50, "color": Color("5fd3f3")})
		&"score_changed", &"enemy_healed":
			if event.type == &"score_changed" and event.data.get("amount", 0) == 0:
				return
			var heals := event.type == &"enemy_healed"
			var at: Vector2 = event.data["pos"] if event.data.has("pos") else (sim as BrawlerSim).player_pos if sim else Vector2(160, 160)
			# Several scores at once stand above each other.
			var above := _floaters.filter(func(f): return f["life"] == 40).size() * 9.0
			_floaters.append({"pos": frame.to_screen(at) + Vector2(4 if heals else 0, -50 - above), "text": "%+d" % event.data["amount"], "life": 40, "color": HEAL_COLOR if heals else Color("ffd166")})
		&"wave_started":
			pass
		_:
			super.on_event(event)


func _mark(kind: String, pos: Vector2, life: int, big: bool) -> void:
	_marks.append({"kind": kind, "pos": pos, "life": life, "full": life, "big": big})


## A piece that flies off. Particles are kept in screen positions.
func _bit(pos: Vector2, vel: Vector2, color: Color) -> void:
	_particles.append({"pos": frame.to_screen(pos), "vel": vel, "life": randi_range(14, 30), "color": color, "falls": true})


func _dust(pos: Vector2, count: int) -> void:
	for i in count * 2:
		_particles.append({"pos": frame.to_screen(pos) + Vector2(randf_range(-10, 10), randf_range(-2, 1)), "vel": Vector2(randf_range(-30, 30), randf_range(-14, 0)),
			"life": randi_range(8, 20), "color": Color(0.8, 0.8, 0.9, 0.6)})


## Own sprites: "forward" is where the fighter looks.
func _watch_motion() -> void:
	if sim == null:
		return
	var s: BrawlerSim = sim
	if not art.player_states().is_empty():
		_motion.watch("player", s.player_pos, Vector2(s.player_facing, 0), Vector2(0, s.player_facing), 0.0, art.player_states())
	for e in s.enemies:
		if not art.enemy_states(e["type"]).is_empty():
			_motion.watch(e["id"], e["pos"], Vector2(e["facing"], 0), Vector2(0, e["facing"]), 0.0, art.enemy_states(e["type"]))
	for n in s.npcs.list:
		if not art.npc_states(n["npc"]).is_empty():
			_motion.watch(n["id"], n["pos"], Vector2(n["facing"], 0), Vector2(0, n["facing"]), 0.0, art.npc_states(n["npc"]))
	_motion.next_tick()


func advance_effects() -> void:
	for b in _beaten:
		b["age"] += 1
		if b["z"] > 0.0 or b["vz"] > 0.0:
			b["z"] += b["vz"]
			b["vz"] -= BrawlerSim.GRAVITY
			b["pos"].x += b["push"]
			if b["z"] <= 0.0:
				b["z"] = 0.0
				b["vz"] = 0.0
				_dust(b["pos"], 4)
	_beaten = _beaten.filter(func(b): return b["age"] < BEATEN_TICKS)
	for m in _marks:
		m["life"] -= 1
	_marks = _marks.filter(func(m): return m["life"] > 0)
	for p in _particles:
		if p.get("falls", false):
			p["vel"].y += 5.0
	_shake = maxi(0, _shake - 1)
	if _go > 0:
		_go += 1
	if sim and (sim as BrawlerSim).fighting:
		_go = 0
	super.advance_effects()


func _draw() -> void:
	var screen := frame.screen_size()
	if sim == null:
		draw_rect(Rect2(Vector2.ZERO, screen), GameBackground.BASE)
		return
	var s: BrawlerSim = sim
	var shake := float([0, 1, 0, -1][_shake % 4] * (2 if _shake > 8 else 1))
	# Never a look past the end of this part of the stage.
	var part := s.part_range()
	frame.camera = clampf(floorf(s.distance) + shake, part.x, maxf(part.x, part.y - screen.x))
	StageArt.draw(self, s.definition["segments"], frame.camera, Rect2(Vector2.ZERO, screen), 1.0, art)
	for exit in s.exits:
		if _visible(s.exit_pos(exit)):
			ExitArt.draw(self, exit["look"], frame.to_screen(s.exit_pos(exit)).floor(), 1.0, exit["open"], s.tick + _leaving, s.can_leave(exit) and not s.is_over())
			_draw_needed(exit, Vector2(0, -46 if exit["top"] else -24))
	_draw_decor("behind")
	for m in _marks:
		if m["kind"] == "ring":
			_draw_ring(m)
	_draw_everyone(s)
	for m in _marks:
		if m["kind"] != "ring":
			_draw_flash(m)
	for p in _particles:
		draw_rect(Rect2(p["pos"].floor(), Vector2(2, 2) if p.get("falls", false) else Vector2.ONE), p["color"])
	var bodies := _bodies(s)
	_draw_decor("front", bodies)
	StageArt.draw_front(self, s.definition["segments"], frame.camera, Rect2(Vector2.ZERO, screen), 1.0, art, bodies)
	for f in _floaters:
		_text(f["pos"] - Vector2(20, 0), f["text"], f.get("color", Color("ffd166")), HORIZONTAL_ALIGNMENT_CENTER, 40)
	var dark := _darkness(s)
	if dark > 0.0:
		draw_rect(Rect2(Vector2.ZERO, screen), Color(0, 0, 0, dark))
	_draw_hud(screen)
	if _flash > 0:
		draw_rect(Rect2(Vector2.ZERO, screen), Color(1, 1, 1, _flash / 20.0))
	if _message_life > 0 and not _message.is_empty():
		_text(Vector2(0, 84), _message, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, screen.x, 16)


## How dark the stage is between two of its parts, in steps like old games did it.
static func _darkness(s: BrawlerSim) -> float:
	var part := 0.0
	match s.passage:
		"dark": part = float(s.passage_tick) / (BrawlerSim.DARK_TICKS - 4)
		"in": part = 1.0 - float(s.passage_tick) / 16.0
	return ceilf(clampf(part, 0.0, 1.0) * 5.0) / 5.0


# --- Everyone on the stage -----------------------------------------------------------------

## Who stands further at the front is drawn later.
func _draw_everyone(s: BrawlerSim) -> void:
	var all := []
	for p in s.props:
		if _visible(p["pos"]):
			all.append([p["pos"].y, _draw_prop.bind(p)])
	for d in _decor_at("between"):
		all.append([float(d["y"]), _draw_piece.bind(d)])
	for item in s.pickups:
		all.append([item["pos"].y - 4.0, _draw_item.bind(item)])
	for piece in s.placed:
		if _visible(s.item_pos(piece)):
			all.append([piece["y"] - 4.0, _draw_item.bind({"kind": piece["item"], "pos": s.item_pos(piece)})])
	for b in _beaten:
		all.append([b["pos"].y - 1.0, _draw_beaten.bind(b)])
	for n in s.npcs.list:
		if _visible(n["pos"]):
			all.append([n["pos"].y, _draw_npc.bind(n)])
	for e in s.enemies:
		all.append([e["pos"].y, _draw_one_enemy.bind(e)])
	for b in s.enemy_bullets:
		all.append([b["pos"].y, _draw_bottle.bind(b)])
	for w in s.player_bullets:
		all.append([w["pos"].y, _draw_wave.bind(w)])
	if s.player_lives > 0:
		all.append([s.player_pos.y + 0.5, _draw_fighter.bind(s)])
	all.sort_custom(func(a, b): return a[0] < b[0])
	for one in all:
		one[1].call()


## The decorations in view that belong to one of BrawlerFormat.DECOR_PLACES.
func _decor_at(place: String) -> Array:
	var shown := Rect2(frame.camera, 0, frame.screen_size().x, frame.screen_size().y)
	return sim.definition.get("decor", []).filter(func(d): return d["place"] == place and shown.intersects(art.decor_rect(d)))


func _draw_decor(place: String, behind: Array[Rect2] = []) -> void:
	for d in _decor_at(place):
		var strength := 1.0
		if place == "front":
			var r := art.decor_rect(d)
			strength = StagePicture.strength_of(Rect2(r.position - Vector2(frame.camera, 0), r.size), behind)
		_draw_piece(d, strength)


func _draw_piece(d: Dictionary, strength := 1.0) -> void:
	art.draw_decor(self, d, frame.to_screen(Vector2(d["x"], d["y"])), 1.0, Color(1, 1, 1, strength), sim.tick)


## Where fighters are on the screen. The stage's foreground fades there.
func _bodies(s: BrawlerSim) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if s.player_lives > 0:
		out.append(_body_at(s.player_pos, s.player_z, 10.0))
	for e in s.enemies:
		if _visible(e["pos"]):
			out.append(_body_at(e["pos"], e["z"], maxf(10.0, s.enemy_types[e["type"]]["radius"])))
	for n in s.npcs.list:
		if _visible(n["pos"]):
			out.append(_body_at(n["pos"], 0.0, 10.0))
	return out


func _body_at(pos: Vector2, z: float, half: float) -> Rect2:
	return Rect2(frame.to_screen(pos) - Vector2(half, 46 + z), Vector2(half * 2, 46))


func _visible(pos: Vector2) -> bool:
	return pos.x > frame.camera - 30 and pos.x < frame.camera + 350


func _shadow(pos: Vector2, half: float, z := 0.0) -> void:
	var at := frame.to_screen(pos).floor()
	half = maxf(3.0, half - z * 0.12)
	draw_rect(Rect2(at + Vector2(-half, -1), Vector2(half * 2, 3)), Color(0, 0, 0, 0.3))
	draw_rect(Rect2(at + Vector2(-half + 2, -2), Vector2(half * 2 - 4, 5)), Color(0, 0, 0, 0.2))


func _draw_prop(p: Dictionary) -> void:
	_shadow(p["pos"], 12)
	var hits: int = BrawlerBlocks.PROPS[p["type"]]["hp"] - p["hp"]
	var fresh: bool = hits > 0 and sim.tick - p["hit"] < 5
	ItemArt.draw(self, p["type"], frame.to_screen(p["pos"]) + Vector2(sim.tick % 2 * 2 - 1 if fresh else 0, 2), 1.0, Color(1.6, 1.6, 1.6) if fresh else Color.WHITE, hits)


func _draw_item(item: Dictionary) -> void:
	_shadow(item["pos"], 7)
	if sim.item_types.has(item["kind"]):
		_draw_own_item(item["kind"], item["pos"] - Vector2(0, art.item_size(item["kind"]).y / 2.0 + 2))
		return
	var bob := roundf(sin(sim.tick / 12.0) * 1.5) - 2.0
	ItemArt.draw(self, item["kind"], frame.to_screen(item["pos"]) + Vector2(0, bob), 1.0, Color(1.25, 1.25, 1.25) if (sim.tick / 10) % 3 == 0 else Color.WHITE)


func _draw_bottle(b: Dictionary) -> void:
	_shadow(b["pos"], 3)
	draw_set_transform((frame.to_screen(b["pos"]) - Vector2(0, b["z"])).floor(), (sim.tick / 4 % 4) * PI / 2.0 * signf(b["vel"].x))
	draw_texture(ItemArt.texture("bottle"), Vector2(-2, -3))
	draw_set_transform(Vector2.ZERO)


## The shockwave runs over the floor.
func _draw_wave(w: Dictionary) -> void:
	var at := frame.to_screen(w["pos"]).floor()
	for i in 5:
		var high := 6 + (i * 5 + sim.tick * 3) % 13
		draw_rect(Rect2(at + Vector2(-10 + i * 4, -high), Vector2(3, high)), Color("5fd3f3", 0.85) if (i + sim.tick / 2) % 2 == 0 else Color("e6fbff", 0.95))


func _draw_beaten(b: Dictionary) -> void:
	if b["age"] > BEATEN_TICKS - 30 and (b["age"] / 3) % 2 == 0:
		return
	_shadow(b["pos"], 13, b["z"])
	art.draw_fighter(self, b["type"], "fall" if b["z"] > 0.0 else "lie", 0, frame.to_screen(b["pos"]) - Vector2(0, b["z"]), b["facing"],
		Color(2.5, 2.5, 2.5) if b["age"] < 4 else Color.WHITE, 1.0, "", sim.tick, SpriteFormat.IDLE, _flight(b["vz"], 3.0))


func _draw_one_enemy(e: Dictionary) -> void:
	var spec: Dictionary = sim.enemy_types[e["type"]]
	_shadow(e["pos"], 6.0 + spec["radius"] * 0.6, e["z"])
	var pose := enemy_pose(e, sim.tick)
	var tint := Color.WHITE
	if e["hit"] > 3:
		tint = Color(2.4, 2.4, 2.4)
	elif e["state"] == "wind" and (e["st"] / 4) % 2 == 0:
		tint = Color(1.5, 1.15, 1.0)  # a warning
	var feet := frame.to_screen(e["pos"]) - Vector2(0, e["z"])
	art.draw_fighter(self, e["type"], pose[0], pose[1], feet, e["facing"], tint, 1.0, "", sim.tick, _motion.state_of(e["id"]), enemy_part(e))


func _draw_npc(n: Dictionary) -> void:
	_shadow(n["pos"], 9)
	var pose := "stroll" if n["moving"] else "stand"
	var shown: int = sim.tick / 6 % 6 if n["moving"] else sim.tick / 26 % 2
	if sim.tick - n["hit"] < 20:
		pose = "hurt"
		shown = 0 if sim.tick - n["hit"] < 6 else 1
	var feet := frame.to_screen(n["pos"])
	art.draw_fighter(self, n["npc"], pose, shown, feet, n["facing"], npc_tint(n), 1.0, "", sim.tick, _motion.state_of(n["id"]))
	_draw_npc_marks(n, feet.floor() - Vector2(0, art.npc_size(n["npc"]).y))


## How much of a jump or fall is over, from its speed upwards.
static func _flight(speed: float, start: float) -> float:
	return clampf(0.5 - speed / (2.0 * start), 0.0, 1.0)


## How much of what an enemy does is over (0 to 1, a hit lands at 0.5), or -1
## for what repeats. Own sprites pick their frame with it.
static func enemy_part(e: Dictionary) -> float:
	match e["state"]:
		"wind", "held": return 0.0
		"strike": return minf(1.0, 0.5 + 0.5 * e["st"] / BrawlerSim.STRIKE_TICKS[e["attack"]])
		"hurt": return minf(1.0, e["st"] / 24.0)
		"fall": return _flight(e["vz"], 3.0)
		"lie": return 1.0
		"rise": return minf(1.0, float(e["st"]) / BrawlerSim.RISE_TICKS)
	return -1.0


## The same for the player.
static func player_part(s: BrawlerSim) -> float:
	if s.outcome == "win":
		return -1.0
	match s.player_state:
		"attack": return _move_part(s)
		"hold": return _move_part(s) if s.player_move != "" else -1.0
		"air": return _flight(s._vz, BrawlerSim.JUMP_SPEED) if s.player_move == "" else -1.0
		"hurt": return minf(1.0, float(s.player_tick) / BrawlerSim.HURT_TICKS)
		"fall": return _flight(s._vz, 2.6)
		"lie": return 1.0
		"rise": return minf(1.0, float(s.player_tick) / BrawlerSim.RISE_TICKS)
	return -1.0


static func _move_part(s: BrawlerSim) -> float:
	var move := BrawlerBlocks.move(s.player_move)
	# The picture of the hit comes a little before it lands, like the built-in one.
	var hit_at := maxf(1.0, float(move["hit_at"]) - 2.0)
	if s.player_tick < hit_at:
		return 0.5 * s.player_tick / hit_at
	return minf(1.0, 0.5 + 0.5 * (s.player_tick - hit_at) / (float(move["ticks"]) - hit_at))


## [pose, frame] of FighterArt for an enemy.
static func enemy_pose(e: Dictionary, tick: int) -> Array:
	match e["state"]:
		"wind": return ["wind" if e["attack"] == "punch" else e["attack"] + "_wind", 0]
		"strike":
			return ["hook", 1 if e["st"] < 10 else 2] if e["attack"] == "punch" else [e["attack"], 0]
		"hurt": return ["hurt", 0 if e["st"] < 6 else 1]
		"held": return ["fall" if e["z"] > 0.0 else "held", 0]
		"fall", "lie", "rise": return [e["state"], 0]
	return ["walk", (tick / 7 + int(e["id"])) % 6] if e["moving"] else ["idle", (tick / 24 + int(e["id"])) % 2]


func _draw_fighter(s: BrawlerSim) -> void:
	if s.player_invulnerable > 0 and (s.tick / 4) % 2 == 1:
		return
	if _leaving > 0:
		_draw_leaving(s)
		return
	_shadow(s.player_pos, 10, s.player_z)
	var pose := player_pose(s)
	var facing := s.player_facing
	if s.player_state == "attack" and BrawlerBlocks.move(s.player_move).get("around", false) and s.player_tick >= 4:
		facing *= -1.0 if (s.player_tick / 4) % 2 == 1 and s.player_tick < 26 else 1.0
	var tint := Color.WHITE
	if s.power > 0 and (s.power > 120 or (s.power / 6) % 2 == 0):
		tint = Color(1.5, 1.35, 0.8) if (s.tick / 5) % 2 == 0 else Color(1.25, 1.1, 0.9)
	var feet := frame.to_screen(s.player_pos) - Vector2(0, s.player_z)
	art.draw_fighter(self, "", pose[0], pose[1], feet, facing, tint, 1.0, "pipe" if s.pipe > 0 else "", s.tick, _motion.state_of("player"), player_part(s))
	if s.player_state == "attack" and pose[1] == 1:
		_draw_swoosh(s, feet, facing)


## The player walks through an exit and is gone.
func _draw_leaving(s: BrawlerSim) -> void:
	var part := minf(1.0, _leaving / 26.0)
	var to := _exit_taken()
	var up := to.y < s.player_pos.y + 1.0 and to.y == BrawlerFormat.FLOOR_TOP
	var feet := frame.to_screen(Vector2(lerpf(s.player_pos.x, to.x, part), s.player_pos.y + (-6.0 if up else 14.0) * part))
	art.draw_fighter(self, "", "walk", _leaving / 5 % 6, feet, s.player_facing, Color(1.0 - part, 1.0 - part, 1.0 - part, 1.0 if part < 0.5 else 2.0 - 2.0 * part),
		1.0, "", s.tick + _leaving, _motion.state_of("player"))


## [pose, frame] of FighterArt for the player.
static func player_pose(s: BrawlerSim) -> Array:
	if s.outcome == "win":
		return ["win", s.tick / 12 % 2]
	match s.player_state:
		"attack":
			var hit_at: int = BrawlerBlocks.move(s.player_move)["hit_at"]
			if s.player_move == "spin":
				return ["spin", s.player_tick / 4 % 3]
			return [s.player_move, 0 if s.player_tick < maxi(2, hit_at - 2) else (1 if s.player_tick < hit_at + 7 else 2)]
		"hold":
			if s.player_move == "hold_knee":
				return ["hold_knee", 0 if s.player_tick < 4 else (1 if s.player_tick < 11 else 2)]
			return ["hold", 0]
		"air": return ["jump_kick" if s.player_move != "" else "jump", 0]
		"hurt": return ["hurt", 0 if s.player_tick < 6 else 1]
		"fall", "lie", "rise": return [s.player_state, 0]
	return ["walk", s.tick / 5 % 6] if s.player_moving else ["idle", s.tick / 24 % 2]


## The trace of a big move in the air.
func _draw_swoosh(s: BrawlerSim, feet: Vector2, facing: float) -> void:
	var since: int = s.player_tick - int(BrawlerBlocks.move(s.player_move)["hit_at"])
	var strong := clampf(1.0 - absf(since) / 7.0, 0.0, 1.0)
	var c := Color(1, 1, 1, 0.7 * strong)
	match s.player_move:
		"spin", "spin_kick":
			for r in [24.0, 28.0]:
				draw_set_transform(feet + Vector2(0, -24), 0.0, Vector2(1.2, 0.35))
				draw_arc(Vector2.ZERO, r, s.player_tick * 0.7, s.player_tick * 0.7 + 4.0, 18, Color("5fd3f3", 0.75), 2.0)
			draw_set_transform(Vector2.ZERO)
		"uppercut": _arc(feet + Vector2(facing * 6, -32), 20, facing, -1.3, 0.9, c)
		"pipe": _arc(feet + Vector2(facing * 6, -26), 28, facing, -1.4, 0.4, c)
		"kick": _arc(feet + Vector2(0, -20), 26, facing, -0.6, 0.6, c)
		"sweep": _arc(feet + Vector2(0, -8), 26, facing, -0.2, 0.7, c)


func _arc(middle: Vector2, radius: float, facing: float, from: float, to: float, color: Color) -> void:
	draw_set_transform(middle.floor(), 0.0, Vector2(facing, 1))
	draw_arc(Vector2.ZERO, radius, from, to, 12, color, 2.0)
	draw_arc(Vector2.ZERO, radius - 3, from + 0.3, to, 10, Color(color, color.a * 0.5), 1.0)
	draw_set_transform(Vector2.ZERO)


func _draw_flash(m: Dictionary) -> void:
	draw_hit(self, frame.to_screen(m["pos"]).floor(), float(m["life"]) / m["full"], m["big"], Color("fff3b0") if m["kind"] == "hit" else Color("ff8fab"))


## The flash of a hit. [param part]: how much of it is left, from 1 to 0.
static func draw_hit(canvas: CanvasItem, at: Vector2, part: float, big: bool, c := Color("fff3b0")) -> void:
	var far: float = (13.0 if big else 8.0) * (1.3 - part)
	for i in 8:
		var way := Vector2.from_angle(TAU * i / 8.0 + 0.2)
		var from: Vector2 = at + way * far * 0.5
		canvas.draw_line(from, from + way * far * (0.8 if i % 2 == 0 else 0.45), c, 2.0 if big else 1.0)
	if part > 0.5:
		var r := 4.0 if big else 2.0
		canvas.draw_rect(Rect2(at - Vector2(r, r), Vector2(r, r) * 2), Color.WHITE)


func _draw_ring(m: Dictionary) -> void:
	var part: float = 1.0 - float(m["life"]) / m["full"]
	draw_set_transform(frame.to_screen(m["pos"]).floor(), 0.0, Vector2(1, 0.45))
	draw_arc(Vector2.ZERO, 10 + (BrawlerSim.SLAM_RADIUS - 10) * part, 0, TAU, 28, Color("ffd166", 1.0 - part), 4.0)
	draw_set_transform(Vector2.ZERO)


# --- The bars at the top ----------------------------------------------------------------------

func _text(at: Vector2, text: String, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, size := 8) -> void:
	at = at.floor()
	draw_string_outline(_font, at, text, align, width, size, 4, Color(0, 0, 0, minf(0.85, color.a)))
	draw_string(_font, at, text, align, width, size, color)


func _bar(r: Rect2, part: float, color: Color) -> void:
	draw_rect(r.grow(1), Color("0c0a18", 0.9))
	draw_rect(r, Color("3a2438"))
	var wide := roundf(r.size.x * clampf(part, 0.0, 1.0))
	if part > 0.0:
		wide = maxf(1.0, wide)
	draw_rect(Rect2(r.position, Vector2(wide, r.size.y)), color)
	draw_rect(Rect2(r.position, Vector2(wide, 1)), color.lightened(0.45))


func hud_height() -> float:
	return 27


## A sprite speaks as well if it stands in the street as a decoration.
func speaker_rect(who: String) -> Rect2:
	frame.camera = floorf((sim as BrawlerSim).distance)
	for d in sim.definition.get("decor", []):
		if d["sprite"] == who:
			var r := art.decor_rect(d)
			r.position.x -= frame.camera
			if _is_on_screen(r):
				return r
	return super.speaker_rect(who)


func _speaker_box(type: String, pos: Vector2) -> Rect2:
	var high := maxf(24.0, art.npc_size(type).y if art.npc_types.has(type) else float(sim.enemy_types.get(type, {}).get("height", 50)))
	return Rect2(frame.to_screen(pos) - Vector2(12, high), Vector2(24, high))


func _draw_hud(screen: Vector2) -> void:
	var s: BrawlerSim = sim
	art.draw_face(self, "", Rect2(5, 5, 18, 18))
	var part := float(s.player_health) / s.player_max_health
	_bar(Rect2(28, 7, 96, 6), part, HEALTH_COLOR if part > 0.3 or (s.tick / 10) % 2 == 0 else LOW_COLOR)
	_text(Vector2(27, 23), "x%d" % s.player_lives, Color.WHITE)
	if s.power > 0:
		ItemArt.draw(self, "power", Vector2(56, 26))
		_text(Vector2(63, 23), "%d" % ceili(s.power / 60.0), Color("ffd166"))
	if s.pipe > 0:
		ItemArt.draw(self, "pipe", Vector2(90, 23))
		_text(Vector2(102, 23), "%d" % s.pipe, Color("b4bccd"))
	_text(Vector2(screen.x - 104, 13), "%07d" % s.score, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 98)
	if not is_equal_approx(s.multiplier, 1.0):
		_text(Vector2(screen.x - 104, 23), "x%s" % str(snappedf(s.multiplier, 0.01)), Color("ffd166"), HORIZONTAL_ALIGNMENT_RIGHT, 98)
	_draw_items(Vector2(screen.x - 4, 34 + lowered), 3)
	if s.streak > 1:
		_text(Vector2(6, 48 + lowered), "%d" % s.streak, Color("ffd166"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
		_text(Vector2(7 + 10 * str(s.streak).length(), 48 + lowered), "HITS", Color("5fd3f3"))
	var y := lowered
	var bosses := s.enemies.filter(func(e): return e["boss"] and e["arrived"])
	for e in bosses:
		var name := String(s.enemy_types[e["type"]].get("label", "Boss")).to_upper()
		_text(Vector2(60, 40 + y), name, Color("ff9fd0"), HORIZONTAL_ALIGNMENT_CENTER, 200)
		_bar(Rect2(70, 43 + y, 180, 5), float(e["hp"]) / maxf(1.0, e["max_hp"]), Color("f15bb5") if e["phase"] < 3 else LOW_COLOR)
		y += 16
	if not s.last_hit.is_empty() and s.tick - s.last_hit["tick"] < 150 and not s.enemy_types[s.last_hit["type"]].get("boss", false):
		var hit := s.last_hit
		art.draw_face(self, hit["type"], Rect2(142, 5, 18, 18))
		_text(Vector2(163, 13), String(s.enemy_types[hit["type"]].get("label", "")).to_upper(), Color.WHITE)
		_bar(Rect2(164, 17, 48, 4), float(hit["hp"]) / maxf(1.0, hit["max_hp"]), BAR_COLOR)
	if _go > 0 and (_go / 16) % 2 == 0 and not s.is_over() and s.passage == "" and (not s.leaving or s.way_is_open()):
		_text(Vector2(screen.x - 62, 106), "GO", Color("ffd166"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
		_draw_arrow(Vector2(screen.x - 14, 100), 1.0)
	if s.way_back_is_open() and not s.is_over() and s.player_pos.x < s.distance + 90.0 and (s.tick / 16) % 2 == 0:
		_text(Vector2(32, 106), "BACK", Color("ffd166"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
		_draw_arrow(Vector2(14, 100), -1.0)


func _draw_arrow(tip: Vector2, side: float) -> void:
	draw_colored_polygon(PackedVector2Array([tip + Vector2(4 * side, 0), tip + Vector2(-9 * side, -10), tip + Vector2(-9 * side, 10)]), Color("0c0a18"))
	draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-7 * side, -7), tip + Vector2(-7 * side, 7)]), Color("ffd166"))
	draw_rect(Rect2(tip + Vector2(-16 if side > 0.0 else 7, -3), Vector2(9, 6)), Color("ffd166"))
