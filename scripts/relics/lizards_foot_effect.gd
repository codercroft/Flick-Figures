class_name LizardsFootEffect
extends RelicEffect
## Lizard's Foot: the first time you LOSE a fight (the loss that would end the run) the relic is used up and the fight starts over
## from the beginning (same rules as the Reset button: `RunManager.restart_combat`). Main asks `RunManager.lizards_foot()`.


func restarts_on_loss() -> bool:
	return true
