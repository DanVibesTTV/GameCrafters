extends RefCounted
## PixelStudio sprites and what games do with them (arcade format 9): the sprite
## format, own enemy and block types, and both editors. run_tests.gd runs every
## test_* method here with its own check() and the scene tree root.

const STILL := {"x": 0.0, "y": 0.0, "fire": false}

var check: Callable
var root: Node


func run(p_check: Callable, p_root: Node, set_current: Callable) -> void:
	check = p_check
	root = p_root
	for m in get_method_list():
		var name: String = m["name"]
		if name.begins_with("test_"):
			set_current.call(name)
			await call(name)


## A sprite with a filled box of [param art] pixels in the middle of its canvas.
func _sprite(title: String, canvas := 16, art := 16, frames := 1) -> Dictionary:
	var sprite := SpriteFormat.new_sprite(title, canvas, canvas)
	var images := []
	for i in frames:
		var img := SpriteFormat.new_image(canvas, canvas)
		img.fill_rect(Rect2i((canvas - art) / 2, (canvas - art) / 2, art, art), Color.RED if i == 0 else Color.BLUE)
		images.append(img)
	SpriteFormat.set_images(sprite, images)
	return sprite


## A design with an enemy type, a block type and a ship made from sprites.
func _design() -> Dictionary:
	var doc := ArcadeFormat.new_document("Sprites")
	var slime := _sprite("Slime", 16, 12, 2)
	var crate := _sprite("Crate", 32, 32)
	doc["assets"] = {"sprites": {slime["sprite_id"]: slime, crate["sprite_id"]: crate}}
	var def: Dictionary = doc["definition"]
	def["player"]["sprite"] = slime["sprite_id"]
	def["enemy_types"] = [{"id": "my-enemy-1", "name": "Slime", "sprite": slime["sprite_id"], "base": "tank", "radius": 7, "height": 12}]
	def["block_types"] = [{"id": "my-block-1", "name": "Crate", "sprite": crate["sprite_id"], "base": "brick"}]
	def["enemies"] = [{"type": "my-enemy-1", "x": 120, "at": 330}]
	def["blocks"] = [{"type": "my-block-1", "x": 0, "at": 480}]
	return doc


func _sim(def: Dictionary) -> ShooterSim:
	var errors := ArcadeFormat.validate_definition(def)
	check.call(errors.is_empty(), "test level is valid: %s" % ", ".join(errors))
	var sim := ShooterSim.new()
	sim.setup(def, BlockCompiler.new(ShooterBlocks.library()).compile(def["rules"]).program)
	return sim


# --- Format --------------------------------------------------------------------------

func test_sprite_text_round_trip() -> void:
	var sprite := _sprite("Slime", 24, 10, 3)
	var errors := PackedStringArray()
	var back := SpriteLibrary.from_text(SpriteLibrary.to_text(sprite), errors)
	check.call(errors.is_empty() and back["title"] == "Slime" and back["frames"].size() == 3, "a sprite survives saving: %s" % ", ".join(errors))
	check.call(SpriteFormat.images(back)[2].get_pixel(12, 12).is_equal_approx(Color.BLUE), "with its pixels")
	check.call(SpriteFormat.art_rect(SpriteFormat.images(back)) == Rect2i(7, 7, 10, 10), "and the art's box is found")
	back["format_version"] = 99
	check.call("\n".join(SpriteFormat.prepare(back).errors).contains("newer version"), "a sprite from a newer version is refused")


func test_broken_sprites_are_refused() -> void:
	check.call("\n".join(SpriteFormat.validate(SpriteFormat.new_sprite())).contains("Nothing is drawn"), "an empty sprite is not usable")
	for bad in [
		["sprite_id", "../designs/game", "id is broken"], ["sprite_id", 5, "id is broken"], ["title", " ", "needs a name"],
		["title", "x".repeat(41), "needs a name"], ["tags", ["x".repeat(21)], "tags"], ["tags", "enemy", "tags"], ["fps", 0, "animation speed"],
		["width", 65, "up to 64"], ["width", 1e12, "up to 64"], ["width", 15, "Frame 1 is broken"], ["height", 2.5, "up to 64"], ["frames", [], "1 to 4 frames"],
		["frames", ["not pixels"], "Frame 1 is broken"], ["frames", [7], "Frame 1 is broken"], ["version", "x", "version number"], ["format", 3, "not a GameCrafters sprite"],
	]:
		var sprite := _sprite("Slime")
		sprite[bad[0]] = bad[1]
		var errors := "\n".join(SpriteFormat.validate(sprite))
		check.call(errors.contains(bad[2]), "%s = %s is refused: %s" % [bad[0], str(bad[1]).left(20), errors])
	var many := _sprite("Slime")
	many["frames"] = [many["frames"][0], many["frames"][0], many["frames"][0], many["frames"][0], many["frames"][0]]
	check.call("\n".join(SpriteFormat.validate(many)).contains("1 to 4 frames"), "five frames are too many")


func test_palettes() -> void:
	for id in SpritePalettes.PALETTES:
		check.call(SpritePalettes.colors(id).size() == 16, "%s has 16 colors" % id)
	check.call(SpritePalettes.nearest("arcade16", Color("fefefe")) == Color.WHITE, "a color snaps to the closest palette color")
	check.call(SpritePalettes.nearest("", Color("123456")) == Color("123456"), "without a palette it stays")


# --- Games ---------------------------------------------------------------------------

func test_v8_design_migrates() -> void:
	var doc := ArcadeFormat.new_document("Old")
	doc["format_version"] = 8
	for key in ["enemy_types", "block_types"]:
		doc["definition"].erase(key)
	doc["definition"]["player"].erase("sprite")
	var r := ArcadeFormat.prepare(doc)
	check.call(r.ok() and r.was_migrated(), "v8 design upgrades: %s" % ", ".join(r.errors))
	var def: Dictionary = r.document["definition"]
	check.call(def["enemy_types"] == [] and def["block_types"] == [] and def["player"]["sprite"] == "", "without own types")


