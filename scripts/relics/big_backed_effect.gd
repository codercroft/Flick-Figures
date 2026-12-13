class_name BigBackedEffect
extends RelicEffect
## Every player figure gets more mass (applied when it spawns, through the stat scale).

@export var mass_multiplier := 1.1


func get_player_mass_multiplier() -> float:
	return mass_multiplier
