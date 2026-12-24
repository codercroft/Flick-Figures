class_name EnemyAI
extends Node2D

## Figures this close (px) to the shooter's edge count as already touching it.
const TOUCH_MARGIN := 4.0

## Enemy brain. For each enemy it tries many candidate shots (targets x angles x power levels),
## shape-casts each one to find the first figure it would hit, scores them, and picks the best.
## If nothing scores well it makes a small safe repositioning flick instead.

@export_group("Candidate shots")
## Angles (degrees) tried either side of the straight line to each player figure.
@export var angle_offsets_degrees: Array[float] = [-10.0, -5.0, 0.0, 5.0, 10.0]
## Flick powers tried, as a fraction of the enemy's top speed. Higher = enemies hit harder and
## knock more of your figures off (at full power they can wipe out your deck).
@export var power_levels: Array[float] = [0.2, 0.3, 0.4, 0.5, 0.6]
## The speed (px/s) that a power level of 1.0 means for a figure with flick power 1. A figure with
## flick power 2 (like the snipers' 1.6) gets that multiple, up to what it physically can flick.
@export var reference_speed := 2400.0

@export_group("Scoring")
## Score for a first hit on a player figure.
@export var hit_player_bonus := 100.0
## Extra score (up to this) for pushing the target toward the table edge. Full when it is pushed
## all the way to the edge.
@export var edge_bonus := 60.0
## Extra score when the target is predicted to be knocked off the table (scaled by how likely).
@export var kill_bonus := 100.0
## Score taken off for power, so of two shots that do the same job the gentler one wins: the
## AI uses the lowest power that still knocks the target off. Scaled by power (0 to 1).
@export var overpower_penalty := 20.0
## A target this close (px) to the edge, along the shot, gets the full "via ally" edge bonus.
@export var edge_reach := 450.0
## Penalty for hitting another enemy first.
@export var ally_hit_penalty := 150.0
## Hitting an ally that is lined up with a player figure behind it scores this fraction of a normal hit.
@export var ally_strategic_factor := 0.5
## How far off line (degrees) an ally can be and still count as "lined up" with a player figure.
@export var ally_align_degrees := 8.0
## Penalty if the shooter itself is predicted to slide off the table after the hit (scaled by how
## likely). Keep it above kill_bonus + hit_player_bonus + edge_bonus and a self-knockoff always
## outweighs the kill it comes with.
@export var self_knock_off_penalty := 300.0
## Attacks scoring below this are skipped in favor of repositioning.
@export var min_attack_score := 40.0
## Nunchucks: the jolt powers tried (shares of the top speed) and how long each swing is simulated.
@export var nunchuck_power_levels: Array[float] = [0.45, 0.7, 1.0]
@export var nunchuck_sim_seconds := 2.6
## The swing arc of BOTH bodies must stay this far (px, beyond the body's radius) inside the table, or the jolt counts as unsafe.
@export var nunchuck_arc_margin := 70.0
## Lil' Slugger: the flick powers tried (shares of the top speed), how long a flick is simulated, and the share of the bat's speed
## that a struck figure takes.
@export var slugger_power_levels: Array[float] = [0.5, 0.75, 1.0]
@export var slugger_sim_seconds := 1.8
@export var slugger_bat_transfer := 0.8
## Which enemy flicks: a rating bonus for higher-rarity figures, added to a candidate's shot only when comparing candidates
## (Grunts and unrated figures 0), so a Rare with a decent shot beats a Grunt with a slightly better one. Not used in boss
## fights, for boss bodies, or in encounters whose own AI sets the order (`EncounterData.fixed_enemy_order`: Bomb Duo's partner
## rule, Evil Wizard, Count Downula).
@export var rarity_pick_bonus_common := 25.0
@export var rarity_pick_bonus_uncommon := 50.0
@export var rarity_pick_bonus_rare := 80.0
## An EXTRA flick (Speedo's second shot) is only taken if the attack scores at least this much.
@export var bonus_flick_min_score := 120.0
## Speedo (more than one flick per turn): every extra flick is taken (best attack, else a reposition); only a shot whose
## chance of knocking Speedo itself off is above this is skipped (0.6 = "clearly" off the table).
@export var multi_flick_max_self_risk := 0.6
## Added to the ranking of a multi-flick figure's attack when the enemy side picks who flicks (it gets two or more flicks).
@export var multi_flick_pick_bonus := 60.0

@export_group("Repositioning")
## How far (px) a repositioning flick slides.
@export var reposition_distance := 180.0
## Repositioning flicks must end at least this far (px) inside the table edge.
@export var reposition_edge_margin := 150.0

@export_group("Search depth")
## How hard each tier of enemy searches for shots. 1 = the normal candidate shots. 2 adds finer angles
## and power levels. 3 also adds wide angles (curved shots) and the strongest power levels, and a finer
## Pinhead pin grid. Elite fights (and elite-flagged enemies) use the elite depth, bosses the boss depth.
@export var search_depth_regular := 1
@export var search_depth_elite := 2
@export var search_depth_boss := 3
## Extra angles (degrees) tried at depth 2+.
@export var fine_angle_offsets_degrees: Array[float] = [-7.5, -2.5, 2.5, 7.5]
## Wide angles tried at depth 3, or at any depth when the floor can bend a path (turn patches, magnets).
@export var wide_angle_offsets_degrees: Array[float] = [-45.0, -30.0, -20.0, 20.0, 30.0, 45.0]
## Extra power levels at depth 2+ and at depth 3.
@export var fine_power_levels: Array[float] = [0.25, 0.35, 0.45, 0.55]
@export var extra_power_levels: Array[float] = [0.7, 0.8]
## Safety net for slow phones: once choosing has taken this long (ms) and there is a shot, the enemies not
## looked at yet are skipped (they are looked at in random order, so none is always left out).
@export var think_budget_ms := 700
## How much the combo bonuses below (ability combos, chains through allies, bank shots) count, per tier.
@export var combo_weight_regular := 1.0
@export var combo_weight_elite := 1.5
@export var combo_weight_boss := 2.0

@export_group("Floor awareness")
## The stepped simulation of a shot's path (patches, Juicer trails, magnets): step length in seconds and
## the most steps. It is only used when the floor has something that changes a path.
@export var sim_step := 0.08
@export var sim_max_steps := 150

@export_group("Ability combos")
## Score for each player figure an explosion is predicted to push (scaled by how hard).
@export var blast_hit_bonus := 50.0
## An explosion that pushes allies counts against it by this fraction of what it would score on them.
@export var blast_ally_factor := 1.0
## How sure the AI is that a shot through an ally (a bonk into a Skull wearer) lands as predicted.
@export var chain_confidence := 0.8
## Pusher pushes without rebounding, so edge pushes with it are worth this much more.
@export var shove_edge_multiplier := 1.6
## An enemy inside an allied Crazy Man's aura is reluctant to leave it (score taken off for a shot that
## ends outside it) and repositioning flicks into the aura get this bonus.
@export var aura_leave_penalty := 25.0
@export var aura_stay_bonus := 40.0
## A Sneaky Bomber aims to stop this far (px) short of a player figure so it explodes without touching it.
@export var free_blast_gap := 30.0

@export_group("Pinhead bank shots")
## An enemy Pinhead may place a temporary pin and bounce its flick off it into a player figure.
## Spacing (px) of the grid of pin spots it tries.
@export var bank_grid_spacing := 110.0
## How much harder a bank shot is than a direct one (it can miss more): subtracted from its score.
@export var bank_shot_penalty := 30.0
## Placing a pin uses up the Pinhead's whole turn: its value is this fraction of the best bank shot an ally could then take.
@export var pin_setup_factor := 0.8
## The speed multiplier the AI expects from a pin's kick (the Arena's pin_kick).
@export var bank_pin_kick := 1.3
## The shot must still arrive at the target at least this fast (px/s).
@export var bank_min_hit_speed := 400.0

@export_group("New figures")
## Bloodluster: its kill shots count this much more (the bonus flick is worth chasing), plus a flat bonus per kill chance.
@export var bloodluster_kill_multiplier := 1.6
@export var bloodluster_kill_bonus := 50.0
## Energizer: hitting a friend that can flick again is worth this.
@export var recharge_bonus := 70.0
## Eater: hitting a smaller figure eats it (worth about a knock-off); the same figure on our own side is a loss.
@export var eater_eat_bonus := 150.0
@export var eater_ally_penalty := 180.0
## Land Miner: a shot path through a PLAYER mine's trigger radius sets it off under our shooter (cost per mine, at most
## `mine_count_cap`); shoving a player figure across one of OUR mines earns `mine_push_bonus` per mine; a Land Miner's flick
## earns `mine_lane_bonus` per player flick lane (player figure -> enemy figure) each mine it would drop lies near (at most 2 per mine).
@export var mine_path_penalty := 120.0
@export var mine_push_bonus := 110.0
@export var mine_lane_bonus := 30.0
@export var mine_lane_reach := 45.0
@export var mine_count_cap := 3
## Bomb Duo's Land Miner (while its Aggro-bom lives): a mine within `support_reach` px of the bomb is worth `support_mine_bonus`.
@export var support_reach := 320.0
@export var support_mine_bonus := 60.0
## Wikka Wat: reverses (or Seek's redirect) when the new path is worth this much more than the current one; Ultimate Shieldon:
## ending a move with a player figure on its open side costs `shield_exposed_penalty` each, and its open side pointing along
## a long way to the table edge earns up to `shield_far_edge_bonus`.
@export var wikka_reverse_margin := 60.0
@export var shield_exposed_penalty := 60.0
@export var shield_far_edge_bonus := 80.0
## Aggression: in attack scoring the shield-position value counts only this much (it used to be 0.5), and a Shieldon with an
## intact shield gets a flat bonus per attack, so it attacks far more often instead of repositioning defensively.
@export var shield_attack_weight := 0.15
@export var shield_attack_bonus := 60.0
## Shieldon / Ultimate Shieldon against a side with ONE figure left: every shot that hits it gets this bonus, its own wall and
## shield positioning stop mattering and any attack on it is taken (no minimum score), so they go for the kill instead of turtling.
@export var lone_target_bonus := 220.0
## Goo Chain Glue Guy: bonus per extra player figure close to the target that the chain could pick up, and how close.
@export var glue_chain_bonus := 60.0
@export var glue_chain_reach := 150.0
## The Collector's Eater: eating its own smaller teammate is worth this (it grows), on top of cancelling the ally-hit penalty.
@export var eater_feed_bonus := 160.0
## Shieldon: hitting a Shieldon with a wall up moves it and drops the wall.
@export var shield_break_bonus := 40.0
## Blastoid: extra value of a projectile that hits a player figure directly (on top of its blast).
## Rally: value of each teammate nudged toward a player figure.
@export var rally_ally_bonus := 15.0
## Cluster: a toss is worth this share of the same shot as a flick.
@export var toss_factor := 0.8
## A loose clustling walks home when it has nothing better; this is how far it tries to go (px) at most.
@export var rejoin_max_distance := 700.0
## Spitter: a spray is worth this share of the equivalent push, and it needs at least this much water (seconds).
@export var spray_factor := 0.9
@export var spray_min_water := 0.8
## Absorber: value of a hit that shrinks an unshrunk player figure.
@export var absorber_shrink_bonus := 90.0
## Extra value of hitting a player figure that is already shrunk (lighter, so easier to knock off).
@export var shrunk_target_bonus := 40.0
@export var blastoid_hit_bonus := 40.0
## Alchemist: value of each player figure caught in a new debuff zone (nearer the middle counts more).
@export var zone_value_per_figure := 70.0
## Doused (an Alchemist zone's lingering debuff) player figures are better targets: extra score for hitting one.
@export var doused_target_bonus := 30.0
## Flicking one of our own figures through (or into) a player Alchemist's zone Douses it: penalty per zone crossed.
@export var zone_path_penalty := 70.0
## Juicer: a shot path through a PLAYER Juicer\'s juice (our figure gets Doused) costs this per piece (at most 3);
## a player figure that our shot pushes through OUR juice earns this per piece (at most 3).
@export var juice_path_penalty := 25.0
@export var juice_push_bonus := 30.0
## Player turrets fire during the enemy turn too: penalty for each one whose range covers a shot's path (its
## pellets nudge and deflect the shooter)...
@export var turret_path_penalty := 25.0
## ...and a small bonus for each of OUR turrets whose range covers the target (its pellets help).
@export var turret_support_bonus := 15.0
@export var zone_grid_spacing := 90.0

@export_group("Duwall shell")
## Cracking a player Duwall's shell is worth this x the share of its shell the hit would take off (0 to 1)...
@export var shell_crack_bonus := 80.0
## ...plus this if the hit breaks it (it becomes a plain Grunt).
@export var shell_break_bonus := 60.0
## An intact shell is part of the target's toughness: hits on it lose this x the share of shell left.
@export var shell_toughness_penalty := 40.0

@export_group("Bummer auras")
## Score lost by a shot whose shooter would end up inside a player Bummer's aura (its next flick would be taken over)...
@export var bummer_aura_penalty := 120.0
## ...and gained by shoving an ally of ours out of one (hitting it away).
@export var bummer_exit_bonus := 100.0
## A figure inside a player Bummer's aura is only flicked when nothing else is worth it: its score loses this.
@export var bummer_flick_penalty := 150.0
## Our own Bummer likes ending a shot with this bonus per player figure its aura touches.
@export var bummer_near_bonus := 40.0
## Taken-over figures (inside a Bummer's aura): the shot tries to knock the figure itself off...
@export var takeover_self_bonus := 300.0
## ...and to hit its own teammates, knock them off, and shove them toward the edge.
@export var takeover_ally_hit_bonus := 120.0
@export var takeover_ally_kill_bonus := 200.0
@export var takeover_edge_bonus := 60.0
## Power levels tried for a takeover shot (fractions of the top speed) and extra directions around the circle.
@export var takeover_power_levels: Array[float] = [0.3, 0.5, 0.7, 0.85, 1.0]
@export var takeover_extra_directions := 24
## A BOSS BODY taken over by a Bummer never aims off the table: penalty per unit of chance it leaves (this wins over any
## ally hit), plus a reward for ending farther from the Bummer (per 300 px gained) and a flat one for ending outside its aura.
## A boss body taken over by a Bummer must stay safe: its power is capped at this share of normal, only shots whose
## predicted stopping point is at least `takeover_boss_edge_factor` x its radius plus `takeover_boss_safety_margin`
## (px, for spin and arms the AI cannot predict) from every table edge are allowed, and if none is safe it passes.
@export var takeover_boss_power_cap := 0.25
@export var takeover_boss_power_levels: Array[float] = [0.4, 0.7, 1.0]
@export var takeover_boss_edge_factor := 1.5
@export var takeover_boss_safety_margin := 150.0
@export var takeover_boss_self_penalty := 2500.0
@export var takeover_boss_escape_bonus := 150.0
@export var takeover_boss_exit_bonus := 250.0

