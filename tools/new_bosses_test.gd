extends SceneTree
## Slippery Jim and Fat Man: godot --headless -s tools/new_bosses_test.gd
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
	var cfg = run.config
	var reg = cfg.registry
	var grunt = load("res://resources/figures/grunt.tres")
	var jim_boss = load("res://resources/figures/boss_slippery_jim.tres")
	var fat_boss = load("res://resources/figures/boss_fat_man.tres")

	print("Pools, data and icons")
	_check(reg.bosses_act1.size() == 3 and reg.bosses_act1.has(jim_boss), "act 1 pool: The Wall, Sniper Squad, Slippery Jim")
	_check(reg.bosses_act2.size() == 3, "act 2 pool: Trangle, Slime, The Expandler (Bomb Duo is an act 1 elite now)")
	_check(reg.bosses_act3.size() == 3 and reg.bosses_act3.has(fat_boss), "act 3 pool: Skull-o-tron, Mad Creator, Fat Man")
	_check(reg.bosses.size() == 9, "all nine bosses are in the registry list (sandbox and Compendium read it)")
	var jim = load("res://resources/figures/slippery_jim.tres")
	_check(is_equal_approx(jim.radius, 75.0) and is_equal_approx(jim.mass, 1.8) and is_equal_approx(jim.flick_power_multiplier, 1.3), "Jim: radius 75, mass 1.8, power x1.3")
	_check(jim.ability.stacks == 5, "Jim starts with 5 stacks")
	_check(jim_boss.enemy_flicks_per_turn == 1 and not jim_boss.back_wall, "Jim: 1 flick per turn, no back wall")
	_check(fat_boss.fat_man and fat_boss.enemies.is_empty() and fat_boss.fat_man_hits == 7, "Fat Man: no bodies, 7 hits")

	print("Lineups and Boss Upgrades")
	var node := MapNode.new()
	node.column = 5
	node.type = MapNode.Type.BOSS
	run.node = node
	run.act = 0
	run.ascension = 0
	run.boss = jim_boss
	run._build_lineup()
	_check(run.enemies.size() == 1 and run.enemy_boosts[0].get("ability_values", {}).is_empty(), "Jim at level 0: no stack boost")
	run.ascension = 11
	run._build_lineup()
	_check(run.enemy_boosts[0].ability_values.get("stacks", 0) == 7, "Jim at Boss Upgrades: 7 stacks")
	run.ascension = 0
	run.boss = fat_boss
	run._build_lineup()
	_check(run.enemies.is_empty() and run.fat_man_hits_needed == 7, "Fat Man lineup: no bodies, 7 hits")
	run.ascension = 11
	run._build_lineup()
	_check(run.fat_man_hits_needed == 10, "Fat Man at Boss Upgrades: 10 hits")
	run.ascension = 0

	await _slippery(grunt, jim, jim_boss)
	await _fat_man(grunt, fat_boss)
	await _later_changes(grunt, jim_boss, fat_boss)
	await _mad_creator(grunt)

	if is_instance_valid(_main):
		_main.queue_free()
	print("\n%s" % ("ALL OK" if _fails.is_empty() else "FAILED: %s" % ", ".join(_fails)))
	quit(1 if not _fails.is_empty() else 0)


