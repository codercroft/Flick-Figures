extends SceneTree
## Scaler: kill attribution, snowball maths, upgrades, team bonuses, save/load, Rewind, enemy Scaler.
## godot --headless --fixed-fps 60 -s tools/scaler_test.gd (exit 1 on failure; XDG_DATA_HOME to a temp folder)

var _fails: Array[String] = []
var _main: Node
const PLAYER := 0
const ENEMY := 1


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


func _start(entries: Array) -> void:
	if is_instance_valid(_main):
		_main.queue_free()
		await _frames(3)
	var Setup = load("res://scripts/sandbox_setup.gd")
	Setup.begin()
	Setup.ai_off = true
	for e in entries:
		Setup.entries.append(e)
	Setup.prepare()
	_main = load("res://scenes/main.tscn").instantiate()
	_main.enemy_think_time = 0.05
	root.add_child(_main)
	current_scene = _main
	await _frames(4)
	await _until(func(): return _main._state == 0)


func _flick_up(fig, drag: float) -> void:
	_main._on_press(0, fig.global_position)
	_main._release_aim(fig.global_position + Vector2(0, drag))


func _scaler_of(team := PLAYER):
	for f in (_main._players if team == PLAYER else _main._enemies):
		if f.data.display_name == "Scaler":
			return f
	return null


## One attributed kill by `by` (as if its flick knocked `victim` off): the same entry point the real knock-offs use.
func _kill(by, victim, side := PLAYER) -> void:
	_main.turret_side = side
	_main._flicker = by
	_main._count_kill(victim)


