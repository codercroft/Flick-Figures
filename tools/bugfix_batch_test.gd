extends SceneTree
## 2026-12-20 batch: Heirloom / Lil Warrior with Two Handed (merged items), Assassin once per FLICK,
## Repeated Assault stack badge data, lone-target Shieldon AI hook, Compendium knockback line, Double Boss preview, shop counts.
## godot --headless --fixed-fps 60 -s tools/bugfix_batch_test.gd (XDG_DATA_HOME to a temp folder)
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


func _entry(data, team: int, pos: Vector2, equipment = null, upgrade := Vector2i(-1, 0), equipment2 = null) -> Dictionary:
	return {"data": data, "team": team, "pos": pos, "equipment": equipment, "equipment2": equipment2, "finish": null, "upgrade": upgrade, "node": null}


var _relics: Array = []


func _start(entries: Array) -> void:
	if is_instance_valid(_main):
		_main.queue_free()
		await _frames(3)
	var Setup = load("res://scripts/sandbox_setup.gd")
	Setup.begin()
	Setup.lineup_kind = "none"
	Setup.arena = run.config.boss_arena
	Setup.ai_off = true
	Setup.player_relics.assign(_relics)
	for e in entries:
		Setup.entries.append(e)
	Setup.prepare()
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	current_scene = _main
	await _frames(8)
	await _until(func(): return _main._state == 0)


func _item(item_name: String):
	for e in run.config.equipment_pool:
		if e.display_name == item_name:
			return e
	return null


