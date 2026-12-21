class_name GreedyGusAbility
extends FigureAbility
## Greedy Gus: a Grunt that can take the endless upgrade "Greed" (`FigureData.greed_factor`, 1.25) any number of times. Every level
## multiplies his mass, flick power and knockback dealt (which all START at x0.7 of a Grunt) by that factor (compounding); his size never changes. The level lives in
## the deck slot's growth ({kills} = level, power / mass / knock = the matching multipliers, see `RunManager.apply_greed`), so it is
## saved with the run and an exact team copy keeps it. Same plumbing as Scaler's growth. Only the PLAYER's deck figure can take Greed.

## Color of the small "x7" level badge.
@export var badge_color := Color(0.95, 0.8, 0.25)

## Knockback dealt before any Greed (x0.7); each Greed level multiplies it by the growth factor.
@export var base_knockback := 0.7

var _mass_ready := false


func get_flick_power_multiplier(figure: Figure) -> float:
	return float(figure.growth.power)


func get_dealt_knockback_bonus(figure: Figure, _other: Figure) -> float:
	return base_knockback * (1.0 + float(figure.growth.knock)) - 1.0  # (growth.knock = total - 1; as a bonus over x1)


func on_physics_process(figure: Figure, _delta: float) -> void:
	if not _mass_ready:
		_mass_ready = true
		figure.mass *= 1.0 + float(figure.growth.mass)  # (the growth is restored: the mass is still the base mass here)


func draw_overlay(figure: Figure) -> void:
	var level := int(figure.growth.kills)
	if level <= 0:
		return
	var font := ThemeDB.fallback_font
	figure.draw_string(font, Vector2(-figure.radius, -figure.radius - 10.0), "x%d" % level, HORIZONTAL_ALIGNMENT_CENTER,
			figure.radius * 2.0, UiStyle.ts_capped(26), badge_color)
