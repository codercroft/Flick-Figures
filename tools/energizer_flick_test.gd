extends SceneTree
## Energizer recharge timing (2026-12-21): a recharged flicker never gets an immediate flick (only Instant Recharge).
## godot --headless --fixed-fps 60 -s tools/upgrade_rework_test.gd (XDG_DATA_HOME to a temp folder)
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


func _entry(data, team: int, pos: Vector2, upgrade := Vector2i(-1, 0)) -> Dictionary:
	return {"data": data, "team": team, "pos": pos, "equipment": null, "finish": null, "upgrade": upgrade, "node": null}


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


func _fig(name: String):
	return load("res://resources/figures/%s.tres" % name)


func _flick(fig: Node, drag := 100.0) -> void:
	var p: Vector2 = fig.global_position
	_main._on_press(0, p)
	_main._update_aim(p + Vector2(0, drag))
	_main._release_aim(p + Vector2(0, drag))


func _settle() -> void:
	await _frames(10)
	await _until(func(): return _main._state != 2, 20.0)
	await _frames(5)


## `energizer_flicks`: Energizer flicks into the ally (else the ally flicks into Energizer).
func _case(upgrade: Vector2i, energizer_flicks: bool) -> Dictionary:
	var en = _fig("energizer")
	var grunt = run.config.starting_figure
	var en_y := 1000 if energizer_flicks else 800
	var ally_y := 800 if energizer_flicks else 1000
	await _start([_entry(en, 0, Vector2(540, en_y), upgrade), _entry(grunt, 0, Vector2(540, ally_y)), _entry(grunt, 1, Vector2(100, 400))])
	var e0 = _main._players[0]
	var ally = _main._players[1]
	if energizer_flicks:
		ally.flickable = false  # it already went this cycle
		ally.turn_flicks = 1
		await _flick(e0)
	else:
		e0.flickable = false
		await _flick(ally)
	await _settle()
	var target = ally if energizer_flicks else e0
	var rest := Vector2(540, 800)
	var moved: bool = not is_instance_valid(target) or target.global_position.distance_to(rest) > 20.0
	var result := {
		"moved": moved,
		"recharged": is_instance_valid(ally) and ally.flickable,
		"immediate": _main._bonus_figure == ally,
		"turn_flicks": ally.turn_flicks if is_instance_valid(ally) else -1,
	}
	return result


func _all() -> void:
	run = root.get_node("RunManager")
	await process_frame
	run.start_new_run(0)
	var NONE := Vector2i(-1, 0)
	var ALWAYS := Vector2i(0, 1)
	var INSTANT := Vector2i(1, 3)
	var r
	print("Energizer hits ally (its own flick)")
	r = await _case(NONE, true)
	_check(r.moved and r.recharged and not r.immediate, "base: ally recharged for the next turn, no immediate flick %s" % str(r))
	r = await _case(ALWAYS, true)
	_check(r.moved and r.recharged and not r.immediate, "Always On: same %s" % str(r))
	r = await _case(INSTANT, true)
	_check(r.moved and r.recharged and r.immediate, "Instant Recharge: the ally flicks again right now %s" % str(r))
	print("Ally flicks into Energizer (the ally's own turn)")
	r = await _case(NONE, false)
	_check(r.moved and not r.recharged and not r.immediate, "base: nothing happens %s" % str(r))
	r = await _case(ALWAYS, false)
	_check(r.moved and r.recharged and not r.immediate, "Always On: recharged for the NEXT turn, NOT an immediate flick %s" % str(r))
	_check(r.turn_flicks >= 1, "(its flick for this turn is still counted)")
	_main._start_player_turn()
	var ally = _main._players[1]
	_check(ally.flickable and ally.turn_flicks == 0, "and it can flick again next turn")
	print("energizer_flick_test: ", "FAILED (%d)" % _fails.size() if not _fails.is_empty() else "all ok")
	quit(1 if not _fails.is_empty() else 0)
