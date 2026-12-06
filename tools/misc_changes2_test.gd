extends SceneTree
## Elite no-repeat, Ghost Haunt numbers, Translucent, Ultimate Shieldon aggression and knockback:
## godot --headless -s tools/misc_changes2_test.gd --fixed-fps 60 (exit 1 on failure)
var _fails: Array[String] = []
var _main: Node


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	if not ok:
		print("  [FAIL] ", what)
		_fails.append(what)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		await physics_frame


func _entry(data, team: int, pos: Vector2, finish = null) -> Dictionary:
	return {"data": data, "team": team, "pos": pos, "equipment": null, "finish": finish, "upgrade": Vector2i(-1, 0), "node": null}


func _start(entries: Array) -> void:
	if is_instance_valid(_main):
		_main.queue_free()
		await _frames(3)
	var Setup = load("res://scripts/sandbox_setup.gd")
	Setup.begin()
	Setup.lineup_kind = "none"
	Setup.arena = root.get_node("RunManager").config.boss_arena
	Setup.ai_off = true
	for e in entries:
		Setup.entries.append(e)
	Setup.prepare()
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	current_scene = _main
	await _frames(6)


func _all() -> void:
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	var cfg = run.config

	print("Elites: never the same twice in a row, unfought first")
	for act in [1, 2]:  # act 2 and act 3 (0-based)
		run.start_new_run(0)
		run.act = act
		var size: int = cfg.elite_encounters.filter(func(e): return e.available_in(act)).size()
		var picks: Array = []
		for i in 12:
			var enc = run._pick_encounter()
			_check(enc != null, "act %d pick %d exists" % [act + 1, i])
			if not picks.is_empty():
				_check(enc != picks.back(), "act %d: %s is not offered twice in a row (pick %d)" % [act + 1, enc.display_name, i])
			if i < size:
				_check(not picks.has(enc), "act %d: pick %d is an elite not fought yet" % [act + 1, i])
			picks.append(enc)
			run.current_encounter = enc
			var node := MapNode.new()
			node.type = MapNode.Type.ELITE
			run.node = node
			run.combat_won()
	# an act with a single elite still offers it
	run.start_new_run(0)
	run.act = 0
	var lone: Array = cfg.elite_encounters.filter(func(e): return e.available_in(0))
	_check(run._pick_encounter() != null, "act 1 pool works")

	print("Ghost Haunt")
	_check(is_equal_approx(load("res://resources/upgrades/ghost/a1.tres").ability_overrides["wrap_knockback"], 0.15), "Spooky Gains +15% knockback")
	_check(is_equal_approx(load("res://resources/upgrades/ghost/a2.tres").ability_overrides["wrap_power"], 0.15), "Spirit Power +15% flick power")

	print("Translucent passes through ALL allies")
	var grunt = load("res://resources/figures/grunt.tres")
	var translucent = null
	for f in cfg.finish_pool:
		if f.display_name == "Translucent":
			translucent = f
	await _start([_entry(grunt, 0, Vector2(540, 1000), translucent), _entry(grunt, 0, Vector2(540, 800)), _entry(grunt, 0, Vector2(540, 650)), _entry(grunt, 1, Vector2(540, 300))])
	var runner = _main._players[0]
	var a = _main._players[1]
	var b = _main._players[2]
	var a0: Vector2 = a.global_position
	var b0: Vector2 = b.global_position
	runner.on_deck = false
	runner._update_collision()
	a.on_deck = false
	a._update_collision()
	b.on_deck = false
	b._update_collision()
	runner.launch(Vector2.UP * 2400.0 * runner.mass * 0.9)
	await _frames(40)
	_check(runner.global_position.y < b0.y - 40.0, "it went past both allies (%.0f vs %.0f)" % [runner.global_position.y, b0.y])
	_check(a.global_position.distance_to(a0) < 3.0 and b.global_position.distance_to(b0) < 3.0, "neither ally was pushed")

	print("Ultimate Shieldon")
	var US = load("res://resources/figures/ultimate_shieldon.tres")
	await _start([_entry(grunt, 0, Vector2(540, 1000)), _entry(US, 1, Vector2(540, 700))])
	var boss = _main._enemies[0]
	_check(is_equal_approx(boss.core_ability().get_dealt_knockback_bonus(boss, _main._players[0]), 0.25), "+25% knockback dealt")
	var ai = _main.ai
	var table: Rect2 = _main.board.get_table_rect()
	var plist: Array[Figure] = []
	var attacks_new := 0
	var attacks_old := 0
	var trials := 40
	for mode in 2:
		ai.shield_attack_weight = 0.15 if mode == 0 else 0.5
		ai.shield_attack_bonus = 60.0 if mode == 0 else 0.0
		for i in trials:
			seed(i)
			boss.global_position = Vector2(randf_range(table.position.x + 150.0, table.end.x - 150.0), randf_range(table.position.y + 150.0, table.position.y + 500.0))
			_main._players[0].global_position = Vector2(randf_range(table.position.x + 100.0, table.end.x - 100.0), boss.global_position.y + randf_range(250.0, 560.0))
			boss.core_ability().raise_shield(boss)
			plist.assign([_main._players[0]])
			await _frames(1)
			var shot: Dictionary = ai._best_shot_for(boss, plist, table, _main.max_flick_force)
			if false:
				print("    d=%.0f kind=%s score=%.0f" % [boss.global_position.distance_to(_main._players[0].global_position), shot.kind, shot.get("score", 0.0)])
			if shot.kind == "attack":
				if mode == 0:
					attacks_new += 1
				else:
					attacks_old += 1
	print("    attacks: %d / %d now, %d / %d with the old weights" % [attacks_new, trials, attacks_old, trials])
	_check(attacks_new >= attacks_old and attacks_new >= int(trials * 0.8), "it attacks far more often (%d vs %d of %d)" % [attacks_new, attacks_old, trials])
	print("misc_changes2_test: ", "FAILED (%d)" % _fails.size() if not _fails.is_empty() else "all ok")
	quit(1 if not _fails.is_empty() else 0)
