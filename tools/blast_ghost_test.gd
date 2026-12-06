extends SceneTree
## An enemy Ghost pushed off the table by a PLAYER's explosion must fall (it only wraps on its OWN side's turn). Sneaky Bomber,
## Bombo, Blastoid, Land Miner and Aggro-bom: the Ghost sits at the table edge, the player's figure sets the blast off, and
## the Ghost must be knocked off without wrapping (the turn belongs to the player until everything has settled).
## godot --headless -s tools/blast_ghost_test.gd --fixed-fps 60 (exit 1 on failure).

var _fails: Array[String] = []
var _main: Node
var _run: Node
var trace := false


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails.append(what)


func _until(cond: Callable, seconds := 40.0) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call():
			return true
		await create_timer(0.1).timeout
		t += 0.1
	return cond.call()


func _start(player_path: String) -> void:
	if is_instance_valid(_main):
		_main.queue_free()
		await process_frame
		await process_frame
	_run = root.get_node("RunManager")
	_run.start_new_run(0)
	_run.deck[0] = load(player_path)
	_run.enter_node(_run.reachable_nodes()[0])
	_run.enemies.clear()
	_run.enemies.append(load("res://resources/figures/ghost.tres"))
	_run.enemies.append(load("res://resources/figures/grunt.tres"))
	_run.enemies.append(load("res://resources/figures/grunt.tres"))
	_main = load("res://scenes/main.tscn").instantiate()
	_main.enemy_think_time = 0.05
	root.add_child(_main)
	current_scene = _main
	for i in 5:
		await process_frame
	await _until(func(): return _main._state == 0)


func _place(figure, at: Vector2) -> void:
	figure.teleport_to(_main.board.board_rect.position + at)
	figure.on_deck = false
	figure._update_collision()


## Sets the scene up, flicks (or taps) and reports whether the Ghost fell and on whose turn it left the table.
func _run_case(name: String, player_path: String, player_at: Vector2, ghost_at: Vector2, grunt_at: Vector2, flick: Callable) -> void:
	print(name)
	await _start(player_path)
	var ghost = _main._enemies[0]
	var other = _main._enemies[1]
	var third = _main._enemies[2]
	_place(ghost, ghost_at)
	_place(other, grunt_at)
	_place(third, Vector2(120, 330))
	var player = _main._players[0]
	_place(player, player_at)
	await create_timer(0.3).timeout
	_main.turret_side = 0
	var side_when_out := [-2]
	var watcher := func():
		var n := 0
		while is_instance_valid(ghost) and not ghost.knocked_off:
			await physics_frame
			n += 1
			if trace and n % 12 == 0 and n < 400:
				print("    t%d side %d state %d ghost %s v%.0f bomber %s v%.0f" % [n, _main.turret_side, _main._state, str(ghost.global_position - _main.board.board_rect.position), ghost.linear_velocity.length(), str(player.global_position - _main.board.board_rect.position) if is_instance_valid(player) else "-", player.linear_velocity.length() if is_instance_valid(player) else 0.0])
			if side_when_out[0] == -2 and not _main.board.get_table_rect().has_point(ghost.global_position):
				side_when_out[0] = _main.turret_side
	watcher.call()
	await flick.call(player, ghost)
	await _until(func(): return _main._enemy_turns_taken >= 1 or _main._state == 4, 40.0)
	print("    bomber at %s, ghost at %s" % [str(_main._players[0].global_position - _main.board.board_rect.position) if is_instance_valid(_main._players[0]) else "gone", str(ghost.global_position - _main.board.board_rect.position) if is_instance_valid(ghost) else "gone"])
	var fell: bool = not is_instance_valid(ghost) or ghost.knocked_off
	var wraps: int = 0 if not is_instance_valid(ghost) else int(ghost.core_ability()._wraps) if "_wraps" in ghost.core_ability() else 0
	_check(fell, "%s: the enemy Ghost falls (turn side when it left: %d, wraps: %d)" % [name, side_when_out[0], wraps])
	_check(side_when_out[0] in [-2, 0], "%s: it left during the PLAYER's turn" % name)


func _drag_flick(player, _ghost, drag := 40.0) -> void:
	var p: Vector2 = player.global_position
	_main._on_press(0, p)
	_main._update_aim(p + Vector2(0, drag))
	_main._release_aim(p + Vector2(0, drag))


func _all() -> void:
	await create_timer(0.5).timeout
	Engine.time_scale = 3.0
	await _run_case("Sneaky Bomber", "res://resources/figures/sneaky_bomber.tres", Vector2(450, 330), Vector2(450, 14), Vector2(120, 520), func(p, g): await _drag_flick(p, g, 45.0))
	await _run_case("Bombo", "res://resources/figures/bombo.tres", Vector2(450, 400), Vector2(450, 14), Vector2(450, 230), func(p, g): await _drag_flick(p, g, 90.0))
	await _run_case("Blastoid", "res://resources/figures/blastoid.tres", Vector2(450, 400), Vector2(450, 14), Vector2(120, 520), func(p, g):
		var at: Vector2 = p.global_position
		_main._on_press(0, at)
		_main._release_aim(at)  # select it
		var target: Vector2 = g.global_position + Vector2(0, 40)
		_main._on_press(0, target)
		_main._release_aim(target))
	await _run_case("Land Miner", "res://resources/figures/land_miner.tres", Vector2(450, 95), Vector2(450, 20), Vector2(120, 520), func(p, g):
		p.core_ability()._since_drop = 395.0
		await _drag_flick(p, g, 70.0))
	await _run_case("Aggro-bom", "res://resources/figures/aggro_bom.tres", Vector2(450, 420), Vector2(450, 14), Vector2(450, 300), func(p, g):
		p.core_ability()._count = 3
		await _drag_flick(p, g, 70.0))
	# Ambush (Sneaky Bomber upgrade): the blast fires as the enemy's turn ends, while Main still says it is the enemy's turn.
	await _run_case("Ambush (turn change)", "res://resources/figures/sneaky_bomber.tres", Vector2(450, 220), Vector2(450, 14), Vector2(120, 520), func(p, g):
		p.core_ability().ambush = true
		_main.turret_side = 1  # the enemy's turn is ending
		_main._end_turn_for_all()
		await create_timer(0.1).timeout)
	Engine.time_scale = 1.0
	print("\nFAILED: %s" % [_fails] if not _fails.is_empty() else "\nAll blast-vs-Ghost checks passed")
	quit(1 if not _fails.is_empty() else 0)
