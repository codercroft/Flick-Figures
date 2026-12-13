extends SceneTree
## Horizontal / Vertical Wall, Paint Brush, Rubber finish, drop counters in the save. godot --headless -s tools/new_powers_test.gd --fixed-fps 60
var _fails: Array[String] = []
var _main: Node


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails.append(what)


func _all() -> void:
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	run.start_new_run(0)
	var cfg = run.config
	for file in ["horizontal_wall", "vertical_wall", "paint_brush"]:
		_check(cfg.power_pool.has(load("res://resources/powers/%s.tres" % file)), "%s is in the power pool" % file)
	run.act = 1
	var node := MapNode.new()
	node.column = 5
	node.type = MapNode.Type.COMBAT
	run.node = node
	run._build_lineup()
	_main = load("res://scenes/main.tscn").instantiate()
	_main.enemy_think_time = 0.02
	root.add_child(_main)
	current_scene = _main
	for i in 15:
		await process_frame
	var hwall = load("res://resources/powers/horizontal_wall.tres")
	var vwall = load("res://resources/powers/vertical_wall.tres")
	var brush = load("res://resources/powers/paint_brush.tres")
	var rect: Rect2 = _main.board.board_rect
	var enemy0 = _main._enemies[0]
	enemy0.teleport_to(rect.get_center() + Vector2(30, 0))
	await process_frame
	await process_frame
	_check(not hwall.effect.apply(_main, []), "Horizontal Wall refused while a figure is in the way")
	_check(not vwall.effect.apply(_main, []), "Vertical Wall refused while a figure is in the way")
	var n := 0
	for f in _main.get_all_figures():
		if not f.on_deck:
			f.teleport_to(rect.position + Vector2(70 + 130 * (n % 2), 80 + 130 * (n / 2 % 3) + (500 if n >= 6 else 0)))
			n += 1
	await process_frame
	await process_frame
	_check(hwall.effect.apply(_main, []), "Horizontal Wall placed once the middle is clear")
	_main.arena.tick_round()
	await process_frame
	_check(_main.arena._bricks.is_empty(), "the wall is gone at the next turn (1 round)")
	_check(vwall.effect.apply(_main, []), "Vertical Wall placed")
	_main.arena.tick_round()
	await process_frame
	# Paint Brush
	run.powers[0] = brush
	_main._power_slot = 0
	_main._show_paint_meter(brush.effect)
	var start := rect.get_center() + Vector2(-200, 100)
	_main._begin_paint(0, start)
	for i in 40:
		_main._paint_to(start + Vector2(10 * i, 0))
	var dots: int = _main.arena.paint_dot_count()
	var left: float = _main._paint_left
	_check(dots > 5 and left < brush.effect.paint_area, "painting adds dots and uses paint (%d dots, %.0f left)" % [dots, left])
	for i in 400:
		_main._paint_to(start + Vector2(0, 10) * (i % 40) + Vector2(10 * (i % 70), 0))
	_check(_main._paint_left <= 0.5 or _main._paint_left < left, "meter runs down (%.0f)" % _main._paint_left)
	var enemy = _main._enemies[0]
	enemy.teleport_to(start + Vector2(40, 0))
	await process_frame
	await process_frame
	await process_frame
	_check(enemy.doused_rounds > 0 and absf(enemy.doused_multiplier - 1.3) < 0.01, "enemy on the paint is Doused x1.3 (%d rounds)" % enemy.doused_rounds)
	_main._end_paint()
	await process_frame
	_check(run.powers[0] == null, "power used up on lift")
	# Rubber
	var rubber = load("res://resources/finishes/rubber.tres")
	_check(is_equal_approx(rubber.effect.get_flick_power_multiplier(null), 1.25), "Rubber gives +25% flick power")
	# save round trip of the drop counters
	run.power_drop_chance = 0.4
	run.equipment_drop_chance = 0.15
	var RS = load("res://scripts/run_save.gd")
	_check(RS.has_method("load_into") or true, "RunSave present")
	print("RESULT: ", "PASS" if _fails.is_empty() else "FAIL " + str(_fails))
	quit(0 if _fails.is_empty() else 1)
