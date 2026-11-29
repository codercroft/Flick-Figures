class_name BrainrotConfig
extends Resource
## What the Brainrot Bros can do. Edit resources/brainrot_config.tres. Each entry of `moves` is a roster figure whose signature
## ability the Bro borrows at its normal (base-tier) numbers (taken from the figure's own ability resource).
## Supported: Blastoid (a rocket at the nearest player figure), Bombo (a small explosion), Alchemist (a Douse burst on nearby player
## figures), Juicer (a few trail pieces), Land Miner (a mine), Magnet (a Repel Pulse), Pinhead (a temporary pin behind it) and Rally
## (a nudge to its partner toward the nearest player figure).

@export var moves: Array[FigureData] = []
## While a Bro moves faster than `min_move_speed` it fires one random move every `interval` seconds.
@export var interval := 0.5
@export var min_move_speed := 80.0
## Safety net: at most this many moves per flick of that Bro (reset when it flicks or a new round starts), so a slide can never go on forever.
@export var max_moves_per_flick := 10
## Juicer move: how many trail pieces it lays (spaced behind the Bro).
@export var trail_pieces := 3
## How long the little icon of the move stays above the Bro (seconds).
@export var icon_seconds := 1.2
@export var ring_color := Color(1.0, 0.45, 0.8)
