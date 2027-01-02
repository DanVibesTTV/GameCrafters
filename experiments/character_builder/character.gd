class_name CharacterTest
extends RefCounted
## One character of the slider test: what the sliders can change, and the
## simple shapes a figure with those settings is made of in a given pose.
##
## The figure stands at the origin and faces +x; +z is its side towards the
## camera. One unit is one pixel of the sprite.

## id: [label, group]. Every slider goes from -1 to 1 and starts at 0.
const SLIDERS := {
	"height": ["Height", "Body"], "build": ["Feminine / masculine", "Body"], "weight": ["Weight", "Body"], "muscle": ["Muscles", "Body"], "chest": ["Chest", "Body"],
	"arm_length": ["Arm length", "Arms and legs"], "arm_size": ["Arm thickness", "Arms and legs"],
	"leg_length": ["Leg length", "Arms and legs"], "leg_size": ["Leg thickness", "Arms and legs"],
	"head": ["Head size", "Head and face"], "face": ["Face width", "Head and face"], "jaw": ["Jaw", "Head and face"],
	"nose": ["Nose", "Head and face"], "eyes": ["Eyes", "Head and face"], "mouth": ["Mouth", "Head and face"],
}
## A kid has no chest shape and no big muscles, whatever the sliders say, and its
## clothes cover the belly and the thighs.
const AGES := {"kid": "Kid", "adult": "Adult"}
const LASHES := {"none": "No lashes", "long": "Long lashes"}
const LIPS := {"plain": "Plain lips", "color": "Colored lips"}
const COLORS := {"skin": "Skin", "hair": "Hair", "iris": "Eyes", "hat": "Hat", "top": "Top", "trim": "Accent", "pants": "Pants", "shoes": "Shoes"}
const SKINS := ["ffdcc0", "f0b088", "d99a72", "b87850", "8a5636", "5c3826", "8fbf7a", "8aa0d8"]
const PRESETS := {
	"Hero": {"headwear": "band", "hat": "ff6b4a"},
	"Runner": {"height": 0.0, "build": -0.9, "weight": -0.5, "leg_length": 0.5, "face": -0.3, "jaw": -0.6, "eyes": 0.5, "chest": 0.4, "lashes": "long", "lips": "color", "brow_shape": "thin", "hair_back": "ponytail",
		"skin": "b87850", "hair": "2c2233", "top": "ff5d8f", "trim": "ffd166", "pants": "37406e", "shoes": "ffe9a8", "top_wear": "tank", "bottom_wear": "leggings"},
	"Bruiser": {"height": 0.55, "build": 1.0, "weight": 0.6, "muscle": 1.0, "arm_length": 0.35, "arm_size": 0.8, "leg_length": -0.2, "leg_size": 0.5, "head": -0.1, "jaw": 1.0, "nose": 0.6, "eyes": -0.5,
		"hair_top": "none", "hair_fringe": "none", "beard": "full", "head_shape": "square", "brow_shape": "bushy", "nose_shape": "broad", "skin": "d99a72", "hair": "5a3520", "top": "e8a33d", "trim": "5a3520", "pants": "5a4a7a", "shoes": "2d2536", "top_wear": "tank", "bottom_wear": "cargo_shorts"},
	"Kid": {"age": "kid", "height": -1.0, "weight": -0.2, "muscle": -0.6, "head": 0.8, "leg_length": -0.4, "jaw": -0.6, "nose": -0.7, "eyes": 0.9, "hair_top": "tousled", "hair_fringe": "tufts", "head_shape": "round", "nose_shape": "button",
		"skin": "f0b088", "hair": "d9772b", "top": "4fb06a", "trim": "fff2c0", "pants": "4f6fc0", "shoes": "e5484d", "top_wear": "sweatshirt", "bottom_wear": "shorts"},
	"Diva": {"height": 0.3, "build": -1.0, "weight": 0.35, "leg_length": 0.4, "eyes": 0.6, "mouth": 0.7, "jaw": -0.3, "chest": 0.5, "lashes": "long", "lips": "color", "brow_shape": "thin", "hair_top": "afro", "hair_fringe": "none", "head_shape": "heart", "eye_shape": "almond",
		"skin": "8a5636", "hair": "3a2338", "top": "c03fb0", "trim": "ffd166", "pants": "c03fb0", "shoes": "ffd166", "top_wear": "dress"},
	"Alien": {"height": 0.7, "build": 0.1, "weight": -1.0, "muscle": -0.7, "arm_length": 1.0, "arm_size": -0.7, "leg_length": 0.5, "leg_size": -0.6, "head": 0.7, "face": -0.2, "jaw": -1.0, "nose": -1.0, "eyes": 1.0, "mouth": -0.8,
		"hair_top": "none", "hair_fringe": "none", "skin": "8fbf7a", "hair": "3f6a44", "top": "d8deea", "trim": "249cae", "pants": "7480a0", "shoes": "3a4260", "top_wear": "jacket", "bottom_wear": "leggings"},
	"Wizard": {"height": 0.25, "weight": -0.4, "muscle": -0.6, "hair_back": "long", "headwear": "wizard_hat", "beard": "full", "head_shape": "long", "nose_shape": "hooked", "eye_shape": "narrow", "brow_shape": "bushy",
		"skin": "ffdcc0", "hair": "d9d4e4", "iris": "3f7f4f", "hat": "5b4bb8", "top": "5b4bb8", "trim": "ffd166", "pants": "5b4bb8", "shoes": "5a3520", "top_wear": "robe"},
	"Knight": {"height": 0.2, "build": 0.4, "muscle": 0.6, "headwear": "knight_helmet", "head_shape": "square", "brow_shape": "straight",
		"skin": "d99a72", "hair": "3a2a24", "iris": "5a3a22", "hat": "e5484d", "top": "9aa4b8", "trim": "e5484d", "pants": "5a6278", "shoes": "8a93a8", "top_wear": "jacket", "bottom_wear": "pants"},
	"Cowgirl": {"height": 0.05, "build": -0.7, "weight": 0.1, "chest": 0.4, "hair_back": "braid", "hair_fringe": "swept", "headwear": "cowboy_hat", "eye_shape": "almond", "brow_shape": "arched", "lashes": "long", "lips": "color",
		"skin": "f0b088", "hair": "b5522a", "iris": "3f7f4f", "hat": "a8703c", "top": "e9dcc0", "trim": "8a4f2a", "pants": "3f5f9a", "shoes": "6b3a26", "top_wear": "shirt_vest", "bottom_wear": "pants"},
	"Gamer": {"height": -0.1, "weight": 0.3, "muscle": -0.4, "hair_top": "curls", "hair_fringe": "none", "headwear": "headphones", "glasses": "round", "head_shape": "round", "eye_shape": "sleepy",
		"skin": "8a5636", "hair": "2c2233", "iris": "5a3a22", "hat": "3a3f5c", "top": "4bb0a0", "trim": "ffd166", "pants": "3a4a86", "shoes": "f2f2f2", "top_wear": "sweatshirt", "bottom_wear": "cargo_shorts"},
}
## Frames of one walk (two steps) -> where they are in the six walking poses of
## [FighterArt]. Between poses 2 and 3, and 5 and 0, the legs swing twice as far
## as between the others, so that is where eight frames have one more.
const WALKS := {4: [0.0, 1.0, 3.0, 4.0], 6: [0.0, 1.0, 2.0, 3.0, 4.0, 5.0], 8: [0.0, 1.0, 2.0, 2.5, 3.0, 4.0, 5.0, 5.5]}
## Colors of the shapes, by number.
enum Mat { NONE, SKIN, HAIR, TOP, TRIM, PANTS, SHOES, EYE, WHITE, LIP, HAT, METAL }
## Parts that get a dark line where one covers another. The shader has room for 15.
enum Group { NONE, BODY, HEAD, HAIR, NEAR_ARM, FAR_ARM, NEAR_LEG, FAR_LEG, NEAR_FORE, FACE, HAT, FAR_FORE, BRIM, CLOTH }


