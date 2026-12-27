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


func _build(parts: Array, close: bool) -> void:
	while _pieces.size() < parts.size():
		var piece := MeshInstance3D.new()
		piece.mesh = _mesh
		var material := ShaderMaterial.new()
		material.shader = _shader
		piece.material_override = material
		_root.add_child(piece)
		_pieces.append(piece)
	for i in _pieces.size():
		var piece := _pieces[i]
		piece.visible = i < parts.size()
		if not piece.visible:
			continue
		var p: Dictionary = parts[i]
		var along: Vector3 = p["b"] - p["a"]
		var y := along.normalized()
		var front: Vector3 = p["front"]
		if along.length() < 0.6:
			# Hardly any length: the shape follows the body, not its tiny axis.
			y = Vector3(-front.y, front.x, 0)
		elif absf(y.dot(front)) > 0.95:
			front = Vector3(-front.y, front.x, 0)
		var z := front.cross(y).normalized()
		piece.transform = Transform3D(Basis(y.cross(z), y, z), p["a"])
		var m: ShaderMaterial = piece.material_override
		m.set_shader_parameter("ra", p["ra"])
		m.set_shader_parameter("rb", p["rb"])
		m.set_shader_parameter("len", along.dot(y))
		m.set_shader_parameter("squash", p["squash"])
		m.set_shader_parameter("mat", float(p["mat"]))
		m.set_shader_parameter("part", float(p["group"]))
		m.set_shader_parameter("far", 1.0 if p["far"] else 0.0)
		m.set_shader_parameter("soft", 0.3 if close and p["group"] == CharacterTest.Group.HEAD else 0.0)
		m.set_shader_parameter("streaks", (0.16 if close else 0.0) if p["mat"] == CharacterTest.Mat.HAIR else 0.0)


## One frame of a pose. [param yaw]: 0 is seen from the side, 90 from the front.
func make(c: Dictionary, pose: String, frame := 0.0, drawn_face := true, yaw := 26.0, pitch := 6.0, size := 64, feet := FEET) -> Image:
	var figure := CharacterTest.figure(c, pose, frame, not drawn_face)
	return await _shoot(c, figure, Vector2i(size, size), 1.0, Vector3.ZERO, feet / 64.0 * size, yaw, pitch, drawn_face)


## The head and shoulders, for story texts. All of [param size] pixels wide.
func portrait(c: Dictionary, drawn_face := true, size := 64, yaw := 60.0) -> Image:
	var figure := CharacterTest.figure(c, "stand", 0, not drawn_face)
	var head: Transform3D = figure["head"]
	return await _shoot(c, figure, Vector2i(size, size), size / 17.5, head.origin, Vector2(0.5, 0.5) * size, yaw, 4.0, drawn_face)


## The whole figure from the front and up close, like a guest across the counter.
func close_up(c: Dictionary, size: Vector2i, yaw := 72.0) -> Image:
	var figure := CharacterTest.figure(c, "stand", 0)
	var head: Transform3D = figure["head"]
	return await _shoot(c, figure, size, size.y / 34.0, head.origin, Vector2(0.5, 0.27) * Vector2(size), yaw, 2.0, true)


func _shoot(c: Dictionary, figure: Dictionary, size: Vector2i, scale: float, target: Vector3, target_px: Vector2, yaw: float, pitch: float, drawn_face: bool) -> Image:
	while _busy:
		await get_tree().process_frame
	_busy = true
	_build(figure["parts"], scale > 1.5)
	_view.size = size * FINE
	_camera.size = size.y / scale
	var basis := Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, deg_to_rad(-pitch))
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

## [dark, middle, light] of a color. Shadows go a little towards violet.
static func ramp(color: Color) -> Array[Color]:
	return [color.darkened(0.26).lerp(Color("3a2060"), 0.12), color, color.lightened(0.2).lerp(Color("fff2c8"), 0.08)]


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
		CharacterTest.Mat.LIP: Color(c["skin"]).darkened(0.45).to_html(false)}
	for m in by_mat:
		colors[m * 2] = ramp(Color(by_mat[m]))
		colors[m * 2 + 1] = ramp(Color(by_mat[m]).darkened(0.24))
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
			img.set_pixel(x, y, color)
	if drawn_face:
		_draw_face(c, img, groups, scale, figure, to_px, to_camera)
	_outline(img)
	return img


