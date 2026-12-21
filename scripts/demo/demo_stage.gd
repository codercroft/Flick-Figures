class_name DemoStage
extends Node2D
## Runs one DemoScript with the REAL figures, abilities and physics on a tiny table (it lives inside a DemoView's SubViewport).
## It stands in for the combat scene while it plays: it registers itself as `RunManager.combat` and offers the few members
## abilities read from it (arena, board, turret_side, recharge_figure...). Only one stage exists at a time, and never during
## a real combat (DemoView refuses to start then), because figures are found through tree-wide groups.

signal finished

const FIGURE_SCENE := preload("res://scenes/figure.tscn")
const FULL_FLICK := 2400.0
const DAMPING := 1.5
const STOP_SPEED := 15.0

@export var table_color := Color(0.78, 0.66, 0.47)
@export var border_color := Color(0.42, 0.3, 0.18)
@export var fall_fade := 0.3

# What abilities read from "combat":
var arena: Arena
var board := DemoBoard.new()
var turret_side := Figure.Team.PLAYER
var turret_may_fire := false
var player_flicks := 0
var _enemy_cycle: Array = []
var _flicker: Figure
var _enemy_turns_taken := 99
var enemy_spray_seconds := 1.6
var enemy_turns_done := 0  # The Expandler's aura grows with it (see ENEMY_TURN_DONE)
var fat_man: FatMan
var creator_box: CreatorBox

var demo: DemoScript
var figures: Array[Figure] = []  # by placement index (freed figures turn invalid)
var _root := Node2D.new()
var _time := 0.0
var _next := 0
var _spraying: Array = []  # [{figure, point}]
var _done := false
var _upgrade_state := Vector2i(-1, 0)


## Tells RunManager.in_combat() this is only a demo, not a fight.
func is_demo() -> bool:
	return true


func _enter_tree() -> void:
	RunManager.combat = self


func _exit_tree() -> void:
	if RunManager.combat == self:
		RunManager.combat = null


## `subject` is the figure the demo is about; `upgrade_state` = (path, tier) preview for it ((-1, 0) = none).
func start(script: DemoScript, subject: FigureData, upgrade_state := Vector2i(-1, 0), boss: BossData = null) -> void:
	demo = script
	_upgrade_state = upgrade_state
	board.board_rect = Rect2(Vector2.ZERO, script.arena_size)
	board.deck_rect = Rect2(Vector2(0.0, script.arena_size.y), Vector2(script.arena_size.x, 1.0))
	arena = Arena.new()
	add_child(arena)
	arena.build(script.arena, board.board_rect, script.back_wall)
	if script.glass_edges:
		arena.add_glass_edges(script.arena_size, 3, 3, script.glass_hits)
	add_child(_root)
	for placement in script.placements:
		var data: FigureData = subject if placement.is_subject else placement.figure
		var upgrades: Array = RunManager.owned_upgrades(data, upgrade_state) if placement.is_subject and upgrade_state.x >= 0 else []
		var spawned := _spawn(data, placement.team, placement.position, upgrades)
		for key in placement.ability_values:
			spawned.ability.set(key, placement.ability_values[key])
		figures.append(spawned)
	if script.creator_box and boss != null and script.creator_actor < figures.size():
		creator_box = CreatorBox.new()
		arena.add_child(creator_box)
		creator_box.build(board.board_rect, boss, figures[script.creator_actor])
		if script.creator_wall_health > 0.0:
			for wall in creator_box.walls:
				wall.health = script.creator_wall_health
	if script.fat_man and boss != null:
		fat_man = FatMan.new()
		arena.add_child(fat_man)
		fat_man.build(board.board_rect, script.fat_hits)
		var hand_data: FigureData = boss.fat_hand if boss.fat_hand != null else load("res://resources/figures/fat_hand.tres")
		for spot in fat_man.hand_spots:
			var body := _spawn(hand_data, Figure.Team.ENEMY, spot)
			figures.append(body)
			fat_man.bind_hand(body)
	queue_redraw()


