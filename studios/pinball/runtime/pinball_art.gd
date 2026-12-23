class_name PinballArt
extends RefCounted
## What a table looks like: built-in pixel art, or the game's PixelStudio
## sprites where parts use them. The editor and the running game both draw
## through this, so they always match.

const THEMES := {
	"midnight": {"label": "Midnight", "floor": Color("151a3d"), "rays": Color("1e2654"), "deep": Color("0d1029"), "wall": Color("8fa3d9"), "shine": Color("dbe6ff"), "trim": Color("ff4d8d")},
	"sunset": {"label": "Sunset", "floor": Color("4a1d3f"), "rays": Color("6b2a45"), "deep": Color("2a1029"), "wall": Color("ffb36b"), "shine": Color("ffe9c4"), "trim": Color("ffd23d")},
	"forest": {"label": "Forest", "floor": Color("12382f"), "rays": Color("1a4d3c"), "deep": Color("0a201d"), "wall": Color("b9c98a"), "shine": Color("f0f7cf"), "trim": Color("ff7a4d")},
	"candy": {"label": "Candy", "floor": Color("3a2a6b"), "rays": Color("4d3a8c"), "deep": Color("201745"), "wall": Color("ff9bd8"), "shine": Color("ffe3f6"), "trim": Color("5ff0e0")},
	"classic": {"label": "Classic", "floor": Color("6b4a2c"), "rays": Color("7a5733"), "deep": Color("3d2817"), "wall": Color("d9dde8"), "shine": Color("ffffff"), "trim": Color("d9333f")},
}
const SHADOW := Color(0, 0, 0, 0.35)
const SHADOW_BY := Vector2(3, 4)
const OUTLINE := Color("0a0b18")
## The state of a part nobody is playing with, for the editor.
const IDLE := {"lit": false, "flash": 0.0, "swing": 0.0}

var theme: Dictionary
var sprites: SpriteSet


func _init(definition: Dictionary, assets: Dictionary = {}) -> void:
	theme = THEMES[definition["table"]["theme"]]
	sprites = SpriteSet.new(assets)


# --- The table ------------------------------------------------------------------------

## The playfield with rays from the flippers, the drain and the launcher lane.
func draw_floor(c: CanvasItem) -> void:
	var size := PinballParts.SIZE
	c.draw_rect(Rect2(Vector2.ZERO, size), theme["floor"])
	var from := Vector2(PinballParts.CENTER_X, 470)
	for i in 16:
		var a := PI + PI * i / 16.0
		c.draw_colored_polygon(PackedVector2Array([from, from + Vector2.from_angle(a) * 700, from + Vector2.from_angle(a + PI / 32.0) * 700]), theme["rays"])
	for r in [118.0, 92.0]:
		c.draw_circle(from + Vector2(0, -210), r, theme["rays"] if r > 100.0 else theme["floor"])
	c.draw_arc(from + Vector2(0, -210), 105.0, 0, TAU, 48, Color(theme["trim"], 0.25), 2.0)
	# Everything outside the cabinet's walls, and the lane.
	var corner := PackedVector2Array([Vector2.ZERO])
	for i in 17:
		corner.append(PinballParts.ARCH_CENTER + Vector2.from_angle(PI + PI / 2.0 * i / 16.0) * PinballParts.ARCH_RADIUS)
	corner.append(Vector2(PinballParts.ARCH_CENTER.x, 0))
	c.draw_colored_polygon(corner, OUTLINE)
	for i in corner.size():
		corner[i].x = size.x - corner[i].x
	c.draw_colored_polygon(corner, OUTLINE)
	c.draw_rect(Rect2(0, PinballParts.ARCH_CENTER.y, 4, size.y), OUTLINE)
	c.draw_rect(Rect2(size.x - 4, PinballParts.ARCH_CENTER.y, 4, size.y), OUTLINE)
	var lane := Rect2(PinballParts.LANE_X, PinballParts.LANE_TOP, size.x - 4 - PinballParts.LANE_X, size.y)
	c.draw_rect(lane, theme["deep"])
	for y in range(200, 500, 24):
		var tip := Vector2(PinballParts.LAUNCH.x, y)
		c.draw_polyline(PackedVector2Array([tip + Vector2(-4, 4), tip, tip + Vector2(4, 4)]), Color(theme["trim"], 0.4), 2.0)
	c.draw_rect(Rect2(4, size.y - 14, PinballParts.LANE_X - 4, 14), Color(OUTLINE, 0.7))


