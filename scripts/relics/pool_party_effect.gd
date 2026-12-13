class_name PoolPartyEffect
extends RelicEffect
## Doused enemies take extra knockback (on top of the Douse itself).

@export var knockback_multiplier := 1.2


func get_doused_enemy_knockback_multiplier() -> float:
	return knockback_multiplier
