class_name SmokeScreenEffect
extends RelicEffect
## For the enemy's first turns of each combat every enemy shot has extra aim error.

## How many enemy turns it lasts.
@export var turns := 3
## Extra aim error (degrees, either way), like Lucky Charm on every figure.
@export var aim_error_degrees := 15.0


func get_enemy_aim_error_degrees(main) -> float:
	return aim_error_degrees if main.enemy_turn_number() <= turns else 0.0