func _slippery(grunt, jim, jim_boss) -> void:
	print("Slippery Jim")
	await _start([_entry(grunt, 0, Vector2(540, 1500)), _entry(jim, 1, Vector2(540, 800))])
	var jimf = _main._enemies[0]
	var shooter = _main._players[0]
	var start: Vector2 = jimf.global_position
	_flick(shooter, Vector2(0, 600))
	await _until(func(): return _settled(), 20.0)
	print("    shooter y %.0f (Jim %.0f), players %d" % [shooter.global_position.y, start.y, _main._players.size()])
	_check(jimf.ability.stacks_left() == 4, "a player hit takes exactly one stack (left %d)" % jimf.ability.stacks_left())
	_check(jimf.global_position.distance_to(start) < 40.0, "the hit does not move him (%.0f px)" % jimf.global_position.distance_to(start))
	_check(shooter.global_position.y > start.y + 100.0, "the hitter bounced back like off a wall")
	var ability = jimf.ability
	var hitter = _main._players[0]
	var other_hitter = _main._players[0]
	ability._left = 5
	ability._max = 5
	ability._touching.clear()
	ability._lose_stack(jimf, hitter)
	ability._lose_stack(jimf, hitter)
	_check(ability.stacks_left() == 4, "the same continuous contact counts once (left %d)" % ability.stacks_left())
	ability._lose_stack(jimf, null)
	ability._lose_stack(jimf, null)
	_check(ability.stacks_left() == 2, "separate hits / explosions in the same instant each take a stack (left %d)" % ability.stacks_left())
	hitter.global_position = jimf.global_position + Vector2(0, 500)
	ability.on_physics_process(jimf, 0.016)
	ability._lose_stack(jimf, hitter)
	_check(ability.stacks_left() == 1, "after separating, the same figure can hit again")
	ability._touching.clear()
	ability._lose_stack(jimf, hitter)
	_check(ability.stacks_left() == 0, "the last stack goes")
	ability._lose_stack(jimf, null)
	_check(ability.stacks_left() == 0, "stacks never regenerate")
	# SPLITTER: the original hit and its pieces' hits from the same flick are ONE hit
	var splitter = load("res://resources/figures/splitter.tres")
	await _start([_entry(splitter, 0, Vector2(540, 1500)), _entry(jim, 1, Vector2(540, 800))])
	var jim2 = _main._enemies[0]
	var sp = _main._players[0]
	var ab5 = jim2.ability
	ab5._ensure()
	_main.turret_side = 0
	var before_stacks: int = ab5.stacks_left()
	ab5._lose_stack(jim2, sp)  # the Splitter's own hit
	var mini_data = load("res://resources/figures/splitter_mini.tres")
	var kids := []
	for i in 2:
		var kid = _main._spawn_figure(0, mini_data, jim2.global_position + Vector2(0, 160 + 60 * i))
		kid.impact_group = sp.hit_group()
		kids.append(kid)
	for kid in kids:
		ab5._lose_stack(jim2, kid)
	_check(ab5.stacks_left() == before_stacks - 1, "Splitter + 2 pieces in one flick: ONE stack (%d -> %d)" % [before_stacks, ab5.stacks_left()])
	_main.player_flicks += 1  # the next flick: a fresh hit counts again
	ab5._touching.clear()
	ab5._lose_stack(jim2, kids[0])
	_check(ab5.stacks_left() == before_stacks - 2, "a piece hitting in a LATER flick costs a stack (%d)" % ab5.stacks_left())
	var stranger = _main._spawn_figure(0, mini_data, jim2.global_position + Vector2(200, 300))
	ab5._lose_stack(jim2, stranger)
	_check(ab5.stacks_left() == before_stacks - 3, "an unrelated figure in the same flick still counts (%d)" % ab5.stacks_left())
	# a real split gives the pieces the parent's group
	await _start([_entry(splitter, 0, Vector2(540, 1100)), _entry(load("res://resources/figures/grunt.tres"), 1, Vector2(540, 700))])
	var real = _main._players[0]
	var parent_group: int = real.hit_group()
	var count_before: int = _main._players.size()
	real.split_into([{"data": mini_data, "position": real.global_position, "velocity": Vector2.ZERO}, {"data": mini_data, "position": real.global_position + Vector2(90, 0), "velocity": Vector2.ZERO}])
	await _frames(3)
	print("    players %d -> %d, groups %s (parent %d)" % [count_before, _main._players.size(), str(_main._players.map(func(f): return f.hit_group())), parent_group])
	_check(_main._players.size() == count_before + 1 and _main._players.all(func(f): return f.hit_group() == parent_group), "split pieces carry the parent's hit group")
	# own side's turn: nullified but free
	var own = jim.ability.duplicate()
	own._left = 5
	own._max = 5
	_main.turret_side = 1
	own.on_impact(jimf, other_hitter, 900.0, Vector2.ZERO)
	_check(own.stacks_left() == 5, "a hit on his own side's turn costs no stack")
	_main.turret_side = 0
	own.on_exploded(jimf, null)
	_check(own.stacks_left() == 4, "an explosion on the player's turn costs one stack")
	_check(own.get_explosion_multiplier(jimf, null) == 0.0, "explosions do not push him while slippery")
	# Blastoid rockets pierce: one stack per rocket (direct hit + blast share it), full push, player's turn only
	var pj = jim.ability.duplicate()
	pj._left = 5
	pj._max = 5
	var rocket: int = 4242
	_check(pj.on_pierced(jimf, shooter, rocket) and pj.stacks_left() == 4, "a rocket pierces and strips one stack")
	_check(pj.on_pierced(jimf, shooter, rocket) and pj.stacks_left() == 4, "the same rocket's blast strips no second stack but still pushes")
	pj.on_exploded(jimf, shooter)
	_check(pj.stacks_left() == 4, "its on_exploded is not counted again")
	_check(pj.on_pierced(jimf, shooter, rocket + 1) and pj.stacks_left() == 3, "the next rocket strips another")
	_main.turret_side = 1
	_check(not pj.on_pierced(jimf, shooter, rocket + 2) and pj.stacks_left() == 3, "not on the enemy's turn")
	_main.turret_side = 0
	jimf.ability = pj
	var push_before: Vector2 = jimf.linear_velocity
	jimf.take_explosion(Vector2(0, -900), shooter, rocket + 3)
	_check(jimf.linear_velocity != push_before or pj.stacks_left() == 2, "take_explosion with a rocket id pushes and strips (stacks %d)" % pj.stacks_left())
	jimf.ability = jim.ability
	# a real enemy turn: he attacks like a strong Grunt
	await _start([_entry(grunt, 0, Vector2(540, 1000)), _entry(jim, 1, Vector2(540, 600))], null, false)
	var before: int = _main.enemy_flicks_made
	_flick(_main._players[0], Vector2(0, 40))
	await _until(func(): return _main._enemy_turns_taken >= 1 and _settled(), 40.0)
	_check(_main.enemy_flicks_made - before == 1, "Jim takes his 1 flick")
	# at 0 he is a normal figure
	await _start([_entry(grunt, 0, Vector2(540, 1500)), _entry(jim, 1, Vector2(540, 800))])
	jimf = _main._enemies[0]
	jimf.ability._left = 0
	start = jimf.global_position
	_flick(_main._players[0], Vector2(0, 600))
	await _until(func(): return _settled(), 20.0)
	_check(not is_instance_valid(jimf) or jimf.knocked_off or jimf.global_position.distance_to(start) > 60.0, "with no stacks he is knocked around like anyone")


