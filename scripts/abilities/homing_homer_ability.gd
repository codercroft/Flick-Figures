class_name HomingHomerAbility
extends FigureAbility
## Homing Homer: after being flicked he steers toward the nearest opposing figure while he moves: a turning force, not a
## teleport (speed is kept, he curves in and can still miss). `steer_velocity` is shared by the real physics, the enemy AI's
## flight simulation and the aim preview. Steering ends at his first hit on an opposing figure and when he stops.
## Guided path: Advanced Homing (`marker_enabled`: tap the board before flicking to set a target spot), Trick Shot
## (`distance_bonus`: more knockback the farther he flew before his first hit, full at `full_bonus_distance`), Unstoppable
## (`own_turn_knockback_taken`: x0.5 knockback taken on his own side's turn).
## Douse Hunter path: Fan of Dousing (`home_on_doused`), Hitter / Dousing Hater (`doused_knockback` +20% / +50% vs doused figures).

## How fast he can turn (degrees per second).
@export var turn_rate_degrees := 150.0
## Advanced Homing: tapping the board with him selected sets a target marker.
@export var marker_enabled := false
## Trick Shot: extra knockback dealt at full distance (0.3 = +30%).
@export var distance_bonus := 0.0
## Trick Shot: the flight distance (px) that gives the full bonus.
@export var full_bonus_distance := 1000.0
## Unstoppable: knockback taken on his own side's turn (1 = normal).
@export var own_turn_knockback_taken := 1.0
## Fan of Dousing: home on the nearest DOUSED opposing figure (the nearest one if none is doused).
@export var home_on_doused := false
## Extra knockback dealt to doused figures (0.2 = +20%, 0.5 = +50%).
@export var doused_knockback := 0.0
@export var hint_text := "Tap the board to set his target"
@export var marker_color := Color(1.0, 0.55, 0.2)

var marker := Vector2.INF
var _active := false
var _hit_done := false
var _travel := 0.0
var _last_pos := Vector2.ZERO


func steers_flight(_figure: Figure) -> bool:
	return true


## The spot he aims at from `pos`: the marker, else the nearest (doused) opposing figure; Vector2.INF = none.
func target_point(figure: Figure, pos: Vector2) -> Vector2:
	if marker != Vector2.INF:
		return marker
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
	if to_target.length() < 20.0:
		return velocity
	var limit := deg_to_rad(turn_rate_degrees) * delta
	return velocity.rotated(clampf(velocity.angle_to(to_target), -limit, limit))


func on_flicked(figure: Figure, _impulse: Vector2) -> void:
	_active = true
	_hit_done = false
	_travel = 0.0
	_last_pos = figure.global_position


func on_stopped(figure: Figure) -> void:
	_active = false
	marker = Vector2.INF
	figure.queue_redraw()


func on_physics_process(figure: Figure, delta: float) -> void:
	if marker != Vector2.INF:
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


func get_knockback_multiplier(figure: Figure, _source: Figure) -> float:
	var combat = RunManager.combat
	if own_turn_knockback_taken != 1.0 and combat != null and combat.turret_side == figure.team:
		return own_turn_knockback_taken
	return 1.0


func get_tap_ability(figure: Figure) -> Dictionary:
	if not marker_enabled or figure.team != Figure.Team.PLAYER:
		return {}
	return {"kind": "point", "ready": figure.flickable, "uses_action": false, "hint": hint_text}


func use_tap_ability(figure: Figure, point: Vector2) -> bool:
	if not marker_enabled or not figure.flickable:
		return false
	marker = point
	figure.queue_redraw()
	return true


func get_hint(figure: Figure) -> String:
	return hint_text if marker_enabled and figure.flickable else ""


## A small target marker (shown while he waits to be flicked and in flight).
func draw_overlay(figure: Figure) -> void:
	if marker == Vector2.INF:
		return
	var p := figure.to_local(marker)
	figure.draw_arc(p, 22.0, 0.0, TAU, 28, marker_color, 4.0, true)
	figure.draw_arc(p, 9.0, 0.0, TAU, 16, marker_color, 4.0, true)
	figure.draw_line(p + Vector2(-34, 0), p + Vector2(34, 0), marker_color, 3.0)
	figure.draw_line(p + Vector2(0, -34), p + Vector2(0, 34), marker_color, 3.0)