@export_group("Turrets")
## Engineer turret spots are tried on this grid (px).
@export var turret_grid_spacing := 100.0
## A flick lane counts as covered when the turret is within this many px of it (nearer = better)...
@export var turret_cover_radius := 380.0
## ...but not closer than this, so flicks do not simply plow into the turret.
@export var turret_lane_gap := 80.0
## Spots this close to the table edge are skipped (the turret would be knocked off easily).
@export var turret_edge_margin := 150.0
## Spots closer than this to the bottom of the board (the player's deck) are skipped: figures there would shove the turret around.
@export var turret_deck_margin := 240.0
## An existing turret is only moved when a spot is this many times better.
@export var turret_replace_gain := 1.3
## Weight of simply being near the player's figures (a turret near them fires at them sooner).
@export var turret_near_player_weight := 0.5

@export_group("Accuracy")
## Aim error (degrees, either way) for an enemy whose FigureData accuracy is 0. At 1 it is perfect.
@export var max_aim_error_degrees := 20.0

@export_group("Decoy")
## Shieldon's Decoy upgrade: bonus for a shot that hits a Decoy Shieldon on the enemy's first turn (the AI also leaves its wall
## out of its predictions that turn, or all combat with Hidden Wall).
@export var decoy_target_bonus := 400.0

@export_group("Balance sims")
## Balance sims only (the PlayerBot sets these around its own calls and puts them back): an accuracy that replaces every
## figure's own (-1 = off) and a search tier that replaces the fight's (0 = off, 1 regular, 2 elite, 3 boss).
@export var accuracy_override := -1.0
@export var tier_override := 0

@export_group("Debug")
## Draw each enemy's chosen shot (red = attack, orange = via ally, yellow = reposition).
@export var debug_draw_shots := false:
	set(value):
		debug_draw_shots = value
		queue_redraw()

var _debug_shots: Array[Dictionary] = []
# Per choose_flick: the arena (for floor prediction), whether the floor changes paths, and Magnets.
var _arena: Arena
var _floor_on := false
var _bends := false
var _pull_sources: Array[Figure] = []
## The side the shooter being examined fights (the opposing team). The enemy AI always shoots at the player's side; the
## balance sims' PlayerBot reuses the same evaluation for the player's side, so nothing below hard-codes a team.
var _foe := Figure.Team.PLAYER
var _ignored_walls := {}  # shooter team -> RIDs of walls (a Decoy Shieldon's) its predictions leave out
var _cur_ignored: Array[RID] = []  # the walls left out for the shooter being examined
var _first_enemy_turn := false
var _self_penalty := 0.0  # the self-knock-off penalty for the enemy being examined
var _fast_slides := false  # skip the stepped simulation for secondary slides (explosion pushes, ally chains)
var _slide_cache := {}  # (figure, from, velocity) -> slide ratio, cleared each decision


func clear_debug() -> void:
	_debug_shots.clear()
	queue_redraw()


## Looks at every candidate enemy figure and returns the single best shot overall as
## {"enemy": Figure, "impulse": Vector2}, or {} if nobody has anything worth doing (pass).
## Real attacks beat repositioning, which beats passing; within a kind the higher score wins.
## Call from a physics-safe moment (it uses the physics space for shape casts).
## With `min_score` set (extra flicks), only attacks scoring at least that are considered.
func choose_flick(candidates: Array, players: Array[Figure], table: Rect2, max_force: float,
		min_score := -INF) -> Dictionary:
	var result := _choose_flick_core(candidates, players, table, max_force, min_score)
	# Spitter: spraying does not use its action, so a good spray comes before whatever it flicks.
	if not result.is_empty() and not result.has("spray_point") and not result.has("pin_only") and is_instance_valid(result.enemy) \
			and not result.enemy.ability.get_spray_stats(result.enemy).is_empty():
		var spray := _best_spray(result.enemy, players, table)
		if not spray.is_empty() and spray.score >= min_attack_score:
			result["spray_point"] = spray.point
			result["spray_seconds"] = spray.seconds
	return result


func _choose_flick_core(candidates: Array, players: Array[Figure], table: Rect2, max_force: float,
		min_score := -INF) -> Dictionary:
	_prepare()
	var best := {}
	var best_enemy: Figure = null
	var best_rank := 0.0
	var started := Time.get_ticks_msec()
	candidates = candidates.duplicate()
	candidates.shuffle()
	for enemy in candidates:
		if not best.is_empty() and Time.get_ticks_msec() - started > think_budget_ms:
			break
		var shot := _best_shot_for(enemy, players, table, max_force)
		if shot.kind == "pass":
			continue
		if not enemy.bummer_effect().is_empty():
			shot.score -= bummer_flick_penalty  # a flick would be taken over: only when nothing else is worth it
		if min_score > -INF and (shot.kind == "reposition" or shot.score < min_score):
			continue
		var rank := _shot_rank(shot) + _rarity_pick_bonus(enemy)
		if shot.kind != "reposition" and enemy.ability.get_flicks_per_turn(enemy) > 1:
			rank += multi_flick_pick_bonus  # Speedo: it flicks twice (or more) for this pick
		if best.is_empty() or rank > best_rank:
			best = shot
			best_enemy = enemy
			best_rank = rank
	if best.is_empty():
		return {}
	# Small random aim error: worse accuracy = bigger error.
	if best.kind == "shot":  # Blastoid fires at a point (aim error moves the point)
		var spread := randf_range(-_aim_error(best_enemy), _aim_error(best_enemy))
		var offset: Vector2 = (best.point - best_enemy.global_position).rotated(spread)
		return {"enemy": best_enemy, "shot_point": best_enemy.global_position + offset}
	if best.kind == "spray":  # Spitter sprays toward a point for a while
		var wobble := randf_range(-_aim_error(best_enemy), _aim_error(best_enemy))
		var spray_offset: Vector2 = (best.point - best_enemy.global_position).rotated(wobble)
		return {"enemy": best_enemy, "spray_point": best_enemy.global_position + spray_offset, "spray_seconds": best.seconds}
	if best.kind == "pin":  # Pinhead's whole action is placing the pin
		return {"enemy": best_enemy, "pin": best.pin, "pin_radius": best.pin_radius, "pin_only": true}
	var error := _aim_error(best_enemy)
	var target = best.get("target")
	if is_instance_valid(target):
		error += deg_to_rad(target.ability.get_incoming_aim_error_degrees(target))
	var direction: Vector2 = best.direction.rotated(randf_range(-error, error))
	_record_debug(best_enemy, best, best_enemy.global_position + direction * best.distance)
	var result := {"enemy": best_enemy, "impulse": direction * best.speed * best_enemy.mass}
	if best.has("pin"):  # a bank shot: the caller places this pin before the flick
		result["pin"] = best.pin
		result["pin_radius"] = best.pin_radius
	return result


## The `rarity_pick_bonus_*` of an enemy figure (0 for Grunts / unrated figures, boss fights, boss bodies, fixed-order encounters).
func _rarity_pick_bonus(enemy: Figure) -> float:
	if enemy.team != Figure.Team.ENEMY or enemy.data.boss_body or RunManager.encounter_fixed_order:
		return 0.0
	if RunManager.node != null and RunManager.node.type == MapNode.Type.BOSS:
		return 0.0
	var registry: FigureRegistry = RunManager.config.registry
	if registry == null or not registry.draftable.has(enemy.base_data):
		return 0.0
	match enemy.base_data.rarity:
		0: return rarity_pick_bonus_common
		1: return rarity_pick_bonus_uncommon
		_: return rarity_pick_bonus_rare


## Attacks (and ally shots) always outrank repositioning; the score breaks ties inside a kind.
func _shot_rank(shot: Dictionary) -> float:
	var tier := 0.0 if shot.kind == "reposition" else 1.0
	if shot.get("forced", false):
		tier = 2.0  # Friendly Fire: a shot at a figure in a player Bummer's aura goes before everything else
	return tier * 1000000.0 + shot.score


## Bummer's Turncoat: the shooter's TEAMMATES that stand inside an opposing Bummer's aura whose Bummer has Turncoat (or Friendly Fire).
func _turncoat_targets(enemy: Figure) -> Array[Figure]:
	var found: Array[Figure] = []
	for node in get_tree().get_nodes_in_group("figures"):
		var ally := node as Figure
		if ally == null or ally == enemy or ally.knocked_off or ally.team != enemy.team or ally.on_deck or ally.data.neutral:
			continue
		if int(ally.bummer_effect_at(ally.global_position).get("turncoat", 0)) >= 1:
			found.append(ally)
	return found


## Looks at the arena once per decision: is there anything on the floor that bends or speeds up a path,
## and which figures pull moving figures (Magnets)?
var _traitors: Array[Figure] = []  # teammates of the current shooter inside a player Bummer's aura with Turncoat (valid targets)
var _aggressive := false  # set by choose_aggressive_flick: no minimum score, but skip shots that clearly knock the shooter off


## An extra flick of a multi-flick figure (Speedo): the best attack whatever its score (else a reposition), skipping only
## shots that would clearly knock the shooter itself off. {} = pass.
func choose_aggressive_flick(shooter: Figure, players: Array[Figure], table: Rect2, max_force: float) -> Dictionary:
	_aggressive = true
	var result := _choose_flick_core([shooter], players, table, max_force)
	_aggressive = false
	return result


func _prepare() -> void:
	_arena = RunManager.combat.arena if RunManager.combat != null else null
	_first_enemy_turn = RunManager.combat != null and RunManager.combat._enemy_turns_taken <= 1
	_ignored_walls = {Figure.Team.PLAYER: [] as Array[RID], Figure.Team.ENEMY: [] as Array[RID]}
	_cur_ignored = []
	if _arena != null:
		for wall in _arena.shield_walls():
			if is_instance_valid(wall) and is_instance_valid(wall.owner_figure):
				for side in [Figure.Team.PLAYER, Figure.Team.ENEMY]:
					if _decoy_hides(side, wall.owner_figure):
						_ignored_walls[side].append(wall.get_rid())
	_pull_sources.clear()
	_slide_cache.clear()
	for node in get_tree().get_nodes_in_group("figures"):
		var figure := node as Figure
		if not figure.knocked_off and figure.ability.has_path_pull(figure):
			_pull_sources.append(figure)
	_bends = not _pull_sources.is_empty() or (_arena != null and _arena.has_bending_floor()) or _any_steering()
	_floor_on = _bends or (_arena != null and _arena.has_floor_effects())


## Does a Decoy Shieldon (`owner`) keep its wall out of the predictions of the `side` that shoots at it? Tier 3 always; tier 1 only on
## the enemy's first turn.
func _decoy_hides(side: int, owner_figure: Figure) -> bool:
	if owner_figure.team == side:
		return false
	var decoy := owner_figure.ability.get_ai_decoy(owner_figure)
	return not decoy.is_empty() and (decoy.hidden or (side == Figure.Team.ENEMY and _first_enemy_turn))


## Is `target` a Decoy Shieldon that the enemy AI prefers to shoot at right now (its first turn)?
func _decoy_target(side: int, target: Figure) -> bool:
	if target.team == side or side != Figure.Team.ENEMY or not _first_enemy_turn:
		return false
	return not target.ability.get_ai_decoy(target).is_empty()


## 1 regular, 2 elite (elite fights and elite-flagged enemies), 3 boss.
func _tier(enemy: Figure) -> int:
	if tier_override > 0:
		return tier_override
	var node := RunManager.node
	if node != null and node.type == MapNode.Type.BOSS:
		return 3
	if enemy.elite or (node != null and node.type == MapNode.Type.ELITE):
		return 2
	return 1


func _depth(tier: int) -> int:
	return [search_depth_regular, search_depth_elite, search_depth_boss][tier - 1]


func _combo_weight(tier: int) -> float:
	return [combo_weight_regular, combo_weight_elite, combo_weight_boss][tier - 1]


func _angle_offsets(depth: int) -> Array[float]:
	var list: Array[float] = angle_offsets_degrees.duplicate()
	if depth >= 2:
		list.append_array(fine_angle_offsets_degrees)
	if depth >= 3 or _bends:
		list.append_array(wide_angle_offsets_degrees)
	return list


func _power_levels(depth: int) -> Array[float]:
	var list: Array[float] = power_levels.duplicate()
	if depth >= 2:
		list.append_array(fine_power_levels)
	if depth >= 3:
		list.append_array(extra_power_levels)
	return list


