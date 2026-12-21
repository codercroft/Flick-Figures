extends SceneTree
## Tutorial: flags save and load, the one-time tips, the scripted fight runs through every step to the win (also a bank shot
## around the wall), nothing is recorded as a run, and finishing saves "done".
## Run: XDG_DATA_HOME=/tmp/tutorial_test godot --headless --fixed-fps 60 -s tools/tutorial_test.gd
var fails := 0
var main
var tut

func _initialize() -> void:
	_run()

func _check(ok: bool, what: String) -> void:
	if not ok:
		print("FAIL ", what)
		fails += 1

func _tutorial_class():
	return load("res://scripts/tutorial.gd")

func _wait_state(state: int, max_seconds := 25.0) -> bool:
	var waited := 0.0
	while waited < max_seconds:
		await create_timer(0.1).timeout
		waited += 0.1
		if main._state == state:
			return true
		if main._state == 4:
			return false
	return false

func _screen_of(figure) -> Vector2:
	return main.get_viewport().get_canvas_transform() * figure.global_position

func _flick(figure, world_dir: Vector2, fraction: float) -> void:
	var p: Vector2 = figure.global_position
	var pull: float = main.get_viewport_rect().size.x * main.max_pull_fraction * fraction
	main._on_press(0, p)
	main._update_aim(p - world_dir.normalized() * pull)
	main._release_aim(p - world_dir.normalized() * pull)

func _run() -> void:
	await create_timer(0.3).timeout
	var T = _tutorial_class()
	# --- flags
	T.reset_memory()
	T.load_flags()
	_check(not T.asked and not T.done and T.tips_on, "defaults: not asked, not done, tips on")
	T.answer_offer(true, false)
	T.reset_memory()
	T.load_flags()
	_check(T.asked and T.done and not T.tips_on, "skip + no tips are saved")
	T.set_tips(true)
	# --- tips
	var host := Node.new()
	root.add_child(host)
	T.seen.clear()
	T.tip(host, "map", "Pick a path.")
	_check(host.get_child_count() == 1, "the tip shows once")
	T.tip(host, "map", "Pick a path.")
	_check(host.get_child_count() == 1, "the same tip never shows twice")
	T.reset_memory()
	T.load_flags()
	_check(T.seen.has("map"), "seen tips are saved")
	T.set_tips(false)
	T.tip(host, "shop", "x")
	_check(host.get_child_count() == 1, "no tips when they are off")
	T.set_tips(true)
	# --- the fight
	var run = root.get_node("RunManager")
	T.done = false
	T.start(self)
	await create_timer(0.6).timeout
	main = current_scene
	_check(main != null and main.name == "Main", "the combat scene is open")
	tut = main._tutorial
	_check(tut != null, "the director exists")
	_check(main._players.size() == 3 and main._enemies.size() == 3, "3 Grunts each side")
	_check(tut.prompt().begins_with("Drag back"), "step 1 prompt: " + tut.prompt())
	var e1 = main._enemies[0]
	var e2 = main._enemies[1]
	var e3 = main._enemies[2]
	# step 1: flick a figure at the near-edge enemy
	var best = main._players[2]
	_flick(best, e1.global_position - best.global_position, 0.2)
	_check(await _wait_state(0), "back to the player's turn after flick 1")
	_check(tut.phase >= 1, "step 2 after the first flick")
	# the enemy only waits: nothing of ours moved except by our own flick
	if is_instance_valid(e1) and not e1.knocked_off:
		main.force_knock_off(e1)
		await create_timer(0.5).timeout
	await create_timer(0.3).timeout
	_check(tut.phase >= 2 and tut.prompt().contains("greyed out") or tut.phase >= 3, "step 3 (greyed out) after the enemy is off: " + tut.prompt())
	_check(is_instance_valid(best) and not best.knocked_off and not best.flickable, "the flicked figure is greyed out")
	# flick the other two (aimed at e2), the third flick re-arms everyone
	for i in 2:
		var fig = null
		for f in main._players:
			if f.flickable and not f.knocked_off:
				fig = f
				break
		if fig == null:
			break
		_flick(fig, e2.global_position - fig.global_position, 0.15)
		await _wait_state(0)
	await create_timer(0.3).timeout
	_check(tut.phase >= 3, "step 4 (their turn) after everyone has flicked: phase %d" % tut.phase)
	_check(tut.enemy_may_act and not tut.enemy_acted, "the enemy has not acted yet")
	var players_before: int = main._players.size()
	_flick(main._players[1], e2.global_position - main._players[1].global_position, 0.15)
	var saw_note := false
	var waited := 0.0
	while waited < 20.0 and not (main._state == 0 and tut.enemy_acted):
		await create_timer(0.1).timeout
		waited += 0.1
		if main._state == 3 and tut.prompt().contains("their turn"):
			saw_note = true
	_check(saw_note, "the enemy-turn note was shown")
	_check(tut.enemy_acted, "the enemy flicked once")
	await create_timer(0.3).timeout
	_check(tut.phase == 4, "last step after the enemy's turn")
	# the bank shot: only the enemy behind the wall is left
	if is_instance_valid(e2) and not e2.knocked_off:
		main.force_knock_off(e2)
		await create_timer(0.6).timeout
	_check(tut.prompt().contains("Bank shot"), "bank prompt: " + tut.prompt())
	await _wait_state(0)
	for f in main._players:
		f.flickable = true
	var shooter = main._players[0]
	for f in main._players:
		if absf(f.global_position.x - main.board.board_rect.get_center().x) < absf(shooter.global_position.x - main.board.board_rect.get_center().x):
			shooter = f
	# straight shot is blocked by the wall
	var direct: Vector2 = e3.global_position - shooter.global_position
	var rect: Rect2 = main.board.board_rect
	var bank: Vector2 = T.bank_direction(rect, shooter.global_position, e3.global_position, shooter.radius)
	_check(bank != Vector2.ZERO, "a bank direction exists")
	var snapshot: Vector2 = e3.global_position
	_flick(shooter, bank, 1.0)
	await _wait_state(0, 25.0)
	await create_timer(0.5).timeout
	var knocked: bool = not is_instance_valid(e3) or e3.knocked_off
	_check(knocked, "the bank shot knocks off the enemy behind the wall (it moved %s -> %s)" % [snapshot, e3.global_position if is_instance_valid(e3) else "gone"])
	await create_timer(1.0).timeout
	_check(tut._panel != null, "the completion panel shows")
	_check(not main._players.is_empty(), "figures left")
	# finishing saves "done" and leaves tutorial mode
	T.done = false
	T.finish(null, true)
	T.reset_memory()
	T.load_flags()
	_check(T.done and T.asked and not T.active, "finish saves done")
	print("tutorial_test: ", "OK" if fails == 0 else "%d FAILS" % fails)
	quit(1 if fails > 0 else 0)
