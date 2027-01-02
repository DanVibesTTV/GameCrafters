class_name SpriteMakerTest
extends Node
## Renders a [CharacterTest] figure in 3D and turns the picture into a pixel
## sprite: a few flat shades per color, a dark outline, dark lines where one
## limb covers another, and a face that is drawn on afterwards.

## The shader's numbers start here (see figure.gdshader).
const ZERO := 64
## 3D pixels per sprite pixel and direction. The most common one wins.
const FINE := 3
## Where the feet are on a 64 x 64 sprite, like in [FighterTemplate].
const FEET := Vector2(28, 60)
const DISTANCE := 100.0

var _view := SubViewport.new()
var _camera := Camera3D.new()
var _root := Node3D.new()
var _pieces: Array[MeshInstance3D] = []
var _mesh := _ball_mesh()
var _shader := preload("res://experiments/character_builder/figure.gdshader")
var _busy := false


func _ready() -> void:
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_DISABLED
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.near = 1.0
	_camera.far = 250.0
	_view.add_child(_camera)
	_view.add_child(_root)


## A ball in two halves that the shader pulls apart into a rounded bar.
static func _ball_mesh() -> ArrayMesh:
	const AROUND := 20
	const UP := 6
	var points := PackedVector3Array()
	var ends := PackedVector2Array()
	var index := PackedInt32Array()
	for ring in UP * 2 + 2:
		var upper := ring > UP
		var a := -PI / 2 + PI / 2 * (float(ring) / UP if not upper else 1.0 + float(ring - UP - 1) / UP)
		for i in AROUND:
			var b := TAU * i / AROUND
			points.append(Vector3(cos(a) * cos(b), sin(a), cos(a) * sin(b)))
			ends.append(Vector2(1.0 if upper else 0.0, 0.0))
			if ring > 0:
				var n := ring * AROUND + i
				var m := ring * AROUND + (i + 1) % AROUND
				index.append_array([n - AROUND, m - AROUND, n, m - AROUND, m, n])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV2] = ends
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3.ONE * -60, Vector3.ONE * 120)
	return mesh


func _build(figure: Dictionary, close: bool) -> void:
	var parts: Array = figure["parts"]
	var head: Transform3D = figure["head"]
	while _pieces.size() < parts.size():
		var piece := MeshInstance3D.new()
		piece.mesh = _mesh
		var material := ShaderMaterial.new()
		material.shader = _shader
		piece.material_override = material
		_root.add_child(piece)
		_pieces.append(piece)
	var to_head := Projection(head.affine_inverse())
	var to_torso := Projection((figure["torso"] as Transform3D).affine_inverse())
	for i in _pieces.size():
		var piece := _pieces[i]
		piece.visible = i < parts.size()
		if not piece.visible:
			continue
		var p: Dictionary = parts[i]
		var axes := CharacterFraming.axes(p)
		piece.transform = Transform3D(axes, p["a"])
		var m: ShaderMaterial = piece.material_override
		m.set_shader_parameter("ra", p["ra"])
		m.set_shader_parameter("rb", p["rb"])
		m.set_shader_parameter("len", (p["b"] - p["a"]).dot(axes.y))
		m.set_shader_parameter("squash", p["squash"])
		m.set_shader_parameter("squash_end", p.get("squash_end", p["squash"]))
		m.set_shader_parameter("flat_ends", p.get("flat", Vector2.ZERO))
		m.set_shader_parameter("open_front", p.get("open", Vector2(-1, -1)))
		m.set_shader_parameter("to_torso", to_torso)
		m.set_shader_parameter("mat", float(p["mat"]))
		m.set_shader_parameter("part", float(p["group"]))
		m.set_shader_parameter("far", 1.0 if p["far"] else 0.0)
		var look := _shades_of(p["mat"])
		var soft: float = look.get("soft", 0.0) if close and p["group"] == CharacterTest.Group.HEAD else 0.0
		m.set_shader_parameter("low", look["low"] - soft)
		m.set_shader_parameter("high", look["high"] + soft * 0.5)
		var streaks: Array = look.get("streaks", [0, 0, 0]) if close else [0, 0, 0]
		m.set_shader_parameter("streaks", Vector3(streaks[0], streaks[1], streaks[2]))
		m.set_shader_parameter("to_head", to_head)
		m.set_shader_parameter("from_head", Projection(head))
		m.set_shader_parameter("rim", p.get("rim", 1000.0))


