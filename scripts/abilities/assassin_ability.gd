class_name AssassinAbility
extends FigureAbility
## Assassin: STAB. The first opposing figure he touches on his own side's turn is stabbed (`Figure.apply_stab`): at the start of
## each of ITS side's turns it loses `stab_rate` of its mass AND size (compounding), for `stab_turns` turns, and bleeds red while it
## moves. Below `min_radius` the figure bleeds out: it disappears and counts as Assassin's kill. Works for either side.
## Elites and bosses are immune unless `hits_bosses` (Big Game Hunter: they lose only `boss_rate`). Some bodies can never be
## stabbed (see `Figure.stab_immunity`: Wall pieces, snipers, Slime pieces, Fat Man's hands, Skull-o-tron, Trangle, Cluster,
## the Hat Man, Count Downula, Ultimate Shieldon, decoys).
## Bleed path: Bloodloss (`power_loss` per turn), Multi Stab (`multi_stab`), Killing Frenzy (`victim_knockback`).
## Hunter path: Big Game Hunter (`hits_bosses`), Repeated Assault (`stacking`), Open Wound (`unlimited`).

## Share of mass and size lost per victim turn.
@export var stab_rate := 0.10
## The same on elites and bosses (Big Game Hunter).
@export var boss_rate := 0.05
## Victim turns the stab lasts.
@export var stab_turns := 3
## A stabbed figure smaller than this radius (px) bleeds out.
@export var min_radius := 15.0
## Stab elites and bosses too.
@export var hits_bosses := false
## Flick power lost per victim turn (compounding), 0 = none.
@export var power_loss := 0.0
## Stab every figure he touches in a flick (otherwise only the first).
@export var multi_stab := false
## Knockback taken by stabbed figures (1.3 = +30%).
@export var victim_knockback := 1.0
## Stabbing a stabbed figure adds a stack (each its own rate) and refreshes the duration.
@export var stacking := false
## The stab never runs out (until the figure is gone or the fight ends).
@export var unlimited := false
## Enemy AI: bonus per figure already stabbed that the shot touches (stab pays off over time).
@export var ai_stab_bonus := 25.0

var _stabbed_this_flick := {}


## A new flick (a bonus flick or an Extra Turn flick too, not a Rally nudge) starts a new stab allowance.
func on_flicked(figure: Figure, _impulse: Vector2) -> void:
	if not figure.nudged_flick:
		_stabbed_this_flick.clear()


func on_hit(figure: Figure, other: Figure) -> void:
	if figure.knocked_off or other == null or other.knocked_off or other.team == figure.team:
		return
	var combat = RunManager.combat
	if combat == null or combat.turret_side != figure.team:
		return  # only on his own side's turn
	if not multi_stab and not _stabbed_this_flick.is_empty():
		return
	if _stabbed_this_flick.has(other.get_instance_id()):
		return
	_stabbed_this_flick[other.get_instance_id()] = true
	other.apply_stab(figure, self)


func get_ai_kill_bonus(_figure: Figure) -> float:
	return 0.0
