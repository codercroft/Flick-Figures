class_name NunchuckAbility
extends FigureAbility
## Nunchuck (an act 1 elite, two of them): a medium figure joined to its partner by a stretchy rope (NunchuckRope). It flicks
## hard but has very high damping (`damping_multiplier` on the figure data), so it jolts forward and stops almost dead; the rope
## carries that momentum into the partner and whips it around in a swing. One flick per turn, alternating (the AI's normal
## no-repeat rule). While a Nunchuck flicks, its PARTNER turns slidy (`slidy_damping`) for the swing, so the rope whips it round
## in a wide arc; damping returns after `swing_seconds` once everything rests (hard cap `max_swing_seconds`). Win when both are off the table. The rope has HEALTH (like Duwall's shell): hits and explosions wear it down and it snaps
## when it is used up; a hit that does not snap it is slingshotted back out hard. Once the rope is gone each Nunchuck turns light
## and slippery (`snapped_mass_multiplier`, `snapped_damping_multiplier`), so they are knocked far and easy to finish off.
## From the Hardened Elites Ascension the flick power and the rope are a bit stronger.

## Rope rest length between the two centres (px).
@export var rope_length := 360.0
## How hard the rope pulls the pair together once it is stretched: target approach speed = stretch x this (px/s per px).
@export var rope_stiffness := 60.0
## The fastest the rope ever pulls (px/s).
@export var rope_max_pull := 1500.0
## The rope's health. A player figure hitting it adds (its mass x its own speed toward the rope) x `hit_damage_scale`; a player
## explosion adds its push at the rope x `explosion_damage_scale`. A full-power Grunt flick deals about 4400, so roughly 2
## strong hits (or 3-4 weaker ones) snap it.
@export var rope_health := 8000.0
@export var hit_damage_scale := 1.85
@export var explosion_damage_scale := 3.0
## How much of a hit comes back as a bounce when the rope does NOT snap (1.4 = a slingshot: out at 1.4x the speed it came in),
## and the fastest a slingshotted figure may leave (px/s).
@export var rope_bounce := 1.4
@export var slingshot_max_speed := 2800.0
## Once the rope is gone each Nunchuck's mass and linear damping are multiplied by these (light and slippery: knocked far).
@export var snapped_mass_multiplier := 0.35
@export var snapped_damping_multiplier := 0.25
## A swinging rope knocks a figure it sweeps with this share of the full bounce (keeps swings readable, not deadly).
@export var swing_knock := 0.5
## Share of a hit's impulse that pulls both nunchucks toward the hit point (the rope stretching).
@export var rope_pull_share := 0.25
## SLIDY SWING: while a Nunchuck flicks, its PARTNER (the one not flicking) gets this very low linear damping, so the rope whips
## it around in a full swing that can reach player figures. The flicking one keeps its normal physics.
@export var slidy_damping := 0.05
## The swing lasts at least this long (s); the partner's damping is restored once that time is up AND everything else has
## settled, or at the latest after `max_swing_seconds` (so a turn can never hang on a swing that would orbit forever).
@export var swing_seconds := 1.8
@export var max_swing_seconds := 3.0
## Hardened Elites Ascension: flick power and rope strength (rope_health) multipliers.
@export var hardened_power_multiplier := 1.15
@export var hardened_rope_multiplier := 1.25

var rope: NunchuckRope  # set by Main when the pair is linked
var partner: Figure


## This Nunchuck flicked: its partner turns slidy for the swing (a nudge from Rally does not count as a flick).
func on_flicked(figure: Figure, _impulse: Vector2) -> void:
	if figure.nudged_flick or rope == null or not is_instance_valid(rope) or not rope.is_intact():
		return
	rope.begin_swing(figure)


func setup_body(figure: Figure) -> void:
	if RunManager.asc(RunManager.config.ascension.level_elites):
		if figure.data == figure.base_data:
			figure.data = figure.data.duplicate() as FigureData  # (never change the shared resource)
		figure.data.flick_power_multiplier *= hardened_power_multiplier


## The rope strength multiplier of this combat (Hardened Elites).
func rope_strength() -> float:
	return hardened_rope_multiplier if RunManager.asc(RunManager.config.ascension.level_elites) else 1.0


func get_ai_nunchuck(figure: Figure) -> Dictionary:
	if rope == null or not is_instance_valid(rope) or rope.is_snapped() or partner == null or not is_instance_valid(partner) or partner.knocked_off:
		return {}
	return {"partner": partner, "length": rope.length, "stiffness": rope.stiffness, "max_pull": rope.max_pull,
			"slidy_damping": slidy_damping, "swing_seconds": swing_seconds}
