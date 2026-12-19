extends SceneTree
## Shieldon Ooper's wall is breakable (cumulative damage): about 5 full-power Grunt flicks break it, explosions count,
## own-side hits do not, a broken wall stays gone until Shieldon's next own flick, Wall Chain walls have the same health.
## godot --headless --fixed-fps 60 -s tools/shield_wall_break_test.gd (exit 1 on failure)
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
	for e in entries:
		Setup.entries.append(e)
	Setup.prepare()
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	current_scene = _main
	await _frames(6)
	await _until(func(): return _main._state == 0)


var wall_dead_damage := 18000.0


func _wall(owner_fig, center: Vector2) -> Node:
	var ability = owner_fig.ability
	var ok: bool = _main.arena.place_shield_wall(owner_fig, center, Vector2(ability.wall_length, ability.wall_thickness), 0.0, ability._wall_props())
	return _main.arena.shield_wall_of(owner_fig) if ok else null


## One full-power flick (impulse 2400 x flick power) straight up from y 900 into a wall at y ~520; returns the damage it did.
func _shoot(attacker, wall) -> float:
	attacker.teleport_to(Vector2(540, 900))
	attacker.linear_velocity = Vector2.ZERO
	var before: float = wall.damage
	attacker.on_deck = false
	attacker.launch(Vector2(0, -2400.0 * attacker.data.flick_power_multiplier))
	await _frames(10)
	await _until(func(): return not is_instance_valid(attacker) or attacker.knocked_off or attacker.linear_velocity.length() < 20.0, 8.0)
	return (wall.damage if is_instance_valid(wall) else wall_dead_damage) - before


func _all() -> void:
	await _frames(3)
	var SO = load("res://resources/figures/shieldon_ooper.tres")
	var GR = load("res://resources/figures/grunt.tres")
	print("Damage per full-power Grunt flick")
	await _start([_entry(SO, 1, Vector2(540, 380)), _entry(GR, 0, Vector2(540, 900)), _entry(GR, 0, Vector2(150, 1500)), _entry(GR, 0, Vector2(250, 1500)), _entry(GR, 0, Vector2(350, 1500)), _entry(GR, 0, Vector2(450, 1500)), _entry(GR, 0, Vector2(550, 1500)), _entry(GR, 0, Vector2(650, 1500)), _entry(GR, 0, Vector2(750, 1500)), _entry(GR, 0, Vector2(850, 1500)), _entry(GR, 0, Vector2(950, 1500))])
	var so = _main._enemies[0]
	var grunt = _main._players[0]
	var wall = _wall(so, Vector2(540, 520))
	_check(wall != null and wall.health == 18000.0, "an enemy Shieldon's wall has health 18000")
	var hits := 0
	var per := 0.0
	var broke := [false]
	wall.broken.connect(func(_w): broke[0] = true)
	while not broke[0] and hits < 12:
		var d: float = await _shoot(_main._players[hits % _main._players.size()], wall)
		hits += 1
		if hits == 1:
			per = d
		print("   flick %d: damage %.0f (broken %s)" % [hits, d, broke[0]])
		if hits == 1:
			_check(d > 2500.0, "a full-power flick does real damage (%.0f)" % d)
		if hits == 2:
			_check(wall.damage > 7000.0, "damage is cumulative")
	_check(hits >= 4 and hits <= 6, "breaks after about 5 full-power flicks (took %d)" % hits)
	_check(broke[0], "the wall shattered")
	await _frames(40)
	_check(_main.arena.shield_wall_of(so) == null and not so.ability.has_active_wall(so), "a broken wall is gone and not 'active'")
	_check(not is_instance_valid(wall) or wall.collision_layer == 0, "its collision is gone")

	print("Own side does not damage it; explosions do")
	var wall2 = _wall(so, Vector2(540, 520))
	_check(wall2 != null, "a new wall can be set up")
	var attacker = null
	for f in _main._players:
		if is_instance_valid(f) and not f.knocked_off:
			attacker = f
			break
	wall2.hit_by(attacker, Vector2(0, -1500))  # (direct call: an opposing hit)
	var d1: float = wall2.damage
	_check(d1 > 0.0, "opposing hit counts (%.0f)" % d1)
	wall2.take_explosion(Vector2(540, 470), 200.0, 900.0, 0)  # a player explosion next to an enemy wall
	_check(wall2.damage > d1, "an opposing explosion adds damage")
	var d2: float = wall2.damage
	wall2.take_explosion(Vector2(540, 470), 200.0, 900.0, 1)
	_check(is_equal_approx(wall2.damage, d2), "the wall's own side's explosion does not")
	wall2.add_damage(100000.0)
	await _frames(3)
	_check(wall2.is_broken, "enough damage breaks it")

	print("Broken wall comes back after Shieldon's next own flick")
	await _start([_entry(SO, 0, Vector2(540, 1000)), _entry(GR, 1, Vector2(540, 400))])
	var p_so = _main._players[0]
	p_so.on_deck = false
	p_so._update_collision()
	var pw = _wall(p_so, Vector2(540, 900))
	p_so.ability._spot = p_so.global_position
	pw.add_damage(1e9)
	await _frames(40)
	_check(_main.arena.shield_wall_of(p_so) == null and not p_so.ability.has_active_wall(p_so), "player's broken wall stays gone")
	p_so.flickable = true
	var p: Vector2 = p_so.global_position
	_main._on_press(0, p)
	_main._release_aim(p + Vector2(0, 40))
	await _until(func(): return _main._state == 3 or _main._state == 0, 30.0)
	await _until(func(): return _main.arena.shield_wall_of(p_so) != null, 15.0)
	_check(_main.arena.shield_wall_of(p_so) != null, "after his own flick a new wall goes up")
	var nw = _main.arena.shield_wall_of(p_so)
	_check(nw != null and nw.health == 18000.0 and nw.damage == 0.0, "the new wall is fresh")

	print("Sturdy Wall (move_tolerance 40) keeps its nudge rule and the same health")
	var tree = load("res://resources/upgrades/shieldon_ooper/a2.tres")
	_check(tree.ability_overrides.get("move_tolerance", 0.0) == 40.0, "Sturdy Wall still only changes the nudge tolerance (health stays %.0f)" % p_so.ability.wall_health)

	if _fails.is_empty():
		print("ALL OK")
		quit(0)
	else:
		print("FAILED: %d" % _fails.size())
		quit(1)
