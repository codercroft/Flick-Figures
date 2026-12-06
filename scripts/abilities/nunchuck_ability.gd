class_name NunchuckAbility
extends FigureAbility
## Nunchuck (an act 1 elite, two of them): a medium figure joined to its partner by a stretchy rope (NunchuckRope). It flicks
## hard but has very high damping (`damping_multiplier` on the figure data), so it jolts forward and stops almost dead; the rope
## carries that momentum into the partner and whips it around in a swing. One flick per turn, alternating (the AI's normal
## no-repeat rule). Win when both are off the table. If one is knocked off, or the rope snaps, the other fights alone.
## From the Hardened Elites Ascension the flick power and the rope are a bit stronger.

## Rope rest length between the two centres (px).
@export var rope_length := 240.0
## How hard the rope pulls the pair together once it is stretched: target approach speed = stretch x this (px/s per px).
@export var rope_stiffness := 60.0
## The fastest the rope ever pulls (px/s).
@export var rope_max_pull := 1500.0
## A hit on the rope by a figure's own motion (mass x speed toward it) at or above this snaps it. A full-power Grunt flick is
## 2400, half power 1200. Player explosions snap it when their push at the rope reaches this too.
@export var snap_impulse := 1000.0
## How much of a hit comes back as a bounce when the rope does NOT snap (0.85 = a trampoline).
@export var rope_bounce := 0.85
## A swinging rope knocks a figure it sweeps with this share of the full bounce (keeps swings readable, not deadly).
@export var swing_knock := 0.5
## Share of a hit's impulse that pulls both nunchucks toward the hit point (the rope stretching).
@export var rope_pull_share := 0.25
## Hardened Elites Ascension: flick power and rope strength (snap_impulse) multipliers.
@export var hardened_power_multiplier := 1.15
@export var hardened_rope_multiplier := 1.25

var rope: NunchuckRope  # set by Main when the pair is linked
var partner: Figure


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
	return {"partner": partner, "length": rope.length, "stiffness": rope.stiffness, "max_pull": rope.max_pull}
