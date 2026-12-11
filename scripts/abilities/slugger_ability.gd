class_name SluggerAbility
extends FigureAbility
## Lil' Slugger (Fat Man's phase 2): a small light figure holding ONE bat on a short arm, like a single Skull-o-tron arm (extra
## collision shapes on the same body, so the bat really sweeps and hits). It gets `flick_spin` on every flick, so the bat
## swings around it while it moves; the spin dies away (`spin_damp`) and stops when it rests. The spin direction alternates
## flick by flick (the enemy AI plans with it). The bat can NEVER break: no hit and no pin affects it.

## From the body's edge to where the bat starts (the arm), and the bat's own size (px).
@export var arm_length := 40.0
@export var arm_thickness := 14.0
@export var bat_length := 85.0
@export var bat_thickness := 30.0
## The bat weighs this many times what it did before (1 = unchanged). The bat's share of the body's mass is its share of
## the shape area (about 27%), and the extra goes onto the whole body, so it hits harder and is a little heavier too.
@export var bat_mass_multiplier := 2.0
## Spin (rad/s) it gets when it flicks, and how fast it dies away (angular damp).
@export var flick_spin := 13.0
@export var spin_damp := 1.6

var _next_sign := 1.0
var _angle := PI / 2.0  # the bat's resting direction in the body's own frame (pointing toward the player's side at the start)


func setup_body(figure: Figure) -> void:
	figure.lock_rotation = false
	figure.angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	figure.angular_damp = spin_damp
	var direction := Vector2.RIGHT  # the arm lies along local +x; the body is turned to face the player's side
	var arm := CollisionShape2D.new()
	var arm_rect := RectangleShape2D.new()
	arm_rect.size = Vector2(arm_length + 6.0, arm_thickness)
	arm.shape = arm_rect
	arm.position = direction * (figure.radius + arm_length / 2.0 - 3.0)
	figure.add_child(arm)
	var bat := CollisionShape2D.new()
	var bat_rect := RectangleShape2D.new()
	bat_rect.size = Vector2(bat_length, bat_thickness)
	bat.shape = bat_rect
	bat.position = direction * (figure.radius + arm_length + bat_length / 2.0 - 2.0)
	figure.add_child(bat)
	figure.rotation = _angle
	# The bat's share of the mass (by area) is multiplied; the extra mass is added to the body.
	var circle_area := PI * figure.radius * figure.radius
	var arm_area := (arm_length + 6.0) * arm_thickness
	var bat_area := bat_length * bat_thickness
	var bat_share := bat_area / (circle_area + arm_area + bat_area)
	figure.mass += figure.mass * bat_share * (bat_mass_multiplier - 1.0)


## The distance from the body's center to the bat's far end.
func reach(figure: Figure) -> float:
	return figure.radius + arm_length + bat_length


func get_ai_slugger(figure: Figure) -> Dictionary:
	return {"reach": reach(figure), "bat_start": figure.radius + arm_length, "bat_thickness": bat_thickness,
			"flick_spin": flick_spin, "spin_damp": spin_damp, "next_sign": _next_sign}


func on_flicked(figure: Figure, _impulse: Vector2) -> void:
	if figure.nudged_flick:
		return  # (no flick spin from a nudge)
	figure.angular_velocity = flick_spin * _next_sign
	_next_sign = -_next_sign


func on_physics_process(figure: Figure, _delta: float) -> void:
	if figure.linear_velocity.length() < figure.stop_speed:
		figure.angular_velocity = 0.0  # resting: no more spin


func draw_body(figure: Figure) -> void:
	var color := figure.data.color
	var arm_end := Vector2.RIGHT * (figure.radius + arm_length)
	figure.draw_line(Vector2.RIGHT * figure.radius * 0.6, arm_end, color.darkened(0.45), arm_thickness)
	var bat_end := arm_end + Vector2.RIGHT * bat_length
	figure.draw_line(arm_end, bat_end, Color(0.82, 0.6, 0.32), bat_thickness)  # a wooden bat
	figure.draw_line(arm_end + Vector2.RIGHT * 6.0, bat_end - Vector2.RIGHT * 6.0, Color(0.95, 0.8, 0.55), bat_thickness * 0.35)
	figure.draw_circle(bat_end - Vector2.RIGHT * bat_thickness * 0.5, bat_thickness * 0.5, Color(0.82, 0.6, 0.32))
