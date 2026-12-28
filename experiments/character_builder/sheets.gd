extends SceneTree
## Draws pictures of everything in looks.json, to judge the graphics:
##   godot --path . --script res://experiments/character_builder/sheets.gd -- <folder for the pictures>
## It needs a window (no --headless), because it renders in 3D.

const BACK := Color("4a4a60")

var _maker := SpriteMakerTest.new()
var _to := "user://sheets"


func _initialize() -> void:
	_go()


func _go() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		_to = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_to)
	var wrong := CharacterLooks.problems()
	for p in wrong:
		print("PROBLEM: ", p)
	if CharacterLooks.data().is_empty():
		quit(1)
		return
	root.add_child(_maker)
	await process_frame
	await _presets()
	for slot in CharacterLooks.SHAPES.keys() + ["head_shape"]:
		await _slot(slot)
	await _eyes()
	await _expressions()
	print("Pictures are in ", ProjectSettings.globalize_path(_to), ". Problems: ", wrong.size())
	quit(0 if wrong.is_empty() else 1)


func _sheet(columns: int, rows: int) -> Image:
	var out := Image.create(columns * 64, rows * 64, false, Image.FORMAT_RGBA8)
	out.fill(BACK)
	return out


func _put(sheet: Image, picture: Image, column: int, row: int) -> void:
	sheet.blend_rect(picture, Rect2i(0, 0, 64, 64), Vector2i(column, row) * 64)


func _save(sheet: Image, name: String) -> void:
	sheet.resize(sheet.get_width() * 3, sheet.get_height() * 3, Image.INTERPOLATE_NEAREST)
	sheet.save_png(_to.path_join(name + ".png"))


## Every preset: five fighter poses, the portrait and the view from above.
func _presets() -> void:
	var sheet := _sheet(9, CharacterTest.PRESETS.size())
	var row := 0
	for name in CharacterTest.PRESETS:
		var c := CharacterTest.new_character(CharacterTest.PRESETS[name])
		var column := 0
		for f in [["idle", 0], ["walk", 1], ["hook", 1], ["kick", 1], ["fall", 0], ["lie", 0]]:
			_put(sheet, await _maker.make(c, f[0], f[1]), column, row)
			column += 1
		_put(sheet, await _maker.portrait(c), 6, row)
		_put(sheet, await _maker.portrait(c, true, 64, 90.0), 7, row)
		_put(sheet, await _maker.make(c, "stand", 0, true, 60.0, CharacterCafeRoom.PITCH, 64, Vector2(32, 48)), 8, row)
		row += 1
	_save(sheet, "presets")


## One row per choice: fighter, punch, back, and portraits half, front and side.
func _slot(slot: String) -> void:
	var all: Dictionary = CharacterLooks.data()[slot]
	var sheet := _sheet(6, all.size())
	var row := 0
	for id in all:
		var c := CharacterTest.new_character({slot: id, "outfit": "jacket"})
		if slot == "hair_top" and id != "short":
			c["hair_fringe"] = "none"
		_put(sheet, await _maker.make(c, "idle"), 0, row)
		_put(sheet, await _maker.make(c, "hook", 1), 1, row)
		_put(sheet, await _maker.make(c, "stand", 0, true, -90.0), 2, row)
		_put(sheet, await _maker.portrait(c), 3, row)
		_put(sheet, await _maker.portrait(c, true, 64, 90.0), 4, row)
		_put(sheet, await _maker.portrait(c, true, 64, 0.0), 5, row)
		row += 1
	_save(sheet, slot)


## Eye shapes in three sizes (half view, front, side), then brows and glasses.
func _eyes() -> void:
	var rows := []
	for id in CharacterLooks.data()["eye_shape"]:
		rows.append([{"eye_shape": id, "eyes": -0.8}, {"eye_shape": id}, {"eye_shape": id, "eyes": 0.8, "lashes": "long", "lips": "color"}])
	for id in CharacterLooks.data()["brow_shape"]:
		rows.append([{"brow_shape": id}, {"brow_shape": id, "skin": "8a5636", "hair": "2c2233"}, {"brow_shape": id, "skin": "ffdcc0", "hair": "e8cf7a"}])
	for id in CharacterLooks.data()["glasses"]:
		rows.append([{"glasses": id}, {"glasses": id, "skin": "8a5636"}, {"glasses": id, "face": 1.0}])
	var sheet := _sheet(9, rows.size())
	for row in rows.size():
		for i in 3:
			for view in 3:
				_put(sheet, await _maker.portrait(CharacterTest.new_character(rows[row][i]), true, 64, [60.0, 90.0, 0.0][view]), i * 3 + view, row)
	_save(sheet, "faces")


func _expressions() -> void:
	var all: Dictionary = CharacterLooks.data()["expression"]
	var sheet := _sheet(9, all.size())
	var row := 0
	for id in all:
		var column := 0
		for who in [{}, {"lashes": "long", "lips": "color", "brow_shape": "thin", "skin": "8a5636", "hair": "2c2233", "hair_back": "ponytail"}, {"age": "kid", "eyes": 0.9, "head": 0.8, "mouth": -0.8}]:
			for yaw in [60.0, 90.0, 0.0]:
				_put(sheet, await _maker.portrait(CharacterTest.new_character(who.merged({"expression": id})), true, 64, yaw), column, row)
				column += 1
		row += 1
	_save(sheet, "expressions")
