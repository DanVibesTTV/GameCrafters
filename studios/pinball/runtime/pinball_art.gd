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
const IDLE := {"lamp": PinballParts.Lamp.OFF, "flash": 0.0, "swing": 0.0}
## A blinking lamp is on this long and then off as long, in ticks (60 a second).
const BLINK := 14

var theme: Dictionary
var sprites: SpriteSet
var cabinet: PinballCabinet
## The shell's color, or the theme's.
var _shell_color: Color
## Shapes of ramps, by what they depend on.
var _ramp_shapes := {}


func _init(definition: Dictionary, assets: Dictionary = {}) -> void:
	theme = THEMES[definition["table"]["theme"]]
	sprites = SpriteSet.new(assets)
	set_table(definition["table"])


func set_table(table: Dictionary) -> void:
	cabinet = PinballCabinet.new(table)
	_shell_color = PinballParts.COLORS.get(table["shell"]["color"], theme["wall"])


func shell_color() -> Color:
	return _shell_color


# --- The table ------------------------------------------------------------------------

## The playfield with rays from the flippers, the drain and the launcher lane.
func draw_floor(c: CanvasItem) -> void:
	var size := PinballParts.SIZE
	c.draw_rect(Rect2(Vector2.ZERO, size), theme["floor"])
	var from := Vector2(cabinet.center_x, 470)
	for i in 16:
		var a := PI + PI * i / 16.0
		c.draw_colored_polygon(PackedVector2Array([from, from + Vector2.from_angle(a) * 700, from + Vector2.from_angle(a + PI / 32.0) * 700]), theme["rays"])
	for r in [118.0, 92.0]:
		c.draw_circle(from + Vector2(0, -210), r, theme["rays"] if r > 100.0 else theme["floor"])
	c.draw_arc(from + Vector2(0, -210), 105.0, 0, TAU, 48, Color(theme["trim"], 0.25), 2.0)
	c.draw_rect(Rect2(0, size.y - 14, size.x, 14), Color(OUTLINE, 0.7))
	_draw_lane(c)
	# Everything outside the shell.
	var all := PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)])
	for outside in Geometry2D.clip_polygons(all, cabinet.shell):
		if not Geometry2D.is_polygon_clockwise(outside) and not Geometry2D.triangulate_polygon(outside).is_empty():
			c.draw_colored_polygon(outside, OUTLINE)


func _draw_lane(c: CanvasItem) -> void:
	var outer := cabinet.outer_x - cabinet.inward * (PinballCabinet.NEAR if cabinet.shell_is_wall else 0.0)
	var bottom := minf(cabinet.lane_bottom, PinballParts.SIZE.y)
	c.draw_rect(Rect2(minf(cabinet.inner_x, outer), cabinet.lane_top, absf(outer - cabinet.inner_x), bottom - cabinet.lane_top), theme["deep"])
	for y in range(int(cabinet.lane_top) + 35, int(cabinet.launch.y) - 20, 24):
		var tip := Vector2(cabinet.launch.x, y)
		c.draw_polyline(PackedVector2Array([tip + Vector2(-4, 4), tip, tip + Vector2(4, 4)]), Color(theme["trim"], 0.4), 2.0)


## The shell again, over the edges of upper floors.
func draw_shell(c: CanvasItem) -> void:
	_draw_wall(c, cabinet.shell, _shell_color)


func draw_cabinet(c: CanvasItem) -> void:
	for line in cabinet.walls():
		_draw_wall(c, line, _shell_color)


## An upper floor: see-through, cut off at the shell, with its rails.
## Without [param solid] only the plate, for the 3D view.
func draw_upper_floor(c: CanvasItem, part: Dictionary, solid := true) -> void:
	var color: Color = PinballParts.COLORS[part["color"]]
	var alpha := 1.0 - float(part["clear"]) / 100.0
	var pieces := Geometry2D.intersect_polygons(PinballParts.floor_outline(part), cabinet.shell)
	for piece in pieces:
		if Geometry2D.triangulate_polygon(piece).is_empty():
			continue
		if solid:
			c.draw_set_transform(SHADOW_BY * 2.0)
			c.draw_colored_polygon(piece, Color(SHADOW, SHADOW.a * alpha))
			c.draw_set_transform(Vector2.ZERO)
		c.draw_colored_polygon(piece, Color(theme["rays"].lerp(color, 0.22), alpha))
		var rim := piece.duplicate()
		rim.append(piece[0])
		c.draw_polyline(rim, Color(color.lerp(Color.WHITE, 0.3), 0.8), 2.0)
	if not solid:
		return
	for rail in PinballParts.floor_rails(part):
		for seen in Geometry2D.intersect_polyline_with_polygon(rail, cabinet.shell):
			_draw_wall(c, seen, color)