## How one kind of surface is shaded, from looks.json.
static func _shades_of(mat: CharacterTest.Mat) -> Dictionary:
	var all: Dictionary = CharacterLooks.data()["shades"]
	return all.get(CharacterTest.Mat.keys()[mat].to_lower(), all["default"])


## One frame of a pose. [param yaw]: 0 is seen from the side, 90 from the front.
## Everything fits: big characters get smaller in all frames, and a frame that
## reaches over the edge is moved.
func make(c: Dictionary, pose: String, frame := 0.0, drawn_face := true, yaw := 26.0, pitch := 6.0, size := 64, feet := FEET) -> Image:
	var figure := CharacterTest.figure(c, pose, frame, not drawn_face)
	var at := feet / 64.0 * size
	var scale := CharacterFraming.fighter_scale(c, yaw, pitch, size, at) if feet == FEET else 1.0
	var room := CharacterFraming.bounds(figure["parts"], CharacterFraming.camera(yaw, pitch))
	at += CharacterFraming.nudge(Rect2(room.position * scale, room.size * scale), Vector2(size, size), at)
	return await _shoot(c, figure, Vector2i(size, size), scale, Vector3.ZERO, at, yaw, pitch, drawn_face)


## The head and shoulders, for story texts. All of [param size] pixels wide.
func portrait(c: Dictionary, drawn_face := true, size := 64, yaw := 60.0) -> Image:
	var figure := CharacterTest.figure(c, "stand", 0, not drawn_face)
	var head: Transform3D = figure["head"]
	var frame := CharacterFraming.portrait(figure, head.basis.x.length(), size, yaw, 4.0)
	return await _shoot(c, figure, Vector2i(size, size), frame[0], head.origin, frame[1], yaw, 4.0, drawn_face)


## The figure from the front and up close, like a guest across the counter.
## [param high]: how much of it is seen, in units. 50 is all of nearly everyone.
func close_up(c: Dictionary, size: Vector2i, yaw := 72.0, high := 34.0) -> Image:
	var figure := CharacterTest.figure(c, "stand", 0)
	var head: Transform3D = figure["head"]
	var room := CharacterFraming.bounds(figure["parts"], CharacterFraming.camera(yaw, 2.0))
	var edge := CharacterFraming.EDGE
	var scale := size.y / high
	var whole := high > 40.0
	if whole:
		scale = minf(scale, (size.y - edge * 2.0) / room.size.y)
	# Tall hair and hats push the figure down, long legs push it up.
	var eyes := head.origin.y * cos(deg_to_rad(2.0))
	var middle := Vector2(0.5 * size.x, clampf(edge - (room.position.y + eyes) * scale, (10.0 if whole else 9.0) * scale, 15.0 * scale))
	if whole:
		middle.y = minf(middle.y, size.y - edge - (room.end.y + eyes) * scale)
	middle = middle.round()
	return await _shoot(c, figure, size, scale, head.origin, middle, yaw, 2.0, true)


func _shoot(c: Dictionary, figure: Dictionary, size: Vector2i, scale: float, target: Vector3, target_px: Vector2, yaw: float, pitch: float, drawn_face: bool) -> Image:
	while _busy:
		await get_tree().process_frame
	_busy = true
	_build(figure, scale > 1.5)
	_view.size = size * FINE
	_camera.size = size.y / scale
	var basis := CharacterFraming.camera(yaw, pitch)
	var middle := Vector2(size) / 2.0 - target_px
	_camera.transform = Transform3D(basis, target + basis.x * middle.x / scale - basis.y * middle.y / scale + basis.z * DISTANCE)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var raw := _view.get_texture().get_image()
	var to_px := func(at: Vector3) -> Vector2:
		var v: Vector3 = _camera.transform.affine_inverse() * at
		return Vector2(v.x, -v.y) * scale + Vector2(size) / 2.0
	var img := _to_pixels(c, raw, size, scale, figure, to_px, basis.z, drawn_face)
	_busy = false
	return img


# --- From 3D to pixels ----------------------------------------------------------------