static func new_character(changes := {}) -> Dictionary:
	var out := {"age": "adult", "hair_top": "short", "hair_fringe": "soft", "hair_back": "none", "headwear": "none", "beard": "none", "head_shape": "oval", "nose_shape": "straight",
		"eye_shape": "round", "brow_shape": "thick", "glasses": "none", "expression": "neutral", "lashes": "none", "lips": "plain", "top_wear": "shirt_vest", "bottom_wear": "pants",
		"iris": "3a6ea8", "hat": "d1495b", "skin": "f0b088", "hair": "6b3a26", "top": "2fa8d8", "trim": "ff6b4a", "pants": "3a4a86", "shoes": "f2f2f2"}
	for id in SLIDERS:
		out[id] = 0.0
	out.merge(changes, true)
	return out


static func random_character() -> Dictionary:
	var out := new_character()
	for id in SLIDERS:
		out[id] = clampf(randfn(0.0, 0.5), -1.0, 1.0)
	for slot in CharacterLooks.SHAPES.keys() + ["head_shape", "eye_shape", "brow_shape"]:
		out[slot] = CharacterLooks.data()[slot].keys().pick_random()
	var often := {"headwear": 0.35, "beard": 0.3, "hair_back": 0.5}
	for slot in often:
		if randf() > often[slot]:
			out[slot] = "none"
	out["glasses"] = CharacterLooks.data()["glasses"].keys().pick_random() if randf() < 0.2 else "none"
	out["lashes"] = LASHES.keys().pick_random()
	out["lips"] = "color" if randf() < 0.3 else "plain"
	for slot in CharacterClothes.SLOTS:
		out[slot] = CharacterLooks.data()[slot].keys().filter(func(id): return CharacterClothes.fits(slot, id, out["age"])).pick_random()
	out["iris"] = ["3a6ea8", "5a3a22", "3f7f4f", "a8752a", "6b6f86"].pick_random()
	out["skin"] = SKINS.slice(0, 6).pick_random()
	out["hair"] = ["2c2233", "6b3a26", "d9772b", "e8cf7a", "b9b4c9", "4bd66a", "e0559a"].pick_random()
	for id in ["top", "trim", "pants", "shoes", "hat"]:
		out[id] = Color.from_hsv(randf(), randf_range(0.35, 0.8), randf_range(0.4, 0.95)).to_html(false)
	return out