func test_package_carries_sprites() -> void:
	var doc := _design()
	var errors := PackedStringArray()
	var r := ArcadeFormat.prepare(GamePackage.from_bytes(GamePackage.to_bytes(doc), errors))
	check.call(errors.is_empty() and r.ok(), "the package loads: %s %s" % [", ".join(errors), ", ".join(r.errors)])
	check.call(r.document["assets"]["sprites"].keys().size() == 2, "with both sprites")
	var art := GameArt.new(r.document["definition"], r.document["assets"])
	check.call(art.enemy_color("my-enemy-1").is_equal_approx(Color.RED), "and they can be drawn")
	check.call(art.block_texture("my-block-1").get_size() == Vector2(16, 16), "blocks are scaled to the grid")
	check.call(art.block_texture("my-block-1", 1) != art.block_texture("my-block-1"), "a damaged one looks different")


func test_own_types_validated() -> void:
	var doc := _design()
	doc["assets"]["sprites"].erase(doc["definition"]["player"]["sprite"])
	var errors := "\n".join(ArcadeFormat.prepare(doc).errors)
	check.call(errors.contains("The player ship uses a sprite that is missing") and errors.contains("\"Slime\" uses"), "missing sprites reported: %s" % errors)
	check.call(GameArt.new(doc["definition"], doc["assets"]).enemy_color("my-enemy-1") == PixelSprites.COLORS["tank"], "and drawn as the built-in type")
	for bad in [["base", "dragon", "unknown enemy"], ["radius", 99, "hit size"], ["id", "grunt", "share the id"], ["name", 4, "types is broken"], ["height", null, "hit size"]]:
		var def: Dictionary = _design()["definition"]
		def["enemy_types"][0][bad[0]] = bad[1]
		errors = "\n".join(ArcadeFormat.validate_definition(def))
		check.call(errors.contains(bad[2]), "%s = %s is reported: %s" % [bad[0], bad[1], errors])
	var def: Dictionary = _design()["definition"]
	def["enemy_types"] = []
	def["rules"] = [ArcadeFormat.points_rule("my-enemy-1", 5)]
	errors = "\n".join(ArcadeFormat.validate_definition(def))
	check.call(errors.contains("Enemy 1 has an unknown type") and errors.contains("Rule 1 names an enemy"), "uses of a missing type reported: %s" % errors)


func test_own_enemy_in_a_game() -> void:
	var def: Dictionary = _design()["definition"]
	def["rules"] = [ArcadeFormat.points_rule("my-enemy-1", 70), ArcadeFormat.points_rule("tank", 1000)]
	var sim := _sim(def)
	for t in 60 * 3:
		sim.step(STILL)
	check.call(sim.enemies.size() == 1 and sim.enemies[0]["hp"] == 5 and sim.enemies[0]["radius"] == 7.0, "it has the base type's health and its own hit size")
	sim._damage(sim.enemies[0], 5)
	sim.step(STILL)
	check.call(sim.enemies.is_empty() and sim.score == 70, "rules tell it apart from its base type (score %d)" % sim.score)


func test_tall_enemies_start_off_screen() -> void:
	var def: Dictionary = _design()["definition"]
	def["enemy_types"][0].merge({"height": 64, "radius": 30}, true)
	def["enemies"] = []
	def["rules"] = [{"event": "game_start", "actions": [{"block": "spawn_enemy", "params": {"type": "my-enemy-1", "x": 120}}]}]
	var sim := _sim(def)
	check.call(sim.enemies[0]["pos"].y == -32.0, "a 64 pixel enemy starts fully above the screen (%s)" % sim.enemies[0]["pos"].y)
	sim.enemies[0]["pos"].y = 350.0
	sim.player_lives = 9
	sim.step(STILL)
	check.call(sim.enemies.size() == 1, "and only leaves when all of it is below")


func test_own_block_in_a_game() -> void:
	var def: Dictionary = _design()["definition"]
	for col in range(1, 15):
		def["blocks"].append({"type": "steel", "x": col * 16, "at": 480})
	check.call(ArcadeFormat.blocked_at(def) == -1, "a brick-like block counts as a way through")
	var sim := _sim(def)
	for i in 3:
		check.call(sim.blocks.has(Vector2i(0, 30)), "it stands before hit %d" % (i + 1))
		sim._damage_block(Vector2i(0, 30), 1)
	check.call(not sim.blocks.has(Vector2i(0, 30)), "and breaks after three hits")
	def["block_types"][0]["base"] = "steel"
	check.call(ArcadeFormat.blocked_at(def) == 480, "as steel it closes the path")


func test_runtime_plays_with_sprites() -> void:
	var r := ArcadeFormat.prepare(_design())
	var runtime := ShooterRuntime.new()
	root.add_child(runtime)
	runtime.assets = r.document["assets"]
	var errors := runtime.load_game(r.document["definition"], GameSession.new("test", true))
	check.call(errors.is_empty() and runtime.view.art.sprites.has(r.document["definition"]["player"]["sprite"]), "the runtime loads the sprites: %s" % ", ".join(errors))
	var id: String = r.document["definition"]["player"]["sprite"]
	check.call(runtime.view.art.sprites.frame_at(id, 0) == 0 and runtime.view.art.sprites.frame_at(id, 10) == 1 and runtime.view.art.sprites.frame_at(id, 20) == 0, "frames change at the sprite's speed")
	runtime.unload()
	runtime.free()


# --- Editors -------------------------------------------------------------------------

func _pixel_editor() -> PixelEditor:
	var editor := PixelEditor.new()
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	await root.get_tree().process_frame
	editor._canvas.size = Vector2(600, 500)
	return editor