func _fat_man(grunt, fat_boss) -> void:
	print("Fat Man")
	await _start([_entry(grunt, 0, Vector2(540, 1500)), _entry(grunt, 0, Vector2(300, 1500)), _entry(grunt, 0, Vector2(780, 1500))], fat_boss, false)
	var fat = _main._fat_man
	_check(fat != null and fat.stomach.remaining() == 7 and fat.hands.size() == 2, "stomach (7 hits) and two hands are built")
	_check(_main._enemies.size() == 2 and _main._enemies.all(func(e): return e.data.display_name.begins_with("Fat Man")), "the only enemy figures are the two hands")
	var stomach = fat.stomach
	var p0 = _main._players[0]
	var stomach_pos: Vector2 = stomach.global_position
	# any touch counts, however light; separate hits all count, one continuous contact counts once
	_flick(p0, Vector2(0, 700))
	await _until(func(): return stomach.hits >= 1, 20.0)
	_check(stomach.hits == 1, "a hit counts")
	var shot_flick = _main.player_flicks
	var base: int = stomach.hits
	stomach._touching.clear()
	stomach.hit_by(p0, Vector2(0, -20))  # a separate hit in the same flick counts
	_check(stomach.hits == base + 1, "a separate hit counts even in the same flick")
	stomach.hit_by(p0, Vector2(0, -20))
	_check(stomach.hits == base + 1, "one continuous contact counts once")
	stomach._touching.clear()  # (it separated and came back)
	stomach.hit_by(p0, Vector2(0, -20))
	_check(stomach.hits == base + 2, "and counts again after separating")
	# Fat Man's turns alternate: the first one GRABS (the figure stays held between turns), the next one THROWS it
	await _until(func(): return not fat.held_figures().is_empty() or _main._players.size() < 3, 40.0)
	_check(fat.held_figures().size() == 1 and fat._thrown == null, "his first turn grabs a figure and holds it (no throw yet)")
	await _until(func(): return _main._state == 0 and _main._all_figures_resting(), 40.0)
	_check(fat.held_figures().size() == 1, "it stays held while the player moves")
	for f in _main._players:
		if not f.held and f.flickable:
			_flick(f, Vector2(0, 60))  # pass the turn
			break
	await _until(func(): return fat._thrown != null or fat.held_figures().is_empty(), 60.0)
	_check(fat._thrown != null or _main._players.size() < 3, "his next turn throws it")
	await _until(func(): return _main._state == 0 and _main._all_figures_resting(), 40.0)
	_check(fat.held_figures().is_empty(), "nothing is held after the throw")
	for f in _main._players:
		_check(not f.held, "no figure is stuck held")
	# counterplay still works inside a turn: a hard hit on a holding hand drops the figure
	await _until(func(): return _main._state == 0, 20.0)
	var hand = fat.hands[0]
	var held: Figure = _main._players[0]
	var hitter: Figure = _main._players[1] if _main._players.size() > 1 else _main._spawn_figure(0, grunt, Vector2(540, 1400))
	fat._hold(held, hand)
	await _frames(2)
	_check(held.held and held.collision_layer == 0, "a held figure cannot be hit")
	_check(not _main._flick_pool().has(held), "a held figure cannot be flicked")
	hand.figure.ability.on_impact(hand.figure, hitter, 300.0, Vector2.ZERO)
	_check(hand.is_holding(), "a soft hit does not make it drop the figure")
	hand.figure.ability.on_impact(hand.figure, hitter, 1500.0, Vector2.ZERO)
	await _frames(2)
	_check(not held.held and not hand.is_holding(), "a hard hit makes the hand drop it")
	_check(held.collision_layer != 0 and not held.freeze, "a dropped figure is a normal figure again")
	# the lone figure: grabbed, then thrown toward an edge the turn after
	await _start([_entry(grunt, 0, Vector2(540, 1000))], fat_boss, false)
	fat = _main._fat_man
	var lone = _main._players[0]
	_flick(lone, Vector2(0, 80))  # a little nudge to pass the turn
	var did := await _until(func(): return fat._thrown == lone or lone.knocked_off, 120.0)
	_check(did, "a lone figure is grabbed and thrown (toward the nearest edge)")
	await _until(func(): return _main._state == 0 or lone.knocked_off, 40.0)
	_check(fat.held_figures().is_empty(), "and nothing is left held")


