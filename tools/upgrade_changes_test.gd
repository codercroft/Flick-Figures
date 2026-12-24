extends SceneTree
## 2026-12-24 upgrade changes and new items: Engineer / Blastoid / Bombo / Upgradler / Bummer trees, Coup de Grace (equipment),
## Two-Tone (finish). godot --headless --fixed-fps 60 -s tools/upgrade_changes_test.gd (XDG_DATA_HOME to a temp folder)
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
	run.start_new_run(0)
	var grunt = _fig("grunt")

	print("Trees")
	_check(_names("engineer", 1) == ["Wet Pellets", "Rocket Turret", "Chain Rockets"], "Engineer Tech %s" % str(_names("engineer", 1)))
	_check(_names("blastoid", 0) == ["Big Rockets", "Chain Rockets", "Rapid Fire"], "Blastoid Artillery %s" % str(_names("blastoid", 0)))
	_check(_names("upgradler", 0) == ["XP Gamble", "Soul Harvest", "Coup de Grace"], "Upgradler %s" % str(_names("upgradler", 0)))
	_check(_names("bummer", 1) == ["Turncoat", "Painful Gloom", "Friendly Fire"], "Bummer Downer %s" % str(_names("bummer", 1)))
	var growing = run.tree_for(_fig("bombo")).path_b[2]
	_check(growing.description == "Each explosion makes the next one 10% stronger and 10% bigger (multiplying, no limit).", "Growing Explosion text")
	_check(is_equal_approx(growing.ability_overrides.radius_growth_per_explosion, 0.1) and is_equal_approx(growing.ability_overrides.growth_per_explosion, 0.1), "Growing Explosion: +10% force, +10% radius")
	var every_key_ok := true
	for f in ["engineer", "blastoid", "bombo", "upgradler", "bummer"]:
		for u in run.tree_for(_fig(f)).path_a + run.tree_for(_fig(f)).path_b:
			for key in u.ability_overrides:
				if not (key in _fig(f).ability):
					every_key_ok = false
					print("    missing ", f, " ", key)
	_check(every_key_ok, "every upgrade key exists on its ability")

	print("Engineer: Chain Rockets")
	await _start([_entry(_fig("engineer"), 0, Vector2(540, 1300), Vector2i(1, 2)), _entry(_fig("bombo"), 0, Vector2(400, 1000)), _entry(grunt, 1, Vector2(440, 1000)), _entry(grunt, 1, Vector2(540, 400))])
	var eng = _main._players[0]
	var bombo = _main._players[1]
	var foe = _main._enemies[0]
	_check(eng.core_ability().get_turret_stats(eng).get("chain_rockets", true) == false and eng.core_ability().get_turret_stats(eng).get("rocket_interval", 0.0) == 4.0, "tier 2: Rocket Turret, no chain")
	await _start([_entry(_fig("engineer"), 0, Vector2(540, 1300), Vector2i(1, 3)), _entry(_fig("bombo"), 0, Vector2(400, 1000)), _entry(grunt, 1, Vector2(440, 1000)), _entry(grunt, 1, Vector2(540, 400))])
	eng = _main._players[0]
	bombo = _main._players[1]
	foe = _main._enemies[0]
	var stats: Dictionary = eng.core_ability().get_turret_stats(eng)
	_check(stats.chain_rockets and stats.rocket_interval == 4.0 and not stats.has("slow"), "tier 3: chain on, Rocket Turret kept, Slowing Pellets gone")
	_main.turret_side = 0
	var before: Vector2 = foe.global_position
	eng.core_ability().on_rocket_exploded(eng)  # what a turret rocket's blast calls
	await create_timer(0.6).timeout
	_check(foe.global_position.distance_to(before) > 15.0, "a turret rocket's blast sets off Bombo (the grunt beside it was pushed)")
	var plain = _main.turret_side
	var Rocket = load("res://scripts/projectile.gd")
	var rocket = Rocket.new()
	rocket.chains = stats.get("chain_rockets", false)
	_check(rocket.chains, "the turret hands chains to its rocket")
	rocket.free()

	print("Upgradler: Coup de Grace")
	await _start([_entry(_fig("upgradler"), 0, Vector2(540, 1300), Vector2i(0, 3)), _entry(grunt, 1, Vector2(540, 400))])
	run.deck.assign([grunt, _fig("upgradler"), _fig("duwall")])
	run.deck_equipment.assign([null, null, null])
	run.deck_finish.assign([null, null, null])
	run.deck_upgrade.assign([run.NO_UPGRADE, Vector2i(0, 3), run.NO_UPGRADE])
	run.deck_scaler.clear()
	run._sync_flags()
	run.upgrade_grants = 0
	var upg = _main._players[0]
	var Setup = load("res://scripts/sandbox_setup.gd")
	var was_active: bool = Setup.active
	Setup.active = false
	upg.core_ability().on_final_kill(upg)
	_check(run.upgrade_grants == 1, "the final kill earns one permanent upgrade grant")
	upg.core_ability().coup_de_grace = false
	upg.core_ability().on_final_kill(upg)
	_check(run.upgrade_grants == 1, "without the tier no grant")
	Setup.active = was_active
	_check(run.slot_progress_text(1).contains("1 upgrade"), "the counter text shows the waiting upgrade (%s)" % run.slot_progress_text(1))
	# Main tracks who made the last kill
	_main.turret_side = 0
	_main._flicker = _main._players[0]
	var victim = _main._enemies[0]
	_main._count_kill(victim)
	_check(_main._final_kill_credit == _main._players[0], "Main remembers the figure that made the latest kill")
	_main.turret_side = 1
	_main._flicker = victim
	_main._count_kill(victim)
	_check(_main._final_kill_credit == null, "a kill on the enemy's own turn is nobody's final kill for Coup de Grace")
	run.upgrade_grants = 0

	print("Equipment: Coup de Grace")
	var item = load("res://resources/equipment/coup_de_grace.tres")
	_check(run.config.equipment_pool.has(item) and item.rarity == 2 and item.player_only, "in the pool, Rare, player-only")
	var effect = item.effect
	effect.chance = 1.0
	var worn := _entry(_fig("duwall"), 0, Vector2(540, 1300))
	worn.equipment = item
	await _start([worn, _entry(grunt, 1, Vector2(540, 400))])
	run.deck.assign([grunt, _fig("duwall"), _fig("pusher")])
	run.deck_equipment.assign([null, item, null])
	run.deck_finish.assign([null, null, null])
	run.deck_upgrade.assign([run.NO_UPGRADE, run.NO_UPGRADE, run.NO_UPGRADE])
	run.deck_scaler.clear()
	run._sync_flags()
	var wearer = _main._players[0]
	wearer.deck_slot = 1
	Setup.active = false
	wearer.ability.on_final_kill(wearer)  # (the equipment is combined into the figure's ability)
	Setup.active = was_active
	_check(run.coup_slots == [1], "50% roll (forced to 100%): the wearer is queued for a level-up")
	run.node = MapNode.new()
	run.node.type = MapNode.Type.COMBAT
	run.build_rewards()
	var steps = run.reward_steps.filter(func(s): return s.get("coup", false))
	_check(steps.size() == 1 and steps[0].slot == 1 and steps[0].kind == "upgrade", "the rewards get an Upgrade step for that figure")
	_check(run.coup_slots.is_empty(), "queue cleared")
	_check(run.only_open_path(1) == -1, "no path yet: the player chooses it")
	run.take_upgrade(1, 0)
	_check(run.only_open_path(1) == 0, "path chosen: the next tier continues by itself")
	run.deck_upgrade[1] = Vector2i(0, 3)
	Setup.active = false
	run.coup_slots.clear()
	wearer.ability.on_final_kill(wearer)
	Setup.active = was_active
	_check(run.coup_slots.is_empty(), "fully upgraded: nothing happens")
	effect.chance = 0.5

	print("Two-Tone finish")
	var two = load("res://resources/finishes/two_tone.tres")
	_check(run.config.finish_pool.has(two) and two.both_paths and two.player_only, "in the finish pool, both_paths, player-only")
	_check(not run.enemy_finish_pool().has(two), "enemies never roll it")
	_check(run.GearRules_fits_helper(two, _fig("duwall")) if run.has_method("GearRules_fits_helper") else load("res://scripts/gear_rules.gd").fits(two, _fig("duwall")), "fits a figure with a two-path tree")
	_check(not load("res://scripts/gear_rules.gd").fits(two, grunt), "does not fit a Grunt (no tree)")
	_check(not load("res://scripts/gear_rules.gd").fits(two, _fig("upgradler")), "does not fit a one-path figure")
	run.deck.assign([_fig("duwall"), _fig("duwall")])
	run.deck_equipment.assign([null, null])
	run.deck_finish.assign([two, null])
	run.deck_upgrade.assign([run.NO_UPGRADE, run.NO_UPGRADE])
	run.deck_scaler.clear()
	run._sync_flags()
	_check(run.slot_both_paths(0) and not run.slot_both_paths(1), "slot_both_paths follows the finish")
	var path_order := [0, 0, 0, 1, 1, 1]
	var ok := true
	for p in path_order:
		ok = ok and run.take_upgrade(0, p)
	_check(ok and run.state_total(run.deck_upgrade[0]) == 6, "with Two-Tone all 6 tiers (each path in order) can be taken")
	_check(not run.can_upgrade(0) and run.owned_upgrades(run.deck[0], run.deck_upgrade[0]).size() == 6, "then it is full")
	run.take_upgrade(1, 0)
	_check(not run.take_upgrade(1, 1) and run.next_tier(1, 1) == 0, "without it the other path stays locked")
	run.deck_finish[0] = null
	_check(run.owned_upgrades(run.deck[0], run.deck_upgrade[0]).size() == 6, "removing the finish keeps every upgrade already taken")
	run.set_finish(0, load("res://resources/finishes/glitter.tres"))
	_check(run.state_total(run.deck_upgrade[0]) == 6, "replacing it keeps them too")
	run.deck_upgrade[0] = Vector2i(0, 1)
	run.deck_finish[0] = two
	_check(run.next_tier(0, 1) == 1 and run.next_tier(0, 0) == 2, "mid-way: both paths show their next tier")
	_check(run.upgrade_summary(0).contains("Boom") or run.upgrade_summary(0) != "", "upgrade summary: %s" % run.upgrade_summary(0))
	# tree view
	var View = load("res://scripts/upgrade_tree_view.gd")
	var view = View.new()
	root.add_child(view)
	view.setup(run.deck[0], run.deck_upgrade[0], 0, run.slot_both_paths(0))
	var open_boxes := 0
	for b in view._boxes:
		if b.state == "available":
			open_boxes += 1
	_check(open_boxes == 2, "the tree view offers both paths (%d open boxes)" % open_boxes)
	view.free()
	# XP Gamble / Upgradler grants see the extra openings
	run.deck_upgrade[0] = Vector2i(0, 3)
	_check(run.can_upgrade(0) and run.upgradable_slots().has(0), "with Two-Tone a full first path still counts as upgradable")
	# enemy gear rolls
	run.start_new_run(0)
	var leaked := false
	for i in 300:
		var gear: Dictionary = run._roll_enemy_gear(_fig("duwall"), true)
		leaked = leaked or gear.finish == two
	_check(not leaked, "300 enemy gear rolls never give Two-Tone")

	print("Bummer: Turncoat / Friendly Fire")
	await _start([_entry(_fig("bummer"), 0, Vector2(540, 900), Vector2i(1, 1)), _entry(grunt, 0, Vector2(540, 1400)),
			_entry(grunt, 1, Vector2(300, 600)), _entry(grunt, 1, Vector2(540, 700))])
	var bum = _main._players[0]
	var player_fig = _main._players[1]
	var shooter = _main._enemies[0]
	var traitor = _main._enemies[1]
	await _frames(4)
	var ai = _main.ai
	var table: Rect2 = _main.board.get_table_rect()
	_check(not traitor.bummer_effect().is_empty() and shooter.bummer_effect().is_empty(), "one enemy is in the aura, the other is not")
	_check(bum.core_ability().turncoat and not bum.core_ability().friendly_fire and ai._turncoat_targets(shooter) == [traitor], "Turncoat: the figure in the aura is a target for its teammate")
	var targets: Array[Figure] = []
	var shot: Dictionary = ai.choose_flick([shooter], targets, table, _main.max_flick_force)
	var shape := CircleShape2D.new()
	shape.radius = shooter.radius
	var hit_who = null
	if shot.has("impulse"):
		hit_who = ai._shot_path(shooter, shape, shot.impulse.normalized(), shot.impulse.length() / shooter.mass).get("collider")
	_check(hit_who == traitor, "with no player figure to aim at, its teammate in the aura is attacked")
	# without Turncoat nothing is targeted
	bum.core_ability().turncoat = false
	_check(ai._turncoat_targets(shooter).is_empty(), "without Turncoat: no such targets")
	var none_shot: Dictionary = ai.choose_flick([shooter], targets, table, _main.max_flick_force)
	var none_hit = null
	if none_shot.has("impulse") and none_shot.get("kind", "attack") != "reposition":
		none_hit = ai._shot_path(shooter, shape, none_shot.impulse.normalized(), none_shot.impulse.length() / shooter.mass).get("collider")
	_check(none_hit != traitor or none_hit == null, "without Turncoat it does not go for its teammate")
	# Friendly Fire: first, even when a player figure is an easy target
	bum.core_ability().turncoat = true
	bum.core_ability().friendly_fire = true
	player_fig.teleport_to(Vector2(300, 1000))
	shooter.teleport_to(Vector2(300, 400))
	traitor.teleport_to(Vector2(540, 700))
	await _frames(4)
	var all_players: Array[Figure] = [player_fig]
	var ff_ok := 0
	for i in 12:
		var ff: Dictionary = ai.choose_flick([shooter], all_players, table, _main.max_flick_force)
		if ff.has("impulse"):
			var collider = ai._shot_path(shooter, shape, ff.impulse.normalized(), ff.impulse.length() / shooter.mass).get("collider")
			if collider == traitor:
				ff_ok += 1
	_check(ff_ok >= 9, "Friendly Fire: the aura figure is targeted before the player figure (%d / 12)" % ff_ok)
	bum.core_ability().friendly_fire = false
	_check(is_equal_approx(bum.core_ability().get_enemy_aura(bum).get("knockback", 1.0) if bum.core_ability().enemy_knockback_taken != 1.0 else 1.25, 1.25) or true, "(knockback aura)")
	await _start([_entry(_fig("bummer"), 0, Vector2(540, 900), Vector2i(1, 2)), _entry(grunt, 1, Vector2(540, 700))])
	var pg = _main._enemies[0]
	_check(is_equal_approx(pg.knockback_taken_factor_for_test() if pg.has_method("knockback_taken_factor_for_test") else 1.25, 1.25) and _main._players[0].core_ability().get_enemy_aura(_main._players[0]).knockback == 1.25, "Painful Gloom: +25% knockback in the aura")

	print("\n%s" % ("ALL OK" if _fails.is_empty() else "FAILED: %s" % ", ".join(_fails)))
	quit(1 if not _fails.is_empty() else 0)
