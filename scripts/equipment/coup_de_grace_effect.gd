class_name CoupDeGraceEffect
extends FigureAbility
## Coup de Grace (Rare): if the wearer makes the FINAL kill of a combat, there is a `chance` it levels up: its next upgrade tier is
## offered on the reward screen (its locked path continues by itself; with no path yet, or two open paths, you choose). Nothing if
## it can take no more upgrades.

## Chance that the final kill levels the wearer up.
@export var chance := 0.5


func on_final_kill(figure: Figure) -> void:
	if figure.team != Figure.Team.PLAYER or figure.deck_slot < 0 or SandboxSetup.active:
		return
	if not RunManager.can_upgrade(figure.deck_slot) or randf() >= chance:
		return
	RunManager.add_coup_level_up(figure.deck_slot)
	figure.show_popup("COUP DE GRACE! Level up!", Color(1.0, 0.82, 0.2))
