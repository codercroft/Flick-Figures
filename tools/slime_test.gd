extends SceneTree
## Slime boss: explosions split it: godot --headless --fixed-fps 60 -s tools/slime_test.gd (exit 1 on failure).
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


func _entry(data, team: int, pos: Vector2) -> Dictionary:
	return {"data": data, "team": team, "pos": pos, "equipment": null, "finish": null, "upgrade": Vector2i(-1, 0), "node": null}


func _start(entries: Array, boss, ai_off := true, ascension := 0) -> void:
	if is_instance_valid(_main):
		_main.queue_free()
		await _frames(3)
	var Setup = load("res://scripts/sandbox_setup.gd")
	Setup.begin()
	Setup.lineup_kind = "boss"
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


func _flick_up(fig, drag := 700.0) -> void:
	_main._on_press(0, fig.global_position)
	_main._release_aim(fig.global_position + Vector2(0, drag))


## Waits real time (the slimes' grace period uses the wall clock, not the fixed-fps game clock).
func _wall(ms: int) -> void:
	var until := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < until:
		await process_frame


func _slimes() -> Array:
	return _main._enemies.filter(func(e): return is_instance_valid(e) and not e.knocked_off)


func _all() -> void:
	await create_timer(0.5).timeout
	var boss = load("res://resources/figures/boss_slime.tres")

	print("A weak explosion splits the Large slime")
	await _start([], boss)
	var s = _slimes()
	_check(s.size() == 1, "one large slime at the start (%d)" % s.size())
	var large = s[0]
	await _wall(600)  # (past the 0.5 s grace)
	var radius_before: float = large.radius
	Figure.blast(_main.get_tree(), large.global_position + Vector2(0, 120), 200.0, 50.0, null, null, 0)
	await _frames(6)
	s = _slimes()
	_check(s.size() == 2, "two medium pieces after a tiny blast (%d)" % s.size())
	_check(s.size() > 0 and s[0].radius < radius_before, "the pieces are smaller")

	print("Fresh pieces ignore the same blast (grace), later ones split")
	Figure.blast(_main.get_tree(), s[0].global_position, 200.0, 50.0, null, null, 0)
	await _frames(6)
	_check(_slimes().size() == 2, "no second split inside the grace time (%d)" % _slimes().size())
	await _wall(600)
	Figure.blast(_main.get_tree(), s[0].global_position, 200.0, 50.0, null, null, 0)
	await _frames(6)
	var after := _slimes()
	_check(after.size() >= 3, "a Medium piece splits after the grace time (%d)" % after.size())

	print("Small pieces never split")
	var small = null
	for e in after:
		if small == null or e.radius < small.radius:
			small = e
	var smallest_r: float = small.radius
	await _wall(600)
	var count_before := _slimes().size()
	for e in _slimes():
		if e.radius <= smallest_r + 0.5:
			Figure.blast(_main.get_tree(), e.global_position, 150.0, 50.0, null, null, 0)
	await _frames(6)
	var smalls := _slimes().filter(func(e): return e.radius <= smallest_r + 0.5)
	_check(not smalls.is_empty(), "small pieces exist")
	# (only the smaller-than-small count matters: a small piece must not produce anything tinier)
	var tiniest := 1.0e9
	for e in _slimes():
		tiniest = minf(tiniest, e.radius)
	_check(tiniest >= smallest_r - 0.5, "no piece is smaller than a Small one after blasting them")

	print("Boss Upgrades: three pieces")
	await _start([], boss, true, 11)
	var big = _slimes()[0]
	await _wall(600)
	Figure.blast(_main.get_tree(), big.global_position + Vector2(0, 100), 200.0, 50.0, null, null, 0)
	await _frames(6)
	var n := _slimes().size()
	print("  pieces at Ascension 10: ", n)
	_check(n == 3, "Boss Upgrades split into three (%d pieces)" % n)

	print("ALL OK" if _fails.is_empty() else "FAILED: %s" % str(_fails))
	quit(0 if _fails.is_empty() else 1)
