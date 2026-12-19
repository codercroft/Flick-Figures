class_name HatManAbility
extends FigureAbility
## The Hat Man (a stranger in a fedora): an independent heavy figure that is on neither side's win condition. Once per player
## flick cycle (Main calls `Main.hat_man_move()` when a new cycle starts) he makes one slow move: a gentle push toward the
## nearest opposing figure (hostile: the nearest player figure; ally: the nearest enemy). He never flicks. Whatever he touches
## is launched: his knockback dealt is `knockback_multiplier` times normal.

## Total knockback dealt (3 = three times a normal hit).
@export var knockback_multiplier := 3.0
## The speed (px/s) of his slow move. With his damping he slides about `move_speed / 1.5` px.
@export var move_speed := 240.0


func get_dealt_knockback_bonus(_figure: Figure, _other: Figure) -> float:
	return knockback_multiplier - 1.0
