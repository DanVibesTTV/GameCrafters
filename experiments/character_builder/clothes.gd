class_name CharacterClothes
extends RefCounted
## Dresses a figure of the slider test. What the clothes look like is in
## clothes.json; LOOKS.md explains the file.
##
## Heights on the torso: 0 is the hip joint, 1 the shoulders. On an arm or a leg:
## 0 is where it starts, 1 the elbow or knee, 2 the hand or foot.

const PATH := "res://experiments/character_builder/clothes.json"
const SLOTS := {"top_wear": "Top", "bottom_wear": "Bottoms"}
## What a kid wears instead of something made for adults.
const FOR_KIDS := {"top_wear": "shirt_vest", "bottom_wear": "pants"}
const ANCHORS := ["torso", "arm", "leg"]
## Where the hips end and the waist begins.
const WAIST := 0.25
## A top that ends lower than this hangs over the pants, and hides the belt.
const TUCKED := 0.15
## How far above the hip joint pants end, in units.
const BELT := 1.9
const Mat := CharacterTest.Mat
const Group := CharacterTest.Group


## Kids only wear what covers the belly and the thighs. This goes by the measures
## in clothes.json, so it also holds for clothes that are added later.
static func fits(slot: String, id: String, age: String) -> bool:
	if age != "kid":
		return true
	var one := CharacterLooks.item(slot, id)
	if slot == "top_wear":
		var base: Dictionary = one["layers"][0]
		return base["hem"] <= WAIST and one.get("skirt", 1.0) >= 0.7
	return maxf(one.get("legs", 0.0), one.get("skirt", 0.0)) >= 0.6


## The id of what a character really wears.
static func worn(c: Dictionary, slot: String) -> String:
	return c[slot] if CharacterLooks.data()[slot].has(c[slot]) and fits(slot, c[slot], c["age"]) else FOR_KIDS[slot]


## The body below the neck with its clothes. [param body] holds the measures and
## joints from [method CharacterTest.figure].
static func dress(c: Dictionary, body: Dictionary) -> Array:
	var out := []
	var top := CharacterLooks.item("top_wear", worn(c, "top_wear"))
	var bottom := CharacterLooks.item("bottom_wear", worn(c, "bottom_wear"))
	if "bottom_wear" in top.get("hides", []):
		# The skirt of a dress has short shorts of its own.
		bottom = {"legs": 0.3, "skirt": top.get("skirt", 1.0), "flare": top.get("flare", 1.0), "color": "top"}
	_bottom(out, bottom, body, top["layers"][0]["hem"])
	_top(out, top, c, body)
	for item in [bottom, top]:
		for p in item.get("parts", []):
			_extra(out, p, item, body)
	return out


static func _mat(name: String) -> Mat:
	return CharacterLooks.PART_COLORS[name]


## A measure that is one number, or one for each end.
static func _pair(value: Variant) -> Vector2:
	return Vector2(value[0], value[1]) if value is Array else Vector2(value, value)


# --- Pants and skirts ---------------------------------------------------------------

static func _bottom(out: Array, item: Dictionary, body: Dictionary, hem: float) -> void:
	var mat := _mat(item.get("color", "pants"))
	var loose := _pair(item.get("loose", 0.0))
	for limb in body["legs"]:
		# Under a short skirt there are always short shorts. A knee that pushes against
		# a skirt from inside has its color.
		var inside: float = item.get("skirt", 0.0) - 0.1
		_sleeve(out, limb, maxf(item.get("legs", 0.0), maxf(inside, 0.3)), loose, mat, true, item.has("skirt"))
	var up: Vector3 = body["up"]
	var hip: Vector3 = body["hip"]
	var r: float = body["hip_r"] * (1.0 + 0.3 * loose.x)
	# They end straight at the belt.
	var hips := CharacterTest._part(hip, hip + up * BELT, r, lerpf(body["hip_r"], body["waist_r"], 0.6) * 1.03, mat, Group.BODY, Vector3(0.92, 1, 1.15), body["front"])
	hips["flat"] = Vector2(0, 1)
	out.append(hips)
	if item.has("skirt"):
		_skirt(out, item, body, mat)
	if item.has("belt") and hem >= TUCKED:
		out.append(CharacterTest._part(hip + up * (BELT - 0.1), hip + up * (BELT + 0.1), lerpf(body["hip_r"], body["waist_r"], 0.6) * 1.12, lerpf(body["hip_r"], body["waist_r"], 0.6) * 1.12, _mat(item["belt"]), Group.BODY, Vector3(0.95, 0.24, 1.2), body["front"]))