func draw_cabinet(c: CanvasItem) -> void:
	for line in PinballParts.cabinet():
		_draw_wall(c, line)


func _draw_wall(c: CanvasItem, line: PackedVector2Array) -> void:
	c.draw_set_transform(SHADOW_BY)
	_thick(c, line, PinballParts.WALL, SHADOW)
	c.draw_set_transform(Vector2.ZERO)
	_thick(c, line, PinballParts.WALL + 2.0, OUTLINE)
	_thick(c, line, PinballParts.WALL, theme["wall"])
	c.draw_set_transform(Vector2(-0.5, -1))
	c.draw_polyline(line, theme["shine"], 1.0)
	c.draw_set_transform(Vector2.ZERO)


static func _thick(c: CanvasItem, line: PackedVector2Array, width: float, color: Color) -> void:
	# Round ends and corners only when opaque: see-through ones would show their overlap.
	c.draw_polyline(line, color, width)
	if color.a >= 1.0:
		for p in line:
			c.draw_circle(p, width / 2.0, color)


# --- Parts ------------------------------------------------------------------------------

## True for parts that never change while playing.
static func is_fixed(part: Dictionary) -> bool:
	return part["type"] in ["wall", "post", "picture"]


## True for parts painted on the table, under the walls and the ball.
static func is_flat(part: Dictionary) -> bool:
	return part["type"] in ["rollover", "hole", "light", "picture"]


## [param state]: "lit", "flash" (1 right after a hit, fading to 0) and "swing"
## (flippers). [param tick]: 60 a second, for animated sprites.
func draw_part(c: CanvasItem, part: Dictionary, state: Dictionary = IDLE, tick: int = 0) -> void:
	var at := PinballParts.position(part)
	var lit: bool = state["lit"]
	var flash: float = state["flash"]
	var color: Color = PinballParts.COLORS.get(part.get("color", "white"), Color.WHITE)
	var sprite: String = part.get("sprite", "")
	if sprites.has(sprite):
		_draw_sprite(c, part, at, sprite, lit, flash, color, tick)
		return
	match part["type"]:
		"wall": _draw_wall(c, PinballParts.wall_line(part))
		"flipper": _draw_flipper(c, part, at, state["swing"])
		"bumper": _draw_bumper(c, part, at, color, flash)
		"sling": _draw_sling(c, part, color, flash)
		"target": _draw_target(c, part, color, lit, flash)
		"rollover": _draw_rollover(c, at, color, lit)
		"hole": _draw_hole(c, part, at, color, flash)
		"post":
			c.draw_circle(at + SHADOW_BY, part["radius"], SHADOW)
			c.draw_circle(at, float(part["radius"]) + 1.0, OUTLINE)
			c.draw_circle(at, part["radius"], theme["trim"])
			c.draw_circle(at - Vector2(1, 1), maxf(1.0, float(part["radius"]) * 0.4), theme["shine"])
		"light": _draw_light(c, part, at, color, lit)
		"picture":
			c.draw_rect(Rect2(at - Vector2(12, 12), Vector2(24, 24)), Color(1, 1, 1, 0.35), false, 1.0)
			c.draw_line(at - Vector2(12, 12), at + Vector2(12, 12), Color(1, 1, 1, 0.35))


func _draw_sprite(c: CanvasItem, part: Dictionary, at: Vector2, sprite: String, lit: bool, flash: float, color: Color, tick: int) -> void:
	if part["type"] == "target" and part["drop"] and lit:
		c.draw_colored_polygon(PinballParts.target_outline(part), Color(OUTLINE, 0.6))
		return
	if lit and PinballParts.has_lamp(part["type"]):
		_glow(c, at, PinballParts.radius(part) + 8.0, color)
	# A lamp that is off is dimmer. A hit makes any sprite jump and light up.
	var tint := Color.WHITE if lit or not PinballParts.has_lamp(part["type"]) or part["type"] == "target" else Color(0.6, 0.6, 0.65)
	tint = tint.lerp(Color(1.8, 1.8, 1.8), flash)
	if not is_flat(part):
		sprites.draw(c, sprite, at + SHADOW_BY, 1.0, SHADOW, tick)
	sprites.draw(c, sprite, at - Vector2(0, roundf(flash * 2.0)), 1.0, tint, tick)