## The best shot one enemy has: an attack if one scores above min_attack_score, otherwise a
## small safe reposition, otherwise a pass.
func _best_shot_for(enemy: Figure, players: Array[Figure], table: Rect2, max_force: float) -> Dictionary:
	var shape := CircleShape2D.new()
	shape.radius = enemy.radius
	_self_penalty = self_knock_off_penalty
	_traitors = _turncoat_targets(enemy)  # (Bummer Turncoat; empty without one)
	var all_out := enemy.ability.ai_all_out(enemy)  # Count Downula while unstoppable: nobody can knock him off
	if all_out:
		_self_penalty = 0.0
	var power := enemy.data.flick_power_multiplier * enemy.aura_flick_multiplier() * enemy.ability.get_flick_power_multiplier(enemy)
	var max_speed := max_force * power / enemy.mass
	var top_speed := minf(max_speed, reference_speed * power)
	_foe = _other_team(enemy.team)
	_cur_ignored = _ignored_walls.get(enemy.team, [] as Array[RID])
	var tier := _tier(enemy)
	var depth := _depth(tier)
	if all_out:
		depth = maxi(depth, 3)  # the widest search: fine and wide angles, extra power levels (big bank shots)
	var offsets := _angle_offsets(depth)
	var levels := _power_levels(depth)

	# Bomb Duo's Land Miner: while its Aggro-bom lives it only lays mines (across the player's lanes and around the bomb).
	var partner := _support_partner(enemy)
	if partner != null:
		var lay := _best_mine_lay(enemy, shape, players, table, enemy.ability.get_mine_stats(enemy), partner)
		if not lay.is_empty():
			return lay
		var wait := _choose_reposition(enemy, shape, players, table)
		return wait if not wait.is_empty() else {"kind": "pass", "score": 0.0}

	# Nunchucks: while the rope holds, aim the JOLT so the partner's swing sweeps toward player figures (and nobody is flung off).
	var nunchuck := enemy.ability.get_ai_nunchuck(enemy)
	if not nunchuck.is_empty():
		var jolt := _best_nunchuck_jolt(enemy, nunchuck, players, table, top_speed)
		if not jolt.is_empty():
			return jolt

	var best := {}
	# Bummer's Turncoat / Friendly Fire: teammates inside a player Bummer's aura are targets too (Friendly Fire: the FIRST choice).
	var target_lists: Array = []
	var priority: Array[Figure] = []
	for traitor in _traitors:
		if int(traitor.bummer_effect_at(traitor.global_position).get("turncoat", 0)) >= 2:
			priority.append(traitor)
	if not priority.is_empty():
		target_lists.append(priority)
	var general: Array[Figure] = players.duplicate()
	general.append_array(_traitors)
	target_lists.append(general)
	for list in target_lists:
		for target in list:
			var to_target: Vector2 = target.global_position - enemy.global_position
			if to_target.is_zero_approx():
				continue
			for offset in offsets:
				var direction := to_target.normalized().rotated(deg_to_rad(offset))
				for level in levels:
					var shot := _score_attack(enemy, shape, direction, level * top_speed, top_speed, players, table, tier)
					if _aggressive and not shot.is_empty() and shot.get("self_risk", 0.0) > multi_flick_max_self_risk:
						continue  # would clearly knock the shooter itself off
					if not shot.is_empty() and (best.is_empty() or shot.score > best.score):
						shot["target"] = target  # who it is aimed at (Lucky Charm adds aim error)
						best = shot
		if list == priority and not best.is_empty():
			best["forced"] = true  # Friendly Fire: a shot at one exists, so it is taken
			break

	# Lil' Slugger: flicks whose BAT SWEEP hits player figures (toward the edges) compete with its straight shots.
	var slugger := enemy.ability.get_ai_slugger(enemy)
	if not slugger.is_empty():
		var sweep := _best_slugger_sweep(enemy, slugger, players, table, top_speed)
		if not sweep.is_empty() and sweep.score >= min_attack_score and (best.is_empty() or sweep.score > best.score):
			best = sweep

	# The Collector's Eater: aim straight at a smaller teammate to eat it and grow.
	if enemy.ability.wants_ally_food(enemy):
		for node in get_tree().get_nodes_in_group("figures"):
			var food := node as Figure
			if food == null or food == enemy or food.team != enemy.team or food.knocked_off or food.radius >= enemy.radius or food.data.uneatable:
				continue
			var to_food := food.global_position - enemy.global_position
			if to_food.is_zero_approx():
				continue
			for level in levels:
				var shot := _score_attack(enemy, shape, to_food.normalized(), level * top_speed, top_speed, players, table, tier)
				if not shot.is_empty() and (best.is_empty() or shot.score > best.score):
					shot["target"] = food
					best = shot

	# Sneaky Bomber: stop on an empty spot next to player figures so the explosion catches them.
	var free_blast := _best_free_blast(enemy, shape, players, table, top_speed, tier)
	if not free_blast.is_empty() and free_blast.score >= min_attack_score and (best.is_empty() or free_blast.score > best.score):
		best = free_blast

	# Bank shots off a pin the enemy side has already placed (by any figure's own pin).
	if _arena != null:
		for pin in _arena.temp_pins_of(enemy.team):
			var bounce_radius: float = pin.radius + enemy.radius
			for target in players:
				var shot := _bank_shot_via(enemy, shape, pin.position, pin.radius, bounce_radius, target, table, top_speed, tier)
				if not shot.is_empty() and shot.score >= min_attack_score and (best.is_empty() or shot.score > best.score):
					shot.erase("pin")  # the pin is already there: nothing to place
					shot.erase("pin_radius")
					best = shot

	# Pinhead: placing a pin uses up its whole turn (it cannot flick too), so it only does so when another
	# enemy figure can bank a shot off that pin next.
	if enemy.ability.get_pin_radius(enemy) > 0.0 and not enemy.placed_this_turn:  # one pin per turn
		var setup := _best_pin_setup(enemy, players, table, max_force, tier)
		if not setup.is_empty() and setup.score >= min_attack_score and (best.is_empty() or setup.score > best.score):
			best = setup

	# Blastoid: its best tap-shot competes with its best flick, whichever scores higher is taken.
	if not enemy.ability.get_shot_stats(enemy).is_empty():
		var projectile := _best_projectile_shot(enemy, players, table)
		if not projectile.is_empty() and projectile.score >= min_attack_score \
				and (best.is_empty() or projectile.score > best.score):
			best = projectile

	# Cluster: tossing a clustling at a player figure (worth a share of the same shot).
	if not enemy.ability.get_toss_stats(enemy).is_empty():
		var toss := _best_toss(enemy, players, table)
		if not toss.is_empty() and toss.score >= min_attack_score and (best.is_empty() or toss.score > best.score):
			best = toss

	var hunting := _hunting_lone_target(enemy, players)
	if best.is_empty() or (best.score < min_attack_score and not ((_aggressive or hunting or all_out or best.get("forced", false)) and best.kind == "attack")):
		# A loose clustling with nothing better walks home to its cluster.
		var home := _rejoin_move(enemy)
		if not home.is_empty():
			return home
		var move := _choose_reposition(enemy, shape, players, table)
		if not move.is_empty():
			best = move
		elif best.is_empty() or best.score <= 0.0:
			best = {"kind": "pass", "score": 0.0}
			# Spitter with nothing to flick: a spray alone is still worth doing.
			if not enemy.ability.get_spray_stats(enemy).is_empty():
				var lone := _best_spray(enemy, players, table)
				if not lone.is_empty() and lone.score >= min_attack_score:
					best = lone
	return best


# --- Attacks -----------------------------------------------------------------

func _score_attack(enemy: Figure, shape: CircleShape2D, direction: Vector2, speed: float,
		max_speed: float, players: Array[Figure], table: Rect2, tier := 1) -> Dictionary:
	if _travel_distance(enemy, speed) < 1.0:
		return {}
	var hit := _shot_path(enemy, shape, direction, speed)
	if hit.is_empty() or hit.collider == null:
		return {}  # would not reach anything (or a wall or pin is in the way)
	var other: Figure = hit.collider
	var hit_distance: float = hit.distance
	var contact: Vector2 = hit.position
	var weight := _combo_weight(tier)

	# Predict the collision (masses, bounce, power) to see where both figures end up.
	var outcome := _predict_collision(enemy, other, hit.velocity, contact)
	var target_velocity: Vector2 = outcome.target
	var shooter_velocity: Vector2 = outcome.shooter

	var score := 0.0
	var kind := "attack"
	# What this shooter's own ability adds on impact (Bombo's explosion).
	var combo := 0.0
	var blast := enemy.ability.get_ai_blast(enemy)
	if not blast.is_empty() and blast.when == "hit":
		combo += _blast_value(contact, blast, enemy, null, players, table)
	combo += _aggro_value(enemy, direction, _travel_distance(enemy, speed), players, table)  # Aggro-bom
	if other.team == _foe or _traitors.has(other):  # (a Turncoat target counts like a player figure)
		var knocked_off := _leave_chance(other, other.global_position, target_velocity, table)
		var pushed_toward_edge := _push_progress(other, other.global_position, target_velocity, table)
		var edge_weight := shove_edge_multiplier if enemy.ability.cancels_rebound(enemy) else 1.0
		var kill_weight := bloodluster_kill_multiplier if enemy.ability.get_bloodlust_cap(enemy) > 0 else 1.0
		score = hit_player_bonus + kill_bonus * knocked_off * kill_weight + edge_bonus * edge_weight * pushed_toward_edge
		if kill_weight > 1.0:
			score += bloodluster_kill_bonus * knocked_off  # a kill earns a bonus flick
		score += enemy.ability.get_ai_kill_bonus(enemy) * knocked_off  # Scaler: every kill makes it stronger
		if other.ability.has_active_wall(other) and not _decoy_hides(enemy.team, other):
			score += shield_break_bonus  # moving a Shieldon drops its wall (unless the AI does not know about it)
		if _decoy_target(enemy.team, other):
			score += decoy_target_bonus  # Decoy: the first turn goes at Shieldon
		if other.is_doused():
			score += doused_target_bonus  # it takes extra knockback for a while
		# A shelled Duwall: cracking the shell is progress, and what is left of it is toughness.
		var shell := other.ability.get_shell_state(other)
		if not shell.is_empty():
			var shell_damage := other.ability.predict_shell_damage(other, enemy, hit.velocity.length())
			score += shell_crack_bonus * clampf(shell_damage / shell.remaining, 0.0, 1.0)
			if shell_damage >= shell.remaining:
				score += shell_break_bonus
			score -= shell_toughness_penalty * shell.remaining / shell.max
	else:
		# Hitting an ally can still pay: it may be shoved into a player figure (a bonk into a Mr Potential's Skull wearer),.
		var ally_value := 0.0
		var behind := _player_behind_ally(enemy, other, contact - enemy.global_position, players)
		if behind:
			ally_value = ally_strategic_factor * (hit_player_bonus \
					+ edge_bonus * _edge_factor(behind.global_position, hit.velocity.normalized(), table))
		ally_value = maxf(ally_value, _ally_chain_value(other, target_velocity, players, table) * weight)
		if enemy.ability.recharges_first_ally(enemy) and other.data.can_flick:
			ally_value += recharge_bonus  # Energizer: the friend can flick again
		# Shoving an ally out of a player Bummer's aura frees it (a flick of it would be taken over).
		if not other.bummer_effect().is_empty() and target_velocity.length() > other.stop_speed:
			var ally_end := other.global_position + target_velocity.normalized() * _travel_distance(other, target_velocity.length())
			if other.bummer_effect_at(ally_end).is_empty():
				ally_value += bummer_exit_bonus
		if ally_value > 0.0 or combo > 0.0:
			kind = "ally"
		score = ally_value if ally_value > 0.0 else -ally_hit_penalty
	# A figure that sets off its team's explosives when it hits (Bombo's Shrapnel): count their blasts.
	if enemy.ability.sets_off_team_explosives(enemy):
		combo += _team_detonation_value(enemy, players, table)
	score += combo * weight
	# Absorber: touching an unshrunk player figure shrinks it (smaller and lighter for the rest of the combat); hitting
	# an already shrunk one is easier to knock off.
	if other.team == _foe:
		if enemy.ability.shrinks_target(enemy, other):
			score += absorber_shrink_bonus * weight
		elif other.shrunk:
			score += shrunk_target_bonus
	# Rally: its flick sends each teammate toward that teammate's nearest player figure.
	score += _rally_value(enemy, table) * weight
	# Eater: touching a smaller figure eats it.
	if enemy.ability.eats_smaller(enemy) and other.radius < enemy.radius and not other.data.uneatable:
		if other.team == _foe:
			score += eater_eat_bonus
		elif enemy.ability.wants_ally_food(enemy):
			score += eater_feed_bonus + ally_hit_penalty  # cancels the generic ally-hit penalty: feeding is the plan
		else:
			score -= eater_ally_penalty
	# Goo Chain Glue Guy: a hit glues it to the target, and the chain can reach player figures close to the target.
	if other.team == _foe and enemy.ability.get_glue_chain_cap(enemy) > 2 and not other.is_glued():
		var room: int = enemy.ability.get_glue_chain_cap(enemy) - 2 - (enemy.glue_cluster().size() - 1)  # free slots after the target
		var joined := 0
		for player in players:
			if player != other and is_instance_valid(player) and not player.is_glued() and player.global_position.distance_to(other.global_position) <= glue_chain_reach + player.radius:
				joined += 1
		score += glue_chain_bonus * mini(joined, room) * weight

	# Player turrets fire during our turn: their pellets nudge a shooter in range; our own turrets help near the target.
	score -= turret_path_penalty * _turrets_covering(enemy.team, true, enemy.global_position, contact)
	score += turret_support_bonus * _turrets_covering(enemy.team, false, contact, other.global_position)
	# Passing through a player Alchemist's zone Douses our own figure.
	score -= zone_path_penalty * _zone_crossings(enemy, enemy.global_position, contact)
	if _arena != null:
		var their_team := _foe
		score -= juice_path_penalty * mini(_arena.juice_pieces_on_path(enemy.global_position, contact, enemy.radius, their_team), 3)
		if other.team != enemy.team and target_velocity.length() > other.stop_speed:  # pushing the target through our own juice
			var slide_end := other.global_position + target_velocity.normalized() * _travel_distance(other, target_velocity.length())
			score += juice_push_bonus * mini(_arena.juice_pieces_on_path(other.global_position, slide_end, other.radius, enemy.team), 3)
	# Ultimate Shieldon: where it ends up decides what its shield faces and which side is open.
	if _hunting_lone_target(enemy, players):
		if other.team == _foe:
			score += lone_target_bonus * weight  # the last figure: go for it
	else:
		score += _shield_position_value(enemy, contact, players, table) * weight * shield_attack_weight
		if not enemy.ability.get_ai_shield(enemy).is_empty():
			score += shield_attack_bonus * weight
	# Landmines: a path through a player mine sets it off under us; a player figure shoved across our mines is worth it;
	# a Land Miner's flick drops mines along the way (worth more across the player's flick lanes).
	score -= mine_path_penalty * mini(_mines_near_path(_other_team(enemy.team), enemy.global_position, contact), mine_count_cap)
	if other.team != enemy.team and target_velocity.length() > other.stop_speed:
		var mine_slide_end := other.global_position + target_velocity.normalized() * _travel_distance(other, target_velocity.length())
		score += mine_push_bonus * mini(_mines_near_path(enemy.team, other.global_position, mine_slide_end), mine_count_cap)
	score += _mine_lane_value(enemy, enemy.global_position, direction, minf(hit_distance, _travel_distance(enemy, speed))) * weight
	# Would the shooter itself slide off after the hit? (Light shooters bounce back off heavy targets.)
	var self_leave := _leave_chance(enemy, contact, shooter_velocity, table)
	score -= _self_penalty * self_leave
	# Aim error can make the shot miss, and a shooter that misses just keeps sliding. Count that risk.
	var to_other := other.global_position - enemy.global_position
	var miss_chance := 1.0 - _hit_chance(direction.angle_to(to_other), _aim_error(enemy),
			asin(clampf((enemy.radius + other.radius) / to_other.length(), 0.0, 1.0)))
	if miss_chance > 0.0:
		var miss_leave := _flight_leave_chance(enemy, enemy.global_position, direction * speed, table)
		score -= _self_penalty * miss_chance * miss_leave
		self_leave = clampf(self_leave + miss_chance * miss_leave, 0.0, 1.0)
	# Ending up inside a player Bummer's aura is bad; our own Bummer likes ending next to player figures.
	if not enemy.bummer_effect_at(contact).is_empty():
		score -= bummer_aura_penalty * weight
	score += _bummer_near_value(enemy) * _bummer_reach_count(enemy, contact, players)
	# The Expandler also loves hitting player figures near the open bottom edge (knock-offs there are real).
	var expandler := enemy.ability.get_ai_expandler(enemy)
	if not expandler.is_empty():
		var reach: float = expandler.bottom_reach
		var nearness := clampf(1.0 - (table.end.y - other.global_position.y - other.radius) / reach, 0.0, 1.0)
		score += expandler.bottom_bonus * nearness * weight
	# An enemy inside an ally's Crazy Man aura would rather stay there.
	if enemy.would_be_in_aura(enemy.global_position) and not enemy.would_be_in_aura(contact):
		score -= aura_leave_penalty * weight
	# Prefer the lowest power that gets the job done.
	score -= overpower_penalty * speed / max_speed

	return {"kind": kind, "score": score, "direction": direction, "speed": speed, "distance": hit_distance, "self_risk": self_leave}