## Eyes, brows and mouth as pixels, where the 3D head says they belong.
static func _draw_face(c: Dictionary, img: Image, groups: PackedInt32Array, scale: float, figure: Dictionary, to_px: Callable, to_camera: Vector3) -> void:
	var head: Transform3D = figure["head"]
	var f: Dictionary = figure["face"]
	var skin := Color(c["skin"])
	var width := img.get_width()
	var dot := func(x: int, y: int, color: Color) -> void:
		if x >= 0 and y >= 0 and x < width and y < img.get_height() and groups[y * width + x] == CharacterTest.Group.HEAD:
			img.set_pixel(x, y, color)
	var near: float = head.basis.x.normalized().dot(to_camera)
	if near < -0.3:
		return
	var r := head.basis.x.length() * scale
	var flat := absf(head.basis.y.normalized().y) > 0.75
	for s in [1.0, -1.0]:
		var local: Vector3 = f["eye"] * Vector3(1, 1, s)
		var facing: float = (head.basis * local.normalized()).normalized().dot(to_camera)
		# On a small sprite, an eye at the edge would only look like a dent.
		if facing < (0.36 if r < 9.0 else 0.22):
			continue
		var at: Vector2 = to_px.call(head * (local.normalized() * 0.97))
		if r < 9.0:
			# The size of a game sprite: two dark pixels per eye, a third for big ones.
			var x := floori(at.x)
			var y := floori(at.y)
			var tall := 3 if f["eye_size"] > 1.3 else (2 if f["eye_size"] > 0.7 else 1)
			for i in tall:
				if flat:
					dot.call(x, y - tall / 2 + i, FighterArt.OUTLINE)
				else:
					dot.call(x - tall / 2 + i, y, FighterArt.OUTLINE)
			continue
		_draw_eye(dot, at, r, f, facing, 1.0 if head.basis.z.dot(to_camera.cross(Vector3.UP)) * s < 0.0 else -1.0, c)
	var mouth: Vector2 = to_px.call(head * f["mouth"])
	var lip := skin.darkened(0.42).lerp(Color("7a1f3a"), 0.25)
	if r < 9.0:
		if f["mouth_size"] > 0.8 and near > 0.2 and flat:
			for i in (2 if f["mouth_size"] > 1.25 else 1):
				dot.call(floori(mouth.x) - i, floori(mouth.y), lip)
		return
	var half: float = r * 0.23 * f["mouth_size"] * clampf(near + 0.15, 0.4, 1.0)
	var row := roundi(mouth.y)
	for x in range(roundi(mouth.x - half), roundi(mouth.x + half) + 1):
		var edge := x == roundi(mouth.x - half) or x == roundi(mouth.x + half)
		dot.call(x, row - (1 if edge else 0), lip)
		if not edge and c["build"] < 0.0:
			dot.call(x, row - 1, lip.lerp(Color("d8476a"), 0.55))
			dot.call(x, row + 1, lip.lerp(Color("d8476a"), 0.7))
	for x in range(roundi(mouth.x - half * 0.5), roundi(mouth.x + half * 0.5) + 1):
		dot.call(x, row + 2, ramp(skin)[0])


static func _draw_eye(dot: Callable, at: Vector2, r: float, f: Dictionary, facing: float, outer: float, c: Dictionary) -> void:
	var half: float = maxf(1.5, r * 0.2 * f["eye_size"] * clampf(facing + 0.15, 0.5, 1.0))
	var tall := maxi(2, roundi(r * 0.22 * f["eye_size"]))
	var left := roundi(at.x - half)
	var right := roundi(at.x + half)
	var top := roundi(at.y - tall / 2.0)
	var iris := maxi(1, roundi((right - left) * 0.24))
	var middle := roundi((left + right) / 2.0 + 0.4)
	for x in range(left, right + 1):
		var edge := x == left or x == right
		dot.call(x, top - (0 if edge else 1), FighterArt.OUTLINE)
		for y in range(top + (1 if edge else 0), top + tall - (1 if edge else 0)):
			dot.call(x, y, Color("f6f3ff"))
		if not edge:
			dot.call(x, top + tall, ramp(Color(c["skin"]))[0])
	for x in range(middle - iris, middle + iris + 1):
		for y in range(top, top + tall):
			dot.call(x, y, Color("3a6ea8") if absi(x - middle) == iris and iris > 1 else FighterArt.OUTLINE)
	dot.call(middle - 1, top, Color.WHITE)
	if c["build"] < -0.2:  # lashes
		dot.call((right if outer > 0 else left) + int(outer), top - 1, FighterArt.OUTLINE)
	var brow := Color(c["hair"]).darkened(0.25)
	var up := top - 2 - maxi(1, roundi(r * 0.1))
	for x in range(left - 1, right + 1):
		var t := inverse_lerp(left - 1, right, x)
		if outer < 0:
			t = 1.0 - t
		var y := up + (1 if t < 0.35 else 0)
		dot.call(x, y, brow)
		if c["build"] > -0.2:
			dot.call(x, y + 1, brow)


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