## A cone from the hips around both legs. Below the knees it follows the shins.
static func _skirt(out: Array, item: Dictionary, body: Dictionary, mat: Mat) -> void:
	var length: float = item["skirt"]
	var flare: float = item.get("flare", 1.0)
	# Out from the belt to the hips, then down.
	var from: Vector3 = body["hip"] + body["up"] * BELT
	var from_r: float = lerpf(body["hip_r"], body["waist_r"], 0.6) * 1.05
	var from_wide := Vector3(0.93, 1, 1.15)
	var widest: Vector3 = body["hip"] + body["up"] * 0.2
	var start := CharacterTest._part(widest, from, body["hip_r"] * 1.06, from_r, mat, Group.BODY, from_wide, body["front"])
	start["flat"] = Vector2(0, 1)
	out.append(start)
	from = widest
	from_r = body["hip_r"] * 1.06
	for end in [minf(length, 1.0), length] if length > 1.0 else [length]:
		var a := _on_limb(body["legs"][0], end)
		var b := _on_limb(body["legs"][1], end)
		var to: Vector3 = (a[0] + b[0]) * 0.5
		var y := (to - from).normalized()
		if y == Vector3.ZERO:
			return
		var x := Vector3(-y.y, y.x, 0).normalized()
		var r: float = maxf(a[1], b[1]) * 1.08
		var apart: Vector3 = (a[0] - b[0]) * 0.5
		var wide := Vector3((absf(apart.dot(x)) + r) * lerpf(1.0, flare, end / length), r, (absf(apart.z) + r) * lerpf(1.0, flare, end / length)) / r
		var part := CharacterTest._part(from, to, from_r, r, mat, Group.BODY, from_wide, x)
		part["squash_end"] = Vector3(wide.x, 1, wide.z)
		part["flat"] = Vector2(0, 1 if end == length else 0)
		out.append(part)
		from = to
		from_r = r
		from_wide = part["squash_end"]


# --- Tops ----------------------------------------------------------------------------

static func _top(out: Array, item: Dictionary, c: Dictionary, body: Dictionary) -> void:
	var up: Vector3 = body["up"]
	var front: Vector3 = body["front"]
	var side := Vector3(0, 0, 1)
	var thick: float = body["thick"]
	var layers: Array = item["layers"]
	var base: Dictionary = layers[0]
	var neck: Vector3 = body["shoulder"]
	var across: Vector3 = side * body["shoulder_w"] * 0.75 + body["twist"] * 0.7
	var waist: Vector3 = body["hip"] + up * 2.6 + body["belly"]
	var chest: Vector3 = neck - up * body["chest_r"] * 0.35
	var wide := Vector3(0.88, 1, 1.18)
	# From the belt to the waist the body gets narrower, or wider with a belly.
	var belt: Vector3 = body["hip"] + up * BELT + body["belly"] * 0.6
	var belt_r: float = lerpf(body["hip_r"], body["waist_r"], 0.6)
	if base["hem"] > WAIST or base.has("open"):
		out.append(_straight(waist, chest, body["waist_r"], body["chest_r"], Mat.SKIN, wide, front))
		out.append(_straight(belt, waist, belt_r, body["waist_r"], Mat.SKIN, wide, front))
	if not base.get("shoulders", true) or base.has("open"):
		out.append(CharacterTest._part(neck - across, neck + across, 1.9 * thick, 1.9 * thick, Mat.SKIN, Group.BODY))
	for n in layers.size():
		var layer: Dictionary = layers[n]
		var mat := _mat(layer.get("color", "top"))
		# Every layer lies a little outside of the one below.
		var loose := _pair(layer.get("loose", 0.0)) + Vector2.ONE * (0.03 + 0.06 * n)
		var first := out.size()
		# The chest is always covered.
		var hem: float = minf(layer["hem"], 0.5)
		var over := Vector2(body["waist_r"] * (1.0 + loose.x), body["chest_r"] * (1.0 + loose.y))
		var at := maxf(0.0, (hem - WAIST) / (_height_of_chest(body) - WAIST))
		out.append(_straight(waist.lerp(chest, at), chest, lerpf(over.x, over.y, at), over.y, mat, wide, front))
		if hem < TUCKED:
			# Around the hips, then in to the waist.
			var r: float = maxf(body["hip_r"], body["waist_r"]) * (1.05 + loose.x)
			out.append(_straight(body["hip"] + up * hem * body["length"], belt, r, belt_r * (1.08 + loose.x), mat, Vector3(0.93, 1, 1.16), front))
		if hem <= WAIST:
			out.append(_straight(belt, waist, belt_r * ((1.08 if hem < TUCKED else 1.0) + loose.x), over.x, mat, wide, front))
		if layer.get("shoulders", true):
			var r := 1.9 * thick * (1.0 + loose.y * 0.6)
			out.append(CharacterTest._part(neck - across, neck + across, r, r, mat, Group.BODY))
		if body["bust_r"] > 0.0:
			var r: float = body["bust_r"] * (1.0 + 0.06 * n)
			out.append(CharacterTest._part(body["bust"] - side * 1.6, body["bust"] + side * 1.6, r, r, mat, Group.BODY, Vector3.ONE, front))
		if layer.has("open"):
			var open := _pair(layer["open"])
			if n == 0 and (body["bust_r"] > 0.0 or c["age"] == "kid"):
				# With nothing below, only the neckline is open.
				open = Vector2(-5.0 * maxf(open.y, 0.0), open.y)
			for i in range(first, out.size()):
				out[i]["open"] = open
		if layer.get("sleeve", 0.0) > 0.0:
			for limb in body["arms"]:
				_sleeve(out, limb, layer["sleeve"], loose, mat, n == 0)
	if base.get("sleeve", 0.0) <= 0.0:
		for limb in body["arms"]:
			_sleeve(out, limb, 0.0, Vector2.ZERO, Mat.SKIN, true)


