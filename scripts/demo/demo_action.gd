class_name DemoAction
extends Resource
## One scripted step of a demo, run `time` seconds after the loop starts.
##  FLICK: placement `actor` flicks toward `target_actor`'s current spot (or the point `target`). `power` 0 = automatic: just
##         enough to arrive with `arrive_speed` (a gentle tap); otherwise a fraction (0-1) of a full-power flick.
##  TAP: tap the table at `target` (or at `target_actor`'s spot): Pinhead's pin, Alchemist's zone, Engineer's turret, Blastoid's
##       rocket, Cluster's toss, Ghost's teleport... (the same code as the real game's tap).
##  TAP_SELF: tap the actor itself (Magnet's Collapse, Absorber's Spit...).
##  SPRAY_START / SPRAY_END: Spitter sprays toward `target` (or `target_actor`).
##  REVERSE: Wikka Wat reverses its own movement (`direction` is optional; zero = straight back).
##  CREEP (bosses): the actor creeps one step toward the deck, like The Wall after an enemy turn (actor -1 = every creeper).
##  ENEMY_TURN_DONE (bosses): one enemy turn is counted as finished (The Expandler's aura grows).
##  FAT_GRAB (Fat Man): his nearest hand grabs the placement `actor` (a player figure).

enum Kind { FLICK, TAP, TAP_SELF, SPRAY_START, SPRAY_END, REVERSE, CREEP, ENEMY_TURN_DONE, FAT_GRAB }

@export var time := 0.5
@export var kind := Kind.FLICK
## Index of the placement that acts.
@export var actor := 0
## The point aimed at, in demo-table pixels (used when `target_actor` is -1).
@export var target := Vector2.ZERO
## Aim at this placement's current position instead (-1 = use `target`).
@export var target_actor := -1
## FLICK: 0 = automatic, else a fraction of a full flick.
@export_range(0.0, 1.0) var power := 0.0
## FLICK with automatic power: the speed (px/s) it should still have when it reaches the target.
@export var arrive_speed := 380.0
