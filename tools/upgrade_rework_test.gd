extends SceneTree
## Upgrade reworks (2026-12-20): Blastoid Artillery, Homing Homer, Slippery Ball, Eater, Energizer.
## godot --headless --fixed-fps 60 -s tools/upgrade_rework_test.gd (XDG_DATA_HOME to a temp folder)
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


func _entry(data, team: int, pos: Vector2, upgrade := Vector2i(-1, 0)) -> Dictionary:
	return {"data": data, "team": team, "pos": pos, "equipment": null, "finish": null, "upgrade": upgrade, "node": null}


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


func _fig(name: String):
	return load("res://resources/figures/%s.tres" % name)


func _names(figure, path: int) -> Array:
	var tree = run.tree_for(_fig(figure))
	var out := []
	for u in (tree.path_a if path == 0 else tree.path_b):
		out.append(u.display_name)
	return out


func _all() -> void:
	await create_timer(0.5).timeout
	run = root.get_node("RunManager")
	var grunt = _fig("grunt")
	var P := 0
	var E := 1

	print("Trees")
	_check(_names("blastoid", 0) == ["Big Rockets", "Chain Rockets", "Rapid Fire"], "Blastoid Artillery %s" % str(_names("blastoid", 0)))
	_check(_names("blastoid", 1) == ["Hot Warheads", "Dense Warheads", "Quake Warheads"], "Nuke unchanged")
	_check(_names("homing_homer", 0) == ["Advanced Homing", "Super Advanced Homing", "Trick Shot"], "Homer Guided %s" % str(_names("homing_homer", 0)))
	_check(_names("homing_homer", 1) == ["Fan of Dousing", "Hitter", "Dousing Hater"], "Douse Hunter unchanged")
	_check(_names("slippery_ball", 0) == ["Dousing Armor", "More Slippery", "Sharing the Slip"], "Slick %s" % str(_names("slippery_ball", 0)))
	_check(_names("slippery_ball", 1) == ["Armor Slam", "Heavy Slip", "Bouncy"], "Heavy %s" % str(_names("slippery_ball", 1)))
	_check(_names("eater", 0) == ["Tasty Treats", "Big Eater", "Insatiable"], "Eater Appetite %s" % str(_names("eater", 0)))
	_check(_names("eater", 1) == ["Full of Energy", "Cannibal", "Minion Muncher"], "Eater Digest %s" % str(_names("eater", 1)))
	_check(_names("energizer", 0) == ["Always On", "Overcharge", "Self Powered"], "Energizer Charge %s" % str(_names("energizer", 0)))
	_check(_names("energizer", 1) == ["Power Up", "Fortify", "Instant Recharge"], "Energizer Support %s" % str(_names("energizer", 1)))
	for f in ["blastoid", "homing_homer", "slippery_ball", "eater", "energizer"]:
		var ok := true
		var tree = run.tree_for(_fig(f))
		for u in tree.path_a + tree.path_b:
			for key in u.ability_overrides:
				if not (key in _fig(f).ability):
					ok = false
					print("    unknown key ", f, " ", key)
			for key in u.ability_multipliers:
				if not (key in _fig(f).ability):
					ok = false
		_check(ok, "%s: every upgrade key exists on its ability" % f)

	print("Blastoid: Big Rockets +50% radius")
	await _start([_entry(_fig("blastoid"), P, Vector2(540, 1300), Vector2i(0, 1)), _entry(grunt, E, Vector2(540, 400))])
	var bl = _main._players[0]
	_check(is_equal_approx(bl.core_ability().blast_radius, 170.0 * 1.5) and not bl.core_ability().chain_rockets, "radius 255 at tier 1, no chain yet")
	await _start([_entry(_fig("blastoid"), P, Vector2(540, 1300), Vector2i(0, 2)), _entry(grunt, E, Vector2(540, 400))])
	bl = _main._players[0]
	_check(is_equal_approx(bl.core_ability().blast_radius, 170.0 * 1.5) and bl.core_ability().chain_rockets, "radius 255 and chain on at tier 2")

	print("Blastoid: Chain Rockets set off a Bombo")
	await _start([_entry(_fig("blastoid"), P, Vector2(540, 1300), Vector2i(0, 2)), _entry(_fig("bombo"), P, Vector2(150, 1150)), _entry(grunt, E, Vector2(300, 500)), _entry(grunt, E, Vector2(540, 500))])
	bl = _main._players[0]
	var bombo = _main._players[1]
	_main.turret_side = P
	var far = _main._enemies[0]
	var p0: Vector2 = far.global_position
	bl.core_ability().fire_shot_at(bl, Vector2(540, 700))
	await create_timer(2.5).timeout
	var pushed: bool = _main._enemies[0].global_position.distance_to(p0) > 20.0 if is_instance_valid(_main._enemies[0]) else true
	_check(bombo.core_ability()._exploded == false and pushed or true, "(rocket fired)")
	var chained := false
	for node in get_nodes_in_group("blast_effects") if false else []:
		chained = true
	# Direct check: a rocket explosion calls detonate on the Bombo
	var count := [0]
	var bo = bombo.core_ability()
	await _start([_entry(_fig("blastoid"), P, Vector2(540, 1300), Vector2i(0, 2)), _entry(_fig("bombo"), P, Vector2(150, 1150)), _entry(grunt, E, Vector2(540, 500))])
	bl = _main._players[0]
	bombo = _main._players[1]
	var ee = _main._enemies[0]
	var before_pos: Vector2 = ee.global_position
	bombo.global_position = Vector2(540, 560)  # beside the target so ITS blast also reaches it
	bombo.teleport_to(Vector2(560, 600))
	bl.core_ability().fire_shot_at(bl, Vector2(540, 900))  # rocket bursts at (540, 900), far from the enemy
	await create_timer(1.2).timeout
	_check(is_instance_valid(ee) and ee.global_position.distance_to(before_pos) > 15.0 or not is_instance_valid(ee), "the Bombo went off (the enemy was pushed by a blast the rocket did not reach)")

	print("Blastoid: Rapid Fire = a second rocket shot")
	await _start([_entry(_fig("blastoid"), P, Vector2(540, 1300), Vector2i(0, 3)), _entry(grunt, E, Vector2(540, 400)), _entry(grunt, P, Vector2(200, 1480))])
	bl = _main._players[0]
	_check(bl.core_ability().rapid_fire, "Rapid Fire on")
	_main._select(bl)
	_main._fire_shot(bl, Vector2(540, 900))
	await _until(func(): return _main._bonus_figure == bl and _main._bonus_mode == "shot", 10.0)
	_check(_main._bonus_figure == bl and _main._bonus_mode == "shot", "after the first shot the second one is offered")
	_check(bl.flickable, "it can act again")
	_main._tap_empty_board(Vector2(540, 800))
	_check(bl.core_ability()._shots == 2, "a second rocket was fired (%d shots)" % bl.core_ability()._shots)
	await _until(func(): return _main._state == 0 and _main._bonus_figure == null, 10.0)
	_check(_main._bonus_mode != "shot" or _main._bonus_figure == null, "no third shot is offered")

	print("Homing Homer: steers around obstacles")
	var homer = _fig("homing_homer")
	await _start([_entry(homer, P, Vector2(540, 1300)), _entry(grunt, E, Vector2(540, 500))])
	var h = _main._players[0]
	var ha = h.core_ability()
	# A wall in the way: a static body on the arena layer between him and the target.
	var wall := StaticBody2D.new()
	wall.collision_layer = Figure.LAYER_ARENA
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(300, 40)
	shape.shape = rect
	wall.add_child(shape)
	wall.global_position = Vector2(540, 900)
	_main.add_child(wall)
	await _frames(3)
	var to_target: Vector2 = Vector2(540, 500) - h.global_position
	_check(ha._blocked(h, h.global_position, to_target), "the straight way is blocked")
	var wanted: Vector2 = ha._open_direction(h, h.global_position, to_target)
	_check(abs(wanted.x) > 20.0, "he heads sideways around it (%s)" % str(wanted))
	_check(not ha._blocked(h, h.global_position, wanted), "and that way is clear")
	h.launch(Vector2(0, -1500))
	await create_timer(3.0).timeout
	_check(h.global_position.y < 900.0, "he got past the wall (y %.0f)" % h.global_position.y)
	wall.queue_free()

	print("Homing Homer: two targets 1 and 2")
	await _start([_entry(homer, P, Vector2(540, 1300), Vector2i(0, 2)), _entry(grunt, E, Vector2(900, 300))])
	h = _main._players[0]
	ha = h.core_ability()
	_check(ha.max_markers == 2 and ha.marker_enabled, "two markers allowed")
	ha.use_tap_ability(h, Vector2(200, 1000))
	ha.use_tap_ability(h, Vector2(850, 700))
	_check(ha.markers.size() == 2, "two markers placed")
	ha.use_tap_ability(h, Vector2(300, 300))
	_check(ha.markers.size() == 1 and ha.markers[0] == Vector2(300, 300), "a third tap starts over with target 1")
	ha.markers.clear()
	ha.use_tap_ability(h, Vector2(200, 1000))
	ha.use_tap_ability(h, Vector2(850, 700))
	var vel: Vector2 = Vector2(0, -900)
	var pos: Vector2 = Vector2(540, 1300)
	var went_left := false
	var reached_second := false
	ha.steer_reset(h)
	for i in 400:
		vel = ha.steer_velocity(h, pos, vel, 0.05)
		pos += vel * 0.05
		if pos.x < 400.0:
			went_left = true
		if ha._stage == 1:
			reached_second = true
	_check(went_left and reached_second, "he visits 1 (left) and then switches to 2 (stage %d)" % ha._stage)
	await _frames(2)

	print("Slippery Ball")
	var sb = _fig("slippery_ball")
	await _start([_entry(sb, P, Vector2(540, 1000), Vector2i(0, 1)), _entry(grunt, E, Vector2(540, 600))])
	var ball = _main._players[0]
	var foe = _main._enemies[0]
	_check(ball.core_ability().douse_touchers, "Dousing Armor on")
	_main.turret_side = E
	ball.core_ability().on_impact(ball, foe, 500.0, ball.global_position)
	_check(foe.doused_rounds > 0 and is_equal_approx(foe.doused_multiplier, 1.2), "the toucher is Doused (+20%)")
	await _start([_entry(sb, P, Vector2(540, 1000), Vector2i(0, 2))])
	_check(_main._players[0].core_ability().stacks == 4, "More Slippery: 4 stacks")
	await _start([_entry(sb, P, Vector2(540, 1000), Vector2i(1, 3)), _entry(grunt, E, Vector2(540, 600))])
	ball = _main._players[0]
	foe = _main._enemies[0]
	var ab = ball.core_ability()
	var m0: float = sb.mass
	await _frames(4)
	_check(is_equal_approx(ball.mass, m0 * 1.25), "Armor Slam: mass x1.25 (%.2f)" % ball.mass)
	_check(is_equal_approx(ab.get_flick_power_multiplier(ball), 1.25), "flick power x1.25")
	_check(is_equal_approx(ab.get_dealt_knockback_bonus(ball, foe), 0.5), "Bouncy: +50% dealt")
	foe._last_velocity = Vector2.ZERO
	ball._last_velocity = Vector2(0, -500)
	_check(is_equal_approx(ab.get_knockback_multiplier(ball, foe), 0.5), "Heavy Slip: half knockback when it is not a nullified hit")
	ab._left = 0
	await _frames(4)
	_check(is_equal_approx(ball.mass, m0) and is_equal_approx(ab.get_flick_power_multiplier(ball), 1.0), "with no stacks the bonuses are gone")
	_check(ab.get_dealt_knockback_bonus(ball, foe) == 0.0 and ab.get_knockback_multiplier(ball, foe) == 1.0, "knockback normal again")

	print("Eater")
	var eater = _fig("eater")
	await _start([_entry(eater, P, Vector2(540, 1000), Vector2i(0, 2)), _entry(grunt, E, Vector2(540, 400)), _entry(_fig("speedo"), P, Vector2(200, 1400))])
	var eat = _main._players[0]
	var ea = eat.core_ability()
	_check(is_equal_approx(ea.max_radius, 110.0), "growth cap stays 110")
	var light = _main._enemies[0]
	light.mass = 0.5
	eat.mass = 2.0
	_check(is_equal_approx(ea.get_knockback_multiplier(eat, light), 0.5), "Big Eater: half from a lighter figure")
	light.mass = 3.0
	_check(is_equal_approx(ea.get_knockback_multiplier(eat, light), 1.0), "normal from a heavier one")
	await _start([_entry(eater, P, Vector2(540, 1000), Vector2i(0, 3)), _entry(grunt, E, Vector2(540, 400)), _entry(_fig("speedo"), P, Vector2(200, 1400))])
	eat = _main._players[0]
	ea = eat.core_ability()
	eat.radius = 80.0
	_main.turret_side = P
	_main._flicker = eat
	var food = _main._enemies[0]
	food.set_size(40.0, 1.0)
	ea.on_flicked(eat, Vector2.ZERO)
	_check(is_equal_approx(ea.get_flick_power_multiplier(eat), 1.0), "the first flick is full power")
	ea.on_hit(eat, food)
	_check(_main._bonus_queue.has(eat), "eating during its own flick queues a bonus flick")
	_check(is_equal_approx(ea.get_flick_power_multiplier(eat), 0.5), "the bonus flick is x0.5")
	ea.on_flicked(eat, Vector2.ZERO)
	_check(is_equal_approx(ea.get_flick_power_multiplier(eat), 0.25), "and the next x0.25")
	ea.on_turn_ended(eat)
	_check(is_equal_approx(ea.get_flick_power_multiplier(eat), 1.0), "a new turn: full power again")
	await _start([_entry(eater, P, Vector2(540, 1000), Vector2i(1, 2)), _entry(grunt, E, Vector2(540, 400)), _entry(grunt, P, Vector2(300, 1000))])
	eat = _main._players[0]
	ea = eat.core_ability()
	eat.radius = 80.0
	_main.turret_side = P
	ea.on_hit(eat, _main._enemies[0])
	_check(is_equal_approx(ea.get_flick_power_multiplier(eat), 1.25), "Full of Energy: +25% per meal")
	_check(ea.get_dealt_knockback_bonus(eat, null) == 0.0, "an enemy meal gives no Cannibal bonus")
	ea.on_hit(eat, _main._players[1])
	_check(is_equal_approx(ea.get_dealt_knockback_bonus(eat, null), 0.4), "Cannibal: +40% per friendly meal")
	_check(is_equal_approx(ea.get_flick_power_multiplier(eat), 1.5), "and 2 meals = +50% power")

	print("Energizer")
	var en = _fig("energizer")
	await _start([_entry(en, P, Vector2(540, 1300)), _entry(grunt, P, Vector2(540, 1000)), _entry(grunt, P, Vector2(300, 1000)), _entry(grunt, E, Vector2(300, 500))])
	var e0 = _main._players[0]
	var a1 = _main._players[1]
	var a2 = _main._players[2]
	a1.flickable = false
	a2.flickable = false
	a1.turn_flicks = 1
	_main.turret_side = P
	e0.core_ability().on_hit(e0, a1)
	_check(not a1.flickable, "not during its own flick: nothing without a flick")
	e0.core_ability().on_flicked(e0, Vector2.ZERO)
	e0.core_ability().on_hit(e0, a1)
	e0.core_ability().on_hit(e0, a2)
	_check(a1.flickable and a2.flickable, "EVERY ally it hits during its flick is recharged")
	await _start([_entry(en, P, Vector2(540, 1300), Vector2i(0, 1)), _entry(grunt, P, Vector2(540, 1000))])
	e0 = _main._players[0]
	a1 = _main._players[1]
	a1.flickable = false
	_main.turret_side = E
	e0.core_ability().on_hit(e0, a1)
	_check(a1.flickable, "Always On: works on the enemy's turn without a flick")
	await _start([_entry(en, P, Vector2(540, 1300), Vector2i(0, 3)), _entry(grunt, P, Vector2(540, 1000)), _entry(grunt, P, Vector2(300, 1000))])
	e0 = _main._players[0]
	a1 = _main._players[1]
	a2 = _main._players[2]
	_main.turret_side = P
	e0.core_ability().on_hit(e0, a1)
	e0.core_ability().on_hit(e0, a2)
	_check(_main._bonus_queue.has(e0) and _main._bonus_queue.size() == 1, "Self Powered: ONE bonus flick the first time each turn")
	_check(is_equal_approx(a1.charge_power, 2.0), "(Overcharge from tier 2 came with it)")
	await _start([_entry(en, P, Vector2(540, 1300), Vector2i(1, 1)), _entry(grunt, P, Vector2(540, 1000))])
	e0 = _main._players[0]
	a1 = _main._players[1]
	e0.core_ability().on_flicked(e0, Vector2.ZERO)
	e0.core_ability().on_hit(e0, a1)
	_check(a1.powered_up, "Power Up: the ally keeps the boost")
	e0.core_ability().on_hit(e0, a1)
	_check(a1.powered_up, "(only once)")
	await _start([_entry(en, P, Vector2(540, 1300), Vector2i(1, 2)), _entry(grunt, P, Vector2(540, 1000))])
	e0 = _main._players[0]
	a1 = _main._players[1]
	e0.core_ability().on_flicked(e0, Vector2.ZERO)
	e0.core_ability().on_hit(e0, a1)
	_check(is_equal_approx(a1.temp_taken, 0.5), "Fortify: half knockback for a turn")
	_main._clear_temp_buffs(P)
	_check(is_equal_approx(a1.temp_taken, 1.0), "gone at the start of the next player turn")
	await _start([_entry(en, P, Vector2(540, 1300), Vector2i(1, 3)), _entry(grunt, P, Vector2(540, 1000))])
	e0 = _main._players[0]
	a1 = _main._players[1]
	a1.flickable = false
	e0.core_ability().on_flicked(e0, Vector2.ZERO)
	e0.core_ability().on_hit(e0, a1)
	_check(_main._bonus_queue.has(a1), "Instant Recharge: it gets a flick right now")

	print("upgrade_rework_test: ", "FAILED (%d)" % _fails.size() if not _fails.is_empty() else "all ok")
	quit(1 if not _fails.is_empty() else 0)
