extends SceneTree
## Balance check for shooter designs: plays a design with a simple dodging bot
## and reports how far it got.
##   godot --headless --path . --script res://tools/balance_bot.gd -- <design.gwgame> [runs] [god]
## Modes: "perfect" (default) re-decides every frame with exact knowledge of
## every shot, which is far better than a person. "human" re-decides only
## every 12 frames (a reaction time of 200 ms) and sees less far ahead.
## "god" makes the ship invulnerable, to check that the level can be finished
## and how long the boss takes.

const LOOKAHEAD := 14
const DIRS := [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN,
	Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0] if args.size() > 0 else "res://teasers/comet_crown/comet_crown.gwgame"
	var runs := int(args[1]) if args.size() > 1 else 5
	var mode := args[2] if args.size() > 2 else "perfect"
	var god := mode == "god"
	var react := 12 if mode == "human" else (1 << 30 if mode == "still" else 1)
	var look := 8 if mode == "human" else LOOKAHEAD
	var errors := PackedStringArray()
	var result := ArcadeFormat.prepare(GamePackage.read_file(path, errors))
	if not errors.is_empty() or not result.ok():
		printerr("Cannot load %s: %s" % [path, " ".join(errors + result.errors)])
		quit(1)
		return
	var def: Dictionary = result.document["definition"]
	var program := BlockCompiler.new(ShooterBlocks.library()).compile(def["rules"]).program
	var wins := 0
	for run in runs:
		var d: Dictionary = def.duplicate(true)
		d["seed"] = int(d.get("seed", 1)) + run
		var sim := ShooterSim.new()
		sim.setup(d, program)
		var hits: Array = []
		var boss_seen := -1
		var lives := sim.player_lives
		var shields := 0
		var controls := {}
		var peak := 0
		while not sim.is_over() and sim.tick < 60 * 600:
			if god:
				sim.player_invulnerable = 2
			if sim.tick % react == 0 or controls.is_empty():
				controls = _controls(sim, look)
			sim.step(controls)
			if boss_seen < 0 and sim.enemies.any(func(e): return e["boss"]):
				boss_seen = sim.tick
			peak = maxi(peak, sim.enemy_bullets.size())
			for ev in sim.events:
				if ev.type == &"shield_lost":
					shields += 1
			sim.events.clear()
			if sim.player_lives < lives:
				hits.append("%.0fs" % (sim.tick / 60.0))
			lives = sim.player_lives
		if sim.outcome == "win":
			wins += 1
		print("run %d: %s at %.0fs, score %d, boss from %s, hits at %s, shields lost %d, peak shots %d%s" % [run, sim.outcome if sim.outcome else "timeout",
			sim.tick / 60.0, sim.score, ("%.0fs" % (boss_seen / 60.0)) if boss_seen >= 0 else "-", hits, shields, peak,
			"" if sim.rule_errors.is_empty() else ", RULE ERRORS %s" % sim.rule_errors])
	print("%d / %d wins" % [wins, runs])
	quit()


static func _controls(sim: ShooterSim, look: int) -> Dictionary:
	var best := Vector2.ZERO
	var best_score := -INF
	var target_x := sim.player_pos.x
	var nearest := INF
	for e in sim.enemies:
		if e["pos"].y > 0 and e["pos"].y < sim.player_pos.y - 30:
			var d: float = absf(e["pos"].x - sim.player_pos.x) + (0.0 if e["boss"] else 0.3 * (sim.player_pos.y - e["pos"].y))
			if d < nearest:
				nearest = d
				target_x = e["pos"].x
	for pk in sim.pickups:
		if pk["pos"].y > 120:
			target_x = pk["pos"].x
	var way := _way_through(sim, target_x)
	target_x = way.x
	for dir in DIRS:
		var danger := 0.0
		var p: Vector2 = sim.player_pos
		for t in range(1, look + 1):
			p += dir * sim.player_speed * ShooterSim.DT
			p.x = clampf(p.x, 6, sim.field.x - 6)
			p.y = clampf(p.y, 20, sim.field.y - 6)
			for b in sim.enemy_bullets:
				var bp: Vector2 = b["pos"] + b["vel"] * ShooterSim.DT * t
				var dist := bp.distance_to(p)
				if dist < 14.0:
					danger += (14.0 - dist) * (look + 1 - t)
			for e in sim.enemies:
				var dist2: float = e["pos"].distance_to(p) - e["radius"]
				if dist2 < 14.0:
					danger += (14.0 - dist2) * 2.0 * (look + 1 - t)
		var score := -danger * 10.0 - absf(p.x - target_x) * way.y - absf(p.y - 285.0) * 0.3
		if score > best_score:
			best_score = score
			best = dir
	return {"x": best.x, "y": best.y, "fire": true}


## Steers around terrain blocks. Returns (x to head for, how much it matters):
## [param wish_x] while there is room, else the nearest column that still leads
## through the blocks on screen. Bricks count as slow ways, since shots open them.
static func _way_through(sim: ShooterSim, wish_x: float) -> Vector2:
	if sim.blocks.is_empty():
		return Vector2(wish_x, 0.5)
	const WALL := 1000.0
	var size := ShooterBlocks.BLOCK_SIZE
	var cols := int(sim.field.x) / size
	var ship := sim._cell_at(sim.player_pos)
	var top := floori((sim.distance + sim.field.y) / size)
	# Cost of leading up and out of the screen from each column, row by row
	# from the top down to the ship's row.
	var above := PackedFloat32Array()
	above.resize(cols)
	var first_wall := -1
	for row in range(top, ship.y - 1, -1):
		var here := PackedFloat32Array()
		here.resize(cols)
		var solid := PackedByteArray()
		solid.resize(cols)
		for c in cols:
			var b = sim.blocks.get(Vector2i(c, row))
			var cost := 0.0
			if b != null:
				first_wall = row
				cost = 6.0 if int(sim.block_types[b["type"]]["hp"]) > 0 else WALL
				solid[c] = int(cost == WALL)
			elif _hurts(sim, Vector2i(c - 1, row)) or _hurts(sim, Vector2i(c + 1, row)):
				cost = 3.0
			here[c] = minf(WALL, above[c] + cost)
		if row > ship.y or first_wall != row:
			for c in range(1, cols):
				if not solid[c]:
					here[c] = minf(here[c], here[c - 1] + 1.0)
			for c in range(cols - 2, -1, -1):
				if not solid[c]:
					here[c] = minf(here[c], here[c + 1] + 1.0)
		above = here
	if first_wall < 0:
		return Vector2(wish_x, 0.5)
	var rows_left := maxi(0, first_wall - ship.y - 1)
	var limit := 1.5 * rows_left
	var least := WALL
	for c in cols:
		least = minf(least, above[c])
	var best_x := sim.player_pos.x
	var best_gap := INF
	for c in cols:
		var x := (c + 0.5) * size
		if above[c] <= least + limit and absf(x - wish_x) < best_gap:
			best_gap = absf(x - wish_x)
			best_x = x
	if best_gap <= size / 2.0:
		best_x = wish_x if rows_left > 0 else best_x
	return Vector2(best_x, 0.5 if rows_left > 6 else 3.0)


static func _hurts(sim: ShooterSim, cell: Vector2i) -> bool:
	return sim.blocks.has(cell) and sim.block_types[sim.blocks[cell]["type"]]["hurts"]