## The angles of [constant FighterArt.POSES], also between two frames. After the last
## frame comes the first one again.
static func joints(pose: String, frame: float) -> Array:
	var all: Array = FighterArt.POSES[pose]
	var at := floori(frame)
	var part := frame - at
	var out := []
	for i in all[0].size():
		out.append(cubic_interpolate(all[posmod(at, all.size())][i], all[posmod(at + 1, all.size())][i], all[posmod(at - 1, all.size())][i], all[posmod(at + 2, all.size())][i], part))
	return out


static func _way(degrees: float) -> Vector3:
	return Vector3(sin(deg_to_rad(degrees)), -cos(deg_to_rad(degrees)), 0)


static func _part(a: Vector3, b: Vector3, ra: float, rb: float, mat: Mat, group: Group, squash := Vector3.ONE, front := Vector3.RIGHT, far := false) -> Dictionary:
	return {"a": a, "b": b, "ra": ra, "rb": rb, "mat": mat, "group": group, "squash": squash, "front": front, "far": far}


## {"parts", "head" and "torso": Transform3D of them, "face": where eyes and mouth are}.
## [param frame]: 2.5 is halfway between the pose's frames 2 and 3.
## [param face_3d] adds eyes, brows and a mouth as shapes.
static func figure(c: Dictionary, pose: String, frame: float, face_3d := false) -> Dictionary:
	var p := joints(pose, frame)
	var parts := []
	var tall: float = 1.0 + 0.2 * c["height"]
	var man: float = c["build"]
	var fat: float = c["weight"]
	var kid: bool = c["age"] == "kid"
	var fit: float = minf(c["muscle"], 0.0) if kid else c["muscle"]
	var leg: float = 9.5 * tall * (1.0 + 0.2 * c["leg_length"])
	var arm: float = 7.0 * tall * (1.0 + 0.22 * c["arm_length"])
	var torso: float = 12.5 * tall
	var thick := sqrt(tall)
	var arm_r: float = 2.05 * thick * (1.0 + 0.32 * c["arm_size"] + 0.16 * fit + 0.12 * fat + 0.06 * man)
	var leg_r: float = 2.5 * thick * (1.0 + 0.3 * c["leg_size"] + 0.1 * fit + 0.18 * fat - 0.04 * man)
	var shoulder_w: float = 4.3 * thick * (1.0 + 0.16 * man + 0.2 * fit + 0.08 * fat)
	var chest_r: float = 3.9 * thick * (1.0 + 0.12 * man + 0.2 * fit + 0.12 * fat)
	var waist_r: float = 3.3 * thick * (1.0 + 0.12 * man + 0.04 * fit + 0.42 * fat)
	var hip_r: float = 3.6 * thick * (1.0 - 0.1 * man + 0.05 * fit + 0.24 * fat)
	var neck_r: float = 1.95 * thick + (arm_r - 2.05 * thick) * 0.5
	var head_r: float = 4.5 * (0.5 + 0.5 * tall) * (1.0 + 0.24 * c["head"])
	# The body.
	var up := -_way(-p[0])
	var front := Vector3(up.y, -up.x, 0)
	var side := Vector3(0, 0, 1)
	var hip := Vector3.ZERO
	var neck := up * torso
	var shoulder := up * (torso - 2.0)
	# Shoulders and hips turn with the arm and leg that reach forwards.
	var twist := front * clampf((p[2] - p[4]) / 90.0, -1.0, 1.0) * 1.3
	var swing := front * clampf((p[6] - p[8]) / 60.0, -1.0, 1.0) * 0.6
	var near_hip := hip + side * hip_r * 0.55 + swing
	var far_hip := hip - side * hip_r * 0.55 - swing
	var near_knee := near_hip + _way(p[6]) * leg
	var near_foot := near_knee + _way(p[7]) * leg
	var far_knee := far_hip + _way(p[8]) * leg
	var far_foot := far_knee + _way(p[9]) * leg
	var near_shoulder := shoulder + side * shoulder_w + twist
	var far_shoulder := shoulder - side * shoulder_w - twist
	# Somebody who just stands there has the hands beside the hips, not in front.
	var elbow_out := 0.26 if pose == "stand" else 0.18
	var hand_in := 0.0 if pose == "stand" else 0.22
	var near_elbow := near_shoulder + (_way(p[2]) + side * elbow_out).normalized() * arm
	var near_hand := near_elbow + (_way(p[3]) - side * hand_in).normalized() * arm
	var far_elbow := far_shoulder + (_way(p[4]) - side * elbow_out).normalized() * arm
	var far_hand := far_elbow + (_way(p[5]) + side * hand_in).normalized() * arm
	var chest: float = 0.0 if kid else maxf(c["chest"], 0.0)
	var body := {
		"up": up, "front": front, "hip": hip, "shoulder": shoulder, "length": torso - 2.0, "thick": thick, "twist": twist, "shoulder_w": shoulder_w,
		"hip_r": hip_r, "waist_r": waist_r, "chest_r": chest_r, "belly": front * maxf(fat, 0.0) * 1.3,
		"bust": shoulder - up * chest_r * 0.75 + front * chest_r * 0.42, "bust_r": chest_r * (0.56 + 0.4 * chest) if chest > 0.0 else 0.0,
		"arms": [], "legs": [],
	}
	for far in [true, false]:
		var way := -1.0 if far else 1.0
		var limb := {"far": far, "out": way, "points": [far_hip, far_knee, far_foot] if far else [near_hip, near_knee, near_foot], "radii": [leg_r * 1.25, leg_r, leg_r, leg_r * 0.78]}
		limb["groups"] = [Group.FAR_LEG, Group.FAR_LEG] if far else [Group.NEAR_LEG, Group.NEAR_LEG]
		body["legs"].append(limb)
		var f: Vector3 = limb["points"][2]
		var toe := _way(clampf((p[9] if far else p[7]) + 90.0, 60.0, 190.0))
		parts.append(_part(f - toe * 0.6, f + toe * 3.3 * thick, 2.05 * thick, 1.7 * thick, Mat.SHOES, limb["groups"][1], Vector3.ONE, Vector3.UP, far))
		limb = {"far": far, "out": way, "points": [far_shoulder, far_elbow, far_hand] if far else [near_shoulder, near_elbow, near_hand], "radii": [arm_r * (1.12 + 0.14 * maxf(fit, 0)), arm_r * 0.95, arm_r * 0.95, arm_r * 0.78]}
		limb["groups"] = [Group.FAR_ARM, Group.FAR_FORE] if far else [Group.NEAR_ARM, Group.NEAR_FORE]
		body["arms"].append(limb)
		var hand: Vector3 = limb["points"][2]
		parts.append(_part(hand, hand + (hand - limb["points"][1]).normalized() * 0.5, arm_r * 1.12, arm_r * 1.08, Mat.SKIN, limb["groups"][1], Vector3.ONE, Vector3.RIGHT, far))
	parts.append_array(CharacterClothes.dress(c, body))
	# The head, in its own space: x to the front, y up.
	var tilt := -deg_to_rad(p[0] * 0.5 + p[1])
	var turn := Basis(Vector3(0, 0, 1), tilt)
	var head := Transform3D(turn.scaled(Vector3.ONE * head_r), neck + turn.y * (head_r * 1.02))
	parts.append(_part(neck - up * 1.5, head.origin, neck_r, neck_r, Mat.SKIN, Group.HEAD))
	parts.append_array(_head(c, head, head_r, face_3d))
	# The lower foot stands on the ground.
	var ground := minf(near_foot.y, far_foot.y) - 1.5 * thick
	var shift := -(near_foot.x + far_foot.x) / 4.0
	if pose == "lie":
		ground = -chest_r - 0.6
		shift = 14.0
	elif pose in ["fall", "jump", "jump_kick"]:
		shift = 0.0
	var by := Vector3(shift, -ground, 0)
	for part in parts:
		part["a"] += by
		part["b"] += by
	head.origin += by
	# Where the front of a shirt opens: y from the hips to the shoulders, z in chest sizes.
	var chest_space := Transform3D(Basis(front, up * (torso - 2.0), side * chest_r * 1.18), hip + by)
	return {"parts": parts, "head": head, "face": face_points(c), "torso": chest_space}


