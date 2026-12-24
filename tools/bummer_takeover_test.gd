extends SceneTree
## A taken-over (bummed) figure never aims at or hits the Bummer; with no good shot it flicks itself off the nearest edge.
## godot --headless --fixed-fps 60 -s tools/bummer_takeover_test.gd   (exit 1 on failure)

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


## Where the flick would first hit (a Figure or null), by the AI's own shape cast.
func _first_collider(fig, impulse: Vector2):
	var shape := CircleShape2D.new()
	shape.radius = fig.radius
	var speed: float = impulse.length() / fig.mass
	var hit: Dictionary = _main.ai._shot_path(fig, shape, impulse.normalized(), speed)
	return hit.get("collider")


func _all() -> void:
	await create_timer(0.5).timeout
	var grunt = load("res://resources/figures/grunt.tres")
	var bummer = load("res://resources/figures/bummer.tres")
	# Enemy Grunt (team 1) inside a PLAYER Bummer's aura, an ally right behind the Bummer: the straight shot at the ally
	# goes through the Bummer.
	await _start([_entry(bummer, 0, Vector2(540, 800)), _entry(grunt, 1, Vector2(540, 600)), _entry(grunt, 1, Vector2(540, 1000))])
	var bum = _main._players[0]
	var foe: Node = _main._enemies[0]
	var ally: Node = _main._enemies[1]
	foe.teleport_to(Vector2(540, 600))
	ally.teleport_to(Vector2(540, 1000))
	bum.teleport_to(Vector2(540, 800))
	await _frames(4)
	_check(not foe.bummer_effect().is_empty(), "the enemy figure is inside the Bummer's aura")
	var table: Rect2 = _main.board.get_table_rect()
	var bad := 0
	var empty := 0
	for i in 40:
		var shot: Dictionary = _main.ai.choose_takeover(foe, [ally] as Array[Figure], table, _main.max_flick_force)
		if shot.is_empty() or not shot.has("impulse"):
			empty += 1
			continue
		if _first_collider(foe, shot.impulse) == bum:
			bad += 1
	_check(empty == 0, "it always finds a shot (%d empty)" % empty)
	_check(bad == 0, "40 takeover shots, none aims at or hits the Bummer (%d did)" % bad)

	# Boxed against the left edge with the Bummer in the way of the only ally: it flicks itself off the table.
	var left: float = table.position.x
	foe.teleport_to(Vector2(left + 110.0, 700))
	bum.teleport_to(Vector2(left + 280.0, 700))
	ally.teleport_to(Vector2(left + 520.0, 700))
	await _frames(4)
	bad = 0
	var off := 0
	for i in 30:
		var shot2: Dictionary = _main.ai.choose_takeover(foe, [ally] as Array[Figure], table, _main.max_flick_force)
		if shot2.is_empty():
			continue
		if _first_collider(foe, shot2.impulse) == bum:
			bad += 1
		var dir: Vector2 = shot2.impulse.normalized()
		var speed: float = shot2.impulse.length() / foe.mass
		var travel: float = _main.ai._travel_distance(foe, speed)
		if i < 4:
			print("    dir %s travel %.0f gap %.0f edge_exit %s score %s" % [dir, travel, foe.global_position.x - left, shot2.has("edge_exit"), str(shot2.get("score"))])
		if not table.has_point(foe.global_position + dir * travel):
			off += 1
	_check(bad == 0, "boxed in: never hits the Bummer (%d did)" % bad)
	_check(off >= 25, "boxed in: it flicks itself off the table (%d / 30)" % off)

	# The edge-exit helper itself: straight off the nearest edge, skipping an edge the Bummer blocks.
	var shape := CircleShape2D.new()
	shape.radius = foe.radius
	var exit: Dictionary = _main.ai._edge_exit_shot(foe, shape, table, 5000.0)
	_check(exit.has("impulse") and exit.impulse.x < 0.0 and absf(exit.impulse.y) < 1.0, "_edge_exit_shot goes left, the nearest edge")
	foe.teleport_to(Vector2(left + 110.0, 700))
	bum.teleport_to(Vector2(left + 40.0, 700))  # the Bummer sits between it and the left edge
	await _frames(4)
	exit = _main.ai._edge_exit_shot(foe, shape, table, 5000.0)
	_check(exit.is_empty() or _first_collider(foe, exit.impulse) != bum, "an edge the Bummer blocks is skipped")

	print("\n%s" % ("ALL OK" if _fails.is_empty() else "FAILED: %s" % ", ".join(_fails)))
	quit(1 if not _fails.is_empty() else 0)