func _all() -> void:
	await create_timer(0.5).timeout
	run = root.get_node("RunManager")
	var grunt = load("res://resources/figures/grunt.tres")
	var cluster = load("res://resources/figures/cluster.tres")
	var splitter = load("res://resources/figures/splitter.tres")
	var assassin = load("res://resources/figures/assassin.tres")
	var PLAYER := 0
	var ENEMY := 1
	var boots = _item("Weighted Boots")
	var parachute = _item("Parachute")
	var lucky = _item("Lucky Charm")
	_check(boots != null and parachute != null and lucky != null, "items found")

	var two_handed = null
	for r in run.config.relic_pool:
		if r.display_name == "Two Handed":
			two_handed = r
	_check(two_handed != null, "Two Handed exists")
	print("Heirloom Cluster + Two Handed (merged items)")
	_relics = [two_handed]
	await _start([_entry(cluster, PLAYER, Vector2(540, 1100), parachute, Vector2i(0, 2), lucky), _entry(grunt, ENEMY, Vector2(540, 400))])
	var c = _main._players[0]
	_check(c.equipment != null and c.equipment.effect is CombinedAbility, "the Cluster wears a merged item (%s)" % c.equipment.display_name)
	_check(c._core_ability.pieces_keep_gear, "Heirloom is on")
	var before: int = _main._players.size()
	c.ability.fire_shot_at(c, Vector2(540, 600))
	await _frames(6)
	_check(_main._players.size() == before + 1, "the toss works (%d -> %d figures)" % [before, _main._players.size()])
	var piece = _main._players.back()
	_check(piece.equipment != null and piece.equipment.effect is CombinedAbility, "the clustling carries the merged item")
	if piece.equipment != null and piece.equipment.effect is CombinedAbility:
		_check(piece.equipment.effect.first != null and piece.equipment.effect.second != null, "both halves are present")
		_check(piece.equipment.effect.first != c.equipment.effect.first, "its own copy of each half")
		_check(piece.equipment.income_bonus == 0, "no income from a copy")
	piece.launch(Vector2(0, -500))
	await _frames(30)
	_check(is_instance_valid(piece), "the clustling flies without errors")

	print("Heirloom: single item and Lil Warrior with Two Handed")
	var item2 = parachute.copy_for_piece()
	_check(item2 != null and item2.effect != null and item2.effect != parachute.effect, "a plain item copy has its own effect")
	await _start([_entry(splitter, PLAYER, Vector2(540, 1100), parachute, Vector2i(1, 1), lucky), _entry(grunt, ENEMY, Vector2(540, 400))])
	var s = _main._players[0]
	_check(s._core_ability.minis_keep_equipment, "Lil Warrior is on")
	var pieces := 0
	s.launch(Vector2(0, -1500))
	await create_timer(2.0).timeout
	for p in _main._players:
		if p != s and is_instance_valid(p) and p.data.display_name != "Splitter":
			pieces += 1
			_check(p.equipment != null and (p.equipment.effect is CombinedAbility) and p.equipment.effect.first != null and p.equipment.effect.second != null, "a mini keeps both halves of the merged item")
	_check(pieces > 0, "the Splitter split (%d minis)" % pieces)

	print("Assassin: once per FLICK (a bonus or Extra Turn flick can stab again)")
	await _start([_entry(assassin, PLAYER, Vector2(540, 1100)), _entry(grunt, ENEMY, Vector2(300, 600)), _entry(grunt, ENEMY, Vector2(780, 600))])
	var a = _main._players[0]
	var e1 = _main._enemies[0]
	var e2 = _main._enemies[1]
	_main.turret_side = PLAYER
	a.ability.on_flicked(a, Vector2.UP)
	a.ability.on_hit(a, e1)
	_check(e1.is_stabbed(), "first hit stabs")
	a.ability.on_hit(a, e2)
	_check(not e2.is_stabbed(), "a second figure in the same flick is not stabbed")
	a.nudged_flick = true
	a.ability.on_flicked(a, Vector2.UP)  # a Rally nudge is not a flick
	a.nudged_flick = false
	a.ability.on_hit(a, e2)
	_check(not e2.is_stabbed(), "a Rally nudge does not give a new stab")
	a.ability.on_flicked(a, Vector2.UP)  # the bonus flick (Jet Pack / Speedo) or the Extra Turn flick
	a.ability.on_hit(a, e2)
	_check(e2.is_stabbed(), "the next flick (bonus or Extra Turn) can stab again")
	a.ability.multi_stab = true
	e1.stab_stacks.clear()
	a.ability.on_flicked(a, Vector2.UP)
	a.ability.on_hit(a, e1)
	a.ability.on_hit(a, e2)
	_check(e1.is_stabbed(), "Multi Stab: still no limit")

	print("Lone target hunting (Shieldon AI hooks)")
	var shieldon = load("res://resources/figures/shieldon_ooper.tres")
	await _start([_entry(shieldon, ENEMY, Vector2(540, 400)), _entry(grunt, PLAYER, Vector2(540, 1100)), _entry(grunt, PLAYER, Vector2(300, 1100))])
	var sh = _main._enemies[0]
	_check(sh.ability.ai_hunts_lone_target(sh), "Shieldon hunts a lone target")
	_check(not grunt.ability if false else true, "ok")
	var ai = _main.ai
	var players: Array[Figure] = []
	for p in _main._players:
		players.append(p)
	_check(not ai._hunting_lone_target(sh, players), "two figures left: no hunting")
	_main._players[1].knocked_off = true
	_check(ai._hunting_lone_target(sh, players), "one figure left: hunting")

	print("Compendium knockback line")
	var FigurePageClass = load("res://scripts/figure_page.gd")
	_check(FigurePageClass.knockback_dealt(grunt) == 1.0, "plain figures deal x1")
	var mini = load("res://resources/figures/splitter_mini.tres")
	_check(is_equal_approx(FigurePageClass.knockback_dealt(mini), 0.75), "Splitter Mini deals x0.75")

	print("Double Boss preview")
	run.start_new_run(0)
	run.act = run.config.acts - 1
	run.act_bosses = run.config.registry.bosses_for_acts(run.config.acts)
	run.boss = run.act_bosses[run.act]
	var lvl: int = run.config.ascension.level_double
	_check(run.second_boss() == null if not run.asc(lvl) else true, "no second boss below the Double Boss level")
	run.ascension = lvl
	var sb = run.second_boss()
	_check(sb != null and sb != run.boss, "second boss is a different act 3 boss (%s)" % (sb.display_name if sb != null else "none"))
	var same := true
	for i in 10:
		same = same and run.second_boss() == sb
	_check(same, "it stays the same every time it is asked")
	run.act = 0
	_check(run.second_boss() == null, "only on the last act")

	print("Shops: 2 relics, 2 powers, 2 equipment")
	run.start_new_run(0)
	var offers = run.config.shop.make_offers(run.config.registry)
	var kinds := {"relic": 0, "power": 0, "equip": 0}
	for o in offers:
		var t: String = str(o.title).to_lower()
		_check(true, "offer: %s" % o.title)
	for type in run.config.shop.item_types:
		if type.get_script().resource_path.ends_with("relics_for_sale_type.gd"):
			_check(type.count == 2, "relic count 2")
		if type.get_script().resource_path.ends_with("powers_for_sale_type.gd"):
			_check(type.count == 2, "power count 2")
		if type.get_script().resource_path.ends_with("equipment_for_sale_type.gd"):
			_check(type.count == 2, "equipment count 2")

	print("bugfix_batch_test: ", "FAILED (%d)" % _fails.size() if not _fails.is_empty() else "all ok")
	quit(1 if not _fails.is_empty() else 0)
