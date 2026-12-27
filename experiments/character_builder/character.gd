class_name CharacterTest
extends RefCounted
## One character of the slider test: what the sliders can change, and the
## simple shapes a figure with those settings is made of in a given pose.
##
## The figure stands at the origin and faces +x; +z is its side towards the
## camera. One unit is one pixel of the sprite.

## id: [label, group, default]. Every slider goes from -1 to 1.
const SLIDERS := {
	"height": ["Height", "Body"], "build": ["Feminine / masculine", "Body"], "weight": ["Weight", "Body"], "muscle": ["Muscles", "Body"],
	"arm_length": ["Arm length", "Arms and legs"], "arm_size": ["Arm thickness", "Arms and legs"],
	"leg_length": ["Leg length", "Arms and legs"], "leg_size": ["Leg thickness", "Arms and legs"],
	"head": ["Head size", "Head and face"], "face": ["Face width", "Head and face"], "jaw": ["Jaw", "Head and face"],
	"nose": ["Nose", "Head and face"], "eyes": ["Eyes", "Head and face"], "mouth": ["Mouth", "Head and face"],
}
const HAIR := {"band": "Headband", "short": "Short", "mohawk": "Mohawk", "ponytail": "Ponytail", "long": "Long", "bun": "Bun", "afro": "Afro", "bald": "Bald"}
const OUTFITS := {"vest": "Shirt and vest", "tank": "Tank top", "jacket": "Jacket", "dress": "Dress"}
const COLORS := {"skin": "Skin", "hair": "Hair", "top": "Top", "trim": "Accent", "pants": "Pants", "shoes": "Shoes"}
const SKINS := ["ffdcc0", "f0b088", "d99a72", "b87850", "8a5636", "5c3826", "8fbf7a", "8aa0d8"]
const PRESETS := {
	"Hero": {},
	"Runner": {"height": 0.0, "build": -0.9, "weight": -0.5, "leg_length": 0.5, "face": -0.3, "jaw": -0.6, "eyes": 0.5, "hairstyle": "ponytail", "outfit": "tank",
		"skin": "b87850", "hair": "2c2233", "top": "ff5d8f", "trim": "ffd166", "pants": "37406e", "shoes": "ffe9a8"},
	"Bruiser": {"height": 0.55, "build": 1.0, "weight": 0.6, "muscle": 1.0, "arm_length": 0.35, "arm_size": 0.8, "leg_length": -0.2, "leg_size": 0.5, "head": -0.1, "jaw": 1.0, "nose": 0.6, "eyes": -0.5,
		"hairstyle": "bald", "beard": true, "outfit": "tank", "skin": "d99a72", "hair": "5a3520", "top": "e8a33d", "trim": "5a3520", "pants": "5a4a7a", "shoes": "2d2536"},
	"Kid": {"height": -1.0, "build": -0.2, "weight": -0.2, "muscle": -0.6, "head": 0.8, "leg_length": -0.4, "jaw": -0.6, "nose": -0.7, "eyes": 0.9, "hairstyle": "short",
		"outfit": "jacket", "skin": "f0b088", "hair": "d9772b", "top": "4fb06a", "trim": "fff2c0", "pants": "4f6fc0", "shoes": "e5484d"},
	"Diva": {"height": 0.3, "build": -1.0, "weight": 0.35, "leg_length": 0.4, "eyes": 0.6, "mouth": 0.7, "jaw": -0.3, "hairstyle": "afro", "outfit": "dress",
		"skin": "8a5636", "hair": "3a2338", "top": "c03fb0", "trim": "ffd166", "pants": "c03fb0", "shoes": "ffd166"},
	"Alien": {"height": 0.7, "build": 0.1, "weight": -1.0, "muscle": -0.7, "arm_length": 1.0, "arm_size": -0.7, "leg_length": 0.5, "leg_size": -0.6, "head": 0.7, "face": -0.2, "jaw": -1.0, "nose": -1.0, "eyes": 1.0, "mouth": -0.8,
		"hairstyle": "bald", "outfit": "jacket", "skin": "8fbf7a", "hair": "3f6a44", "top": "d8deea", "trim": "5ce0e6", "pants": "7480a0", "shoes": "3a4260"},
}
## Frames of one walk (two steps) -> where they are in the six walking poses of
## [FighterArt]. Between poses 2 and 3, and 5 and 0, the legs swing twice as far
## as between the others, so that is where eight frames have one more.
const WALKS := {4: [0.0, 1.0, 3.0, 4.0], 6: [0.0, 1.0, 2.0, 3.0, 4.0, 5.0], 8: [0.0, 1.0, 2.0, 2.5, 3.0, 4.0, 5.0, 5.5]}
## Colors of the shapes, by number.
enum Mat { NONE, SKIN, HAIR, TOP, TRIM, PANTS, SHOES, EYE, WHITE, LIP }
## Parts that get a dark line where one covers another.
enum Group { NONE, BODY, HEAD, HAIR, NEAR_ARM, FAR_ARM, NEAR_LEG, FAR_LEG, NEAR_FORE, FACE }