## [dark, middle, light] of a color, as looks.json says for this surface.
static func ramp(color: Color, look: Dictionary) -> Array[Color]:
	var dark: Array = look["dark"]
	var light: Array = look["light"]
	return [color.darkened(dark[0]).lerp(Color(dark[1]), dark[2]), color, color.lightened(light[0]).lerp(Color(light[1]), light[2])]


static func _to_pixels(c: Dictionary, raw: Image, size: Vector2i, scale: float, figure: Dictionary, to_px: Callable, to_camera: Vector3, drawn_face: bool) -> Image:
	raw.convert(Image.FORMAT_RGBA8)
	var data := raw.get_data()
	var used := raw.get_used_rect()
	var stride := size.x * FINE * 4
	var kinds := PackedInt32Array()  # material * 2 + far
	var groups := PackedInt32Array()
	var shades := PackedInt32Array()
	var depths := PackedInt32Array()
	for a in [kinds, groups, shades, depths]:
		a.resize(size.x * size.y)
	for y in range(used.position.y / FINE, mini(size.y, used.end.y / FINE + 1)):
		for x in range(used.position.x / FINE, mini(size.x, used.end.x / FINE + 1)):
			var votes := {}
			var covered := 0
			for sy in FINE:
				var o := (y * FINE + sy) * stride + x * FINE * 4
				for sx in FINE:
					if data[o + 3] > 127:
						covered += 1
						var key := ((data[o] - ZERO) / 8) * 32 + (data[o + 1] - ZERO) / 12
						var v: Vector3i = votes.get(key, Vector3i.ZERO)
						votes[key] = v + Vector3i(1, ((data[o + 1] - ZERO) % 12) / 4, data[o + 2])
					o += 4
			if covered * 2 <= FINE * FINE - 1:
				continue
			var best := -1
			for key in votes:
				if best < 0 or votes[key].x > votes[best].x:
					best = key
			var won: Vector3i = votes[best]
			var i := y * size.x + x
			kinds[i] = best / 32
			groups[i] = best % 32
			shades[i] = roundi(float(won.y) / won.x)
			depths[i] = won.z / won.x
	var colors := {}
	var by_mat := {CharacterTest.Mat.SKIN: c["skin"], CharacterTest.Mat.HAIR: c["hair"], CharacterTest.Mat.TOP: c["top"], CharacterTest.Mat.TRIM: c["trim"],
		CharacterTest.Mat.PANTS: c["pants"], CharacterTest.Mat.SHOES: c["shoes"], CharacterTest.Mat.EYE: FighterArt.OUTLINE.to_html(false), CharacterTest.Mat.WHITE: "ffffff",
		CharacterTest.Mat.LIP: Color(c["skin"]).darkened(0.45).to_html(false), CharacterTest.Mat.HAT: c["hat"], CharacterTest.Mat.METAL: "c3cbdc"}
	# The far arm and leg are darker from the side, less so from the front.
	var far: Array = CharacterLooks.data()["shades"]["far"]
	var darker: float = lerpf(far[0], far[1], absf(to_camera.x))
	for m in by_mat:
		var look := _shades_of(m)
		colors[m * 2] = ramp(Color(by_mat[m]), look)
		colors[m * 2 + 1] = ramp(Color(by_mat[m]).darkened(darker), look)
	var img := SpriteFormat.new_image(size.x, size.y)
	var line_depth := 3 if scale < 1.5 else 2
	for y in size.y:
		for x in size.x:
			var i := y * size.x + x
			if kinds[i] == 0:
				continue
			var color: Color = colors[kinds[i]][shades[i]]
			for n: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var at := Vector2i(x, y) + n
				if at.x < 0 or at.y < 0 or at.x >= size.x or at.y >= size.y:
					continue
				var j := at.y * size.x + at.x
				# The line falls on what is behind.
				if kinds[j] != 0 and groups[j] != groups[i] and groups[j] != CharacterTest.Group.FACE and depths[i] - depths[j] >= line_depth:
					color = colors[kinds[i]][0].darkened(0.4)
					break
				# A pocket of the same color gets a thin edge.
				if groups[i] == CharacterTest.Group.CLOTH and groups[j] != groups[i] and kinds[j] == kinds[i]:
					color = colors[kinds[i]][0].darkened(0.1)
			img.set_pixel(x, y, color)
	if drawn_face:
		_draw_face(c, img, groups, scale, figure, to_px, to_camera)
	_outline(img)
	return img


