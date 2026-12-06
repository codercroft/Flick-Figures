class_name EncounterEnemy
extends Resource
## One kind of enemy in a named encounter: a figure, how many of it, and optional stat boosts.
## The boosts stack on top of the act's difficulty multipliers.

@export var figure: FigureData
@export var count := 1
## Where each copy starts, in board space ((0, 0) = top-left of the board, y grows toward the player's
## deck, enemies live in the top half). Missing entries (or none) use the normal spread-out row.
@export var positions: Array[Vector2] = []
## With 2+ `positions` and count 1: use ONE of them, picked at random each combat (Count Downula's Land Miner: left or right bottom corner).
@export var random_position_choice := false
## Start at a random free spot on the enemy side instead of `positions` (The Invisible Guy).
@export var random_spot := false
## Equipment every copy of this enemy always carries (on top of nothing else: it replaces the random roll).
@export var equipment: EquipmentData
## A finish and an upgrade every copy always carries: `upgrade_path` (0 = A, 1 = B, -1 none) up to `upgrade_tier`
## (Glue Gang's Sticky tier 1).
@export var finish: FinishData
@export var upgrade_path := -1
@export var upgrade_tier := 0
## From the Hardened Elites Ascension up the forced upgrade is this tier instead (0 = no change). Bomb Duo: tier 3.
@export var ascended_upgrade_tier := 0
@export_group("Boosts")
@export var mass_multiplier := 1.0
@export var flick_power_multiplier := 1.0
@export var accuracy_multiplier := 1.0
## Added to the figure's bounce (Godot caps the total at 1).
@export var bounce_bonus := 0.0
## Multiplies the figure's ability numbers (radius, pull, bounce...): same list as Glow-in-the-dark.
@export var ability_strength := 1.0
## Size (radius) multiplier: Big Brother's oversized Duwall.
@export var size_multiplier := 1.0
## Exact ability values to set on every copy, by property name (Big Brother: {"shell_strength": 16000.0}).
@export var ability_values := {}


## The boost as a stat-scale dictionary (what Figure.setup reads).
func boost() -> Dictionary:
	return {"mass": mass_multiplier, "power": flick_power_multiplier, "accuracy": accuracy_multiplier,
			"bounce": bounce_bonus, "ability": ability_strength, "size": size_multiplier, "ability_values": ability_values}
