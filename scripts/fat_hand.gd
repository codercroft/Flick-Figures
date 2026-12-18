class_name FatHand
extends RefCounted
## One of Fat Man's hands. The body is a real, very heavy ENEMY figure (`figure`, data `fat_hand.tres`, ability FatHandAbility):
## it sits where it is between turns, so it can be pushed and, with enough force, KNOCKED OFF the table. FatMan moves it (kinematic,
## not solid) to grab and throw. While it holds a figure, a hard enough hit from a player figure makes it drop the figure.
## Knock both hands off and Fat Man falls (see FatMan).

signal dropped(hand: FatHand)

var figure  # the hand's Figure (untyped on purpose: typed, the Figure <-> ability <-> hand scripts load each other)
var radius := 62.0
## Where it set off from for the current grab or throw (the hand carries the figure back here).
var home := Vector2.ZERO
var held  # the player Figure it holds (untyped, see above)
var limp := false  # phase 2: it hangs there, does nothing, but stays solid
var dead := false  # knocked off the table (gone for good)
var last_inside := Vector2.ZERO  # the last place its center was on the table (a held figure is dropped there when it dies)

## The hand's position (moving it also teleports the physics body).
var global_position: Vector2:
	get:
		return figure.global_position if is_instance_valid(figure) else last_inside
	set(value):
		if is_instance_valid(figure):
			figure.teleport_to(value)


func bind(body) -> void:
	figure = body
	radius = body.radius
	last_inside = body.global_position
	home = body.global_position
	if "hand" in body.ability:  # (FatHandAbility; not typed here: the two scripts would load each other)
		body.ability.hand = self


func is_alive() -> bool:
	return not dead and is_instance_valid(figure) and not figure.knocked_off


## Solid = a normal heavy figure (bounces things, can be pushed). Not solid while it reaches out, so it never shoves the figure it
## grabs: it is then a kinematic body that FatMan moves.
func set_solid(solid: bool) -> void:
	if not is_instance_valid(figure) or limp:
		return
	if solid:
		figure.freeze = false
		figure._update_collision()
	else:
		figure.freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC
		figure.freeze = true
		figure.collision_layer = 0
		figure.collision_mask = 0


func is_holding() -> bool:
	return is_instance_valid(held) and held.held


## Phase 2: the hand goes limp for good (FatMan drops what it held first). It stays where it is as a solid, drooping piece of scenery.
func go_limp() -> void:
	limp = true
	if is_instance_valid(figure):
		figure.linear_velocity = Vector2.ZERO
		figure.freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
		figure.freeze = true
		figure.inert = true
		figure._update_collision()
		figure.modulate = Color(0.78, 0.72, 0.78)
		figure.queue_redraw()


## Back to a working hand (Rewind to before the burst).
func restore_working() -> void:
	limp = false
	if is_instance_valid(figure):
		figure.freeze = false
		figure.inert = false
		figure.modulate = Color.WHITE
		figure._update_collision()
		figure.queue_redraw()