func _stroke(canvas: PixelCanvas, from: Vector2i, to: Vector2i, button := MOUSE_BUTTON_LEFT) -> void:
	var at := func(p: Vector2i): return canvas.origin() + (Vector2(p) + Vector2(0.5, 0.5)) * canvas.zoom()
	var press := InputEventMouseButton.new()
	press.button_index = button
	press.pressed = true
	press.position = at.call(from)
	canvas._gui_input(press)
	var move := InputEventMouseMotion.new()
	move.position = at.call(to)
	canvas._gui_input(move)
	var release := InputEventMouseButton.new()
	release.button_index = button
	release.position = move.position
	canvas._gui_input(release)


func test_drawing_tools_and_undo() -> void:
	var e := await _pixel_editor()
	check.call(e._validate().is_empty(), "the starter sprite is valid: %s" % ", ".join(e._validate()))
	e._new_sprite()
	e._set_color(Color("ff0000"))
	_stroke(e._canvas, Vector2i(0, 8), Vector2i(15, 8))
	check.call(range(16).all(func(x): return e.frames[0].get_pixel(x, 8) == Color("ff0000")), "a fast stroke has no holes")
	check.call(e.dirty and e._undo.size() == 1, "one stroke is one undo step")
	_stroke(e._canvas, Vector2i(0, 8), Vector2i(15, 8))
	check.call(e._undo.size() == 1, "a stroke that changes nothing is none")
	e._set_color(Color("00ff00"))
	e._set_tool("fill")
	_stroke(e._canvas, Vector2i(3, 2), Vector2i(3, 2))
	check.call(e.frames[0].get_pixel(15, 0) == Color("00ff00") and e.frames[0].get_pixel(0, 9).a == 0.0, "fill stops at the line")
	e._set_tool("pick")
	_stroke(e._canvas, Vector2i(3, 8), Vector2i(3, 8))
	check.call(e._canvas.color == Color("ff0000") and e._canvas.tool == "pencil", "the picker takes a color and goes back to the pencil")
	_stroke(e._canvas, Vector2i(0, 8), Vector2i(1, 8), MOUSE_BUTTON_RIGHT)
	check.call(e.frames[0].get_pixel(1, 8).a == 0.0, "right click erases")
	e._canvas.mirror = true
	_stroke(e._canvas, Vector2i(2, 12), Vector2i(2, 12))
	check.call(e.frames[0].get_pixel(13, 12) == Color("ff0000"), "mirror draws on both halves")
	for i in 4:
		e._undo_step(e._undo, e._redo, "undo")
	check.call(not SpriteFormat.art_rect(e.frames).has_area(), "undo goes back to the empty canvas")
	e._undo_step(e._redo, e._undo, "redo")
	check.call(e.frames[0].get_pixel(5, 8) == Color("ff0000"), "and redo brings it back")
	e.free()


func test_palette_frames_and_size() -> void:
	var e := await _pixel_editor()
	e._new_sprite()
	e._set_color(Color("f8f8f8"))
	_stroke(e._canvas, Vector2i(4, 4), Vector2i(11, 11))
	e._on_palette_selected(1)
	check.call(e._canvas.color == Color.WHITE and e._swatches.get_child_count() == 16, "the drawing color snaps to the palette")
	check.call(e._fit_button.visible, "colors outside the palette can be fitted")
	e._fit_to_palette()
	check.call(e.frames[0].get_pixel(4, 4) == Color.WHITE and not e._fit_button.visible, "and then match it")
	for i in 5:
		e._add_frame()
	check.call(e.frames.size() == 4 and e.frame == 3, "at most four frames")
	_stroke(e._canvas, Vector2i(0, 0), Vector2i(0, 0))
	check.call(e.frames[3].get_pixel(0, 0).a == 1.0 and e.frames[0].get_pixel(0, 0).a == 0.0, "frames are drawn on separately")
	e._move_frame(-3 + 2)
	check.call(e.frame == 2 and e.frames[2].get_pixel(0, 0).a == 1.0, "a frame can be moved")
	e._delete_frame()
	check.call(e.frames.size() == 3, "and deleted")
	e.resize_canvas(32, 24)
	check.call(e.frames[0].get_size() == Vector2i(32, 24) and e.frames[0].get_pixel(12, 8) == Color.WHITE, "a bigger canvas keeps the drawing in the middle")
	e._undo_step(e._undo, e._redo, "undo")
	check.call(e.frames[0].get_size() == Vector2i(16, 16) and int(e.sprite["width"]) == 16 and e._validate().is_empty(), "undo restores the size: %s" % ", ".join(e._validate()))
	e.free()


