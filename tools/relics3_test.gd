extends SceneTree
## Lucky Dip, Safe Landing, Coupon Book, Crossroads, the Mad Creator's instant win and the enemy Speedo's extra flicks.
## godot --headless -s tools/relics3_test.gd --fixed-fps 60 (exit 1 on failure; also look for "SCRIPT ERROR").
var _fails: Array[String] = []
var _main: Node


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails.append(what)


func _until(cond: Callable, seconds := 40.0) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call():
			return true
		await create_timer(0.1).timeout
		t += 0.1
	return cond.call()


func _relic(file: String):
	return load("res://resources/relics/%s.tres" % file)


func _start_combat(boss = null) -> void:
	if is_instance_valid(_main):
		_main.queue_free()
		await process_frame
		await process_frame
	var run = root.get_node("RunManager")
	run.act = 1
	var node := MapNode.new()
	node.column = 5
	node.type = MapNode.Type.BOSS if boss != null else MapNode.Type.COMBAT
	run.node = node
	if boss != null:
		run.boss = boss
	run._build_lineup()
	_main = load("res://scenes/main.tscn").instantiate()
	_main.enemy_think_time = 0.02
	root.add_child(_main)
	current_scene = _main
	for i in 5:
		await process_frame
	await _until(func(): return _main._state == 0)


