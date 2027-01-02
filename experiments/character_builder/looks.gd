class_name CharacterLooks
extends RefCounted
## The hairstyles, headwear, beards, noses, faces and shades of the slider test.
## They are pictures, not code, so they live in looks.json. LOOKS.md explains the file.

const PATH := "res://experiments/character_builder/looks.json"
## Choices made of 3D shapes on the head. id: [label, group of the shapes]
const SHAPES := {
	"hair_top": ["Hair", CharacterTest.Group.HAIR], "hair_fringe": ["Fringe", CharacterTest.Group.HAIR], "hair_back": ["Hair at the back", CharacterTest.Group.HAIR],
	"headwear": ["Headwear", CharacterTest.Group.HAT], "beard": ["Beard", CharacterTest.Group.HAIR], "nose_shape": ["Nose", CharacterTest.Group.HEAD],
}
## Choices that are drawn on the face as pixels.
const DRAWN := {"head_shape": "Head", "eye_shape": "Eyes", "brow_shape": "Eyebrows", "glasses": "Glasses", "expression": "Expression"}
const PART_COLORS := {
	"skin": CharacterTest.Mat.SKIN, "hair": CharacterTest.Mat.HAIR, "top": CharacterTest.Mat.TOP, "trim": CharacterTest.Mat.TRIM, "pants": CharacterTest.Mat.PANTS,
	"shoes": CharacterTest.Mat.SHOES, "dark": CharacterTest.Mat.EYE, "white": CharacterTest.Mat.WHITE, "hat": CharacterTest.Mat.HAT, "metal": CharacterTest.Mat.METAL,
}
## Letters in a pixel grid -> what they are painted with.
const LETTERS := {
	"K": "outline", "W": "white of the eye", "I": "eye color", "i": "eye color, darker", "H": "shine", "S": "skin shadow", "s": "skin light",
	"L": "lash", "B": "brow", "b": "brow, lighter", "M": "mouth line", "D": "inside of the mouth", "T": "teeth", "R": "colored lips", "r": "colored lips, lighter",
	"G": "glasses frame", "g": "glass",
}
const SIZES := ["small", "normal", "big"]
const VIEWS := ["full", "narrow", "side"]

static var _data := {}


static func data() -> Dictionary:
	if _data.is_empty():
		load_from(PATH, CharacterClothes.PATH)
	return _data


static func load_from(looks: String, clothes: String) -> void:
	_data = {}
	var heads = JSON.parse_string(FileAccess.get_file_as_string(looks))
	var wear = JSON.parse_string(FileAccess.get_file_as_string(clothes))
	if heads is Dictionary and wear is Dictionary:
		_data = heads.merged(wear)


## id -> name, for a list to pick from.
static func names(slot: String) -> Dictionary:
	var out := {}
	for id in data()[slot]:
		out[id] = data()[slot][id]["name"]
	return out


static func item(slot: String, id: String) -> Dictionary:
	return data()[slot].get(id, {"name": id, "parts": []})


## The choices that do not show: a helmet hides all hair, a mohawk or a bald head has
## no fringe, and a dress needs no pants.
static func hidden(c: Dictionary) -> Array:
	return item("headwear", c["headwear"]).get("hides", []) + item("hair_top", c["hair_top"]).get("hides", []) + item("top_wear", CharacterClothes.worn(c, "top_wear")).get("hides", [])


## The shapes of one choice, ready for [method shapes_of].
static func shapes(slot: String, id: String, wide: float) -> Array:
	return shapes_of(item(slot, id).get("parts", []), wide)


## [a, b, ra, rb, Mat, squash, edge] of every shape, in head sizes, x to the front, y up,
## z to the side. [param wide] moves the sides out with a wide face.
static func shapes_of(parts: Array, wide: float) -> Array:
	var out := []
	for p in parts:
		var a := _vector(p["a"])
		var b := _vector(p["b"]) if p.has("b") else a + Vector3(0.01, 0, 0)
		var r: Array = p["r"] if p["r"] is Array else [p["r"], p["r"]]
		var squash := _vector(p["squash"]) if p.has("squash") else Vector3.ONE
		squash.z *= wide
		for side in [1.0, -1.0] if p.get("mirror", false) else [1.0]:
			var to_side := Vector3(1, 1, side * wide)
			out.append([a * to_side, b * to_side, float(r[0]), float(r[1]), PART_COLORS[p.get("color", "hair")], squash, p.get("edge", false)])
	return out


static func _vector(v: Array) -> Vector3:
	return Vector3(v[0], v[1], v[2])


## A pixel grid of an eye, brow or glass: the nearest one there is for this view and size.
static func grid(entry: Dictionary, view: String, size := "normal") -> Array:
	var by_size: Dictionary = entry.get(size, entry.get("normal", entry))
	return by_size.get(view, by_size.get("full", []))


## What is wrong with the file, in words. Empty if it is fine.
static func problems() -> PackedStringArray:
	var out := PackedStringArray()
	var all := data()
	if all.is_empty():
		return ["looks.json or clothes.json is not valid JSON."]
	for slot in SHAPES:
		if not all.has(slot):
			out.append("\"%s\" is missing." % slot)
			continue
		for id in all[slot]:
			var at := "%s/%s" % [slot, id]
			var one: Dictionary = all[slot][id]
			if not one.has("name"):
				out.append(at + " has no name.")
			for other in one.get("hides", []):
				if not SHAPES.has(other):
					out.append("%s hides \"%s\", which does not exist." % [at, other])
			for p in one.get("parts", []):
				_check_part(out, at, p)
	for id in all.get("head_shape", {}):
		for key in ["skull", "jaw", "ears"]:
			_check_part(out, "head_shape/%s/%s" % [id, key], all["head_shape"][id].get(key, {}))
	for id in all.get("eye_shape", {}):
		for size in SIZES:
			for view in VIEWS:
				_check_grid(out, "eye_shape/%s/%s/%s" % [id, size, view], all["eye_shape"][id].get(size, {}).get(view, []))
	for kind in ["brow_shape", "glasses", "mouths"]:
		for id in all.get(kind, {}):
			var one: Dictionary = all[kind][id]
			for key in one:
				if one[key] is Array and not one[key].is_empty():
					_check_grid(out, "%s/%s/%s" % [kind, id, key], one[key])
				elif one[key] is Dictionary:
					for view in one[key]:
						_check_grid(out, "%s/%s/%s/%s" % [kind, id, key, view], one[key][view])
	for id in all.get("expression", {}):
		if not all["mouths"].has(all["expression"][id].get("mouth", "")):
			out.append("expression/%s needs a \"mouth\" that is in \"mouths\"." % id)
	out.append_array(CharacterClothes.problems())
	return out


static func _check_part(out: PackedStringArray, at: String, p: Dictionary) -> void:
	for key in ["a", "b", "squash"]:
		if (key == "a" or p.has(key)) and not (p.get(key) is Array and p[key].size() == 3):
			out.append("%s: \"%s\" needs three numbers." % [at, key])
	if not p.has("r"):
		out.append(at + ": \"r\" is missing.")
	if not PART_COLORS.has(p.get("color", "hair")):
		out.append("%s: there is no color \"%s\"." % [at, p["color"]])


static func _check_grid(out: PackedStringArray, at: String, rows: Array) -> void:
	if rows.is_empty():
		out.append(at + " is missing or empty.")
		return
	for row in rows:
		if str(row).length() != str(rows[0]).length():
			out.append(at + ": the rows have different lengths.")
			return
		for letter in str(row):
			if letter != "." and not LETTERS.has(letter):
				out.append("%s: \"%s\" is not a letter for a pixel." % [at, letter])
				return