## How many turrets (the opposing team's if `opposing`, otherwise `team`'s own) have the segment from `from` to
## `to` within range.
func _turrets_covering(team: int, opposing: bool, from: Vector2, to: Vector2) -> int:
	if _arena == null:
		return 0
	var side := (Figure.Team.PLAYER if team == Figure.Team.ENEMY else Figure.Team.ENEMY) if opposing else team
	var count := 0
	for turret in _arena.turrets_of(side):
		if Geometry2D.get_closest_point_to_segment(turret.position, from, to).distance_to(turret.position) <= turret.range:
			count += 1
	return count


func _other_team(team: int) -> int:
	return Figure.Team.PLAYER if team == Figure.Team.ENEMY else Figure.Team.ENEMY


## How many of `owner_team`'s landmines have their trigger radius touched by the path from `from` to `to`.
func _mines_near_path(owner_team: int, from: Vector2, to: Vector2) -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group("mines"):
		var mine := node as LandMine
		if mine != null and mine.team == owner_team \
				and Geometry2D.get_closest_point_to_segment(mine.global_position, from, to).distance_to(mine.global_position) <= mine.trigger_radius:
			count += 1
	return count


## Land Miner: the value of the mines a flick from `from` along `direction` would drop (one every `spacing` px, the first
## after `spacing`, up to `length` px): each is worth more the more player flick lanes pass near it, and a spot near a
## player figure counts as a lane.
func _mine_lane_value(enemy: Figure, from: Vector2, direction: Vector2, length: float) -> float:
	var stats := enemy.ability.get_mine_stats(enemy)
	if stats.is_empty():
		return 0.0
	var spacing: float = stats.spacing
	var reach: float = stats.trigger_radius + mine_lane_reach
	var players: Array[Figure] = []
	var allies: Array[Figure] = []
	for node in get_tree().get_nodes_in_group("figures"):
		var figure := node as Figure
		if figure.knocked_off:
			continue
		if figure.team == enemy.team:
			if figure != enemy:
				allies.append(figure)
		else:
			players.append(figure)
	var total := 0.0
	var k := 1
	while spacing * k <= length:
		var point := from + direction * spacing * k
		var lanes := 0
		for player in players:
			if player.global_position.distance_to(point) <= reach + 140.0:
				lanes += 1
			for ally in allies:
				if Geometry2D.get_closest_point_to_segment(point, player.global_position, ally.global_position).distance_to(point) <= reach:
					lanes += 1
		total += mine_lane_bonus * mini(lanes, 2)
		k += 1
	return total


## Land Miner: a longer flick that lays mines across the player's lanes (a candidate in the reposition choice). Free
## flights only; the path must be clear and the end safely on the table.
func _best_mine_lay(enemy: Figure, shape: CircleShape2D, players: Array[Figure], table: Rect2, stats: Dictionary,
		partner: Figure = null) -> Dictionary:
	var best := {}
	var best_score := -INF
	var safe_area := table.grow(-reposition_edge_margin)
	for i in 16:
		var direction := Vector2.from_angle(TAU * i / 16.0)
		for factor in [1.1, 2.1, 3.1]:
			var distance: float = stats.spacing * factor
			var speed := distance * enemy.linear_damp + enemy.stop_speed
			var end := _flight_end(enemy, enemy.global_position, direction * speed, table)
			if not safe_area.has_point(end):
				continue
			if not _first_hit(enemy, shape, direction, distance + 30.0).is_empty():
				continue
			var score := -_nearest_distance(end, players) + _mine_lane_value(enemy, enemy.global_position, direction, distance) \
					- mine_path_penalty * mini(_mines_near_path(_other_team(enemy.team), enemy.global_position, end), mine_count_cap) \
					- zone_path_penalty * _zone_crossings(enemy, enemy.global_position, end)
			if partner != null:
				score += _partner_mine_value(enemy.global_position, direction, stats.spacing, distance, partner)
			if score > best_score:
				best_score = score
				best = {"kind": "reposition", "score": score, "direction": direction, "speed": speed, "distance": distance}
	return best


## Bomb Duo's Land Miner (`support_partner`): the living allied Aggro-bom it lays mines for, or null (no partner left: it
## attacks like any enemy).
func _support_partner(enemy: Figure) -> Figure:
	if enemy.data.ability == null or not "support_partner" in enemy.ability or not enemy.ability.support_partner:
		return null
	if enemy.ability.get_mine_stats(enemy).is_empty():
		return null
	for node in get_tree().get_nodes_in_group("figures"):
		var ally := node as Figure
		if ally != null and ally != enemy and ally.team == enemy.team and not ally.knocked_off and ally.data.ability is AggroBomAbility:
			return ally
	return null


## Mines a lay flick would drop within `support_reach` of the partner (they guard it and the shots that come at it).
func _partner_mine_value(from: Vector2, direction: Vector2, spacing: float, length: float, partner: Figure) -> float:
	var total := 0.0
	var k := 1
	while spacing * k <= length:
		if (from + direction * spacing * k).distance_to(partner.global_position) <= support_reach:
			total += support_mine_bonus
		k += 1
	return total


## Wikka Wat: what the straight path from the figure's position along `direction` is worth over `distance` px: the first
## figure it would touch (a player figure: a hit with a knock-off chance and a bonus for a cluster around it; an ally: a
## penalty), minus a self knock-off risk if it ends off the table.
func _wikka_path_value(figure: Figure, direction: Vector2, distance: float, speed: float, table: Rect2) -> float:
	var best_along := INF
	var best: Figure = null
	for node in get_tree().get_nodes_in_group("figures"):
		var other := node as Figure
		if other == figure or other.knocked_off:
			continue
		var offset := other.global_position - figure.global_position
		var along := offset.dot(direction)
		if along <= 0.0 or along > distance + other.radius:
			continue
		if absf(offset.cross(direction)) <= figure.radius + other.radius and along < best_along:
			best_along = along
			best = other
	var value := 0.0
	if best != null:
		if best.team == figure.team:
			value = -ally_hit_penalty
		else:
			value = hit_player_bonus + kill_bonus * _leave_chance(best, best.global_position, direction * speed * 0.8, table)
			for player in get_tree().get_nodes_in_group("figures"):
				var near := player as Figure
				if near != best and not near.knocked_off and near.team == best.team \
						and near.global_position.distance_to(best.global_position) <= 220.0:
					value += 25.0  # a cluster
	var end := figure.global_position + direction * minf(distance, best_along if best != null else distance)
	if not table.grow(-figure.radius).has_point(end):
		value -= self_knock_off_penalty * 0.7
	return value


## Wikka Wat: the direction it should be reversed (or redirected, with Seek) to RIGHT NOW, or Vector2.ZERO to keep going.
## It reverses when the new path is clearly worth more than the current one (after missing, or to bounce back into a cluster).
func choose_wikka_reverse(figure: Figure, players: Array[Figure], table: Rect2) -> Vector2:
	var stats := figure.ability.get_reverse_stats(figure)
	var velocity := figure.linear_velocity
	var speed := velocity.length()
	if stats.is_empty() or speed < 1.0:
		return Vector2.ZERO
	var distance := _travel_distance(figure, speed)
	var current := _wikka_path_value(figure, velocity / speed, distance, speed, table)
	var best := Vector2.ZERO
	var best_value := current + wikka_reverse_margin
	var options: Array[Vector2] = [-velocity / speed]
	if stats.get("seek", false):  # Seek: toward each opponent in reach
		for player in players:
			if is_instance_valid(player) and not player.knocked_off and player.global_position.distance_to(figure.global_position) <= distance + player.radius:
				options.append((player.global_position - figure.global_position).normalized())
	# The reversed path is faster (x reverse_speed_multiplier, Scratch's bonus on top), so it also travels farther.
	var new_speed := speed * float(stats.get("speed_factor", 1.0))
	var new_distance := _travel_distance(figure, new_speed)
	for option in options:
		var value := _wikka_path_value(figure, option, new_distance, new_speed, table)
		if value > best_value:
			best_value = value
			best = option
	return best


## Nunchucks: tries jolts (24 directions x 3 powers), follows each with the real rope maths for `nunchuck_sim_seconds`
## (damping + `NunchuckRope.constrain`; the PARTNER is slidy for `swing_seconds`, then normal), and scores what the pair's paths do:
## player figures touched by either body (more for a faster swing and for a target near the edge), minus `self_knock_off_penalty`
## for any jolt whose swing arc takes either body outside the table shrunk by `nunchuck_arc_margin`. Returns an "attack" when something scores above `min_attack_score`, else the
## safest jolt that ends closer to the players ("reposition"), or {} if every jolt is unsafe.
func _best_nunchuck_jolt(enemy: Figure, info: Dictionary, players: Array[Figure], table: Rect2, top_speed: float) -> Dictionary:
	var partner: Figure = info.partner
	var arc_area := table.grow(-nunchuck_arc_margin)  # both bodies' whole swing must stay inside this
	var best := {}
	var best_safe := {}
	var dt := 1.0 / 30.0
	for k in 24:
		var direction := Vector2.from_angle(TAU * k / 24.0)
		for level in nunchuck_power_levels:
			var speed := top_speed * level
			var pa := enemy.global_position
			var va := direction * speed
			var pb := partner.global_position
			var vb := partner.linear_velocity
			var score := 0.0
			var unsafe := false
			var hit_ids := {}
			var steps := int(nunchuck_sim_seconds / dt)
			for i in steps:
				var v := NunchuckRope.constrain(pa, va, enemy.mass, pb, vb, partner.mass, info.length, info.stiffness, info.max_pull)
				va = v[0]
				vb = v[1]
				# The partner is SLIDY (almost no damping) for the swing, then back to normal; the flicker keeps its own damping.
				var partner_damp: float = info.slidy_damping if i * dt < info.swing_seconds else partner.linear_damp
				va *= maxf(1.0 - enemy.linear_damp * dt, 0.0)
				vb *= maxf(1.0 - partner_damp * dt, 0.0)
				pa += va * dt
				pb += vb * dt
				if not arc_area.has_point(pa) or not arc_area.has_point(pb):
					unsafe = true  # the swing arc leaves the table (or runs too close to its edge)
				for body in [[pa, va, enemy.radius], [pb, vb, partner.radius]]:
					for target in players:
						if not is_instance_valid(target) or target.knocked_off or hit_ids.has(target.get_instance_id()):
							continue
						if body[0].distance_to(target.global_position) < body[2] + target.radius + 6.0 and body[1].length() > 150.0:
							hit_ids[target.get_instance_id()] = true
							var speed_share := clampf(body[1].length() / 1200.0, 0.2, 1.0)
							var edge := clampf(1.0 - _edge_margin(target.global_position, table) / 400.0, 0.0, 1.0)
							score += hit_player_bonus * speed_share + kill_bonus * speed_share * edge + edge_bonus * edge * speed_share
			if unsafe:
				score -= self_knock_off_penalty
			score -= overpower_penalty * level
			var entry := {"kind": "attack", "score": score, "direction": direction, "speed": speed, "distance": speed / maxf(enemy.linear_damp, 0.1)}
			var end_near := _nearest_distance(pa, players)
			if not unsafe and (best_safe.is_empty() or end_near < best_safe.near):
				best_safe = {"kind": "reposition", "score": -1.0, "direction": direction, "speed": speed, "distance": entry.distance, "near": end_near}
			if best.is_empty() or score > best.score:
				best = entry
	if not best.is_empty() and best.score >= min_attack_score:
		return best
	if not best_safe.is_empty():
		best_safe.erase("near")
		return best_safe
	return {}


