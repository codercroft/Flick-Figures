class_name DownulaAbility
extends FigureAbility
## Count Downula: a static, unkillable figure with a big countdown on him. The number is `start_count` minus the player's finished TURNS (`Main.player_turns_done`: it ticks when control passes to the enemy, so bonus flicks, Extra Turn and Out the Gate flicks inside one turn do not count).
## When it reaches 0 (checked when the enemy turn starts, so the flick that got it there can still save you by knocking off the last
## minion) he explodes and knocks every player figure off the table. Once every other enemy figure (his minions) is gone the
## countdown stops for good and he becomes a normal movable figure that takes heavy knockback and flicks like a Grunt.

## The countdown at the start of the fight.
@export var start_count := 5
## Knockback multiplier once he is released (he is a Grunt-weight figure then, so he flies).
@export var released_knockback := 2.5
## From this number down the countdown pulses and turns red.
@export var warning_at := 3
@export var number_color := Color(1.0, 1.0, 1.0)
@export var warning_color := Color(1.0, 0.25, 0.2)

var released := false
var exploded := false


func setup_body(figure: Figure) -> void:
	figure.data.can_flick = false
	_hold(figure)


func _hold(figure: Figure) -> void:
	figure.freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
	figure.freeze = true
	figure.linear_velocity = Vector2.ZERO
	figure.force_settle()


## The number shown now.
func countdown() -> int:
	var combat = RunManager.combat
	var turns: int = combat.player_turns_done if combat != null else 0
	return maxi(start_count - turns, 0)


func get_knockback_multiplier(_figure: Figure, _source: Figure) -> float:
	return released_knockback if released else 1.0


func on_physics_process(figure: Figure, _delta: float) -> void:
	if figure.knocked_off or released or exploded:
		return
	var combat = RunManager.combat
	if combat == null:
		return
	if not figure.freeze:
		_hold(figure)
	if combat.get_enemy_count() <= 1:
		_release(figure)
		return
	var left := countdown()
	if left <= warning_at:
		figure.queue_redraw()  # (the pulse animates)
	if left <= 0 and combat.turret_side == Figure.Team.ENEMY:
		_explode(figure, combat)


func _release(figure: Figure) -> void:
	released = true
	figure.freeze = false
	figure.data.can_flick = true
	figure.show_popup("Free!", Color(1.0, 0.85, 0.3))
	figure.queue_redraw()


func _explode(figure: Figure, combat) -> void:
	exploded = true
	figure.show_popup("BOOM!", Color(1.0, 0.4, 0.2))
	var effect := BlastEffect.new()
	effect.position = figure.position
	effect.z_index = 6
	figure.get_parent().add_child(effect)
	effect.start(1500.0)
	for player in combat._players.duplicate():
		combat.force_knock_off(player)
	combat._check_game_over.call_deferred()


## The big number (and, once released, nothing: he is a plain figure).
func draw_overlay(figure: Figure) -> void:
	if released or figure.knocked_off:
		return
	var left := countdown()
	var warning := left <= warning_at
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * (6.0 + 4.0 * float(warning_at - left))) if warning else 0.0
	var color := number_color.lerp(warning_color, 0.5 + 0.5 * pulse) if warning else number_color
	var size := int(figure.radius * (1.5 + 0.35 * pulse))
	var font := ThemeDB.fallback_font
	var text := str(left)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, size).x
	var at := Vector2(-width / 2.0, size * 0.33)
	figure.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 14, Color(0, 0, 0, 0.9))
	figure.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	if warning:
		figure.draw_arc(Vector2.ZERO, figure.radius + 8.0 + 8.0 * pulse, 0.0, TAU, 48, Color(warning_color, 0.5 + 0.5 * pulse), 8.0, true)
