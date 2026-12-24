class_name DownulaAbility
extends FigureAbility
## Count Downula: a static, invincible figure with a big countdown on him. The number is `start_count` minus the player's
## finished TURNS (`Main.player_turns_done`: it ticks when control passes to the enemy, so bonus flicks, Extra Turn and Out
## the Gate flicks inside one turn do not count). Until it reaches 0 he never flicks.
## At 0 (checked when the enemy turn starts, so the flick that got it there can still save you by knocking off minions) he
## takes `burst_flicks` flicks in a row, back to back with the board settling between each (`Main._downula_turn`), and then
## `flicks_after` flick per enemy turn, on top of his minions' normal flick. He stays unmovable and cannot be knocked off
## (he is frozen between his own flicks; one that would leave the table is put back) until every minion is gone. Then he is
## released: a normal movable figure that takes heavy knockback and flicks like a Grunt.
## UNSTOPPABLE: from countdown 0 until released he deals +100% knockback and has +25% flick power, his AI goes all-out, and a red
## tag shows on him.

## The countdown at the start of the fight.
@export var start_count := 5
## Knockback multiplier once he is released (he is a Grunt-weight figure then, so he flies).
@export var released_knockback := 2.5
## Flicks in a row the first time the countdown is at 0, and flicks per enemy turn after that.
@export var burst_flicks := 5
@export var flicks_after := 1
## UNSTOPPABLE (countdown at 0 and minions still alive, until the last one is gone): extra knockback dealt (1.0 = +100%) and
## flick power (1.25 = +25%), and the AI plays all-out (`ai_all_out`).
@export var unstoppable_knockback := 1.0
@export var unstoppable_power := 1.25
## From this number down the countdown pulses and turns red.
@export var warning_at := 3
@export var number_color := Color(1.0, 1.0, 1.0)
@export var warning_color := Color(1.0, 0.25, 0.2)

var released := false
var burst_done := false
var _flicking := false  # unfrozen for one of his own flicks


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


## True while the countdown is at 0 and he is still invincible (minions alive): the bonuses and the all-out AI apply.
func is_unstoppable() -> bool:
	return not released and countdown() <= 0


func get_dealt_knockback_bonus(_figure: Figure, _other: Figure) -> float:
	return unstoppable_knockback if is_unstoppable() else 0.0


func get_flick_power_multiplier(_figure: Figure) -> float:
	return unstoppable_power if is_unstoppable() else 1.0


func ai_all_out(_figure: Figure) -> bool:
	return is_unstoppable()


func get_knockback_multiplier(_figure: Figure, _source: Figure) -> float:
	return released_knockback if released else 0.0  # (until released: nothing moves him)


func on_physics_process(figure: Figure, _delta: float) -> void:
	if figure.knocked_off or released:
		return
	var combat = RunManager.combat
	if combat == null:
		return
	if not figure.freeze and not _flicking:
		_hold(figure)
	if combat.get_enemy_count() <= 1:
		_release(figure)
		return
	var left := countdown()
	if left <= warning_at:
		figure.queue_redraw()  # (the pulse animates)


func _release(figure: Figure) -> void:
	released = true
	figure.freeze = false
	figure.data.can_flick = true
	figure.show_popup("Free!", Color(1.0, 0.85, 0.3))
	figure.queue_redraw()


## How many flicks he takes this enemy turn (called once per enemy turn by Main): 0 while the countdown runs or once he
## is released (then the normal flick loop includes him), `burst_flicks` the first turn at 0, then `flicks_after`.
func flicks_this_turn() -> int:
	if released or countdown() > 0:
		return 0
	if not burst_done:
		burst_done = true
		return burst_flicks
	return flicks_after


## Unfreezes him for one of his own flicks.
func begin_flick(figure: Figure) -> void:
	_flicking = true
	figure.freeze = false
	figure.data.can_flick = true


## Called when the board has settled after his flick: he is a wall again (unless he was released meanwhile).
func end_flick(figure: Figure) -> void:
	_flicking = false
	if released or figure.knocked_off:
		return
	figure.data.can_flick = false
	_hold(figure)


