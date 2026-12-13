class_name ScapegoatEffect
extends RelicEffect
## At the start of each combat a light decoy (not a real figure) spawns near the enemy figures and draws their shots.
## Main._spawn_decoy builds it: it is a player-side Figure that never flicks, pays no income and does not count for losing.

## Mass of the decoy.
@export var decoy_mass := 0.5


func get_decoy_mass() -> float:
	return decoy_mass
