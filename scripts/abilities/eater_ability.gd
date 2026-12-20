class_name EaterAbility
extends FigureAbility
## Eats any figure (either team) it touches that is smaller than it: the eaten figure is removed (it counts as
## knocked off) and Eater grows, its radius and mass increasing in proportion to what it ate, up to caps.
## Bosses and boss pieces (FigureData.uneatable) can never be eaten.

## Share of the eaten figure's AREA added to Eater's area (its radius grows with the square root).
@export var area_gain := 0.6
## Share of the eaten figure's mass added to Eater's mass.
@export var mass_gain := 0.7
## Eater never grows past these.
@export var max_radius := 110.0
@export var max_mass := 4.0
## The Collector elite sets this: the enemy AI feeds Eater its own smaller teammates to grow.
@export var feeds_on_allies := false
## Appetite path: +$ per meal (the player's side). Big Eater: knockback taken from figures with LESS mass than Eater is multiplied
## by this (0.5 = half; 1 = off). Insatiable: eating during its own flick earns a bonus flick at `bonus_power_decay` x flick power,
## and that factor halves again with every further bonus flick in the same turn.
@export var meal_money := 0
@export var light_hit_taken := 1.0
@export var insatiable := false
@export var bonus_power_decay := 0.5
## Digest path: Full of Energy (+x flick power per figure eaten this combat), Cannibal (+x knockback dealt per FRIENDLY figure
## eaten this combat), and it can eat boss minions (medium / small slimes, Skull Balls...).
@export var meal_power := 0.0
@export var friendly_meal_knockback := 0.0
@export var eat_minions := false

var _meals := 0
var _friendly_meals := 0
var _flicks_this_turn := 0  # flicks Eater took this turn (a bonus flick has more than 0 before it)
var _ate_this_turn := false


func on_hit(figure: Figure, other: Figure) -> void:
	var too_big := other.radius >= figure.radius
	var protected: bool = other.data.uneatable and not (eat_minions and not other.data.boss_body)
	if figure.knocked_off or other.knocked_off or too_big or protected:
		return
	var combat = RunManager.combat
	if combat == null:
		return
	combat.force_knock_off(other)
	_meals += 1
	if other.team == figure.team:
		_friendly_meals += 1
	if insatiable and combat.turret_side == figure.team and combat._flicker == figure:  # eaten during its own flick: a bonus flick
		_ate_this_turn = true
		combat.grant_bonus_flick(figure)
	if meal_money > 0 and figure.team == Figure.Team.PLAYER:
		RunManager.money += meal_money
	var new_radius := minf(sqrt(figure.radius * figure.radius + area_gain * other.radius * other.radius), max_radius)
	var new_mass := minf(figure.mass + mass_gain * other.mass, max_mass)
	figure.set_size(new_radius, new_mass)
	figure.show_popup("Munch!", Color(1.0, 0.6, 0.4))


## Sprite state: ate 0 / 1 / 2 or more.
func get_sprite_state(_figure: Figure) -> int:
	return mini(_meals, 2)


func eats_smaller(_figure: Figure) -> bool:
	return true


func wants_ally_food(_figure: Figure) -> bool:
	return feeds_on_allies


func get_dealt_knockback_bonus(_figure: Figure, _other: Figure) -> float:
	return friendly_meal_knockback * _friendly_meals


func on_flicked(figure: Figure, _impulse: Vector2) -> void:
	if not figure.nudged_flick:  # (a Rally nudge is not a real flick)
		_flicks_this_turn += 1


func on_turn_ended(_figure: Figure) -> void:
	_flicks_this_turn = 0
	_ate_this_turn = false


## Full of Energy: +x per figure eaten. Insatiable: a bonus flick (the 2nd, 3rd... flick of the turn after a meal) is weaker.
func get_flick_power_multiplier(_figure: Figure) -> float:
	var power := 1.0 + meal_power * _meals
	if insatiable and _ate_this_turn and _flicks_this_turn >= 1:
		power *= pow(bonus_power_decay, _flicks_this_turn)
	return power


## Big Eater: half knockback from figures lighter than Eater.
func get_knockback_multiplier(figure: Figure, source: Figure) -> float:
	if light_hit_taken < 1.0 and source != null and source.mass < figure.mass:
		return light_hit_taken
	return 1.0