func _spawn(data: FigureData, team: int, pos: Vector2, upgrades: Array = []) -> Figure:
	var figure: Figure = FIGURE_SCENE.instantiate()
	figure.setup(data, team, DAMPING, STOP_SPEED, 5, null, null, upgrades)
	figure.upgrade_state = _upgrade_state if not upgrades.is_empty() else Vector2i(-1, 0)
	figure.on_deck = false
	figure.position = pos
	figure.split_requested.connect(_on_split_requested)
	figure.shed_requested.connect(_on_shed_requested)
	_root.add_child(figure)
	return figure


func _draw() -> void:
	if demo == null:
		return
	draw_rect(board.board_rect, table_color)
	draw_rect(board.board_rect, border_color, false, 8.0)


func _physics_process(delta: float) -> void:
	if demo == null or _done:
		return
	_time += delta
	while _next < demo.actions.size() and demo.actions[_next].time <= _time:
		_run(demo.actions[_next])
		_next += 1
	for entry in _spraying:
		if is_instance_valid(entry.figure):
			entry.figure.ability.set_spray(entry.figure, true, entry.point)
	var moving := false
	var table := board.board_rect
	for node in _root.get_children():
		var figure := node as Figure
		if figure == null or figure.knocked_off:
			continue
		if figure.linear_velocity.length() > STOP_SPEED:
			moving = true
		if not table.has_point(figure.global_position):
			if figure.ability.on_left_table(figure, table):
				continue
			figure.knock_off(fall_fade)
	turret_may_fire = moving
	if _time >= demo.loop_seconds:
		_done = true
		finished.emit()


func _alive(figure) -> bool:
	return is_instance_valid(figure) and not figure.knocked_off


func _target_of(action: DemoAction) -> Vector2:
	if action.target_actor >= 0 and action.target_actor < figures.size() and is_instance_valid(figures[action.target_actor]):
		return figures[action.target_actor].global_position
	return action.target


func _run(action: DemoAction) -> void:
	if action.kind == DemoAction.Kind.CREEP or action.kind == DemoAction.Kind.ENEMY_TURN_DONE or action.kind == DemoAction.Kind.FAT_GRAB:
		_run_boss_action(action)
		return
	if action.actor < 0 or action.actor >= figures.size() or not _alive(figures[action.actor]):
		return
	var figure := figures[action.actor]
	turret_side = figure.team
	var point := _target_of(action)
	match action.kind:
		DemoAction.Kind.FLICK:
			var direction := (point - figure.global_position).normalized()
			var impulse: float
			if action.power > 0.0:
				impulse = FULL_FLICK * action.power * figure.data.flick_power_multiplier
			else:
				var distance := figure.global_position.distance_to(point)
				impulse = (action.arrive_speed + figure.linear_damp * distance + STOP_SPEED) * figure.mass
			player_flicks += 1
			_flicker = figure
			figure.launch(direction * impulse)
		DemoAction.Kind.TAP:
			tap_board(figure, point)
		DemoAction.Kind.TAP_SELF:
			figure.ability.use_tap_ability(figure, figure.global_position)
		DemoAction.Kind.SPRAY_START:
			_spraying.append({"figure": figure, "point": point})
		DemoAction.Kind.SPRAY_END:
			for entry in _spraying.duplicate():
				if entry.figure == figure:
					_spraying.erase(entry)
			figure.ability.set_spray(figure, false)
		DemoAction.Kind.REVERSE:
			figure.ability.use_reverse(figure, Vector2.ZERO)
		DemoAction.Kind.CREEP, DemoAction.Kind.ENEMY_TURN_DONE, DemoAction.Kind.FAT_GRAB:
			pass  # (handled in _run_boss_action: they may have no valid actor)