## A piece of the torso that is cut off straight at its lower end.
static func _straight(from: Vector3, to: Vector3, ra: float, rb: float, mat: Mat, wide: Vector3, front: Vector3) -> Dictionary:
	var out := CharacterTest._part(from, to, ra, rb, mat, Group.BODY, wide, front)
	out["flat"] = Vector2(1, 0)
	return out


static func _height_of_chest(body: Dictionary) -> float:
	return 1.0 - body["chest_r"] * 0.35 / body["length"]


## An arm or leg that is covered down to [param to], with a straight edge. The skin
## below only when it shows. [param loose]: at the start and at the edge.
static func _sleeve(out: Array, limb: Dictionary, to: float, loose: Vector2, mat: Mat, skin: bool, in_skirt := false) -> void:
	for i in 2:
		var a: Vector3 = limb["points"][i]
		var b: Vector3 = limb["points"][i + 1]
		var ra: float = limb["radii"][i * 2]
		var rb: float = limb["radii"][i * 2 + 1]
		if skin and to < i + 1.0:
			out.append(CharacterTest._part(a, b, ra, rb, Mat.SKIN, limb["groups"][i], Vector3.ONE, Vector3.RIGHT, limb["far"]))
		var part := minf(to - i, 1.0)
		if part <= 0.0:
			continue
		var start := 1.0 + maxf(0.03, lerpf(loose.x, loose.y, i / to))
		var end := 1.0 + maxf(0.03, lerpf(loose.x, loose.y, (i + part) / to))
		var cloth := CharacterTest._part(a, a.lerp(b, part), ra * start, lerpf(ra, rb, part) * end, mat, Group.BODY if in_skirt else limb["groups"][i], Vector3.ONE, Vector3.RIGHT, limb["far"])
		cloth["flat"] = Vector2(0, 1 if to <= i + 1.0 else 0)
		out.append(cloth)


# --- Pockets, collars, buttons ------------------------------------------------------------

## [point, radius, direction] on an arm or leg.
static func _on_limb(limb: Dictionary, at: float) -> Array:
	var i := 1 if at > 1.0 else 0
	var a: Vector3 = limb["points"][i]
	var b: Vector3 = limb["points"][i + 1]
	return [a.lerp(b, at - i), lerpf(limb["radii"][i * 2], limb["radii"][i * 2 + 1], clampf(at - i, 0.0, 1.0)), (b - a).normalized()]


