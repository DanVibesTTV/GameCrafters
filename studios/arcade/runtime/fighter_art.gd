class_name FighterArt
extends RefCounted
## The built-in fighters of beat 'em ups. Each is a small jointed figure: a
## look says how it is built and dressed, a pose says how its joints stand, and
## the picture is drawn pixel by pixel once and kept. Figures face right; the
## caller mirrors them.

const SIZE := 80
## Where the ground under the figure is on the picture.
const FEET := Vector2(40, 74)
## Half the height of an ordinary figure.
const HALF := 21.0
const OUTLINE := Color("120e1f")

## Lengths in pixels. "hair", "extra" and "hold" pick what _dress draws.
const LOOKS := {
	"player": {"leg": 9.5, "torso": 12.5, "arm": 7.0, "head": 4.6, "limb": 2.3, "body": 4.6,
		"skin": Color("f0b088"), "hair": Color("6b3a26"), "top": Color("2fa8d8"), "sleeve": Color("2fa8d8"), "pants": Color("3a4a86"), "shoes": Color("f2f2f2"), "glove": Color("f0b088"),
		"trim": Color("ff6b4a"), "style": "headband"},
	"thug": {"leg": 9.5, "torso": 12.5, "arm": 7.0, "head": 4.5, "limb": 2.4, "body": 4.8,
		"skin": Color("d99a72"), "hair": Color("4bd66a"), "top": Color("c8492f"), "sleeve": Color("d99a72"), "pants": Color("4b4a5c"), "shoes": Color("2a2433"), "glove": Color("2f2a3a"),
		"trim": Color("ffd166"), "style": "mohawk"},
	"slasher": {"leg": 9.5, "torso": 12.0, "arm": 7.0, "head": 4.4, "limb": 2.0, "body": 4.0,
		"skin": Color("e8c0a0"), "hair": Color("5b3a86"), "top": Color("7d4fc4"), "sleeve": Color("7d4fc4"), "pants": Color("2b2b3d"), "shoes": Color("b9b4c9"), "glove": Color("e8c0a0"),
		"trim": Color("c77dff"), "style": "hood", "hold": "knife"},
	"thrower": {"leg": 9.2, "torso": 12.0, "arm": 7.0, "head": 4.6, "limb": 2.2, "body": 4.8,
		"skin": Color("c98a62"), "hair": Color("2f8f4e"), "top": Color("e8e2cf"), "sleeve": Color("e8e2cf"), "pants": Color("6b5a3c"), "shoes": Color("3a2d22"), "glove": Color("c98a62"),
		"trim": Color("2f8f4e"), "style": "cap", "hold": "bottle"},
	"brute": {"leg": 10.0, "torso": 17.0, "arm": 9.5, "head": 5.0, "limb": 3.7, "body": 8.0,
		"skin": Color("d8946a"), "hair": Color("5a3520"), "top": Color("e8a33d"), "sleeve": Color("d8946a"), "pants": Color("5a4a7a"), "shoes": Color("2d2536"), "glove": Color("8a5a34"),
		"trim": Color("ffe3a0"), "style": "beard"},
	"boss": {"leg": 12.5, "torso": 17.5, "arm": 9.8, "head": 5.4, "limb": 3.2, "body": 7.0,
		"skin": Color("e0a884"), "hair": Color("e9e4f5"), "top": Color("d13f93"), "sleeve": Color("d13f93"), "pants": Color("8c2a68"), "shoes": Color("1f1a2b"), "glove": Color("ffd166"),
		"trim": Color("ffffff"), "style": "slick"},
	# People who do not fight (see [GameNpcs]).
	"kid": {"leg": 6.0, "torso": 9.0, "arm": 5.0, "head": 4.4, "limb": 1.8, "body": 3.6,
		"skin": Color("e8b48c"), "hair": Color("3a2a22"), "top": Color("ffd166"), "sleeve": Color("ffd166"), "pants": Color("4f7fd0"), "shoes": Color("e5484d"), "glove": Color("e8b48c"),
		"trim": Color("e5484d"), "style": "tuft"},
	"granny": {"leg": 7.6, "torso": 11.0, "arm": 6.2, "head": 4.5, "limb": 1.9, "body": 4.6,
		"skin": Color("f0cdb0"), "hair": Color("dcdce6"), "top": Color("9a6fc0"), "sleeve": Color("9a6fc0"), "pants": Color("6a4a8a"), "shoes": Color("4a3a50"), "glove": Color("f0cdb0"),
		"trim": Color("f3e9ff"), "style": "bun"},
	"worker": {"leg": 9.5, "torso": 13.0, "arm": 7.2, "head": 4.5, "limb": 2.5, "body": 5.4,
		"skin": Color("a9714b"), "hair": Color("ffb01f"), "top": Color("ff8c2b"), "sleeve": Color("4d6a9a"), "pants": Color("3d5580"), "shoes": Color("6b4a2c"), "glove": Color("d8c39a"),
		"trim": Color("f5ffa8"), "style": "helmet"},
	"shopkeeper": {"leg": 9.0, "torso": 12.5, "arm": 6.8, "head": 4.7, "limb": 2.3, "body": 5.8,
		"skin": Color("e6a982"), "hair": Color("5c4636"), "top": Color("f2efe6"), "sleeve": Color("f2efe6"), "pants": Color("4a4458"), "shoes": Color("2a2433"), "glove": Color("e6a982"),
		"trim": Color("2f9e6e"), "style": "moustache"},
	"medic": {"leg": 9.5, "torso": 12.5, "arm": 7.0, "head": 4.5, "limb": 2.2, "body": 4.6,
		"skin": Color("c98f68"), "hair": Color("2c2233"), "top": Color("f4f8ff"), "sleeve": Color("f4f8ff"), "pants": Color("7fb6d6"), "shoes": Color("e9eef7"), "glove": Color("7fd6c2"),
		"trim": Color("e5484d"), "style": "ponytail"},
}