static func _glow(c: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	for i in 3:
		c.draw_circle(at, radius * (1.0 - i * 0.22), Color(color, 0.16))


func _draw_flipper(c: CanvasItem, part: Dictionary, at: Vector2, swing: float) -> void:
	var outline := PinballParts.flipper_outline(part)
	var angle := PinballParts.flipper_angle(part, swing)
	c.draw_set_transform(at + SHADOW_BY, angle)
	c.draw_colored_polygon(outline, SHADOW)
	c.draw_set_transform(at, angle)
	c.draw_colored_polygon(outline, Color("f2f4ff"))
	var rim := outline.duplicate()
	rim.append(outline[0])
	c.draw_polyline(rim, theme["trim"], 2.0)
	c.draw_circle(Vector2.ZERO, 2.5, OUTLINE)
	c.draw_set_transform(Vector2.ZERO)


func _draw_bumper(c: CanvasItem, part: Dictionary, at: Vector2, color: Color, flash: float) -> void:
	var r := float(part["radius"])
	c.draw_circle(at + SHADOW_BY * 1.5, r, SHADOW)
	if flash > 0.0:
		_glow(c, at, r + 14.0 * flash, color)
	c.draw_circle(at, r + 1.0, OUTLINE)
	c.draw_circle(at, r, Color("f2f4ff"))
	c.draw_circle(at, r - 3.0, color.darkened(0.35).lerp(Color.WHITE, flash * 0.5))
	var cap := at - Vector2(0, 1.0 - flash)
	c.draw_circle(cap, r * 0.62, color.lerp(Color.WHITE, flash * 0.8))
	c.draw_colored_polygon(star(cap, r * 0.42, r * 0.2), Color("f2f4ff"))


static func star(at: Vector2, outer: float, inner: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 10:
		out.append(at + Vector2.from_angle(-PI / 2.0 + TAU * i / 10.0) * (outer if i % 2 == 0 else inner))
	return out


func _draw_sling(c: CanvasItem, part: Dictionary, color: Color, flash: float) -> void:
	var p := PinballParts.sling_points(part)
	c.draw_set_transform(SHADOW_BY)
	c.draw_colored_polygon(p, SHADOW)
	c.draw_set_transform(Vector2.ZERO)
	c.draw_colored_polygon(p, color.darkened(0.45).lerp(color, flash))
	var rim := p.duplicate()
	rim.append(p[0])
	c.draw_polyline(rim, OUTLINE, 5.0)
	c.draw_polyline(rim, theme["wall"], 3.0)
	# The rubber on the kicking side bulges when it kicks.
	var middle := (p[0] + p[2]) / 2.0 + PinballParts.sling_out(part) * 5.0 * flash
	c.draw_polyline(PackedVector2Array([p[0], middle, p[2]]), color.lerp(Color.WHITE, flash), 3.0)
	for corner in p:
		c.draw_circle(corner, 3.0, theme["shine"])


func _draw_target(c: CanvasItem, part: Dictionary, color: Color, lit: bool, flash: float) -> void:
	var p := PinballParts.target_outline(part)
	if part["drop"] and lit:
		c.draw_colored_polygon(p, Color(OUTLINE, 0.6))
		return
	if lit:
		_glow(c, PinballParts.position(part), float(part["length"]) / 2.0 + 8.0, color)
	c.draw_set_transform(SHADOW_BY)
	c.draw_colored_polygon(p, SHADOW)
	c.draw_set_transform(Vector2.ZERO)
	c.draw_colored_polygon(p, (color if lit else color.darkened(0.2)).lerp(Color.WHITE, maxf(flash, 0.35 if lit else 0.0)))
	p.append(p[0])
	c.draw_polyline(p, OUTLINE, 1.0)
	if part["drop"]:
		c.draw_line(p[0].lerp(p[3], 0.5), p[1].lerp(p[2], 0.5), Color("f2f4ff"), 1.0)


func _draw_rollover(c: CanvasItem, at: Vector2, color: Color, lit: bool) -> void:
	if lit:
		_glow(c, at, 17.0, color)
	c.draw_circle(at, 7.0, OUTLINE)
	c.draw_circle(at, 6.0, color.lerp(Color.WHITE, 0.3) if lit else color.darkened(0.6))
	c.draw_rect(Rect2(at - Vector2(1, 5), Vector2(2, 10)), Color("f2f4ff") if lit else Color("9aa0b8"))


func _draw_hole(c: CanvasItem, part: Dictionary, at: Vector2, color: Color, flash: float) -> void:
	if flash > 0.0:
		_glow(c, at, 14.0 + 10.0 * flash, color)
	c.draw_circle(at, PinballParts.HOLE_RADIUS + 1.0, theme["wall"])
	c.draw_circle(at, PinballParts.HOLE_RADIUS - 1.0, Color("05060f"))
	c.draw_arc(at, PinballParts.HOLE_RADIUS + 3.0, 0, TAU, 24, color, 2.0)
	var out := Vector2.from_angle(deg_to_rad(part["angle"]))
	c.draw_colored_polygon(PackedVector2Array([at + out * 21.0, at + out * 15.0 + out.orthogonal() * 4.0, at + out * 15.0 - out.orthogonal() * 4.0]), color)


func _draw_light(c: CanvasItem, part: Dictionary, at: Vector2, color: Color, lit: bool) -> void:
	if lit:
		_glow(c, at, 16.0, color)
	var fill := color.lerp(Color.WHITE, 0.35) if lit else color.darkened(0.6)
	match part["shape"]:
		"round":
			c.draw_circle(at, 6.0, OUTLINE)
			c.draw_circle(at, 5.0, fill)
		"star":
			c.draw_colored_polygon(star(at, 10.0, 5.0), OUTLINE)
			c.draw_colored_polygon(star(at, 8.0, 4.0), fill)
		"arrow":
			c.draw_set_transform(at, deg_to_rad(part["angle"]))
			c.draw_colored_polygon(PackedVector2Array([Vector2(13, 0), Vector2(-9, -9), Vector2(-5, 0), Vector2(-9, 9)]), OUTLINE)
			c.draw_colored_polygon(PackedVector2Array([Vector2(10, 0), Vector2(-6, -6), Vector2(-3, 0), Vector2(-6, 6)]), fill)
			c.draw_set_transform(Vector2.ZERO)


func draw_ball(c: CanvasItem, at: Vector2) -> void:
	var r := PinballParts.BALL_RADIUS
	c.draw_circle(at, r, OUTLINE)
	c.draw_circle(at, r - 1.0, Color("7d86a3"))
	c.draw_circle(at + Vector2(-1, -1), r - 2.5, Color("b8c0d9"))
	c.draw_circle(at + Vector2(-2, -2), r - 5.0, Color("e6ebfa"))
	c.draw_rect(Rect2(at + Vector2(-4, -4), Vector2(2, 2)), Color.WHITE)


static func draw_ball_shadow(c: CanvasItem, at: Vector2) -> void:
	c.draw_circle(at + SHADOW_BY, PinballParts.BALL_RADIUS, SHADOW)


## The one-way gate at the end of the lane. It hangs on the arch and swings up
## while a ball passes ([param open]).
func draw_gate(c: CanvasItem, open := false) -> void:
	var hinge: Vector2 = PinballParts.GATE[1]
	var tip: Vector2 = PinballParts.GATE[0] + Vector2(3, -3)
	if open:
		tip = hinge + (tip - hinge).rotated(deg_to_rad(75))
	c.draw_line(hinge, tip, OUTLINE, 5.0)
	c.draw_line(hinge, tip, theme["trim"], 3.0)
	c.draw_circle(hinge, 3.0, theme["shine"])


## The plunger in its lane, pulled back by [param charge].
func draw_plunger(c: CanvasItem, charge: float) -> void:
	var top := PinballParts.PLUNGER_Y + charge * 14.0
	var x := PinballParts.LAUNCH.x
	c.draw_rect(Rect2(x - 2, top, 4, PinballParts.SIZE.y - top), theme["wall"])
	for y in range(int(top) + 6, int(PinballParts.SIZE.y), 5):
		c.draw_line(Vector2(x - 5, y), Vector2(x + 5, y + 2), theme["shine"])
	c.draw_rect(Rect2(x - 7, top - 2, 14, 5), theme["trim"])
