class_name WizardAbility
extends FigureAbility
## The Evil Wizard (a unique act 3 elite). Each enemy turn he takes THREE actions in order (Main drives them): 1 MOVE (a normal AI
## flick of himself), 2 SUMMON (a random Grunt, Speedo or Powerhouse next to him, never more than `max_summons` alive; each
## summon flicks once on later enemy turns), 3 CURSE (on the player's strongest figure, 50/50: strip all its upgrades, equipment and
## finish for this combat, or turn it into a random plain Common figure for this combat; both revert after the fight because the
## deck itself is never touched). The fight is won when he is knocked off (the summons vanish).

## Figures he can summon (one at random).
@export var summon_pool: Array[FigureData] = []
## At most this many summons alive at once.
@export var max_summons := 4
## Chance the curse strips gear (otherwise it transforms). A target with nothing to strip is transformed instead.
@export_range(0.0, 1.0) var strip_chance := 0.5
## Distance from his edge at which a summon appears.
@export var summon_gap := 40.0
@export var summon_color := Color(0.7, 0.5, 1.0)
@export var strip_color := Color(1.0, 0.55, 0.2)
@export var transform_color := Color(0.4, 0.9, 0.6)


## How strong a player figure looks to the Wizard: rarity, upgrade tiers, gear and weight.
static func strength_of(figure: Figure) -> float:
	var score := float(figure.data.rarity) * 3.0 + figure.mass * 0.5
	score += float(maxi(figure.upgrade_state.y, 0)) * 2.0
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
