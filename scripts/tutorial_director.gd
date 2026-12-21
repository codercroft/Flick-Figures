class_name TutorialDirector
extends CanvasLayer
## Scripts the tutorial fight (Main adds it when `Tutorial.active`): the step prompts (shown by Main in the hint bar through
## `prompt()`), a pointing hand that shows the drag, the enemy that waits until the "their turn" step and then flicks once
## gently (`enemy_choice()`), a Skip button and the end panels. Every step waits for the player to do the thing.

enum Phase { AIM, GOAL, CYCLE, TURN, FINISH }
## Main.State values (not imported: Main and this script would load each other).
const STATE_PLAYER_TURN := 0
const STATE_ENEMY_TURN := 3
const STATE_GAME_OVER := 4

## Seconds of one hand animation (press, pull back, release).
@export var hand_cycle := 2.2
## How far (screen px) the hand pulls back.
@export var hand_pull := 190.0
## The scripted enemy flick: impulse per px of distance to its target (a full flick is about 1.6) and the most force it may use.
@export var gentle_per_px := 1.4
@export_range(0.05, 1.0) var gentle_max_fraction := 0.35

var phase := Phase.AIM
var main  # the Main node (untyped: Main <-> director load cycle)
var enemy_may_act := false
var enemy_acted := false
var _seen_grey := false
var _time := 0.0
var _hand := _Hand.new()
var _skip: Button
var _panel: Control
var _enemies: Array = []  # the three enemies in spawn order: [near the edge, far corner, behind the wall]


func setup(main_node) -> void:
	main = main_node
	layer = 60
	_enemies = main._enemies.duplicate()
	_hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_hand)
	var insets := SafeArea.insets()
	_skip = UiStyle.pill("Skip tutorial", true, _on_skip)
	_skip.anchor_left = 0.5
	_skip.anchor_right = 0.5
	_skip.anchor_top = 1.0
	_skip.anchor_bottom = 1.0
	_skip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_skip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_skip.offset_top = -(24.0 + insets.bottom)
	_skip.offset_bottom = -(24.0 + insets.bottom)
	add_child(_skip)


func _on_skip() -> void:
	Tutorial.finish(get_tree(), false)


func _alive(figure) -> bool:
	return is_instance_valid(figure) and not figure.knocked_off


func _alive_players() -> Array:
	return main._players.filter(func(f): return _alive(f))


func _alive_enemies() -> Array:
	return _enemies.filter(func(f): return _alive(f))


func _process(delta: float) -> void:
	_time += delta
	if main == null or main._state == STATE_GAME_OVER:
		_hand.visible = false
		return
	var players := _alive_players()
	for figure in players:
		if not figure.flickable:
			_seen_grey = true
	var turn: bool = main._state == STATE_PLAYER_TURN
	var all_ready := not players.is_empty() and players.all(func(f): return f.flickable)
	match phase:
		Phase.AIM:
			if main.player_flicks >= 1:
				phase = Phase.GOAL
		Phase.GOAL:
			if turn and not _alive(_enemies[0]):
				phase = Phase.CYCLE
		Phase.CYCLE:
			if turn and _seen_grey and all_ready:
				phase = Phase.TURN
				enemy_may_act = true
		Phase.TURN:
			if turn and enemy_acted:
				phase = Phase.FINISH
	_update_hand(turn)


## The hint-bar text for the step (Main shows it; "" hides the bar).
func prompt() -> String:
	if main._state == STATE_ENEMY_TURN:
		return "Now it's their turn! Your figures can be knocked off too" if enemy_may_act else "The enemy waits while you practise"
	match phase:
		Phase.AIM:
			return "Drag back from a figure and release to flick it"
		Phase.GOAL:
			return "Knock enemies off the table to defeat them"
		Phase.CYCLE:
			var players := _alive_players()
			if _seen_grey and not players.is_empty() and players.all(func(f): return f.flickable):
				return "Everyone is ready again! Flick any figure"
			return "A flicked figure is greyed out until all your figures have flicked"
		Phase.TURN:
			return "Flick any figure. Then it's the enemy's turn"
		_:
			if _only_wall_enemy():
				return "Bank shot! Bounce off a side wall to hit the enemy behind the wall"
			return "Clear every enemy to win the fight"
	return ""


func _only_wall_enemy() -> bool:
	var left := _alive_enemies()
	return left.size() == 1 and left[0] == _enemies[2]


## The enemy's flick for Main's enemy turn: nothing until the "their turn" step, then ONE gentle flick toward your nearest figure.
func enemy_choice() -> Dictionary:
	if not enemy_may_act or enemy_acted:
		return {}
	var shooters := _alive_enemies()
	if shooters.is_empty():
		return {}
	var shooter = shooters[0]
	for enemy in shooters:
		if enemy != _enemies[2]:
			shooter = enemy
			break
	var target = null
	var best := INF
	for figure in _alive_players():
		var d: float = figure.global_position.distance_to(shooter.global_position)
		if d < best:
			best = d
			target = figure
	if target == null:
		return {}
	enemy_acted = true
	var force := minf(best * gentle_per_px, main.max_flick_force * gentle_max_fraction)
	return {"enemy": shooter, "impulse": (target.global_position - shooter.global_position).normalized() * force}