func _draw_wall(c: CanvasItem, line: PackedVector2Array, color: Color) -> void:
	c.draw_set_transform(SHADOW_BY)
	_thick(c, line, PinballParts.WALL, SHADOW)
	c.draw_set_transform(Vector2.ZERO)
	_thick(c, line, PinballParts.WALL + 2.0, OUTLINE)
	_thick(c, line, PinballParts.WALL, color)
	c.draw_set_transform(Vector2(-0.5, -1))
	c.draw_polyline(line, theme["shine"] if color == theme["wall"] else color.lerp(Color.WHITE, 0.65), 1.0)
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
	return part["type"] in ["wall", "post", "picture", "ramp", "floor"]


## True for parts painted on the table, under the walls and the ball.
static func is_flat(part: Dictionary) -> bool:
	return part["type"] in ["rollover", "hole", "layer_hole", "magnet", "light", "text", "picture"]


## [param state]: "lamp" (PinballParts.Lamp), "flash" (1 right after a hit, fading
## to 0) and "swing" (flippers), "angle" for a part that has turned,
## "open" for a one-way wall that a ball passes, "color" for a part that a rule
## recolored, "exit" (a color) for a hole that leads to another, "on" and "pull"
## for magnets, "turned" (half turns) for spinners, and "text" for a text with its values. [param tick]: 60 a second, for animated sprites.
func draw_part(c: CanvasItem, part: Dictionary, state: Dictionary = IDLE, tick: int = 0) -> void:
	var at := PinballParts.position(part)
	var lamp: int = state["lamp"]
	var lit := shines(lamp, tick)
	var angle := float(state.get("angle", part.get("angle", 0)))
	if part["type"] == "target" and part["drop"] and lamp == PinballParts.Lamp.LIT:
		c.draw_colored_polygon(PinballParts.target_outline(part), Color(OUTLINE, 0.6))
		return
	var flash: float = state["flash"]
	var color: Color = PinballParts.COLORS.get(state.get("color", part.get("color", "white")), Color.WHITE)
	var sprite: String = part.get("sprite", "")
	if sprites.has(sprite):
		var paint := Color.WHITE.lerp(color, 0.6) if state.has("color") else Color.WHITE
		_draw_sprite(c, part, at, lamp, lit, flash, color, tick, PinballParts.image_angle(part, angle), paint)
		return
	match part["type"]:
		"wall": _draw_wall(c, PinballParts.wall_line(part), theme["wall"])
		"ramp": _draw_ramp(c, part, color, flash)
		"flipper": _draw_flipper(c, part, at, state["swing"])
		"bumper": _draw_bumper(c, part, at, color, flash)
		"sling": _draw_sling(c, part, color, flash)
		"target": _draw_target(c, part, color, lit, flash)
		"one_way": _draw_one_way(c, part, at, color, state.get("open", false))
		"text": _draw_text(c, part, at, color, state.get("text", PinballText.sample(part["text"])))
		"rollover": _draw_rollover(c, at, color, lit)
		"hole": _draw_hole(c, part, at, color, flash, angle, state.get("exit", ""))
		"spinner": _draw_spinner(c, part, color, state.get("turned", 0.0))
		"magnet": _draw_magnet(c, part, at, color, state.get("on", part["on"]), state.get("pull", part["pull"]), tick)
		"floor": draw_upper_floor(c, part)
		"layer_hole": _draw_layer_hole(c, at, color, flash)
		"post":
			c.draw_circle(at + SHADOW_BY, part["radius"], SHADOW)
			c.draw_circle(at, float(part["radius"]) + 1.0, OUTLINE)
			c.draw_circle(at, part["radius"], theme["trim"])
			c.draw_circle(at - Vector2(1, 1), maxf(1.0, float(part["radius"]) * 0.4), theme["shine"])
		"light": _draw_light(c, part, at, color, lit, angle)
		"picture":
			c.draw_set_transform(at, deg_to_rad(angle))
			c.draw_rect(Rect2(-12, -12, 24, 24), Color(1, 1, 1, 0.35), false, 1.0)
			c.draw_line(Vector2(-12, -12), Vector2(12, 12), Color(1, 1, 1, 0.35))
			c.draw_set_transform(Vector2.ZERO)