## Where the features sit on the head, in head sizes, and how big they are.
static func face_points(c: Dictionary) -> Dictionary:
	var wide: float = 1.0 + 0.16 * c["face"]
	var at: Dictionary = CharacterLooks.data()["face"]
	var place := func(v: Array) -> Vector3: return Vector3(v[0], v[1], v[2] * wide)
	return {
		"eye": place.call(at["eye"]), "eye_size": 1.0 + 0.45 * c["eyes"],
		"brow": place.call(at["brow"]) + Vector3(0, 0.08 * c["eyes"], 0),
		"mouth": place.call(at["mouth"]), "mouth_size": 1.0 + 0.5 * c["mouth"],
	}


static func _head(c: Dictionary, head: Transform3D, r: float, face_3d: bool) -> Array:
	var out := []
	var front := head.basis.x.normalized()
	var wide: float = 1.0 + 0.16 * c["face"]
	var jaw: float = c["jaw"]
	var add := func(a: Vector3, b: Vector3, ra: float, rb: float, mat: Mat, group: Group, squash := Vector3.ONE) -> void:
		out.append(_part(head * a, head * b, ra * r, rb * r, mat, group, squash, front))
	var shape: Dictionary = CharacterLooks.data()["head_shape"][c["head_shape"]]
	for p in CharacterLooks.shapes_of([shape["skull"], shape["ears"]], wide):
		add.call(p[0], p[1], p[2], p[3], Mat.SKIN, Group.HEAD, p[5])
	# The jaw slider moves the chin down and makes it wider.
	var chin: Array = CharacterLooks.shapes_of([shape["jaw"]], wide)[0]
	add.call(chin[0], chin[1] - Vector3(0, 0.1 * jaw, 0), chin[2], chin[3] + 0.14 * jaw, Mat.SKIN, Group.HEAD, chin[5] * Vector3(1, 1, 1.0 + 0.14 * jaw))
	if face_3d:
		var f := face_points(c)
		for s in [-1.0, 1.0]:
			var eye: Vector3 = f["eye"] * Vector3(1, 1, s)
			var big: float = f["eye_size"]
			add.call(eye, eye + Vector3(0.01, 0.01, 0), 0.2 * big, 0.2 * big, Mat.WHITE, Group.FACE)
			add.call(eye + Vector3(0.09, 0, 0.02 * s), eye + Vector3(0.1, 0.01, 0.02 * s), 0.14 * big, 0.14 * big, Mat.EYE, Group.FACE)
			var brow: Vector3 = f["brow"] * Vector3(1, 1, s)
			add.call(brow + Vector3(0.04, -0.02, -0.16 * s), brow + Vector3(-0.08, 0.02, 0.2 * s), 0.07, 0.05, Mat.HAIR, Group.FACE)
		var m: Vector3 = f["mouth"]
		var w: float = 0.2 * f["mouth_size"]
		add.call(m + Vector3(-0.05, 0, -w), m + Vector3(-0.05, 0, w), 0.06, 0.06, Mat.LIP, Group.FACE)
	var hidden := CharacterLooks.hidden(c)
	# Under a hat only the hair below its rim is left.
	var rim: float = CharacterLooks.item("headwear", c["headwear"]).get("covers", INF)
	for slot in CharacterLooks.SHAPES:
		if slot in hidden:
			continue
		var under: bool = rim < INF and slot in ["hair_top", "hair_fringe", "hair_back"]
		# The nose slider makes the nose bigger from where it leaves the face.
		var grow: float = 1.0 + 0.6 * c["nose"] if slot == "nose_shape" else 1.0
		var root := Vector3(0.88, -0.1, 0.0)
		for p in CharacterLooks.shapes(slot, c[slot], wide):
			if under and minf(p[0].y, p[1].y) > rim + 0.05:
				continue
			if slot == "nose_shape":
				p[0] = root + (p[0] - root) * lerpf(1.0, grow, 0.5)
				p[1] = root + (p[1] - root) * lerpf(1.0, grow, 0.5)
			add.call(p[0], p[1], p[2] * grow, p[3] * grow, p[4], Group.BRIM if p[6] else CharacterLooks.SHAPES[slot][1], p[5])
			if under and slot != "hair_back":
				out[-1]["rim"] = rim
	return out
