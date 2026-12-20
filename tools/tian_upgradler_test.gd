extends SceneTree
## Upgradler, Greedy Gus and Tian Tian (2026-12-20).
## XDG_DATA_HOME=/tmp/xdg_t godot --headless --fixed-fps 60 -s tools/tian_upgradler_test.gd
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


func _fig(name: String):
	return load("res://resources/figures/%s.tres" % name)


func _entry(data, team: int, pos: Vector2, upgrade := Vector2i(-1, 0), extra := {}) -> Dictionary:
	var e := {"data": data, "team": team, "pos": pos, "equipment": null, "finish": null, "upgrade": upgrade, "node": null}
	e.merge(extra)
	return e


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


func _cinematic(tian, target, ability):
	var c = load("res://scripts/tian_cinematic.gd").new()
	_main.add_child(c)
	c.main = _main
	c.tian = tian
	c.target = target
	c.ab = ability
	c.team = tian.team
	c._centre = _main.board.board_rect.get_center()
	c._hit_dir = Vector2.UP
	c._build_ui()
	return c


func _all() -> void:
	await create_timer(0.5).timeout
	run = root.get_node("RunManager")
	load("res://scripts/tian_cinematic.gd").set_speed(40.0)
	var P := 0
	var E := 1
	var grunt = _fig("grunt")
	var gus = _fig("greedy_gus")
	var upg = _fig("upgradler")
	var tian = _fig("tian_tian")

	print("Data")
	for f in [gus, upg, tian]:
		_check(f.sprite != null and (f.mass == 1.0 or f == gus) and f.radius == 60.0 and (f.flick_power_multiplier == 1.0 or f == gus), "%s: Grunt stats (Gus 0.7x) and a sprite" % f.display_name)
	_check(upg.rarity == 1 and gus.rarity == 1 and tian.rarity == 2, "rarities Uncommon / Uncommon / Rare")
	var registry = run.config.registry
	_check(registry.draftable.has(gus) and registry.draftable.has(upg) and registry.secret.has(tian) and not registry.draftable.has(tian), "Gus and Upgradler are draftable, Tian Tian is secret")
	var tree_names := {}
	for f in [upg, gus, tian]:
		var tree = run.tree_for(f)
		tree_names[f.display_name] = [tree.path_a.size(), tree.path_b.size()]
	_check(tree_names["Upgradler"] == [3, 0] and tree_names["Tian Tian"] == [3, 0] and tree_names["Greedy Gus"] == [1, 0], "one path only %s" % str(tree_names))
	_check(run.tree_for(upg).path_a.map(func(u): return u.display_name) == ["XP Gamble", "Soul Harvest", "Collective Soul Harvest"], "Upgradler tiers")
	_check(run.tree_for(tian).path_a.map(func(u): return u.display_name) == ["Spirit of the Deer", "Tiger Spirit", "Light God"], "Tian Tian tiers")

	_check(gus.mass == 0.7 and gus.flick_power_multiplier == 0.7 and gus.ability.base_knockback == 0.7 and gus.bounce == 0.7 and gus.damping_multiplier == 1.0, "Gus starts at x0.7 mass / power / knockback; size, bounce, damping unchanged")
	print("Greedy Gus: Greed compounds")
	run.start_new_run(0)
	run.deck.assign([gus, grunt])
	run.deck_equipment.assign([null, null])
	run.deck_finish.assign([null, null])
	run.deck_upgrade.assign([run.NO_UPGRADE, run.NO_UPGRADE])
	run._sync_flags()
	_check(run.can_upgrade(0) and not run.can_upgrade(1), "Gus can always upgrade, a Grunt cannot")
	for i in 7:
		_check(run.take_upgrade(0, 0), "Greed #%d taken" % (i + 1)) if i == 0 or i == 6 else run.take_upgrade(0, 0)
	var g: Dictionary = run.scaler_growth(0)
	_check(run.greed_level(0) == 7 and int(g.kills) == 7, "level 7")
	_check(absf(float(g.power) - pow(1.25, 7)) < 0.001 and absf(float(g.mass) - (pow(1.25, 7) - 1.0)) < 0.001 and absf(float(g.knock) - (pow(1.25, 7) - 1.0)) < 0.001, "power / mass / knockback = 1.25^7 = %.3f" % float(g.power))
	_check(run.can_upgrade(0) and run.upgrade_summary(0) == "Greed x7" and run.deck_upgrade[0] == run.NO_UPGRADE, "Greed is offered again, shown as Greed x7")
	_check(run.slot_progress_text(0).begins_with("Greed x7"), "inventory text: %s" % run.slot_progress_text(0))
	var boxes: Array = run.upgrade_boxes(gus, run.deck_upgrade[0])
	_check(boxes.size() == 1 and boxes[0].state == "available", "his upgrade screen offers exactly one box, available")
	RunSave_save_load()
	_check(run.greed_level(0) == 7 and absf(float(run.scaler_growth(0).power) - pow(1.25, 7)) < 0.001, "Greed level survives save / load")

	print("Upgradler: counters, grants, save / load")
	run.deck.assign([upg, grunt, _fig("homing_homer")])
	run.deck_equipment.assign([null, null, null])
	run.deck_finish.assign([null, null, null])
	run.deck_upgrade.assign([run.NO_UPGRADE, run.NO_UPGRADE, run.NO_UPGRADE])
	run.deck_scaler.clear()
	run._sync_flags()
	run.upgradler_deaths = 0
	run.upgrade_grants = 0
	for i in 9:
		run.note_ally_death()
	_check(run.upgradler_deaths == 9 and run.upgrade_grants == 0 and "9/10 ally deaths" in run.slot_progress_text(0), "9 ally deaths: no grant yet (%s)" % run.slot_progress_text(0))
	run.note_ally_death()
	_check(run.upgrade_grants == 1 and run.upgradler_deaths == 0, "the 10th ally death earns one grant")
	_check("1 upgrade waiting" in run.slot_progress_text(0), "the card shows the waiting upgrade")
	var picks := {}
	for i in 60:
		picks[run.pick_grant_slot()] = true
	_check(not picks.has(1) and picks.has(0) and picks.has(2), "grants go to figures with an open slot (not the Grunt): %s" % str(picks.keys()))
	run.upgradler_kills = 4
	run.upgradler_squad_kills = 7
	RunSave_save_load()
	_check(run.upgradler_deaths == 0 and run.upgrade_grants == 1 and run.upgradler_kills == 4 and run.upgradler_squad_kills == 7, "counters and the waiting grant survive save / load")
	# Soul Harvest (tier 2) and Collective (tier 3) counters
	run.deck_upgrade[0] = Vector2i(0, 3)
	_check(run.slot_has_override(0, "xp_gamble") and run.slot_has_override(0, "soul_harvest") and run.slot_has_override(0, "collective_harvest"), "tiers 1-3 switch the three features on")
	_check("4/5 own kills" in run.slot_progress_text(0) and "7/20 squad kills" in run.slot_progress_text(0), "counter text: %s" % run.slot_progress_text(0))
	run.upgrade_grants = 0
	for i in 6:
		run.add_upgradler_kill(5)
	_check(run.upgrade_grants == 2 and run.upgradler_kills == 0, "every 5 own kills earn a grant (4 + 6 = 10 -> 2 grants)")
	for i in 13:
		run.add_squad_kill(20)
	_check(run.upgrade_grants == 3 and run.upgradler_squad_kills == 0, "20 squad kills earn a grant (7 + 13)")
	# the grant waits when nobody can take an upgrade
	run.deck.assign([upg, grunt])
	run.deck_equipment.assign([null, null])
	run.deck_finish.assign([null, null])
	run.deck_upgrade.assign([Vector2i(0, 3), run.NO_UPGRADE])
	run.deck_scaler.clear()
	run._sync_flags()
	_check(run.pick_grant_slot() == -1 and run.upgrade_grants == 3, "nobody eligible: the grants stay saved")
	var node := MapNode.new()
	node.type = MapNode.Type.COMBAT
	run.node = node
	run.build_rewards()
	var kinds: Array = run.reward_steps.map(func(s): return s.kind)
	_check(kinds.slice(0, 3) == ["grant", "grant", "grant"], "after a combat: one grant step per waiting upgrade, first (%s)" % str(kinds))
	run.node = null
	# XP Gamble
	run.deck.assign([upg, grunt, _fig("homing_homer")])
	run.deck_equipment.assign([null, null, null])
	run.deck_finish.assign([null, null, null])
	run.deck_upgrade.assign([Vector2i(0, 1), run.NO_UPGRADE, run.NO_UPGRADE])
	run.deck_scaler.clear()
	run._sync_flags()
	var slots_hit := {}
	var all_next := true
	for i in 40:
		var roll: Dictionary = run.roll_xp_gamble()
		var slot := -1
		for key in roll:
			if key is int:
				slot = key
		slots_hit[slot] = true
		all_next = all_next and slot >= 0 and run.state_total(roll[slot]) == run.state_total(run.deck_upgrade[slot]) + 1 and roll.has("name")
	_check(all_next and not slots_hit.has(1) and slots_hit.has(0) and slots_hit.has(2), "XP Gamble: one random eligible figure, its next tier (%s)" % str(slots_hit.keys()))
	_check(run.deck_upgrade[0] == Vector2i(0, 1) and run.deck_upgrade[2] == run.NO_UPGRADE, "...and nothing permanent changed")
	run.deck_upgrade[0] = run.NO_UPGRADE
	_check(run.roll_xp_gamble().is_empty(), "without XP Gamble there is no roll")
	run.deck_upgrade[0] = Vector2i(0, 1)

	print("Greedy Gus in combat")
	await _start([_entry(gus, P, Vector2(540, 1200), run.NO_UPGRADE, {"growth": {"kills": 2, "power": 1.5625, "mass": 0.5625, "knock": 0.5625}}), _entry(grunt, E, Vector2(540, 600))])
	var gus_fig = _main._players[0]
	await _frames(6)
	_check(absf(gus_fig.mass - 0.7 * 1.5625) < 0.01, "mass 0.7 x 1.5625 (%.3f)" % gus_fig.mass)
	_check(absf(gus_fig.radius - 60.0) < 0.1, "size unchanged (%.1f)" % gus_fig.radius)
	_check(absf(gus_fig.ability.get_flick_power_multiplier(gus_fig) - 1.5625) < 0.001 and absf(gus_fig.ability.get_dealt_knockback_bonus(gus_fig, null) - (0.7 * 1.5625 - 1.0)) < 0.001, "flick power x1.5625 (on the 0.7 base), knockback dealt 0.7 x 1.5625")

	print("Tian Tian: the smash goes through walls")
	# A wall across the whole approach line, below the table (the smash starts 1800 px behind the target).
	await _start([_entry(tian, P, Vector2(540, 1200)), _entry(grunt, E, Vector2(540, 800)), _entry(grunt, E, Vector2(340, 600))])
	var t_fig = _main._players[0]
	var target = _main._enemies[0]
	var wall := StaticBody2D.new()
	wall.collision_layer = 8
	wall.collision_mask = 0
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(4000, 60)
	shape.shape = rect
	wall.add_child(shape)
	wall.position = Vector2(540, 2600)
	_main.add_child(wall)
	var ab = t_fig.core_ability()
	load("res://scripts/tian_cinematic.gd").set_speed(3.0)  # (slow enough to watch him vanish frame by frame)
	_main.turret_side = P
	var start_y: float = target.global_position.y
	t_fig.launch(Vector2.UP * 1800.0)
	var started := await _until(func(): return _main.cinematic_busy > 0, 6.0)
	_check(started, "the first hit starts the effect (busy while it plays)")
	var vanished := false
	var peak := 0.0
	var saw_gone := false
	var elapsed := 0.0
	while _main.cinematic_busy > 0 and elapsed < 25.0:
		await process_frame
		elapsed += 1.0 / 60.0
		saw_gone = saw_gone or not t_fig.visible
		peak = maxf(peak, target.linear_velocity.length())
	_check(saw_gone, "Tian Tian vanishes")
	_check(peak > 900.0, "the smash hits hard (target peak speed %.0f)" % peak)
	await _until(func(): return _main._all_figures_resting(), 20.0)
	_check(t_fig.visible and not t_fig.held and t_fig.collision_layer != 0, "he is back, solid, and a normal figure again")
	_check(t_fig.global_position.y < 1100.0, "he landed on the table, not at the wall (%.0f)" % t_fig.global_position.y)
	_check(is_instance_valid(wall), "(wall still there)")
	_main.cinematic_busy = 0
	load("res://scripts/tian_cinematic.gd").set_speed(40.0)

	print("Spirits: targeting")
	var spirit_entries := func() -> Array:
		return [_entry(tian, P, Vector2(540, 1200), Vector2(0, 3)), _entry(grunt, P, Vector2(740, 800)),
				_entry(grunt, E, Vector2(540, 600)), _entry(grunt, E, Vector2(540, 750)), _entry(grunt, E, Vector2(210, 1000)),
				_entry(_fig("wall_piece"), E, Vector2(390, 500))]
	await _start(spirit_entries.call())
	print("  players %d enemies %d" % [_main._players.size(), _main._enemies.size()])
	t_fig = _main._players[0]
	var friend = _main._players[1]
	var e_mid = _main._enemies[0]
	var e_lane = _main._enemies[1]
	var e_far = _main._enemies[2]
	var boss_piece = _main._enemies[3]
	ab = t_fig.core_ability()
	_check(ab.deer and ab.tiger and ab.light_god, "tier 3 Tian has deer, tiger and Light God on")
	var c = _cinematic(t_fig, e_mid, ab)
	# Light God: every opposing figure shrinks 30% except boss pieces; our own side is untouched.
	var r_mid: float = e_mid.radius
	var m_mid: float = e_mid.mass
	var r_boss: float = boss_piece.radius
	var r_friend: float = friend.radius
	await c._light_god()
	_check(absf(e_mid.radius - r_mid * 0.7) < 0.1 and absf(e_mid.mass - m_mid * 0.7) < 0.01, "Light God: enemy shrinks to 70%% size and mass (%.1f, %.2f)" % [e_mid.radius, e_mid.mass])
	_check(absf(e_far.radius - 42.0) < 0.1, "every enemy shrinks")
	_check(boss_piece.radius == r_boss and not boss_piece.shrunk, "boss pieces are skipped")
	_check(friend.radius == r_friend and t_fig.radius == 60.0, "our own figures are not shrunk")
	# Deer: a lane through (450, 375) pointing up holds e_mid and e_lane, not e_far; the friend at x=650 is in no lane but also ignored.
	var friend_start: Vector2 = friend.global_position
	for e in _main._enemies:
		e.linear_velocity = Vector2.ZERO
	var friend_in_lane := _entry(grunt, P, Vector2.ZERO)  # (unused: the friend sits beside the lane)
	await c._charge(Vector2(540, 675), Vector2.UP)
	await _frames(4)
	_check(e_mid.linear_velocity.length() > 300.0 or e_mid.global_position.y < 450.0, "deer: the enemy in the lane is slammed")
	_check(e_lane.linear_velocity.length() > 300.0 or e_lane.global_position.y < 600.0, "deer: the second enemy in the lane is slammed")
	_check(e_far.global_position.distance_to(Vector2(210, 1000)) < 4.0, "deer: an enemy outside the lane is not touched")
	# Now through our own side: a lane that passes the friend must not move it.
	await _frames(1)
	await c._charge(Vector2(740, 800), Vector2.UP)
	await _frames(4)
	_check(friend.global_position.distance_to(friend_start) < 4.0, "deer: our own figures are ignored")
	# Lane choice picks the line with the most enemies (a fresh board: the deer threw the others off the table)
	await _start(spirit_entries.call())
	t_fig = _main._players[0]
	friend = _main._players[1]
	e_mid = _main._enemies[0]
	e_lane = _main._enemies[1]
	e_far = _main._enemies[2]
	friend_start = friend.global_position
	c = _cinematic(t_fig, e_mid, t_fig.core_ability())
	e_mid.teleport_to(Vector2(240, 800))
	e_lane.teleport_to(Vector2(520, 800))
	e_far.teleport_to(Vector2(800, 800))
	var lane: Vector2 = c._best_lane(Vector2(520, 800), Vector2.ZERO)
	_check(absf(lane.dot(Vector2.RIGHT)) > 0.95, "lane choice: a sideways sweep catches all three (%s)" % str(lane))
	var second: Vector2 = c._best_lane(Vector2(520, 800), lane)
	_check(rad_to_deg(acos(clampf(absf(second.dot(lane)), 0.0, 1.0))) >= 39.0, "the second lane differs from the first")
	# Tiger: everyone opposing is thrown away from the middle of the board.
	for e in _main._enemies:
		e.force_settle()
	_main._enemies[0].force_settle()
	var centre: Vector2 = _main.board.board_rect.get_center()
	e_mid.teleport_to(centre + Vector2(-200, 0))
	e_lane.teleport_to(centre + Vector2(0, -250))
	e_far.teleport_to(centre + Vector2(220, 120))
	await c._tiger()
	await _frames(3)
	var away_ok := true
	for e in [e_mid, e_lane, e_far]:
		var out: Vector2 = (e.global_position - centre).normalized()
		away_ok = away_ok and e.linear_velocity.length() > 500.0 and e.linear_velocity.normalized().dot(out) > 0.9
	_check(away_ok, "tiger: every enemy is thrown straight away from the centre")
	_check(friend.global_position.distance_to(friend_start) < 4.0, "tiger: our own figures are not pushed")

	print("Full flow: a real flick with all three spirits, then the turn carries on")
	load("res://scripts/tian_cinematic.gd").set_speed(6.0)
	await _start([_entry(tian, P, Vector2(540, 1200), Vector2(0, 3)), _entry(grunt, E, Vector2(540, 800)), _entry(grunt, E, Vector2(400, 650)), _entry(grunt, E, Vector2(700, 650))])
	t_fig = _main._players[0]
	_main.turret_side = P
	t_fig.launch(Vector2.UP * 1800.0)
	await _until(func(): return _main.cinematic_busy > 0, 6.0)
	var took := 0.0
	while _main.cinematic_busy > 0 and took < 40.0:
		await process_frame
		took += 1.0 / 60.0
	_check(_main.cinematic_busy == 0, "the effect ends (%.1fs of frames)" % took)
	_check(await _until(func(): return _main._all_figures_resting(), 25.0), "the board settles afterwards (no forced settle needed)")
	var probe = _main._players[0]
	probe.launch(Vector2.LEFT * 600.0)
	var x0: float = probe.global_position.x
	await _frames(20)
	_check(absf(probe.global_position.x - x0) > 5.0, "physics runs again after the freeze-frames")
	load("res://scripts/tian_cinematic.gd").set_speed(40.0)

	print("Enemy Tian Tian targets the player's figures")
	await _start([_entry(tian, E, Vector2(540, 600), Vector2(0, 3)), _entry(grunt, P, Vector2(540, 900)), _entry(grunt, E, Vector2(540, 1100))])
	var enemy_tian = _main._enemies[0]
	var mine = _main._players[0]
	var theirs = _main._enemies[1]
	var foes: Array = _main.opposing_figures(E)
	_check(foes.size() == 1 and foes[0] == mine, "opposing_figures(ENEMY) = the player's figures")
	var c2 = _cinematic(enemy_tian, mine, enemy_tian.core_ability())
	var their_start: Vector2 = theirs.global_position
	await c2._charge(Vector2(540, 900), Vector2.UP)
	await _frames(3)
	_check(mine.linear_velocity.length() > 300.0 or mine.global_position.distance_to(Vector2(540, 900)) > 20.0, "the deer slams the player's figure")
	_check(theirs.global_position.distance_to(their_start) < 4.0, "...and ignores the enemy's own")

	print()
	if _fails.is_empty():
		print("ALL OK")
	else:
		print("FAILURES: ", _fails)
	quit(0 if _fails.is_empty() else 1)


func RunSave_save_load() -> void:
	var Save = load("res://scripts/run_save.gd")
	Save.save(run)
	var flicks: int = run.upgradler_deaths
	run.upgradler_deaths = 99
	run.upgradler_kills = 99
	run.upgradler_squad_kills = 99
	run.upgrade_grants = 99
	run.deck_scaler.clear()
	Save.load_into(run)