## The pointing hand: where it starts (a flickable figure, in screen px) and the way it pulls.
func _update_hand(turn: bool) -> void:
	_hand.visible = false
	if not turn:
		return
	var enemies := _alive_enemies()
	var players := _alive_players().filter(func(f): return f.flickable)
	if enemies.is_empty() or players.is_empty():
		return
	var figure = players[0]
	var target = enemies[0]
	var aim := Vector2.ZERO
	if phase == Phase.FINISH and _only_wall_enemy():
		var middle = players[0]
		for candidate in players:
			if absf(candidate.global_position.x - main.board.board_rect.get_center().x) < absf(middle.global_position.x - main.board.board_rect.get_center().x):
				middle = candidate
		figure = middle
		aim = Tutorial.bank_direction(main.board.board_rect, figure.global_position, enemies[0].global_position, figure.radius)
	if aim == Vector2.ZERO:
		var best := INF
		for candidate in players:
			for enemy in enemies:
				var d: float = candidate.global_position.distance_to(enemy.global_position)
				if d < best:
					best = d
					figure = candidate
					target = enemy
		aim = (target.global_position - figure.global_position).normalized()
	var canvas := get_viewport().get_canvas_transform()
	var start: Vector2 = canvas * figure.global_position
	_hand.visible = true
	_hand.set_pose(start, -aim * hand_pull, fmod(_time, hand_cycle) / hand_cycle)


# --- End of the fight ---------------------------------------------------------------------

## Called by Main._end_game: `won` = every enemy is off the table; otherwise all your figures fell.
func finished(won: bool) -> void:
	_hand.visible = false
	_skip.visible = false
	if won:
		_show_panel("Tutorial complete!", "You can flick, knock enemies off, bank off walls and win a fight. Good luck out there!", "Done",
				func() -> void: Tutorial.finish(get_tree(), true))
	else:
		_show_panel("Oops, your figures fell off", "Keep your figures on the table. Let's try that again.", "Try again",
				func() -> void: get_tree().reload_current_scene())


func _show_panel(heading: String, text: String, button: String, callback: Callable) -> void:
	var insets := SafeArea.insets()
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = 40.0 + insets.left
	_panel.offset_right = -(40.0 + insets.right)
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.add_theme_stylebox_override("panel", UiStyle.outlined_box(UiStyle.PAPER, 24))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	_panel.add_child(column)
	var title := Label.new()
	title.text = heading
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	TitleStyle.label(title, 52)
	column.add_child(title)
	var body := NameFit.label(text, 36, UiStyle.INK_SOFT, 900.0, 200.0)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(body)
	column.add_child(UiStyle.pill(button, false, callback))
	add_child(_panel)


## The hand: a finger-pointing glove that presses on the figure, drags back and lets go.
class _Hand extends Control:
	var _start := Vector2.ZERO
	var _pull := Vector2.ZERO
	var _t := 0.0

	func set_pose(start: Vector2, pull: Vector2, t: float) -> void:
		_start = start
		_pull = pull
		_t = t
		queue_redraw()

	func _draw() -> void:
		# 0..0.15 press, 0.15..0.65 pull back, 0.65..0.8 hold, 0.8..1 release (fade)
		var progress := clampf((_t - 0.15) / 0.5, 0.0, 1.0)
		var eased := progress * progress * (3.0 - 2.0 * progress)
		var point := _start + _pull * eased
		var alpha := 1.0 if _t < 0.8 else clampf(1.0 - (_t - 0.8) / 0.2, 0.0, 1.0)
		var ink := Color(UiStyle.ON_INK if UiStyle.night else UiStyle.INK, alpha)  # (outline: light on night, dark on day)
		var fill := Color(UiStyle.ORANGE, alpha)
		if progress > 0.0:  # the trail from the figure to the finger
			draw_line(_start, point, Color(UiStyle.ORANGE, 0.55 * alpha), 10.0, true)
		draw_circle(_start, 14.0 + 4.0 * (1.0 - progress), Color(UiStyle.ORANGE, 0.8 * alpha))
		# the finger: a rounded stub pointing up-left of the touch point, with a thick outline
		var tip := point
		draw_circle(tip, 34.0, ink)
		draw_circle(tip, 28.0, fill)
		var knuckle := tip + Vector2(26.0, 70.0)
		draw_line(tip + Vector2(8.0, 22.0), knuckle, ink, 62.0, true)
		draw_line(tip + Vector2(8.0, 22.0), knuckle, fill, 50.0, true)
		draw_circle(tip, 26.0, fill)