## True while a lamp shines, which a blinking one does half of the time.
static func shines(lamp: int, tick: int) -> bool:
	return lamp == PinballParts.Lamp.LIT or lamp == PinballParts.Lamp.BLINKING and tick % (BLINK * 2) < BLINK


## What a standing part leaves on the floor around it in the 3D view: its shadow, and its light.
func draw_under(c: CanvasItem, part: Dictionary, state: Dictionary, tick: int) -> void:
	var at := PinballParts.position(part)
	var color: Color = PinballParts.COLORS.get(state.get("color", part.get("color", "white")), Color.WHITE)
	var by := SHADOW_BY * 1.6
	var outline := PackedVector2Array()
	match part["type"]:
		"bumper", "post":
			c.draw_circle(at + by, part["radius"], SHADOW)
			if part["type"] == "bumper" and state["flash"] > 0.0:
				_glow(c, at, float(part["radius"]) + 18.0 * state["flash"], color)
		"wall": c.draw_polyline(Transform2D(0.0, by) * PinballParts.wall_line(part), SHADOW, PinballParts.WALL)
		"ramp": c.draw_polyline(Transform2D(0.0, by * 2.5) * PinballParts.wall_line(part), Color(0, 0, 0, 0.2), float(part["width"]))
		"spinner": c.draw_polyline(Transform2D(0.0, by) * PinballParts.spinner_line(part), SHADOW, 3.0)
		"sling": outline = PinballParts.sling_points(part)
		"flipper": outline = Transform2D(PinballParts.flipper_angle(part, state["swing"]), at) * PinballParts.flipper_outline(part)
		"target":
			if part["drop"] and state["lamp"] == PinballParts.Lamp.LIT:
				draw_part(c, part, state, tick)
				return
			if shines(state["lamp"], tick):
				_glow(c, at, float(part["length"]) / 2.0 + 12.0, color)
			outline = PinballParts.target_outline(part)
	if not outline.is_empty():
		c.draw_colored_polygon(Transform2D(0.0, by) * outline, SHADOW)


## The shadow of an upper floor on the table below.
func draw_floor_shadow(c: CanvasItem, part: Dictionary) -> void:
	for piece in Geometry2D.intersect_polygons(Transform2D(0.0, SHADOW_BY * 4.0) * PinballParts.floor_outline(part), cabinet.shell):
		if not Geometry2D.triangulate_polygon(piece).is_empty():
			c.draw_colored_polygon(piece, Color(SHADOW, SHADOW.a * (1.0 - float(part["clear"]) / 100.0)))


## The image for what a lamp does now: [sprite id, true if it shows the state by itself].
## [param on]: a blinking lamp is in its bright half.
func _lamp_image(part: Dictionary, lamp: int, on: bool) -> Array:
	var blinking: String = part.get("sprite_blinking", "")
	if lamp == PinballParts.Lamp.BLINKING and sprites.has(blinking):
		# An image with several frames blinks by itself. A still one takes turns with "off".
		return [blinking if on or sprites.frame_count(blinking) > 1 else part["sprite"], true]
	if sprites.has(part.get("sprite_lit", "")):
		return [part["sprite_lit"] if on else part["sprite"], true]
	return [part["sprite"], false]


