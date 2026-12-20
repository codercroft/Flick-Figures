class_name EnergizerAbility
extends FigureAbility
## Every allied figure Energizer hits during its own flick is recharged: it is back in the flick cycle (it can flick again, even
## if it already flicked), shown by a spark. An enemy Energizer does the same for enemies.
## Charge path: Always On (`always_on`: allies it hits on ANY turn, e.g. when it is knocked into them), Overcharge
## (`ally_power_multiplier` 2: a recharged ally's next flick has x2 flick power, stacking: hit twice = x4), Self Powered
## (`self_bonus_flick`: the first time each turn it hits an ally it gets a bonus flick that turn).
## Support path: Power Up (`power_up_strength` 1.5: an ally it touches gets the Glow in the Dark finish's strength boost for the
## rest of the combat, separate from the finish slot so it stacks), Fortify (`ally_taken_multiplier` 0.5: that ally takes half
## knockback for one turn), Instant Recharge (`instant_recharge`: the ally can flick again right now, this turn).

## Allies it hits on any turn, not just during its own flick.
@export var always_on := false
## Overcharge: multiplies the recharged ally's flick power on its next flick (1 = off); hitting it again multiplies again.
@export var ally_power_multiplier := 1.0
## Self Powered: a bonus flick for Energizer the first time each of its side's turns it hits an ally.
@export var self_bonus_flick := false
## Power Up: the ability-strength boost an ally keeps for the combat (the Glow in the Dark finish is 1.5; 1 = off).
@export var power_up_strength := 1.0
## Fortify: knockback taken by the ally for one turn (0.5 = half; 1 = off).
@export var ally_taken_multiplier := 1.0
## Instant Recharge: the recharged ally gets a flick immediately.
@export var instant_recharge := false

var _flicking := false
var _self_bonus_used := false


func on_flicked(_figure: Figure, _impulse: Vector2) -> void:
	_flicking = true


func on_stopped(_figure: Figure) -> void:
	_flicking = false


func on_turn_ended(_figure: Figure) -> void:
	_self_bonus_used = false


func on_hit(figure: Figure, other: Figure) -> void:
	if other.knocked_off or figure.knocked_off or other.team != figure.team or other == figure:
		return
	if not _flicking and not always_on:
		return
	var combat = RunManager.combat
	if combat == null:
		return
	combat.recharge_figure(other)
	if ally_power_multiplier > 1.0:
		other.charge_power *= ally_power_multiplier
	if power_up_strength != 1.0:
		other.apply_power_up(power_up_strength)
	if ally_taken_multiplier < 1.0:
		other.temp_taken = minf(other.temp_taken, ally_taken_multiplier)
		other.temp_taken_team = other.team
	if instant_recharge:
		combat.grant_bonus_flick(other)
	if self_bonus_flick and not _self_bonus_used and combat.turret_side == figure.team:
		_self_bonus_used = true
		combat.grant_bonus_flick(figure)
		figure.show_popup("Self powered!", Color(1.0, 0.95, 0.4))
	SparkEffect.spawn(other.get_parent(), other.position)
	other.show_popup("Recharged!", Color(1.0, 0.95, 0.4))


func recharges_first_ally(_figure: Figure) -> bool:
	return true
