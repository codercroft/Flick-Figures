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
## rest of the combat, with no limit. 0 = off.
@export var growth_per_explosion := 0.0
## Growing Explosion: each explosion also makes the next one's RADIUS this much bigger (0.05 = +5%, stacking, no limit).
@export var radius_growth_per_explosion := 0.0

var _exploded := false
var _growth := 1.0  # the current force multiplier from Growing Explosion
var _radius_growth := 1.0  # the current radius multiplier from Growing Explosion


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
	figure.explode(explosion_radius * _radius_growth, explosion_force * _growth)
	_radius_growth *= 1.0 + radius_growth_per_explosion
	if growth_per_explosion > 0.0:
		_growth *= 1.0 + growth_per_explosion


func get_ai_blast(_figure: Figure) -> Dictionary:
	return {"radius": explosion_radius * _radius_growth, "force": explosion_force * _growth, "when": "hit"}
