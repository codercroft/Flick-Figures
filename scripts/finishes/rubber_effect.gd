class_name RubberEffect
extends FigureAbility
## Rubber finish: +25% flick power.

## Extra flick power (0.25 = +25%).
@export var power_bonus := 0.25


func get_flick_power_multiplier(_figure: Figure) -> float:
	return 1.0 + power_bonus