## Lil' Slugger: tries flicks (24 directions x `slugger_power_levels`) and follows each one with the real motion: the body slides
## with damping while the bat turns with the flick spin (`FigureAbility.get_ai_slugger`: it alternates direction each flick and dies
## away with the angular damp, zero once the body rests). Every player figure the bat passes scores like a hit, more when the bat's
## speed would carry it off the table (`_leave_chance`); a body that would leave the table is penalised. Returns the best as an
## "attack" ({} if nothing sweeps a figure).
func _best_slugger_sweep(enemy: Figure, info: Dictionary, players: Array[Figure], table: Rect2, top_speed: float) -> Dictionary:
	var best := {}
	var dt := 1.0 / 30.0
	var steps := int(slugger_sim_seconds / dt)
	var inside := table.grow(-enemy.radius * 0.5)
	for k in 24:
		var direction := Vector2.from_angle(TAU * k / 24.0)
		for level in slugger_power_levels:
			var speed: float = top_speed * level
			var position := enemy.global_position
			var velocity := direction * speed
			var angle := enemy.rotation
			var spin: float = info.flick_spin * info.next_sign
			var score := 0.0
			var unsafe := false
			var hit_ids := {}
			for i in steps:
				velocity *= maxf(1.0 - enemy.linear_damp * dt, 0.0)
				spin *= maxf(1.0 - info.spin_damp * dt, 0.0)
				if velocity.length() < enemy.stop_speed:
					break  # it rests: no more spin
				position += velocity * dt
				angle += spin * dt
				if not table.has_point(position):
					unsafe = true
					break
				for distance: float in [info.bat_start + 10.0, (info.bat_start + info.reach) / 2.0, info.reach - 10.0]:
					var arm: Vector2 = Vector2.from_angle(angle) * distance
					var tip: Vector2 = position + arm
					var bat_velocity: Vector2 = velocity + Vector2(-arm.y, arm.x) * spin
					for target in players:
						if not is_instance_valid(target) or target.knocked_off or hit_ids.has(target.get_instance_id()):
							continue
						if tip.distance_to(target.global_position) < info.bat_thickness / 2.0 + target.radius + 4.0 and bat_velocity.length() > 250.0:
							hit_ids[target.get_instance_id()] = true
							var push := bat_velocity * slugger_bat_transfer * target.data.knockback_taken_multiplier / maxf(target.mass, 0.3)
							var share := clampf(bat_velocity.length() / 1500.0, 0.2, 1.0)
							var chance := _leave_chance(target, target.global_position, push, table)
							var edge := clampf(1.0 - _edge_margin(target.global_position, table) / 400.0, 0.0, 1.0)
							score += hit_player_bonus * share + kill_bonus * chance + edge_bonus * edge * share
			if hit_ids.is_empty():
				continue
			if unsafe or not inside.has_point(position):
				score -= self_knock_off_penalty
			score -= overpower_penalty * level
			if best.is_empty() or score > best.score:
				best = {"kind": "attack", "score": score, "direction": direction, "speed": speed, "distance": speed / maxf(enemy.linear_damp, 0.1)}
	return best


## Ultimate Shieldon: how good it is to stand at `point`. Its shield will be raised turned so that its INTACT segments face
## the player figures (`plan_angle`: the nearest one first); every player figure that no intact segment would cover costs
## `shield_exposed_penalty` (so broken segments matter), and an open side pointing toward a far table edge earns a bonus.
## With every segment broken there is no shield any more and this is worth nothing.
## A Shieldon (or Ultimate Shieldon) whose opponent has exactly one figure left: it hunts that figure.
func _hunting_lone_target(enemy: Figure, players: Array[Figure]) -> bool:
	if not enemy.ability.ai_hunts_lone_target(enemy):
		return false
	var alive := 0
	for p in players:
		if is_instance_valid(p) and not p.knocked_off and p.team == _foe:
			alive += 1
	return alive == 1


func _shield_position_value(enemy: Figure, point: Vector2, players: Array[Figure], table: Rect2) -> float:
	var info := enemy.ability.get_ai_shield(enemy)
	if info.is_empty() or int(info.get("intact", 1)) <= 0:
		return 0.0
	var shield = info.get("ability")
	var positions: Array[Vector2] = []
	for player in players:
		if is_instance_valid(player) and not player.knocked_off:
			positions.append(player.global_position)
	if positions.is_empty():
		return 0.0
	var arc_angle: float = shield.plan_angle(point, enemy.team, positions)
	var value := 0.0
	for position in positions:
		if not shield.bearing_covered(arc_angle, (position - point).angle()):
			value -= shield_exposed_penalty
	var open_direction := -Vector2.from_angle(arc_angle)
	var edge := _distance_to_edge_along(point, open_direction, table)
	value += shield_far_edge_bonus * clampf(edge / 900.0, 0.0, 1.0)
	return value


## How far a ray from `point` along `direction` travels before leaving `table`.
func _distance_to_edge_along(point: Vector2, direction: Vector2, table: Rect2) -> float:
	var best := INF
	if absf(direction.x) > 0.001:
		best = minf(best, ((table.end.x if direction.x > 0.0 else table.position.x) - point.x) / direction.x)
	if absf(direction.y) > 0.001:
		best = minf(best, ((table.end.y if direction.y > 0.0 else table.position.y) - point.y) / direction.y)
	return maxf(best, 0.0)


## How many player Alchemist zones the straight path from `from` to `to` touches (our figure would be Doused).
func _zone_crossings(enemy: Figure, from: Vector2, to: Vector2) -> int:
	if _arena == null:
		return 0
	var count := 0
	for zone in _arena.zones_of(Figure.Team.PLAYER if enemy.team == Figure.Team.ENEMY else Figure.Team.ENEMY):
		var closest := Geometry2D.get_closest_point_to_segment(zone.position, from, to)
		if closest.distance_to(zone.position) <= zone.radius + enemy.radius:
			count += 1
	return count


## Aggro-bom: a shot that runs through enough figures (it needs `needed` minus the collisions it has already counted) sets off its big explosion where the last one is met, so it likes lines through clusters.
## The path is the straight line (deflections are not followed); allies in the way count as collisions too, and
## `_blast_value` already counts hurt allies against the shot.
func _aggro_value(enemy: Figure, direction: Vector2, distance: float, players: Array[Figure], table: Rect2) -> float:
	var info := enemy.ability.get_ai_aggro(enemy)
	if info.is_empty():
		return 0.0
	var need: int = maxi(info.needed - info.met, 1)
	var along_list: Array[float] = []
	for node in get_tree().get_nodes_in_group("figures"):
		var other := node as Figure
		if other == enemy or other.knocked_off:
			continue
		var offset := other.global_position - enemy.global_position
		var along := offset.dot(direction)
		if along < 0.0 or along > distance + other.radius:
			continue
		if absf(offset.cross(direction)) <= enemy.radius + other.radius:
			along_list.append(along)
	if along_list.size() < need:
		return 0.0
	along_list.sort()
	var center := enemy.global_position + direction * along_list[need - 1]
	return _blast_value(center, {"radius": info.radius, "force": info.force}, enemy, null, players, table)


## The enemy's aim error in radians (either way), from its accuracy.
func _aim_error(enemy: Figure) -> float:
	var accuracy := enemy.data.accuracy if accuracy_override < 0.0 else accuracy_override
	var degrees := (1.0 - accuracy) * max_aim_error_degrees
	if enemy.team == Figure.Team.ENEMY and RunManager.combat != null and not RunManager.relics.is_empty():
		degrees += RunManager.relic_enemy_aim_error(RunManager.combat)  # Smoke Screen
	return deg_to_rad(degrees)


## Chance (0 to 1) that a shot aimed `angle_off` radians away from the target's center still hits,
## given a random aim error of up to `error` either way and a target that is hit within
## `half_width` radians of its center.
func _hit_chance(angle_off: float, error: float, half_width: float) -> float:
	if error <= 0.0:
		return 1.0 if absf(angle_off) <= half_width else 0.0
	var overlap := minf(angle_off + error, half_width) - maxf(angle_off - error, -half_width)
	return clampf(overlap / (2.0 * error), 0.0, 1.0)


## Predicts a collision between the moving `shooter` (velocity `velocity` at `contact`, the
## position of its center when it touches) and a resting `target`. Elastic-collision maths along
## the line between the centers, with Godot's combined bounce and the figures' knockback
## multipliers. Returns the velocities both figures have right after: {shooter, target}.
func _predict_collision(shooter: Figure, target: Figure, velocity: Vector2, contact: Vector2) -> Dictionary:
	var normal := (target.global_position - contact).normalized()
	var closing := maxf(velocity.dot(normal), 0.0)
	var shooter_bounce := shooter.ability.get_flick_bounce(shooter)  # Pusher has none during its flick
	if shooter_bounce < 0.0:
		shooter_bounce = shooter.data.bounce
	var bounce := clampf(shooter_bounce + target.data.bounce, 0.0, 1.0)
	var shooter_mass := shooter.mass * shooter.ability.get_hit_mass_multiplier(shooter)  # Pusher hits heavier
	var total_mass := shooter_mass + target.mass
	var shooter_change := -(1.0 + bounce) * target.mass / total_mass * closing * normal
	var target_change := (1.0 + bounce) * shooter_mass / total_mass * closing * normal
	shooter_change *= shooter.data.knockback_taken_multiplier * shooter.ability.get_knockback_multiplier(shooter, target) \
			* shooter.aura_knockback_multiplier() * shooter.zone_knockback_multiplier()
	target_change *= target.data.knockback_taken_multiplier * target.ability.get_knockback_multiplier(target, shooter) \
			* target.aura_knockback_multiplier() * target.zone_knockback_multiplier()
	var shooter_after := velocity + shooter_change
	if shooter.ability.cancels_rebound(shooter):
		var along := shooter_after.dot(normal)
		if along < 0.0:
			shooter_after -= normal * along  # Pusher: no rebound, it stays put
	return {"shooter": shooter_after, "target": target_change}


## How far a figure at `from` moving at `velocity` slides, compared with the distance to the table
## edge in that direction (1 = just reaches it). Returns -1 if it is not moving.
func _slide_ratio(figure: Figure, from: Vector2, velocity: Vector2, table: Rect2) -> float:
	var speed := velocity.length()
	if speed <= figure.stop_speed:
		return -1.0
	# The same slide is asked about several times per shot (knock-off chance, edge push...).
	var key := [_fast_slides, figure.get_instance_id(), from.snapped(Vector2(6, 6)), velocity.snapped(Vector2(15, 15))]
	if _slide_cache.has(key):
		return _slide_cache[key]
	var ratio := _slide_ratio_uncached(figure, from, velocity, table, speed)
	_slide_cache[key] = ratio
	return ratio


func _slide_ratio_uncached(figure: Figure, from: Vector2, velocity: Vector2, table: Rect2, speed: float) -> float:
	if not _fast_slides and _path_affected(figure, from, velocity / speed, (speed - figure.stop_speed) / figure.linear_damp):
		# Follow the slide step by step: off the table anywhere along it = gone.
		var sim := _simulate_flight(figure, from, velocity)
		for point in sim.points:
			if not table.has_point(point):
				if _arena != null and _arena.edge_protected(point, table):
					return 0.5  # a Safety Net wall covers that edge: it stops there instead of falling off
				return 1.3
		var edge_now := _distance_to_edge(from, velocity / speed, table)
		if edge_now <= 0.0:
			return INF
		return minf(sim.length / edge_now, 0.69)
	var slide := (speed - figure.stop_speed) / figure.linear_damp
	var edge := _distance_to_edge(from, velocity / speed, table)
	if edge <= 0.0:
		return INF
	# A wall or pin in the way stops it going off the table (at least in this simple guess).
	if _blocked_by_arena(figure, from, velocity / speed, minf(slide, edge)):
		return minf(slide / edge, 0.5)
	return slide / edge


## 0 to 1: how likely the figure is to leave the table. Ramps up from sliding 70% of the way to
## the edge to sliding 120% of the way, since the prediction is only a guess.
func _leave_chance(figure: Figure, from: Vector2, velocity: Vector2, table: Rect2) -> float:
	return clampf((_slide_ratio(figure, from, velocity, table) - 0.7) / 0.5, 0.0, 1.0)


## Like _leave_chance, for a FREE flight (nothing is hit on the way). A figure that wraps around the
## table edge (Ghost, Wings) doesn't fall off the first time it crosses: it comes back in on the
## opposite side and keeps sliding, so only the last leg can knock it off.
func _flight_leave_chance(figure: Figure, from: Vector2, velocity: Vector2, table: Rect2) -> float:
	var flight := _simulate_wraps(figure, from, velocity, table)
	return _leave_chance(figure, flight.position, flight.velocity, table)


## Where a free flight ends up, counting wraps (the straight line if the figure can't wrap).
func _flight_end(figure: Figure, from: Vector2, velocity: Vector2, table: Rect2) -> Vector2:
	if figure.ability.get_wrap_count(figure) == 0 and velocity.length() > figure.stop_speed \
			and _path_affected(figure, from, velocity.normalized(), (velocity.length() - figure.stop_speed) / figure.linear_damp):
		var sim := _simulate_flight(figure, from, velocity)
		return sim.points[sim.points.size() - 1]
	var flight := _simulate_wraps(figure, from, velocity, table)
	var speed: float = flight.velocity.length()
	if speed <= figure.stop_speed:
		return flight.position
	return flight.position + flight.velocity / speed * ((speed - figure.stop_speed) / figure.linear_damp)


## Follows a straight free flight; each time it would cross the table edge and the figure has a wrap
## left, it re-enters on the opposite side. Returns the start of the last leg: {position, velocity}.
func _simulate_wraps(figure: Figure, from: Vector2, velocity: Vector2, table: Rect2) -> Dictionary:
	var pos := from
	var vel := velocity
	for i in figure.ability.get_wrap_count(figure):
		var speed := vel.length()
		if speed <= figure.stop_speed:
			break
		var direction := vel / speed
		var slide := (speed - figure.stop_speed) / figure.linear_damp
		var edge := _distance_to_edge(pos, direction, table)
		if slide < edge:
			break  # stops before the edge: nothing to wrap
		var exit_point := pos + direction * (edge + 1.0)  # just past the edge
		pos = Vector2(table.position.x + fposmod(exit_point.x - table.position.x, table.size.x),
				table.position.y + fposmod(exit_point.y - table.position.y, table.size.y))
		vel = direction * maxf(speed - figure.linear_damp * edge, 0.0)
	return {"position": pos, "velocity": vel}


## 0 to 1: how far toward the edge the figure ends up.
func _push_progress(figure: Figure, from: Vector2, velocity: Vector2, table: Rect2) -> float:
	return clampf(_slide_ratio(figure, from, velocity, table), 0.0, 1.0)


## An ally is a strategic target if it sits between the shooter and a player figure and is
## roughly lined up with it, so pushing the ally should shove it into that player figure.
func _player_behind_ally(shooter: Figure, ally: Figure, direction: Vector2, players: Array[Figure]) -> Figure:
	var tolerance := deg_to_rad(ally_align_degrees)
	var to_ally := ally.global_position - shooter.global_position
	for player in players:
		var to_player := player.global_position - shooter.global_position
		if to_player.length() <= to_ally.length():
			continue  # not behind the ally
		var ally_to_player := player.global_position - ally.global_position
		if absf(to_ally.angle_to(to_player)) <= tolerance and absf(direction.angle_to(ally_to_player)) <= tolerance:
			return player
	return null


# --- Paths, explosions and combos ---------------------------------------------

