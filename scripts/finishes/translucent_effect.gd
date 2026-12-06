class_name TranslucentEffect
extends FigureAbility
## Translucent finish: during every flick it passes through ALL allies (no collision with any teammate until it stops).

var _active := false
var _ignored: Array[Figure] = []


func on_flicked(figure: Figure, _impulse: Vector2) -> void:
	_forget(figure)
	_active = true
	_ignore_allies(figure)


## Also picks up allies that appear mid-flick (split pieces, summons).
func on_physics_process(figure: Figure, _delta: float) -> void:
	if _active:
		_ignore_allies(figure)


func _ignore_allies(figure: Figure) -> void:
	for node in figure.get_tree().get_nodes_in_group("figures"):
		var other := node as Figure
		if other != figure and other.team == figure.team and not other.knocked_off and not _ignored.has(other):
			figure.add_collision_exception_with(other)
			_ignored.append(other)


func on_stopped(figure: Figure) -> void:
	_forget(figure)


func _forget(figure: Figure) -> void:
	for other in _ignored:
		if is_instance_valid(other) and is_instance_valid(figure):
			figure.remove_collision_exception_with(other)
	_ignored.clear()
	_active = false
