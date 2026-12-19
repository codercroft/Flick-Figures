extends SceneTree
## The Hat Man: who gets him (act 2 regular fights hostile; act 3 regular fights and elites as your ally; never bosses),
## the act 3 switch, save / load, his one slow move per flick cycle, x3 knockback, no part in the win count, a fall removes him
## for the fight only. godot --headless --fixed-fps 60 -s tools/hat_man_test.gd (XDG_DATA_HOME to a temp folder)
var _fails: Array[String] = []
var _main: Node
var run


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails.append(what)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		await physics_frame


func _until(cond: Callable, seconds := 30.0) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call():
			return true
		await create_timer(0.1).timeout
		t += 0.1
	return cond.call()


func _entry(data, team: int, pos: Vector2) -> Dictionary:
	return {"data": data, "team": team, "pos": pos, "equipment": null, "finish": null, "upgrade": Vector2i(-1, 0), "node": null}


func _start(entries: Array) -> void:
	if is_instance_valid(_main):
		_main.queue_free()
		await _frames(3)
	var Setup = load("res://scripts/sandbox_setup.gd")
	Setup.begin()
	Setup.lineup_kind = "none"
	Setup.arena = run.config.boss_arena
	Setup.ai_off = true
	for e in entries:
		Setup.entries.append(e)
	Setup.prepare()
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	current_scene = _main
	await _frames(8)
	await _until(func(): return _main._state == 0)


func _node(type: int) -> RefCounted:
	var n = load("res://scripts/map/map_node.gd").new()
	n.type = type
	return n