## Joint angles in degrees: 0 hangs straight down, 90 points forwards.
## [lean of the body, head, near arm: upper, lower, far arm: upper, lower,
##  near leg: upper, lower, far leg: upper, lower]
const POSES := {
	"idle": [[6, 0, 18, 118, 48, 128, -20, -34, 26, 2], [8, 0, 14, 112, 44, 122, -22, -38, 28, 0]],
	"walk": [[8, 0, 34, 100, 0, 80, -28, -48, 32, 14], [8, 0, 24, 96, 12, 86, -14, -62, 20, 0], [7, 0, 10, 90, 26, 94, 14, -44, 4, -8],
		[8, 0, 0, 80, 34, 100, 32, 14, -28, -48], [8, 0, 12, 86, 24, 96, 20, 0, -14, -62], [7, 0, 26, 94, 10, 90, 4, -8, 14, -44]],
	"jab": [[4, 0, -40, 70, 40, 130, -20, -34, 26, 2], [16, 0, 88, 92, 20, 120, -32, -36, 32, 4], [10, 0, 50, 105, 34, 124, -24, -36, 28, 2]],
	"hook": [[-4, 0, -70, 30, 50, 125, -16, -34, 24, 0], [22, 0, 98, 122, -20, 80, -38, -42, 36, 2], [14, 0, 60, 120, 20, 110, -28, -38, 30, 2]],
	"knee": [[8, 0, 40, 100, 60, 110, -26, -40, 22, 0], [-6, 0, 30, 70, 50, 90, 104, 4, -6, -10], [2, 0, 24, 100, 48, 118, 40, -20, 6, -10]],
	"kick": [[0, 0, 0, 80, 50, 120, 60, -30, -6, -14], [-28, 10, -30, 40, 30, 100, 94, 92, -8, -10], [-8, 0, 10, 90, 44, 120, 50, 10, -4, -14]],
	"sweep": [[20, 0, 10, 70, 40, 110, 20, -60, 66, -50], [-20, 10, -40, -10, 40, 80, 78, 82, 70, -62], [4, 0, 10, 90, 44, 118, 44, 0, 60, -50]],
	"uppercut": [[30, 0, -10, 60, 30, 110, 34, -40, 44, -30], [-8, -10, 160, 172, -20, 40, -14, -20, 14, 6], [2, 0, 110, 150, 20, 90, -18, -30, 22, 2]],
	"spin_kick": [[0, 0, -60, 20, -40, 30, 20, -20, -10, -20], [-34, 14, -70, -20, -50, 0, 104, 102, -4, -6], [-8, 0, 0, 80, 40, 110, 60, 20, -8, -16]],
	"jump": [[6, 0, 40, 130, 70, 140, 40, -50, 10, -60]],
	"jump_kick": [[-24, 8, -30, 50, 40, 110, 82, 80, 40, -50]],
	"pipe": [[-10, 0, 170, 220, 150, 200, -18, -32, 24, 2], [24, 0, 84, 88, 70, 80, -34, -40, 36, 4], [14, 0, 50, 60, 44, 60, -26, -36, 30, 2]],
	"spin": [[0, 0, 90, 90, -90, -90, 30, -20, -20, -40], [0, 0, 70, 90, -70, -90, -20, -40, 30, -10], [0, 0, 90, 80, -90, -80, 26, 0, -26, -30]],
	"shockwave": [[-10, 0, -60, -20, -50, -10, -10, -34, 24, 0], [30, 0, 70, 80, 84, 88, -40, -44, 40, 4], [18, 0, 50, 90, 60, 100, -28, -38, 30, 2]],
	"hold": [[12, 0, 62, 96, 74, 100, -24, -36, 26, 2]],
	"hold_knee": [[14, 0, 66, 100, 76, 104, -34, -50, 18, 0], [-4, 0, 56, 92, 66, 98, 96, 0, -8, -12], [8, 0, 62, 96, 72, 100, 30, -30, 8, -8]],
	"toss": [[-8, 0, 150, 172, 140, 166, -20, -36, 26, 2], [26, 0, 96, 92, 84, 88, -36, -42, 38, 4], [16, 0, 56, 70, 48, 66, -28, -38, 30, 2]],
	"held": [[24, 18, 20, 60, 34, 74, -16, -34, 22, 4]],
	"hurt": [[-18, -20, -20, 30, 20, 60, -10, -30, 24, 14], [-26, -24, -30, 10, 10, 40, -6, -30, 30, 20]],
	"fall": [[-70, -10, -120, -90, 150, 120, 70, 30, 100, 60]],
	"lie": [[-90, 0, -110, -100, -100, -80, 90, 88, 86, 92]],
	"rise": [[40, 0, 30, 50, 50, 60, 60, -60, 90, -10]],
	"wind": [[-10, 0, -60, 50, 40, 120, -14, -32, 24, 0]],
	"lunge_wind": [[34, -10, -70, -20, 30, 100, 50, -40, 60, -40]],
	"lunge": [[44, -20, 86, 90, -40, 0, -52, -58, 50, 10]],
	"throw_wind": [[-14, 0, 200, 250, 60, 90, -14, -30, 26, 4]],
	"throw": [[24, 0, 70, 76, -30, 20, -34, -40, 34, 4]],
	"slam_wind": [[-14, -6, 172, 190, 160, 178, -16, -32, 24, 2]],
	"slam": [[52, -16, 40, 30, 60, 40, -20, -60, 56, -20]],
	# People who do not fight.
	"stand": [[2, 0, 8, 24, -6, 14, -7, -10, 9, 5], [3, 0, 10, 28, -4, 18, -7, -10, 9, 5]],
	"stroll": [[5, 0, 26, 44, -18, 2, -26, -44, 30, 12], [5, 0, 16, 34, -8, 10, -12, -56, 18, 0], [4, 0, 2, 20, 6, 24, 13, -40, 4, -8],
		[5, 0, -18, 2, 26, 44, 30, 12, -26, -44], [5, 0, -8, 10, 16, 34, 18, 0, -12, -56], [4, 0, 6, 24, 2, 20, 4, -8, 13, -40]],
	"win": [[0, 0, 170, 176, 20, 100, -8, -12, 10, 6], [0, 0, 160, 176, 20, 100, -8, -12, 10, 6]],
}