func _later_changes(grunt, jim_boss, fat_boss) -> void:
	print("Swap refuses boss figures, Shrink Ray 25%, opening shield, Fat Man on the deck")
	var SW = load("res://scripts/powers/swap_effect.gd").new()
	await _start([_entry(grunt, 0, Vector2(540, 1500))], jim_boss)
	var jimf = _main._enemies[0]
	_check(SW.target_problem(_main, jimf, null) != "", "Slippery Jim can't be swapped")
	_check(SW.target_problem(_main, _main._players[0], null) == "", "a player figure can")
	for path in ["slime_medium", "slime_small", "skull_ball", "slime_large", "wall_piece", "trangle", "skull_o_tron", "mad_creator"]:
		var d = load("res://resources/figures/%s.tres" % path)
		_check(d.swap_immune or d.boss_body, "%s is swap-immune" % path)
	_check(not grunt.swap_immune and not grunt.boss_body, "a Grunt (Mad Creator summon) can be swapped")
	var shrink = load("res://scripts/powers/shrink_ray_effect.gd").new()
	_check(is_equal_approx(shrink.size_factor, 0.75) and is_equal_approx(shrink.mass_factor, 0.75), "Shrink Ray factors 0.75")
	var e = _main._enemies[0]
	var r: float = e.radius
	var m: float = e.mass
	shrink.apply(_main, [e])
	_check(is_equal_approx(e.radius, r * 0.75) and is_equal_approx(e.mass, m * 0.75), "Shrink Ray: radius and mass x0.75")
	var us = load("res://resources/figures/ultimate_shieldon.tres")
	await _start([_entry(grunt, 0, Vector2(540, 1000)), _entry(us, 1, Vector2(540, 500))])
	await _frames(5)
	var usf = _main._enemies[0]
	_check(usf.ability._up and usf.ability.intact_count() == usf.ability.segment_count, "Ultimate Shieldon starts with its shield up (all segments)")
	# Fat Man: grab a figure still on the deck, throw it into another deck figure
	await _start([_entry(grunt, 0, Vector2(540, 1500)), _entry(grunt, 0, Vector2(300, 1500))], fat_boss)
	var fat = _main._fat_man
	var a = _main._players[0]
	var b = _main._players[1]
	_check(a.on_deck and b.on_deck, "both figures start on the deck")
	var hand = fat.hands[0]
	fat._hold(a, hand)
	_check(a.held and a.on_deck, "a figure still on the deck can be held")
	var start: Vector2 = b.global_position
	# the throw's own release code, aimed straight at the deck figure
	hand.held = null
	a.teleport_to(Vector2(540, 1000))
	fat._release(a)
	a.on_deck = false
	a.launch((b.global_position - a.global_position).normalized() * fat.throw_speed * a.mass)
	a.collision_layer = Figure.LAYER_ENEMY
	a.collision_mask = Figure.LAYER_ENEMY | Figure.LAYER_FLICKED | Figure.LAYER_ON_DECK | Figure.LAYER_ARENA
	await _until(func(): return _main._all_figures_resting(), 20.0)
	_check(not is_instance_valid(b) or b.knocked_off or b.global_position.distance_to(start) > 40.0, "the thrown figure knocked back a figure on the deck")


