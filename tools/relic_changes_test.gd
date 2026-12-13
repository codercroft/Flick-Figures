extends SceneTree
## New relics (Scapegoat, Two Handed, Big Bag, Big Backed, Battle Hardened, High Status, Pool Party, Smoke Screen) and the
## Safe Landing / Clean Sheet / Starter Walls changes. godot --headless -s tools/relic_changes_test.gd --fixed-fps 60
var _fails: Array[String] = []
var _main: Node


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails.append(what)


func _relic(file: String):
	return load("res://resources/relics/%s.tres" % file)


func _start_combat() -> void:
	if is_instance_valid(_main):
		_main.queue_free()
		await process_frame
		await process_frame
	var run = root.get_node("RunManager")
	run.act = 1
	var node := MapNode.new()
	node.column = 5
	node.type = MapNode.Type.COMBAT
	run.node = node
	run._build_lineup()
	_main = load("res://scenes/main.tscn").instantiate()
	_main.enemy_think_time = 0.02
	root.add_child(_main)
	current_scene = _main
	for i in 12:
		await process_frame


func _all() -> void:
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	run.start_new_run(0)
	var cfg = run.config
	_check(cfg.relic_pool.has(_relic("scapegoat")) and cfg.relic_pool.has(_relic("high_status")), "new relics are in the pool")
	_check(_relic("starter_walls").rarity == 1, "Starter Walls is Uncommon")
	# Big Bag
	var slots: int = run.power_slot_count()
	run.add_relic(_relic("big_bag"))
	_check(run.power_slot_count() == slots + 1 and run.powers.size() == slots + 1, "Big Bag adds a power slot")
	# Two Handed
	var a = cfg.equipment_pool[0]
	var b = cfg.equipment_pool[1]
	run.add_equipment(a)
	run.add_equipment(b)
	run.equip(a, 0)
	run.equip(b, 0)
	_check(run.deck_equipment2[0] == null and run.deck_equipment[0] == b and run.equipment_inventory.has(a), "one hand: second item replaces the first")
	run.add_relic(_relic("two_handed"))
	run.equip(a, 0)
	_check(run.deck_equipment[0] == b and run.deck_equipment2[0] == a, "two hands hold two items")
	_check(run.slot_equipment(0) != null, "merged item exists")
	run.remove_relic(_relic("two_handed"))
	run.enforce_equipment_slots()
	_check(run.deck_equipment2[0] == null and run.equipment_inventory.has(a), "removing Two Handed stores the extra item")
	# Battle Hardened
	run.add_relic(_relic("battle_hardened"))
	run.notify_combat_won({"figures_lost": 0})
	run.notify_combat_won({"figures_lost": 0})
	_check(is_equal_approx(run.hardened_bonus(0), 0.04), "Battle Hardened stacks +2% per win")
	run.replace_figure(0, cfg.starting_figure)
	_check(run.hardened_bonus(0) == 0.0, "replacement starts at +0%")
	# Clean Sheet / High Status offers
	run.add_relic(_relic("clean_sheet"))
	run.notify_combat_won({"figures_lost": 0})
	var normal: int = cfg.rewards.figure_choices(run.act)
	var offers: Array = run.offer_rewards(false)
	_check(offers.size() == normal + 1 and offers.back().rarity == 2, "Clean Sheet: one extra Rare choice (%d)" % offers.size())
	_check(run.offer_rewards(false).size() == normal, "Clean Sheet flag is used up")
	# Combat: Scapegoat + Big Backed + Smoke Screen
	run.add_relic(_relic("scapegoat"))
	run.add_relic(_relic("big_backed"))
	run.add_relic(_relic("smoke_screen"))
	await _start_combat()
	_check(_main._decoys.size() == 1 and not _main._players.has(_main._decoys[0]), "decoy spawned outside the roster")
	var base = run.deck[0].mass
	_check(absf(_main._players[0].mass - base * 1.1) < 0.01, "Big Backed +10%% mass (%.2f)" % _main._players[0].mass)
	_check(run.relic_enemy_aim_error(_main) == 15.0, "Smoke Screen adds 15 degrees on turn 1")
	# Pool Party
	run.add_relic(_relic("pool_party"))
	var enemy = _main._enemies[0]
	var before: float = enemy.zone_knockback_multiplier()
	enemy.douse(2, 1.5)
	_check(absf(enemy.zone_knockback_multiplier() - 1.5 * 1.2) < 0.01, "Pool Party: Doused enemies +20%% (%.2f vs %.2f)" % [enemy.zone_knockback_multiplier(), before])
	print("RESULT: ", "PASS" if _fails.is_empty() else "FAIL " + str(_fails))
	quit(0 if _fails.is_empty() else 1)