## While he is invincible a flick that would take him off the table puts him back at the edge instead.
func on_left_table(figure: Figure, table: Rect2) -> bool:
	if released:
		return false
	var inner := table.grow(-figure.radius)
	figure.teleport_to(Vector2(clampf(figure.global_position.x, inner.position.x, inner.end.x),
			clampf(figure.global_position.y, inner.position.y, inner.end.y)))
	return true


## The orange tile on his head (sprite art): its place in the 400 px frame, and the colors of the tile and the number.
@export var tile_rect := Rect2(174, 107, 52, 46)
@export var tile_color := Color(1.0, 0.478, 0.0)
@export var tile_zero_color := Color(0.88, 0.1, 0.1)
@export var tile_number_color := Color(0.07, 0.07, 0.07)
@export var tile_zero_number_color := Color(1, 1, 1)


## Sprite art: draws the live countdown on the tile of his head (Doto font; the tile turns red at 0). It turns with the picture.
func draw_sprite_overlay(figure: Figure, canvas: CanvasItem, frame_rect: Rect2) -> void:
	if released or figure.knocked_off or figure.data.sprite == null:
		return
	_draw_tile(canvas, frame_rect, figure.data.sprite.frame_size.x, countdown())


## Shown off the table (cards, Compendium): the tile with the full starting countdown.
func draw_display_overlay(data: FigureData, canvas: CanvasItem, frame_rect: Rect2) -> void:
	if data.sprite != null:
		_draw_tile(canvas, frame_rect, data.sprite.frame_size.x, start_count)


func _draw_tile(canvas: CanvasItem, frame_rect: Rect2, frame_width: int, left: int) -> void:
	var k := frame_rect.size.x / float(frame_width)
	var tile := Rect2(frame_rect.position + tile_rect.position * k, tile_rect.size * k)
	canvas.draw_rect(tile, tile_zero_color if left <= 0 else tile_color)
	var font: Font = load("res://art/fonts/Doto-Black.ttf")
	var size := int(tile.size.y * 1.05)
	var text := str(left)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, size).x
	var ascent := font.get_ascent(size)
	var descent := font.get_descent(size)
	var at := Vector2(tile.position.x + (tile.size.x - width) / 2.0, tile.position.y + (tile.size.y + ascent - descent) / 2.0)
	canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
			tile_zero_number_color if left <= 0 else tile_number_color)


## The big number (and, once released, nothing: he is a plain figure). With sprite art the number is on his head tile.
func _draw_unstoppable_tag(figure: Figure) -> void:
	var font := ThemeDB.fallback_font
	var size := UiStyle.ts_capped(maxf(figure.radius * 0.3, 22.0))
	var text := "UNSTOPPABLE"
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, size).x
	var box := Rect2(Vector2(-width / 2.0 - 12.0, -figure.radius - size - 26.0), Vector2(width + 24.0, size + 12.0))
	figure.draw_rect(box, Color(0.85, 0.08, 0.1, 0.95))
	figure.draw_rect(box, Color(1, 1, 1, 0.9), false, 3.0)
	figure.draw_string(font, box.position + Vector2(12.0, size + 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1, 1, 1))


func draw_overlay(figure: Figure) -> void:
	if released or figure.knocked_off:
		return
	if is_unstoppable():
		_draw_unstoppable_tag(figure)
	var left := countdown()
	if figure.data.sprite != null:
		if left <= warning_at:  # sprite art: only the pulsing warning ring
			var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * (6.0 + 4.0 * float(warning_at - left)))
			figure.draw_arc(Vector2.ZERO, figure.radius + 8.0 + 8.0 * beat, 0.0, TAU, 48, Color(warning_color, 0.5 + 0.5 * beat), 8.0, true)
		return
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
	var caption := "flicks at 0" if left > 0 else "FLICKING!"
	var small := UiStyle.ts_capped(figure.radius * 0.28)
	var cw := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_CENTER, -1, small).x
	var cat := Vector2(-cw / 2.0, figure.radius * 0.82)
	figure.draw_string_outline(font, cat, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, small, 8, Color(0, 0, 0, 0.9))
	figure.draw_string(font, cat, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, small, color)
	if warning:
		figure.draw_arc(Vector2.ZERO, figure.radius + 8.0 + 8.0 * pulse, 0.0, TAU, 48, Color(warning_color, 0.5 + 0.5 * pulse), 8.0, true)