static func new_character(changes := {}) -> Dictionary:
	var out := {"hairstyle": "band", "beard": false, "outfit": "vest", "skin": "f0b088", "hair": "6b3a26", "top": "2fa8d8", "trim": "ff6b4a", "pants": "3a4a86", "shoes": "f2f2f2"}
	for id in SLIDERS:
		out[id] = 0.0
	out.merge(changes, true)
	return out


static func random_character() -> Dictionary:
	var out := new_character()
	for id in SLIDERS:
		out[id] = clampf(randfn(0.0, 0.5), -1.0, 1.0)
	out["hairstyle"] = HAIR.keys().pick_random()
	out["outfit"] = OUTFITS.keys().pick_random()
	out["beard"] = out["build"] > 0.2 and randf() < 0.4
	out["skin"] = SKINS.slice(0, 6).pick_random()
	out["hair"] = ["2c2233", "6b3a26", "d9772b", "e8cf7a", "b9b4c9", "4bd66a", "e0559a"].pick_random()
	for id in ["top", "trim", "pants", "shoes"]:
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


## {"parts", "head": Transform3D of the head, "face": where eyes and mouth are}.
## [param frame]: 2.5 is halfway between the pose's frames 2 and 3.
## [param face_3d] adds eyes, brows and a mouth as shapes.
static func figure(c: Dictionary, pose: String, frame: float, face_3d := false) -> Dictionary:
	var p := joints(pose, frame)
	var parts := []
	var tall: float = 1.0 + 0.2 * c["height"]
	var man: float = c["build"]
	var fat: float = c["weight"]
	var fit: float = c["muscle"]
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
	var near_elbow := near_shoulder + (_way(p[2]) + side * 0.18).normalized() * arm
	var near_hand := near_elbow + (_way(p[3]) - side * 0.22).normalized() * arm
	var far_elbow := far_shoulder + (_way(p[4]) - side * 0.18).normalized() * arm
	var far_hand := far_elbow + (_way(p[5]) + side * 0.22).normalized() * arm
	var dress: bool = c["outfit"] == "dress"
	var sleeve := Mat.SKIN if c["outfit"] == "tank" or dress else Mat.TOP
	var cuff := Mat.TOP if c["outfit"] == "jacket" else Mat.SKIN
	var leg_mat := Mat.SKIN if dress else Mat.PANTS
	for far in [true, false]:
		var g_leg := Group.FAR_LEG if far else Group.NEAR_LEG
		var g_arm := Group.FAR_ARM if far else Group.NEAR_ARM
		var h := far_hip if far else near_hip
		var k := far_knee if far else near_knee
		var f := far_foot if far else near_foot
		parts.append(_part(h, k, leg_r * 1.25, leg_r, leg_mat, g_leg, Vector3.ONE, Vector3.RIGHT, far))
		parts.append(_part(k, f, leg_r, leg_r * 0.78, leg_mat, g_leg, Vector3.ONE, Vector3.RIGHT, far))
		var toe := _way(clampf((p[9] if far else p[7]) + 90.0, 60.0, 190.0))
		parts.append(_part(f - toe * 0.6, f + toe * 3.3 * thick, 2.05 * thick, 1.7 * thick, Mat.SHOES, g_leg, Vector3.ONE, Vector3.UP, far))
		var s := far_shoulder if far else near_shoulder
		var e := far_elbow if far else near_elbow
		var hand := far_hand if far else near_hand
		var fore := g_arm if far else Group.NEAR_FORE
		parts.append(_part(s, e, arm_r * (1.12 + 0.14 * maxf(fit, 0)), arm_r * 0.95, sleeve, g_arm, Vector3.ONE, Vector3.RIGHT, far))
		parts.append(_part(e, hand, arm_r * 0.95, arm_r * 0.78, cuff, fore, Vector3.ONE, Vector3.RIGHT, far))
		parts.append(_part(hand, hand + (hand - e).normalized() * 0.5, arm_r * 1.12, arm_r * 1.08, Mat.SKIN, fore, Vector3.ONE, Vector3.RIGHT, far))
	parts.append(_part(hip, hip + up * 1.5, hip_r, hip_r * 0.95, Mat.TOP if dress else Mat.PANTS, Group.BODY, Vector3(0.92, 1, 1.15), front))
	var belly := front * maxf(fat, 0.0) * 1.3
	parts.append(_part(hip + up * 2.6 + belly, shoulder - up * chest_r * 0.35, waist_r, chest_r, Mat.TOP, Group.BODY, Vector3(0.88, 1, 1.18), front))
	parts.append(_part(shoulder - side * shoulder_w * 0.75 - twist * 0.7, shoulder + side * shoulder_w * 0.75 + twist * 0.7, 1.9 * thick, 1.9 * thick, Mat.TOP if c["outfit"] != "tank" else Mat.SKIN, Group.BODY))
	if man < 0.0:
		var bust := shoulder - up * chest_r * 0.75 + front * chest_r * 0.42
		parts.append(_part(bust - side * 1.6, bust + side * 1.6, chest_r * (0.62 - 0.14 * man), chest_r * (0.62 - 0.14 * man), Mat.TOP, Group.BODY, Vector3.ONE, front))
	parts.append(_part(hip + up * 1.7, hip + up * 1.9, hip_r * 1.06, waist_r * 1.06, Mat.TRIM, Group.BODY, Vector3(0.95, 0.24, 1.2), front))
	match c["outfit"]:
		"vest":  # an open vest: accent color on the sides
			for s in [-1.0, 1.0]:
				parts.append(_part(hip + up * 3.2 + side * s * waist_r * 0.72 + belly, shoulder - up * chest_r * 0.2 + side * s * chest_r * 0.72, waist_r * 0.62, chest_r * 0.6, Mat.TRIM, Group.BODY, Vector3(1.5, 1, 0.9), front))
		"jacket":  # a bright zip
			parts.append(_part(hip + up * 3.0 + front * waist_r * 0.75 + belly, shoulder + front * chest_r * 0.75, 0.75, 0.75, Mat.TRIM, Group.BODY))
		"dress":
			var hem := (near_knee + far_knee) * 0.5
			parts.append(_part(hip + up, hip.lerp(hem, 0.8), hip_r * 1.05, hip_r * 1.3 + absf(near_knee.x - far_knee.x) * 0.22, Mat.TOP, Group.BODY, Vector3(1, 1, 1.1), front))
	# The head, in its own space: x to the front, y up.
	var tilt := -deg_to_rad(p[0] * 0.5 + p[1])
	var turn := Basis(Vector3(0, 0, 1), tilt)
	var head := Transform3D(turn.scaled(Vector3.ONE * head_r), neck + turn.y * (head_r * 1.02))
	parts.append(_part(neck - up * 1.5, head.origin, arm_r * 0.95, arm_r * 0.95, Mat.SKIN, Group.HEAD))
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
	return {"parts": parts, "head": head, "face": face_points(c)}


