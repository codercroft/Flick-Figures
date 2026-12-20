class_name TianTianAbility
extends FigureAbility
## Tian Tian: the first OPPOSING figure he hits during a flick (on his own side's turn) triggers a cinematic (TianCinematic, played
## by Main.play_tian). Base: he vanishes off screen, then SMASHES back into that figure from outside the table, flying straight
## through walls and pins, as hard as a Powerhouse, and lands where he hit. Works for either side; the only path is
## Spirit of the Deer (replaces the smash: a deer spirit charges through the board twice, slamming every opposing figure in its
## way), Tiger Spirit (after the deer a tiger claws outward from the middle of the board) and Light God (before the deer, every
## opposing figure shrinks 30% for the combat; bosses and boss pieces are skipped). All the numbers are exports here.

## Base smash: the push the target gets (a Powerhouse flick: 2x a full-power Grunt's ~2000).
@export var smash_impulse := 4000.0
## Base smash: seconds the target is left to fly from the first hit before he comes back.
@export var smash_delay := 0.35
## Base smash: how far off the table he starts his run (px behind the target, along the hit direction).
@export var approach_distance := 1800.0
## Base smash: seconds he spends flying in.
@export var smash_flight := 0.2

## Spirit of the Deer (tier 1): replaces the smash with the deer's two charges.
@export var deer := false
@export var deer_impulse := 3200.0
## Half the width of the deer's path (px, plus the figure's own radius).
@export var deer_radius := 190.0
@export var deer_seconds := 0.8
## Tiger Spirit (tier 2): after the deer, claws knock every opposing figure away from the middle of the board.
@export var tiger := false
@export var tiger_impulse := 4200.0
## Light God (tier 3): before the deer, every opposing figure shrinks to this share of its size and mass for the combat.
@export var light_god := false
@export var shrink_factor := 0.7
## Speed of every wait and animation (1 = as designed; tests use a big number).
@export var pace := 1.0

var _armed := false  # from his own flick until he stops; the trigger is once per flick


func on_flicked(figure: Figure, _impulse: Vector2) -> void:
	_armed = not figure.nudged_flick  # (a Rally nudge is not his flick)


func on_stopped(_figure: Figure) -> void:
	_armed = false


func on_hit(figure: Figure, other: Figure) -> void:
	if not _armed or figure.knocked_off or other == null or other.knocked_off or other.team == figure.team or other.held or other.inert:
		return
	var combat = RunManager.combat
	if combat == null or combat.turret_side != figure.team or not combat.has_method("play_tian"):
		return  # only on his own side's turn, in a real combat (not a demo or a minigame)
	_armed = false
	combat.play_tian(figure, other, self)
