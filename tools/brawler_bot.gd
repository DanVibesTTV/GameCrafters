extends SceneTree
## Balance check for beat 'em ups: plays a design with a simple fighter and
## reports how far it got.
##   godot --headless --path . --script res://tools/brawler_bot.gd -- [design.gwgame] [runs] [mode]
## Modes: "human" (default) looks at the game every 12 frames, "quick" every
## 4 frames, and "masher" only walks to the nearest enemy and hits.
## Without a design it plays the stage that new beat 'em ups start with.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var def: Dictionary
	if args.size() > 0 and args[0].ends_with(".gwgame"):
		var errors := PackedStringArray()
		var result := ArcadeFormat.prepare(GamePackage.read_file(args[0], errors))
		if not errors.is_empty() or not result.ok():
			printerr("Cannot load %s: %s" % [args[0], " ".join(errors + result.errors)])
			quit(1)
			return
		def = result.document["definition"]
		args = args.slice(1)
	else:
		def = BrawlerFormat.default_definition()
		StarterStage.fill(def)
	var runs := int(args[0]) if args.size() > 0 else 8
	var mode := args[1] if args.size() > 1 else "human"
	var program := BlockCompiler.new(BrawlerBlocks.library()).compile(def["rules"]).program
	var wins := 0
	for run in runs:
		var d: Dictionary = def.duplicate(true)
		d["seed"] = int(d.get("seed", 1)) + run
		var sim := BrawlerSim.new()
		sim.setup(d, program)
		var player := BrawlerPilot.new(mode, run)
		var notes := []
		while not sim.is_over() and sim.tick < 60 * 900:
			sim.step(player.controls(sim))
			for ev in sim.events:
				match ev.type:
					&"life_lost": notes.append("%.0fs life lost (segment %d)" % [sim.tick / 60.0, sim.segment + 1])
					&"segment_cleared": notes.append("%.0fs cleared %s, health %d" % [sim.tick / 60.0, ev.data["segment"], sim.player_health])
			sim.events.clear()
		wins += 1 if sim.outcome == "win" else 0
		print("run %d: %s at %.0fs in segment %d, score %d, lives %d: %s%s" % [run, sim.outcome if sim.outcome else "TIMEOUT", sim.tick / 60.0,
			sim.segment + 1, sim.score, sim.player_lives, "; ".join(notes), "" if sim.rule_errors.is_empty() else " RULE ERRORS %s" % sim.rule_errors])
	print("%d / %d wins" % [wins, runs])
	quit()
