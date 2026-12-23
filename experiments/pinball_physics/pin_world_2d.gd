class_name PinWorld2D
extends PinWorld
## Godot's built-in 2D physics. One pixel is one millimetre.

var _balls: Array[RigidBody2D] = []
var _flippers: Array[AnimatableBody2D] = []


func _enter_tree() -> void:
	# Damping is switched off per ball; only gravity comes from the space.
	set_gravity(0.0)


func set_gravity(mm_per_s2: float) -> void:
	var space := get_viewport().find_world_2d().space
	PhysicsServer2D.area_set_param(space, PhysicsServer2D.AREA_PARAM_GRAVITY, mm_per_s2)
	PhysicsServer2D.area_set_param(space, PhysicsServer2D.AREA_PARAM_GRAVITY_VECTOR, Vector2.DOWN)


func _material(bounce: float) -> PhysicsMaterial:
	var material := PhysicsMaterial.new()
	material.friction = FRICTION
	material.bounce = bounce
	return material


func _add_static(shape: Shape2D, at: Vector2, bounce: float, part: String) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = LAYER_TABLE
	body.collision_mask = 0
	body.physics_material_override = _material(bounce)
	body.position = at
	body.set_meta("part", part)
	var node := CollisionShape2D.new()
	node.shape = shape
	body.add_child(node)
	add_child(body)


func add_polygon(points: PackedVector2Array, bounce: float, part: String = "") -> void:
	var shape := ConvexPolygonShape2D.new()
	shape.set_point_cloud(points)
	_add_static(shape, Vector2.ZERO, bounce, part)


func add_circle(center: Vector2, radius: float, bounce: float, part: String = "") -> void:
	var shape := CircleShape2D.new()
	shape.radius = radius
	_add_static(shape, center, bounce, part)


func add_flipper(points: PackedVector2Array, pivot: Vector2, angle: float) -> int:
	var body := AnimatableBody2D.new()
	body.sync_to_physics = false
	body.collision_layer = LAYER_TABLE
	body.collision_mask = 0
	body.physics_material_override = _material(0.3)
	body.position = pivot
	body.rotation = angle
	body.set_meta("part", "flipper")
	var node := CollisionShape2D.new()
	var shape := ConvexPolygonShape2D.new()
	shape.set_point_cloud(points)
	node.shape = shape
	body.add_child(node)
	add_child(body)
	_flippers.append(body)
	return _flippers.size() - 1


func turn_flipper(id: int, angle: float) -> void:
	_flippers[id].rotation = angle


func add_ball(at: Vector2, velocity: Vector2, ccd: Ccd, balls_collide: bool = false) -> int:
	var body := RigidBody2D.new()
	body.mass = BALL_MASS
	# A rolling sphere, not a disc.
	body.inertia = 0.4 * BALL_MASS * BALL_RADIUS * BALL_RADIUS
	body.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	body.angular_damp = 0.0
	body.can_sleep = false
	body.collision_layer = LAYER_BALL
	body.collision_mask = LAYER_TABLE | (LAYER_BALL if balls_collide else 0)
	body.physics_material_override = _material(0.0)
	body.continuous_cd = ([RigidBody2D.CCD_MODE_DISABLED, RigidBody2D.CCD_MODE_CAST_RAY,
			RigidBody2D.CCD_MODE_CAST_SHAPE] as Array[RigidBody2D.CCDMode])[ccd]
	body.position = at
	body.linear_velocity = velocity
	var node := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = BALL_RADIUS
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
	return _balls[id].position


func ball_velocity(id: int) -> Vector2:
	return _balls[id].linear_velocity


func place_ball(id: int, at: Vector2, velocity: Vector2) -> void:
	PhysicsServer2D.body_set_state(_balls[id].get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM,
			Transform2D(0.0, at))
	_balls[id].position = at
	_balls[id].linear_velocity = velocity
	_balls[id].angular_velocity = 0.0


func set_ball_velocity(id: int, velocity: Vector2) -> void:
	_balls[id].linear_velocity = velocity