## Eyes, brows, glasses and mouth as pixels, where the 3D head says they belong.
static func _draw_face(c: Dictionary, img: Image, groups: PackedInt32Array, scale: float, figure: Dictionary, to_px: Callable, to_camera: Vector3) -> void:
	var head: Transform3D = figure["head"]
	var f: Dictionary = figure["face"]
	var width := img.get_width()
	var is_face := func(x: int, y: int) -> bool:
		return x >= 0 and y >= 0 and x < width and y < img.get_height() and groups[y * width + x] == CharacterTest.Group.HEAD
	var dot := func(x: int, y: int, color: Color) -> void:
		if is_face.call(x, y):
			img.set_pixel(x, y, color)
	var near: float = head.basis.x.normalized().dot(to_camera)
	if near < -0.3:
		return
	if head.basis.x.length() * scale < 9.0:
		_draw_small_face(c, dot, is_face, f, head, to_px, to_camera, near)
		return
	var paint := _paint(c)
	var looks := CharacterLooks.data()
	var expression := CharacterLooks.item("expression", c["expression"])
	var zoom := head.basis.x.length() * scale / CharacterFraming.PORTRAIT_HEAD
	# One rounded point for the whole face, so that its parts do not shift against each other.
	var root: Vector2 = to_px.call(head * Vector3(0.9, 0, 0))
	var place := func(at: Vector3) -> Vector2: return root.round() + ((to_px.call(head * at) as Vector2) - root).round()
	var right := signf(head.basis.x.dot(to_camera.cross(Vector3.UP)) * -1.0)
	for s in [1.0, -1.0]:
		var local: Vector3 = f["eye"] * Vector3(1, 1, s)
		var facing: float = (head.basis * local.normalized()).normalized().dot(to_camera)
		if facing < 0.22:
			continue
		var view := "full" if facing > 0.8 else ("narrow" if facing > 0.5 else "side")
		var size := _size_of(f["eye_size"] * zoom)
		var outer_left: bool = head.basis.z.dot(to_camera.cross(Vector3.UP)) * s > 0.0
		var at: Vector2 = place.call(local.normalized() * 0.97)
		if view == "side":
			at.x -= right * float(looks["face"]["side_inset"])
		var eye := _lidded(CharacterLooks.grid(CharacterLooks.item("eye_shape", c["eye_shape"]), view, size), int(expression.get("lid", 0)), int(expression.get("low", 0)))
		var top := int(at.y) - eye.size() / 2
		_stamp(dot, eye, Vector2i(int(at.x), top), paint, not outer_left)
		var brow := CharacterLooks.grid(CharacterLooks.item("brow_shape", c["brow_shape"]), view)
		var brow_at: Vector2 = place.call(f["brow"] * Vector3(1, 1, s))
		_stamp(dot, brow, Vector2i(int(at.x), mini(int(brow_at.y), top - 1 - brow.size())), paint, not outer_left, expression.get("brow", [0, 0]))
		if c["glasses"] != "none":
			var glass := CharacterLooks.grid(CharacterLooks.item("glasses", c["glasses"]), view)
			_stamp(dot, glass, Vector2i(int(at.x), int(at.y) - glass.size() / 2), paint, not outer_left)
	var mouth: Array = CharacterLooks.grid(looks["mouths"][expression["mouth"]], "full" if near > 0.6 else "side", _size_of(f["mouth_size"] * zoom))
	var mouth_at: Vector2 = place.call(f["mouth"])
	_stamp(dot, mouth, Vector2i(int(mouth_at.x), int(mouth_at.y) - mouth.size() / 2), paint, right < 0.0)


static func _size_of(size: float) -> String:
	return "small" if size < 0.78 else ("big" if size > 1.22 else "normal")