func _run_boss_action(action: DemoAction) -> void:
	match action.kind:
		DemoAction.Kind.CREEP:
			turret_side = Figure.Team.ENEMY
			for i in figures.size():
				var enemy := figures[i]
				if not _alive(enemy) or enemy.data.creep_distance <= 0.0 or (action.actor >= 0 and action.actor != i):
					continue
				enemy.launch(Vector2.DOWN * (enemy.data.creep_distance * enemy.linear_damp + enemy.stop_speed) * enemy.mass)
		DemoAction.Kind.ENEMY_TURN_DONE:
			enemy_turns_done += 1
		DemoAction.Kind.FAT_GRAB:
			if fat_man != null and action.actor >= 0 and action.actor < figures.size() and _alive(figures[action.actor]):
				turret_side = Figure.Team.ENEMY
				var list: Array[Figure] = [figures[action.actor]]
				fat_man._grab(list, board.board_rect)  # (a coroutine: it runs on by itself)


## A tap on the empty table by `figure` (the same choices as Main._tap_empty_board, without the turn bookkeeping).
func tap_board(figure: Figure, pos: Vector2) -> void:
	var turret := figure.ability.get_turret_stats(figure)
	if not turret.is_empty():
		arena.toggle_turret(figure, pos, turret, board.board_rect)
		return
	var tap := figure.ability.get_tap_ability(figure)
	if not tap.is_empty() and tap.kind == "point":
		figure.ability.use_tap_ability(figure, pos)
		return
	var toss := figure.ability.get_toss_stats(figure)
	if not toss.is_empty():
		if toss.can:
			figure.ability.fire_shot_at(figure, pos)
		return
	if not figure.ability.get_shot_stats(figure).is_empty():
		figure.shoot_at(pos)
		return
	var zone := figure.ability.get_zone_stats(figure)
	if not zone.is_empty():
		arena.place_zone(figure, pos, zone, board.board_rect)
		return
	var radius := figure.ability.get_pin_radius(figure)
	if radius > 0.0:
		arena.toggle_temp_pin(figure, pos, radius, board.board_rect, figure.ability.get_pin_options(figure))


# --- The pieces of Main that abilities call ---------------------------------------------------

func _on_shed_requested(parent: Figure, pieces: Array, _grants_flicks: bool) -> void:
	if not _alive(parent):
		return
	for piece in pieces:
		var spawned := _spawn(piece.data, parent.team, piece.position)
		spawned.apply_central_impulse(piece.velocity * spawned.mass)
		spawned.flickable = piece.get("flickable", false)
		if piece.has("on_spawn"):
			piece.on_spawn.call(spawned)


func _on_split_requested(parent: Figure, pieces: Array, _grants_flicks: bool) -> void:
	if not _alive(parent):
		return
	for piece in pieces:
		var spawned := _spawn(piece.data, parent.team, piece.position)
		spawned.apply_central_impulse(piece.velocity * spawned.mass)
		spawned.flickable = true
		if piece.has("on_spawn"):
			piece.on_spawn.call(spawned)
	parent.knock_off(fall_fade, true)


func retire_figure(figure: Figure) -> void:
	if _alive(figure):
		figure.knock_off(fall_fade, true)


func force_knock_off(figure: Figure) -> void:
	if _alive(figure):
		figure.knock_off(fall_fade)


func recharge_figure(figure: Figure) -> void:
	if _alive(figure):
		figure.turn_flicks = 0
		figure.ability.on_became_flickable(figure)
		figure.flickable = true


func grant_bonus_flick(_figure: Figure) -> void:
	pass


func refresh_equipment(_slot: int) -> void:
	pass


func can_swap_equipment() -> bool:
	return false


func get_player_count() -> int:
	return _count(Figure.Team.PLAYER)


func get_enemy_count() -> int:
	return _count(Figure.Team.ENEMY)


func _count(team: int) -> int:
	var count := 0
	for node in _root.get_children():
		var figure := node as Figure
		if figure != null and not figure.knocked_off and figure.team == team:
			count += 1
	return count


