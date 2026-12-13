extends SceneTree
## Act 1 elites: the pool, Bomb Duo as an elite, and Nunchucks (rope, jolt, snap, AI, turns):
## godot --headless -s tools/act1_elites_test.gd --fixed-fps 60 (exit 1 on failure)
var _fails: Array[String] = []
var _main: Node


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	if not ok:
		print("  [FAIL] ", what)
		_fails.append(what)


func _until(cond: Callable, seconds := 40.0) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call():
			return true
		await create_timer(0.05).timeout
		t += 0.05
	return cond.call()


func _lineup(encounter, level := 0, rng_seed := 1, node_type := MapNode.Type.ELITE) -> void:
	var run = root.get_node("RunManager")
	run.start_new_run(level)
	run.act = 0
	seed(rng_seed)
	run.sandbox_encounter = encounter
	var node := MapNode.new()
	node.type = node_type
	run.node = node
	run._build_lineup()


func _combat(encounter, level := 0, rng_seed := 1) -> Node:
	if is_instance_valid(_main):
		_main.queue_free()
		await process_frame
	_lineup(encounter, level, rng_seed)
	_main = load("res://scenes/main.tscn").instantiate()
	_main.enemy_think_time = 0.02
	root.add_child(_main)
	current_scene = _main
	await process_frame
	await physics_frame
	return _main


func _player_at(pos: Vector2, velocity := Vector2.ZERO) -> Figure:
	var f: Figure = _main._spawn_figure(0, load("res://resources/figures/grunt.tres"), pos)
	_main._players.append(f)
	f.on_deck = false
	f._update_collision()
	f.linear_velocity = velocity
	return f