## The first thing a flick of `speed` along `direction` touches: {collider, distance, position, velocity}
## (position and velocity are the shooter's at that moment), or {} if nothing. A wall or pin gives a null
## collider. With floor effects on the board (patches, Juicer trails, magnets) the path is followed step by step
## so curves and speed-ups count; otherwise it is a straight line.
func _shot_path(shooter: Figure, shape: CircleShape2D, direction: Vector2, speed: float) -> Dictionary:
	var travel := _travel_distance(shooter, speed)
	if travel < 1.0:
		return {}
	if _path_affected(shooter, shooter.global_position, direction, travel):
		return _first_hit_along(shooter, shape, _simulate_flight(shooter, shooter.global_position, direction * speed))
	var hit := _first_hit(shooter, shape, direction, travel)
	if hit.is_empty():
		return {}
	var distance: float = hit.distance
	hit["position"] = shooter.global_position + direction * distance
	hit["velocity"] = direction * maxf(speed - shooter.linear_damp * distance, 0.0)
	return hit


## True while a figure that steers its own flight (Homing Homer) is on the table: wide aim offsets then make sense.
func _any_steering() -> bool:
	for node in get_tree().get_nodes_in_group("figures"):
		var figure := node as Figure
		if figure != null and not figure.knocked_off and figure.ability.steers_flight(figure):
			return true
	return false


## True if the floor (patches, trails, magnets) could change a straight slide of `length` px from `from`.
## A path that never comes near any of it is exactly the straight line, which is much cheaper to check.
func _path_affected(figure: Figure, from: Vector2, direction: Vector2, length: float) -> bool:
	if figure.ability.steers_flight(figure):
		return true  # Homing Homer: the path curves, follow it step by step
	if not _floor_on:
		return false
	var to := from + direction * length
	if _arena != null and _arena.floor_near_segment(from, to, figure.radius, figure.team):
		return true
	var samples := maxi(int(length / 60.0), 1)
	for source in _pull_sources:
		if source == figure:
			continue
		for i in samples + 1:
			if source.ability.get_path_pull(source, from.lerp(to, float(i) / samples), figure.team) != Vector2.ZERO:
				return true
	return false


## A free slide followed in small steps: the floor's push (patches, trails, magnet zones), Magnets'
## pull and damping. Returns {points, velocities, length}. Stops when the figure is slow.
func _simulate_flight(figure: Figure, from: Vector2, velocity: Vector2) -> Dictionary:
	var points := PackedVector2Array([from])
	var velocities := PackedVector2Array([velocity])
	var pos := from
	var vel := velocity
	var length := 0.0
	var damping := exp(-figure.linear_damp * sim_step)
	for i in sim_max_steps:
		if vel.length() <= figure.stop_speed:
			break
		if _arena != null:
			vel = _arena.predict_floor_velocity(pos, vel, sim_step, figure.team, figure.linear_damp)
		for source in _pull_sources:
			if source != figure:
				vel += source.ability.get_path_pull(source, pos, figure.team) * sim_step
		vel = figure.ability.steer_velocity(figure, pos, vel, sim_step)
		vel *= damping
		pos += vel * sim_step
		length += vel.length() * sim_step
		points.append(pos)
		velocities.append(vel)
	return {"points": points, "velocities": velocities, "length": length}


## Like _first_hit, but along a simulated path (segment by segment).
func _first_hit_along(shooter: Figure, shape: CircleShape2D, sim: Dictionary) -> Dictionary:
	var points: PackedVector2Array = sim.points
	var velocities: PackedVector2Array = sim.velocities
	var travelled := 0.0
	var i := 0
	while i < points.size() - 1:
		# Short steps are merged into chords of about 100px so there are fewer shape casts.
		var j := i + 1
		while j < points.size() - 1 and points[i].distance_to(points[j]) < 100.0:
			j += 1
		var segment := points[j] - points[i]
		var length := segment.length()
		if length >= 1.0:
			var hit := _first_hit(shooter, shape, segment / length, length, points[i], i == 0)
			if not hit.is_empty():
				var along: float = hit.distance
				var fraction := along / length
				hit["distance"] = travelled + along
				hit["position"] = points[i] + segment * fraction
				hit["velocity"] = velocities[i].lerp(velocities[j], fraction)
				return hit
			travelled += length
		i = j
	return {}


## How good an explosion at `center` is for the enemy side: every player figure it pushes scores like a hit
## (push strength, knock-off chance, edge push); allies it pushes count against it. `blast` is
## a get_ai_blast() dictionary; `source` (the exploding figure) and `spared` are not pushed.
func _blast_value(center: Vector2, blast: Dictionary, source: Figure, spared: Figure,
		players: Array[Figure], table: Rect2) -> float:
	var radius: float = blast.radius * RunManager.relic_explosion_multiplier(source.team)
	var force: float = blast.force * RunManager.explosion_force_multiplier()
	var total := 0.0
	_fast_slides = true
	for node in get_tree().get_nodes_in_group("figures"):
		var figure := node as Figure
		if figure == source or figure == spared or figure.knocked_off:
			continue
		if Figure.blast_immune(figure, source.team):
			continue
		var offset := figure.global_position - center
		var distance := offset.length()
		if distance >= radius:
			continue
		var push := (offset.normalized() if distance > 0.01 else Vector2.UP) * force * (1.0 - distance / radius)
		var change := push / figure.mass * figure.data.knockback_taken_multiplier \
				* figure.ability.get_explosion_multiplier(figure, source) \
				* figure.ability.get_knockback_multiplier(figure, source) * figure.aura_knockback_multiplier() * figure.zone_knockback_multiplier()
		var value := blast_hit_bonus * clampf(change.length() / 300.0, 0.0, 1.0) \
				+ kill_bonus * _leave_chance(figure, figure.global_position, change, table) \
				+ edge_bonus * _push_progress(figure, figure.global_position, change, table)
		if figure.team == _foe:
			var shell := figure.ability.get_shell_state(figure)
			if not shell.is_empty():
				value += shell_crack_bonus * clampf(push.length() * figure.ability.get_explosion_damage_multiplier(figure) * float(shell.get("explosion_scale", 1.0)) / shell.remaining, 0.0, 1.0)
			total += value
		else:
			total -= value * blast_ally_factor
	_fast_slides = false
	return total


## An ally that has just been hit and is sliding away at `velocity`: if it runs into a player figure, how
## good is that? (a Mr Potential's Skull wearer takes double knockback from teammates, so bonking it is a strong chain.)
func _ally_chain_value(ally: Figure, velocity: Vector2, players: Array[Figure], table: Rect2) -> float:
	var speed := velocity.length()
	if speed <= ally.stop_speed + 50.0:
		return 0.0
	var shape := CircleShape2D.new()
	shape.radius = ally.radius
	var hit := _shot_path(ally, shape, velocity / speed, speed)
	if hit.is_empty() or hit.collider == null or hit.collider.team != _foe:
		return 0.0
	var victim: Figure = hit.collider
	var outcome := _predict_collision(ally, victim, hit.velocity, hit.position)
	_fast_slides = true
	var value := hit_player_bonus \
			+ kill_bonus * _leave_chance(victim, victim.global_position, outcome.target, table) \
			+ edge_bonus * _push_progress(victim, victim.global_position, outcome.target, table)
	value -= self_knock_off_penalty * _leave_chance(ally, hit.position, outcome.shooter, table)
	_fast_slides = false
	return maxf(value, 0.0) * chain_confidence


## Sneaky Bomber: explodes where it stops if it touched nothing. Tries stopping spots just short of each
## player figure (and the middle of the group) and scores the explosion there.
func _best_free_blast(enemy: Figure, shape: CircleShape2D, players: Array[Figure], table: Rect2,
		top_speed: float, tier: int) -> Dictionary:
	var blast := enemy.ability.get_ai_blast(enemy)
	if blast.is_empty() or blast.when != "stop" or players.is_empty():
		return {}
	var spots: Array[Vector2] = []
	var middle := Vector2.ZERO
	for player in players:
		var to_player := player.global_position - enemy.global_position
		var gap := enemy.radius + player.radius + free_blast_gap
		if to_player.length() > gap + 60.0:
			spots.append(enemy.global_position + to_player.normalized() * (to_player.length() - gap))
		middle += player.global_position
	middle /= players.size()
	if players.size() > 1 and _nearest_distance(middle, players) > enemy.radius + 40.0:
		spots.append(middle)
	var weight := _combo_weight(tier)
	var best := {}
	for spot in spots:
		var distance := enemy.global_position.distance_to(spot)
		var speed := distance * enemy.linear_damp + enemy.stop_speed
		if speed > top_speed * 0.9:
			continue
		var direction := (spot - enemy.global_position) / distance
		if not _shot_path(enemy, shape, direction, speed).is_empty():
			continue  # it would touch something on the way: no free-flight explosion
		var end := _flight_end(enemy, enemy.global_position, direction * speed, table)
		if not table.grow(-enemy.radius).has_point(end):
			continue
		var score := _blast_value(end, blast, enemy, null, players, table) * weight
		score -= _self_penalty * _flight_leave_chance(enemy, enemy.global_position, direction * speed, table)
		score -= overpower_penalty * speed / top_speed
		if best.is_empty() or score > best.score:
			best = {"kind": "attack", "score": score, "direction": direction, "speed": speed, "distance": distance}
	return best


# --- Pinhead bank shots -------------------------------------------------------

## Where Pinhead should place its pin: the spot where another enemy figure's best bank shot off it (the
## usual mirror-bounce maths, `_bank_shot_via`) is worth the most. The result is a "pin" action, scored
## `pin_setup_factor` of that bank shot, since the shot itself only happens on a later flick.
func _best_pin_setup(pinhead: Figure, players: Array[Figure], table: Rect2, max_force: float, tier := 1) -> Dictionary:
	var shooters: Array[Figure] = []
	for node in pinhead.get_tree().get_nodes_in_group("figures"):
		var other := node as Figure
		if other != pinhead and not other.knocked_off and other.team == pinhead.team and other.data.can_flick \
				and not other.is_frozen() and not other.on_deck:
			shooters.append(other)
	if shooters.is_empty():
		return {}
	var spacing := bank_grid_spacing * 1.4 / (1.0 + 0.4 * (_depth(tier) - 1))
	var pin_radius := pinhead.ability.get_pin_radius(pinhead)
	var area := table.grow(-(pin_radius + 40.0))
	var space := pinhead.get_world_2d().direct_space_state
	var everyone := pinhead.get_tree().get_nodes_in_group("figures")
	var best := {}
	var started := Time.get_ticks_msec()
	var x := area.position.x
	while x <= area.end.x:
		var y := area.position.y
		while y <= area.end.y:
			var pin := Vector2(x, y)
			y += spacing
			if Time.get_ticks_msec() - started > think_budget_ms:
				return best
			if not _pin_spot_clear(pin, pin_radius, everyone):
				continue
			for shooter in shooters:
				var shape := CircleShape2D.new()
				shape.radius = shooter.radius
				var power := shooter.data.flick_power_multiplier * shooter.aura_flick_multiplier() * shooter.ability.get_flick_power_multiplier(shooter)
				var top_speed := minf(max_force * power / shooter.mass, reference_speed * power)
				for target in players:
					var shot := _bank_shot_via(shooter, shape, pin, pin_radius, pin_radius + shooter.radius, target, table, top_speed, tier)
					if not shot.is_empty() and (best.is_empty() or shot.score * pin_setup_factor > best.score):
						best = {"kind": "pin", "score": shot.score * pin_setup_factor, "pin": pin, "pin_radius": pin_radius}
		x += spacing
	# The spot must really be free of walls and other pins too (checked once, for the winner).
	if not best.is_empty() and not Arena.is_spot_free(space, table, best.pin, pin_radius):
		return {}
	return best


func _pin_spot_clear(pin: Vector2, pin_radius: float, everyone: Array) -> bool:
	for node in everyone:
		var figure := node as Figure
		if not figure.knocked_off and figure.global_position.distance_to(pin) < figure.radius + pin_radius + 12.0:
			return false
	return true


func _bank_shot_via(enemy: Figure, shape: CircleShape2D, pin: Vector2, pin_radius: float, bounce_radius: float,
		target: Figure, table: Rect2, top_speed: float, tier := 1) -> Dictionary:
	var start := enemy.global_position
	var goal := target.global_position
	# Contact normal n (from the pin toward the shooter at the bounce): it bisects "back to the
	# shooter" and "on to the target". A few rounds of refinement since the contact point depends on n.
	var normal := ((start - pin).normalized() + (goal - pin).normalized())
	if normal.length() < 0.2:
		return {}
	normal = normal.normalized()
	for i in 4:
		var contact_center := pin + normal * bounce_radius
		var bisector := (start - contact_center).normalized() + (goal - contact_center).normalized()
		if bisector.length() < 0.2:
			return {}
		normal = bisector.normalized()
	var bounce_at := pin + normal * bounce_radius
	var leg1 := start.distance_to(bounce_at)
	if leg1 < enemy.radius + 20.0:
		return {}
	var direction := (bounce_at - start) / leg1
	if direction.dot(normal) > -0.1:
		return {}  # would not arrive at the pin from outside
	var rebound := direction - 2.0 * direction.dot(normal) * normal  # mirror bounce
	var leg2 := bounce_at.distance_to(goal)
	if rebound.dot((goal - bounce_at) / leg2) < cos(deg_to_rad(4.0)):
		return {}
	# The lowest power that still arrives at the target with enough speed.
	var speed := 0.0
	var speed_after_pin := 0.0
	for level in power_levels:
		var v0 := level * top_speed
		var v1 := v0 - enemy.linear_damp * leg1
		if v1 <= enemy.stop_speed:
			continue
		var v2 := v1 * bank_pin_kick
		if v2 - enemy.linear_damp * leg2 >= bank_min_hit_speed:
			speed = v0
			speed_after_pin = v2
			break
	if speed == 0.0:
		return {}
	if not _first_hit(enemy, shape, direction, leg1).is_empty():
		return {}  # something is in the way of the first leg
	var reach := minf((speed_after_pin - enemy.stop_speed) / enemy.linear_damp, leg2 + target.radius * 2.0)
	var hit := _first_hit(enemy, shape, rebound, reach, bounce_at)
	if hit.is_empty() or hit.collider == null or hit.collider.team != _foe:
		return {}
	var other: Figure = hit.collider
	var hit_distance: float = hit.distance
	var hit_speed := maxf(speed_after_pin - enemy.linear_damp * hit_distance, 0.0)
	var contact := bounce_at + rebound * hit_distance
	var outcome := _predict_collision(enemy, other, rebound * hit_speed, contact)
	var knocked_off := _leave_chance(other, other.global_position, outcome.target, table)
	var pushed := _push_progress(other, other.global_position, outcome.target, table)
	var score := hit_player_bonus + kill_bonus * knocked_off + edge_bonus * pushed
	score -= _self_penalty * _leave_chance(enemy, contact, outcome.shooter, table)
	score -= bank_shot_penalty / _combo_weight(tier) + overpower_penalty * speed / top_speed
	return {"kind": "attack", "score": score, "direction": direction, "speed": speed, "distance": leg1,
			"pin": pin, "pin_radius": pin_radius, "target": other}


