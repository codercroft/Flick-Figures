extends SceneTree
## Fat Man's phase 2 (the burst and Lil' Slugger): godot --headless -s tools/fat_phase2_test.gd --fixed-fps 60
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
	var run = root.get_node("RunManager")
	var boss = load("res://resources/figures/boss_fat_man.tres")
	var grunt = load("res://resources/figures/grunt.tres")
	var slug = boss.phase_two_figure

	print("Data")
	_check(slug != null and absf(slug.radius - 45.0) < 0.1 and slug.mass < 1.2, "Lil' Slugger data: radius 45, mass %.1f before the 3x body multiplier" % slug.mass)
	_check(slug.ability.get_script().resource_path.ends_with("slugger_ability.gd"), "it has the Slugger ability")
	var node := MapNode.new()
	node.column = 5
	node.type = MapNode.Type.BOSS
	run.node = node
	run.act = 2
	run.ascension = 0
	run.boss = boss
	run._build_lineup()
	_check(run.phase_two_flicks_needed == 1, "1 flick per turn")
	run.ascension = 11
	run._build_lineup()
	_check(run.phase_two_flicks_needed == 2, "2 flicks per turn at Boss Upgrades")
	run.ascension = 0

	print("The burst")
	await _start([_entry(grunt, 0, Vector2(540, 1250)), _entry(grunt, 0, Vector2(700, 1250))], boss)
	var fat = _main._fat_man
	_check(fat != null and fat.phase == 1 and _main._enemies.size() == 2 and fat.hands.size() == 2, "phase 1: the two hands are the only enemy figures")
	var holder = fat.hands[0]
	var held = _main._players[1]
	fat._hold(held, holder)
	await _frames(3)
	_check(fat.held_figures().size() == 1, "a hand holds a figure")
	fat.stomach.hits = fat.stomach.hits_needed - 1
	var shooter = _main._players[0]
	shooter.teleport_to(Vector2(540, 1000))
	await _frames(3)
	_main._snapshot = {}
	_main._take_snapshot()
	_flick_up(shooter)
	await _until(func(): return fat.phase == 2, 20.0)
	await _frames(5)
	_check(fat.phase == 2 and fat.stomach.bursting, "the stomach burst and phase 2 began")
	_check(fat.slugger_pending and fat.slugger == null and not fat.defeated(), "Lil' Slugger waits for the end of the player's move (not defeated)")
	await _until(func(): return fat.slugger != null and is_instance_valid(fat.slugger), 30.0)
	_check(fat.slugger != null and _main._enemies.has(fat.slugger), "Lil' Slugger is an enemy (plus the two limp hands)")
	_check(fat.hands[0].limp and fat.hands[1].limp and fat.held_figures().is_empty(), "the hands are limp and let go")
	_check(not held.held and held.collision_layer != 0 and is_instance_valid(held), "the held figure dropped, free and solid")
	_check(_main._enemy_flicks == 1, "1 enemy flick per turn")
	_check(fat.hands[0].figure.collision_layer != 0 and fat.stomach.collision_layer != 0, "limp hands and the burst stomach still block")
	var sl = fat.slugger
	_check(is_instance_valid(sl), "it is on the table")
	_check(sl.global_position.y > fat.stomach.global_position.y + 250.0, "it burst out below the stomach toward the player's side")

	print("The bat")
	await _until(func(): return _main._state == 0 and _main._all_figures_resting(), 25.0)
	await _until(func(): return sl.linear_velocity.length() < 5.0, 15.0)  # (it slides a little after bursting out)
	var shapes := 0
	for c in sl.get_children():
		if c is CollisionShape2D:
			shapes += 1
	_check(shapes == 3, "body circle + arm + bat (%d shapes)" % shapes)
	sl.launch(Vector2(0, 600) * sl.mass)
	await _frames(4)
	_check(absf(sl.angular_velocity) > 5.0, "a flick spins it (%.1f rad/s)" % sl.angular_velocity)
	var first_sign := signf(sl.angular_velocity)
	await _until(func(): return _main._all_figures_resting(), 20.0)
	_check(is_zero_approx(sl.angular_velocity), "the spin stops at rest")
	sl.launch(Vector2(0, -300) * sl.mass)
	await _frames(4)
	_check(signf(sl.angular_velocity) == -first_sign, "the spin direction alternates")
	var count := 0
	for c in sl.get_children():
		if c is CollisionShape2D:
			count += 1
	_check(not fat.defeated() and is_instance_valid(sl), "not defeated while it is on the table")
	var big = _main._players[0]
	big.teleport_to(sl.global_position + Vector2(0, 150))
	await _frames(3)
	big.launch(Vector2(0, -2400) * big.mass)
	await _until(func(): return _main._all_figures_resting(), 20.0)
	var after := 0
	for c in sl.get_children():
		if c is CollisionShape2D:
			after += 1
	_check(after == shapes, "a hard hit does not break the bat (%d shapes)" % after)

	print("Win only when it is off the table")
	if is_instance_valid(sl):
		sl.knock_off(0.1)
	await _frames(5)
	_check(fat.defeated(), "defeated once Lil' Slugger is off")

	print("AI: bat sweep and a real enemy turn")
	await _start([_entry(grunt, 0, Vector2(540, 1250)), _entry(grunt, 0, Vector2(200, 950))], boss, false)
	fat = _main._fat_man
	fat.stomach.hits = fat.stomach.hits_needed - 1
	fat.stomach._register()
	await _until(func(): return fat.phase == 2, 5.0)
	_flick_up(_main._players[0], 120.0)  # the player's move ends: Lil' Slugger bursts out as the enemy's whole turn
	await _until(func(): return _main.enemy_turns_done >= 1 and _main._state == 0 and _main._all_figures_resting(), 40.0)
	sl = fat.slugger
	sl.teleport_to(Vector2(540, 800))
	_main._players[1].teleport_to(Vector2(200, 950))
	await _frames(3)
	var choice: Dictionary = _main.ai.choose_flick([sl] as Array[Figure], _main._players, _main.board.get_table_rect(), _main.max_flick_force)
	_check(not choice.is_empty() and choice.has("impulse") or not choice.is_empty(), "the AI finds a flick (%s)" % str(choice.get("kind", "?")))
	print("    choice ", choice.keys(), " slugger ", sl.global_position, " rot ", sl.rotation)
	var turns: int = _main.enemy_turns_done
	_flick_up(_main._players[1], 250.0)  # (the other figure: the first one has flicked)
	await _until(func(): return _main.enemy_turns_done > turns and _main._state == 0, 60.0)
	print("    turns ", turns, " -> ", _main.enemy_turns_done, " state ", _main._state, " slugger ", sl.global_position if is_instance_valid(sl) else "gone")
	_check(_main.enemy_turns_done > turns, "Lil' Slugger took its enemy turn without errors")

	print("Rewind across the burst")
	await _start([_entry(grunt, 0, Vector2(540, 1000))], boss)
	fat = _main._fat_man
	fat.stomach.hits = fat.stomach.hits_needed - 1
	_main._snapshot = {}
	_main._take_snapshot()
	_flick_up(_main._players[0])
	await _until(func(): return fat.phase == 2 and fat.slugger != null and is_instance_valid(fat.slugger), 30.0)
	await _frames(5)
	_check(_main.rewind(), "rewind works after the burst")
	await _frames(5)
	print("    phase ", fat.phase, " enemies ", _main._enemies.size(), " bursting ", fat.stomach.bursting, " hits ", fat.stomach.hits, "/", fat.stomach.hits_needed)
	_check(fat.phase == 1 and _main._enemies.size() == 2 and not fat.stomach.bursting and fat.stomach.hits == fat.stomach.hits_needed - 1, "back to phase 1 with the stomach whole")
	_check(not fat.hands[0].limp, "the hands work again")

	if is_instance_valid(_main):
		_main.queue_free()
	print("\n%s" % ("ALL OK" if _fails.is_empty() else "FAILED: %s" % ", ".join(_fails)))
	quit(1 if not _fails.is_empty() else 0)
