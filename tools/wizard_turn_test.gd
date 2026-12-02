extends SceneTree
## Evil Wizard turns over many seeds: demote and summon (and a flick for every summon) happen EVERY turn, he stays put, and he only
## steps away from an edge: godot --headless -s tools/wizard_turn_test.gd --fixed-fps 60 (exit 1 on failure)
var _fails: Array[String] = []
const SEEDS := 10
const TURNS := 6


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	if not ok:
		print("  [FAIL] ", what)
		_fails.append(what)


func _until(cond: Callable, seconds := 60.0) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call():
			return true
		await create_timer(0.05).timeout
		t += 0.05
	return cond.call()


func _demoted_ids(main) -> Array:
	var ids: Array = []
	for p in main._players:
		if is_instance_valid(p) and not p.knocked_off and p.has_meta("demoted"):
			ids.append(p.get_instance_id())
	return ids


func _all() -> void:
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	var enc = load("res://resources/encounters/evil_wizard.tres")
	_check(enc.arena.display_name == "Divider", "the fight is on the Divider")
	for seed_i in SEEDS:
		run.start_new_run(0)
		run.act = 1
		seed(seed_i * 5 + 3)
		run.sandbox_encounter = enc
		var node := MapNode.new()
		node.type = MapNode.Type.ELITE
		run.node = node
		run._build_lineup()
		var main = load("res://scenes/main.tscn").instantiate()
		main.enemy_think_time = 0.02
		main.max_flick_force = 400.0  # weak flicks: nobody falls off, so every turn is countable
		root.add_child(main)
		current_scene = main
		await process_frame
		var wiz = main._enemies[0]
		var local: Vector2 = wiz.global_position - main.board.board_rect.position
		_check(not run.arena.blocks_circle(local, wiz.radius), "seed %d: Wizard start clear of the divider walls" % seed_i)
		_check(is_equal_approx(wiz.mass, 3.2), "mass doubled")
		var start: Vector2 = wiz.global_position
		var ok := await _until(func(): return main._state == main.State.PLAYER_TURN)
		_check(ok, "seed %d: turn 1 ended" % seed_i)
		for turn in range(1, TURNS + 1):
			if turn > 1:
				var before_flicks: int = main.enemy_flicks_made
				var before_ids := _demoted_ids(main)
				var before_summons: int = main._enemies.size() - 1
				main._to_enemy_turn()
				ok = await _until(func(): return main._state == main.State.PLAYER_TURN and main._enemy_turns_taken >= turn)
				_check(ok, "seed %d turn %d finished" % [seed_i, turn])
				var summons: int = main._enemies.size() - 1
				var expect_summons := mini(before_summons + 1, 4)
				_check(summons == expect_summons, "seed %d turn %d: summons %d -> %d (expected %d)" % [seed_i, turn, before_summons, summons, expect_summons])
				var new_ids := _demoted_ids(main)
				var fresh := false
				for id in new_ids:
					if not before_ids.has(id):
						fresh = true
				_check(fresh, "seed %d turn %d: a player figure was demoted" % [seed_i, turn])
				_check(main.enemy_flicks_made - before_flicks == summons, "seed %d turn %d: every living summon flicked (%d flicks, %d summons)" % [seed_i, turn, main.enemy_flicks_made - before_flicks, summons])
			else:
				var summons1: int = main._enemies.size() - 1
				_check(summons1 == 1, "seed %d turn 1: one summon (%d)" % [seed_i, summons1])
				_check(main.enemy_flicks_made == 1, "seed %d turn 1: it flicked (%d)" % [seed_i, main.enemy_flicks_made])
				_check(not _demoted_ids(main).is_empty(), "seed %d turn 1: demoted one figure" % seed_i)
			_check(wiz.global_position.distance_to(start) < 80.0, "seed %d turn %d: the Wizard stays in place (only bumped by summons) (%.0f px)" % [seed_i, turn, wiz.global_position.distance_to(start)])
			for e in main._enemies:
				if e != wiz:
					var l: Vector2 = e.global_position - main.board.board_rect.position
					# (summons move; spots are checked at the moment of summoning through is_spot_free, so only check they are on the table)
					_check(main.board.get_table_rect().has_point(e.global_position), "summon on the table")
		main.queue_free()
		await process_frame
	# edge behaviour: near an edge he flicks away; in the middle he never flicks himself
	run.start_new_run(0)
	run.act = 1
	run.sandbox_encounter = enc
	var node2 := MapNode.new()
	node2.type = MapNode.Type.ELITE
	run.node = node2
	run._build_lineup()
	var m2 = load("res://scenes/main.tscn").instantiate()
	m2.enemy_think_time = 0.02
	root.add_child(m2)
	current_scene = m2
	await process_frame
	var w = m2._enemies[0]
	var ab = w.ability
	var table: Rect2 = m2.board.board_rect
	w.global_position = Vector2(table.position.x + 60.0, table.position.y + 300.0)
	var dir: Vector2 = m2._wizard_edge_escape(w, ab)
	_check(dir.x > 0.5 and absf(dir.y) < 0.5, "next to the left edge he steps right (%s)" % str(dir))
	w.global_position = table.get_center() + Vector2(0, -150.0)
	_check(m2._wizard_edge_escape(w, ab) == Vector2.ZERO, "in the open he does not flick himself")
	w.global_position = Vector2(table.end.x - 50.0, table.position.y + 50.0)
	dir = m2._wizard_edge_escape(w, ab)
	_check(dir.x < -0.4 and dir.y > 0.4, "in a corner he steps diagonally away (%s)" % str(dir))
	print("wizard_turn_test: ", "FAILED (%d)" % _fails.size() if not _fails.is_empty() else "all ok")
	quit(1 if not _fails.is_empty() else 0)