# --- Repositioning -----------------------------------------------------------

func _choose_reposition(enemy: Figure, shape: CircleShape2D, players: Array[Figure], table: Rect2) -> Dictionary:
	var best := {}
	var best_score := -INF
	var safe_area := table.grow(-reposition_edge_margin)
	var inside := table.grow(-enemy.radius)
	# An enemy already close to the edge can't end up inside the safe area with a short flick, so
	# for it any shot that gets clearly farther from the edge counts (it still must not fall off).
	var start_margin := _edge_margin(enemy.global_position, table)
	var near_edge := start_margin < reposition_edge_margin
	var speed := reposition_distance * enemy.linear_damp + enemy.stop_speed
	for i in 16:
		var direction := Vector2.from_angle(TAU * i / 16.0)
		var end := _flight_end(enemy, enemy.global_position, direction * speed, table)
		var end_margin := _edge_margin(end, table)
		if near_edge:
			if not inside.has_point(end) or end_margin < start_margin + 40.0:
				continue
		elif not safe_area.has_point(end):
			continue
		# A little extra length so we don't end up nearly touching something.
		if not _first_hit(enemy, shape, direction, reposition_distance + 30.0).is_empty():
			continue
		# Prefer ending up closer to the nearest player figure (and, near the edge, farther from it).
		var score := -_nearest_distance(end, players) - zone_path_penalty * _zone_crossings(enemy, enemy.global_position, end) \
				+ (0.0 if _hunting_lone_target(enemy, players) else _shield_position_value(enemy, end, players, table))
		if enemy.would_be_in_aura(end):
			score += aura_stay_bonus  # stay close to (or move into) an allied Crazy Man's aura
		# Do not move into a player Bummer's aura; our own Bummer likes ending next to player figures.
		if not enemy.bummer_effect_at(end).is_empty():
			score -= bummer_aura_penalty
		score += _bummer_near_value(enemy) * _bummer_reach_count(enemy, end, players)
		if near_edge:
			score += 2.0 * minf(end_margin, reposition_edge_margin)
		if score > best_score:
			best_score = score
			best = {"kind": "reposition", "score": score, "direction": direction,
					"speed": speed, "distance": reposition_distance}
	var mine_stats := enemy.ability.get_mine_stats(enemy)
	if not mine_stats.is_empty():  # Land Miner: a mine-laying flick across the player's lanes may beat a plain reposition
		var lay := _best_mine_lay(enemy, shape, players, table, mine_stats)
		if not lay.is_empty() and (best.is_empty() or lay.score > best_score):
			best = lay
			best_score = lay.score
	if best.is_empty() and near_edge:
		# Boxed in: a gentle flick straight toward the middle of the table is better than passing.
		var inward := (table.get_center() - enemy.global_position).normalized()
		best = {"kind": "reposition", "score": 0.0, "direction": inward,
				"speed": speed * 0.6, "distance": reposition_distance * 0.6}
	return best


## Distance from a point to the nearest table edge (negative outside the table).
func _edge_margin(pos: Vector2, table: Rect2) -> float:
	return minf(minf(pos.x - table.position.x, table.end.x - pos.x),
			minf(pos.y - table.position.y, table.end.y - pos.y))


# --- Prediction helpers ------------------------------------------------------

## How far a figure launched at `speed` slides before stopping.
func _travel_distance(figure: Figure, speed: float) -> float:
	return maxf(speed - figure.stop_speed, 0.0) / figure.linear_damp


## Sweeps the shooter's circle along `direction` for `length` px. Returns the first figure it
## would touch and how far the shooter travels to do so, or {} if the path is clear.
func _first_hit(shooter: Figure, shape: CircleShape2D, direction: Vector2, length: float,
		from := Vector2.INF, check_touching := true) -> Dictionary:
	if from == Vector2.INF:
		from = shooter.global_position  # (a bank shot's second leg starts at the pin)
	var space := shooter.get_world_2d().direct_space_state
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, from)
	query.motion = direction * length
	query.collision_mask = shooter.collision_mask
	var skipped: Array[RID] = [shooter.get_rid()]
	skipped.append_array(_cur_ignored)  # a Decoy Shieldon's wall is invisible to it
	query.exclude = skipped
	# A sweep misses figures that are already touching the shooter, so check those first: if the
	# shot pushes into one, it is hit right away.
	var touch_shape := CircleShape2D.new()
	touch_shape.radius = shooter.radius + TOUCH_MARGIN
	var touch_query := PhysicsShapeQueryParameters2D.new()
	touch_query.shape = touch_shape
	touch_query.transform = query.transform
	touch_query.collision_mask = query.collision_mask
	touch_query.exclude = query.exclude
	for result in (space.intersect_shape(touch_query, 8) if check_touching else []):
		var touching := result.collider as Figure
		if touching != null and direction.dot((touching.global_position - from).normalized()) > 0.05:
			return {"collider": touching, "distance": 0.0}
	var fractions := space.cast_motion(query)  # [safe, unsafe]; unsafe = 1 means nothing hit
	if fractions.size() < 2 or fractions[1] >= 1.0:
		return {}
	# Ask what is overlapping the shape where it first touches something.
	query.transform = Transform2D(0.0, from + direction * length * fractions[1])
	query.motion = Vector2.ZERO
	var best: Figure = null
	var best_distance := INF
	for result in space.intersect_shape(query, 8):
		var figure := result.collider as Figure
		if figure == null:
			continue
		var distance := from.distance_to(figure.global_position)
		if distance < best_distance:
			best = figure
			best_distance = distance
	# Nothing but a wall or pin there: report an obstacle (collider null) so callers can avoid it.
	return {"collider": best, "distance": length * fractions[0]}


## True if a wall or pin is in the way when `figure` slides `distance` px from `from`.
func _blocked_by_arena(figure: Figure, from: Vector2, direction: Vector2, distance: float) -> bool:
	if distance <= 0.0:
		return false
	var circle := CircleShape2D.new()
	circle.radius = figure.radius
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, from)
	query.motion = direction * distance
	query.collision_mask = Figure.LAYER_ARENA
	query.exclude = _cur_ignored
	var fractions := figure.get_world_2d().direct_space_state.cast_motion(query)
	return fractions.size() >= 2 and fractions[1] < 1.0


## Distance from `pos` to the table edge along `direction`.
func _distance_to_edge(pos: Vector2, direction: Vector2, table: Rect2) -> float:
	var tx := INF
	var ty := INF
	if direction.x > 0.0:
		tx = (table.end.x - pos.x) / direction.x
	elif direction.x < 0.0:
		tx = (table.position.x - pos.x) / direction.x
	if direction.y > 0.0:
		ty = (table.end.y - pos.y) / direction.y
	elif direction.y < 0.0:
		ty = (table.position.y - pos.y) / direction.y
	return maxf(minf(tx, ty), 0.0)


## 0 to 1: how close to the table edge a figure pushed along `direction` is.
func _edge_factor(pos: Vector2, direction: Vector2, table: Rect2) -> float:
	return clampf(1.0 - _distance_to_edge(pos, direction, table) / edge_reach, 0.0, 1.0)


func _nearest_distance(pos: Vector2, figures: Array[Figure]) -> float:
	var best := INF
	for figure in figures:
		best = minf(best, pos.distance_to(figure.global_position))
	return best


# --- Debug drawing -----------------------------------------------------------

func _record_debug(enemy: Figure, shot: Dictionary, end: Vector2) -> void:
	_debug_shots.append({"from": enemy.global_position, "to": end, "kind": shot.kind, "score": shot.score})
	queue_redraw()


func _draw() -> void:
	if not debug_draw_shots:
		return
	var colors := {
		"attack": Color(1.0, 0.2, 0.2), "ally": Color(1.0, 0.6, 0.1),
		"reposition": Color(1.0, 0.9, 0.2), "pass": Color(0.7, 0.7, 0.7),
	}
	for shot in _debug_shots:
		var color: Color = colors[shot.kind]
		draw_line(shot.from, shot.to, color, 6.0, true)
		draw_circle(shot.to, 14.0, color)
		draw_string(ThemeDB.fallback_font, shot.to + Vector2(20.0, -20.0), "%s %.0f" % [shot.kind, shot.score],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 32, color)


# --- Engineer turrets ---------------------------------------------------------------

## Where an enemy Engineer should put its turret: close to the lanes the player's flicks will travel
## (the lines from each player figure to each enemy figure), so pellets nudge or deflect them, and
## near the player's figures. Returns Vector2.INF if nothing beats the current turret by
## `turret_replace_gain` (or there is no free spot).
func choose_turret_spot(engineer: Figure, players: Array[Figure], enemies: Array[Figure], stats: Dictionary,
		arena_node: Arena, board_rect: Rect2, table: Rect2) -> Vector2:
	var lanes: Array[PackedVector2Array] = []
	for player in players:
		if not is_instance_valid(player) or player.knocked_off:
			continue
		for enemy in enemies:
			if is_instance_valid(enemy) and not enemy.knocked_off:
				lanes.append(PackedVector2Array([player.global_position, enemy.global_position]))
	var space := engineer.get_world_2d().direct_space_state
	var radius: float = stats.radius
	var current := arena_node.turret_of(engineer)  # (with two turrets: the first one)
	var best := Vector2.INF
	var best_score := 0.0
	var spot_area := board_rect.grow(-radius)
	var x := spot_area.position.x
	while x <= spot_area.end.x:
		var y := spot_area.position.y
		while y <= spot_area.end.y:
			var spot := Vector2(x, y)
			y += turret_grid_spacing
			if not table.grow(-turret_edge_margin).has_point(spot) or spot.y > board_rect.end.y - turret_deck_margin:
				continue
			if current != null and spot.distance_to(current.global_position) < radius * 2.0:
				continue  # (the turret's own body would block the check)
			if not Arena.is_spot_free(space, board_rect, spot, radius):
				continue
			var score := _turret_score(spot, lanes, players, stats)
			if score > best_score:
				best_score = score
				best = spot
		x += turret_grid_spacing
	if best == Vector2.INF:
		return Vector2.INF
	if current != null and best_score < _turret_score(current.global_position, lanes, players, stats) * turret_replace_gain:
		return Vector2.INF
	return best


func _turret_score(spot: Vector2, lanes: Array[PackedVector2Array], players: Array[Figure], stats: Dictionary) -> float:
	var score := 0.0
	for lane in lanes:
		var closest := Geometry2D.get_closest_point_to_segment(spot, lane[0], lane[1])
		var distance := spot.distance_to(closest)
		if distance >= turret_lane_gap and distance <= turret_cover_radius:
			score += 1.0 - 0.5 * (distance - turret_lane_gap) / (turret_cover_radius - turret_lane_gap)
	var reach: float = stats.range
	for player in players:
		if is_instance_valid(player) and not player.knocked_off and not player.on_deck:
			score += turret_near_player_weight * maxf(1.0 - spot.distance_to(player.global_position) / reach, 0.0)
	return score


# --- Bummer ---------------------------------------------------------------------------

## Score per player figure inside an enemy Bummer's aura at the end of a shot (the Expandler wants it more).
func _bummer_near_value(enemy: Figure) -> float:
	var expandler := enemy.ability.get_ai_expandler(enemy)
	return expandler.aura_bonus if not expandler.is_empty() else bummer_near_bonus


## How many player figures an enemy Bummer standing at `point` would have in its aura (0 if `enemy` is no Bummer).
func _bummer_reach_count(enemy: Figure, point: Vector2, players: Array[Figure]) -> int:
	var stats := enemy.ability.get_bummer_stats(enemy)
	if stats.is_empty():
		return 0
	var count := 0
	for player in players:
		if is_instance_valid(player) and not player.knocked_off \
				and point.distance_to(player.global_position) <= stats.radius + player.radius:
			count += 1
	return count


## A taken-over figure (inside an opposing Bummer's aura) flicks with INVERTED goals: the same shot
## evaluation, but a big score for knocking ITSELF off the table and for hitting, knocking off and shoving
## its own `allies`. Returns {enemy, impulse} (with the usual aim error), or {} if nothing can be tried.
func choose_takeover(figure: Figure, allies: Array[Figure], table: Rect2, max_force: float) -> Dictionary:
	_prepare()
	var shape := CircleShape2D.new()
	shape.radius = figure.radius
	var power := figure.data.flick_power_multiplier * figure.aura_flick_multiplier() * figure.ability.get_flick_power_multiplier(figure)
	var max_speed := max_force * power / figure.mass
	var top_speed := minf(max_speed, reference_speed * power)
	var directions: Array[Vector2] = []
	for ally in allies:
		var to_ally := ally.global_position - figure.global_position
		if to_ally.is_zero_approx():
			continue
		for offset in angle_offsets_degrees:
			directions.append(to_ally.normalized().rotated(deg_to_rad(offset)))
	for i in takeover_extra_directions:  # straight at the table edge, no allies needed
		directions.append(Vector2.from_angle(TAU * i / takeover_extra_directions))
	var bummers: Array[Dictionary] = []  # opposing Bummers: {position, reach} (a boss body runs away from them)
	if figure.data.boss_body:
		for node in get_tree().get_nodes_in_group("figures"):
			var other := node as Figure
			if other.knocked_off or other.team == figure.team:
				continue
			var stats := other.ability.get_bummer_stats(other)
			if not stats.is_empty():
				bummers.append({"position": other.global_position, "reach": stats.radius + figure.radius})
	var best := {}
	var boss: bool = figure.data.boss_body
	for direction in directions:
		for level in (takeover_boss_power_levels if boss else takeover_power_levels):
			var speed: float = level * top_speed * (takeover_boss_power_cap if boss else 1.0)
			var shot := _score_takeover(figure, shape, direction, speed, allies, table, bummers)
			if not shot.is_empty() and (best.is_empty() or shot.score > best.score):
				best = shot
	if boss and best.is_empty():
		return {"enemy": figure, "pass": true}  # no safe shot: the boss just passes
	if not boss and (best.is_empty() or best.score <= 0.0):
		# Nothing that avoids the Bummer and hurts anyone: it flicks itself straight off the nearest edge.
		var off := _edge_exit_shot(figure, shape, table, top_speed)
		if not off.is_empty():
			return off
		if best.is_empty():
			return {}
	var error := _aim_error(figure)
	var aimed: Vector2 = best.direction.rotated(randf_range(-error, error))
	if _is_bummer_of(figure, _shot_path(figure, shape, aimed, best.speed).get("collider")):
		aimed = best.direction  # (the aim error must not swing it onto the Bummer)
	return {"enemy": figure, "impulse": aimed * best.speed * figure.mass, "score": best.score}


