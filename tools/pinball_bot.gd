extends SceneTree
## Plays a pinball table by itself, many games at once, and prints how it went:
##   godot --headless --fixed-fps 60 --path . --script res://tools/pinball_bot.gd -- [games=8] [seconds=120] [first=1] [classic, decks, space or a file.gwgame]
## "--fixed-fps 60" makes it run as fast as it can. The bot flips when a ball is
## over a flipper, a bit late or not at all now and then, like a casual player.

var _runtimes: Array[PinballRuntime] = []
var _counts := {}


func _initialize() -> void:
	# The scene tree is live from the first frame on.
	await process_frame
	var games := 8
	var seconds := 120
	# The first game's random seed, to split many games over several processes.
	var first := 1
	var doc := StarterTable.new_document("classic")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("games="):
			games = a.trim_prefix("games=").to_int()
		elif a.begins_with("seconds="):
			seconds = a.trim_prefix("seconds=").to_int()
		elif a.begins_with("first="):
			first = a.trim_prefix("first=").to_int()
		elif StarterTable.KINDS.has(a):
			doc = StarterTable.new_document(a)
		else:
			doc = GamePackage.read_file(a, PackedStringArray())
	var result := PinballFormat.prepare(doc)
	if not result.ok():
		printerr("\n".join(result.errors))
		quit(1)
		return
	var def: Dictionary = result.document["definition"]
	def["sounds"]["moments"] = {}
	def["sounds"]["background"] = ""
	for i in games:
		var runtime := PinballRuntime.new()
		root.add_child(runtime)
		var own := def.duplicate(true)
		own["seed"] = first + i
		print(" ".join(runtime.load_game(own, GameSession.new("bot", true))))
		runtime.controls_provider = play.bind(runtime, first + i - 1)
		runtime.game_event.connect(count.bind(runtime))
		runtime.start()
		_runtimes.append(runtime)
	while _runtimes.any(func(r): return not r.sim.is_over() and r.sim.tick < seconds * PinballSim.TICK_RATE):
		await physics_frame
	for r in _runtimes:
		print("score %8d  %s  %ds  balls left %d" % [r.sim.score, r.sim.outcome if r.sim.is_over() else "still playing", r.sim.tick / PinballSim.TICK_RATE, r.sim.balls_left])
	var keys := _counts.keys()
	keys.sort()
	for k in keys:
		print("%-28s %d" % [k, _counts[k]])
	for r in _runtimes:
		r.unload()
	quit()


static func play(runtime: PinballRuntime, number: int) -> Dictionary:
	var sim := runtime.sim
	var out := {"left": false, "right": false}
	for part in sim.parts:
		if part["type"] != "flipper":
			continue
		for ball in sim.balls:
			if ball.level != PinballParts.level(part) or ball.ramp >= 0:
				continue
			var d: Vector2 = (ball.body.position - PinballParts.position(part)).rotated(-deg_to_rad(part["angle"])) * Vector2(PinballParts.side(part), 1)
			# Misses one in eight.
			if d.x > 12.0 and d.x < float(part["length"]) + 5.0 and d.y > -14.0 and d.y < 28.0 and (sim.tick / 120 + number) % 8 != 0:
				out[part["side"]] = true
	out["launch"] = sim.ball_ready() and sim.charge < 0.45 + 0.1 * ((sim.balls_left + number) % 5)
	return out


func count(event: GameEvent, runtime: PinballRuntime) -> void:
	var name := String(event.type)
	if event.data.has("part"):
		name += " " + String(runtime.sim.parts[event.data["part"]]["name"])
	elif event.data.has("text"):
		name += " " + String(event.data["text"])
	elif event.data.has("group"):
		name += " " + String(event.data["group"])
	_counts[name] = _counts.get(name, 0) + 1
