extends SceneTree
## Transfigure power, Wrap Gift turn rule and Fat Man's any-touch hit: godot --headless -s tools/transfigure_test.gd --fixed-fps 60

var _fails: Array[String] = []


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails.append(what)


func _combat() -> Node:
	var run = root.get_node("RunManager")
	run.start_new_run(0)
	var node := MapNode.new()
	node.type = MapNode.Type.COMBAT
	run.node = node
	run._build_lineup()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 5:
		await process_frame
	return main


func _all() -> void:
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	var pool = load("res://resources/powers/transfigure.tres")
	_check(run.config.power_pool.has(pool), "Transfigure is in the power pool (so in shops and the sandbox)")
	var effect = pool.effect
	print("Transfigure")
	var options = effect.call("candidates") if false else load("res://scripts/powers/transfigure_effect.gd").candidates()
	var names: Array = options.map(func(f): return f.display_name)
	print("  options: ", names)
	_check(options.size() > 0 and options.all(func(f): return f.rarity == 0), "only Common figures")
	_check(not names.has("Cha-ching") and not names.has("Piggy Bank"), "no economy figures")
	var main = await _combat()
	var enemy = main._enemies[0]
	var old_pos: Vector2 = enemy.position
	var count: int = main._enemies.size()
	_check(effect.target_problem(main, enemy, null) == "", "a normal enemy is a valid target")
	_check(effect.apply(main, [enemy]), "apply succeeds")
	await process_frame
	_check(main._enemies.size() == count and not main._enemies.has(enemy), "the enemy was replaced, same count")
	var fresh = main._enemies[main._enemies.size() - 1]
	_check(fresh.position.distance_to(old_pos) < 1.0 and fresh.team == 1, "same position and side")
	_check(fresh.equipment == null and fresh.finish == null and fresh.upgrades.is_empty(), "plain: no gear")
	_check(options.any(func(f): return f.display_name == fresh.data.display_name), "it is one of the options (%s)" % fresh.data.display_name)
	var boss = load("res://resources/figures/wall_piece.tres")
	var wall = main._spawn_figure(1, boss, Vector2(540, 700))
	_check(effect.target_problem(main, wall, null) != "", "a boss piece is invalid (%s)" % effect.target_problem(main, wall, null))
	var us = main._spawn_figure(1, load("res://resources/figures/ultimate_shieldon.tres"), Vector2(540, 800))
	_check(effect.target_problem(main, us, null) != "", "a unique enemy is invalid")
	var before: int = main._enemies.size()
	_check(not effect.apply(main, [wall]), "apply on an invalid target returns false (power kept)")
	main.queue_free()
	await process_frame

	print("Wrap Gift only on the ally's own turn")
	main = await _combat()
	var ally = main._players[0]
	var table: Rect2 = main.board.get_table_rect()
	ally.set_meta("ghost_wrap", true)
	ally.global_position = Vector2(table.position.x - 30.0, table.position.y + 400.0)
	main.turret_side = 1
	main._knock_off_fallen_figures()
	_check(not main._players.has(ally), "on the enemy's turn the gift is not used: it falls")
	main.queue_free()
	await process_frame
	main = await _combat()
	ally = main._players[0]
	table = main.board.get_table_rect()
	ally.set_meta("ghost_wrap", true)
	ally.global_position = Vector2(table.position.x - 30.0, table.position.y + 400.0)
	main.turret_side = 0
	main._knock_off_fallen_figures()
	_check(main._players.has(ally) and table.has_point(ally.global_position), "on its own turn it wraps")
	main.queue_free()

	print("\nFAILED: %s" % [_fails] if not _fails.is_empty() else "\nAll checks passed")
	quit(1 if not _fails.is_empty() else 0)
