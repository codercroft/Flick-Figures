class_name DemoScript
extends Resource
## A figure's demo: a tiny table, who stands where, and a timed list of actions. It is played by DemoStage inside a small
## SubViewport with the real figures, abilities and physics, and it restarts every `loop_seconds` with a quick fade.
## Files live in resources/demos/<figure file name>.tres (see DemoLibrary). To change a demo, edit the file.

## Size of the demo table (px). Figures keep their normal size, so keep it small and the figures few.
@export var arena_size := Vector2(560.0, 400.0)
## The demo restarts this many seconds after it starts (4-6 is nice).
@export_range(2.0, 10.0) var loop_seconds := 5.0
@export var placements: Array[DemoPlacement] = []
@export var actions: Array[DemoAction] = []
## Optional floor layout (walls, pins, patches) in table pixels.
@export var arena: ArenaData
## A one-line caption under the demo ("Bombo explodes on its first hit").
@export var caption := ""

## --- Boss demos (resources/demos/boss_<boss file name>.tres) ---
## A solid wall along the top edge (BossData.back_wall).
@export var back_wall := false
## Glass panels along the back and sides (The Expandler): `glass_hits` hits break one.
@export var glass_edges := false
@export var glass_hits := 3
## The Mad Creator's box around placement `creator_actor` (it is moved to the middle of the box).
@export var creator_box := false
@export var creator_actor := 0
## Fat Man: a stomach (needing `fat_hits` hits) and two hands, which join the figures after the placements (the left hand is
## placement number `placements.size()`, the right hand the next one).
@export var fat_man := false
@export var fat_hits := 7
## > 0: every wall of the box has this much health in the demo (so a gentle flick can break one).
@export var creator_wall_health := 0.0
