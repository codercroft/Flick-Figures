class_name ScalerAbility
extends FigureAbility
## Scaler starts weak (flick power 0.5x in his data) and grows for good. Every opposing figure knocked off during HIS flick
## on his own side's turn is his kill (direct hits and chain knock-offs alike, the same attribution as Bloodluster).
## Each kill multiplies his flick power by `growth_rate` (snowball, no cap). His growth lives in `Figure.growth`
## ({kills, power, mass, knock}); a deck Scaler writes it back to `RunManager.deck_scaler` on every gain (saved with the run,
## per figure). An enemy Scaler grows only inside its combat.
## Snowball path: Momentum raises `growth_rate` (earlier gains are kept), Bulk Up adds `mass_per_kill` and Heavy Hitter
## `knockback_per_kill` (flat, per kill from then on). Team Player path: Hype Man `hype_rate` (x per kill by any OTHER team
## figure while he is on the table), Lift Everyone `team_power_per_kill` and Strength in Numbers `team_knock_per_kill` (flat,
## run-wide for every player figure: `RunManager.team_power_bonus` / `team_knock_bonus`).

## Flick power multiplier per own kill (1.05 = +5%, compounding).
@export var growth_rate := 1.05
## Flat share of his base mass added per own kill (0.05 = +5%).
@export var mass_per_kill := 0.0
## Flat knockback dealt added per own kill (0.05 = +5%).
@export var knockback_per_kill := 0.0
## Flick power multiplier per kill made by another figure of his team while he is on the table (1.0 = none).
@export var hype_rate := 1.0
## Flat team flick power added per own kill (0.02 = +2%), for the rest of the run.
@export var team_power_per_kill := 0.0
## Flat team knockback dealt added per own kill (0.03 = +3%), for the rest of the run.
@export var team_knock_per_kill := 0.0
## Enemy AI: bonus per unit of knock-off chance (kills make an enemy Scaler stronger).
@export var ai_kill_bonus := 60.0
@export var text_color := Color(0.4, 0.95, 0.5)

var _mass_ready := false


func get_flick_power_multiplier(figure: Figure) -> float:
	return float(figure.growth.power)


func get_dealt_knockback_bonus(figure: Figure, _other: Figure) -> float:
	return float(figure.growth.knock)


func get_ai_kill_bonus(_figure: Figure) -> float:
	return ai_kill_bonus


func on_physics_process(figure: Figure, _delta: float) -> void:
	if not _mass_ready:
		_mass_ready = true
		figure.mass *= 1.0 + float(figure.growth.mass)  # (restored growth: the mass is still the base mass here)


func on_kill_made(figure: Figure, _victim: Figure) -> void:
	var g: Dictionary = figure.growth
	g.kills = int(g.kills) + 1
	g.power = float(g.power) * growth_rate
	var parts: PackedStringArray = ["+%d%% POWER" % roundi((growth_rate - 1.0) * 100.0)]
	if mass_per_kill > 0.0:
		var old := 1.0 + float(g.mass)
		g.mass = float(g.mass) + mass_per_kill
		figure.mass *= (1.0 + float(g.mass)) / old
		parts.append("+%d%% MASS" % roundi(mass_per_kill * 100.0))
	if knockback_per_kill > 0.0:
		g.knock = float(g.knock) + knockback_per_kill
		parts.append("+%d%% KNOCKBACK" % roundi(knockback_per_kill * 100.0))
	figure.show_popup(" ".join(parts), text_color)
	if figure.team == Figure.Team.PLAYER:
		var team_parts: PackedStringArray = []
		if team_power_per_kill > 0.0:
			RunManager.team_power_bonus += team_power_per_kill
			team_parts.append("+%d%% POWER" % roundi(team_power_per_kill * 100.0))
		if team_knock_per_kill > 0.0:
			RunManager.team_knock_bonus += team_knock_per_kill
			team_parts.append("+%d%% KNOCKBACK" % roundi(team_knock_per_kill * 100.0))
		if not team_parts.is_empty():
			figure.show_popup("TEAM " + " ".join(team_parts), Color(0.5, 0.85, 1.0))
		RunManager.commit_growth(figure.deck_slot, g)


func on_team_kill(figure: Figure, killer: Figure, _victim: Figure) -> void:
	if hype_rate <= 1.0 or killer == figure or figure.knocked_off:
		return
	figure.growth.power = float(figure.growth.power) * hype_rate
	figure.show_popup("+%d%% POWER" % roundi((hype_rate - 1.0) * 100.0), text_color)
	if figure.team == Figure.Team.PLAYER:
		RunManager.commit_growth(figure.deck_slot, figure.growth)


func draw_overlay(figure: Figure) -> void:
	if int(figure.growth.kills) == 0:
		return
	var font := UiStyle.ui_font()
	figure.draw_string(font, Vector2(-figure.radius, -figure.radius - 14.0), "x%.2f" % float(figure.growth.power),
			HORIZONTAL_ALIGNMENT_CENTER, figure.radius * 2.0, UiStyle.ts_capped(26), text_color)
