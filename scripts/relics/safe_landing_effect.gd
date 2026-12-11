class_name SafeLandingEffect
extends RelicEffect
## The first figure you flick each turn takes less knockback until your next turn.
## Main.turn_first_flicker is set by the first player flick of a turn and cleared when the next player turn starts.

## Knockback taken by that figure (0.5 = half).
@export var knockback_multiplier := 0.5


func get_knockback_taken_multiplier(figure: Figure, _source: Figure) -> float:
	var main = RunManager.combat
	if main == null or figure.team != Figure.Team.PLAYER:
		return 1.0
	var first = main.get("turn_first_flicker")
	return knockback_multiplier if first != null and is_instance_valid(first) and first == figure else 1.0