func _all() -> void:
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	var cfg = run.config
	var nun = load("res://resources/encounters/nunchucks.tres")
	var duo = load("res://resources/encounters/bomb_duo.tres")
	var bumper = load("res://resources/encounters/bumper_duo.tres")

	print("Pools")
	var names: Array = cfg.elite_encounters.filter(func(e): return e.available_in(0)).map(func(e): return e.display_name)
	names.sort()
	_check(names == ["Big Brother", "Bomb Duo", "Nunchucks", "Shield Wall", "Swarm"], "act 1 elites: %s" % str(names))
	_check(cfg.regular_encounters.has(bumper) and not cfg.elite_encounters.has(bumper), "Bumper Duo is a regular encounter now")
	_check(cfg.registry.bosses_act2.size() == 3 and not cfg.registry.bosses_act2.any(func(b): return b.display_name == "Bomb Duo") and not cfg.registry.bosses.any(func(b): return b.display_name == "Bomb Duo"), "Bomb Duo left the boss pools")

	print("Bomb Duo")
	_lineup(duo)
	_check(run.enemies.size() == 2 and run.enemy_flick_per_unit and run.encounter_back_wall and run.encounter_fixed_order, "two bodies, a flick each, back wall")
	var big: Dictionary = run.enemy_scale(0)
	var small: Dictionary = run.enemy_scale(1)
	_check(is_equal_approx(run.enemies[0].radius * big.size, 85.0) and is_equal_approx(run.enemies[0].mass * big.mass, 2.5) and is_equal_approx(big.power, 2.2), "big Aggro-bom: radius 85, mass 2.5 again, power 2.2 again")
	_check(is_equal_approx(run.enemies[1].radius * small.size, 70.0) and is_equal_approx(run.enemies[1].mass * small.mass, 2.5) and is_equal_approx(small.power, 2.2), "Land Miner: radius 70, mass 2.5, power 2.2")
	_check(run.enemy_gear[0].upgrade == Vector2i(0, 1) and run.enemy_gear[1].upgrade == Vector2i(0, 1), "tier 1 at base")
	_lineup(duo, 5)
	_check(run.enemy_gear[0].upgrade == Vector2i(0, 1), "still tier 1 below Hardened Elites")
	_lineup(duo, 6)
	_check(run.enemy_gear[0].upgrade == Vector2i(0, 3) and run.enemy_gear[1].upgrade == Vector2i(0, 3), "tier 3 from Hardened Elites")
	_check(run.enemy_boosts[1].ability_values.get("support_partner", false), "the miner supports its bomb")
	await _combat(duo)
	_check(_main._enemy_flicks_now() == 2, "two flicks while both live")
	var miner = null
	var bomb = null
	for e in _main._enemies:
		if e.core_ability() is AggroBomAbility:
			bomb = e
		else:
			miner = e
	_main.ai._prepare()
	_check(_main.ai._support_partner(miner) == bomb, "the miner supports the bomb while it lives")
	var shot: Dictionary = _main.ai._best_shot_for(miner, _main._players, _main.board.get_table_rect(), _main.max_flick_force)
	_check(shot.kind != "attack", "the miner does not attack while the bomb lives (%s)" % shot.kind)
	_check(_main.ai._rarity_pick_bonus(miner) == 0.0, "no rarity pick bonus (fixed order)")

	print("Nunchucks: lineup and arena")
	var seen := {}
	for i in 60:
		_lineup(nun, 0, i * 3 + 1)
		_check(run.enemies.size() == 2 and run.enemy_flicks_per_turn == 1, "two figures, one flick per turn")
		_check(run.arena.difficulty != ArenaData.Difficulty.HARD, "an Easy or Medium arena (%s)" % run.arena.display_name)
		seen[run.arena.difficulty] = true
	_check(seen.has(ArenaData.Difficulty.EASY) and seen.has(ArenaData.Difficulty.MEDIUM), "both difficulties come up")
	var fig = load("res://resources/figures/nunchuck.tres")
	_check(is_equal_approx(fig.radius, 60.0) and is_equal_approx(fig.mass, 1.2) and fig.damping_multiplier >= 5.0, "radius 60, mass 1.2, very high damping")

	print("Nunchucks: rope, jolt, settle")
	await _combat(nun)
	var rope = _main._nunchuck_rope
	_check(is_instance_valid(rope) and not rope.is_snapped(), "the pair is tied with a rope")
	var a = _main._enemies[0]
	var b = _main._enemies[1]
	_check(a.core_ability().partner == b and b.core_ability().partner == a, "each knows its partner")
	var home: Vector2 = _main.board.board_rect.position
	a.teleport_to(home + Vector2(270, 450))
	b.teleport_to(home + Vector2(630, 450))
	await create_timer(0.3).timeout
	var b0: Vector2 = b.global_position
	var a_damp0: float = a.linear_damp
	var b_damp0: float = b.linear_damp
	a.launch(Vector2.RIGHT.rotated(deg_to_rad(135.0)) * 900.0 * a.mass)
	var b_peak := 0.0
	var t := 0.0
	var settled_at := -1.0
	var slidy_damp := -1.0
	var a_damp_during := -1.0
	while t < 6.0:
		await physics_frame
		t += 1.0 / 60.0
		if t > 0.3 and t < 0.6:
			slidy_damp = b.linear_damp
			a_damp_during = a.linear_damp
		b_peak = maxf(b_peak, b.linear_velocity.length())
		if settled_at < 0.0 and _main._all_figures_resting():
			settled_at = t
	print("    jolt: B peak speed %.0f, B moved %.0f px, settled at %.2f s" % [b_peak, b.global_position.distance_to(b0), settled_at])
	_check(b_peak > 400.0 and b.global_position.distance_to(b0) > 80.0, "the rope carries the jolt into the partner (peak %.0f, moved %.0f)" % [b_peak, b.global_position.distance_to(b0)])
	_check(slidy_damp >= 0.0 and slidy_damp < 0.2 and slidy_damp < b_damp0 * 0.1, "the partner is slidy during the swing (damp %.2f, was %.2f)" % [slidy_damp, b_damp0])
	_check(is_equal_approx(a_damp_during, a_damp0), "the flicker keeps its normal damping")
	_check(is_equal_approx(b.linear_damp, b_damp0), "the partner's damping is restored after the swing (%.2f)" % b.linear_damp)
	_check(settled_at > 0.0 and settled_at < 5.0, "everything settles (%.2f s)" % settled_at)
	_check(a.global_position.distance_to(b.global_position) < 520.0, "the rope holds them together")

	print("Nunchucks: hits on the rope")
	await _combat(nun)
	a = _main._enemies[0]
	b = _main._enemies[1]
	home = _main.board.board_rect.position
	a.teleport_to(home + Vector2(270, 450))
	b.teleport_to(home + Vector2(630, 450))
	await create_timer(0.3).timeout
	var soft := _player_at(home + Vector2(450, 650), Vector2(0, -600))  # impulse 600 < 1000
	await create_timer(0.45).timeout
	_check(not _main._nunchuck_rope.is_snapped(), "a soft hit does not snap the rope")
	_check(soft.linear_velocity.y > 0.0 or soft.global_position.y > home.y + 450.0, "...and bounces the hitter back (vy %.0f, y %.0f)" % [soft.linear_velocity.y, soft.global_position.y])
	var hard := _player_at(home + Vector2(450, 700), Vector2(0, -2400))
	var back_speed := 0.0
	for i in 40:
		await physics_frame
		if is_instance_valid(hard):
			back_speed = maxf(back_speed, hard.linear_velocity.y)
	_check(not _main._nunchuck_rope.is_snapped() and _main._nunchuck_rope.damage > 3000.0, "one strong hit does not snap it, it wears it (%.0f of %.0f)" % [_main._nunchuck_rope.damage, _main._nunchuck_rope.health])
	_check(back_speed > 2000.0, "a strong hit is slingshotted back out hard (%.0f px/s)" % back_speed)
	var snapped_in := 0.0
	var tries := 0
	while tries < 3 and not _main._nunchuck_rope.is_snapped():
		_player_at(home + Vector2(450, 700), Vector2(0, -2400))
		snapped_in = 0.0
		while snapped_in < 0.8 and not _main._nunchuck_rope.is_snapped():
			await physics_frame
			snapped_in += 1.0 / 60.0
		tries += 1
	_check(_main._nunchuck_rope.is_snapped() and tries <= 2, "a second or third strong hit snaps it (%d more)" % tries)
	await create_timer(0.3).timeout
	_check(a.mass < 0.6 and b.mass < 0.6, "after the snap each Nunchuck is light (mass %.2f)" % a.mass)
	_check(a.linear_damp < 3.0, "...and slippery (damping %.2f)" % a.linear_damp)
	await create_timer(0.7).timeout
	_check(a.core_ability().rope == null and b.core_ability().rope == null and a.core_ability().get_ai_nunchuck(a).is_empty(), "the two are separate figures afterwards")
	var rested := 0
	for i in 600:
		await physics_frame
		if _main._all_figures_resting():
			rested += 1
			if rested > 10:
				break
	var b_rest: Vector2 = b.global_position
	a.linear_velocity = Vector2(0, 600)
	await create_timer(0.3).timeout
	_check(b.global_position.distance_to(b_rest) < 40.0, "a free jolt no longer drags the other one (%.0f px)" % b.global_position.distance_to(b_rest))
	print("Nunchucks: explosions")
	await _combat(nun)
	a = _main._enemies[0]
	b = _main._enemies[1]
	home = _main.board.board_rect.position
	a.teleport_to(home + Vector2(270, 450))
	b.teleport_to(home + Vector2(630, 450))
	await create_timer(0.3).timeout
	Figure.blast(_main.get_tree(), (a.global_position + b.global_position) / 2.0, 250.0, 300.0, null, null, 0)
	await create_timer(0.2).timeout
	_check(not _main._nunchuck_rope.is_snapped(), "a weak player explosion does not snap it")
	Figure.blast(_main.get_tree(), (a.global_position + b.global_position) / 2.0, 250.0, 1500.0, null, null, 1)
	await create_timer(0.2).timeout
	_check(not _main._nunchuck_rope.is_snapped(), "an ENEMY explosion never snaps it")
	Figure.blast(_main.get_tree(), (a.global_position + b.global_position) / 2.0, 250.0, 1500.0, null, null, 0)
	await create_timer(0.2).timeout
	_check(not _main._nunchuck_rope.is_snapped() and _main._nunchuck_rope.damage > 3000.0, "one strong explosion only wears it down")
	Figure.blast(_main.get_tree(), (a.global_position + b.global_position) / 2.0, 250.0, 1500.0, null, null, 0)
	await create_timer(0.3).timeout
	_check(_main._nunchuck_rope.is_snapped(), "a second strong player explosion snaps it")

	print("Nunchucks: one falls, win when both are off")
	await _combat(nun)
	a = _main._enemies[0]
	b = _main._enemies[1]
	_main.force_knock_off(b)
	await create_timer(0.3).timeout
	_check(a.core_ability().get_ai_nunchuck(a).is_empty(), "alone, the other plays as a normal figure")
	var alone: Dictionary = _main.ai._best_shot_for(a, _main._players, _main.board.get_table_rect(), _main.max_flick_force)
	_check(alone.kind in ["attack", "reposition", "pass"], "and the AI still picks a shot")
	_main.force_knock_off(a)
	_main._check_game_over()
	await create_timer(0.3).timeout
	_check(_main._state == _main.State.GAME_OVER, "both off: the fight is won")

	print("Nunchucks: AI jolts are safe and turns end")
	await _combat(nun)
	a = _main._enemies[0]
	b = _main._enemies[1]
	var ai = _main.ai
	var table: Rect2 = _main.board.get_table_rect()
	var unsafe_picks := 0
	var kinds := {}
	for i in 12:
		seed(i + 40)
		a.global_position = home + Vector2(randf_range(250.0, 650.0), randf_range(150.0, 620.0))
		b.global_position = a.global_position + Vector2.from_angle(randf() * TAU) * 240.0
		if not table.grow(-70.0).has_point(b.global_position):
			b.global_position = a.global_position + Vector2(0, 240)
		a.linear_velocity = Vector2.ZERO
		b.linear_velocity = Vector2.ZERO
		await physics_frame
		var pick: Dictionary = ai._best_shot_for(a, _main._players, table, _main.max_flick_force)
		kinds[pick.kind] = true
		_check(pick.has("direction") and pick.has("speed"), "the pick has a direction and speed")
	_check(not kinds.has("pass"), "the pair always has a jolt to make (%s)" % str(kinds.keys()))
	await _combat(nun)
	var alternated := 0
	_main.max_flick_force = 1800.0
	for turn in 6:
		var before: int = _main.enemy_flicks_made
		var flicker_before = _main._last_flicker
		_main._to_enemy_turn()
		var ok := await _until(func(): return _main._state == _main.State.PLAYER_TURN and _main.enemy_flicks_made > before, 40.0)
		_check(ok, "turn %d: control came back (the rope does not hold the turn up)" % (turn + 1))
		_check(_main.enemy_flicks_made - before == 1, "turn %d: exactly one flick" % (turn + 1))
		if flicker_before != null and _main._last_flicker != flicker_before:
			alternated += 1
		if not (_main._is_alive(_main._enemies[0]) and _main._is_alive(_main._enemies[1])):
			break
	_check(alternated >= 2, "the two take turns flicking (%d changes)" % alternated)
	_check(_main._all_figures_resting(), "and the board is at rest")

	print("Nunchucks: Hardened Elites and Rewind")
	await _combat(nun, 6)
	var run2 = root.get_node("RunManager")
	_check(is_equal_approx(_main._enemies[0].data.flick_power_multiplier, _main._enemies[0].base_data.flick_power_multiplier * run2.enemy_scale(0).power * 1.15), "flick power x1.15 from Hardened Elites (%.3f)" % _main._enemies[0].data.flick_power_multiplier)
	_check(is_equal_approx(_main._nunchuck_rope.health, 10000.0), "rope strength x1.25")
	await _combat(nun)
	_main._take_snapshot()
	_check(_main.rewind(), "rewind works")
	await create_timer(0.3).timeout
	_check(is_instance_valid(_main._nunchuck_rope) and not _main._nunchuck_rope.is_snapped(), "the pair is tied again after Rewind")

	print("Sandbox")
	if is_instance_valid(_main):
		_main.queue_free()
		await process_frame
	var Setup = load("res://scripts/sandbox_setup.gd")
	Setup.begin()
	Setup.lineup_kind = "none"
	for x in [350.0, 600.0]:
		Setup.entries.append({"data": fig, "team": 1, "pos": Vector2(x, 700), "equipment": null, "finish": null, "upgrade": Vector2i(-1, 0), "node": null})
	Setup.prepare()
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	current_scene = _main
	await create_timer(0.3).timeout
	_check(is_instance_valid(_main._nunchuck_rope), "two placed Nunchucks get a rope in the sandbox")
	_check(_main.sandbox.placeable_figures().has(fig), "and Nunchuck is in the Add list")
	Setup.active = false
	Setup.entries.clear()

	print("Compendium")
	var scene = load("res://scenes/compendium.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.3).timeout
	var found := false
	for child in scene.content.get_children():
		if child is Label and child.text.begins_with("Elites ("):
			found = true
	_check(found, "the Compendium has an Elites section")
	scene.queue_free()
	print("act1_elites_test: ", "FAILED (%d)" % _fails.size() if not _fails.is_empty() else "all ok")
	quit(1 if not _fails.is_empty() else 0)
