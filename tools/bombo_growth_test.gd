extends SceneTree
## Bombo's Growing Explosion (Shrapnel tier 3): every explosion makes the next one's force +10% AND radius +5%, compounding, no cap.
## godot --headless --fixed-fps 60 -s tools/bombo_growth_test.gd (exit 1 on failure)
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


func _all() -> void:
	await _frames(3)
	var bombo = load("res://resources/figures/bombo.tres")
	var Setup = load("res://scripts/sandbox_setup.gd")
	Setup.begin()
	Setup.lineup_kind = "none"
	Setup.arena = root.get_node("RunManager").config.boss_arena
	Setup.ai_off = true
	Setup.entries.append({"data": bombo, "team": 0, "pos": Vector2(540, 1200), "equipment": null, "finish": null, "upgrade": Vector2i(1, 3), "node": null})
	Setup.prepare()
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	current_scene = _main
	await _frames(8)
	var b = _main._players[0]
	var a = b.ability
	var base_r: float = a.explosion_radius
	var base_f: float = a.explosion_force
	_check(is_equal_approx(a.growth_per_explosion, 0.1) and is_equal_approx(a.radius_growth_per_explosion, 0.05), "tier 3 sets force +10% and radius +5%")
	var first: Dictionary = a.get_ai_blast(b)
	_check(is_equal_approx(first.radius, base_r) and is_equal_approx(first.force, base_f), "the first blast is the base size")
	for i in 20:
		a.detonate(b)
	var later: Dictionary = a.get_ai_blast(b)
	_check(absf(later.radius - base_r * pow(1.05, 20)) < 0.01, "after 20 blasts the radius is x1.05^20 = %.1f (got %.1f): compounding, no cap" % [base_r * pow(1.05, 20), later.radius])
	_check(absf(later.force - base_f * pow(1.1, 20)) < 0.1, "force is x1.1^20 (got %.0f)" % later.force)
	if _fails.is_empty():
		print("ALL OK")
		quit(0)
	else:
		print("FAILED: %d" % _fails.size())
		quit(1)