func test_draw_save_and_use_in_arcade() -> void:
	var e := await _pixel_editor()
	e._title_edit.text = "Test Slime"
	e._title_edit.text_changed.emit("Test Slime")
	e._save()
	var id: String = e.sprite["sprite_id"]
	check.call(not e.dirty and int(SpriteLibrary.find(id)["version"]) == 1, "the sprite is saved: %s" % e._status.text)
	var arcade: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
	root.add_child(arcade)
	await root.get_tree().process_frame
	var panel: SpritePanel = arcade._sprite_panel
	var def: Dictionary = arcade.document["definition"]
	var rule_count: int = def["rules"].size()
	check.call(panel._saved.any(func(s): return s["sprite_id"] == id), "the Arcade editor lists it")
	var saved := SpriteLibrary.find(id)
	var type := panel.add_role(saved, "enemy", "zigzag")
	check.call(arcade._canvas.tool == type and def["enemy_types"][0]["name"] == "Test Slime", "adding it as an enemy selects its tool")
	check.call(def["rules"].size() == rule_count + 1, "and adds a scoring rule")
	var second := panel.add_role(saved, "enemy", "boss")
	check.call(def["enemy_types"][1]["name"] == "Test Slime 2" and second != type, "one sprite can be two enemies")
	var block := panel.add_role(saved, "block", "spikes")
	panel.add_role(saved, "player", "")
	check.call(def["player"]["sprite"] == id and arcade.document["assets"]["sprites"].size() == 1, "all roles share one copy of the sprite")
	def["enemies"].append({"type": type, "x": 100, "at": 700})
	def["blocks"].append({"type": block, "x": 0, "at": 800})
	arcade._on_changed()
	check.call(arcade._validate().is_empty(), "the design is valid: %s" % ", ".join(arcade._validate()))
	arcade._start_playtest()
	check.call(arcade._runtime != null, "and plays: %s" % arcade._status.text)
	arcade._stop_playtest()
	# Draw on, save again: the game follows, and keeps a hit size set by hand.
	def["enemy_types"][1]["radius"] = 20
	e._title_edit.text_changed.emit("Big Slime")
	e.resize_canvas(48, 48)
	e._set_color(Color.WHITE)
	_stroke(e._canvas, Vector2i(0, 0), Vector2i(47, 47))
	e._save()
	arcade.studio_shown()
	check.call(def["enemy_types"][0]["name"] == "Big Slime" and def["enemy_types"][0]["height"] == 48 and def["enemy_types"][0]["radius"] == 24, "a new version updates the game's types")
	check.call(def["enemy_types"][1]["radius"] == 20 and def["enemy_types"][1]["height"] == 48, "but not a hit size set by hand")
	check.call(arcade._status.text.contains("Big Slime") and arcade.dirty, "and says so: %s" % arcade._status.text)
	# Taking roles out.
	arcade._canvas.tool = type
	panel.remove_type("enemy_types", type)
	check.call(def["enemies"].back()["type"] == "zigzag" and arcade._canvas.tool == "select", "a removed type leaves the built-in one behind")
	panel.remove_type("enemy_types", second)
	panel.remove_type("block_types", block)
	check.call(def["blocks"].back()["type"] == "spikes" and def["rules"].size() == rule_count, "its scoring rules go too")
	panel.clear_player()
	check.call(arcade.document["assets"]["sprites"].is_empty() and arcade._validate().is_empty(), "unused sprites leave the package: %s" % ", ".join(arcade._validate()))
	DirAccess.remove_absolute(SpriteLibrary.saved_path(id))
	e.queue_free()
	arcade.queue_free()
	await root.get_tree().process_frame


func test_level_map_places_own_types() -> void:
	var doc := _design()
	var canvas := LevelCanvas.new()
	canvas.size = Vector2(600, 700)
	root.add_child(canvas)
	canvas.set_definition(doc["definition"], doc["assets"])
	canvas.tool = "my-enemy-1"
	canvas._on_left_press(canvas.level_to_screen(60, 400), false)
	check.call(doc["definition"]["enemies"].back() == {"type": "my-enemy-1", "x": 60, "at": 400}, "an own enemy is placed like a built-in one")
	canvas.tool = "my-block-1"
	canvas._on_left_press(canvas.level_to_screen(40, 360), false)
	check.call(doc["definition"]["blocks"].back()["type"] == "my-block-1", "and so is an own block")
	canvas.free()


func test_broken_own_types_do_not_open() -> void:
	var arcade: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
	root.add_child(arcade)
	await root.get_tree().process_frame
	var doc := _design()
	doc["definition"]["enemy_types"][0].erase("base")
	arcade._open_document(doc, PackedStringArray())
	check.call(arcade._status.text.begins_with("Could not open"), "a design with broken types is refused: %s" % arcade._status.text)
	doc = _design()
	doc["assets"] = {}
	arcade._open_document(doc, PackedStringArray())
	check.call(arcade._status.text.begins_with("Opened") and arcade._problems.text.contains("missing"), "one with missing sprites opens and says so")
	arcade.queue_free()
	await root.get_tree().process_frame


# --- States (sprite format 2) -----------------------------------------------------------

## Fills the canvas of a state with one color per frame.
func _add_state(sprite: Dictionary, state: String, color: Color) -> void:
	var img := SpriteFormat.new_image(int(sprite["width"]), int(sprite["height"]))
	img.fill_rect(Rect2i(0, 4, 16, 8), color)
	SpriteFormat.set_state_images(sprite, state, [img])


func test_states_format() -> void:
	var old := _sprite("Old")
	old["format_version"] = 1
	old.erase("states")
	var r := SpriteFormat.prepare(old)
	check.call(r.ok() and r.document["states"] == {} and r.document["frames"] == old["frames"], "a format 1 sprite opens without states")
	var s := _sprite("Walker")
	_add_state(s, "left", Color.GREEN)
	var errors := PackedStringArray()
	var back := SpriteLibrary.from_text(SpriteLibrary.to_text(s), errors)
	check.call(errors.is_empty() and SpriteFormat.images(back, "left")[0].get_pixel(0, 5).is_equal_approx(Color.GREEN), "states survive saving")
	for wrong in [[], {"fly": s["frames"]}, {"left": []}, {"left": ["x"]}, {"left": 3}, {"left": [Marshalls.raw_to_base64(SpriteFormat.new_image(16, 16).get_data())]}]:
		s["states"] = wrong
		check.call(not SpriteFormat.prepare(s).ok(), "refused: %s" % str(wrong).left(40))


func test_state_from_movement() -> void:
	var all := SpriteFormat.STATES.keys()
	var up := Vector2.UP
	var right := Vector2.RIGHT
	for c in [[Vector2(0, -1), "forward"], [Vector2(0, 1), "back"], [Vector2(-1, 0), "left"], [Vector2(1, 0), "right"], [Vector2(1, -1), "right"], [Vector2.ZERO, "idle"], [Vector2(0.05, 0), "idle"]]:
		check.call(SpriteMotion.pick(c[0], up, right, false, all) == c[1], "moving %s shows %s" % c)
	check.call(SpriteMotion.pick(Vector2.ZERO, up, right, true, all) == "turn" and SpriteMotion.pick(Vector2(1, 0), up, right, true, all) == "right", "turning shows when it stands still")
	check.call(SpriteMotion.pick(Vector2(1, -1), up, right, false, ["forward"]) == "forward" and SpriteMotion.pick(Vector2(1, 0), up, right, false, ["forward"]) == "idle", "missing states fall back")


