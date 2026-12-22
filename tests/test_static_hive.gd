extends RefCounted
## The Static Hive teaser and the rule showcase. run_tests.gd runs every test_*
## method here with its own check() and the scene tree root.

const TEASER := "res://teasers/static_hive/static_hive.gwgame"
const SHOWCASE := "res://showcase/rule_showcase.gwgame"
const SOURCE_SONG := "res://teasers/static_hive/driving_beats_1.gwsong"
const BOT := preload("res://tools/balance_bot.gd")

var check: Callable
var root: Node
var _controls := {}


func run(p_check: Callable, p_root: Node, set_current: Callable) -> void:
	check = p_check
	root = p_root
	for m in get_method_list():
		var name: String = m["name"]
		if name.begins_with("test_"):
			set_current.call(name)
			await call(name)


func _load(path: String) -> FormatMigrator.Result:
	var errors := PackedStringArray()
	var doc := GamePackage.read_file(path, errors)
	check.call(errors.is_empty(), "%s reads: %s" % [path, ", ".join(errors)])
	var r := ArcadeFormat.prepare(doc)
	check.call(r.ok(), "%s is valid: %s" % [path, ", ".join(r.errors)])
	check.call(not r.was_migrated(), "%s is saved at the current format" % path)
	check.call(ArcadeFormat.hints(r.document["definition"]).is_empty(), "%s has no editor hints" % path)
	return r


func test_teaser_uses_the_new_features() -> void:
	var def: Dictionary = _load(TEASER).document["definition"]
	check.call(def["enemy_types"].size() >= 6 and def["block_types"].size() >= 4, "own enemy and block types")
	check.call(def["player"]["sprite"] != "", "own ship")
	check.call(def["sections"].size() >= 4 and def["blocks"].size() > 50, "terrain in named sections")
	check.call(not def["enemy_hp"].is_empty(), "own hitpoints")
	check.call(def["rules"].any(func(r): return r["event"] == "enemy_second"), "healing enemies")
	check.call(def["rules"].all(func(r): return RuleRow.can_show(r, ShooterBlocks.library())), "the editor can show every rule")


## The song keeps Daniel's three patterns note for note.
func test_song_keeps_the_original_patterns() -> void:
	var r := _load(TEASER)
	var song: Dictionary = r.document["assets"]["songs"][r.document["definition"]["music"]["song"]]
	var errors := PackedStringArray()
	var source := SongLibrary.read_file(SOURCE_SONG, errors)
	check.call(errors.is_empty(), "source song reads")
	check.call(song["bpm"] == source["bpm"], "same tempo")
	for p in source["patterns"].size():
		var same := true
		for row in source["rows"]:
			same = same and song["patterns"][p]["cells"][row].slice(0, source["channels"]) == source["patterns"][p]["cells"][row]
		check.call(same, "pattern %d is unchanged" % p)
	for name in ["intro", "stage", "bridge", "overdrive", "warning", "boss", "rage", "win", "lose"]:
		check.call(SongFormat.find_section(song, name) >= 0, "song has %s" % name)


## A bot that cannot be shot must pass every section, beat the queen and win.
func test_teaser_can_be_finished() -> void:
	var def: Dictionary = _load(TEASER).document["definition"]
	var sim := ShooterSim.new()
	sim.setup(def, BlockCompiler.new(ShooterBlocks.library()).compile(def["rules"]).program)
	var passed := []
	var music := []
	var healed := 0
	while not sim.is_over() and sim.tick < 60 * 300:
		sim.player_invulnerable = 2
		sim.player_lives = 3
		if sim.tick % 6 == 0 or sim.tick == 0:
			_controls = BOT._controls(sim, 10)
		sim.step(_controls)
		for ev in sim.events:
			match ev.type:
				&"section_passed": passed.append(ev.data["section"])
				&"music": music.append(ev.data.get("section", ""))
				&"enemy_healed": healed += 1
		sim.events.clear()
	check.call(sim.outcome == "win", "bot wins (outcome %s at %ds)" % [sim.outcome, sim.tick / 60])
	check.call(passed == ["panel", "wiring", "nest", "core"], "sections in order (%s)" % [passed])
	for s in ["bridge", "warning", "rage", "win"]:
		check.call(s in music, "music plays %s" % s)
	check.call(healed > 0, "nurses heal")
	check.call(sim.rule_errors.is_empty(), "no rule errors: %s" % ", ".join(sim.rule_errors))


func test_teaser_scene_renders_only_the_music_it_starts() -> void:
	var scene: Node = load("res://teasers/static_hive/static_hive.tscn").instantiate()
	root.add_child(scene)
	for i in 4:
		await root.get_tree().process_frame
	check.call(scene.screen == scene.Screen.TITLE, "title screen after loading")
	scene._start()
	var music: MusicPlayer = scene.runtime.music
	check.call(music != null and music.current_section == "intro", "intro music plays")
	check.call(music._streams.has("rage") and not music._streams.has("rage loop"), "only sections that rules start are rendered on their own")
	music.play_section("rage")
	check.call(music.current_section == "rage" and music._streams["rage"].loop_begin > 0, "rage runs into its loop")
	scene.queue_free()


## Every step of the showcase fires, in order, and the ship is never hit.
func test_showcase_fires_its_rules_in_order() -> void:
	_load(SHOWCASE)
	var scene: Node = load("res://showcase/rule_showcase.tscn").instantiate()
	root.add_child(scene)
	await root.get_tree().process_frame
	scene.set_physics_process(false)
	var ticks := 0
	while not scene.done and ticks < 60 * 150:
		scene._physics_process(0.0)
		ticks += 1
	var order: Array = scene.fired.map(func(f): return f["step"])
	check.call(order == range(scene.SCRIPT_STEPS.size()), "steps fire in order (%s)" % [order])
	check.call(scene.done and ticks < 60 * 100, "ends within 100 seconds (%d)" % (ticks / 60))
	check.call(scene.runtime.sim.player_lives == 3 and scene.runtime.sim.outcome == "win", "the ship wins without a hit")
	scene.queue_free()
