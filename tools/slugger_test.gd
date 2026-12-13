extends SceneTree
## Lil' Slugger (phase 2 body): godot --headless -s tools/slugger_test.gd --fixed-fps 60
## (exit 1 on failure; also look for "SCRIPT ERROR" in the output).

var _fails: Array[String] = []
var _main: Node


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


func _until(cond: Callable, seconds := 40.0) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call():
			return true
		await create_timer(0.1).timeout
		t += 0.1
	return cond.call()


func _entry(data, team: int, pos: Vector2, upgrade := Vector2i(-1, 0)) -> Dictionary:
	return {"data": data, "team": team, "pos": pos, "equipment": null, "finish": null, "upgrade": upgrade, "node": null}


## Starts a sandbox combat: `boss` (a BossData) as the lineup, or none, plus the placed figures.
func _start(entries: Array, boss = null, ai_off := true, ascension := 0) -> void:
	if is_instance_valid(_main):
		_main.queue_free()
		await _frames(3)
	var Setup = load("res://scripts/sandbox_setup.gd")
	Setup.begin()
	Setup.lineup_kind = "boss" if boss != null else "none"
	Setup.boss = boss
	Setup.ascension = ascension
	Setup.arena = root.get_node("RunManager").config.boss_arena
	Setup.ai_off = ai_off
	for e in entries:
		Setup.entries.append(e)
	Setup.prepare()
	_main = load("res://scenes/main.tscn").instantiate()
	_main.enemy_think_time = 0.05
	root.add_child(_main)
	current_scene = _main
	await _frames(4)
	await _until(func(): return _main._state == 0)


func _flick(fig: Node, drag := Vector2(0, 400)) -> void:
	var p: Vector2 = fig.global_position
	_main._on_press(0, p)
	_main._release_aim(p + drag)


func _settled() -> bool:
	return _main._state == 0 and _main._all_figures_resting()


func _all() -> void:
	await create_timer(0.5).timeout
	var grunt = load("res://resources/figures/grunt.tres")
	var slugger = load("res://resources/figures/lil_slugger.tres")
	print("Heavier body")
	await _start([_entry(grunt, 0, Vector2(540, 1500)), _entry(slugger, 1, Vector2(540, 500))], null, true)
	var sl = null
	for e in _main._enemies:
		sl = e
	_check(sl != null and sl.mass > 2.9, "Lil' Slugger is 3x heavier (mass %.2f)" % sl.mass)
	print("No knockback on its own turn")
	var results := {}
	for side in [1, 0]:
		await _start([_entry(grunt, 0, Vector2(540, 900)), _entry(slugger, 1, Vector2(540, 500))], null, true)
		sl = _main._enemies[0]
		var g = _main._players[0]
		_main.turret_side = side  # 1 = the enemy's turn (its own), 0 = the player's turn
		await _frames(3)
		sl.launch(Vector2(0, 900) * sl.mass)
		var hit := false
		for i in 200:
			await physics_frame
			if g.linear_velocity.length() > 100.0:
				hit = true
				break
		await _frames(2)
		results[side] = sl.linear_velocity.y
		print("  side ", side, " hit ", hit, " slugger y-speed right after the hit ", sl.linear_velocity.y)
	_check(results[1] > 600.0, "own turn: it plows on after the hit (%.0f px/s)" % results[1])
	_check(results[0] < results[1] * 0.8, "player's turn: it slows down from the same hit (%.0f vs %.0f)" % [results[0], results[1]])
	print("Explosions")
	await _start([_entry(grunt, 0, Vector2(540, 1500)), _entry(slugger, 1, Vector2(540, 700))], null, true)
	sl = _main._enemies[0]
	var src = _main._players[0]
	_main.turret_side = 1
	sl.take_explosion(Vector2(0, 3000), src)
	await _frames(5)
	_check(sl.linear_velocity.length() < 20.0, "an explosion does not push it on its own turn")
	_main.turret_side = 0
	sl.take_explosion(Vector2(0, 3000), src)
	await _frames(5)
	_check(sl.linear_velocity.length() > 100.0, "an explosion pushes it on the player's turn")
	print("Defensive swing")
	await _start([_entry(grunt, 0, Vector2(540, 1150)), _entry(slugger, 1, Vector2(540, 600))], null, true)
	sl = _main._enemies[0]
	var g2 = _main._players[0]
	_main.turret_side = 0
	await _frames(3)
	g2.launch(Vector2(0, -900) * g2.mass)
	var max_spin := 0.0
	var swings := 0
	var was := 0.0
	var closest := 99999.0
	for i in 200:
		await physics_frame
		if not is_instance_valid(g2):
			break
		max_spin = maxf(max_spin, absf(sl.angular_velocity))
		if sl.ability._swing_left > was + 0.2:
			swings += 1
		was = sl.ability._swing_left
		closest = minf(closest, g2.global_position.distance_to(sl.global_position))
	_check(swings == 1 and max_spin > 10.0, "it swings the bat once at a figure flicked toward it (%d swings, spin %.1f)" % [swings, max_spin])
	_check(sl.turn_flicks == 0, "the swing does not use its flick")
	print("   closest approach ", closest)
	if not _fails.is_empty():
		print("FAILS: ", _fails)
		quit(1)
		return
	print("ALL OK")
	quit(0)
