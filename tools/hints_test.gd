extends SceneTree
## Tap / hold hints: godot --headless -s tools/hints_test.gd --fixed-fps 60 (exit 1 on failure).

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
	Setup.arena = root.get_node("RunManager").config.boss_arena
	Setup.ai_off = true
	Setup.sheet_open = false
	for e in entries:
		Setup.entries.append(e)
	Setup.prepare()
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	current_scene = _main
	await _frames(4)
	await _until(func(): return _main._state == 0)


func _hint_for(name: String, upgrade := Vector2i(-1, 0)) -> String:
	var F := "res://resources/figures/"
	await _start([_entry(load(F + name + ".tres"), 0, Vector2(540, 1500), upgrade), _entry(load(F + "grunt.tres"), 1, Vector2(540, 500))])
	_main._select(_main._players[0])
	await _frames(2)
	return _main._compute_hint()


func _all() -> void:
	await create_timer(0.5).timeout
	for case in [["alchemist", "Tap to place puddle"], ["cluster", "Tap to launch clustling"], ["pinhead", "Tap to place pin"],
			["engineer", "Tap to place turret"], ["blastoid", "Tap to fire rocket"], ["spitter", "Hold to spray"]]:
		var hint: String = await _hint_for(case[0])
		_check(hint == case[1], "%s: \"%s\" (got \"%s\")" % [case[0], case[1], hint])
	_check(await _hint_for("grunt") == "", "a plain Grunt has no hint")
	_check(await _hint_for("ghost") == "", "Ghost without Teleport: no hint")
	_main._players[0].ability.teleport = true
	_check(_main._compute_hint() == "Tap to teleport", "Ghost with Teleport: Tap to teleport")
	# used abilities hide the hint
	await _hint_for("pinhead")
	_main._players[0].placed_this_turn = true
	_check(_main._compute_hint() == "", "Pinhead: hidden once the pin is placed")
	await _hint_for("alchemist")
	_main._players[0].flickable = false
	_check(_main._compute_hint() == "", "Alchemist: hidden once its action is used")
	# the UI shows it large on a backing
	await _hint_for("pinhead")
	_main.ui.set_hint("Tap to place pin")
	_check(_main.ui.hint_panel.visible and _main.ui.hint_label.get_theme_font_size("font_size") == 66, "the hint panel shows at 66 px")
	_main.ui.set_hint("")
	_check(not _main.ui.hint_panel.visible, "and hides again")
	# Wikka Wat while moving, Magnet pulse
	await _start([_entry(load("res://resources/figures/wikka_wat.tres"), 0, Vector2(540, 1500))])
	var w = _main._players[0]
	_check(_main._compute_hint() == "", "Wikka Wat: no hint at rest")
	w.launch(Vector2(0, -2400) * w.mass)
	_main._state = _main.State.SETTLING
	_main.turret_side = 0
	await _frames(6)
	_check(_main._compute_hint() == "Tap to reverse", "Wikka Wat: Tap to reverse while moving")
	await _start([_entry(load("res://resources/figures/magnet.tres"), 0, Vector2(540, 1500))])
	var mg = _main._players[0]
	mg.ability.push_enabled = true
	mg.launch(Vector2(0, -2400) * mg.mass)
	_main._state = _main.State.SETTLING
	_main.turret_side = 0
	await _frames(6)
	_check(_main._compute_hint() == "Tap to pulse", "Magnet with Repel Pulse: Tap to pulse while moving")
	# bonus flick
	await _start([_entry(load("res://resources/figures/speedo.tres"), 0, Vector2(540, 1500))])
	_main._bonus_figure = _main._players[0]
	_main._bonus_mode = "flick"
	_check(_main._compute_hint() == "Flick again, or Skip", "bonus flick hint")
	print("FAILED: ", _fails.size() if not _fails.is_empty() else "none")
	quit(1 if not _fails.is_empty() else 0)
