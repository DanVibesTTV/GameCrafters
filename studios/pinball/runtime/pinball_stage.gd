class_name PinballStage
extends Node3D
## The tilted 3D view of a running table, which exported games show. The
## simulation stays flat: this node only gives its parts a height. What lies flat
## (the floor, lamps, holes, texts, pictures, shadows) is a picture that a flat
## [PinballView] draws, put on the floor. Everything that stands is a simple solid.
##
## Nothing is lit by the engine. The shader makes sides darker than tops, so the
## view costs a browser little more than the flat one.

## How far a table with a slope of 100% leans back, in degrees, and how far away the
## camera is. Less slope leans less. More doesn't lean further, it only plays faster.
const MAX_TILT := 34.0
const DISTANCE := 900.0
const WALL_HEIGHT := 14.0
const SHELL_HEIGHT := 20.0
const FLOOR_HEIGHT := 32.0
const FLIPPER_HEIGHT := 11.0
const SPINNER_HEIGHT := 13.0
## How high ramps run, without and with an upper floor to pass over.
const RAMP_HEIGHT := 36.0
const RAMP_OVER_FLOOR := 56.0
## The last part of a ramp leads down again.
const RAMP_END := 50.0
## Pixels a second a ball falls that dropped off a ramp or a floor.
const FALL := 260.0
const FRAME := 9.0
const BACKGROUND := Color("05060f")
const METAL := Color("f2f4ff")