func _draw_sprite(c: CanvasItem, part: Dictionary, at: Vector2, lamp: int, lit: bool, flash: float, color: Color, tick: int, angle: float, paint: Color) -> void:
	var look := sprite_look(part, lamp, lit, flash, paint)
	var sprite: String = look[0]
	if look[2]:
		_glow(c, at, PinballParts.radius(part) + 8.0, color)
	if not is_flat(part):
		_draw_turned(c, sprite, at + SHADOW_BY, SHADOW, tick, angle)
	_draw_turned(c, sprite, at - Vector2(0, roundf(flash * 2.0)), look[1], tick, angle)


## What a part with a sprite shows now: [sprite id, tint, true if it glows].
func sprite_look(part: Dictionary, lamp: int, lit: bool, flash: float, paint: Color) -> Array:
	var has_lamp := PinballParts.has_lamp(part["type"])
	var look := _lamp_image(part, lamp, lit) if has_lamp else [part["sprite"], true]
	# Without an image of its own for "lit", a lamp that is off is dimmer.
	# A hit makes any sprite jump and light up.
	var tint := Color.WHITE if lit or look[1] or part["type"] == "target" else Color(0.6, 0.6, 0.65)
	return [look[0], (tint * paint).lerp(Color(1.8, 1.8, 1.8), flash), lit and has_lamp and not look[1]]


func _draw_turned(c: CanvasItem, sprite: String, at: Vector2, tint: Color, tick: int, angle: float) -> void:
	if is_zero_approx(angle):
		sprites.draw(c, sprite, at, 1.0, tint, tick)
		return
	c.draw_set_transform(at, deg_to_rad(angle))
	sprites.draw(c, sprite, Vector2.ZERO, 1.0, tint, tick)
	c.draw_set_transform(Vector2.ZERO)


