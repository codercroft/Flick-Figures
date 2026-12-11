class_name WizardAbility
extends FigureAbility
## The Evil Wizard (a unique act 2 elite). He stays where he is and goes first. Each enemy turn (Main._wizard_turn drives it): (0) only
## when he is within `edge_margin` of a table edge he flicks himself `edge_move_distance` away from it, then 1 DEMOTE (the player's
## strongest figure becomes a random plain Common figure for this combat), 2 SUMMON (a Grunt, Speedo or Powerhouse next to him, never
## more than `max_summons` alive: at the cap he skips the summon but still demotes) and 3 every living summon, the new one included,
## flicks once. The fight is won when he is knocked off (the summons vanish). The deck itself is never touched.

## Figures he can summon (one at random).
@export var summon_pool: Array[FigureData] = []
## At most this many summons alive at once.
@export var max_summons := 4
## He only flicks himself when his body is within this many px of a table edge (and then only to move away from it).
@export var edge_margin := 140.0
## How far (px) that edge flick carries him.
@export var edge_move_distance := 240.0
## Distance from his edge at which a summon appears.
@export var summon_gap := 40.0
@export var summon_color := Color(0.7, 0.5, 1.0)
@export var strip_color := Color(1.0, 0.55, 0.2)  # (only the no-Common-form fallback strips gear)
@export var transform_color := Color(0.4, 0.9, 0.6)


## How strong a player figure looks to the Wizard: rarity, upgrade tiers, gear and weight.
static func strength_of(figure: Figure) -> float:
	var score := float(figure.data.rarity) * 3.0 + figure.mass * 0.5
	score += float(RunManager.state_total(figure.upgrade_state)) * 2.0
	if figure.equipment != null:
		score += 2.0
	if figure.finish != null:
		score += 1.0
	return score


## True if there is anything to strip from this figure.
static func has_gear(figure: Figure) -> bool:
	return figure.equipment != null or figure.finish != null or figure.upgrade_state.y > 0


func draw_overlay(figure: Figure) -> void:
	# A little pointed hat so he reads as the Wizard.
	var top := Vector2(0.0, -figure.radius - 38.0)
	figure.draw_colored_polygon(PackedVector2Array([top, Vector2(-26.0, -figure.radius + 4.0), Vector2(26.0, -figure.radius + 4.0)]), Color(0.35, 0.2, 0.6))
	figure.draw_circle(top + Vector2(0.0, 4.0), 6.0, Color(1.0, 0.85, 0.3))