const SOLID := """
shader_type spatial;
render_mode unshaded, cull_disabled%s;
uniform float flash = 0.0;
varying float light;
void vertex() {
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	light = mix(0.62 + 0.18 * dot(n, vec3(-0.6, 0.0, 0.8)), 1.0, clamp(n.y, 0.0, 1.0));
}
void fragment() {
	ALBEDO = mix(COLOR.rgb * light * light, vec3(1.0), flash * 0.6);
	%s
}
"""
## A picture with even pixels at any size, as the player shows the flat view.
const PICTURE := """
shader_type spatial;
render_mode unshaded, cull_disabled%s;
uniform sampler2D picture : source_color, filter_linear;
void fragment() {
	vec2 size = vec2(textureSize(picture, 0));
	vec2 at = UV * size;
	vec2 seam = floor(at + 0.5);
	at = seam + clamp((at - seam) / fwidth(at), -0.5, 0.5);
	vec4 color = texture(picture, at / size);
	ALBEDO = color.rgb;
	%s
}
"""
## A sprite as a stack of slices. The vertex color darkens the lower ones.
const STACK := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D picture : source_color, filter_nearest;
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec3 tint = vec3(1.0);
void fragment() {
	vec4 color = texture(picture, region.xy + UV * region.zw);
	ALBEDO = color.rgb * tint * COLOR.rgb;
	ALPHA = color.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
"""
const BALL := """
shader_type spatial;
render_mode unshaded;
void fragment() {
	float up = NORMAL.y * 0.5 + 0.5;
	vec3 color = mix(vec3(0.05, 0.06, 0.12), vec3(0.62, 0.68, 0.85), up * up);
	color += vec3(1.0) * smoothstep(0.93, 0.97, dot(NORMAL, normalize(vec3(-0.45, 0.6, 0.66))));
	ALBEDO = color;
}
"""

## Shaders by what they are for, shared by all tables.
static var _shaders := {}


## A part that stands on the table and moves or changes.
class Solid:
	var part: int
	var node: MeshInstance3D
	var material: ShaderMaterial
	## What the mesh was made for: its colors.
	var look := ""
	## The height of the layer it stands on.
	var base := 0.0
	var is_stack := false


var _sim: PinballSim
var _definition: Dictionary
var _parts: Array
## Draws the display and knows every part's state.
var _view: PinballView
var _art: PinballArt
var _flats: Array[PinballView] = []
var _solids: Array[Solid] = []
var _camera := Camera3D.new()
var _camera_at: Vector3
var _balls: Array[MeshInstance3D] = []
## Ball -> its height now.
var _heights := {}
var _ramps := {}  # part index -> RampPath
var _ramp_height := RAMP_HEIGHT
var _gate: MeshInstance3D
var _plunger: MeshInstance3D
var _screen: Vector2i


func setup(definition: Dictionary, assets: Dictionary, view: PinballView) -> void:
	_definition = definition
	_parts = definition["parts"]
	_view = view
	_art = view.art
	var upper := _parts.any(func(p): return p["type"] == "floor")
	if upper:
		_ramp_height = RAMP_OVER_FLOOR
	_place_camera()
	_add_flat(0, assets)
	if upper:
		_add_flat(1, assets)
	_add_walls()
	for i in _parts.size():
		if _parts[i]["type"] == "ramp":
			_add_ramp(i)
		elif not PinballArt.is_flat(_parts[i]) and (not PinballArt.is_fixed(_parts[i]) or _wears_sprite(_parts[i])):
			_add_solid(i)
	_add_machine()
	for i in PinballSim.MAX_BALLS + 1:
		var ball := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = PinballParts.BALL_RADIUS
		sphere.height = sphere.radius * 2.0
		sphere.radial_segments = 20
		sphere.rings = 10
		ball.mesh = sphere
		ball.material_override = _material("ball")
		_balls.append(ball)
		add_child(ball)


## The picture in game pixels: as wide as the flat one, with the display on top.
func screen_size() -> Vector2i:
	return _screen


func restart(sim: PinballSim) -> void:
	_sim = sim
	_heights.clear()
	for flat in _flats:
		flat.restart(sim)


func on_event(event: GameEvent) -> void:
	for flat in _flats:
		flat.on_event(event)


static func _material(kind: String) -> ShaderMaterial:
	if not _shaders.has(kind):
		var shader := Shader.new()
		shader.code = {"solid": SOLID % ["", ""], "glass": SOLID % [", depth_draw_never", "ALPHA = min(1.0, COLOR.a + flash * 0.3);"],
			"floor": PICTURE % ["", ""], "deck": PICTURE % [", depth_draw_always", "ALPHA = color.a;"], "stack": STACK, "ball": BALL}[kind]
		_shaders[kind] = shader
	var material := ShaderMaterial.new()
	material.shader = _shaders[kind]
	return material


## Mesh colors reach the shader as they are, so they have to be linear.
static func _paint(color: Color) -> Color:
	return color.srgb_to_linear()


# --- The camera -----------------------------------------------------------------------------

## The view's angle in degrees for a table's slope in percent.
static func tilt(slope: float) -> float:
	return MAX_TILT * minf(slope, 100.0) / 100.0


## Frames the table exactly: its front edge is as wide as the picture.
func _place_camera() -> void:
	var middle := Vector3(PinballParts.SIZE.x / 2.0, 0, PinballParts.SIZE.y / 2.0)
	var lean := deg_to_rad(tilt(_definition["table"]["gravity"]))
	_camera_at = middle + Vector3(0, cos(lean), sin(lean)) * DISTANCE
	_camera.transform = Transform3D(Basis(Vector3.RIGHT, lean - PI / 2.0), _camera_at)
	var seen := Rect2()
	var first := true
	for x in [-FRAME, PinballParts.SIZE.x + FRAME]:
		for p in [Vector3(x, SHELL_HEIGHT, -FRAME), Vector3(x, 0, PinballParts.SIZE.y), Vector3(x, SHELL_HEIGHT, PinballParts.SIZE.y)]:
			var from: Vector3 = _camera.transform.affine_inverse() * p
			var on := Vector2(from.x, from.y) / -from.z
			seen = Rect2(on, Vector2.ZERO) if first else seen.expand(on)
			first = false
	var per_pixel := seen.size.x / PinballRuntime.SCREEN.x
	var tall := ceili(seen.size.y / per_pixel)
	_screen = Vector2i(PinballRuntime.SCREEN.x, tall + PinballRuntime.DISPLAY_HEIGHT)
	# The display covers the top of the picture.
	var near := 50.0
	var height := _screen.y * per_pixel
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.set_frustum(height * near, Vector2(seen.get_center().x, seen.position.y + height / 2.0) * near, near, 3000.0)
	var world := Environment.new()
	world.background_mode = Environment.BG_COLOR
	world.background_color = BACKGROUND
	_camera.environment = world
	add_child(_camera)


# --- Building -------------------------------------------------------------------------------

## The picture of a layer, on a sheet as big as the table.
func _add_flat(level: int, assets: Dictionary) -> void:
	var picture := SubViewport.new()
	picture.size = Vector2i(PinballParts.SIZE)
	picture.world_2d = World2D.new()
	picture.disable_3d = true
	picture.transparent_bg = level == 1
	picture.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	picture.snap_2d_transforms_to_pixel = true
	picture.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(picture)
	var flat := PinballView.new()
	flat.setup(_definition, assets, PinballView.Show.FLAT, level)
	picture.add_child(flat)
	_flats.append(flat)
	var sheet := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = PinballParts.SIZE
	sheet.mesh = plane
	sheet.position = Vector3(PinballParts.SIZE.x / 2.0, FLOOR_HEIGHT if level == 1 else 0.0, PinballParts.SIZE.y / 2.0)
	var material := _material("deck" if level == 1 else "floor")
	material.set_shader_parameter("picture", picture.get_texture())
	sheet.material_override = material
	add_child(sheet)


func _wears_sprite(part: Dictionary) -> bool:
	return _art.sprites.has(part.get("sprite", ""))


static func _base(part: Dictionary) -> float:
	return FLOOR_HEIGHT if PinballParts.level(part) == 1 else 0.0


## Everything that never moves, in one mesh.
func _add_walls() -> void:
	var mesh := SolidMesh.new()
	var top := _paint(_art.theme["shine"].lerp(_art.theme["wall"], 0.4))
	var side := _paint(_art.theme["wall"])
	for part in _parts:
		var base := _base(part)
		if part["type"] == "wall":
			mesh.wall(PinballParts.wall_line(part), PinballParts.WALL, base, base + WALL_HEIGHT, top, side)
		elif part["type"] == "post" and not _wears_sprite(part):
			var trim: Color = _art.theme["trim"]
			mesh.cylinder(PinballParts.position(part), part["radius"], base, base + WALL_HEIGHT, _paint(trim.lerp(Color.WHITE, 0.5)), _paint(trim), 12)
		elif part["type"] == "floor":
			var color: Color = PinballParts.COLORS[part["color"]]
			for rail in PinballParts.floor_rails(part):
				for seen in Geometry2D.intersect_polyline_with_polygon(rail, _art.cabinet.shell):
					mesh.wall(seen, PinballParts.WALL, FLOOR_HEIGHT, FLOOR_HEIGHT + 10.0, _paint(color.lerp(Color.WHITE, 0.4)), _paint(color))
			for piece in Geometry2D.intersect_polygons(PinballParts.floor_outline(part), _art.cabinet.shell):
				# Only the plate's edge. Its top is the picture.
				for i in piece.size():
					var a := piece[i]
					var b := piece[(i + 1) % piece.size()]
					var out := SolidMesh.at((b - a).normalized().orthogonal() * (-1.0 if Geometry2D.is_polygon_clockwise(piece) else 1.0), 0.0)
					mesh.quad(SolidMesh.at(a, FLOOR_HEIGHT - 4.0), SolidMesh.at(b, FLOOR_HEIGHT - 4.0), SolidMesh.at(b, FLOOR_HEIGHT), SolidMesh.at(a, FLOOR_HEIGHT), out, _paint(color))
	var shell: Color = _art.shell_color()
	for line in _art.cabinet.walls():
		var seen := PackedVector2Array(Array(line).map(func(p): return Vector2(p.x, minf(p.y, PinballParts.SIZE.y))))
		mesh.wall(seen, PinballParts.WALL, 0.0, SHELL_HEIGHT if line == _art.cabinet.shell else WALL_HEIGHT, _paint(shell.lerp(Color.WHITE, 0.45)), _paint(shell))
	# The cabinet around it.
	var wood := _paint(_art.theme["deep"].lerp(_art.theme["wall"], 0.12))
	var edge := _paint(_art.theme["trim"].darkened(0.35))
	var size := PinballParts.SIZE
	for box in [Rect2(-FRAME, -FRAME, FRAME, size.y + FRAME), Rect2(size.x, -FRAME, FRAME, size.y + FRAME), Rect2(-FRAME, -FRAME, size.x + FRAME * 2.0, FRAME)]:
		mesh.prism(PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]), -20.0, SHELL_HEIGHT, edge, wood)
	_add_mesh(mesh.build(), "solid")


func _add_mesh(mesh: ArrayMesh, kind: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _material(kind)
	add_child(node)
	return node


## How high a ramp is, some way along it.
func ramp_height(i: int, progress: float) -> float:
	var path: RampPath = _ramps[i]
	var from := FLOOR_HEIGHT if _parts[i]["from"] == "upper" else 0.0
	var to := FLOOR_HEIGHT if _parts[i]["to"] == "upper" else 0.0
	var end := minf(RAMP_END, (path.length - path.climb_length) * 0.6)
	return minf(lerpf(from, _ramp_height, smoothstep(0.0, path.climb_length, progress)),
		lerpf(to + 6.0, _ramp_height, smoothstep(0.0, end, path.length - progress)) if progress > path.length - end else INF)


## A see-through track between two rails.
func _add_ramp(i: int) -> void:
	var path := RampPath.new(_parts[i])
	_ramps[i] = path
	var color: Color = PinballParts.COLORS[_parts[i]["color"]]
	var track := SolidMesh.new()
	var rails := SolidMesh.new()
	var steps := maxi(4, ceili(path.length / 8.0))
	var before := []
	for k in steps + 1:
		var s := path.length * k / steps
		# Halfway between the lines beside a corner, so the rails have no gap there.
		var along := (path.direction(maxf(s - 3.0, 0.0)) + path.direction(minf(s + 3.0, path.length))).normalized()
		var side := along.orthogonal() * path.half
		var height := ramp_height(i, s)
		var now := [SolidMesh.at(path.point(s) + side, height), SolidMesh.at(path.point(s) - side, height)]
		if k > 0:
			var stripe := k % 4 == 0
			track.quad(before[0], now[0], now[1], before[1], Vector3.UP, Color(_paint(color.lerp(Color.WHITE, 0.5) if stripe else color), 0.55 if stripe else 0.32))
			for r in 2:
				var out := (now[r] - now[1 - r] as Vector3).normalized()
				_add_rail(rails, before[r], now[r], out, color)
		before = now
	_add_mesh(rails.build(), "solid")
	var solid := Solid.new()
	solid.part = i
	solid.node = _add_mesh(track.build(), "glass")
	solid.material = solid.node.material_override
	_solids.append(solid)


static func _add_rail(mesh: SolidMesh, from: Vector3, to: Vector3, out: Vector3, color: Color) -> void:
	var up := Vector3.UP * 9.0
	var thick := out * 3.0
	mesh.quad(from, to, to + up, from + up, -out, _paint(color))
	mesh.quad(from + thick, to + thick, to + thick + up, from + thick + up, out, _paint(color))
	mesh.quad(from + up, to + up, to + up + thick, from + up + thick, Vector3.UP, _paint(color.lerp(Color.WHITE, 0.5)))


func _add_solid(i: int) -> void:
	var solid := Solid.new()
	solid.node = MeshInstance3D.new()
	solid.part = i
	solid.base = _base(_parts[i])
	solid.is_stack = _wears_sprite(_parts[i])
	solid.material = _material("stack" if solid.is_stack else "solid")
	solid.node.material_override = solid.material
	solid.node.position = SolidMesh.at(PinballParts.position(_parts[i]), solid.base)
	if solid.is_stack:
		solid.node.mesh = _stack_mesh(WALL_HEIGHT)
	add_child(solid.node)
	_solids.append(solid)


## Slices of a sprite, one above the other, a pixel wide and long.
static func _stack_mesh(height: float) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var slices := int(height)
	for s in slices + 1:
		var shade := 1.0 if s == slices else lerpf(0.12, 0.35, float(s) / slices)
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			points.append(SolidMesh.at(corner - Vector2(0.5, 0.5), s))
			uvs.append(corner)
			colors.append(Color(shade, shade, shade))
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _add_machine() -> void:
	var cabinet := _art.cabinet
	var trim: Color = _art.theme["trim"]
	var bar := SolidMesh.new()
	# It hangs on the shell and swings up while a ball passes.
	bar.wall(PackedVector2Array([Vector2.ZERO, cabinet.gate[0].move_toward(cabinet.gate[1], 4.0) - cabinet.gate[1]]), 3.0, 3.0, 12.0, _paint(trim.lerp(Color.WHITE, 0.4)), _paint(trim))
	_gate = _add_mesh(bar.build(), "solid")
	_gate.position = SolidMesh.at(cabinet.gate[1], 0.0)
	var plunger := SolidMesh.new()
	var bottom := minf(cabinet.lane_bottom, PinballParts.SIZE.y) - cabinet.plunger_y
	plunger.wall(PackedVector2Array([Vector2(-6, 0), Vector2(6, 0)]), 5.0, 3.0, 13.0, _paint(trim.lerp(Color.WHITE, 0.4)), _paint(trim))
	plunger.wall(PackedVector2Array([Vector2.ZERO, Vector2(0, maxf(4.0, bottom))]), 4.0, 6.0, 10.0, _paint(METAL), _paint(_art.theme["wall"]))
	_plunger = _add_mesh(plunger.build(), "solid")


## The mesh of a moving part, around its own middle.
func _mesh_of(part: Dictionary, color: Color, lit: bool) -> ArrayMesh:
	var mesh := SolidMesh.new()
	var at := PinballParts.position(part)
	var bright := color.lerp(Color.WHITE, 0.4)
	match part["type"]:
		"flipper":
			mesh.prism(PinballParts.flipper_outline(part), 1.0, FLIPPER_HEIGHT, _paint(METAL), _paint(_art.theme["trim"]))
			mesh.disc(Vector2.ZERO, 3.0, FLIPPER_HEIGHT + 0.3, _paint(_art.theme["trim"]), 10)
		"bumper":
			var r := float(part["radius"])
			mesh.cylinder(Vector2.ZERO, r * 0.8, 0.0, 9.0, _paint(METAL), _paint(METAL.darkened(0.3)))
			mesh.cone(Vector2.ZERO, r * 0.8, r + 1.0, 9.0, 13.0, _paint(METAL))
			mesh.cone(Vector2.ZERO, r + 1.0, r * 0.7, 13.0, 19.0, _paint(color))
			mesh.disc(Vector2.ZERO, r * 0.7, 19.0, _paint(bright))
			mesh.prism(PinballArt.star(Vector2.ZERO, r * 0.5, r * 0.24), 19.0, 19.6, _paint(METAL), _paint(METAL))
		"sling":
			var outline := Transform2D(0.0, -at) * PinballParts.sling_points(part)
			mesh.prism(outline, 3.0, 11.0, _paint(color.darkened(0.25)), _paint(color.darkened(0.45)))
			mesh.wall(PackedVector2Array([outline[2], outline[1], outline[0]]), 3.0, 4.0, 10.0, _paint(METAL), _paint(_art.theme["wall"]))
			mesh.wall(PackedVector2Array([outline[0], outline[2]]), 4.0, 4.0, 10.0, _paint(bright), _paint(color))
			for corner in outline:
				mesh.cylinder(corner, 3.0, 0.0, WALL_HEIGHT, _paint(METAL), _paint(_art.theme["wall"]), 8)
		"target":
			mesh.prism(Transform2D(0.0, -at) * PinballParts.target_outline(part), 0.0, WALL_HEIGHT, _paint(bright.lerp(Color.WHITE, 0.6 if lit else 0.0)), _paint(bright if lit else color.darkened(0.15)))
		"one_way":
			mesh.wall(Transform2D(0.0, -at) * PinballParts.one_way_line(part), 3.0, 0.0, 9.0, _paint(bright), _paint(color))
		"spinner":
			# Turns around its wire, which runs along x here.
			var half := float(part["length"]) / 2.0 - 3.0
			for face in 2:
				var z := 0.6 if face == 0 else -0.6
				mesh.quad(Vector3(-half, -9, z), Vector3(half, -9, z), Vector3(half, 9, z), Vector3(-half, 9, z), Vector3(0, 0, signf(z)), _paint(color if face == 0 else color.lerp(Color.WHITE, 0.7)))
	return mesh.build()


# --- Every frame ---------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _sim == null or not is_instance_valid(_sim):
		return
	var shake := _view.shake()
	_camera.position = _camera_at - Vector3(shake.x, 0, shake.y)
	for solid in _solids:
		_show_solid(solid)
	_show_balls(delta)
	var cabinet := _art.cabinet
	var open := _sim.balls.any(func(b): return b.in_lane and b.body.position.y < cabinet.lane_top + 20.0)
	_gate.rotation.y = deg_to_rad(75.0 * cabinet.inward) if open else 0.0
	_plunger.position = SolidMesh.at(Vector2(cabinet.launch.x, cabinet.plunger_y + _sim.charge * 14.0), 0.0)


func _show_solid(solid: Solid) -> void:
	var part: Dictionary = _parts[solid.part]
	var state := _view._state(solid.part)
	if part["type"] == "ramp":
		solid.material.set_shader_parameter("flash", state["flash"])
		return
	var node := solid.node
	var lit := PinballArt.shines(state["lamp"], _view.tick())
	var color: String = state.get("color", part.get("color", "white"))
	if solid.is_stack:
		_show_stack(solid, part, state, lit, PinballParts.COLORS[color])
	else:
		solid.material.set_shader_parameter("flash", state["flash"])
		var look := "%s %s" % [color, lit and part["type"] == "target"]
		if solid.look != look:
			solid.look = look
			node.mesh = _mesh_of(part, PinballParts.COLORS[color], lit)
	match part["type"]:
		"flipper": node.rotation.y = -PinballParts.flipper_angle(part, state["swing"])
		"bumper": node.scale.y = (1.0 if not solid.is_stack else node.scale.y) - 0.2 * state["flash"]
		"target": node.visible = not (part["drop"] and state["lamp"] == PinballParts.Lamp.LIT)
		"one_way": node.visible = not state["open"]
		"spinner":
			node.position.y = solid.base + SPINNER_HEIGHT
			node.basis = Basis(Vector3.UP, -deg_to_rad(part["angle"])) * Basis(Vector3.RIGHT, state["turned"] * PI)


func _show_stack(solid: Solid, part: Dictionary, state: Dictionary, lit: bool, color: Color) -> void:
	var paint := Color.WHITE.lerp(color, 0.6) if state.has("color") else Color.WHITE
	var look := _art.sprite_look(part, state["lamp"], lit, state["flash"], paint)
	var picture := _art.sprites.picture(look[0], _view.tick())
	var texture: Texture2D = picture[0]
	var region: Rect2 = picture[1]
	var size := texture.get_size()
	solid.material.set_shader_parameter("picture", texture)
	solid.material.set_shader_parameter("region", Vector4(region.position.x / size.x, region.position.y / size.y, region.size.x / size.x, region.size.y / size.y))
	solid.material.set_shader_parameter("tint", Vector3(look[1].r, look[1].g, look[1].b))
	solid.node.scale = Vector3(region.size.x, 1.0, region.size.y)
	solid.node.rotation.y = -deg_to_rad(PinballParts.image_angle(part, float(state.get("angle", part.get("angle", 0)))))


func _show_balls(delta: float) -> void:
	for ball in _heights.keys():
		if not ball in _sim.balls:
			_heights.erase(ball)
	for i in _balls.size():
		var node := _balls[i]
		node.visible = i < _sim.balls.size() and _view.shows_ball(_sim.balls[i])
		if not node.visible:
			continue
		var ball: PinballSim.Ball = _sim.balls[i]
		var rest := FLOOR_HEIGHT if ball.level == 1 else 0.0
		var height: float = _heights.get(ball, rest)
		# Up at once, down in a fall.
		height = ramp_height(ball.ramp, ball.progress) if ball.ramp >= 0 else maxf(rest, height - FALL * delta)
		_heights[ball] = height
		node.position = SolidMesh.at(ball.body.position, height + PinballParts.BALL_RADIUS)