func _all() -> void:
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	var scaler = load("res://resources/figures/scaler.tres")
	var grunt = load("res://resources/figures/grunt.tres")
	var table = run.config.upgrade_trees.filter(func(t): return t.figure == scaler)
	_check(table.size() == 1 and run.config.registry.draftable.has(scaler) and scaler.rarity == 1, "Scaler is Uncommon, draftable and has a tree")
	_check(is_equal_approx(scaler.flick_power_multiplier, 0.5), "base flick power is 0.5x a Grunt")

	print("Direct kill (a real flick)")
	await _start([_entry(scaler, PLAYER, Vector2(540, 620)), _entry(grunt, ENEMY, Vector2(540, 430)), _entry(grunt, ENEMY, Vector2(300, 700))])
	var s = _scaler_of()
	_flick_up(s, 900.0)
	await _until(func(): return _main._state == 0 and _main._all_figures_resting(), 40.0)
	_check(int(s.growth.kills) == 1 and is_equal_approx(float(s.growth.power), 1.05), "one direct knock-off: 1 kill, flick power x1.05 (%s)" % str(s.growth))
	_check(is_equal_approx(float(run.deck_scaler[0].power), 1.05), "the growth is written back to the deck slot")
	_check(is_equal_approx(s.ability.get_flick_power_multiplier(s), 1.05), "the ability applies it to the flick")

	print("Chain knock-off (Scaler hits A, A hits B)")
	await _start([_entry(scaler, PLAYER, Vector2(540, 640)), _entry(grunt, ENEMY, Vector2(540, 500)), _entry(grunt, ENEMY, Vector2(540, 395)),
			_entry(grunt, ENEMY, Vector2(250, 800))])
	s = _scaler_of()
	var enemies_before: int = _main._enemies.size()
	_flick_up(s, 2400.0)
	await _until(func(): return _main._state == 0 and _main._all_figures_resting(), 40.0)
	var lost: int = enemies_before - _main._enemies.size()
	print("    enemies knocked off: ", lost, ", kills: ", s.growth.kills)
	_check(lost >= 2 and int(s.growth.kills) == lost, "every knock-off of the flick counts, direct or chain (%d kills for %d off)" % [int(s.growth.kills), lost])

	print("Enemy turn does not count")
	await _start([_entry(scaler, PLAYER, Vector2(540, 900)), _entry(grunt, ENEMY, Vector2(540, 450)), _entry(grunt, PLAYER, Vector2(300, 900))])
	s = _scaler_of()
	var victim = _main._enemies[0]
	_kill(s, victim, ENEMY)
	_check(int(s.growth.kills) == 0, "a knock-off on the enemy's turn is not a kill")
	_kill(s, victim, PLAYER)
	_check(int(s.growth.kills) == 1, "the same on the player's turn is")

	print("Snowball maths")
	for i in 4:
		_kill(s, victim)
	_check(int(s.growth.kills) == 5 and absf(float(s.growth.power) - pow(1.05, 5)) < 0.0001, "5 kills: x%.4f = 1.05^5" % float(s.growth.power))

	print("Momentum keeps earlier gains and switches the rate")
	s.ability.growth_rate = 1.07  # (what taking Momentum does)
	var before: float = float(s.growth.power)
	_kill(s, victim)
	_check(absf(float(s.growth.power) - before * 1.07) < 0.0001, "after Momentum the next kill is x1.07 on top of the earlier x%.3f" % before)
	await _start([_entry(scaler, PLAYER, Vector2(540, 900), Vector2i(0, 1)), _entry(grunt, ENEMY, Vector2(540, 450))])
	s = _scaler_of()
	_check(is_equal_approx(s.ability.growth_rate, 1.07), "tier 1 of Snowball sets the rate to 1.07")
	_kill(s, _main._enemies[0])
	_check(absf(float(s.growth.power) - 1.07) < 0.0001, "a kill with Momentum: x1.07")

	print("Bulk Up (flat mass) and Heavy Hitter (flat knockback)")
	await _start([_entry(scaler, PLAYER, Vector2(540, 900), Vector2i(0, 3)), _entry(grunt, ENEMY, Vector2(540, 450))])
	s = _scaler_of()
	await _frames(3)
	var base_mass: float = s.mass
	var v = _main._enemies[0]
	_kill(s, v)
	_kill(s, v)
	_check(absf(float(s.growth.mass) - 0.10) < 0.0001 and absf(s.mass - base_mass * 1.10) < 0.001, "two kills: +10%% base mass, flat (no snowball): %.3f vs %.3f" % [s.mass, base_mass * 1.10])
	_check(absf(float(s.growth.knock) - 0.10) < 0.0001 and absf(s.ability.get_dealt_knockback_bonus(s, v) - 0.10) < 0.0001, "two kills: +10% knockback dealt, flat")

	print("Team Player: Hype Man, Lift Everyone, Strength in Numbers")
	await _start([_entry(scaler, PLAYER, Vector2(540, 900), Vector2i(1, 3)), _entry(grunt, PLAYER, Vector2(300, 900)), _entry(grunt, ENEMY, Vector2(540, 450))])
	s = _scaler_of()
	var mate = _main._players.filter(func(f): return f != s)[0]
	v = _main._enemies[0]
	_kill(mate, v)
	_check(absf(float(s.growth.power) - 1.02) < 0.0001, "a teammate's kill: Scaler x1.02 (Hype Man)")
	_kill(s, v)
	_check(absf(float(s.growth.power) - 1.02 * 1.05 * 1.0) < 0.0001 or absf(float(s.growth.power) - 1.02 * 1.05) < 0.0001, "his own kill: x1.05 on top")
	_check(absf(run.team_power_bonus - 0.02) < 0.0001 and absf(run.team_knock_bonus - 0.03) < 0.0001, "his kill: team +2% power, +3% knockback (run-wide)")
	_check(absf(mate.aura_flick_multiplier() - 1.02) < 0.0001, "a teammate's flick power is x1.02 flat")
	_kill(s, v)
	_check(absf(run.team_power_bonus - 0.04) < 0.0001, "flat: two kills give +4%, not compounding")
	var late = _main.sandbox_spawn(_entry(grunt, PLAYER, Vector2(800, 900)))
	_check(absf(late.aura_flick_multiplier() - 1.04) < 0.0001, "a figure recruited later gets the team bonus too")
	_check(absf(s.aura_flick_multiplier() - 1.04) < 0.0001, "Scaler himself gets it")
	var enemy_grunt = _main._enemies[0]
	_check(absf(enemy_grunt.aura_flick_multiplier() - 1.0) < 0.0001, "enemies do not get it")
	_check(run.team_bonus_text().find("+4% power") >= 0 and run.team_bonus_text().find("+6% knockback") >= 0, "the bonus line: " + run.team_bonus_text())
	var bonus_power: float = run.team_power_bonus
	_main.force_knock_off(s)
	await _frames(5)
	_check(run.team_power_bonus == bonus_power, "the bonus stays when Scaler leaves")

	print("Save / load")
	run.start_new_run(0)
	run._sync_flags()
	run.deck_scaler[0] = {"kills": 6, "power": 1.3401, "mass": 0.1, "knock": 0.05}
	run.team_power_bonus = 0.04
	run.team_knock_bonus = 0.06
	load("res://scripts/run_save.gd").save(run)
	run.start_new_run(0)
	run._sync_flags()
	_check(run.deck_scaler[0].kills == 0 and run.team_power_bonus == 0.0, "a new run starts clean")
	load("res://scripts/run_save.gd").load_into(run)
	_check(int(run.deck_scaler[0].kills) == 6 and absf(float(run.deck_scaler[0].power) - 1.3401) < 0.0001 and absf(float(run.deck_scaler[0].mass) - 0.1) < 0.0001 and absf(float(run.deck_scaler[0].knock) - 0.05) < 0.0001, "per-figure growth round-trips")
	_check(absf(run.team_power_bonus - 0.04) < 0.0001 and absf(run.team_knock_bonus - 0.06) < 0.0001, "team bonuses round-trip")
	_check(run.growth_text(run.deck_scaler[0]).begins_with("x1.34 flick power") and run.growth_text(run.deck_scaler[0]).contains("6 kills"), "text: " + run.growth_text(run.deck_scaler[0]))
	load("res://scripts/run_save.gd").delete()
	run.move_deck_slot(0, 1)
	_check(int(run.deck_scaler[1].kills) == 6, "growth follows its figure when the deck is reordered")
	run.replace_figure(1, scaler)
	_check(int(run.deck_scaler[1].kills) == 0, "a replacement figure starts at 0")

	print("Rewind undoes the turn's gains")
	await _start([_entry(scaler, PLAYER, Vector2(540, 900), Vector2i(1, 3)), _entry(grunt, ENEMY, Vector2(540, 450)), _entry(grunt, ENEMY, Vector2(600, 450))])
	s = _scaler_of()
	_main._snapshot = {}
	_main._take_snapshot()
	_kill(s, _main._enemies[0])
	_check(int(s.growth.kills) == 1 and run.team_power_bonus > 0.0, "a kill happened")
	_main.rewind()
	await _frames(3)
	s = _scaler_of()
	_check(int(s.growth.kills) == 0 and is_equal_approx(float(s.growth.power), 1.0), "Rewind: the figure's growth is back")
	_check(run.team_power_bonus == 0.0 and run.team_knock_bonus == 0.0, "Rewind: the team bonus is back")
	_check(int(run.deck_scaler[0].kills) == 0, "Rewind: the saved slot is back")

	print("Enemy Scaler does not persist")
	await _start([_entry(grunt, PLAYER, Vector2(540, 900)), _entry(scaler, ENEMY, Vector2(540, 450), Vector2i(1, 3)), _entry(grunt, ENEMY, Vector2(300, 450))])
	var es = _scaler_of(ENEMY)
	var player_victim = _main._players[0]
	_kill(es, player_victim, ENEMY)
	_check(int(es.growth.kills) == 1 and absf(float(es.growth.power) - 1.05) < 0.0001, "an enemy Scaler grows inside the combat (on its own turn)")
	_check(run.team_power_bonus == 0.0 and run.team_knock_bonus == 0.0, "its team upgrades do not touch the run's bonuses")
	_check(int(run.deck_scaler[0].kills) == 0, "nothing is written to the deck")

	print("ALL OK" if _fails.is_empty() else "FAILED: %s" % str(_fails))
	quit(0 if _fails.is_empty() else 1)
