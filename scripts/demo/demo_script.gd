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