static var _made := {}


static func frames(pose: String) -> int:
	return POSES[pose].size()


## The figure in one frame of a pose. [param hands]: "pipe" puts one in its hand.
static func texture(look: String, pose: String, frame: int = 0, hands := "") -> Texture2D:
	var key := "%s/%s/%d/%s" % [look, pose, frame, hands]
	if not _made.has(key):
		_made[key] = ImageTexture.create_from_image(make_image(look, pose, frame, hands))
	return _made[key]


## Draws a figure with its feet on [param feet]. [param facing]: 1 or -1.
static func draw(canvas: CanvasItem, look: String, pose: String, frame: int, feet: Vector2, facing := 1.0, scale := 1.0, tint := Color.WHITE, hands := "") -> void:
	canvas.draw_set_transform(feet.floor(), 0.0, Vector2(facing * scale, scale))
	canvas.draw_texture(texture(look, pose, frame, hands), -FEET, tint)
	canvas.draw_set_transform(Vector2.ZERO)


## How big a figure is that just stands there.
static func size_of(look: String) -> Vector2:
	var key := "size:" + look
	if not _made.has(key):
		_made[key] = Vector2(make_image(look, "stand").get_used_rect().size)
	return _made[key]


## The upper part of a figure, for lists and the health bar.
static func icon(look: String, size := 24) -> ImageTexture:
	var img := make_image(look, "idle", 0)
	var used := img.get_used_rect()
	var side := mini(used.size.x, used.size.y)
	var out := img.get_region(Rect2i(used.position + Vector2i((used.size.x - side) / 2, 0), Vector2i(side, side)))
	out.resize(size, size, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(out)


# --- Drawing ------------------------------------------------------------------------

static func _way(degrees: float) -> Vector2:
	return Vector2.DOWN.rotated(-deg_to_rad(degrees))


static func make_image(look_id: String, pose: String, frame: int = 0, hands := "") -> Image:
	var look: Dictionary = LOOKS[look_id]
	var p: Array = POSES[pose][frame % POSES[pose].size()]
	var img := SpriteFormat.new_image(SIZE, SIZE)
	var leg: float = look["leg"]
	var arm: float = look["arm"]
	var limb: float = look["limb"]
	var body: float = look["body"]
	# From the hip down to the feet, then moved so that the lower one stands.
	var hip := Vector2.ZERO
	var near_knee := hip + _way(p[6]) * leg
	var near_foot := near_knee + _way(p[7]) * leg
	var far_knee := hip + _way(p[8]) * leg
	var far_foot := far_knee + _way(p[9]) * leg
	var back := _way(180.0 - p[0])
	var neck := hip + back * float(look["torso"])
	var shoulder := hip + back * (float(look["torso"]) - 2.0)
	var head := neck + _way(180.0 - p[0] * 0.5 - p[1]) * (float(look["head"]) + 0.5)
	var near_elbow := shoulder + _way(p[2]) * arm
	var near_hand := near_elbow + _way(p[3]) * arm
	var far_elbow := shoulder + _way(p[4]) * arm
	var far_hand := far_elbow + _way(p[5]) * arm
	var ground := maxf(near_foot.y, far_foot.y) + 1.5
	if pose == "lie":
		ground = body + 1.0
	var by := Vector2(FEET.x, FEET.y - ground)
	if pose == "lie":
		by.x += 14.0
	elif not pose in ["fall", "jump", "jump_kick"]:
		by.x -= (near_foot.x + far_foot.x) / 4.0
	var pants: Color = look["pants"]
	var skin: Color = look["skin"]
	var sleeve: Color = look["sleeve"]
	var glove: Color = look["glove"]
	var shoes: Color = look["shoes"]
	# Far side first, a little darker.
	var far := func(c: Color) -> Color: return c.darkened(0.32)
	_limb(img, by + shoulder, by + far_elbow, limb, limb * 0.9, far.call(sleeve))
	_limb(img, by + far_elbow, by + far_hand, limb * 0.9, limb * 0.8, far.call(skin))
	_ball(img, by + far_hand, limb * 1.05, far.call(glove))
	_limb(img, by + hip, by + far_knee, limb * 1.25, limb * 1.05, far.call(pants))
	_limb(img, by + far_knee, by + far_foot, limb * 1.05, limb * 0.85, far.call(pants))
	_foot(img, by + far_foot, p[9], limb, far.call(shoes))
	_limb(img, by + hip, by + near_knee, limb * 1.3, limb * 1.1, pants, true)
	_limb(img, by + near_knee, by + near_foot, limb * 1.1, limb * 0.9, pants)
	_foot(img, by + near_foot, p[7], limb, shoes)
	# The body gets wider at the shoulders.
	_limb(img, by + hip - back * 0.5, by + shoulder - back * (body * 0.35), body * 0.72, body * 0.95, look["top"], true)
	_limb(img, by + hip + back * 0.2 - back.orthogonal() * body * 0.55, by + hip + back * 0.2 + back.orthogonal() * body * 0.55, 0.9, 0.9, look["trim"])
	_dress(img, look, look_id, by, hip, shoulder, back)
	_head(img, look, by + head, p[0] * 0.5 + p[1])
	var held: String = hands if hands != "" else look.get("hold", "")
	if held != "":
		_hold(img, held, by + near_hand, p[3])
	_limb(img, by + shoulder, by + near_elbow, limb * 1.05, limb * 0.95, sleeve, true)
	_limb(img, by + near_elbow, by + near_hand, limb * 0.95, limb * 0.85, skin, true)
	_ball(img, by + near_hand, limb * 1.2, glove)
	_outline(img)
	return img


static func _dress(img: Image, look: Dictionary, look_id: String, by: Vector2, hip: Vector2, shoulder: Vector2, back: Vector2) -> void:
	var front := -back.orthogonal() if back.orthogonal().x < 0 else back.orthogonal()
	var body: float = look["body"]
	var chest := by + shoulder - back * 3.0
	match look_id:
		"player":  # an open vest over the shirt
			_limb(img, chest - front * body * 0.35, by + hip + back * 2.0 - front * body * 0.35, 1.6, 1.4, look["trim"])
		"thug":  # a torn top
			_limb(img, chest + front * body * 0.5, chest + front * body * 0.3 - back * 3.0, 0.8, 0.6, look["skin"])
		"slasher":
			_limb(img, chest + front * 1.5, by + hip + back * 2.0 + front * 1.5, 0.5, 0.5, look["trim"])
		"thrower":  # braces
			_limb(img, chest + front * 1.2, by + hip + back * 1.0 + front * 1.0, 0.7, 0.7, look["trim"])
		"brute":  # straps over a bare chest
			_limb(img, by + shoulder - back * 0.5 + front * body * 0.45, by + hip + back * 7.0 + front * body * 0.4, 1.6, 2.2, look["skin"])
			_limb(img, by + shoulder + front, by + hip + back * 5.0 + front * 3.0, 0.8, 0.8, look["trim"])
		"boss":  # shirt, tie and lapel
			_limb(img, by + shoulder + front * body * 0.5, by + hip + back * 7.0 + front * body * 0.55, 1.7, 0.6, look["trim"])
			_limb(img, by + shoulder + front * body * 0.7 - back, by + hip + back * 8.0 + front * body * 0.62, 0.6, 0.6, Color("2a1a3a"))
			_limb(img, by + shoulder + front, by + hip + back * 6.0 + front * 3.4, 0.7, 0.7, Color("8c2a68"))
		"kid":  # a striped shirt
			for i in 2:
				_limb(img, by + hip + back * (3.0 + i * 3.0) - front * body * 0.7, by + hip + back * (3.0 + i * 3.0) + front * body * 0.7, 0.6, 0.6, look["trim"])
		"granny":  # a long skirt and a shawl
			_limb(img, by + hip + back, by + hip - back * 7.0, body * 0.8, body * 1.05, look["pants"], true)
			_limb(img, chest - front * body * 0.8 + back, chest + front * body * 0.8 - back, 1.3, 1.1, look["trim"])
		"worker":  # a vest with bright stripes
			_limb(img, chest - front * body * 0.6 - back * 3.0, chest + front * body * 0.8 - back * 3.0, 0.8, 0.8, look["trim"])
			_limb(img, by + shoulder + front * 2.0, by + hip + back * 2.0 + front * 2.0, 0.7, 0.7, look["trim"])
		"shopkeeper":  # an apron
			_limb(img, chest + front * body * 0.45 - back, by + hip - back * 4.0 + front * body * 0.3, 1.8, 2.8, look["trim"])
		"medic":  # a red cross
			_limb(img, chest + front * 0.6 - back * 2.0, chest + front * 3.6 - back * 2.0, 0.7, 0.7, look["trim"])
			_limb(img, chest + front * 2.1 - back * 0.5, chest + front * 2.1 - back * 3.5, 0.7, 0.7, look["trim"])


static func _head(img: Image, look: Dictionary, at: Vector2, tilt: float) -> void:
	var r: float = look["head"]
	var turn := deg_to_rad(tilt)
	var place := func(x: float, y: float) -> Vector2: return at + (Vector2(x, y) * r).rotated(turn)
	var hair: Color = look["hair"]
	if look["style"] == "hood":
		_ball(img, place.call(-0.25, -0.12), r * 1.22, look["top"])
	_ball(img, at, r, look["skin"])
	_ball(img, place.call(0.35, 0.35), r * 0.62, look["skin"])  # jaw
	match look["style"]:
		"headband":
			for spot in [[-0.45, -0.45, 0.75], [0.05, -0.75, 0.55], [-0.75, 0.05, 0.5], [0.5, -0.8, 0.35]]:
				_ball(img, place.call(spot[0], spot[1]), r * spot[2], hair)
			_limb(img, place.call(-0.95, -0.15), place.call(0.85, -0.3), 0.8, 0.8, look["trim"])
			_limb(img, place.call(-1.0, -0.1), place.call(-1.8, 0.35), 0.8, 0.5, look["trim"])
		"mohawk":
			_ball(img, place.call(-0.35, -0.2), r * 0.72, look["skin"].darkened(0.12))
			for i in 5:
				_limb(img, place.call(-0.85 + i * 0.36, -0.6 - 0.1 * i), place.call(-1.15 + i * 0.38, -1.35 - 0.12 * minf(i, 3)), 0.9, 0.6, hair)
		"hood":
			_ball(img, place.call(0.2, 0.0), r * 0.72, look["skin"].darkened(0.18))
			_limb(img, place.call(-0.1, 0.45), place.call(0.95, 0.4), 1.1, 0.9, look["trim"])
		"cap":
			for spot in [[-0.3, -0.5, 0.72], [0.15, -0.6, 0.62]]:
				_ball(img, place.call(spot[0], spot[1]), r * spot[2], hair)
			_limb(img, place.call(0.2, -0.4), place.call(1.5, -0.25), 0.9, 0.6, hair.darkened(0.25))
		"beard":
			for spot in [[0.25, 0.75, 0.55], [0.6, 0.55, 0.4], [-0.2, 0.6, 0.45]]:
				_ball(img, place.call(spot[0], spot[1]), r * spot[2], hair)
		"slick":
			for spot in [[-0.45, -0.45, 0.72], [0.1, -0.75, 0.5], [-0.85, 0.1, 0.45], [0.6, -0.75, 0.35]]:
				_ball(img, place.call(spot[0], spot[1]), r * spot[2], hair)
		"tuft":
			for spot in [[-0.45, -0.4, 0.7], [0.05, -0.75, 0.55], [0.5, -0.75, 0.35]]:
				_ball(img, place.call(spot[0], spot[1]), r * spot[2], hair)
			_limb(img, place.call(-0.2, -1.1), place.call(-0.5, -1.7), 0.8, 0.5, hair)
		"bun":
			for spot in [[-0.5, -0.35, 0.75], [0.1, -0.8, 0.5], [-0.8, 0.2, 0.4]]:
				_ball(img, place.call(spot[0], spot[1]), r * spot[2], hair)
			_ball(img, place.call(-1.0, -0.95), r * 0.52, hair)
		"helmet":
			_ball(img, place.call(-0.1, -0.5), r * 0.95, hair)
			_ball(img, place.call(0.3, 0.2), r * 0.72, look["skin"])
			_limb(img, place.call(-1.0, -0.3), place.call(1.45, -0.3), 0.8, 0.7, hair.darkened(0.15))
		"moustache":
			for spot in [[-0.75, 0.0, 0.45], [-0.6, -0.35, 0.4]]:
				_ball(img, place.call(spot[0], spot[1]), r * spot[2], hair)
			_limb(img, place.call(0.45, 0.62), place.call(1.05, 0.68), 0.9, 0.7, hair)
		"ponytail":
			for spot in [[-0.45, -0.45, 0.72], [0.1, -0.75, 0.5], [0.55, -0.7, 0.32]]:
				_ball(img, place.call(spot[0], spot[1]), r * spot[2], hair)
			_limb(img, place.call(-1.0, -0.2), place.call(-1.7, 1.0), 1.4, 0.7, hair)
	if look["style"] == "slick":  # sunglasses
		_limb(img, place.call(0.1, -0.05), place.call(0.95, -0.05), 0.9, 0.9, Color("17132a"))
	else:
		_dot(img, Vector2i(place.call(0.55, -0.02).floor()), OUTLINE)
		_dot(img, Vector2i(place.call(0.55, 0.22).floor()), OUTLINE)


static func _hold(img: Image, what: String, hand: Vector2, angle: float) -> void:
	var way := _way(angle)
	match what:
		"knife":
			_limb(img, hand + way * 1.5, hand + way * 9.0, 1.0, 0.4, Color("e8f0ff"))
		"bottle":
			var up := _way(angle + 80.0)
			_limb(img, hand + up * 2.0, hand + up * 6.0, 1.9, 1.9, Color("4fbf7a"))
			_limb(img, hand - up * 2.0, hand + up * 2.0, 0.8, 0.9, Color("4fbf7a"))
		"pipe":
			_limb(img, hand - way * 3.0, hand + way * 17.0, 1.2, 1.2, Color("a9b6c9"))
			_ball(img, hand + way * 17.0, 1.9, Color("8b98ad"))


static func _foot(img: Image, at: Vector2, shin: float, limb: float, color: Color) -> void:
	var toe := _way(clampf(shin + 90.0, 60.0, 190.0))
	_limb(img, at, at + toe * limb * 1.5, limb * 0.85, limb * 0.7, color)


## A round-ended bar that can get thinner, lit from the upper left.
## [param apart]: leaves a dark line where it covers something drawn before.
static func _limb(img: Image, from: Vector2, to: Vector2, r0: float, r1: float, color: Color, apart := false) -> void:
	var grow := maxf(r0, r1) + 1.5
	var box := Rect2(from, Vector2.ZERO).expand(to).grow(grow)
	var axis := to - from
	var length2 := maxf(axis.length_squared(), 0.0001)
	for y in range(floori(box.position.y), ceili(box.end.y) + 1):
		for x in range(floori(box.position.x), ceili(box.end.x) + 1):
			var at := Vector2(x + 0.5, y + 0.5)
			var along := clampf((at - from).dot(axis) / length2, 0.0, 1.0)
			var off := at - (from + axis * along)
			var r := lerpf(r0, r1, along)
			var far := off.length()
			if far <= r:
				var light := off.dot(Vector2(-0.55, -0.83)) / maxf(r, 0.1)
				_dot(img, Vector2i(x, y), color.lightened(0.2) if light > 0.45 and r > 1.2 else (color.darkened(0.24) if light < -0.4 and r > 1.2 else color))
			elif apart and far <= r + 0.9 and Rect2i(0, 0, SIZE, SIZE).has_point(Vector2i(x, y)) and img.get_pixel(x, y).a > 0.0:
				_dot(img, Vector2i(x, y), img.get_pixel(x, y).darkened(0.5))


static func _ball(img: Image, at: Vector2, r: float, color: Color) -> void:
	_limb(img, at, at + Vector2(0.01, 0), r, r, color)


static func _dot(img: Image, at: Vector2i, color: Color) -> void:
	if at.x >= 0 and at.y >= 0 and at.x < SIZE and at.y < SIZE:
		img.set_pixelv(at, color)


static func _outline(img: Image) -> void:
	var from: Image = img.duplicate()
	for y in SIZE:
		for x in SIZE:
			if from.get_pixel(x, y).a > 0.0:
				continue
			for n: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var at := Vector2i(x, y) + n
				if at.x >= 0 and at.y >= 0 and at.x < SIZE and at.y < SIZE and from.get_pixelv(at).a > 0.0:
					img.set_pixel(x, y, OUTLINE)
					break
