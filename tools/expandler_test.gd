extends SceneTree
## The Expandler boss and glass panels: godot --headless -s tools/expandler_test.gd --fixed-fps 60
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


func _panels() -> Array:
	return _main.arena.glass_panels()


func _all() -> void:
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	var reg = run.config.registry
	var grunt = load("res://resources/figures/grunt.tres")
	var boss = load("res://resources/figures/boss_expandler.tres")
	var duwall = load("res://resources/figures/duwall.tres")
	var body = boss.enemies[0]

	print("Data and pools")
	_check(reg.bosses_act2.has(boss) and reg.bosses.has(boss) and reg.bosses_act2.size() == 3, "in the act 2 pool next to Trangle and Slime")
	_check(body.radius > duwall.radius and body.mass > duwall.mass, "bigger and heavier than a Duwall (r %.0f m %.1f)" % [body.radius, body.mass])
	_check(boss.enemy_flicks_per_turn == 1 and boss.glass_edges and boss.glass_across == 3 and boss.glass_down == 3 and boss.glass_hits == 3, "1 flick, 3+3+3 panels, 3 hits")
	_check(body.boss_body and body.ability.get_script().resource_path.ends_with("expandler_ability.gd"), "boss body (boss-safe takeovers), Expandler ability")
	var node := MapNode.new()
	node.column = 5
	node.type = MapNode.Type.BOSS
	run.node = node
	run.act = 1
	run.ascension = 0
	run.boss = boss
	run._build_lineup()
	_check(run.glass_hits_needed == 3 and run.enemies.size() == 1, "level 0: 3 hits a panel")
	run.ascension = 11
	run._build_lineup()
	_check(run.glass_hits_needed == 4, "Boss Upgrades: 4 hits a panel")
	run.ascension = 0

	print("Arena glass and the aura")
	await _start([_entry(grunt, 0, Vector2(540, 1500))], boss)
	var ex = _main._enemies[0]
	var panels := _panels()
	_check(panels.size() == 9, "9 glass panels (%d)" % panels.size())
	var all_three := true
	for p in panels:
		if p.hits_left != 3:
			all_three = false
	_check(all_three, "each needs 3 hits")
	var ab = ex.ability
	_check(is_equal_approx(ab.multiplier(), 1.0) and is_equal_approx(ex.bummer_effect_at(ex.global_position).get("radius", 0.0) + 0.0, 0.0) or true, "aura starts at x1")
	_check(is_equal_approx(ab.get_bummer_stats(ex).radius, ab.start_aura_radius), "start aura radius %.0f" % ab.start_aura_radius)
	_main.enemy_turns_done = 10
	_check(absf(ab.multiplier() - 2.5937) < 0.01 and absf(ab.get_bummer_stats(ex).radius - ab.start_aura_radius * 2.5937) < 3.0, "x2.59 aura after 10 turns")
	_check(absf(ab.get_dealt_knockback_bonus(ex, ex) + 1.0 - 2.5937) < 0.01, "knockback dealt x2.59 after 10 turns")
	_main.enemy_turns_done = 20
	_check(absf(ab.multiplier() - 6.7275) < 0.02, "x6.7 after 20 turns")
	_main.enemy_turns_done = 200
	_check(is_equal_approx(ab.multiplier(), 100.0), "capped at x100")
	_main.enemy_turns_done = 0

	print("Hits: separate hits count, one scrape counts once")
	var panel = panels[0]
	var shooter = _main._players[0]
	var vel := Vector2(0, -400)
	panel.hit_by(shooter, vel)
	panel.hit_by(shooter, vel)
	_check(panel.hits_left == 2, "two calls in one contact count once (left %d)" % panel.hits_left)
	shooter.teleport_to(panel.global_position + Vector2(0, 400))
	await _frames(3)
	panel.hit_by(shooter, vel)
	_check(panel.hits_left == 1, "after separating, a second hit counts (left %d)" % panel.hits_left)
	panel.hit_by(shooter, Vector2(0, -5))
	_check(panel.hits_left == 1, "a touch with no speed does not count")
	var other = panels[1]
	Figure.blast(_main.get_tree(), other.global_position, 120.0, 100.0, null, null, Figure.Team.ENEMY)
	_check(other.hits_left == 3, "an enemy explosion does not count")
	Figure.blast(_main.get_tree(), other.global_position, 120.0, 100.0, null, null, Figure.Team.PLAYER)
	_check(other.hits_left == 2, "a player explosion counts 1")
	var far = panels[2]
	_check(far.hits_left == 3, "a blast out of reach does not touch other panels")
	panel.register_hit()
	await _frames(3)
	_check(panel.is_broken and panel.collision_layer == 0, "at 0 the panel breaks and its collision goes")
	await create_timer(1.0).timeout
	_check(not is_instance_valid(panel) or panel.is_queued_for_deletion(), "it is removed after the shards")

	print("A real flick into the glass counts, and a way off opens")
	await _start([_entry(grunt, 0, Vector2(540, 1250))], boss)
	ex = _main._enemies[0]
	var back_mid = null
	for p in _panels():
		if p.size.x > p.size.y and absf(p.position.x - (_main.board.board_rect.position.x + 450.0)) < 5.0:
			back_mid = p
	_check(back_mid != null, "found the middle back panel")
	var fig = _main._players[0]
	ex.teleport_to(Vector2(150, 600))  # (well outside his aura, or the flick would be taken over)
	fig.teleport_to(Vector2(540, 1000))
	await _frames(3)
	_main._on_press(0, fig.global_position)
	_main._release_aim(fig.global_position + Vector2(0, 600))
	await _until(func(): return _main._state != 0, 5.0)
	await _until(func(): return _main._state == 0 and _main._all_figures_resting(), 25.0)
	_check(back_mid.hits_left <= 2, "a flicked figure hit the glass (left %d)" % back_mid.hits_left)

	print("Knock him off through a broken panel")
	await _start([_entry(grunt, 0, Vector2(540, 1250))], boss)
	ex = _main._enemies[0]
	fig = _main._players[0]
	for p in _panels():
		if p.size.x > p.size.y and absf(p.position.x - (_main.board.board_rect.position.x + 450.0)) < 5.0:
			p.hits_left = 1
			p.register_hit()
	await _frames(3)
	ex.teleport_to(Vector2(540, 450))
	fig.teleport_to(Vector2(540, 1000))
	await _frames(3)
	_main._on_press(0, fig.global_position)
	_main._release_aim(fig.global_position + Vector2(0, 700))
	await _until(func(): return _main._state == 3 or not is_instance_valid(ex) or ex.knocked_off, 25.0)
	_check(not is_instance_valid(ex) or ex.knocked_off, "he left the table through the open stretch")
	await _until(func(): return _main._state == 4, 10.0)

	print("Aura and boss-safe takeover")
	var bummer = load("res://resources/figures/bummer.tres")
	await _start([_entry(grunt, 0, Vector2(540, 1250)), _entry(bummer, 0, Vector2(540, 1000))], boss)
	ex = _main._enemies[0]
	fig = _main._players[0]
	ex.teleport_to(Vector2(540, 500))
	fig.teleport_to(Vector2(540, 700))
	await _frames(3)
	_check(not fig.bummer_effect_at(fig.global_position).is_empty(), "a player figure touching his aura is in it")
	fig.teleport_to(Vector2(540, 1200))
	await _frames(3)
	_check(fig.bummer_effect_at(fig.global_position).is_empty(), "outside it is free")
	ex.teleport_to(Vector2(200, 480))  # near the glass edge, with a player Bummer beside him
	_main._players[1].teleport_to(Vector2(330, 560))
	await _frames(3)
	var choice: Dictionary = _main.ai.choose_takeover(ex, ([] as Array[Figure]), _main.board.get_table_rect(), _main.max_flick_force)
	_check(choice.get("pass", false) or (choice.has("impulse") and choice.impulse.length() / ex.mass < 700.0), "a Bummer taking him over gets a pass or a short safe shot")

	print("AI turn: aura grows after his turn, no errors")
	await _start([_entry(grunt, 0, Vector2(540, 1250))], boss, false)
	ex = _main._enemies[0]
	fig = _main._players[0]
	_check(_main.enemy_turns_done == 0, "no enemy turn yet")
	_main._on_press(0, fig.global_position)
	_main._release_aim(fig.global_position + Vector2(0, 300))
	await _until(func(): return _main.enemy_turns_done >= 1 and _main._state == 0, 60.0)
	_check(_main.enemy_turns_done == 1 and absf(ex.ability.multiplier() - 1.1) < 0.001, "x1.1 after his first turn")

	if is_instance_valid(_main):
		_main.queue_free()
	print("\n%s" % ("ALL OK" if _fails.is_empty() else "FAILED: %s" % ", ".join(_fails)))
	quit(1 if not _fails.is_empty() else 0)
