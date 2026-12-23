class_name PinWorld3D
extends PinWorld
## Jolt in 3D. The table is the XY plane and the ball may not leave it: movement along Z and
## tilting out of the plane are locked. 50 mm are one unit, because Jolt is tuned for bodies
## of about 0.1 to 10 units and a real pinball (0.0135 m) is too small for it.

const SCALE := 0.02
const DEPTH := 1.0

var _balls: Array[RigidBody3D] = []
var _flippers: Array[AnimatableBody3D] = []


static func to_3d(v: Vector2) -> Vector3:
	return Vector3(v.x * SCALE, -v.y * SCALE, 0.0)


static func to_2d(v: Vector3) -> Vector2:
	return Vector2(v.x / SCALE, -v.y / SCALE)


func _enter_tree() -> void:
	set_gravity(0.0)


func set_gravity(mm_per_s2: float) -> void:
	var space := get_viewport().find_world_3d().space
	PhysicsServer3D.area_set_param(space, PhysicsServer3D.AREA_PARAM_GRAVITY, mm_per_s2 * SCALE)
	PhysicsServer3D.area_set_param(space, PhysicsServer3D.AREA_PARAM_GRAVITY_VECTOR, Vector3.DOWN)


func _material(bounce: float) -> PhysicsMaterial:
	var material := PhysicsMaterial.new()
	material.friction = FRICTION
	material.bounce = bounce
	return material


func _prism(points: PackedVector2Array) -> ConvexPolygonShape3D:
	var corners := PackedVector3Array()
	for p in points:
		corners.append(to_3d(p) + Vector3(0, 0, DEPTH))
		corners.append(to_3d(p) - Vector3(0, 0, DEPTH))
	var shape := ConvexPolygonShape3D.new()
	shape.points = corners
	return shape


func _add_static(shape: Shape3D, at: Vector2, turned: bool, bounce: float, part: String) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_TABLE
	body.collision_mask = 0
	body.physics_material_override = _material(bounce)
	body.position = to_3d(at)
	body.set_meta("part", part)
	var node := CollisionShape3D.new()
	node.shape = shape
	if turned:
		node.rotation.x = PI / 2.0
	body.add_child(node)
	add_child(body)


func add_polygon(points: PackedVector2Array, bounce: float, part: String = "") -> void:
	_add_static(_prism(points), Vector2.ZERO, false, bounce, part)


func add_circle(center: Vector2, radius: float, bounce: float, part: String = "") -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius * SCALE
	shape.height = DEPTH * 2.0
	_add_static(shape, center, true, bounce, part)


func add_flipper(points: PackedVector2Array, pivot: Vector2, angle: float) -> int:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.collision_layer = LAYER_TABLE
	body.collision_mask = 0
	body.physics_material_override = _material(0.3)
	body.position = to_3d(pivot)
	body.rotation.z = -angle
	body.set_meta("part", "flipper")
	var node := CollisionShape3D.new()
	node.shape = _prism(points)
	body.add_child(node)
	add_child(body)
	_flippers.append(body)
	return _flippers.size() - 1


func turn_flipper(id: int, angle: float) -> void:
	_flippers[id].rotation.z = -angle


func add_ball(at: Vector2, velocity: Vector2, ccd: Ccd, balls_collide: bool = false) -> int:
	var body := RigidBody3D.new()
	body.mass = BALL_MASS
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp = 0.0
	body.can_sleep = false
	body.axis_lock_linear_z = true
	body.axis_lock_angular_x = true
	body.axis_lock_angular_y = true
	body.collision_layer = LAYER_BALL
	body.collision_mask = LAYER_TABLE | (LAYER_BALL if balls_collide else 0)
	body.physics_material_override = _material(0.0)
	body.continuous_cd = ccd != Ccd.OFF
	body.position = to_3d(at)
	body.linear_velocity = to_3d(velocity)
	var node := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = BALL_RADIUS * SCALE
	node.shape = shape
	body.add_child(node)
	var id := _balls.size()
	if balls_collide:
		body.contact_monitor = true
		body.max_contacts_reported = 8
		body.body_entered.connect(func(other: Node) -> void:
			touched.emit(id, str(other.get_meta("part", ""))))
	add_child(body)
	_balls.append(body)
	return id


func ball_position(id: int) -> Vector2:
	return to_2d(_balls[id].position)


func ball_velocity(id: int) -> Vector2:
	return to_2d(_balls[id].linear_velocity)


func place_ball(id: int, at: Vector2, velocity: Vector2) -> void:
	_balls[id].position = to_3d(at)
	_balls[id].linear_velocity = to_3d(velocity)
	_balls[id].angular_velocity = Vector3.ZERO


func set_ball_velocity(id: int, velocity: Vector2) -> void:
	_balls[id].linear_velocity = to_3d(velocity)
