class_name BomboAbility
extends FigureAbility
## Explodes on its first hit after each flick, pushing nearby figures away.

@export var explosion_radius := 200.0
## Push at the center of the blast; fades to zero at the edge. Like a flick force.
@export var explosion_force := 900.0
## Upgrade: explode on EVERY hit instead of only the first after a flick.
@export var explode_every_hit := false
## Shrapnel path: its explosion also sets off allied explosives.
@export var sets_off_allies := false
## Growing Explosion (Shrapnel tier 3): each explosion makes the next one this much stronger (0.1 = +10%, stacking), for the
## rest of the combat, up to `max_growth` times the base force. 0 = off.
@export var growth_per_explosion := 0.0
@export var max_growth := 3.0

var _exploded := false
var _growth := 1.0  # the current force multiplier from Growing Explosion


func on_flicked(_figure: Figure, _impulse: Vector2) -> void:
	_exploded = false


func on_hit(figure: Figure, _other: Figure) -> void:
	if _exploded and not explode_every_hit:
		return
	_exploded = true
	_blast(figure)
	if sets_off_allies:
		detonate_allies(figure)


func detonate(figure: Figure) -> void:
	_blast(figure)


## One explosion at the current strength, then it grows (Growing Explosion).
func _blast(figure: Figure) -> void:
	figure.explode(explosion_radius, explosion_force * _growth)
	if growth_per_explosion > 0.0:
		_growth = minf(_growth * (1.0 + growth_per_explosion), max_growth)


func get_ai_blast(_figure: Figure) -> Dictionary:
	return {"radius": explosion_radius, "force": explosion_force * _growth, "when": "hit"}