func test_states_in_games() -> void:
	for scroll in ["up", "right", "none"]:
		var doc := ArcadeFormat.new_document("States", scroll)
		var ship := _sprite("Ship", 16, 8)
		var bug := _sprite("Bug", 16, 8)
		for state in SpriteFormat.STATES:
			_add_state(ship, state, Color.GREEN)
			_add_state(bug, state, Color.GREEN)
		doc["assets"] = {"sprites": {ship["sprite_id"]: ship, bug["sprite_id"]: bug}}
		var def: Dictionary = doc["definition"]
		def["player"]["sprite"] = ship["sprite_id"]
		def["enemy_types"] = [{"id": "my-enemy-1", "name": "Bug", "sprite": bug["sprite_id"], "base": "grunt", "radius": 4, "height": 8, "turns": true}]
		if scroll == "none":
			def["waves"][0].merge({"delay": 0, "groups": [{"type": "my-enemy-1", "count": 1}]}, true)
		else:
			def["enemies"] = [{"type": "my-enemy-1", "x": 60, "at": 330}]
		var r := ArcadeFormat.prepare(doc)
		check.call(r.ok(), "%s: the game is valid: %s" % [scroll, ", ".join(r.errors)])
		var runtime := ShooterRuntime.new()
		root.add_child(runtime)
		runtime.assets = r.document["assets"]
		runtime.load_game(r.document["definition"], GameSession.new("test", true))
		runtime.start()
		runtime.set_physics_process(false)
		var shows := func(controls: Dictionary) -> String:
			for i in 12:
				runtime.step_once(controls)
			return runtime.view._motion.state_of("player")
		check.call(shows.call({}) == "idle", "%s: the ship is idle" % scroll)
		var ahead := {"x": 1.0} if scroll == "right" else {"y": -1.0}
		var side := {"y": 1.0} if scroll == "right" else {"x": 1.0}
		check.call(shows.call(ahead) == "forward" and shows.call(side) == "right", "%s: it shows where it flies" % scroll)
		for i in 60:
			runtime.step_once({})
		var enemies: Array = runtime.sim.enemies
		check.call(enemies.size() == 1 and runtime.view._motion.state_of(enemies[0]["id"]) == "forward", "%s: an enemy that comes closer moves forward" % scroll)
		await root.get_tree().process_frame
		runtime.unload()
		runtime.free()


func test_turned_sprites() -> void:
	var s := _sprite("Arrow", 16, 0)
	var img := SpriteFormat.new_image(16, 16)
	img.fill_rect(Rect2i(6, 2, 4, 12), Color.RED)
	img.fill_rect(Rect2i(6, 2, 4, 2), Color.BLUE)  # its front, facing up
	SpriteFormat.set_images(s, [img])
	var sprites := SpriteSet.new({"sprites": {s["sprite_id"]: s}})
	for c in [[2, Vector2(1, 0)], [4, Vector2(0, 1)], [6, Vector2(-1, 0)], [1, Vector2(1, -1).normalized()], [5, Vector2(-1, 1).normalized()]]:
		var turned: Image = sprites._turned_texture(s["sprite_id"], "idle", 0, c[0]).get_image()
		var middle := Vector2(turned.get_size()) / 2.0
		check.call(turned.get_pixelv(Vector2i((middle + c[1] * 5.0).floor())) == Color.BLUE and turned.get_pixelv(Vector2i((middle - c[1] * 5.0).floor())) == Color.RED, "turned by %d eighths, its front points there" % c[0])
	var count := 0
	var quarter: Image = sprites._turned_texture(s["sprite_id"], "idle", 0, 2).get_image()
	for y in quarter.get_height():
		for x in quarter.get_width():
			count += int(quarter.get_pixel(x, y).a > 0)
	check.call(count == 48, "a quarter turn keeps every pixel: %d" % count)


func test_fighter_sprites() -> void:
	var old := _sprite("Old")
	_add_state(old, "forward", Color.GREEN)
	old["format_version"] = 2
	old.erase("use")
	var r := SpriteFormat.prepare(old)
	check.call(r.ok() and r.document["use"] == "ship" and r.document["states"].has("forward"), "a format 2 sprite is one for ships: %s" % r.errors)
	r.document["use"] = "boat"
	check.call(not SpriteFormat.validate(r.document).is_empty(), "an unknown use is refused")

	var all: Array = SpriteFormat.STATES_OF["ship"] + SpriteFormat.STATES_OF["fighter"] + SpriteFormat.STATES_OF["stage"]
	check.call(all == SpriteFormat.STATES.keys(), "every state belongs to one use")
	for pose in FighterArt.POSES:
		check.call(pose == "idle" or FighterStates.FOR_POSE.has(pose), "pose %s has frames of its own" % pose)
	for pose in FighterStates.FOR_POSE:
		check.call(FighterStates.FOR_POSE[pose].all(func(s): return s in SpriteFormat.STATES_OF["fighter"]) and FighterArt.POSES.has(pose), "its states exist")
	check.call(FighterStates.pick("sweep", ["punch", "walk"]) == "punch" and FighterStates.pick("sweep", ["walk"]) == "", "a missing kick shows the punch, and otherwise nothing")
	check.call([0.0, 0.4, 0.5, 0.8, 1.0].map(func(p): return FighterStates.frame_of("punch", "jab", 3, p)) == [0, 0, 1, 2, 2], "the second frame of an attack is the hit")
	check.call(FighterStates.frame_of("fall", "fall", 3, 0.99) == 1 and FighterStates.frame_of("fall", "lie", 3, 1.0) == 2 and FighterStates.frame_of("fall", "fall", 1, 0.5) == 0, "the last frame lies on the floor")
	check.call(FighterStates.frame_of("walk", "walk", 4, -1.0) == -1, "walking repeats")

	var template := FighterTemplate.build()
	check.call(SpriteFormat.validate(template).is_empty() and template["states"].keys() == SpriteFormat.STATES_OF["fighter"], "the ready fighter has every frame type")
	var e := await _pixel_editor()
	check.call(e._states_box.get_child_count() == 6, "ships have five optional types")
	e._new_fighter()
	check.call(e._states_box.get_child_count() == 13 and e._state_tip.text.begins_with("Idle"), "a fighter has twelve")
	e._new_from_template()
	e._show_state("punch")
	check.call(e.frames.size() == 3 and e._validate().is_empty() and "Frame 2 is the hit" in e._state_tip.text.replace("frame", "Frame"), "each says what it is for")
	e._on_use_selected("ship")
	check.call(e._states_box.get_child_count() == 18 and e.states.has("punch"), "what is drawn stays when the use changes")
	e._undo_step(e._undo, e._redo, "undo")
	check.call(e.sprite["use"] == "fighter" and e.to_document()["use"] == "fighter", "undo brings the use back")
	e.free()