## [point, radius, how far the front is away] on the torso.
static func _on_torso(body: Dictionary, at: float) -> Array:
	var chest := _height_of_chest(body)
	var up := clampf((at - WAIST) / (chest - WAIST), 0.0, 1.0)
	var r: float = lerpf(body["waist_r"], body["chest_r"], up) if at > WAIST else lerpf(body["hip_r"], body["waist_r"], clampf((at - 0.12) / (WAIST - 0.12), 0.0, 1.0))
	var belly: Vector3 = body["belly"] * (1.0 - up) * clampf((at - 0.05) / (WAIST - 0.05), 0.0, 1.0)
	var middle: Vector3 = body["hip"] + body["up"] * at * body["length"]
	var front := r * 0.88
	if body["bust_r"] > 0.0:
		var away: float = (body["bust"] - middle).dot(body["up"])
		var half: float = body["bust_r"] * body["bust_r"] - away * away
		if half > 0.0:
			front = maxf(front, (body["bust"] - middle).dot(body["front"]) + sqrt(half))
	return [middle + belly, r, front]


static func _extra(out: Array, p: Dictionary, item: Dictionary, body: Dictionary) -> void:
	var a: Array = p["a"]
	var b: Array = p.get("b", [a[0], a[1] + 0.001, a[2]])
	var r := _pair(p["r"])
	var squash := CharacterLooks._vector(p["squash"]) if p.has("squash") else Vector3.ONE
	var mat := _mat(p.get("color", "trim"))
	var places := []  # [from, to, radius, radius, front, group, far]
	if p["on"] == "torso":
		for side in [1.0, -1.0] if p.get("mirror", false) else [1.0]:
			var ends := []
			for at in [a, b]:
				var spot := _on_torso(body, at[1])
				ends.append([spot[0] + body["front"] * at[0] * (spot[2] if at[0] > 0.0 else spot[1] * 0.88) + Vector3(0, 0, 1) * at[2] * side * spot[1] * 1.18, spot[1]])
			places.append([ends[0][0], ends[1][0], ends[0][1] * r.x, ends[1][1] * r.y, body["front"], Group.BODY, false])
	else:
		for limb in body["arms" if p["on"] == "arm" else "legs"]:
			var ends := []
			var front: Vector3
			for at in [a, b]:
				var spot := _on_limb(limb, at[1])
				var along: Vector3 = spot[2]
				front = Vector3(-along.y, along.x, 0).normalized()
				ends.append([spot[0] + front * at[0] * spot[1] + Vector3(0, 0, limb["out"]) * at[2] * spot[1], spot[1]])
			places.append([ends[0][0], ends[1][0], ends[0][1] * r.x, ends[1][1] * r.y, front, limb["groups"][1 if a[1] > 1.0 else 0], limb["far"]])
	for at in places:
		var part := CharacterTest._part(at[0], at[1], at[2], at[3], mat, Group.CLOTH if p.get("edge", false) else at[5], squash, at[4], at[6])
		if p.get("flat", false):
			part["flat"] = Vector2.ONE
		out.append(part)


# --- Checks ------------------------------------------------------------------------------

## What is wrong with clothes.json, in words. Empty if it is fine.
static func problems() -> PackedStringArray:
	var out := PackedStringArray()
	var all := CharacterLooks.data()
	for slot in SLOTS:
		if not all.has(slot):
			out.append("\"%s\" is missing." % slot)
			continue
		if not all[slot].has(FOR_KIDS[slot]) or not fits(slot, FOR_KIDS[slot], "kid"):
			out.append("%s needs \"%s\", and kids must be able to wear it." % [slot, FOR_KIDS[slot]])
		for id in all[slot]:
			var at := "%s/%s" % [slot, id]
			var one: Dictionary = all[slot][id]
			if not one.has("name"):
				out.append(at + " has no name.")
			var layers: Array = one.get("layers", []) if slot == "top_wear" else [one]
			if layers.is_empty():
				out.append(at + " needs at least one layer.")
			for layer in layers:
				for key in ["color", "belt"]:
					if layer.has(key) and not CharacterLooks.PART_COLORS.has(layer[key]):
						out.append("%s: there is no color \"%s\"." % [at, layer[key]])
				if slot == "top_wear" and not layer.has("hem"):
					out.append(at + ": a layer has no \"hem\".")
			for p in one.get("parts", []):
				CharacterLooks._check_part(out, at, p)
				if not p.get("on", "") in ANCHORS:
					out.append("%s: \"on\" has to be torso, arm or leg." % at)
	return out
