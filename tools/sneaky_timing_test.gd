extends SceneTree
## Sneaky Bomber's "explode where it stops" blast must go off during the PLAYER's turn, before the enemy turn starts, and
## the turn must not pass until the blast and everything it moves has settled (and an enemy Ghost it pushes off falls).
## godot --headless -s tools/sneaky_timing_test.gd --fixed-fps 60 (exit 1 on failure).

var _fails: Array[String] = []
var _main: Node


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


func _place(figure, at: Vector2) -> void:
	figure.teleport_to(_main.board.board_rect.position + at)
	figure.on_deck = false
	figure._update_collision()


func _all() -> void:
	await create_timer(0.5).timeout
	Engine.time_scale = 3.0
	await _case("blast pushes a Ghost off the edge", Vector2(450, 14), true)
	await _case("blast moves nothing (the old race: it went off as the enemy turn began)", Vector2(120, 100), false)
	Engine.time_scale = 1.0
	print("\nFAILED: %s" % [_fails] if not _fails.is_empty() else "\nAll Sneaky Bomber timing checks passed")
	quit(1 if not _fails.is_empty() else 0)


func _case(name: String, ghost_at: Vector2, expect_fall: bool) -> void:
	print(name)
	if is_instance_valid(_main):
		_main.queue_free()
		await process_frame
		await process_frame
	var run = root.get_node("RunManager")
	run.start_new_run(0)
	run.deck[0] = load("res://resources/figures/sneaky_bomber.tres")
	run.enter_node(run.reachable_nodes()[0])
	run.enemies.clear()
	run.enemies.append(load("res://resources/figures/ghost.tres"))
	run.enemies.append(load("res://resources/figures/grunt.tres"))
	_main = load("res://scenes/main.tscn").instantiate()
	_main.enemy_think_time = 0.05
	root.add_child(_main)
	current_scene = _main
	for i in 5:
		await process_frame
	await _until(func(): return _main._state == 0)
	var ghost = _main._enemies[0]
	_place(ghost, ghost_at)
	_place(_main._enemies[1], Vector2(120, 520))
	var bomber = _main._players[0]
	_place(bomber, Vector2(450, 330))
	await create_timer(0.3).timeout
	var ability = bomber.core_ability()
	var seen := {"side": -9, "turns": -9, "done": false}
	var watcher := func():
		var was: bool = false
		while is_instance_valid(bomber):
			await physics_frame
			var now: bool = ability._flicking
			if was and not now and not seen.done:
				seen.done = true
				seen.side = _main.turret_side
				seen.turns = _main._enemy_turns_taken
				seen.state = _main._state
			was = now
	watcher.call()
	var p: Vector2 = bomber.global_position
	_main._on_press(0, p)
	_main._update_aim(p + Vector2(0, 45))
	_main._release_aim(p + Vector2(0, 45))
	await _until(func(): return _main._enemy_turns_taken >= 1 or _main._state == 4, 40.0)
	_check(seen.done, "the stop blast went off")
	_check(seen.side == 0, "it went off during the PLAYER's turn (turret_side %s)" % str(seen.side))
	_check(seen.turns == 0, "before any enemy turn started (enemy turns taken %s)" % str(seen.turns))
	if expect_fall:
		_check(not is_instance_valid(ghost) or ghost.knocked_off, "the enemy Ghost it pushed off fell")