func test_draw_states() -> void:
	var e := await _pixel_editor()
	e._new_sprite()
	_stroke(e._canvas, Vector2i(4, 4), Vector2i(11, 4))
	check.call(e._states_box.get_child_count() == 6 and e._remove_state_button.disabled, "idle and five optional states")
	e._show_state("left")
	check.call(e.state == "left" and e.frames[0].get_pixel(5, 4).a == 1.0, "a new state starts as a copy")
	_stroke(e._canvas, Vector2i(0, 9), Vector2i(0, 9))
	check.call(e.states["idle"][0].get_pixel(0, 9).a == 0.0 and e.frames[0].get_pixel(0, 9).a == 1.0, "and is drawn on its own")
	e._add_frame()
	e._show_state("right")
	e._flip_frames()
	check.call(e.frames.size() == 2 and e.frames[0].get_pixel(15, 9).a == 1.0 and e.states["left"][0].get_pixel(15, 9).a == 0.0, "right can be a flipped left")
	e.resize_canvas(24, 24)
	check.call(e._validate().is_empty() and e.states["left"][1].get_size() == Vector2i(24, 24), "all states get the new size: %s" % ", ".join(e._validate()))
	var doc := e.to_document()
	check.call(doc["states"].keys() == ["left", "right"] and doc["states"]["left"].size() == 2, "states are saved")
	e._remove_state()
	check.call(e.state == "idle" and not e.states.has("right"), "a state can be removed")
	e._undo_step(e._undo, e._redo, "undo")
	check.call(e.state == "right" and e.states.has("right"), "undo brings it back")
	for i in 20:
		e._undo_step(e._undo, e._redo, "undo")
	check.call(e.states.keys() == ["idle"] and not SpriteFormat.art_rect(e.frames).has_area(), "and goes back to the start")
	e._open_sprite(doc, "")
	check.call(e.state == "idle" and e.states.size() == 3 and not e.dirty, "a sprite with states opens")
	e.free()


# --- Stages ---------------------------------------------------------------------------

func test_stage_format() -> void:
	var errors := PackedStringArray()
	for look in BrawlerBlocks.LOOKS:
		var stage := StageTemplate.build(look)
		var text := SpriteLibrary.to_text(stage)
		var back := SpriteLibrary.from_text(text, errors)
		check.call(errors.is_empty() and text.length() < 200000, "%s: a stage of %d KB opens again: %s" % [look, text.length() / 1024, ", ".join(errors)])
		check.call(SpriteFormat.images(back, "wall")[0].get_data() == SpriteFormat.images(stage, "wall")[0].get_data(), "%s: its pixels are the same" % look)
	var near := StageArt.make_image("street", "near", 0)
	var cover := SpriteFormat.cover(StageTemplate.build("street"))
	check.call(cover.get_pixel(20, 100) == near.get_pixel(20, 100) and cover.get_pixel(20, 200) == near.get_pixel(20, 200), "its layers together look like the built-in one")
	check.call(not SpriteFormat.prepare(StageTemplate.empty()).ok(), "a stage needs a street")
	var breaks := {
		"another height": func(s): s["height"] = 200,
		"another width": func(s): s["width"] = 100,
		"a huge width": func(s): s["width"] = 1e12,
		"text for a height": func(s): s["height"] = "240",
		"two pictures in a layer": func(s): s["states"]["wall"].append(s["states"]["wall"][0]),
		"a fighter's state": func(s): s["states"]["walk"] = s["states"]["wall"],
		"a picture of another size": func(s): s["frames"] = [Marshalls.raw_to_base64(PackedByteArray([1, 2, 3, 4]).compress(FileAccess.COMPRESSION_DEFLATE))],
		"too many pixels": func(s): s["frames"] = [Marshalls.raw_to_base64(SpriteFormat.new_image(640, 480).get_data().compress(FileAccess.COMPRESSION_DEFLATE))],
		"no picture": func(s): s["frames"] = [""],
	}
	for what in breaks:
		var stage := StageTemplate.build("street")
		breaks[what].call(stage)
		check.call(not SpriteFormat.prepare(stage).ok(), "refused: %s" % what)
	var big := _sprite("Big")
	big["width"] = 320
	big["height"] = 240
	check.call(not SpriteFormat.prepare(big).ok(), "other sprites stay small")


