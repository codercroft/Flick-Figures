class_name ShieldonAbility
extends FigureAbility
## When it stops after its own flick, it props up a short immovable wall just in front of it, facing the nearest
## enemy (the way it was moving if there is none). Only one wall per Shieldon (a new one replaces the old). If Shieldon is bumped or moved off that
## spot (or flicked again, or knocked off) the wall disappears.

## Length and thickness of the wall (px), and the gap between Shieldon's edge and the wall.
@export var wall_length := 190.0
@export var wall_thickness := 26.0
@export var wall_gap := 10.0
## Shieldon counts as "moved" if it ends up farther than this (px) from where it stood, or moves faster
## than this (px/s).
@export var move_tolerance := 6.0
@export var move_speed := 30.0
## Wall health: cumulative damage (hit = (1 + restitution) x mass x closing speed, explosion = push x 3) before it breaks;
## about 5 full-power Grunt flicks. A broken wall stays gone until Shieldon sets one up after his next own flick.
@export var wall_health := 18000.0
## Decoy path: the wall's bounce (x) (Bouncy Wall, tier 2).
@export var wall_bounce_multiplier := 1.0
## Decoy tier 1: on the enemy's FIRST turn of the combat its AI prefers shots at this Shieldon and plans as if the wall were
## not there. Tier 3 (`decoy_hidden`): the AI never plans around the wall, all combat. They only mean something against the AI.
@export var decoy_first_turn := false
@export var decoy_hidden := false
## Old Spikes path (no upgrade uses these any more): launch (x speed after bouncing off the wall) and Dousing opponents that hit it.
@export var wall_launch := 1.0
@export var wall_douses := false
## Bulwark path (Wall Chain): the nearest teammate also sets up a wall, pointed at its nearest opponent.
@export var ally_wall := false

var _ally_walled: Figure

var _flicking := false
var _heading := Vector2.ZERO
var _spot := Vector2.INF  # where Shieldon stood when the wall went up (INF = no wall)


func on_flicked(figure: Figure, _impulse: Vector2) -> void:
	_remove_wall(figure)
	_flicking = true
	_heading = Vector2.ZERO


func on_physics_process(figure: Figure, _delta: float) -> void:
	var speed := figure.linear_velocity.length()
	if _flicking and speed > figure.stop_speed * 2.0:
		_heading = figure.linear_velocity / speed  # the way it was going
	if _spot != Vector2.INF and (figure.global_position.distance_to(_spot) > move_tolerance or speed > move_speed):
		_remove_wall(figure)  # bumped or moved: the wall drops


func on_stopped(figure: Figure) -> void:
	if not _flicking:
		return
	_flicking = false
	var facing := _toward_nearest_enemy(figure)
	if facing == Vector2.ZERO:
		facing = _heading
	if facing == Vector2.ZERO or figure.knocked_off:
		return
	var combat = RunManager.combat
	if combat == null:
		return
	var center := figure.global_position + facing * (figure.radius + wall_gap + wall_thickness / 2.0)
	# Wall across the facing: its long side is perpendicular to the direction of the nearest enemy.
	if combat.arena.place_shield_wall(figure, center, Vector2(wall_length, wall_thickness), facing.angle() - PI / 2.0, _wall_props()):
		_spot = figure.global_position
		figure.show_popup("Wall up!", Color(0.8, 0.9, 1.0))
		if ally_wall:
			_wall_for_ally(figure, combat)


func _wall_props() -> Dictionary:
	return {"bounce": wall_bounce_multiplier, "launch": wall_launch, "douses": wall_douses, "health": wall_health}


## Wall Chain: the nearest teammate (on the board or still on the deck) props up a wall toward its own nearest opponent.
func _wall_for_ally(figure: Figure, combat) -> void:
	var best: Figure = null
	var best_distance := INF
	for node in figure.get_tree().get_nodes_in_group("figures"):
		var other := node as Figure
		if other == null or other == figure or other.knocked_off or other.team != figure.team:  # (a teammate still on the deck counts: it is the usual case early on)
			continue
		var d := other.global_position.distance_to(figure.global_position)
		if d < best_distance:
			best_distance = d
			best = other
	if best == null:
		return
	var facing := _toward_nearest_enemy(best)
	if facing == Vector2.ZERO:
		return
	var center := best.global_position + facing * (best.radius + wall_gap + wall_thickness / 2.0)
	if combat.arena.place_shield_wall(best, center, Vector2(wall_length, wall_thickness), facing.angle() - PI / 2.0, _wall_props()):
		_ally_walled = best


## Direction to the closest opposing figure still on the table (zero if there is none).
func _toward_nearest_enemy(figure: Figure) -> Vector2:
	var best := Vector2.ZERO
	var best_distance := INF
	for node in figure.get_tree().get_nodes_in_group("figures"):
		var other := node as Figure
		if other == null or other.knocked_off or other.team == figure.team:
			continue
		var offset := other.global_position - figure.global_position
		if offset.length() < best_distance and not offset.is_zero_approx():
			best_distance = offset.length()
			best = offset.normalized()
	return best


func on_knocked_off(figure: Figure) -> void:
	_remove_wall(figure)


func ai_hunts_lone_target(_figure: Figure) -> bool:
	return true


func has_active_wall(figure: Figure) -> bool:
	if _spot == Vector2.INF:
		return false
	var combat = RunManager.combat
	return combat == null or combat.arena.shield_wall_of(figure) != null  # (a broken wall is not active)


## Enemy AI: {first_turn_target, hidden_wall} for a Decoy Shieldon, {} otherwise.
func get_ai_decoy(_figure: Figure) -> Dictionary:
	if not decoy_first_turn and not decoy_hidden:
		return {}
	return {"target_first_turn": true, "hidden": decoy_hidden}


func _remove_wall(figure: Figure) -> void:
	_spot = Vector2.INF
	if is_instance_valid(_ally_walled) and RunManager.combat != null:
		RunManager.combat.arena.remove_shield_wall(_ally_walled)
	_ally_walled = null
	var combat = RunManager.combat
	if combat != null:
		combat.arena.remove_shield_wall(figure)
