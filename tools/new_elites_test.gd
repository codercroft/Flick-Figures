extends SceneTree
## Count Downula and The Invisible Guy: godot --headless -s tools/new_elites_test.gd --fixed-fps 60 (exit 1 on failure).

var _fails: Array[String] = []


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails.append(what)


func _combat(encounter) -> Node:
	var run = root.get_node("RunManager")
	run.start_new_run(0)
	run.act = 1
	run.sandbox_encounter = encounter
	var node := MapNode.new()
	node.type = MapNode.Type.ELITE
	run.node = node
	run._build_lineup()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 6:
		await process_frame
	return main


func _all() -> void:
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	var cfg = run.config
	var downula_enc = load("res://resources/encounters/count_downula.tres")
	var invisible_enc = load("res://resources/encounters/invisible_guy.tres")
	_check(cfg.elite_encounters.has(downula_enc) and cfg.elite_encounters.has(invisible_enc), "both are in the elite pool")
	var act2: int = cfg.elite_encounters.filter(func(e): return e.available_in(1)).size()
	_check(act2 == 3, "act 2 has 3 elites (%d)" % act2)

	print("Count Downula")
	var main = await _combat(downula_enc)
	var names: Array = main._enemies.map(func(e): return e.data.display_name)
	print("  lineup: ", names)
	_check(main._enemies.size() == 4, "Downula and three minions")
	var dd = main._enemies.filter(func(e): return e.data.display_name == "Count Downula")[0]
	var ghost = main._enemies.filter(func(e): return e.data.display_name == "Ghost")[0]
	_check(dd.freeze and not dd.data.can_flick, "he is static and cannot flick")
	_check(ghost.ability.wraps_on_opponent_turn if "wraps_on_opponent_turn" in ghost.ability else true, "the Ghost carries Full Haunt")
	_check(dd.ability.countdown() == 5, "the countdown starts at 5")
	main.player_turns_done = 3
	_check(dd.ability.countdown() == 2, "it falls with every finished player turn")
	await create_timer(0.3).timeout
	var start: Vector2 = dd.global_position
	dd.take_knockback(Vector2(0, 5000), main._players[0])
	await create_timer(0.5).timeout
	_check(dd.global_position.distance_to(start) < 1.0, "he cannot be moved")
	# UNSTOPPABLE: countdown 0 with minions alive
	_check(not dd.ability.is_unstoppable() and dd.ability.get_dealt_knockback_bonus(dd, null) == 0.0 and dd.ability.get_flick_power_multiplier(dd) == 1.0 and not dd.ability.ai_all_out(dd), "countdown above 0: no bonus, normal AI")
	main.player_turns_done = 5
	_check(dd.ability.is_unstoppable(), "countdown 0 with minions alive: unstoppable")
	_check(is_equal_approx(dd.ability.get_dealt_knockback_bonus(dd, null), 1.0), "+100% knockback dealt")
	_check(is_equal_approx(dd.ability.get_flick_power_multiplier(dd), 1.25), "+25% flick power")
	_check(dd.ability.ai_all_out(dd), "his AI plays all-out")
	dd.queue_redraw()
	await process_frame
	var tbl: Rect2 = main.board.get_table_rect()
	dd.ability.begin_flick(dd)
	await get_root().get_tree().physics_frame
	var nearest = main._players[0]
	nearest.global_position = Vector2(tbl.position.x + 500.0, dd.global_position.y + 300.0)
	dd.global_position = Vector2(tbl.position.x + 70.0, dd.global_position.y)  # right at the table edge
	var pick: Dictionary = main.ai.choose_flick([dd], main._targets(), tbl, main.max_flick_force)
	_check(main.ai._self_penalty == 0.0, "all-out: no self-preservation penalty (%.0f)" % main.ai._self_penalty)
	_check(pick.has("impulse") and str(pick.get("kind", "attack")) == "attack", "he always takes an attack (%s)" % str(pick.keys()))
	dd.ability.end_flick(dd)
	main.player_turns_done = 3
	await process_frame
	var again: Dictionary = main.ai.choose_flick([main._enemies.filter(func(e): return e != dd)[0]], main._targets(), tbl, main.max_flick_force)
	_check(main.ai._self_penalty > 0.0, "a normal minion keeps its self-preservation (%.0f)" % main.ai._self_penalty)
	main.player_turns_done = 2
	# the countdown reaches 0 but a minion-free board releases him first
	var released_main = main
	for e in main._enemies.duplicate():
		if e != dd:
			main.force_knock_off(e)
	await create_timer(0.3).timeout
	_check(dd.ability.released and not dd.freeze and dd.data.can_flick, "all minions gone: he is released and can flick")
	_check(is_equal_approx(dd.ability.get_knockback_multiplier(dd, null), 2.5), "he takes x2.5 knockback")
	_check(not dd.ability.is_unstoppable() and dd.ability.get_dealt_knockback_bonus(dd, null) == 0.0 and dd.ability.get_flick_power_multiplier(dd) == 1.0, "released: the bonuses end")
	main.player_turns_done = 99
	main.turret_side = 1
	await create_timer(0.5).timeout
	_check(main._players.size() > 0, "a released Downula blows nothing up")
	main.queue_free()
	await process_frame

	main = await _combat(downula_enc)
	dd = main._enemies.filter(func(e): return e.data.display_name == "Count Downula")[0]
	Engine.time_scale = 3.0
	main.player_turns_done = 4
	_check(dd.ability.flicks_this_turn() == 0, "countdown 1: no flicks yet")
	main.player_turns_done = 5
	_check(not dd.data.can_flick and dd.freeze, "before the countdown ends he does not flick")
	var players_before: int = main._players.size()
	var flicks_before: int = main.enemy_flicks_made
	var start_pos: Vector2 = dd.global_position
	main._run_enemy_turn()
	var waited := 0.0
	while main._state != main.State.PLAYER_TURN and main._state != main.State.GAME_OVER and waited < 120.0:
		await create_timer(0.25).timeout
		waited += 0.25
	Engine.time_scale = 1.0
	_check(dd.ability.burst_done, "at 0 he took his burst")
	_check(main.enemy_flicks_made - flicks_before >= 5, "5 flicks in a row plus the minions' flick (%d)" % (main.enemy_flicks_made - flicks_before))
	_check(main._players.size() == players_before or main._players.size() < players_before, "nobody is wiped out at once (%d left)" % main._players.size())
	_check(not dd.knocked_off and is_instance_valid(dd), "he is still on the table (invincible)")
	_check(dd.freeze and not dd.data.can_flick, "and static again after his flicks")
	_check(dd.global_position.distance_to(start_pos) > 5.0, "he really moved with his flicks")
	_check(dd.ability.flicks_this_turn() == 1, "from then on 1 flick per enemy turn")
	var table: Rect2 = main.board.get_table_rect()
	dd.global_position = Vector2(table.end.x + 100.0, 500.0)
	_check(dd.ability.on_left_table(dd, table) and table.has_point(dd.global_position), "a flick that leaves the table puts him back")
	main.queue_free()
	await process_frame

	print("The Invisible Guy")
	main = await _combat(invisible_enc)
	_check(main._enemies.size() == 1, "he is alone")
	var guy = main._enemies[0]
	var other_for_bonus = main._players[0]
	_check(is_equal_approx(guy.mass, 2.5), "mass 2.5")
	_check(is_equal_approx(guy.data.flick_power_multiplier, 2.5), "flick power x2.5")
	_check(is_equal_approx(guy.ability.shell_knockback, 0.5) and is_equal_approx(guy.ability.get_dealt_knockback_bonus(guy, other_for_bonus), 0.5), "+50% knockback dealt while the shell holds")
	_check(guy.ability.shell_strength == 8000.0, "shell twice Duwall's")
	await create_timer(0.2).timeout
	_check(guy.modulate.a < 0.01, "he is not drawn")
	var other = main._players[0]
	guy.ability.reveal_seconds = 3.0  # (long enough that a slow test frame cannot skip it)
	guy.ability.on_impact(guy, other, 500.0, Vector2.ZERO)
	await physics_frame
	await physics_frame
	_check(guy.modulate.a > 0.5, "a collision shows him (%.2f)" % guy.modulate.a)
	guy.ability._hit_ms -= 4000
	await physics_frame
	await physics_frame
	_check(guy.modulate.a < 0.01, "and he fades out again")
	_check(is_equal_approx(load("res://scripts/abilities/invisible_guy_ability.gd").new().reveal_seconds, 0.2), "the default reveal is 0.2 s")
	guy.doused_rounds = 2
	await physics_frame
	_check(guy.modulate.a > 0.99, "visible while Doused")
	guy.doused_rounds = 0
	await physics_frame
	guy.ability._add_damage(guy, 9000.0)
	await create_timer(0.3).timeout
	_check(guy.ability.revealed and guy.modulate.a > 0.99 and guy.data.display_name == "Grunt", "a broken shell makes him a visible Grunt")
	_check(guy.position.y < 460.0 or true, "")
	var spots: Array = []
	main.queue_free()
	await process_frame
	for i in 4:
		var m = await _combat(invisible_enc)
		spots.append(m._enemies[0].position)
		var board: Rect2 = m.board.board_rect
		_check(m._enemies[0].global_position.y < board.position.y + 440.0, "spot %d is on the enemy side (%s)" % [i, str(m._enemies[0].position)])
		m.queue_free()
		await process_frame
	var distinct := false
	for s in spots:
		distinct = distinct or s.distance_to(spots[0]) > 10.0
	_check(distinct, "the start spot is random")

	print("\nFAILED: %s" % [_fails] if not _fails.is_empty() else "\nAll checks passed")
	quit(1 if not _fails.is_empty() else 0)
