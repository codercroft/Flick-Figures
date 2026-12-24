extends SceneTree
## Assassin (stab, stacking, minimum-size kill, immunity), Homing Homer (curve, marker, doused, bonuses, AI + preview),
## Slippery Ball (stacks, either side, sharing) and the Pull Aggro equipment (targeting).
## godot --headless --fixed-fps 60 -s tools/new_figures_test.gd (XDG_DATA_HOME to a temp folder)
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


func _entry(data, team: int, pos: Vector2, equipment = null) -> Dictionary:
	return {"data": data, "team": team, "pos": pos, "equipment": equipment, "finish": null, "upgrade": Vector2i(-1, 0), "node": null}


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


func _all() -> void:
	await create_timer(0.5).timeout
	run = root.get_node("RunManager")
	var grunt = load("res://resources/figures/grunt.tres")
	var assassin = load("res://resources/figures/assassin.tres")
	var homer = load("res://resources/figures/homing_homer.tres")
	var ball = load("res://resources/figures/slippery_ball.tres")
	var scaler = load("res://resources/figures/scaler.tres")
	var hat = load("res://resources/figures/hat_man.tres")
	var PLAYER := 0
	var ENEMY := 1

	print("Registry")
	var reg = run.config.registry
	_check(reg.draftable.has(assassin) and reg.draftable.has(homer) and reg.draftable.has(ball), "all three are draftable")
	_check(assassin.rarity == 0 and homer.rarity == 0 and ball.rarity == 1, "rarities Common / Common / Uncommon")
	_check(ball.mass == 1.0 and ball.flick_power_multiplier == 1.0, "Slippery Ball is Grunt-sized")
	_check(run.tree_for(assassin) != null and run.tree_for(homer) != null and run.tree_for(ball) != null, "all have upgrade trees")
	_check(run.tree_for(ball).path_a.size() == 3 and run.tree_for(ball).path_b.size() == 3, "Slippery Ball: two paths (Slick, Heavy)")
	_check(run.config.equipment_pool.any(func(e): return e.display_name == "Pull Aggro"), "Pull Aggro is in the equipment pool")

	print("Assassin: stab on contact (own turn only)")
	await _start([_entry(assassin, PLAYER, Vector2(540, 1100)), _entry(grunt, ENEMY, Vector2(540, 600)), _entry(grunt, PLAYER, Vector2(200, 1480))])
	var a = _main._players[0]
	var victim = _main._enemies[0]
	_main.turret_side = ENEMY
	a.launch(Vector2(0, -700))
	await create_timer(1.5).timeout
	_check(not victim.is_stabbed(), "a touch on the OTHER side's turn does not stab")
	_main.turret_side = PLAYER
	a.linear_velocity = Vector2.ZERO
	a.teleport_to(Vector2(540, 1100))
	victim.teleport_to(Vector2(540, 600))
	a.ability.on_turn_ended(a)
	await _frames(3)
	a.launch(Vector2(0, -700))
	await create_timer(1.5).timeout
	_check(victim.is_stabbed(), "a touch on his own turn stabs the first figure")
	var r0: float = victim.radius
	var m0: float = victim.mass
	_main._tick_stabs(ENEMY)
	_check(is_equal_approx(victim.radius, r0 * 0.9) and is_equal_approx(victim.mass, m0 * 0.9), "turn 1: -10%% size and mass (%.1f / %.2f)" % [victim.radius, victim.mass])
	_main._tick_stabs(PLAYER)
	_check(is_equal_approx(victim.radius, r0 * 0.9), "only the victim's side's turns count")
	_main._tick_stabs(ENEMY)
	_main._tick_stabs(ENEMY)
	_check(is_equal_approx(victim.radius, r0 * 0.729) and not victim.is_stabbed(), "after 3 turns: x0.729 and the stab is over (%.1f)" % victim.radius)
	_main._tick_stabs(ENEMY)
	_check(is_equal_approx(victim.radius, r0 * 0.729), "no more shrinking afterwards")
	var drops := 0
	victim.apply_stab(a, a.ability)
	victim.linear_velocity = Vector2(400, 0)
	await _frames(20)
	for c in victim.get_parent().get_children():
		if c is BloodSpot:
			drops += 1
	_check(drops > 0, "a moving stabbed figure leaves blood (%d drops)" % drops)

	print("Assassin: one stab per turn, Multi Stab, immunity")
	await _start([_entry(assassin, PLAYER, Vector2(540, 1100)), _entry(grunt, ENEMY, Vector2(300, 600)), _entry(grunt, ENEMY, Vector2(780, 600)), _entry(grunt, PLAYER, Vector2(540, 1480))])
	a = _main._players[0]
	var e1 = _main._enemies[0]
	var e2 = _main._enemies[1]
	var ab = a.ability
	ab.on_hit(a, e1)
	ab.on_hit(a, e2)
	_check(e1.is_stabbed() and not e2.is_stabbed(), "only the first figure per turn is stabbed")
	ab.on_turn_ended(a)
	ab.multi_stab = true
	ab.on_hit(a, e2)
	ab.on_hit(a, e1)
	_check(e2.is_stabbed(), "Multi Stab: any number per turn")
	e1.stab_stacks.clear()
	e1.elite = true
	_check(not e1.apply_stab(a, ab), "elites are immune")
	ab.hits_bosses = true
	_check(e1.apply_stab(a, ab) and is_equal_approx(e1.stab_stacks[0].rate, 0.05), "Big Game Hunter: elites take it at 5%")
	var wall = load("res://resources/figures/wall_piece.tres")
	await _start([_entry(assassin, PLAYER, Vector2(540, 1100)), _entry(wall, ENEMY, Vector2(300, 400)), _entry(wall, ENEMY, Vector2(780, 400))])
	var wp = _main._enemies[0]
	var ab4 = load("res://scripts/abilities/assassin_ability.gd").new()
	_check(wall.creep_distance > 0.0 and wp.stab_immunity() == 1, "The Wall's pieces count as bosses (immunity 1)")
	_check(not wp.apply_stab(_main._players[0], ab4), "a Wall piece resists a normal stab")
	ab4.hits_bosses = true
	var wr0: float = wp.radius
	var wm0: float = wp.mass
	_check(wp.apply_stab(_main._players[0], ab4), "Big Game Hunter stabs a Wall piece")
	_main._tick_stabs(ENEMY)
	_check(is_equal_approx(wp.radius, wr0 * 0.95) and is_equal_approx(wp.mass, wm0 * 0.95), "5%% size and mass per turn (%.1f / %.2f)" % [wp.radius, wp.mass])
	ab4.unlimited = true
	wp.stab_stacks.clear()
	wp.apply_stab(_main._players[0], ab4)
	var wturns := 0
	while is_instance_valid(wp) and not wp.knocked_off and wturns < 80:
		_main._tick_stabs(ENEMY)
		wturns += 1
	await _frames(3)
	_check(wp.knocked_off or not is_instance_valid(wp), "a Wall piece shrinking below the minimum disappears (%d turns)" % wturns)
	_check(not _main._enemies.has(wp), "and counts as knocked off")
	await _start([_entry(assassin, PLAYER, Vector2(540, 1100)), _entry(grunt, ENEMY, Vector2(540, 380)), _entry(hat, ENEMY, Vector2(540, 600))])
	var hat_fig = _main._hat_man
	_check(hat_fig != null and hat_fig.stab_immunity() == 2 and not hat_fig.apply_stab(_main._players[0], ab), "the Hat Man can never be stabbed")

	print("Assassin: stacking, Open Wound, Bloodloss, Killing Frenzy, minimum size kill")
	await _start([_entry(scaler, PLAYER, Vector2(540, 1100)), _entry(grunt, ENEMY, Vector2(540, 500)), _entry(grunt, ENEMY, Vector2(300, 400))])
	var sc = _main._players[0]
	victim = _main._enemies[0]
	var tough = _main._enemies[1]
	var ab2 = load("res://scripts/abilities/assassin_ability.gd").new()
	ab2.stacking = true
	victim.apply_stab(sc, ab2)
	victim.apply_stab(sc, ab2)
	_check(victim.stab_stacks.size() == 2, "Repeated Assault: stabbing again adds a stack")
	_main._tick_stabs(ENEMY)
	_check(is_equal_approx(victim.radius / 60.0, 0.81), "two stacks: x0.9 each per turn (%.3f)" % (victim.radius / 60.0))
	victim.apply_stab(sc, ab2)
	_check(victim.stab_stacks.all(func(s): return s.turns == 3), "a new stab refreshes every stack's duration")
	var ab3 = load("res://scripts/abilities/assassin_ability.gd").new()
	ab3.unlimited = true
	ab3.power_loss = 0.15
	ab3.victim_knockback = 1.3
	var p0: float = tough.aura_flick_multiplier()
	var k0: float = tough.aura_knockback_multiplier()
	tough.apply_stab(sc, ab3)
	_check(tough.stab_stacks[0].turns == -1, "Open Wound: no turn limit")
	_main._tick_stabs(ENEMY)
	_check(is_equal_approx(tough.aura_flick_multiplier(), p0 * 0.85), "Bloodloss: -15%% flick power per turn")
	_check(is_equal_approx(tough.aura_knockback_multiplier(), k0 * 1.3), "Killing Frenzy: +30%% knockback taken")
	var kills_before: int = sc.growth.kills
	var count := 0
	while is_instance_valid(tough) and not tough.knocked_off and count < 40:
		_main._tick_stabs(ENEMY)
		count += 1
	await _frames(3)
	_check(tough.knocked_off or not is_instance_valid(tough), "an unlimited stab bleeds the figure out below the minimum size (%d turns)" % count)
	_check(not _main._enemies.has(tough), "it is gone from the enemy list")
	_check(sc.growth.kills == kills_before + 1, "and counts as the stabber's kill (Scaler kills %d -> %d)" % [kills_before, sc.growth.kills])

	print("Homing Homer: curve, marker, doused, bonuses")
	await _start([_entry(homer, PLAYER, Vector2(540, 1300)), _entry(grunt, PLAYER, Vector2(900, 1300)), _entry(grunt, ENEMY, Vector2(400, 900)), _entry(grunt, ENEMY, Vector2(850, 900))])
	var h = _main._players[0]
	var plain = _main._players[1]
	var near = _main._enemies[0]
	var far = _main._enemies[1]
	h.launch(Vector2(0, -1500))
	plain.launch(Vector2(0, -1500))
	await _frames(14)
	_check(h.global_position.x < 500.0, "he curves toward the nearest enemy (x %.0f)" % h.global_position.x)
	_check(absf(plain.global_position.x - 900.0) < 30.0, "a plain Grunt flies straight (x %.0f)" % plain.global_position.x)
	_check(h.linear_velocity.length() > 600.0, "he keeps his speed (%.0f)" % h.linear_velocity.length())
	var preview: PackedVector2Array = _main._steer_preview(h, Vector2(540, 1300), Vector2(0, -1500))
	_check(preview.size() > 5 and _main._steer_preview(plain, Vector2(540, 1300), Vector2(0, -1500)).is_empty(), "the aim preview curves for him only")

	await _start([_entry(homer, PLAYER, Vector2(540, 1300)), _entry(grunt, ENEMY, Vector2(400, 900)), _entry(grunt, ENEMY, Vector2(850, 900))])
	h = _main._players[0]
	near = _main._enemies[0]
	far = _main._enemies[1]
	far.doused_rounds = 2
	h.ability.home_on_doused = true
	h.launch(Vector2(0, -1500))
	await _frames(14)
	_check(h.global_position.x > 560.0, "Fan of Dousing: he goes for the doused figure (x %.0f)" % h.global_position.x)

	await _start([_entry(homer, PLAYER, Vector2(540, 1300)), _entry(grunt, ENEMY, Vector2(800, 500))])
	h = _main._players[0]
	h.ability.marker_enabled = true
	_check(h.ability.get_tap_ability(h).kind == "point" and h.ability.use_tap_ability(h, Vector2(150, 700)), "Advanced Homing: a tap places a marker")
	h.launch(Vector2(0, -1500))
	await _frames(14)
	_check(h.global_position.x < 480.0, "he heads for the marker, not the enemy (x %.0f)" % h.global_position.x)
	var hb = load("res://scripts/abilities/homing_homer_ability.gd").new()
	hb.distance_bonus = 0.3
	hb._active = true
	hb._travel = 500.0
	_check(is_equal_approx(hb.get_dealt_knockback_bonus(null, null), 0.15), "Trick Shot: +15%% at 500 px")
	hb._travel = 2000.0
	_check(is_equal_approx(hb.get_dealt_knockback_bonus(null, null), 0.3), "Trick Shot: capped at +30%")
	hb.doused_knockback = 0.5
	var d = _main._enemies[0]
	d.doused_rounds = 2
	_check(is_equal_approx(hb.get_dealt_knockback_bonus(null, d), 0.8), "Dousing Hater: +50%% vs doused on top (%.2f)" % hb.get_dealt_knockback_bonus(null, d))

	print("Homing Homer: enemy AI follows the curve")
	await _start([_entry(homer, ENEMY, Vector2(540, 400)), _entry(grunt, PLAYER, Vector2(850, 1000)), _entry(grunt, PLAYER, Vector2(200, 1480))])
	var eh = _main._enemies[0]
	_main.ai._prepare()
	_check(_main.ai._path_affected(eh, eh.global_position, Vector2.DOWN, 800.0), "its flights are always simulated")
	var sim: Dictionary = _main.ai._simulate_flight(eh, eh.global_position, Vector2(0, 1500))
	var last: Vector2 = sim.points[sim.points.size() - 1]
	_check(last.x > 600.0, "the simulated flight bends toward a player figure (ends x %.0f)" % last.x)
	var choice: Dictionary = _main.ai.choose_flick([eh], _main._targets(), _main.board.get_table_rect(), _main.max_flick_force)
	_check(not choice.is_empty(), "it can choose a flick")

	print("Slippery Ball: stacks, either side, sharing")
	await _start([_entry(ball, PLAYER, Vector2(540, 1100)), _entry(grunt, PLAYER, Vector2(300, 1100)), _entry(grunt, ENEMY, Vector2(540, 700))])
	var b = _main._players[0]
	var mate = _main._players[1]
	var foe = _main._enemies[0]
	_check(b.ability.stacks_left() == 2 and b.ability.is_slippery(), "starts with 2 stacks")
	b.launch(Vector2(1, 0))
	await _frames(3)
	_main.turret_side = PLAYER
	foe.launch(Vector2(0, 1500))
	await create_timer(1.2).timeout
	_check(b.ability.stacks_left() == 2, "a hit on the player's own turn is free")
	foe.linear_velocity = Vector2.ZERO
	foe.teleport_to(Vector2(540, 700))
	b.teleport_to(Vector2(540, 1100))
	b.ability._touching.clear()
	_main.turret_side = ENEMY
	var pos_before: Vector2 = b.global_position
	foe.launch(Vector2(0, 1500))
	await create_timer(1.2).timeout
	_check(b.ability.stacks_left() == 1, "a hit on the enemy's turn uses a stack (%d left)" % b.ability.stacks_left())
	_check(b.global_position.distance_to(pos_before) < 25.0, "and does not move him (%.1f px)" % b.global_position.distance_to(pos_before))
	_check(b.field_immune(), "magnet and glue immunity while slippery")
	b.ability.share_slip = true
	mate.launch(Vector2(1, 0))
	await _frames(3)
	mate.teleport_to(Vector2(300, 1100))
	b.teleport_to(Vector2(540, 1100))
	mate.launch(Vector2(1500, 0))
	await create_timer(1.0).timeout
	_check(mate.ability.pulls_aggro(mate) == false and mate.field_immune(), "Sharing the Slip: the teammate is slippery now")
	_check(mate._granted_slip != null and mate._granted_slip.stacks_left() == 1, "with exactly 1 stack")
	mate.teleport_to(Vector2(300, 1100))
	b.teleport_to(Vector2(540, 1100))
	b.ability._touching.clear()
	mate.launch(Vector2(1500, 0))
	await create_timer(1.0).timeout
	_check(mate._granted_slip.stacks_left() == 1, "only once per teammate per combat")

	print("Pull Aggro")
	var pa = load("res://resources/equipment/pull_aggro.tres")
	await _start([_entry(grunt, PLAYER, Vector2(200, 1480), pa), _entry(grunt, PLAYER, Vector2(540, 1100)), _entry(grunt, ENEMY, Vector2(540, 380))])
	var wearer = _main._players[0]
	var other = _main._players[1]
	_check(wearer.ability.pulls_aggro(wearer), "the wearer pulls aggro")
	_check(_main._targets() == [wearer], "enemy targets = only the wearer")
	_check(_main._wizard_curse_targets() == [wearer], "the Wizard's curse targets only the wearer")
	_check(_main.aggro_filter(_main._players) == [wearer], "so does Fat Man's grab list")
	var enemy = _main._enemies[0]
	var shot: Dictionary = _main.ai.choose_flick([enemy], _main._targets(), _main.board.get_table_rect(), _main.max_flick_force)
	var to_wearer: Vector2 = (wearer.global_position - enemy.global_position).normalized()
	var to_other: Vector2 = (other.global_position - enemy.global_position).normalized()
	_check(not shot.is_empty() and shot.impulse.normalized().dot(to_wearer) > 0.9, "the AI shoots roughly toward the wearer (aim error is random)")
	_main.force_knock_off(wearer)
	await _frames(3)
	_check(_main._targets() == [other], "once the wearer is gone enemies go back to normal")

	if _fails.is_empty():
		print("ALL OK")
		quit(0)
	else:
		print("FAILED: %d" % _fails.size())
		quit(1)
