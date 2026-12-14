extends SceneTree
## Fat Man grabs on one turn and throws on the next: godot --headless -s tools/fat_throw_test.gd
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
	var fat_boss = load("res://resources/figures/boss_fat_man.tres")
	print("Fat Man: grab on one turn, throw on the next")
	await _start([_entry(grunt, 0, Vector2(540, 1500)), _entry(grunt, 0, Vector2(300, 1500)), _entry(grunt, 0, Vector2(780, 1500))], fat_boss, true)
	var fat = _main._fat_man
	var start := {}
	for p in _main._players:
		start[p] = p.global_position
	var msg: String = await fat.take_turn(_main._players, _main.board.get_table_rect(), _main.ai)
	print("  message: ", msg)
	var held = fat.held_figures()
	_check(held.size() == 1 and fat._thrown == null, "turn 1 only GRABS: one figure is held, nothing thrown yet")
	var grabbed: Figure = held[0]
	_check(grabbed.held and grabbed.collision_layer == 0, "the held figure cannot be hit or pushed")
	_check(not _main._flick_pool().has(grabbed), "the held figure cannot be flicked")
	fat.finish_throw()
	await _until(func(): return _main._all_figures_resting(), 20.0)
	_check(fat.held_figures().size() == 1, "it is still held between turns")
	var msg2: String = await fat.take_turn(_main._players, _main.board.get_table_rect(), _main.ai)
	var thrown = fat._thrown
	_check(thrown == grabbed and fat._holder() == null, "turn 2 THROWS the same figure (nothing held afterwards)")
	await _until(func(): return _main._all_figures_resting(), 20.0)
	fat.finish_throw()
	var moved := 0
	var detail := ""
	for p in start.keys():
		if p == thrown:
			continue
		var d: float = 9999.0 if (not is_instance_valid(p) or p.knocked_off) else p.global_position.distance_to(start[p])
		detail += " %.0f" % d
		if d > 40.0:
			moved += 1
	print("  other figures moved:", detail)
	_check(moved >= 1, "the thrown figure hit and knocked back a figure on the deck")
	# a plain (non-lethal) throw: two figures on the deck, the thrown one must shove the other one clearly
	await _start([_entry(grunt, 0, Vector2(540, 1500)), _entry(grunt, 0, Vector2(540, 1640))], fat_boss, true)
	fat = _main._fat_man
	var s0: Vector2 = _main._players[0].global_position
	var s1: Vector2 = _main._players[1].global_position
	await fat.take_turn(_main._players, _main.board.get_table_rect(), _main.ai)  # grab
	fat.finish_throw()
	await fat.take_turn(_main._players, _main.board.get_table_rect(), _main.ai)  # throw
	thrown = fat._thrown
	await _until(func(): return _main._all_figures_resting(), 20.0)
	var other = _main._players[0] if _main._players[0] != thrown else (_main._players[1] if _main._players.size() > 1 else null)
	var shoved: bool = other == null or not is_instance_valid(other) or other.knocked_off or other.global_position.distance_to(s0 if other.global_position.distance_to(s0) < other.global_position.distance_to(s1) else s1) > 80.0
	_check(shoved, "a thrown figure shoves the figure it hits on the deck by more than a nudge")
	if not _fails.is_empty():
		print("FAILS: ", _fails)
		quit(1)
		return
	print("ALL OK")
	quit(0)
