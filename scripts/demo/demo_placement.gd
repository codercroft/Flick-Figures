class_name DemoPlacement
extends Resource
## One figure on a demo table. `is_subject` = the figure the demo is about (the Compendium / Inventory figure); otherwise `figure`
## says what it is (usually the Grunt). Positions are in demo-table pixels ((0, 0) = top-left of the table).

@export var is_subject := false
@export var figure: FigureData
## White ring = your side, red ring = the enemy side.
@export_enum("Player", "Enemy") var team := 1
@export var position := Vector2(280.0, 200.0)
## Exact ability numbers for this figure in this demo (for example Slippery Jim's `stacks`), like EncounterEnemy.ability_values.
@export var ability_values := {}
