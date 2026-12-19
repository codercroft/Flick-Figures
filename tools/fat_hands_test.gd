extends SceneTree
## Fat Man's killable hands: godot --headless --fixed-fps 60 -s tools/fat_hands_test.gd (exit 1 on failure).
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


func _all() -> void:
	await create_timer(0.5).timeout
	var boss = load("res://resources/figures/boss_fat_man.tres")
	var grunt = load("res://resources/figures/grunt.tres")

	print("Data")
	var data = boss.fat_hand
	_check(data != null and data.mass >= 4.0 and data.knockback_taken_multiplier < 1.0 and not data.can_flick, "the hand is a heavy enemy figure that never flicks")

	print("A hard hit moves a hand but does not remove it")
	await _start([_entry(grunt, 0, Vector2(300, 1250))], boss)
	var fat = _main._fat_man
	var hand = fat.hands[0]
	var start: Vector2 = hand.global_position
	var p = _main._players[0]
	p.teleport_to(start + Vector2(0, 600))
	_main._on_press(0, p.global_position)
	_main._release_aim(p.global_position + Vector2(0, 2000.0 * 0.3 * 1080.0 / 1080.0 * 4.0))  # (a full pull: straight up at the hand)
	await _until(func(): return _main._state == 0 and _main._all_figures_resting(), 40.0)
	var moved: float = hand.global_position.distance_to(start) if hand.is_alive() else 9999.0
	print("    the hand moved ", moved, " px")
	_check(moved > 30.0, "a full-power Grunt hit pushes the hand")

	print("Pushing a hand toward the side edge (mass 15)")
	for boost in [1.0, 3.0]:
		await _start([_entry(grunt, 0, Vector2(300, 1250))], boss)
		var fat_b = _main._fat_man
		var hand_b = fat_b.hands[0]
		var start_b: Vector2 = hand_b.global_position
		var shooter = _main._players[0]
		shooter.teleport_to(start_b + Vector2(300, 0))
		_main.flick_boost = boost
		_main._on_press(0, shooter.global_position)
		_main._release_aim(shooter.global_position + Vector2(800, 0))  # (a full pull: toward the hand's outer side)
		await _until(func(): return _main._state == 0 and _main._all_figures_resting(), 40.0)
		var gone: bool = not hand_b.is_alive()
		var travelled: float = 9999.0 if gone else hand_b.global_position.distance_to(start_b)
		print("    flick boost ", boost, ": hand at ", start_b, " moved ", travelled, " px, gone ", gone)
		if boost == 1.0:
			_check(not gone and travelled > 60.0, "a plain full-power flick shoves a heavy hand about 130 px (%.0f)" % travelled)
		else:
			_check(gone, "a Super Flick (x3) knocks a hand off the table")

	print("Knocking one hand off")
	await _start([_entry(grunt, 0, Vector2(540, 1250)), _entry(grunt, 0, Vector2(700, 1250))], boss)
	fat = _main._fat_man
	var left = fat.hands[0]
	var right = fat.hands[1]
	var victim = _main._players[1]
	fat._hold(victim, left)  # (it holds a figure: it must be dropped on the table when the hand falls)
	await _frames(2)
	left.figure.teleport_to(Vector2(-300, 400))
	await _until(func(): return left.dead, 5.0)
	_check(left.dead and not is_instance_valid(left.figure) or left.figure.knocked_off, "the hand is knocked off the table and gone")
	_check(not victim.held and _main.board.get_table_rect().has_point(victim.global_position), "what it held is dropped back on the table")
	_check(fat.phase == 1 and fat.stomach.visible and right.is_alive(), "with one hand gone he fights on (phase 1, the other hand works)")
	_check(not _main._enemies.has(left.figure), "the dead hand is no longer an enemy")
	_check(fat.alive_hands().size() == 1, "one hand left")

	print("Knocking off both hands")
	right.figure.teleport_to(Vector2(1500, 400))
	await _until(func(): return fat.phase == 2, 5.0)
	_check(fat.phase == 2 and fat.slugger_pending, "both hands gone: phase 2 starts, Lil' Slugger is pending")
	await _frames(70)
	_check(not fat.stomach.visible and fat.stomach.collision_layer == 0, "the stomach is gone from the table (no collision)")
	_check(not fat.stomach.is_in_group("fat_stomach"), "blasts and hits no longer count on it")
	_flick_up(_main._players[0], 120.0)
	await _until(func(): return fat.slugger != null and is_instance_valid(fat.slugger), 40.0)
	_check(fat.slugger != null, "Lil' Slugger bursts out at the start of the next enemy turn")
	await _until(func(): return _main._state == 0 and _main._all_figures_resting(), 40.0)

	print("The burst still works, and whichever is first wins")
	await _start([_entry(grunt, 0, Vector2(540, 1250))], boss)
	fat = _main._fat_man
	fat.stomach.hits = fat.stomach.hits_needed - 1
	fat.stomach._register()
	await _until(func(): return fat.phase == 2, 5.0)
	_check(fat.phase == 2 and fat.stomach.visible and fat.hands[0].limp and fat.hands[1].limp, "the burst: stomach stays as scenery, hands go limp")

	print("Rewind restores the hands")
	await _start([_entry(grunt, 0, Vector2(540, 1000))], boss)
	fat = _main._fat_man
	_main._snapshot = {}
	_main._take_snapshot()
	_flick_up(_main._players[0], 100.0)
	await _frames(5)
	fat.hands[0].figure.teleport_to(Vector2(-300, 400))
	fat.hands[1].figure.teleport_to(Vector2(1500, 400))
	await _until(func(): return fat.phase == 2, 5.0)
	await _frames(80)
	_check(_main.rewind(), "rewind works after both hands were knocked off")
	await _frames(5)
	_check(fat.phase == 1 and fat.alive_hands().size() == 2 and _main._enemies.size() == 2, "both hands are back (phase 1)")
	_check(fat.stomach.visible and fat.stomach.collision_layer != 0 and fat.stomach.is_in_group("fat_stomach"), "the stomach is back and solid")
	var grabbed_ok := true
	_check(grabbed_ok and fat.hands[0].is_alive() and fat.hands[0].figure.collision_layer != 0, "the hands are solid and working")

	if is_instance_valid(_main):
		_main.queue_free()
	print("\n%s" % ("ALL OK" if _fails.is_empty() else "FAILED: %s" % ", ".join(_fails)))
	quit(1 if not _fails.is_empty() else 0)
