extends SceneTree
## Draws pictures of everything in looks.json and clothes.json, to judge the graphics:
##   godot --path . --script res://experiments/character_builder/sheets.gd -- <folder for the pictures> [heads | clothes]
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
	var what := OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else "all"
	await _presets()
	if what != "clothes":
		for slot in CharacterLooks.SHAPES.keys() + ["head_shape"]:
			await _slot(slot)
		await _eyes()
		await _expressions()
	if what != "heads":
		for slot in CharacterClothes.SLOTS:
			await _clothes(slot)
		await _outfits()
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
		var c := CharacterTest.new_character({slot: id, "top_wear": "jacket"})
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


## Two rows per piece of clothing. Above: a masculine and a feminine body, each standing,
## walking and kicking, then a heavy, a strong and a kid's body (empty where it is not for
## kids). Below: moves that pull at it, the back, from above, a portrait. Right: up close.
func _clothes(slot: String) -> void:
	var man := {"build": 0.5}
	var woman := {"build": -0.8, "chest": 0.4, "hair_back": "ponytail", "skin": "b87850", "hair": "2c2233", "top": "ff5d8f", "trim": "ffd166", "pants": "37406e"}
	var heavy := {"weight": 1.0, "skin": "ffdcc0", "top": "4fb06a", "trim": "fff2c0", "pants": "6b4a3a"}
	var strong := {"build": 1.0, "muscle": 1.0, "height": 0.4, "arm_size": 0.6, "skin": "8a5636", "top": "e8a33d", "trim": "5a3520", "pants": "5a4a7a"}
	var kid := {"age": "kid", "height": -1.0, "head": 0.8, "leg_length": -0.4, "hair_top": "tousled", "top": "4fb06a", "trim": "fff2c0", "pants": "4f6fc0", "shoes": "e5484d"}
	var all: Dictionary = CharacterLooks.data()[slot]
	var sheet := _sheet(15, all.size() * 2)
	var row := 0
	for id in all:
		var column := 0
		var close := 9
		for who in [man, woman, heavy, strong, kid]:
			var c := CharacterTest.new_character(who.merged({slot: id}))
			if slot == "bottom_wear":
				c["top_wear"] = "tank" if who == man else ("belly_top" if who == woman else "t_shirt")
			var fits := CharacterClothes.fits(slot, id, c["age"])
			for f in [["idle", 0], ["walk", 1], ["kick", 1]] if who in [man, woman] else [["idle", 0]]:
				if fits:
					_put(sheet, await _maker.make(c, f[0], f[1]), column, row)
				column += 1
			if who in [man, woman, kid]:
				if fits:
					sheet.blend_rect(await _maker.close_up(c, Vector2i(118, 128), 72.0, 50.0), Rect2i(0, 0, 118, 128), Vector2i(close, row) * 64)
				close += 2
		var c := CharacterTest.new_character(man.merged({slot: id}))
		column = 0
		for f in [["hook", 1], ["jump_kick", 0], ["fall", 0], ["lie", 0], ["stroll", 1]]:
			_put(sheet, await _maker.make(c, f[0], f[1]), column, row + 1)
			column += 1
		_put(sheet, await _maker.make(c, "stand", 0, true, -120.0), 5, row + 1)
		_put(sheet, await _maker.make(c, "stand", 0, true, 60.0, CharacterCafeRoom.PITCH, 64, Vector2(32, 48)), 6, row + 1)
		_put(sheet, await _maker.portrait(c), 7, row + 1)
		_put(sheet, await _maker.portrait(CharacterTest.new_character(woman.merged({slot: id}))), 8, row + 1)
		row += 2
	_save(sheet, slot)


## Every top (across) with every kind of bottoms (down).
func _outfits() -> void:
	var tops: Array = CharacterLooks.data()["top_wear"].keys()
	var bottoms: Array = CharacterLooks.data()["bottom_wear"].keys()
	var sheet := _sheet(tops.size(), bottoms.size())
	for x in tops.size():
		for y in bottoms.size():
			_put(sheet, await _maker.make(CharacterTest.new_character({"top_wear": tops[x], "bottom_wear": bottoms[y]}), "idle"), x, y)
	_save(sheet, "outfits")
