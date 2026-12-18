class_name FatHandAbility
extends FigureAbility
## One of Fat Man's hands (a very heavy ENEMY figure, see FatHand / FatMan). It is drawn as a hand, and while it holds a
## player figure, a hard enough hit from a player figure on the player's turn makes it drop the figure.

## A player figure's closing speed (px/s) that makes the hand drop what it holds.
@export var drop_hit_speed := 800.0
@export var skin_color := Color(0.96, 0.76, 0.62)
@export var outline_color := Color(0.62, 0.38, 0.3)

## Set by FatMan when it spawns the hand (runtime only).
var hand  # the FatHand (untyped: the scripts would load each other)


func draws_own_body(_figure: Figure) -> bool:
	return true


func draws_own_label(_figure: Figure) -> bool:
	return true


func draw_body(figure: Figure) -> void:
	var radius := figure.radius
	var limp: bool = hand != null and hand.limp
	figure.draw_circle(Vector2.ZERO, radius, skin_color)
	var ring := Figure.ENEMY_RING
	figure.draw_arc(Vector2.ZERO, radius, 0.0, TAU, 32, outline_color, 6.0, true)
	figure.draw_arc(Vector2.ZERO, radius + 5.0, 0.0, TAU, 32, ring, 3.0, true)  # (the red enemy ring: it can be knocked off)
	var curl := 0.55 if (hand != null and hand.is_holding()) else (0.15 if limp else 1.0)
	for i in 4:  # fingers on the far side from the stomach (down), curled round the figure when holding
		var angle := deg_to_rad(40.0 + i * 33.0 + (25.0 if limp else 0.0))
		var tip := Vector2.from_angle(angle) * radius * (0.9 + 0.5 * curl)
		figure.draw_circle(tip, radius * 0.26, skin_color)
		figure.draw_arc(tip, radius * 0.26, 0.0, TAU, 12, outline_color, 4.0, true)
	if limp:
		figure.modulate = Color(0.78, 0.72, 0.78)


func on_impact(figure: Figure, other: Figure, speed: float, _point: Vector2) -> void:
	if hand == null or hand.limp or hand.dead or not hand.is_holding() or other.team != Figure.Team.PLAYER:
		return
	var combat = RunManager.combat
	if combat == null or combat.turret_side != Figure.Team.PLAYER:
		return
	if speed >= drop_hit_speed:
		hand.dropped.emit(hand)
