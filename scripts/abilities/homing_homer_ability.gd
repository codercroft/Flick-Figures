class_name HomingHomerAbility
extends FigureAbility
## Homing Homer: after being flicked he steers toward the nearest opposing figure while he moves: a turning force, not a
## teleport (speed is kept, he curves in and can still miss). `steer_velocity` is shared by the real physics, the enemy AI's
## flight simulation and the aim preview. Steering ends at his first hit on an opposing figure and when he stops.
## He steers AROUND arena obstacles (walls, pins, bunkers, glass): when the straight way to his target is blocked he heads for the
## open direction that ends nearest the target (`_open_direction`).
## Guided path: Advanced Homing (`marker_enabled`: tap the board before flicking to set a target spot), Super Advanced Homing
## (`max_markers` 2: two targets labelled 1 and 2, he homes to 1 first, then 2), Trick Shot (`distance_bonus`: more knockback the
## farther he flew before his first hit, full at `full_bonus_distance`).
## Douse Hunter path: Fan of Dousing (`home_on_doused`), Hitter / Dousing Hater (`doused_knockback` +20% / +50% vs doused figures).

## How fast he can turn (degrees per second).
@export var turn_rate_degrees := 150.0
## Advanced Homing: tapping the board with him selected sets a target marker.
@export var marker_enabled := false
## Trick Shot: extra knockback dealt at full distance (0.3 = +30%).
@export var distance_bonus := 0.0
## Trick Shot: the flight distance (px) that gives the full bonus.
@export var full_bonus_distance := 1000.0
## Targets the player can place (Advanced Homing 1, Super Advanced Homing 2).
@export var max_markers := 1
## He counts a target as reached (and heads for the next) when he is this close (px).
@export var reach_radius := 55.0
## Obstacle avoidance: how many directions he tries around a blocked path, and how far ahead each probe looks (px).
@export var avoid_steps := 6
@export var avoid_probe := 260.0
## Fan of Dousing: home on the nearest DOUSED opposing figure (the nearest one if none is doused).
@export var home_on_doused := false
## Extra knockback dealt to doused figures (0.2 = +20%, 0.5 = +50%).
@export var doused_knockback := 0.0
@export var hint_text := "Tap the board to set his target (Super Advanced: two targets)"
@export var marker_color := Color(1.0, 0.55, 0.2)

var markers: Array[Vector2] = []
var _stage := 0  # which marker he is heading for
var _last_avoid := 0.0  # the last avoidance turn (radians): kept so he does not flip sides every frame
var _active := false
var _hit_done := false
var _travel := 0.0
var _last_pos := Vector2.ZERO


func steers_flight(_figure: Figure) -> bool:
	return true


## The aim preview simulates a whole flight: start it from the first target again.
func steer_reset(_figure: Figure) -> void:
	_stage = 0
	_last_avoid = 0.0


## The spot he aims at from `pos`: the marker, else the nearest (doused) opposing figure; Vector2.INF = none.
func target_point(figure: Figure, pos: Vector2) -> Vector2:
	if _stage < markers.size():
		return markers[_stage]
	if not markers.is_empty():
		return markers.back()
	var best := Vector2.INF
	var best_d := INF
	var best_doused := Vector2.INF
	var best_doused_d := INF
	for node in figure.get_tree().get_nodes_in_group("figures"):
		var other := node as Figure
		if other == null or other == figure or other.knocked_off or other.team == figure.team or other.data.neutral or other.data.decoy:
			continue
		var d := pos.distance_to(other.global_position)
		if d < best_d:
			best_d = d
			best = other.global_position
		if home_on_doused and other.doused_rounds > 0 and d < best_doused_d:
			best_doused_d = d
			best_doused = other.global_position
	return best_doused if best_doused != Vector2.INF else best


func steer_velocity(figure: Figure, pos: Vector2, velocity: Vector2, delta: float) -> Vector2:
	var target := target_point(figure, pos)
	if target == Vector2.INF or velocity.length() < 1.0:
		return velocity
	var to_target := target - pos
	if _stage < markers.size() - 1 and to_target.length() <= reach_radius:  # reached target 1: on to target 2
		_stage += 1
		target = markers[_stage]
		to_target = target - pos
	if to_target.length() < 20.0:
		return velocity
	var wanted := _open_direction(figure, pos, to_target)
	var limit := deg_to_rad(turn_rate_degrees) * delta
	return velocity.rotated(clampf(velocity.angle_to(wanted), -limit, limit))