func test_draw_a_stage() -> void:
	var e := await _pixel_editor()
	e._new_stage()
	check.call(e.is_stage() and e.frames[0].get_size() == Vector2i(320, 240) and not e._validate().is_empty(), "an empty stage")
	check.call(e._use_pick.disabled and e._height_pick.disabled and not e._add_frame_button.visible, "it stays a stage, without frames")
	e._set_color(Color("00ff00"))
	e._set_tool("box")
	_stroke(e._canvas, Vector2i(0, 138), Vector2i(319, 239))
	check.call(e._validate().is_empty() and e.frames[0].get_used_rect() == Rect2i(0, 138, 320, 102), "a box is a street: %s" % e.frames[0].get_used_rect())
	e._show_state("wall")
	check.call(not e.frames[0].get_used_rect().has_area(), "a new layer is empty")
	check.call(e._canvas.layers.size() == 1 and e._canvas.layers[0][2], "the street shows in front of it")
	e._set_tool("pencil")
	e._canvas.brush = 4
	_stroke(e._canvas, Vector2i(318, 20), Vector2i(318, 20))
	check.call(e.frames[0].get_pixel(317, 20).a == 1.0 and e.frames[0].get_pixel(0, 20).a == 1.0 and e.frames[0].get_pixel(1, 20).a == 0.0, "a wide brush goes on at the other edge")
	_stroke(e._canvas, Vector2i(-10, 50), Vector2i(-10, 50))
	check.call(e.frames[0].get_pixel(310, 50).a == 1.0, "the repeat beside it can be drawn on")
	e._canvas.brush = 1
	e._set_color(Color("ff0000"))
	e._set_tool("fill")
	_stroke(e._canvas, Vector2i(100, 100), Vector2i(100, 100))
	check.call(e.frames[0].get_pixel(5, 5) == Color("ff0000") and e.frames[0].get_pixel(317, 20) == Color("00ff00"), "fill leaves other colors")
	e._undo_step(e._undo, e._redo, "undo")
	check.call(e.state == "wall" and e.frames[0].get_pixel(5, 5).a == 0.0 and e.states["idle"][0].get_pixel(5, 200).a == 1.0, "undo takes only that back")
	e.resize_canvas(160, 240)
	e.resize_canvas(320, 240)
	check.call(e.states["idle"][0].get_used_rect() == Rect2i(0, 138, 320, 102), "a wider stage goes on with the same picture")
	e._canvas.zoom_by(1, Vector2(30, 40))
	var under: Vector2i = e._canvas.pixel_at(Vector2(30, 40))
	e._canvas.zoom_by(1, Vector2(30, 40))
	check.call(e._canvas.pixel_at(Vector2(30, 40)) == under, "zooming keeps the pixel under the mouse")
	e._canvas.pan_by(Vector2(1e6, 1e6))
	check.call(Rect2(Vector2.ZERO, e._canvas.size).has_point(e._canvas.origin()), "the picture cannot be lost from view")
	e._canvas.fit()
	e._new_sprite()
	check.call(e._add_frame_button.visible and not e._canvas.repeats and not e._use_pick.disabled and e._width_pick.get_item_index(320) < 0, "a small sprite is as before")
	e.free()


func test_stage_in_a_game() -> void:
	var stage := StageTemplate.build("harbor")
	stage["title"] = "Test dock"
	stage["version"] = 1
	SpriteLibrary.save(stage)
	var id: String = stage["sprite_id"]
	var arcade: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
	root.add_child(arcade)
	await root.get_tree().process_frame
	check.call(not arcade._sprite_panel._saved.any(func(s): return s["sprite_id"] == id), "a stage is not offered as an enemy")
	var doc := ArcadeFormat.new_document("Dock", ScrollFrame.WALK)
	StarterStage.fill(doc["definition"])
	arcade._open_document(doc, PackedStringArray())
	var def: Dictionary = arcade.document["definition"]
	var panel: SpritePanel = arcade._sprite_panel
	check.call(arcade._stage.stages.any(func(s): return s["sprite_id"] == id), "but as the look of a segment")
	arcade._stage.open_segment(0)
	await root.get_tree().process_frame
	var pick: OptionButton = arcade._stage.find_children("*", "OptionButton", true, false).filter(func(o): return o.tooltip_text.contains("PixelStudio"))[0]
	var at := range(pick.item_count).filter(func(i): return pick.get_item_text(i) == "Test dock")
	check.call(at.size() == 1, "it is in the list")
	pick.item_selected.emit(at[0])
	await root.get_tree().process_frame
	check.call(def["segments"][0].get("picture") == id and arcade.document["assets"]["sprites"].has(id) and arcade._validate().is_empty(), "the segment shows it: %s" % ", ".join(arcade._validate()))
	check.call(arcade._canvas.art.stage(def["segments"][0]).layers.size() == 4, "the map draws all layers")
	stage["version"] = 2
	SpriteFormat.set_state_images(stage, "wall", [SpriteFormat.new_image(320, 240)])
	stage["states"].erase("wall")
	SpriteLibrary.save(stage)
	arcade.studio_shown()
	check.call(arcade._canvas.art.stage(def["segments"][0]).layers.size() == 3, "a new version shows up in the game")
	# A copy of the segment joins it; the same built-in look does not.
	var other: Dictionary = def["segments"][0].duplicate()
	check.call(BrawlerFormat.joins_next([def["segments"][0], other], 0), "the same stage goes on")
	other.erase("picture")
	check.call(not BrawlerFormat.joins_next([def["segments"][0], other], 0), "but not into the built-in look")
	arcade._start_playtest()
	check.call(arcade._runtime != null, "it plays: %s" % arcade._status.text)
	for i in 3:
		await root.get_tree().process_frame
	arcade._stop_playtest()
	var bad: Dictionary = arcade.document.duplicate(true)
	bad["definition"]["player"]["sprite"] = id
	check.call(not ArcadeFormat.prepare(bad).ok(), "a stage cannot be the player")
	bad = arcade.document.duplicate(true)
	bad["assets"]["sprites"][id] = _sprite("Small")
	check.call(not ArcadeFormat.prepare(bad).ok(), "a small sprite cannot be a stage")
	panel.use_stage(def["segments"][0], {})
	check.call(not def["segments"][0].has("picture") and not arcade.document["assets"]["sprites"].has(id), "without it, the stage leaves the game")
	panel.use_stage(def["segments"].back(), stage)
	arcade._stage.remove_segment(def["segments"].size() - 1)
	check.call(not arcade.document["assets"]["sprites"].has(id), "as it does with its segment")
	DirAccess.remove_absolute(SpriteLibrary.saved_path(id))
	arcade.queue_free()
	await root.get_tree().process_frame