func _all() -> void:
	await create_timer(0.5).timeout
	Engine.time_scale = 4.0
	var run = root.get_node("RunManager")
	var cfg = run.config
	for file in ["lucky_dip", "safe_landing", "coupon_book", "crossroads"]:
		_check(cfg.relic_pool.has(_relic(file)), "%s is in the relic pool" % file)
	_check(_relic("lucky_dip").rarity == 1 and _relic("safe_landing").rarity == 0 and _relic("coupon_book").rarity == 0 and _relic("crossroads").rarity == 3,
			"rarities: Lucky Dip Uncommon, Safe Landing Common, Coupon Book Common, Crossroads Boss")

	print("Coupon Book")
	var shop_id := -1
	var before := -1
	for level in [0, cfg.ascension.level_economy]:
		run.start_new_run(0)
		run.ascension = level
		shop_id = -1
		for n in run.map.nodes:
			for next_id in n.next:
				if run.map.nodes[next_id].type == MapNode.Type.SHOP:
					before = n.id
					shop_id = next_id
		_check(shop_id >= 0, "the map has a shop")
		run.current_node = before
		run.enter_node(shop_id)
		var plain: Array = run.shop_offers.map(func(o): return o.price)
		seed(hash([run.run_seed, run.act, shop_id]))
		var raw := ShopConfig.make_offers_for(cfg.shop, cfg.registry).map(func(o): return float(o.price))
		run.add_relic(_relic("coupon_book"))
		run.current_node = before
		run.enter_node(shop_id)
		var mult: float = cfg.ascension.shop_price_multiplier if level > 0 else 1.0
		var ok: bool = plain.size() == raw.size() and plain.size() > 0
		for i in plain.size():
			ok = ok and run.shop_offers[i].price == ceili(raw[i] * mult * 0.8) and plain[i] == ceili(raw[i] * mult)
		_check(ok, "level %d: every price is ceil(base x markup x 0.8) (e.g. %s -> %s)" % [level, str(plain[0]), str(run.shop_offers[0].price)])

	print("Crossroads")
	run.start_new_run(0)
	var pusher = load("res://resources/figures/pusher.tres")
	run.deck[0] = pusher
	run.deck_upgrade[0] = run.NO_UPGRADE
	_check(run.take_upgrade(0, 0) and run.take_upgrade(0, 0), "tiers 1 and 2 of path A")
	var locked := true
	for box in run.upgrade_boxes(pusher, run.deck_upgrade[0]):
		if box.path == 1 and box.state != "locked":
			locked = false
	_check(locked and not run.take_upgrade(0, 1), "without Crossroads path B is locked")
	run.add_relic(_relic("crossroads"))
	var open_b := false
	var open_a := false
	for box in run.upgrade_boxes(pusher, run.deck_upgrade[0]):
		if box.path == 1 and box.tier == 1 and box.state == "available":
			open_b = true
		if box.path == 0 and box.tier == 3 and box.state == "available":
			open_a = true
	_check(open_a and open_b, "with Crossroads A tier 3 and B tier 1 are both available")
	_check(run.take_upgrade(0, 1) and run.take_upgrade(0, 1) and run.take_upgrade(0, 1) and run.take_upgrade(0, 0), "B tiers 1-3 and A tier 3")
	_check(run.owned_upgrades(pusher, run.deck_upgrade[0]).size() == 6 and run.state_total(run.deck_upgrade[0]) == 6, "6 upgrades owned")
	_check(not run.can_upgrade(0), "nothing left to take")
	_check(run.upgrade_summary(0).contains("+"), "summary shows both paths: %s" % run.upgrade_summary(0))
	var state: Vector2i = run.deck_upgrade[0]
	_check(state.x == 0 and (state.y & 3) == 3 and (state.y >> 2) == 3, "state encodes both tiers %s" % str(state))

	print("Lucky Dip")
	run.start_new_run(0)
	run.add_relic(_relic("lucky_dip"))
	var temp: Dictionary = run.roll_temporary_equipment()
	_check(temp.size() == 1 and run.deck_equipment.all(func(e): return e == null), "one figure gets an item, the deck stays unequipped")
	var item = run.config.equipment_pool[0]
	for i in run.deck.size():
		run.deck_equipment[i] = item
	_check(run.roll_temporary_equipment().is_empty(), "nothing happens when every figure has equipment")
	for i in run.deck.size():
		run.deck_equipment[i] = null
	await _start_combat()
	var equipped := 0
	for p in _main._players:
		if p.equipment != null:
			equipped += 1
	_check(equipped == 1 and run.deck_equipment.all(func(e): return e == null), "in combat exactly one figure wears an item; the deck has none afterwards")

	print("Safe Landing")
	run.start_new_run(0)
	run.add_relic(_relic("safe_landing"))
	await _start_combat()
	var a = _main._players[0]
	var b = _main._players[1]
	_check(is_equal_approx(run.relic_knockback_taken(a, null), 1.0), "before any flick nobody is protected")
	var p: Vector2 = a.global_position
	_main._on_press(0, p)
	_main._update_aim(p + Vector2(0, 40))
	_main._release_aim(p + Vector2(0, 40))
	_check(_main.turn_first_flicker == a, "the first flicked figure is remembered")
	_check(is_equal_approx(run.relic_knockback_taken(a, null), 0.5) and is_equal_approx(run.relic_knockback_taken(b, null), 1.0), "it takes half knockback, the others normal")
	await _until(func(): return _main._enemy_turns_taken >= 1)
	_check(is_equal_approx(run.relic_knockback_taken(a, null), 0.5), "still protected during the enemy's turn")
	await _until(func(): return _main._state == 0)
	_check(_main.turn_first_flicker == null and is_equal_approx(run.relic_knockback_taken(a, null), 1.0), "cleared when the next player turn starts")

	print("Mad Creator: instant win")
	run.start_new_run(0)
	var mc = load("res://resources/figures/boss_mad_creator.tres")
	await _start_combat(mc)
	var creator = _main._creator_box.creator
	var hit: Vector2 = _main._players[0].global_position
	_main._on_press(0, hit)
	_main._update_aim(hit + Vector2(0, 30))
	_main._release_aim(hit + Vector2(0, 30))  # a flick is in progress: the board is "not settled"
	await create_timer(0.2).timeout
	_check(_main._state != 4, "not over yet")
	creator.global_position = _main.board.board_rect.position + Vector2(450, -400)  # knocked off the back edge
	await _until(func(): return _main._state == 4, 2.0)
	_check(_main._state == 4, "the fight ended right away (state %d)" % _main._state)
	var left := 0
	for e in _main._enemies:
		if is_instance_valid(e) and not e.knocked_off:
			left += 1
	_check(left == 0, "every summon was removed at once")

	print("Enemy Speedo takes both flicks")
	for flicks in [2, 3]:
		run.start_new_run(0)
		run.deck.resize(2)
		run.deck_equipment.resize(2)
		run.deck_finish.resize(2)
		run.deck_upgrade.resize(2)
		run.deck_locked.resize(2)
		run.deck_bruised.resize(2)
		await _start_combat()
		var speedo = _main._spawn_figure(1, load("res://resources/figures/speedo.tres"), _main.board.board_rect.position + Vector2(450, 300))
		speedo.ability.flicks_per_turn = flicks
		for e in _main._enemies:
			e.queue_free()
		_main._enemies.clear()
		_main._enemies.append(speedo)
		var count := [0]
		speedo.flicked.connect(func(_f, _i): count[0] += 1)
		_main._to_enemy_turn()
		await _until(func(): return _main._state == 0 and _main._enemy_turns_taken >= 1, 60.0)
		_check(count[0] == flicks, "Speedo with %d flicks per turn flicked %d times" % [flicks, count[0]])
	Engine.time_scale = 1.0
	print("\nFAILED: %s" % [_fails] if not _fails.is_empty() else "\nAll new-relic checks passed")
	quit(1 if not _fails.is_empty() else 0)
