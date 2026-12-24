class_name BummerAbility
extends FigureAbility
## Average figure with a very small aura (drawn faintly). When an OPPOSING figure is inside it at the moment
## its side goes to flick it, control is taken away ("Bummed out!") and the figure instead takes a shot
## chosen by the enemy AI with inverted goals: knock ITSELF off the table and hit its own teammates on the
## way (see EnemyAI.choose_takeover). The takeover counts as that figure's flick for the cycle.
## A figure counts as inside when its body touches the aura circle.

## Radius (px) of the aura from the Bummer's center (180: about 3x its own radius of 60).
@export var aura_radius := 180.0
## Gloom path: takeover shots deal this much more knockback (0.25 = +25%), and a taken-over figure stays bummed for
## this many more flicks after it leaves the aura.
@export var takeover_knockback_bonus := 0.0
@export var linger_flicks := 0
## Downer path: Turncoat (`turncoat`): opposing figures inside the aura become valid TARGETS for their own side's other figures (the
## enemy AI scores knocking them off like knocking off one of yours). Painful Gloom: they take this much more knockback (1.25 = +25%).
## Friendly Fire (`friendly_fire`): they are ALWAYS targeted first, before any of your figures, when a shot at one exists.
@export var turncoat := false
@export var enemy_knockback_taken := 1.0
@export var friendly_fire := false


func get_bummer_stats(_figure: Figure) -> Dictionary:
	return {"radius": aura_radius, "knockback": takeover_knockback_bonus, "linger": linger_flicks,
			"turncoat": 2 if friendly_fire else (1 if turncoat else 0)}


func get_enemy_aura(_figure: Figure) -> Dictionary:
	if is_equal_approx(enemy_knockback_taken, 1.0):
		return {}
	return {"radius": aura_radius, "flick": 1.0, "knockback": enemy_knockback_taken}
