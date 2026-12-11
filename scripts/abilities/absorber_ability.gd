class_name AbsorberAbility
extends FigureAbility
## A big, short-range figure. The first OPPOSING figure it touches while it moves on its own side's turn shrinks to
## `shrink_factor` of its radius and mass for the rest of the combat (a figure can only be shrunk once, by anything).
## Bosses, boss pieces and unique elites cannot be shrunk (Drain tier 3 lets it shrink bosses and boss pieces).

## Radius and mass multiplier of a shrunk figure (0.5 = half size).
@export var shrink_factor := 0.5
## Shrinks per turn (0 = no limit). Shrink Wave: tier 1 = 2, tier 2 = unlimited.
@export var shrinks_per_turn := 1
## Shrink Wave tier 3: any opposing figure that touches it shrinks, on BOTH sides' turns (and without its own flick).
@export var any_touch := false
## Drain tier 1: flick power of a figure it shrank (0.5 = half).
@export var shrunk_flick_power := 1.0
## Drain tier 2: share of the mass a shrunk figure loses that the Absorber gains for the combat (0 = none).
@export var mass_gain_share := 0.0
## Cap on the total mass the Absorber can gain this way.
@export var max_mass_gain := 3.0
## Drain tier 3: it can also shrink bosses and boss pieces, but only to this size (0.75 = three quarters).
@export var shrinks_bosses := false
@export var boss_shrink_factor := 0.75
## Color of the shrink ring.
@export var ring_color := Color(0.75, 0.45, 0.85)

var _armed := false  # true from its own flick until it stops (it shrinks things during its own movement)
var _turn_shrinks := 0
var _gained := 0.0


func on_flicked(_figure: Figure, _impulse: Vector2) -> void:
	_armed = true


func on_stopped(_figure: Figure) -> void:
	_armed = false


func on_turn_ended(_figure: Figure) -> void:
	_turn_shrinks = 0


func on_impact(figure: Figure, other: Figure, _speed: float, _point: Vector2) -> void:
	if not is_instance_valid(other) or figure.knocked_off or not shrinks_target(figure, other):
		return
	var combat = RunManager.combat
	if not any_touch:
		if not _armed or (combat != null and combat.turret_side != figure.team):
			return
	_shrink(figure, other)


## Can this Absorber shrink `other` right now (rules only: not the side or the movement)? Also used by the enemy AI.
func shrinks_target(figure: Figure, other: Figure) -> bool:
	if other == null or other.team == figure.team or other.knocked_off or other.shrunk:
		return false
	if other.data.unique_enemy:
		return false
	if _is_boss_like(other) and not shrinks_bosses:
		return false
	return shrinks_per_turn <= 0 or _turn_shrinks < shrinks_per_turn


func _is_boss_like(other: Figure) -> bool:
	return other.data.boss_body or other.data.uneatable or other.boss_unit


func _shrink(figure: Figure, other: Figure) -> void:
	var factor := boss_shrink_factor if _is_boss_like(other) else shrink_factor
	var old_mass := other.mass
	other.shrink(factor, factor)
	other.shrunk_power = shrunk_flick_power
	_turn_shrinks += 1
	other.show_popup("Shrunk!")
	SpellRing.spawn(other.get_parent(), other.global_position, other.radius * 2.2, ring_color, 0.45)
	if mass_gain_share > 0.0 and _gained < max_mass_gain:
		var gain := minf((old_mass - other.mass) * mass_gain_share, max_mass_gain - _gained)
		_gained += gain
		figure.set_size(figure.radius, figure.mass + gain)
		figure.show_popup("+mass")