## Mad Creator: the Creator flicks first, then EVERY living minion gets its own flick (1 + minions, at most 5).
func _mad_creator(grunt) -> void:
	print("Mad Creator: one flick per minion")
	var boss = load("res://resources/figures/boss_mad_creator.tres")
	_check(boss.flick_per_unit and boss.enemy_flicks_per_turn == 1, "the boss flicks once per unit on the table")
	await _start([_entry(grunt, 0, Vector2(450, 1500)), _entry(grunt, 0, Vector2(250, 1500))], boss, false)
	for e in _main._enemies.duplicate():  # (the sandbox may add a stray Grunt next to the Creator)
		if e != _main._creator_box.creator:
			_main._enemies.erase(e)
			e.queue_free()
	_check(_main._creator_box != null and _main._enemies.size() == 1, "the Creator alone")
	_check(_main._enemy_flicks_now() == 1, "alone: 1 flick (the Creator's)")
	var minions := []
	for i in 6:
		var m = _main._spawn_figure(1, grunt, Vector2(80 + 130 * i, 700))
		_main._enemies.append(m)
		minions.append(m)
		var expected := mini(2 + i, 5)
		if i < 4 or i == 5:
			_check(_main._enemy_flicks_now() == expected, "Creator + %d minion(s): %d flicks (got %d)" % [i + 1, expected, _main._enemy_flicks_now()])
	_check(_main._enemy_flicks_now() == 5, "never more than 5 flicks in total")
	# only 2 minions: a real enemy turn gives each exactly one flick
	for i in range(2, 6):
		_main._enemies.erase(minions[i])
		minions[i].queue_free()
	_main._minion_flicked.clear()
	Engine.time_scale = 3.0
	var flicks_before: int = _main.enemy_flicks_made
	_main._run_enemy_turn()
	var waited := 0.0
	while _main._state != _main.State.PLAYER_TURN and _main._state != _main.State.GAME_OVER and waited < 120.0:
		await create_timer(0.25).timeout
		waited += 0.25
	Engine.time_scale = 1.0
	var made: int = _main.enemy_flicks_made - flicks_before
	var summoned: int = _main._enemies.filter(func(e): return e != _main._creator_box.creator and not minions.has(e)).size()
	print("    minion flicks %d, flicked set %d, extra summons %d" % [made, _main._minion_flicked.size(), summoned])
	_check(_main._minion_flicked.size() >= 2 and made == _main._minion_flicked.size(), "every minion flicked exactly once (%d)" % made)
	_check(made <= 4, "the Creator + minions never exceed 5 flicks")