## Letter of a pixel grid -> color.
static func _paint(c: Dictionary) -> Dictionary:
	var skin := Color(c["skin"])
	var skins := ramp(skin, _shades_of(CharacterTest.Mat.SKIN))
	var brow := Color(c["hair"]).darkened(0.25)
	var iris := Color(c["iris"])
	var lip := skin.darkened(0.42).lerp(Color("7a1f3a"), 0.25)
	var out := {"K": FighterArt.OUTLINE, "W": Color("f6f3ff"), "I": iris, "i": iris.darkened(0.35), "H": Color.WHITE, "S": skins[0], "s": skins[2],
		"B": brow, "b": brow.lerp(skin, 0.4), "M": lip, "D": Color("4a1428"), "T": Color("f6f3ff"), "G": Color("2a2438"), "g": Color("bfe6f2")}
	if c["lashes"] == "long":
		out["L"] = FighterArt.OUTLINE
	if c["lips"] == "color":
		out["R"] = lip.lerp(Color("d8476a"), 0.7)
		out["r"] = lip.lerp(Color("d8476a"), 0.5)
	return out


## Draws a pixel grid with its middle column at [param at]. Letters without a color
## are left out. [param bend]: how many pixels the inner and outer end move down.
static func _stamp(dot: Callable, grid: Array, at: Vector2i, paint: Dictionary, flipped: bool, bend := [0, 0]) -> void:
	if grid.is_empty():
		return
	var wide: int = grid[0].length()
	for x in wide:
		# In a grid the outer end is on the left.
		var column := wide - 1 - x if flipped else x
		var down := roundi(lerpf(bend[1], bend[0], float(column) / maxi(1, wide - 1)))
		for y in grid.size():
			var letter: String = grid[y][column]
			if paint.has(letter):
				dot.call(at.x - wide / 2 + x, at.y + y + down, paint[letter])


## An eye that is partly closed: the upper lid comes down by [param lid] rows, the
## lower one up by [param low].
static func _lidded(grid: Array, lid: int, low: int) -> Array:
	if grid.size() < 3 or (lid == 0 and low == 0):
		return grid
	var none := ".".repeat(grid[0].length())
	var out := []
	for i in mini(lid, grid.size() - 2):
		out.append(none)
	out.append(grid[0])
	var inside := grid.slice(1 + lid, maxi(1 + lid, grid.size() - 1 - low))
	out.append_array(inside)
	out.append(grid[-1])
	while out.size() < grid.size():
		out.append(none)
	return out


## The face of a game sprite: two dark pixels per eye, a third for big ones.
static func _draw_small_face(c: Dictionary, dot: Callable, is_face: Callable, f: Dictionary, head: Transform3D, to_px: Callable, to_camera: Vector3, near: float) -> void:
	var flat := absf(head.basis.y.normalized().y) > 0.75
	var right := 1 if head.basis.x.dot(to_camera.cross(Vector3.UP)) < 0.0 else -1
	for s in [1.0, -1.0]:
		var local: Vector3 = f["eye"] * Vector3(1, 1, s)
		# An eye at the edge would only look like a dent.
		if (head.basis * local.normalized()).normalized().dot(to_camera) < 0.36:
			continue
		var at: Vector2 = to_px.call(head * (local.normalized() * 0.97))
		var tall := 3 if f["eye_size"] > 1.3 else (2 if f["eye_size"] > 0.7 else 1)
		# Next to the outline an eye would disappear, so there are two pixels of skin in front of it.
		for i in 3:
			if flat and near < 0.8 and not is_face.call(floori(at.x) + right * 2, floori(at.y)):
				at.x -= right
		for i in tall:
			if flat:
				dot.call(floori(at.x), floori(at.y) - tall / 2 + i, FighterArt.OUTLINE)
			else:
				dot.call(floori(at.x) - tall / 2 + i, floori(at.y), FighterArt.OUTLINE)
	if f["mouth_size"] > 0.8 and near > 0.2 and flat:
		var mouth: Vector2 = to_px.call(head * f["mouth"])
		for i in (2 if f["mouth_size"] > 1.25 else 1):
			dot.call(floori(mouth.x) - i, floori(mouth.y), _paint(c)["M"])


static func _outline(img: Image) -> void:
	var from: Image = img.duplicate()
	var size := img.get_size()
	for y in size.y:
		for x in size.x:
			if from.get_pixel(x, y).a > 0.0:
				continue
			for n: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var at := Vector2i(x, y) + n
				if at.x >= 0 and at.y >= 0 and at.x < size.x and at.y < size.y and from.get_pixelv(at).a > 0.0:
					img.set_pixel(x, y, FighterArt.OUTLINE)
					break
