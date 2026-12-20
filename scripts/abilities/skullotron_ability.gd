class_name SkullotronAbility
extends FigureAbility
## Skull-o-tron: ONE physics body with a core and `arm_count` short arms, each ending in a ball (extra
## collision shapes on the same body). It spins while it moves, so the arms sweep around and hit
## things. An arm hit hard enough (`break_speed`) breaks off and its ball becomes a separate enemy
## (`ball`), which adds a flick to the enemy side's turns. With every arm gone the core is lighter.

@export var arm_count := 3
## From the core's edge to the ball's center (px).
@export var arm_length := 75.0
@export var arm_thickness := 30.0
@export var ball_radius := 38.0
## Relative speed (px/s) of a hit on an arm or ball that breaks the arm off.
@export var break_speed := 650.0
## The enemy a broken-off ball becomes.
@export var ball: FigureData
## How fast (px/s) a freed ball flies outward.
@export var burst_speed := 320.0
## While moving it spins at this many rad/s per px/s of speed, up to `max_spin`. The angle turned in a move is
## spin_per_speed x the distance travelled (speed integrates to distance), so 0.017 turns about 180 degrees
## per 180px move (the AI's typical shot).
@export var spin_per_speed := 0.017
@export var max_spin := 9.0
## With every arm gone, the core's mass is multiplied by this (lighter = easier to knock off).
@export var armless_mass_multiplier := 0.3
## At most one arm breaks per this many ms (a single smash can't strip all three).
@export var break_cooldown_ms := 350
## An arm (or its ball) that touches a pin (an arena pin or a Pinhead pin) breaks off AT ONCE and releases its ball:
## no speed threshold and no waiting. Hard hits from figures still use `break_speed`.
## How close (px) an arm must be to the pin's surface to count as touching it.
@export var jam_contact_margin := 3.0

var _arms: Array[Dictionary] = []  # {angle, arm_shape, ball_shape, attached}
var _base_mass := 0.0
var _last_break_ms := -100000


func setup_body(figure: Figure) -> void:
	figure.lock_rotation = false
	figure.angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	figure.angular_damp = 4.0
	_base_mass = figure.mass
	_arms.clear()
	for i in arm_count:
		var angle := -PI / 2.0 + TAU * i / arm_count
		var direction := Vector2.from_angle(angle)
		var arm_node := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(arm_length, arm_thickness)
		arm_node.shape = rect
		arm_node.position = direction * (figure.radius + arm_length / 2.0 - 4.0)
		arm_node.rotation = angle
		figure.add_child(arm_node)
		var ball_node := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = ball_radius
		ball_node.shape = circle
		ball_node.position = direction * (figure.radius + arm_length)
		figure.add_child(ball_node)
		_arms.append({"angle": angle, "arm": arm_node, "ball": ball_node, "attached": true})


func on_physics_process(figure: Figure, delta: float) -> void:
	var speed := figure.linear_velocity.length()
	if speed > figure.stop_speed:
		figure.angular_velocity = minf(speed * spin_per_speed, max_spin)  # it spins while it moves
	else:
		figure.angular_velocity = 0.0
	_check_jams(figure, delta)


## Any arm or ball touching a pin breaks off immediately (every touching arm, ignoring the hit cooldown).
func _check_jams(figure: Figure, _delta: float) -> void:
	if figure.knocked_off or not figure.is_inside_tree():
		return
	var space := figure.get_world_2d().direct_space_state
	for arm in _arms.duplicate():
		if arm.attached and (_touches_pin(figure, space, arm.arm) or _touches_pin(figure, space, arm.ball)):
			_break_arm(figure, arm)


func _touches_pin(figure: Figure, space: PhysicsDirectSpaceState2D, shape_node: CollisionShape2D) -> bool:
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape_node.shape
	query.transform = figure.global_transform * shape_node.transform
	query.collision_mask = Figure.LAYER_ARENA
	query.margin = jam_contact_margin
	for hit in space.intersect_shape(query, 8):
		var body := hit.collider as Node
		if body != null and body.is_in_group("pins"):
			return true
	return false


func on_shape_hit(figure: Figure, _other: Figure, shape_node: Node, speed: float) -> void:
	if speed < break_speed or figure.knocked_off:
		return
	if Time.get_ticks_msec() - _last_break_ms < break_cooldown_ms:
		return
	for arm in _arms:
		if arm.attached and (arm.arm == shape_node or arm.ball == shape_node):
			_break_arm(figure, arm)
			return


func _break_arm(figure: Figure, arm: Dictionary) -> void:
	_last_break_ms = Time.get_ticks_msec()
	arm.attached = false
	var ball_position: Vector2 = figure.to_global(arm.ball.position)
	var outward := Vector2.from_angle(arm.angle + figure.rotation)
	for node in [arm.arm, arm.ball]:
		figure.remove_child(node)  # out of the physics body right away
		node.queue_free()
	if ball != null:
		figure.shed([{
			"data": ball,
			"position": ball_position + outward * 6.0,
			"velocity": outward * burst_speed + figure.linear_velocity * 0.5,
		}], true)
	if arms_left() == 0:
		figure.mass = _base_mass * armless_mass_multiplier
	figure.queue_redraw()


func arms_left() -> int:
	var left := 0
	for arm in _arms:
		if arm.attached:
			left += 1
	return left


## Arms and balls from the REAL geometry (the same numbers as the collision shapes in `setup_body`), in body space so they turn
## with the physics body: the arm is a thick ink bar `arm_thickness` wide (a lighter stripe on top), the ball is the Skull Ball
## picture. The core is the figure's combat sprite (the skull face).
func draw_body(figure: Figure) -> void:
	var ink := Color("0d0d0f")
	var stripe: Color = figure.data.color.darkened(0.25)
	for arm in _arms:
		if not arm.attached:
			continue
		var direction := Vector2.from_angle(arm.angle)
		var start := direction * (figure.radius - 4.0)
		var end := direction * (figure.radius + arm_length)
		figure.draw_line(start, end, ink, arm_thickness, false)
		figure.draw_line(start, end, stripe, arm_thickness * 0.45, false)
		_draw_ball(figure, end)


func _draw_ball(figure: Figure, at: Vector2) -> void:
	var picture: FigureSprite = null
	if ball != null:
		picture = ball.combat_sprite if ball.combat_sprite != null else ball.sprite
	if picture != null and picture.is_valid():
		var animation := picture.get_animation(picture.roll_animation)
		var frame := animation.frames[animation.resolved_rest_index()] if animation != null and animation.frame_count() > 0 else 0
		var rect := picture.dest_rect(ball_radius)
		rect.position += at
		figure.draw_texture_rect_region(picture.texture, rect, picture.frame_rect(frame))
	else:
		figure.draw_circle(at, ball_radius, figure.data.color.darkened(0.2))
		figure.draw_arc(at, ball_radius - 3.0, 0.0, TAU, 24, ink_color(), 5.0, true)


func ink_color() -> Color:
	return Color("0d0d0f")
