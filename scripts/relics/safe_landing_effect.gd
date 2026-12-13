class_name SafeLandingEffect
extends RelicEffect
## The first figure you flick in each COMBAT takes less knockback during the enemy's first turn after that flick.
## Main.combat_first_flicker / first_flick_window: set by the first player flick of the combat, closed when the next player turn starts.

## Knockback taken by that figure (0.5 = half).
@export var knockback_multiplier := 0.5


func get_knockback_taken_multiplier(figure: Figure, _source: Figure) -> float:
	var main = RunManager.combat
	if main == null or figure.team != Figure.Team.PLAYER or not main.get("first_flick_window"):
		return 1.0
	var first = main.get("combat_first_flicker")
	return knockback_multiplier if first != null and is_instance_valid(first) and first == figure else 1.0