## True if a figure-sized circle moving from `from` along `motion` meets an arena obstacle (wall, pin, bunker, glass, shield wall).
func _blocked(figure: Figure, from: Vector2, motion: Vector2) -> bool:
	var world := figure.get_world_2d()
	if world == null:
		return false
	var circle := CircleShape2D.new()
	circle.radius = figure.radius * 0.85
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, from)
	query.motion = motion
	query.collision_mask = Figure.LAYER_ARENA
	var result := world.direct_space_state.cast_motion(query)
	return not result.is_empty() and result[0] < 0.999


## The direction he wants to travel: straight at the target, or when an obstacle is in the way the open direction (up to
## `avoid_steps` x 30 degrees either side) whose probe is clear and whose end is nearest the target.
func _open_direction(figure: Figure, pos: Vector2, to_target: Vector2) -> Vector2:
	if not _blocked(figure, pos, to_target):
		_last_avoid = 0.0
		return to_target
	var best := to_target
	var best_score := INF
	var preferred := _last_avoid
	for i in range(1, avoid_steps + 1):
		for side in [1.0, -1.0]:
			var turn: float = deg_to_rad(30.0) * i * side
			var probe := to_target.normalized().rotated(turn) * minf(avoid_probe, to_target.length())
			if _blocked(figure, pos, probe):
				continue
			var score := (pos + probe).distance_to(pos + to_target) + (0.0 if is_equal_approx(turn, preferred) else 40.0)
			if not _blocked(figure, pos + probe, to_target - probe):
				score -= 120.0  # from there the way is open
			if score < best_score:
				best_score = score
				best = probe
				_last_avoid = turn
	return best


func on_flicked(figure: Figure, _impulse: Vector2) -> void:
	_active = true
	_stage = 0
	_last_avoid = 0.0
	_hit_done = false
	_travel = 0.0
	_last_pos = figure.global_position


func on_stopped(figure: Figure) -> void:
	_active = false
	markers.clear()
	_stage = 0
	figure.queue_redraw()


func on_physics_process(figure: Figure, delta: float) -> void:
	if not markers.is_empty():
		figure.queue_redraw()
	if not _active or _hit_done or figure.on_deck or figure.knocked_off:
		return
	_travel += figure.global_position.distance_to(_last_pos)
	_last_pos = figure.global_position
	if figure.linear_velocity.length() > figure.stop_speed:
		figure.linear_velocity = steer_velocity(figure, figure.global_position, figure.linear_velocity, delta)


func on_hit(_figure: Figure, other: Figure) -> void:
	if other != null and other.team != _figure.team:
		_hit_done = true


func get_dealt_knockback_bonus(_figure: Figure, other: Figure) -> float:
	var bonus := 0.0
	if distance_bonus > 0.0 and _active and not _hit_done:
		bonus += distance_bonus * clampf(_travel / maxf(full_bonus_distance, 1.0), 0.0, 1.0)
	if doused_knockback > 0.0 and other != null and other.doused_rounds > 0:
		bonus += doused_knockback
	return bonus


func get_tap_ability(figure: Figure) -> Dictionary:
	if not marker_enabled or figure.team != Figure.Team.PLAYER:
		return {}
	return {"kind": "point", "ready": figure.flickable, "uses_action": false, "hint": hint_text}


func use_tap_ability(figure: Figure, point: Vector2) -> bool:
	if not marker_enabled or not figure.flickable:
		return false
	if markers.size() >= maxi(max_markers, 1):  # all targets placed: the next tap starts over with target 1
		markers.clear()
	markers.append(point)
	_stage = 0
	figure.queue_redraw()
	return true


func get_hint(figure: Figure) -> String:
	return hint_text if marker_enabled and figure.flickable else ""


## A small target marker (shown while he waits to be flicked and in flight).
func draw_overlay(figure: Figure) -> void:
	for i in markers.size():
		var p := figure.to_local(markers[i])
		figure.draw_arc(p, 22.0, 0.0, TAU, 28, marker_color, 4.0, true)
		figure.draw_arc(p, 9.0, 0.0, TAU, 16, marker_color, 4.0, true)
		figure.draw_line(p + Vector2(-34, 0), p + Vector2(34, 0), marker_color, 3.0)
		figure.draw_line(p + Vector2(0, -34), p + Vector2(0, 34), marker_color, 3.0)
		if max_markers > 1:  # the order he visits them
			figure.draw_string(ThemeDB.fallback_font, p + Vector2(26, -26), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.ts_capped(30), marker_color)