func _all() -> void:
	await create_timer(0.5).timeout
	run = root.get_node("RunManager")
	var hat = load("res://resources/figures/hat_man.tres")
	var grunt = load("res://resources/figures/grunt.tres")

	print("Who gets him")
	run.start_new_run(0)
	var COMBAT := 0
	var ELITE := 1
	var BOSS := 4
	var roles := {}
	for state in [0, 1, 2]:
		for act in [0, 1, 2]:
			for type in [COMBAT, ELITE, BOSS]:
				run.hat_man = state
				run.act = act
				run.node = _node(type)
				roles["%d/%d/%d" % [state, act, type]] = run.hat_man_role()
	_check(roles["1/1/0"] == "hostile" and roles["1/1/1"] == "" and roles["1/1/4"] == "", "act 2: hostile in regular fights only (no elites, no bosses)")
	_check(roles["2/2/0"] == "ally" and roles["2/2/1"] == "ally" and roles["2/2/4"] == "", "act 3: ally in regular fights and elites, never bosses")
	_check(roles["1/0/0"] == "" and roles["1/2/0"] == "" and roles["2/1/0"] == "" and roles["0/1/0"] == "" and roles["0/2/0"] == "", "not in act 1, not before he is met, never the wrong side of the switch")

	print("The act 3 switch and the save")
	run.start_new_run(0)
	run.hat_man = 1
	run.act = 1
	run.node = _node(BOSS)
	run.finish_rewards()
	_check(run.act == 2 and run.hat_man == 2, "after act 2's boss he joins you (act %d, state %d)" % [run.act, run.hat_man])
	var Save = load("res://scripts/run_save.gd")
	Save.save(run)
	run.hat_man = 0
	Save.load_into(run)
	_check(run.hat_man == 2, "the state is saved and loaded (%d)" % run.hat_man)
	run.hat_man = 1
	Save.save(run)
	run.hat_man = 0
	Save.load_into(run)
	_check(run.hat_man == 1, "hostile state round-trips too")
	Save.delete()
	run.start_new_run(0)
	_check(run.hat_man == 0, "a new run starts unmet")

	print("Hostile Hat Man in a fight")
	run.hat_man = 0
	await _start([_entry(grunt, 0, Vector2(540, 1480)), _entry(grunt, 1, Vector2(540, 380)), _entry(hat, 1, Vector2(540, 900))])
	var h = _main._hat_man
	_check(h != null and h.team == 1 and not _main._enemies.has(h) and not _main._players.has(h), "he is in neither side's list")
	_check(_main.get_enemy_count() == 1 and _main.get_player_count() == 1, "he does not count for the win (1 enemy, 1 player; got %d / %d)" % [_main.get_enemy_count(), _main.get_player_count()])
	_check(not h.flickable and not h.data.can_flick, "he is never flicked")
	_check(h.mass >= 8.0 and h.data.knockback_taken_multiplier < 1.0, "heavy but not immovable")
	_check(is_equal_approx(h.ability.get_dealt_knockback_bonus(h, null), 2.0), "knockback dealt is x3")
	var moves: int = _main.hat_man_moves
	h.global_position = Vector2(540, 700)
	h.linear_velocity = Vector2.ZERO
	var near = _main._players[0]
	near.teleport_to(Vector2(540, 1200))
	var before: Vector2 = h.global_position
	_check(_main.hat_man_move(), "a cycle step moves him")
	await _frames(40)
	var travelled: float = h.global_position.distance_to(before)
	_check(_main.hat_man_moves == moves + 1, "one move per call")
	_check(h.global_position.y > before.y + 20.0 and absf(h.global_position.x - before.x) < 40.0, "he walks toward the nearest player figure (moved %.0f px)" % travelled)
	_check(travelled < 400.0, "a slow, short move")
	moves = _main.hat_man_moves
	_main._make_all_flickable()
	_check(_main.hat_man_moves == moves + 1, "a new flick cycle triggers exactly one move")
	_main._make_all_flickable()
	await _frames(2)
	_check(_main.hat_man_moves == moves + 2, "and each new cycle one more")

	print("x3 knockback")
	var speeds := []
	for mult in [3.0, 1.0]:
		await _start([_entry(grunt, 0, Vector2(540, 1480)), _entry(grunt, 1, Vector2(540, 380)), _entry(hat, 1, Vector2(540, 600))])
		h = _main._hat_man
		h.ability.knockback_multiplier = mult
		var victim = _main._enemies[0]
		victim.teleport_to(Vector2(540, 850))
		victim.linear_velocity = Vector2.ZERO
		h.teleport_to(Vector2(540, 650))
		h.linear_velocity = Vector2(0, 400)
		var peak := 0.0
		for i in 60:
			await physics_frame
			if is_instance_valid(victim):
				peak = maxf(peak, victim.linear_velocity.length())
		speeds.append(peak)
	print("   victim peak speed: x3 -> %.0f, x1 -> %.0f" % [speeds[0], speeds[1]])
	_check(speeds[0] > speeds[1] * 1.6, "what he touches is launched much harder than a plain hit")

	print("A fall removes him for this fight only")
	await _start([_entry(grunt, 0, Vector2(540, 1480)), _entry(grunt, 1, Vector2(540, 380)), _entry(hat, 1, Vector2(540, 900))])
	h = _main._hat_man
	var enemies_before: int = _main._enemies.size()
	var lost_before: int = _main._figures_lost
	h.teleport_to(Vector2(-600, 900))
	await _until(func(): return _main._hat_man == null, 5.0)
	_check(_main._hat_man == null and _main._enemies.size() == enemies_before and _main._figures_lost == lost_before, "he is gone; nobody was counted as knocked off")
	_check(not _main.hat_man_move(), "a gone Hat Man makes no moves")

	print("Ally Hat Man")
	await _start([_entry(grunt, 0, Vector2(540, 1480)), _entry(grunt, 1, Vector2(540, 380)), _entry(hat, 0, Vector2(540, 1000))])
	h = _main._hat_man
	_check(h != null and h.team == 0 and not _main._players.has(h) and not _main._enemies.has(h), "he is on your side but in no list (not in your deck)")
	_check(not h.flickable and _main.get_player_count() == 1, "not flickable, not counted as one of your figures")
	h.global_position = Vector2(540, 1000)
	h.linear_velocity = Vector2.ZERO
	before = h.global_position
	_check(_main.hat_man_move(), "he steps")
	await _frames(40)
	_check(h.global_position.y < before.y - 20.0, "he walks toward the nearest ENEMY (up the board)")

	print("A real act 2 fight and an act 3 elite")
	for case in [{"act": 1, "state": 1, "want": "hostile", "type": COMBAT}, {"act": 2, "state": 2, "want": "ally", "type": ELITE}, {"act": 1, "state": 1, "want": "", "type": ELITE}]:
		var Setup = load("res://scripts/sandbox_setup.gd")
		Setup.active = false
		run.start_new_run(0)
		run.act = case.act
		run._start_act()
		run.hat_man = case.state
		var chosen := -1
		for n in run.map.nodes:
			if n.type == case.type and run.reachable_nodes().has(n.id):
				chosen = n.id
		if chosen == -1:  # (force the first reachable node to the wanted type)
			chosen = run.reachable_nodes()[0]
			run.map.nodes[chosen].type = case.type
		run.enter_node(chosen)
		if is_instance_valid(_main):
			_main.queue_free()
			await _frames(3)
		_main = load("res://scenes/main.tscn").instantiate()
		root.add_child(_main)
		current_scene = _main
		await _frames(8)
		var got := ""
		if _main._hat_man != null:
			got = "hostile" if _main._hat_man.team == 1 else "ally"
		_check(got == case.want, "act %d node type %d state %d -> '%s' (wanted '%s')" % [case.act + 1, case.type, case.state, got, case.want])
		if case.want == "hostile" and _main._hat_man != null:
			_check(_main._hat_man.global_position.y < _main.board.board_rect.get_center().y, "hostile: spawned at the top")
			_check(_main._enemies.size() == run.enemies.size(), "enemy list unchanged by him (%d)" % _main._enemies.size())
		if case.want == "ally" and _main._hat_man != null:
			_check(_main._hat_man.global_position.y > _main.board.board_rect.get_center().y, "ally: spawned at the bottom")

	if _fails.is_empty():
		print("ALL OK")
		quit(0)
	else:
		print("FAILED: %d" % _fails.size())
		quit(1)
