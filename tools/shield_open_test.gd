extends SceneTree
## Ultimate Shieldon must only ignore hits on INTACT shield segments; the open side and broken segments move him (and his mass
## always returns to normal). godot --headless -s tools/shield_open_test.gd --fixed-fps 60 (exit 1 on failure).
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


func _entry(data, team: int, pos: Vector2) -> Dictionary:
	return {"data": data, "team": team, "pos": pos, "equipment": null, "finish": null, "upgrade": Vector2i(-1, 0), "node": null}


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


func _place(f, pos: Vector2) -> void:
	f.on_deck = false
	f._update_collision()
	f.teleport_to(pos)


func _all() -> void:
	await _frames(3)
	var US = load("res://resources/figures/ultimate_shieldon.tres")
	var grunt = load("res://resources/figures/grunt.tres")
	# 1. A figure resting against the shield side must not keep him heavy: an open-side hit still moves him.
	await _start([_entry(grunt, 0, Vector2(540, 1000)), _entry(grunt, 0, Vector2(300, 1000)), _entry(US, 1, Vector2(540, 600))])
	var boss = _main._enemies[0]
	var rest = _main._players[0]
	var hitter = _main._players[1]
	var base_mass: float = boss.mass
	_place(rest, boss.global_position + Vector2(0, 120))
	await _frames(2)
	boss.ability.raise_shield(boss)
	var shield_dir := Vector2.from_angle(boss.ability.shield_angle())
	_place(rest, boss.global_position + shield_dir * 120.0)
	var open_dir := -shield_dir
	_place(hitter, boss.global_position + open_dir * 260.0)
	await _frames(20)
	_check(is_equal_approx(boss.mass, base_mass), "a resting figure against the shield leaves his mass normal (%.2f vs %.2f)" % [boss.mass, base_mass])
	var before: Vector2 = boss.global_position
	hitter.launch(-open_dir * 2400.0 * hitter.mass)
	await _frames(60)
	_check(boss.global_position.distance_to(before) > 20.0, "open-side hit with a figure resting on the shield side moves him (%.1f px)" % boss.global_position.distance_to(before))
	# 2. A shield hit, then an open-side hit right after it.
	await _start([_entry(grunt, 0, Vector2(540, 1000)), _entry(grunt, 0, Vector2(300, 1000)), _entry(US, 1, Vector2(540, 600))])
	boss = _main._enemies[0]
	var a = _main._players[0]
	var b = _main._players[1]
	base_mass = boss.mass
	_place(a, boss.global_position + Vector2(0, 300))
	await _frames(2)
	boss.ability.raise_shield(boss)
	shield_dir = Vector2.from_angle(boss.ability.shield_angle())
	open_dir = -shield_dir
	_place(a, boss.global_position + shield_dir * 260.0)
	_place(b, boss.global_position + open_dir * 300.0)
	await _frames(2)
	a.launch(-shield_dir * 2400.0 * a.mass)
	for i in 6:
		await _frames(1)
	before = boss.global_position
	b.launch(-open_dir * 2400.0 * b.mass)
	await _frames(60)
	_check(boss.global_position.distance_to(before) > 20.0, "open-side hit right after a shield hit moves him (%.1f px)" % boss.global_position.distance_to(before))
	await _frames(120)
	_check(is_equal_approx(boss.mass, base_mass), "mass is back to normal afterwards (%.2f vs %.2f)" % [boss.mass, base_mass])
	# 3. A broken segment: hits from that side move him and the mass is normal.
	await _start([_entry(grunt, 0, Vector2(540, 1000)), _entry(grunt, 0, Vector2(300, 1000)), _entry(US, 1, Vector2(540, 600))])
	boss = _main._enemies[0]
	a = _main._players[0]
	b = _main._players[1]
	base_mass = boss.mass
	_place(a, boss.global_position + Vector2(0, 300))
	await _frames(2)
	boss.ability.raise_shield(boss)
	shield_dir = Vector2.from_angle(boss.ability.shield_angle())
	var seg: int = boss.ability.segment_at(shield_dir.angle())
	_place(a, boss.global_position + shield_dir * 260.0)
	await _frames(2)
	a.launch(-shield_dir * 2400.0 * a.mass)
	for i in 4:
		await _frames(1)
	boss.ability._break_segment(boss, seg)  # it breaks right while the hitter touches
	await _frames(1)
	_check(is_equal_approx(boss.mass, base_mass), "mass is normal the moment the touched segment breaks")
	await _frames(90)
	_check(boss.ability.is_segment_broken(seg), "segment is broken")
	_check(is_equal_approx(boss.mass, base_mass), "mass normal after the break")
	_place(b, boss.global_position + shield_dir * 260.0)
	await _frames(2)
	before = boss.global_position
	b.launch(-shield_dir * 2400.0 * b.mass)
	await _frames(60)
	_check(not is_instance_valid(boss) or boss.knocked_off or boss.global_position.distance_to(before) > 20.0, "a hit on the broken segment moves him")
	print("RESULT: ", "PASS" if _fails.is_empty() else "FAIL " + str(_fails))
	quit(0 if _fails.is_empty() else 1)