## True if `body` is an opposing Bummer (the figure a taken-over flick must never touch).
func _is_bummer_of(figure: Figure, body) -> bool:
	var other := body as Figure
	return other != null and other != figure and not other.knocked_off and other.team != figure.team \
			and not other.ability.get_bummer_stats(other).is_empty()


## A flick that carries `figure` off the table by the nearest edge whose path does not touch the Bummer (the next nearest
## edge otherwise). Empty if the table is out of reach.
func _edge_exit_shot(figure: Figure, shape: CircleShape2D, table: Rect2, top_speed: float) -> Dictionary:
	var pos := figure.global_position
	var edges: Array[Dictionary] = [
		{"dir": Vector2.LEFT, "gap": pos.x - table.position.x},
		{"dir": Vector2.RIGHT, "gap": table.end.x - pos.x},
		{"dir": Vector2.UP, "gap": pos.y - table.position.y},
		{"dir": Vector2.DOWN, "gap": table.end.y - pos.y},
	]
	edges.sort_custom(func(a, b): return a.gap < b.gap)
	for edge in edges:
		var need: float = edge.gap + figure.radius + 40.0
		var speed := minf(need * figure.linear_damp + figure.stop_speed + 60.0, top_speed)
		if _travel_distance(figure, speed) < edge.gap + figure.radius * 0.5:
			continue  # too far for this edge
		var hit := _shot_path(figure, shape, edge.dir, speed)
		if _is_bummer_of(figure, hit.get("collider")):
			continue
		return {"enemy": figure, "impulse": edge.dir * speed * figure.mass, "score": 0.0, "edge_exit": true}
	return {}


func _score_takeover(figure: Figure, shape: CircleShape2D, direction: Vector2, speed: float,
		allies: Array[Figure], table: Rect2, bummers: Array[Dictionary] = []) -> Dictionary:
	if _travel_distance(figure, speed) < 1.0:
		return {}
	var boss := figure.data.boss_body
	var self_weight := -takeover_boss_self_penalty if boss else takeover_self_bonus  # a boss body must never fall
	var hit := _shot_path(figure, shape, direction, speed)
	if _is_bummer_of(figure, hit.get("collider")):
		return {}  # a taken-over figure never aims at or hits the Bummer
	var score := 0.0
	var end_point := figure.global_position
	if hit.is_empty() or hit.collider == null:
		# Nothing in the way: does the flight itself carry it off the table?
		score = self_weight * _flight_leave_chance(figure, figure.global_position, direction * speed, table)
		end_point = _flight_end(figure, figure.global_position, direction * speed, table)
	else:
		var other: Figure = hit.collider
		var outcome := _predict_collision(figure, other, hit.velocity, hit.position)
		score = self_weight * _leave_chance(figure, hit.position, outcome.shooter, table)
		end_point = hit.position
		if outcome.shooter.length() > figure.stop_speed:
			end_point += outcome.shooter.normalized() * _travel_distance(figure, outcome.shooter.length())
		if allies.has(other):
			var knocked_off := _leave_chance(other, other.global_position, outcome.target, table)
			var pushed := _push_progress(other, other.global_position, outcome.target, table)
			score += takeover_ally_hit_bonus + takeover_ally_kill_bonus * knocked_off + takeover_edge_bonus * pushed
	if boss and _edge_margin(end_point, table) < figure.radius * takeover_boss_edge_factor + takeover_boss_safety_margin:
		return {}  # a boss body only takes shots that end well inside the table
	if boss:  # run away from the Bummer(s), ideally out of the aura
		for bummer in bummers:
			var from_start: float = figure.global_position.distance_to(bummer.position)
			var from_end: float = end_point.distance_to(bummer.position)
			score += takeover_boss_escape_bonus * clampf((from_end - from_start) / 300.0, -1.0, 2.0)
			if from_end > bummer.reach:
				score += takeover_boss_exit_bonus
	return {"score": score, "direction": direction, "speed": speed}


## Rally: `rally_ally_bonus` per teammate whose aimed nudge heads at a player figure and keeps it on the table.
func _rally_value(enemy: Figure, table: Rect2) -> float:
	var speed := enemy.ability.get_rally_speed(enemy)
	if speed <= 0.0:
		return 0.0
	var total := 0.0
	for node in get_tree().get_nodes_in_group("figures"):
		var ally := node as Figure
		if ally == enemy or ally.knocked_off or ally.team != enemy.team:
			continue
		var direction := RallyAbility.nudge_direction(ally)
		var end := ally.global_position + direction * _travel_distance(ally, speed)
		if table.has_point(end):
			total += rally_ally_bonus
	return total


## Cluster: the best clustling toss. Each player figure in reach is a target; the toss is scored like a hit by a
## light piece (the target's push toward the edge and its chance of going off), times `toss_factor`.
func _best_toss(enemy: Figure, players: Array[Figure], table: Rect2) -> Dictionary:
	var stats := enemy.ability.get_toss_stats(enemy)
	if not stats.get("can", false):
		return {}
	var piece: FigureData = stats.piece
	var shape := CircleShape2D.new()
	shape.radius = piece.radius
	var speed: float = stats.speed
	var best := {}
	for target in players:
		var to_target := target.global_position - enemy.global_position
		if to_target.is_zero_approx():
			continue
		var direction := to_target.normalized()
		var hit := _shot_path(enemy, shape, direction, speed)
		if hit.is_empty() or hit.collider != target:
			continue
		# An elastic hit by the light piece: the target leaves with 2m/(m+M) of the piece's speed at contact.
		var contact_speed: float = hit.velocity.length()
		var push := contact_speed * 2.0 * piece.mass / (piece.mass + target.mass)
		var velocity := direction * push
		var score := hit_player_bonus * 0.5 \
				+ kill_bonus * _leave_chance(target, target.global_position, velocity, table) \
				+ edge_bonus * _push_progress(target, target.global_position, velocity, table)
		score *= toss_factor
		if best.is_empty() or score > best.score:
			best = {"kind": "shot", "score": score, "point": enemy.global_position + direction * 300.0}
	return best


## Spitter: spray the player figure that ends up closest to going off. The stream pushes with a steady force
## F = drops/s x impulse for `seconds` (damping limits the speed); then the figure slides on.
func _best_spray(enemy: Figure, players: Array[Figure], table: Rect2) -> Dictionary:
	var stats := enemy.ability.get_spray_stats(enemy)
	if stats.water < spray_min_water:
		return {}
	var seconds := minf(stats.water, RunManager.combat.enemy_spray_seconds if RunManager.combat != null else 1.6)
	var force: float = stats.drops_per_second * stats.impulse
	var best := {}
	for target in players:
		var to_target := target.global_position - enemy.global_position
		var gap := to_target.length() - enemy.radius - target.radius
		if gap > stats.range * 0.9 or to_target.is_zero_approx():
			continue
		var direction := to_target.normalized()
		var damp := maxf(target.linear_damp, 0.1)
		var terminal := force * target.data.knockback_taken_multiplier / (target.mass * damp)
		var end_speed := terminal * (1.0 - exp(-damp * seconds))
		var during := terminal * (seconds - (1.0 - exp(-damp * seconds)) / damp)
		var in_range := maxf(stats.range - maxf(gap, 0.0), 0.0)  # the stream stops pushing once the figure is out of range
		if during > in_range:
			end_speed *= in_range / maxf(during, 1.0)
			during = in_range
		var slide := during + end_speed / damp
		var velocity := direction * (slide * damp + target.stop_speed)  # (the same maths as a flick that slides this far)
		var score := (hit_player_bonus * 0.25 \
				+ kill_bonus * _leave_chance(target, target.global_position, velocity, table) \
				+ edge_bonus * _push_progress(target, target.global_position, velocity, table)) * spray_factor
		if best.is_empty() or score > best.score:
			best = {"kind": "spray", "score": score, "point": target.global_position, "seconds": seconds}
	return best


## A loose clustling walks back to its cluster when nothing better is on: a flick that slides it into the cluster.
func _rejoin_move(enemy: Figure) -> Dictionary:
	var home := enemy.ability.get_rejoin_target(enemy)
	if home == null:
		return {}
	var to_home := home.global_position - enemy.global_position
	var distance := to_home.length() - enemy.radius - home.radius
	if distance < 5.0 or distance > rejoin_max_distance:
		return {}
	var speed := (distance + 20.0) * enemy.linear_damp + enemy.stop_speed
	return {"kind": "reposition", "score": 1.0, "direction": to_home.normalized(), "speed": speed, "distance": distance + 20.0}


## The blasts of the other explosive figures on `enemy`'s team (set off by a hit, Bombo's Shrapnel), scored as usual.
func _team_detonation_value(enemy: Figure, players: Array[Figure], table: Rect2) -> float:
	var registry := RunManager.config.registry if RunManager.config != null else null
	if registry == null:
		return 0.0
	var total := 0.0
	for node in get_tree().get_nodes_in_group("figures"):
		var other := node as Figure
		if other == enemy or other.knocked_off or other.team != enemy.team or other.on_deck:
			continue
		if not registry.is_explosive(other.base_data):
			continue
		var blast := other.ability.get_ai_blast(other)
		if blast.is_empty():
			continue
		var stats: Dictionary = other.ability.get_shot_stats(other)
		if not stats.is_empty():
			# Blastoid: being set off means a rocket at the nearest player figure(s), not a blast where it stands.
			var targets := BlastoidAbility.nearest_opponents(other, int(stats.get("rockets", 1)))
			for i in int(stats.get("rockets", 1)):
				if not targets.is_empty():
					total += _blast_value(targets[mini(i, targets.size() - 1)].global_position, blast, other, null, players, table)
		else:
			total += _blast_value(other.global_position, blast, other, null, players, table)
	return total


# --- Blastoid and Alchemist ----------------------------------------------------------------

## Blastoid: the best spot to tap. Aim points are every player figure plus the middle of each close pair (a blast
## there catches both). The projectile is cast to see what it hits first (it bursts there) or, if nothing is in the
## way, at the aim point (capped at its range). Scored by the blast (pushes, knock-offs, our own figures hurt), a
## bonus for a direct hit 
func _best_projectile_shot(enemy: Figure, players: Array[Figure], table: Rect2) -> Dictionary:
	var proj := enemy.ability.get_shot_stats(enemy)
	var shape := CircleShape2D.new()
	shape.radius = proj.radius
	var blast := {"radius": proj.blast_radius, "force": proj.blast_force}
	var start_gap: float = enemy.radius + proj.radius + 4.0  # where the projectile appears
	var aim_points: Array[Vector2] = []
	for i in players.size():
		aim_points.append(players[i].global_position)
		for j in range(i + 1, players.size()):
			if players[i].global_position.distance_to(players[j].global_position) < proj.blast_radius * 1.6:
				aim_points.append((players[i].global_position + players[j].global_position) * 0.5)
	var best := {}
	for point in aim_points:
		var offset := point - enemy.global_position
		var wanted := offset.length()
		if wanted < start_gap:
			continue
		var direction := offset.normalized()
		var hit := _first_hit(enemy, shape, direction, wanted + start_gap, Vector2.INF, false)
		var reach := wanted
		var direct := false
		if not hit.is_empty():
			reach = clampf(hit.distance, start_gap, wanted)
			direct = hit.collider != null and hit.collider.team == _foe
		var center: Vector2 = enemy.global_position + direction * reach
		var score := _blast_value(center, blast, enemy, null, players, table)
		if direct:
			score += blastoid_hit_bonus
		if best.is_empty() or score > best.score:
			best = {"kind": "shot", "score": score, "point": enemy.global_position + direction * reach}
	return best


## Alchemist: the empty spot where a debuff zone would catch the most player figures (nearer its middle counts
## more). Only worth it if clearly better than what our existing zone already covers.
## Where an enemy Alchemist should put its zone this turn (Vector2.INF = keep the current one / nowhere good).
func choose_zone_spot(enemy: Figure, players: Array[Figure]) -> Vector2:
	_prepare()
	var setup := _best_zone_setup(enemy, players)
	return setup.zone if not setup.is_empty() else Vector2.INF


func _best_zone_setup(enemy: Figure, players: Array[Figure]) -> Dictionary:
	var stats := enemy.ability.get_zone_stats(enemy)
	var combat = RunManager.combat
	if combat == null:
		return {}
	var board_rect: Rect2 = combat.board.board_rect
	var space := enemy.get_world_2d().direct_space_state
	var current := 0.0
	for zone in _arena.zones_of(enemy.team) if _arena != null else []:
		current = maxf(current, _zone_coverage(zone.position, zone.radius, players))
	var best := {}
	var area := board_rect.grow(-40.0)
	var x := area.position.x
	while x <= area.end.x:
		var y := area.position.y
		while y <= area.end.y:
			var spot := Vector2(x, y)
			y += zone_grid_spacing
			var coverage := _zone_coverage(spot, stats.radius, players)
			if coverage <= current * 1.3 or coverage <= 0.0:
				continue
			if not Arena.is_spot_free(space, board_rect, spot, 30.0):
				continue
			if best.is_empty() or coverage > best.coverage:
				best = {"kind": "zone", "score": coverage * zone_value_per_figure, "coverage": coverage,
						"zone": spot, "zone_stats": stats}
		x += zone_grid_spacing
	return best


func _zone_coverage(center: Vector2, radius: float, players: Array[Figure]) -> float:
	var total := 0.0
	for player in players:
		if is_instance_valid(player) and not player.knocked_off:
			var distance := center.distance_to(player.global_position)
			if distance <= radius:
				total += 1.0 - 0.3 * distance / radius
	return total