static func _glow(c: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	for i in 3:
		c.draw_circle(at, radius * (1.0 - i * 0.22), Color(color, 0.16))


## A see-through ramp between two rails, with arrows where it climbs.
func _draw_ramp(c: CanvasItem, part: Dictionary, color: Color, flash: float) -> void:
	var key := str([part["points"], part["curve"], part["width"]])
	if not _ramp_shapes.has(key):
		var made := RampPath.new(part)
		_ramp_shapes[key] = [made, made.rails(), made.foot()]
	var path: RampPath = _ramp_shapes[key][0]
	if path.line.size() < 2:
		return
	var width := path.half * 2.0
	c.draw_set_transform(SHADOW_BY * 2.0)
	c.draw_polyline(path.line, Color(0, 0, 0, 0.2), width)
	c.draw_set_transform(Vector2.ZERO)
	c.draw_colored_polygon(_ramp_shapes[key][2], Color(color.darkened(0.55), 0.55))
	c.draw_polyline(path.line, Color(color, 0.2 + 0.3 * flash), width)
	var s := 8.0
	while s < path.climb_length:
		_draw_chevron(c, path, s, 6.0, Color(color.lerp(Color.WHITE, 0.5), 0.9))
		s += 12.0
	s = path.climb_length + 40.0
	while s < path.length:
		_draw_chevron(c, path, s, 4.0, Color(color.lerp(Color.WHITE, 0.4), 0.5))
		s += 48.0
	for rail in _ramp_shapes[key][1]:
		c.draw_polyline(rail, OUTLINE, 5.0)
		c.draw_polyline(rail, color.lerp(Color.WHITE, flash), 3.0)
	for rail in _ramp_shapes[key][1]:
		c.draw_set_transform(Vector2(-0.5, -1))
		c.draw_polyline(rail, color.lerp(Color.WHITE, 0.6), 1.0)
		c.draw_set_transform(Vector2.ZERO)


static func _draw_chevron(c: CanvasItem, path: RampPath, progress: float, reach: float, color: Color) -> void:
	var along := path.direction(progress)
	var tip := path.point(progress) + along * reach * 0.5
	var side := along.orthogonal() * reach
	c.draw_polyline(PackedVector2Array([tip - along * reach + side, tip, tip - along * reach - side]), color, 2.0)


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


## A thin wall with an arrow through it. It fades while a ball passes.
func _draw_one_way(c: CanvasItem, part: Dictionary, at: Vector2, color: Color, open: bool) -> void:
	var line := PinballParts.one_way_line(part)
	var out := Vector2.from_angle(deg_to_rad(part["angle"]))
	var side := out.orthogonal()
	if not open:
		c.draw_line(line[0] + SHADOW_BY, line[1] + SHADOW_BY, SHADOW, PinballParts.WALL)
		c.draw_line(line[0], line[1], OUTLINE, PinballParts.WALL + 2.0)
	c.draw_line(line[0], line[1], Color(color, 0.4 if open else 1.0), PinballParts.WALL - 1.0)
	for end in line:
		c.draw_circle(end, 3.5, OUTLINE)
		c.draw_circle(end, 2.5, theme["shine"])
	c.draw_line(at - out * 10.0, at + out * 8.0, OUTLINE, 5.0)
	c.draw_colored_polygon(PackedVector2Array([at + out * 16.0, at + out * 5.0 + side * 8.0, at + out * 5.0 - side * 8.0]), OUTLINE)
	c.draw_line(at - out * 9.0, at + out * 7.0, theme["shine"], 2.0)
	c.draw_colored_polygon(PackedVector2Array([at + out * 13.5, at + out * 6.5 + side * 5.0, at + out * 6.5 - side * 5.0]), theme["shine"])


static func _draw_text(c: CanvasItem, part: Dictionary, at: Vector2, color: Color, text: String) -> void:
	if text == "":
		return
	var font_size: int = PinballParts.TEXT_SIZES[part["size"]]
	var from := (PinballText.size(text, font_size) * Vector2(-0.5, 0.45)).round()
	c.draw_set_transform(at, deg_to_rad(part["angle"]))
	c.draw_string_outline(PinballText.FONT, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, OUTLINE)
	c.draw_string(PinballText.FONT, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	c.draw_set_transform(Vector2.ZERO)


func _draw_rollover(c: CanvasItem, at: Vector2, color: Color, lit: bool) -> void:
	if lit:
		_glow(c, at, 17.0, color)
	c.draw_circle(at, 7.0, OUTLINE)
	c.draw_circle(at, 6.0, color.lerp(Color.WHITE, 0.3) if lit else color.darkened(0.6))
	c.draw_rect(Rect2(at - Vector2(1, 5), Vector2(2, 10)), Color("f2f4ff") if lit else Color("9aa0b8"))


func _draw_hole(c: CanvasItem, part: Dictionary, at: Vector2, color: Color, flash: float, angle: float, exit: String) -> void:
	if flash > 0.0:
		_glow(c, at, 14.0 + 10.0 * flash, color)
	c.draw_circle(at, PinballParts.HOLE_RADIUS + 1.0, theme["wall"])
	c.draw_circle(at, PinballParts.HOLE_RADIUS - 1.0, Color("05060f"))
	c.draw_arc(at, PinballParts.HOLE_RADIUS + 3.0, 0, TAU, 24, color, 2.0)
	if exit != "":
		# Arms of a whirl, in the color of the hole it leads to.
		for i in 3:
			var arm := PackedVector2Array()
			for k in 6:
				arm.append(at + Vector2.from_angle(TAU * i / 3.0 + k * 0.5) * (1.5 + k * 1.3))
			c.draw_polyline(arm, PinballParts.COLORS[exit], 2.0)
	if part["aim"] == "random":
		var spread := deg_to_rad(part["spread"])
		c.draw_arc(at, 18.0, deg_to_rad(angle) - spread, deg_to_rad(angle) + spread, 24, Color(color, 0.6), 2.0)
	var out := Vector2.from_angle(deg_to_rad(angle))
	c.draw_colored_polygon(PackedVector2Array([at + out * 21.0, at + out * 15.0 + out.orthogonal() * 4.0, at + out * 15.0 - out.orthogonal() * 4.0]), color)


## A plate that turns around its wire. From above it is thin while it hangs.
func _draw_spinner(c: CanvasItem, part: Dictionary, color: Color, turned: float) -> void:
	var line := PinballParts.spinner_line(part)
	var along := (line[1] - line[0]).normalized()
	var across := along.orthogonal() * (1.5 + 5.0 * absf(sin(turned * PI)))
	var from := line[0] + along * 3.0
	var to := line[1] - along * 3.0
	var plate := PackedVector2Array([from - across, to - across, to + across, from + across])
	c.draw_set_transform(SHADOW_BY)
	c.draw_colored_polygon(plate, SHADOW)
	c.draw_set_transform(Vector2.ZERO)
	c.draw_colored_polygon(plate, color if posmod(floori(turned), 2) == 0 else color.lerp(Color.WHITE, 0.6))
	plate.append(plate[0])
	c.draw_polyline(plate, OUTLINE, 1.0)
	c.draw_line(line[0], line[1], theme["shine"], 1.0)
	for end in line:
		c.draw_circle(end, 3.5, OUTLINE)
		c.draw_circle(end, 2.5, theme["wall"])


## A coil under the table and how far it reaches. Rings run inward while it
## pulls, and outward while it pushes.
func _draw_magnet(c: CanvasItem, part: Dictionary, at: Vector2, color: Color, on: bool, pull: float, tick: int) -> void:
	var reach := float(part["reach"])
	c.draw_arc(at, reach, 0, TAU, 40, Color(color, 0.35 if on else 0.15), 1.0)
	if on and pull != 0.0:
		_glow(c, at, 22.0, color)
		for i in 2:
			var way := fposmod(tick / 50.0 + i * 0.5, 1.0)
			var far := 1.0 - way if pull > 0.0 else way
			c.draw_arc(at, lerpf(PinballParts.MAGNET_RADIUS, reach, far), 0, TAU, 40, Color(color, 0.45 * (1.0 - far)), 2.0)
	var fill := color if on else color.darkened(0.6)
	c.draw_circle(at, PinballParts.MAGNET_RADIUS, OUTLINE)
	c.draw_circle(at, PinballParts.MAGNET_RADIUS - 1.0, theme["wall"].darkened(0.3))
	c.draw_circle(at, PinballParts.MAGNET_RADIUS - 3.0, fill)
	c.draw_arc(at, 5.0, 0, TAU, 16, OUTLINE, 1.0)
	c.draw_circle(at, 2.5, Color.WHITE if on else Color("9aa0b8"))


## Looks down on the table below, with an arrow that says where the ball goes.
func _draw_layer_hole(c: CanvasItem, at: Vector2, color: Color, flash: float) -> void:
	if flash > 0.0:
		_glow(c, at, 14.0 + 10.0 * flash, color)
	var r := PinballParts.LAYER_HOLE_RADIUS
	c.draw_circle(at, r + 1.0, OUTLINE)
	c.draw_circle(at, r, color)
	c.draw_circle(at, r - 2.0, theme["deep"].darkened(0.4))
	c.draw_circle(at + Vector2(1, 2), r - 4.0, theme["floor"])
	for y in [-3.0, 2.0]:
		c.draw_polyline(PackedVector2Array([at + Vector2(-4, y - 2), at + Vector2(0, y + 2), at + Vector2(4, y - 2)]), color, 2.0)


func _draw_light(c: CanvasItem, part: Dictionary, at: Vector2, color: Color, lit: bool, angle: float) -> void:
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
			c.draw_set_transform(at, deg_to_rad(angle))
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
	var hinge := cabinet.gate[1]
	var tip := cabinet.gate[0].move_toward(hinge, 4.0)
	if open:
		tip = hinge + (tip - hinge).rotated(deg_to_rad(-75.0 * cabinet.inward))
	c.draw_line(hinge, tip, OUTLINE, 5.0)
	c.draw_line(hinge, tip, theme["trim"], 3.0)
	c.draw_circle(hinge, 3.0, theme["shine"])


## The plunger in its lane, pulled back by [param charge].
func draw_plunger(c: CanvasItem, charge: float) -> void:
	var top := cabinet.plunger_y + charge * 14.0
	var x := cabinet.launch.x
	var bottom := minf(cabinet.lane_bottom, PinballParts.SIZE.y)
	c.draw_rect(Rect2(x - 2, top, 4, bottom - top), theme["wall"])
	for y in range(int(top) + 6, int(bottom), 5):
		c.draw_line(Vector2(x - 5, y), Vector2(x + 5, y + 2), theme["shine"])
	c.draw_rect(Rect2(x - 7, top - 2, 14, 5), theme["trim"])