func test_foreground_fades() -> void:
	var stage := StageTemplate.build("street")
	var own := StagePicture.of(stage)
	var none: Array[Rect2] = []
	var post := 274 / StageArt.STRIP
	check.call(own.strength(post, 100, none) == 1.0, "a lamp is solid")
	check.call(is_equal_approx(own.strength(post, 100, [Rect2(90, 150, 20, 46)] as Array[Rect2]), StageArt.FADED), "but fades where someone is behind it")
	check.call(own.strength(post, 100, [Rect2(200, 150, 20, 46)] as Array[Rect2]) == 1.0, "not where nobody is")
	var arm := 250 / StageArt.STRIP
	check.call(own.strength(arm, 100, [Rect2(90, 150, 20, 46)] as Array[Rect2]) == 1.0, "nor high above their heads")
	check.call(StagePicture.of(_sprite("Small")) == null and StagePicture.of(null) == null, "only stages have layers")


func test_decorations() -> void:
	var sign := _sprite("Neon sign", 32, 16, 2)
	sign["version"] = 1
	SpriteLibrary.save(sign)
	var id: String = sign["sprite_id"]
	var arcade: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
	root.add_child(arcade)
	await root.get_tree().process_frame
	var panel: SpritePanel = arcade._sprite_panel
	check.call(panel._role_pick.is_item_disabled(SpritePanel.ROLES.find("decor")), "a flying game has no decorations")
	var doc := ArcadeFormat.new_document("Signs", ScrollFrame.WALK)
	StarterStage.fill(doc["definition"])
	arcade._open_document(doc, PackedStringArray())
	check.call(not panel._role_pick.is_item_disabled(SpritePanel.ROLES.find("decor")), "a beat 'em up does")
	var tool := panel.add_role(sign, "decor", "")
	var canvas: StageCanvas = arcade._stage_canvas
	var def: Dictionary = arcade.document["definition"]
	check.call(canvas.tool == tool and tool == "decor:" + id, "adding it picks its tool")
	canvas._press(canvas.stage_to_screen(Vector2(200, 80)))
	canvas._press(canvas.stage_to_screen(Vector2(220, 200)))
	check.call(def["decor"].size() == 2 and def["decor"][0] == {"sprite": id, "x": 200, "y": 80, "place": "behind", "flip": false}, "a click hangs it on the wall: %s" % str(def["decor"]))
	check.call(def["decor"][1]["place"] == "between" and canvas.decor == 1, "or puts it on the street, and selects it")
	check.call(arcade._validate().is_empty(), "the design is valid: %s" % ", ".join(arcade._validate()))
	arcade._use_select_tool()
	canvas._press(canvas.stage_to_screen(Vector2(200, 75)))
	canvas._move_held(canvas.stage_to_screen(Vector2(230, 95)))
	check.call(canvas.decor == 0 and Vector2(def["decor"][0]["x"], def["decor"][0]["y"]).distance_to(Vector2(230, 100)) < 2.0, "it can be dragged")
	var place: OptionButton = arcade._stage._decor_box.find_children("*", "OptionButton", true, false)[0]
	place.item_selected.emit(2)
	check.call(def["decor"][0]["place"] == "front", "and brought to the front")
	# It moves along with its segment.
	var first := int(def["segments"][0]["length"])
	var second := int(def["segments"][1]["length"])
	arcade._stage.move_segment(0, 1)
	check.call(def["decor"][0]["x"] == 230 + second and first > 0, "it moves with its segment")
	arcade._stage.move_segment(0, 1)
	arcade._start_playtest()
	check.call(arcade._runtime != null, "it plays: %s" % arcade._status.text)
	for i in 3:
		await root.get_tree().process_frame
	arcade._stop_playtest()
	var errors := PackedStringArray()
	var again := ArcadeFormat.prepare(GamePackage.from_bytes(GamePackage.to_bytes(arcade.document), errors))
	check.call(again.ok() and again.document["definition"]["decor"].size() == 2, "it is saved with the game")
	var breaks := {
		"an unknown place": func(d): d["decor"][0]["place"] = "sky",
		"a place outside": func(d): d["decor"][0]["y"] = 900,
		"a missing sprite": func(d): d["decor"][0]["sprite"] = "gone",
		"a broken list": func(d): d["decor"] = "x",
		"a broken sprite list": func(d): d["decor_sprites"] = [3],
	}
	for what in breaks:
		var bad: Dictionary = arcade.document.duplicate(true)
		breaks[what].call(bad["definition"])
		check.call(not ArcadeFormat.prepare(bad).ok(), "refused: %s" % what)
	canvas.select_decor(1)
	canvas.delete_selected()
	check.call(def["decor"].size() == 1 and canvas.decor == -1, "Delete takes it away")
	BrawlerFormat.remove_segment(def, 0)
	check.call(def["decor"].is_empty(), "and so does deleting its segment")
	canvas.tool = tool
	canvas._press(canvas.stage_to_screen(Vector2(100, 80)))
	panel.remove_decor(id)
	check.call(def["decor"].is_empty() and canvas.decor == -1 and canvas.tool == "select" and arcade.document["assets"]["sprites"].is_empty(), "taking the sprite out takes all of them away")
	check.call(arcade._validate().is_empty(), "the design is still valid: %s" % ", ".join(arcade._validate()))
	DirAccess.remove_absolute(SpriteLibrary.saved_path(id))
	arcade.queue_free()
	await root.get_tree().process_frame
