extends SceneTree
## Ultimate Shieldon: shield hits move him not at all: godot --headless -s tools/shield_nokb_test.gd (exit 1 on failure).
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



func _all() -> void:
	await _frames(3)
	var US = load("res://resources/figures/ultimate_shieldon.tres")
	var Fig = load("res://scripts/figure.gd")
	for kind in ["duwall", "bumper", "pusher", "powerhouse"]:
		var data = load("res://resources/figures/%s.tres" % kind)
		await _start([_entry(data, 0, Vector2(540, 1000)), _entry(US, 1, Vector2(540, 700))])
		var boss = _main._enemies[0]
		var hitter = _main._players[0]
		boss.ability.raise_shield(boss)
		var start: Vector2 = boss.global_position
		hitter.on_deck = false
		hitter._update_collision()
		hitter.teleport_to(start + Vector2(0, 260))
		await _frames(2)
		hitter.launch(Vector2.UP * 2400.0 * 1.6 * hitter.mass)  # a full-power flick, harder than the base
		var moved := 0.0
		var rebounded := false
		for i in 80:
			await _frames(1)
			moved = maxf(moved, boss.global_position.distance_to(start))
			if is_instance_valid(hitter) and hitter.linear_velocity.y > 100.0:
				rebounded = true
		print("    %s: shieldon moved at most %.2f px, hitter rebounded: %s" % [kind, moved, rebounded])
		_check(moved < 1.0, "%s into the shield: no knockback at all (%.2f px)" % [kind, moved])
		_check(rebounded or not is_instance_valid(hitter), "%s bounced off the shield" % kind)
		_check(boss.ability.segment_fraction(1) > 0.0, "%s still damaged the segment" % kind)
	# a strong explosion in front of the shield
	await _start([_entry(load("res://resources/figures/grunt.tres"), 0, Vector2(540, 1000)), _entry(US, 1, Vector2(540, 700))])
	var b = _main._enemies[0]
	b.ability.raise_shield(b)
	var p0: Vector2 = b.global_position
	_main._players[0].global_position = Vector2(100, 1000)
	Fig.blast(_main.get_tree(), p0 + Vector2(0, 170), 300.0, 6000.0, _main._enemies[0], null, 0)
	await _frames(60)
	_check(b.global_position.distance_to(p0) < 1.0, "a big explosion on the shield side does not move him either (%.2f)" % b.global_position.distance_to(p0))
	# the open side still moves him
	b.ability._drop(b)
	b.ability.raise_shield(b)
	var open_dir := -Vector2.from_angle(b.ability.shield_angle())
	var grunt = _main._players[0]
	grunt.on_deck = false
	grunt._update_collision()
	grunt.teleport_to(b.global_position + open_dir * 260.0)
	await _frames(2)
	var before: Vector2 = b.global_position
	grunt.launch(-open_dir * 2400.0 * grunt.mass)
	await _frames(60)
	_check(b.global_position.distance_to(before) > 20.0, "a hit on the open side still moves him (%.1f px)" % b.global_position.distance_to(before))
	if _fails.is_empty():
		print("ALL OK")
		quit(0)
	else:
		print("FAILED: ", _fails)
		quit(1)
