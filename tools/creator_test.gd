extends SceneTree
## Mad Creator (glass, size, goes first, back to the spaces): godot --headless -s tools/creator_test.gd --fixed-fps 60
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


func _entry(data, team: int, pos: Vector2, upgrade := Vector2i(-1, 0)) -> Dictionary:
	return {"data": data, "team": team, "pos": pos, "equipment": null, "finish": null, "upgrade": upgrade, "node": null}


## Starts a sandbox combat: `boss` (a BossData) as the lineup, or none, plus the placed figures.
func _start(entries: Array, boss = null, ai_off := true, ascension := 0) -> void:
	if is_instance_valid(_main):
		_main.queue_free()
		await _frames(3)
	var Setup = load("res://scripts/sandbox_setup.gd")
	Setup.begin()
	Setup.lineup_kind = "boss" if boss != null else "none"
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


func _flick(fig: Node, drag := Vector2(0, 400)) -> void:
	var p: Vector2 = fig.global_position
	_main._on_press(0, p)
	_main._release_aim(p + drag)


func _settled() -> bool:
	return _main._state == 0 and _main._all_figures_resting()


func _all() -> void:
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	var boss = load("res://resources/figures/boss_mad_creator.tres")
	var grunt = load("res://resources/figures/grunt.tres")
	print("Data")
	var data = boss.enemies[0]
	_check(absf(data.radius - 70.0) < 0.1 and absf(data.mass - 2.5) < 0.01, "Creator is Duwall-sized (radius 70, mass 2.5)")
	_check(boss.glass_edges and boss.glass_across == 3 and boss.glass_down == 3 and boss.glass_hits == 3, "glass: back and both sides, 3 hits")
	_check(boss.enemy_goes_first, "the Creator goes first")
	var node := MapNode.new()
	node.column = 5
	node.type = MapNode.Type.BOSS
	run.node = node
	run.boss = boss
	run.act = 3
	run.ascension = 0
	run._build_lineup()
	_check(run.glass_hits_needed == 3 and run.enemy_goes_first, "level 0: 3 hits a panel, enemy goes first")
	run.ascension = 11
	run._build_lineup()
	_check(run.glass_hits_needed == 4, "Boss Upgrades: 4 hits a panel")
	run.ascension = 0
	print("Arena")
	await _start([_entry(grunt, 0, Vector2(540, 1500))], boss, true)
	var panels: Array = _main.arena.glass_panels()
	_check(panels.size() == 9, "9 glass panels: back and both sides, bottom open (%d)" % panels.size())
	var box = _main._creator_box
	var cr = box.creator
	_check(box != null and is_instance_valid(cr) and absf(cr.radius - 70.0) < 0.1, "the box holds the Duwall-sized Creator")
	_check(box.creator_on_floor() and not box.is_open(), "it starts on the floor of a shut box")
	var plan = box.plan_move([])
	_check(plan.distance >= box.min_travel and plan.distance <= box.max_travel, "shut box: a random wander")
	print("Open box: back onto a space")
	for w in box.walls:
		w.add_damage(1.0e9)  # break everything
	await _frames(3)
	_check(box.is_open() and box.intact_wall_count() == 0, "the box is broken open")
	var tries := 0
	var landed := 0
	for spot in [Vector2(540, 900), Vector2(300, 800), Vector2(800, 850), Vector2(540, 560)]:
		cr.teleport_to(spot)
		await _frames(3)
		var p = box.plan_move([])
		var speed: float = p.distance * cr.linear_damp + cr.stop_speed
		cr.launch(p.direction * speed * cr.mass)
		await _until(func(): return cr.linear_velocity.length() < 1.0 and _main._all_figures_resting(), 20.0)
		tries += 1
		var tile_ok: bool = box.creator_on_floor()
		print("   from ", spot, " -> ", cr.global_position, " on floor ", tile_ok)
		if tile_ok:
			landed += 1
	_check(landed == tries, "the open-box flick lands on the floor every time (%d/%d)" % [landed, tries])
	# a whole enemy turn from outside the box: it goes back and summons
	cr.teleport_to(Vector2(540, 900))
	await _frames(3)
	var before: int = _main._enemies.size()
	_main._state = 0
	var serial: int = _main._turn_serial
	var over: bool = await _main._creator_turn(serial)
	print("   summoned: ", _main._enemies.size() - before, " over ", over, " on floor ", box.creator_on_floor())
	_check(box.creator_on_floor() and _main._enemies.size() == before + 1, "from outside the box it flicks back onto a space and summons")
	if not _fails.is_empty():
		print("FAILS: ", _fails)
		quit(1)
		return
	print("ALL OK")
	quit(0)