## Where the features sit on the head, in head sizes, and how big they are.
static func face_points(c: Dictionary) -> Dictionary:
	var wide: float = 1.0 + 0.16 * c["face"]
	return {
		"eye": Vector3(0.86, -0.06, 0.40 * wide), "eye_size": 1.0 + 0.45 * c["eyes"],
		"brow": Vector3(0.86, 0.24 + 0.08 * c["eyes"], 0.42 * wide),
		"mouth": Vector3(0.88, -0.66, 0.0), "mouth_size": 1.0 + 0.5 * c["mouth"],
		"nose": Vector3(1.0, -0.3, 0.0), "nose_size": 1.0 + 0.6 * c["nose"],
	}


static func _head(c: Dictionary, head: Transform3D, r: float, face_3d: bool) -> Array:
	var out := []
	var front := head.basis.x.normalized()
	var wide: float = 1.0 + 0.16 * c["face"]
	var jaw: float = c["jaw"]
	var add := func(a: Vector3, b: Vector3, ra: float, rb: float, mat: Mat, group: Group, squash := Vector3.ONE) -> void:
		out.append(_part(head * a, head * b, ra * r, rb * r, mat, group, squash, front))
	add.call(Vector3(-0.08, 0.1, 0), Vector3(0.0, 0.12, 0), 1.0, 1.0, Mat.SKIN, Group.HEAD, Vector3(1, 1, 0.9 * wide))
	add.call(Vector3(0.18, -0.2, 0), Vector3(0.32, -0.66 - 0.1 * jaw, 0), 0.8, 0.44 + 0.14 * jaw, Mat.SKIN, Group.HEAD, Vector3(1, 1, (0.98 + 0.14 * jaw) * wide))
	var size: float = 1.0 + 0.6 * c["nose"]
	add.call(Vector3(0.9, -0.05, 0), Vector3(0.93 + 0.17 * size, -0.3, 0), 0.08, 0.13 * size, Mat.SKIN, Group.HEAD)
	for s in [-1.0, 1.0]:
		add.call(Vector3(-0.08, -0.1, 0.88 * wide * s), Vector3(-0.12, 0.12, 0.93 * wide * s), 0.16, 0.2, Mat.SKIN, Group.HEAD)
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
	var hair := func(spots: Array) -> void:
		for s in spots:
			add.call(Vector3(s[0], s[1], s[2]), Vector3(s[0] + 0.01, s[1], s[2]), s[3], s[3], Mat.HAIR, Group.HAIR)
	var cap := [[-0.22, 0.28, 0.0, 1.0], [0.18, 0.62, 0.0, 0.62], [-0.42, -0.05, 0.4 * wide, 0.6], [-0.42, -0.05, -0.4 * wide, 0.6]]
	match c["hairstyle"]:
		"band":
			hair.call(cap + [[0.5, 0.72, 0.25, 0.38], [0.5, 0.72, -0.25, 0.38]])
			add.call(Vector3(-0.02, 0.34, 0), Vector3(-0.02, 0.36, 0), 1.1, 1.1, Mat.TRIM, Group.HAIR, Vector3(1.0, 0.15, 0.96 * wide))
			add.call(Vector3(-1.05, 0.3, 0.1), Vector3(-1.75, -0.15, 0.25), 0.16, 0.1, Mat.TRIM, Group.HAIR)
			add.call(Vector3(-1.05, 0.3, -0.05), Vector3(-1.6, -0.45, 0.0), 0.16, 0.1, Mat.TRIM, Group.HAIR)
		"short":
			hair.call(cap + [[0.55, 0.78, 0.3, 0.36], [0.62, 0.72, -0.15, 0.34], [-0.1, 1.05, 0.1, 0.42], [-0.6, 0.85, -0.1, 0.4], [0.25, 1.0, -0.15, 0.36]])
		"mohawk":
			for i in 6:
				var a := 0.5 + i * 0.42
				add.call(Vector3(cos(a) * 0.8, 0.1 + sin(a) * 0.8, 0), Vector3(cos(a + 0.12) * 1.62, 0.1 + sin(a + 0.12) * 1.62, 0), 0.26, 0.1, Mat.HAIR, Group.HAIR)
		"ponytail":
			hair.call(cap + [[0.52, 0.7, 0.3, 0.36], [0.45, 0.78, -0.3, 0.36]])
			add.call(Vector3(-1.0, 0.55, 0), Vector3(-1.12, 0.5, 0), 0.24, 0.24, Mat.TRIM, Group.HAIR)
			add.call(Vector3(-1.2, 0.5, 0), Vector3(-1.75, -0.7, 0), 0.4, 0.14, Mat.HAIR, Group.HAIR)
		"long":
			hair.call(cap + [[0.5, 0.74, 0.32, 0.38], [0.45, 0.78, -0.3, 0.38]])
			for s in [-1.0, 1.0]:
				add.call(Vector3(-0.35, 0.1, 0.62 * wide * s), Vector3(-0.55, -1.5, 0.55 * wide * s), 0.5, 0.34, Mat.HAIR, Group.HAIR)
			add.call(Vector3(-0.6, 0.1, 0), Vector3(-0.8, -1.6, 0), 0.66, 0.42, Mat.HAIR, Group.HAIR)
		"bun":
			hair.call(cap + [[0.45, 0.72, 0.2, 0.36], [0.45, 0.72, -0.2, 0.36], [-0.85, 1.1, 0.0, 0.5]])
		"afro":
			hair.call([[-0.3, 0.55, 0.0, 1.3], [-0.45, 0.1, 0.55, 0.8], [-0.45, 0.1, -0.55, 0.8], [0.3, 0.98, 0.0, 0.72]])
	if c["beard"]:
		hair.call([[0.45, -0.78, 0.0, 0.46], [0.12, -0.62, 0.42 * wide, 0.38], [0.12, -0.62, -0.42 * wide, 0.38], [0.8, -0.52, 0.16, 0.16], [0.8, -0.52, -0.16, 0.16]])
	return out
