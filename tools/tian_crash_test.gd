extends SceneTree
## Regression: Tian Tian's cinematic in REAL combats (the sandbox never ends a fight): last enemy, target knocked off before
## the deer, boss / odd bodies, and a fight that ends or a scene that is freed mid-cinematic. Fails on any script error line
## in the output (run through tools/tian_crash_run.sh, which greps the log) and on a frozen physics world.
##   XDG_DATA_HOME=/tmp/xdg_t godot --headless --fixed-fps 60 -s tools/tian_crash_test.gd
var _fails: Array[String] = []
var _main: Node
var _run
var Cin


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails.append(what)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _until(cond: Callable, seconds := 30.0) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call():
			return true
		await create_timer(0.05).timeout
		t += 0.05
	return cond.call()


func _fig(name: String):
	return load("res://resources/figures/%s.tres" % name)


## A real combat with Tian Tian (tier 0-3) in slot 0 and exactly the enemies in `foes` ([[FigureData, Vector2], ...]).
func _start(tier: int, foes: Array) -> void:
	if is_instance_valid(_main):
		_main.queue_free()
		await _frames(3)
	_run.start_new_run(0)
	_run.deck[0] = _fig("tian_tian")
	_run.deck_upgrade[0] = Vector2i(0, tier) if tier > 0 else Vector2i(-1, 0)
	_run.enter_node(_run.reachable_nodes()[0])
	_main = load("res://scenes/main.tscn").instantiate()
	_main.enemy_think_time = 0.05
	root.add_child(_main)
	current_scene = _main
	await _frames(5)
	await _until(func(): return _main._state == 0)
	for e in _main._enemies:
		e.queue_free()
	_main._enemies.clear()
	for f in foes:
		_main._enemies.append(_main._spawn_figure(1, f[0], f[1], null, null, Vector2i(-1, 0), _run.enemy_scale(0)))
	await _frames(3)


func _flick_at(target_pos: Vector2) -> void:
	var tian = _main._players[0]
	var from: Vector2 = tian.global_position
	var away := (from - target_pos).normalized()
	_main._on_press(0, from)
	_main._update_aim(from + away * 150.0)
	_main._release_aim(from + away * 150.0)


## Runs one scenario to its end. The scene may be replaced (the fight was won), which must not crash anything.
func _scenario(label: String, tier: int, foes: Array, aim: Vector2) -> void:
	print(label)
	await _start(tier, foes)
	var tian = _main._players[0]
	_main.turret_side = 0
	_flick_at(aim)
	var started := await _until(func(): return not is_instance_valid(_main) or _main.cinematic_busy > 0 or _main._state != 1, 8.0)
	var done := await _until(func(): return not is_instance_valid(_main) or (_main.cinematic_busy == 0 and (_main._state == 0 or _main._state == 4)), 90.0)
	await _frames(30)
	_check(done, "%s: the fight carries on or ends (no hang)" % label)
	if is_instance_valid(_main):
		_check(_main.cinematic_busy == 0, "%s: busy counter back to 0" % label)
	await _frames(10)


func _all() -> void:
	await create_timer(0.5).timeout
	_run = root.get_node("RunManager")
	Cin = load("res://scripts/tian_cinematic.gd")
	Cin.set_speed(10.0)
	var grunt = _fig("grunt")
	for tier in [0, 1, 2, 3]:
		await _scenario("T%d last enemy straight ahead" % tier, tier, [[grunt, Vector2(540, 900)]], Vector2(540, 900))
		await _scenario("T%d target near the edge (knocked off by the first hit)" % tier, tier, [[grunt, Vector2(540, 380)], [grunt, Vector2(300, 700)]], Vector2(540, 380))
		await _scenario("T%d two enemies, one lane" % tier, tier, [[grunt, Vector2(540, 900)], [grunt, Vector2(540, 650)]], Vector2(540, 900))
	for name in ["trangle", "skull_o_tron", "wall_piece", "cluster", "slime_large", "sniper"]:
		var data = _fig(name)
		await _scenario("T3 vs %s" % name, 3, [[data, Vector2(540, 900)]], Vector2(540, 900))
		await _scenario("T0 vs %s" % name, 0, [[data, Vector2(540, 900)]], Vector2(540, 900))
	# Hazards injected while the cinematic plays (tier 3: every stage is long enough to hit one)
	Cin.set_speed(2.5)
	var grunt2 = grunt
	for hazard in ["main_freed", "tian_off", "tian_freed", "enemies_freed", "target_freed", "game_over"]:
		for tier in [0, 3]:
			print("hazard %s T%d" % [hazard, tier])
			await _start(tier, [[grunt2, Vector2(540, 900)], [grunt2, Vector2(300, 700)]])
			var m = _main
			var tian = m._players[0]
			var target = m._enemies[0]
			m.turret_side = 0
			_flick_at(Vector2(540, 900))
			await _until(func(): return m.cinematic_busy > 0, 8.0)
			await create_timer(0.35 if tier == 3 else 0.12).timeout
			match hazard:
				"main_freed":
					m.queue_free()
				"tian_off":
					m._players.erase(tian)
					tian.knock_off(0.05)
				"tian_freed":
					m._players.erase(tian)
					tian.queue_free()
				"enemies_freed":
					for e in m._enemies.duplicate():
						m._enemies.erase(e)
						e.queue_free()
				"target_freed":
					m._enemies.erase(target)
					target.queue_free()
				"game_over":
					m._end_game(true)
			await create_timer(4.0).timeout
			_check(not is_instance_valid(m) or m.cinematic_busy == 0, "hazard %s T%d: the cinematic ended (busy %s)" % [hazard, tier, str(m.cinematic_busy) if is_instance_valid(m) else "freed"])
			var probe := RigidBody2D.new()  # a world that is still stopped would never move this
			probe.gravity_scale = 0.0
			root.add_child(probe)
			probe.linear_velocity = Vector2(200, 0)
			var x0 := probe.position.x
			await _frames(6)
			_check(probe.position.x > x0 + 1.0, "hazard %s T%d: physics is running" % [hazard, tier])
			probe.queue_free()
	print("ALL OK" if _fails.is_empty() else "FAILED: %s" % str(_fails))
	quit(0 if _fails.is_empty() else 1)
