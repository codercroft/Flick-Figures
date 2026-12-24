extends Node
## Autoload: holds the state of the current run (deck, which combat, which boss) and builds
## each combat's enemy lineup. Scenes read from it and call its functions; it never touches scenes.

## The run rules. Loaded in _ready(), NOT preloaded: a preload here makes RunManager's script wait for
## run_config.tres, which loads the shop/relic/power scripts, which read RunManager.config. In an exported
## build that cycle fails ("Could not resolve external class member config"), the shop's item types
## don't load and the shop comes up empty.
var config: RunConfig

var deck: Array[FigureData] = []
## The equipment item on each deck figure (same slots as `deck`; null = none).
var deck_equipment: Array[EquipmentData] = []
## Equipment the player holds but has not attached to a figure yet.
var equipment_inventory: Array[EquipmentData] = []
## The toy finish and the figure-specific upgrade on each deck figure (same slots as `deck`).
## They belong to the figure: replacing the figure removes them.
var deck_finish: Array[FinishData] = []
## Per slot: the equipment is permanently attached (Gear Man): it cannot be unequipped, swapped or replaced. Padded lazily (see _sync_flags).
var deck_locked: Array[bool] = []
## The second equipment item of each figure (Two Handed). Padded by _sync_flags like deck_locked.
var deck_equipment2: Array[EquipmentData] = []
## Battle Hardened: knockback dealt each figure has gained (0.02 = +2%), per deck slot.
var deck_hardened: Array[float] = []
## Scaler growth per deck slot {kills, power, mass, knock} (see Figure.growth), parallel to `deck`, padded by _sync_flags.
var deck_scaler: Array[Dictionary] = []
## Scaler's Team Player path: run-wide flat bonuses for EVERY player figure (flick power, knockback dealt), kept for the run.
## Upgradler: squad flicks counted toward the next permanent upgrade, his own kills (Soul Harvest), squad kills (Collective Soul
## Harvest) and the permanent upgrades earned but not yet taken (resolved on the reward screen after a combat). Saved with the run.
## RESET BUTTON (the base game only, below `AscensionConfig.level_training`): once per run the current combat can be restarted from its
## very beginning. `combat_snapshot` is every RunManager value as it was when the fight started (taken by Main._ready);
## `restart_combat` puts it back and `resuming_snapshot` stops the reloaded fight from taking a new one.
var reset_used := false
var combat_snapshot := {}
var resuming_snapshot := false
const SNAPSHOT_SKIP := ["combat", "combat_snapshot", "resuming_snapshot", "reset_used", "config", "counter_pop", "counter_flash"]
var upgradler_deaths := 0
var upgradler_kills := 0
var upgradler_squad_kills := 0
## When each Upgradler counter last ticked / triggered (kind -> msec), for the pop and flash of UpgradlerBadge. Not saved.
var counter_pop := {}
var counter_flash := {}
var upgrade_grants := 0
## Coup de Grace (equipment): deck slots whose wearer made the final kill and rolled a level-up; each becomes an Upgrade step of the rewards.
var coup_slots: Array[int] = []
var team_power_bonus := 0.0
var team_knock_bonus := 0.0
## Clean Sheet: the next figure reward offers one extra choice, guaranteed Rare.
var clean_sheet_rare := false
var power_drop_chance := 0.25  # hidden per-run drop counters (RewardConfig.drop_*), saved with the run
var equipment_drop_chance := 0.25
## Per slot: Bruised (-flick power) for the next combat only (The Duelist's loss).
var deck_bruised: Array[bool] = []
var deck_upgrade: Array[Vector2i] = []  # per slot: (path, tier): path -1 = none yet, 0 / 1 = path A / B, tier 0-3
## (path, tier) of an unupgraded figure.
const NO_UPGRADE := Vector2i(-1, 0)
## Which act the run is in (0 = act 1). A run is config.acts acts, each with its own map and boss.
var act := 0
## The boss of each act (different bosses, picked when the run starts).
var act_bosses: Array[BossData] = []
## This act's boss.
var boss: BossData
## This act's branching map.
var map: ActMap
## The map node last finished (-1 = still at the start of the act).
var current_node := -1
## The map node being played right now (combat, shop...), or null while on the map.
var node: MapNode
## The enemies for the current combat, and which of them are "elite" (stronger).
var enemies: Array[FigureData] = []
var enemy_elite: Array[bool] = []
## Named encounter (elite fights): its name, shown at the start of combat, and each enemy's own
## stat boosts (parallel to `enemies`; {} = none).
var encounter_name := ""
var enemy_boosts: Array[Dictionary] = []
## Where each enemy starts in board space (parallel to `enemies`; Vector2.INF = the default spread-out row).
var enemy_positions: Array[Vector2] = []
## The arena the current encounter asks for (null = random), and the regular encounters used this run.
var encounter_arena: ArenaData
var used_encounters: Array[EncounterData] = []
## Elite fights this run has won, oldest first (the last one is never offered again right away; unfought ones are preferred).
var fought_elites: Array[EncounterData] = []
## The named encounter the current combat was built from (null for random lineups and bosses); recorded in `fought_elites` when an elite is won.
var current_encounter: EncounterData
## Map events: the one being played, and the ones already seen this run (no repeats where possible).
var event: EventData
var used_events: Array[EventData] = []
## Shrine to Tian Tian progress added this run: PENDING until the act's boss is beaten (then it locks into the profile meter, TianShrine).
var shrine_pending := 0
## Minigame penalty: set by an event or minigame. The NEXT combat entered is harder (+1 Grunt or one enemy
## gets compatible gear), then the flag clears. `penalty_text` says what happened (shown in the combat banner).
## The first combat of a run is always 4 Grunts (no encounter); this is set once it has been entered.
var first_combat_played := false
## THE HAT MAN (stranger event, act 2): 0 = not met, 1 = hostile for the rest of act 2 (an independent figure in every regular
## fight), 2 = your ally in act 3 (regular fights and elites, never bosses). Saved with the run.
const HAT_NONE := 0
const HAT_HOSTILE := 1
const HAT_ALLY := 2
var hat_man := HAT_NONE
## Line-up signature of the last fight won (`_lineup_signature()`); the next combat or elite is never built with the same one.
var last_fight_signature := ""
## Encounters rejected while re-rolling a repeat (cleared when a node is entered), and the re-roll count.
var _rejected_encounters: Array[EncounterData] = []
var _lineup_retries := 0
## Regular combats started this run (the first act-1 ones are the easy start).
var regular_combats_played := 0
## True while building the lineup of an easy-start combat (act 1, one of the first regular combats).
var easy_start := false
var minigame_penalty := false
## True while the current combat is a penalty fight (harder after a lost minigame): its rewards are better.
var harder_fight := false
## The note the reward screen shows about that bonus ("" = none).
var harder_note := ""
## What a minigame paid out, shown on the reward screen that follows it.
var event_reward_text := ""
var penalty_text := ""
## Finishes, equipment and upgrades each enemy carries (parallel to `enemies`): {finish, equipment, upgrade}.
var enemy_gear: Array[Dictionary] = []
## Equipment an encounter forces onto an enemy (parallel to `enemies`, null = roll as usual).
var enemy_forced_equipment: Array[EquipmentData] = []
## A finish / upgrade an encounter forces onto an enemy (parallel to `enemies`, null = none).
var enemy_forced_finish: Array[FinishData] = []
var enemy_forced_upgrade: Array[Vector2i] = []
## True while the current combat is an elite encounter, and the relics the enemy side carries in it (act 3 elites).
var elite_encounter := false
var enemy_relics: Array[RelicData] = []
## The Ascension level of this run (0 = the flat base game; see AscensionConfig). Each level includes the lower ones.
var ascension := 0
## Sandbox mode only (SandboxSetup): force this encounter instead of picking one.
var sandbox_encounter: EncounterData
## Ascension 10: the second act 3 boss fight is on (after the first boss was beaten).
var in_second_boss := false
## Set by end_run when winning unlocked a new Ascension level (-1 = none).
var newly_unlocked_level := -1
## The Mad Creator's floor-space summons for this fight (Ascension 8 swaps the Grunt for a Bombo).
var boss_summons: Array[FigureData] = []
## Fat Man's fight: player hits needed on the stomach (BossData.fat_man_hits, +3 from Boss Upgrades).
var fat_man_hits_needed := 7
## The Expandler's glass: hits each panel needs this fight (BossData.glass_hits, +1 from Boss Upgrades).
var glass_hits_needed := 3
## Fat Man's phase 2: Lil' Slugger's flicks per turn this fight.
var phase_two_deaths_needed := 1
## What the player is being offered after a win: a list of steps like {"kind": "figures"}.
var reward_steps: Array[Dictionary] = []
## How many flicks the enemy side takes each turn in the current combat.
var enemy_flicks_per_turn := 1
## Slime and Skull-o-tron fights: one enemy flick per unit on the table (see BossData.flick_per_unit).
var enemy_flick_per_unit := false
## The combat is started by the ENEMY side (EncounterData.enemy_goes_first) and has a full-width back wall (EncounterData.back_wall).
var enemy_goes_first := false
## The encounter's own AI decides the enemy order: no rarity pick bonus (Bomb Duo's partner rule, Evil Wizard, Count Downula).
var encounter_fixed_order := false
## Only these arena difficulties may be rolled for this fight (empty = the act's odds).
var encounter_arena_difficulties: Array[int] = []
## Layouts the current encounter must never be rolled on (EncounterData.excluded_arenas).
var encounter_excluded_arenas: Array[ArenaData] = []
var encounter_back_wall := false
## True when the enemies start in one straight row (The Wall).
var enemies_in_row := false
## The arena layout for the current combat.
var arena: ArenaData
var money := 0
## What the last won combat paid: {figures, base, bonus, total}.
var last_income := {"figures": 0, "base": 0, "bonus": 0, "total": 0}
var shop_offers: Array[ShopOffer] = []
## The relics held this run (passive effects; never the same relic twice).
var relics: Array[RelicData] = []
## The Main node while a combat is running (null otherwise): relic effects read the board from it.
var combat: Node
## Short messages from relics after the last won combat (shown on the reward screen).
var relic_notes: Array[String] = []
## The player's power slots (null = empty). They persist across combats until used.
var powers: Array[PowerData] = []
## The run's random seed: the act maps come from it, and each map node's lineup/shop/event is rolled from
## a seed made of it, so Continue re-enters a node with the same enemies (see enter_node).
var run_seed := 0
## Extra figure choices for the reward screen after this combat (Cha-ching's Extra Option).
var pending_choice_bonus := 0
## Money spent so far this run (the Piggy Bank's Spender path counts part of it).
var money_spent := 0
## Every figure the player took during this run (drafted, bought, traded for), in order. Saved with the run
## and recorded in the run history when the run ends.
var picked_figures: Array[FigureData] = []


func _ready() -> void:
	config = load("res://resources/run_config.tres")
	EncounterStore.merge_user(config)  # fights saved from the sandbox on this device
	start_new_run()


## True if this run's Ascension level is at least `level`.
func asc(level: int) -> bool:
	return ascension >= level


func start_new_run(ascension_level := 0) -> void:
	Analytics.begin_run()  # (opt-in analytics: a run left unfinished is sent as "abandoned")
	ascension = clampi(ascension_level, 0, config.ascension.max_level if config.ascension != null else 0)
	in_second_boss = false
	run_seed = randi()
	seed(run_seed)
	deck.clear()
	deck_equipment.clear()
	deck_finish.clear()
	deck_upgrade.clear()
	deck_locked.clear()
	deck_equipment2.clear()
	deck_hardened.clear()
	deck_scaler.clear()
	team_power_bonus = 0.0
	team_knock_bonus = 0.0
	shrine_pending = 0
	upgradler_deaths = 0
	upgradler_kills = 0
	upgradler_squad_kills = 0
	upgrade_grants = 0
	coup_slots.clear()
	clean_sheet_rare = false
	power_drop_chance = config.rewards.drop_start_chance
	equipment_drop_chance = config.rewards.drop_start_chance
	deck_bruised.clear()
	equipment_inventory.clear()
	picked_figures.clear()
	RunHistory.mark_seen(config.starting_figure)
	reset_used = false
	combat_snapshot = {}
	resuming_snapshot = false
	var start_size: int = config.deck_size
	if config.ascension != null and not asc(config.ascension.level_training):
		start_size += config.ascension.extra_start_grunts  # (training wheels: one more Grunt in the base game)
	for i in start_size:
		deck.append(config.starting_figure)
		deck_equipment.append(null)
		deck_finish.append(null)
		deck_upgrade.append(NO_UPGRADE)
	if config.start_with_equipment:
		var items := config.equipment_pool.duplicate()
		items.shuffle()
		for i in mini(config.starting_equipment_count, items.size()):
			equipment_inventory.append(items[i])
	money = config.starting_money
	money_spent = 0
	last_income = {"figures": 0, "base": 0, "bonus": 0, "total": 0}
	shop_offers.clear()
	reward_steps.clear()
	used_encounters.clear()
	fought_elites.clear()
	used_events.clear()
	first_combat_played = false
	hat_man = HAT_NONE
	last_fight_signature = ""
	regular_combats_played = 0
	harder_fight = false
	harder_note = ""
	minigame_penalty = false
	event = null
	_reset_powers()
	_reset_relics()
	act = 0
	act_bosses = config.registry.bosses_for_acts(config.acts)
	_start_act()


func _reset_relics() -> void:
	relics.clear()
	relic_notes.clear()
	if config.start_with_relics:
		for i in config.starting_relic_count:
			var relic := random_new_relic()
			if relic != null:
				add_relic(relic)


## Adds a relic to the run. Returns false (and does nothing) if it is already held.
func add_relic(relic: RelicData) -> bool:
	if relic == null or relics.has(relic):
		return false
	relics.append(relic)
	Analytics.picked("relic", Analytics.resource_id(relic))
	if relic.effect != null:
		relic.effect.on_acquired(self)
	RunHistory.mark_item_seen(relic)
	return true


## A relic from the pool that the run does not hold yet (never a Boss relic), or null.
func random_new_relic() -> RelicData:
	var found := random_new_relics(1)
	return found[0] if not found.is_empty() else null


## One more deck slot, filled with the starting figure (Extra Pocket).
func add_deck_slot() -> void:
	deck.append(config.starting_figure)
	deck_equipment.append(null)
	deck_finish.append(null)
	deck_upgrade.append(NO_UPGRADE)
	_sync_flags()


func random_power() -> PowerData:
	return config.power_pool.pick_random() if not config.power_pool.is_empty() else null


# --- Relic queries: every held relic gets a say -------------------------------

func _relic_product(method: StringName, args := []) -> float:
	var result := 1.0
	for relic in relics:
		if relic.effect != null:
			result *= relic.effect.callv(method, args)
	return result


func relic_explosion_multiplier(team := -1) -> float:
	var multiplier := _relic_product(&"get_explosion_radius_multiplier")
	if team == Figure.Team.ENEMY:  # Blast Cap carried by the enemy side (act 3 elites): its own explosions only
		multiplier *= _enemy_relic_product(&"get_enemy_explosion_radius_multiplier")
	return multiplier


## The product of an enemy-relic hook over the relics the enemy side carries this combat.
func _enemy_relic_product(method: StringName, args := []) -> float:
	var result := 1.0
	for relic in enemy_relics:
		if relic.effect != null:
			result *= relic.effect.callv(method, args)
	return result


## The flick power multiplier of the enemy relics for an enemy figure.
func enemy_relic_power(main, figure: Figure) -> float:
	return _enemy_relic_product(&"get_enemy_flick_power_multiplier", [main, figure])


func enemy_relic_damping() -> float:
	return _enemy_relic_product(&"get_enemy_damping_multiplier")


func relic_flick_multiplier(main, figure: Figure) -> float:
	return _relic_product(&"get_flick_power_multiplier", [main, figure])


func relic_player_damping() -> float:
	return _relic_product(&"get_player_damping_multiplier")


## Shared strength of every explosion's push (RunConfig.explosion_force_multiplier).
func explosion_force_multiplier() -> float:
	return config.explosion_force_multiplier if config != null else 1.0


func relic_knockback_taken(figure: Figure, source: Figure) -> float:
	var multiplier := _relic_product(&"get_knockback_taken_multiplier", [figure, source])
	if not enemy_relics.is_empty():
		multiplier *= _enemy_relic_product(&"get_enemy_knockback_taken_multiplier", [figure, source])
	return multiplier


func relic_pull_multiplier() -> float:
	return _relic_product(&"get_pull_multiplier")


## Tells the relics the enemy's first turn of a combat is starting. Returns how long (seconds) the enemy should wait.
func relic_first_enemy_turn(main) -> float:
	var wait := 0.0
	for relic in relics:
		if relic.effect != null:
			wait = maxf(wait, relic.effect.on_first_enemy_turn(main))
	return wait


## True during a real fight. A figure demo (Inventory details, Compendium) also registers itself as `combat` while it plays,
## so `combat != null` alone is NOT "in a fight" (it used to lock equipping and unequipping in the Inventory outside combat).
func in_combat() -> bool:
	return combat != null and not combat.has_method("is_demo")


## Equipment can be changed right now: always outside combat; in combat only with Costume Change, on the player's own turn.
func equipment_change_allowed() -> bool:
	if not in_combat():
		return true
	for relic in relics:
		if relic.effect != null and relic.effect.enables_combat_equip():
			return combat.can_swap_equipment()
	return false


## Coupon Book and friends: the product of every held relic's shop price multiplier.
func relic_shop_price_multiplier() -> float:
	return _relic_product(&"get_shop_price_multiplier")


## Crossroads: figures may take upgrades from both paths.
func relic_both_paths() -> bool:
	for relic in relics:
		if relic.effect != null and relic.effect.upgrades_both_paths():
			return true
	return false


## Lucky Dip: {deck slot: EquipmentData} for this combat only (one figure with no equipment that a compatible
## item exists for; {} without the relic or when every figure is equipped). Never stored in the deck.
func roll_temporary_equipment() -> Dictionary:
	var result := {}
	var held := false
	for relic in relics:
		if relic.effect != null and relic.effect.gives_temporary_equipment():
			held = true
	if not held:
		return result
	var items: Array = []
	for item in config.equipment_pool:
		if not item.economy and not item.effect is SkullEffect:  # (no money items, no drawbacks)
			items.append(item)
	var slots: Array[int] = []
	for slot in deck.size():
		if deck_equipment[slot] == null and not is_locked(slot):
			slots.append(slot)
	slots.shuffle()
	for slot in slots:
		var item: EquipmentData = GearRules.pick(items, deck[slot])
		if item != null:
			result[slot] = item
			break
	return result


func relic_enables_combat_equip() -> bool:
	for relic in relics:
		if relic.effect != null and relic.effect.enables_combat_equip():
			return true
	return false


func relic_enables_reload() -> bool:
	for relic in relics:
		if relic.effect != null and relic.effect.enables_reload():
			return true
	return false


func relic_shows_aim_bounce() -> bool:
	for relic in relics:
		if relic.effect != null and relic.effect.shows_aim_bounce():
			return true
	return false


## An enemy turn is about to start: held relics may act (Safety Net on the second one). Returns seconds the enemy waits.
func relic_enemy_turn_start(main, index: int) -> float:
	var wait := 0.0
	for relic in relics:
		if relic.effect != null:
			wait = maxf(wait, relic.effect.on_enemy_turn_start(main, index))
	return wait


## A player turn is about to start: ENEMY-held relics may act (Safety Net on the player's second turn).
func enemy_relic_player_turn_start(main, index: int) -> void:
	for relic in enemy_relics:
		if relic.effect != null:
			relic.effect.on_player_turn_start(main, index)


## Out the Gate: the player flicks twice on the first turn of each combat.
func relic_extra_first_flick() -> bool:
	for relic in relics:
		if relic.effect != null and relic.effect.grants_first_turn_extra_flick():
			return true
	return false


## Wet Explosions: the Douse ({rounds, knockback}, strongest wins) that explosions set off by `source_team` give the
## opposing figures they push, or {} for none. The player's relics count for the PLAYER side, enemy relics for the ENEMY side.
func explosion_douse(source_team: int) -> Dictionary:
	var list: Array[RelicData] = relics if source_team == Figure.Team.PLAYER else (enemy_relics if source_team == Figure.Team.ENEMY else [] as Array[RelicData])
	var best := {}
	for relic in list:
		if relic.effect == null:
			continue
		var douse: Dictionary = relic.effect.get_explosion_douse()
		if not douse.is_empty() and (best.is_empty() or douse.knockback > best.knockback):
			best = douse
	return best


## True if a relic saves a player's figure that was about to be knocked off.
func relic_saves_figure(main, figure: Figure) -> bool:
	for relic in relics:
		if relic.effect != null and relic.effect.on_player_figure_falling(main, figure):
			return true
	return false


## Tells the relics a combat was won; their messages go to relic_notes.
func notify_combat_won(info: Dictionary) -> void:
	for relic in relics:
		if relic.effect != null:
			var note := relic.effect.on_combat_won(self, info)
			if note != "":
				relic_notes.append(note)


func _reset_powers() -> void:
	powers.clear()
	for i in config.power_slots:
		powers.append(null)
	sync_power_slots()
	if config.start_with_powers:
		var pool := config.power_pool.duplicate()
		pool.shuffle()
		for i in mini(config.starting_power_count, pool.size()):
			add_power(pool[i])


## Puts a power in the first empty slot. Returns false if all slots are full.
func add_power(power: PowerData) -> bool:
	for i in powers.size():
		if powers[i] == null:
			powers[i] = power
			Analytics.picked("power", Analytics.resource_id(power))
			RunHistory.mark_item_seen(power)
			return true
	return false


## Uses up the power in a slot.
func use_power(slot: int) -> void:
	if slot >= 0 and slot < powers.size():
		if powers[slot] != null:
			Analytics.power_used(Analytics.resource_id(powers[slot]))
		powers[slot] = null


# --- Acts, the map and nodes ---------------------------------------------------

func _start_act() -> void:
	in_second_boss = false
	boss = act_bosses[act] if act < act_bosses.size() else config.registry.random_boss()
	var map_rng := RandomNumberGenerator.new()
	map_rng.seed = hash([run_seed, act])
	var elite_multiplier := 1.0
	var elite_row_chance := 0.0
	if asc(config.ascension.level_relics) and act == config.acts - 1:  # Elite Relics: act 3 is full of elites
		elite_multiplier = config.ascension.act3_elite_chance_multiplier
		elite_row_chance = config.ascension.act3_elite_row_chance
	map = ActMap.generate(config.map, map_rng, elite_multiplier, elite_row_chance)
	current_node = -1
	node = null
	enemies.clear()
	enemy_elite.clear()
	arena = null


## Saves the run (called whenever the map screen opens). Never call it while a node is being played: that
## state is not worth saving, and the last save already remembers the node to restart.
func autosave() -> void:
	if node == null and map != null:
		RunSave.save(self)
		Analytics.snapshot(self)


## True if Continue has something to load.
func has_saved_run() -> bool:
	return RunSave.has_save()


## Loads the saved run. Returns the map node the player was inside when they quit (-1 = they were on the
## map; enter it again with enter_node to restart it), or -2 if the save could not be loaded.
func load_saved_run() -> int:
	var pending := RunSave.load_into(self)
	if pending == -2:
		return -2
	boss = act_bosses[act]
	node = null
	event = null
	enemies.clear()
	enemy_elite.clear()
	shop_offers.clear()
	reward_steps.clear()
	relic_notes.clear()
	harder_note = ""
	event_reward_text = ""
	for figure in deck:
		RunHistory.mark_seen(figure)
	seed(hash([run_seed, act, current_node, 1]))
	return pending


## The run is over (won or lost): it is added to the run history and the save is deleted.
## Called by Main at the very start of a combat: remembers every run value so Reset / Lizard's Foot can start the fight over.
func take_combat_snapshot() -> void:
	if resuming_snapshot:  # a restarted fight keeps the ORIGINAL snapshot
		resuming_snapshot = false
		return
	combat_snapshot = {}
	for prop in get_property_list():
		if not (int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE) or SNAPSHOT_SKIP.has(prop.name):
			continue
		var value = get(prop.name)
		if value is Node:
			continue
		combat_snapshot[prop.name] = value.duplicate(true) if (value is Array or value is Dictionary) else value


## True while the combat on screen can be reset (once per run, base game only).
func reset_visible() -> bool:
	return combat != null and not SandboxSetup.active and config.ascension != null and not asc(config.ascension.level_training)


func reset_available() -> bool:
	return reset_visible() and not reset_used and not combat_snapshot.is_empty()


## Puts every run value back to the start of this fight; the caller reloads the combat scene.
func _restore_combat_snapshot() -> void:
	for prop_name in combat_snapshot:
		var value = combat_snapshot[prop_name]
		var current = get(prop_name)
		if value is Array and current is Array:
			current.assign(value.duplicate(true))
		elif value is Dictionary and current is Dictionary:
			current.clear()
			current.merge(value.duplicate(true))
		else:
			set(prop_name, value)
	resuming_snapshot = true


## The Reset button (confirmed): restarts this combat from the beginning. Returns false if it is not available.
func reset_combat() -> bool:
	if not reset_available():
		return false
	_restore_combat_snapshot()
	reset_used = true
	RunSave.patch("reset_used", true)
	return true


## The Lizard's Foot relic if the run holds it (and is in a real combat), else null.
func lizards_foot() -> RelicData:
	if SandboxSetup.active or combat_snapshot.is_empty():
		return null
	for relic in relics:
		if relic.effect != null and relic.effect.restarts_on_loss():
			return relic
	return null


## Lizard's Foot: the lost fight starts over; the relic is used up (also in the snapshot, so a later Reset cannot bring it back).
func lizard_restart() -> void:
	Analytics.flag("lizards_foot")
	var foot := lizards_foot()
	_restore_combat_snapshot()
	if foot == null:
		return
	relics.erase(foot)
	if combat_snapshot.has("relics"):
		combat_snapshot["relics"].erase(foot)
	RunSave.drop_relic(foot)


func end_run(won: bool) -> void:
	Analytics.end_run(self, won)
	RunHistory.record_run(self, won)
	RunSave.delete()
	newly_unlocked_level = -1
	if won and config.ascension != null and AscensionProgress.record_win(ascension, config.ascension.max_level):
		newly_unlocked_level = ascension + 1


func is_last_act() -> bool:
	return act >= config.acts - 1


## The map nodes the player can go to now: the first column at the start of an act, otherwise
## the next steps from the last finished node.
func reachable_nodes() -> Array[int]:
	if current_node == -1:
		return map.column_ids(0)
	return map.nodes[current_node].next.duplicate()


func is_reachable(id: int) -> bool:
	return reachable_nodes().has(id)


## Goes to a map node. Returns false if it can't be reached from here. Combat, elite and boss
## nodes build their enemy lineup; shops roll their stock. The caller changes the scene.
func enter_node(id: int) -> bool:
	if not is_reachable(id):
		return false
	node = map.nodes[id]
	seed(hash([run_seed, act, id]))  # the same node always rolls the same lineup / stock / event
	RunSave.set_pending(id)  # (quitting inside it: Continue enters it again from the start)
	match node.type:
		MapNode.Type.COMBAT, MapNode.Type.ELITE, MapNode.Type.BOSS:
			_rejected_encounters.clear()
			_lineup_retries = 0
			_build_lineup()
			RunHistory.mark_seen_all(enemies)  # (faced as an enemy: unlocks it in the Compendium)
			if node.type == MapNode.Type.BOSS:
				RunHistory.mark_boss_seen(boss)
			elif node.type == MapNode.Type.ELITE:
				RunHistory.mark_elite_seen(current_encounter)
		MapNode.Type.SHOP:
			shop_offers = ShopConfig.make_offers_for(config.shop, config.registry)
			var discount := clampf(run_modifier("shop_discount"), 0.0, 0.8)  # upgrades like Cha-ching's Discount Card
			var offered_titles := []
			for offer in shop_offers:
				offered_titles.append(offer.title)
			Analytics.shop_offers(offered_titles)
			for offer in shop_offers:
				var price := float(offer.price)
				if asc(config.ascension.level_economy):  # Leaner Economy
					price *= config.ascension.shop_price_multiplier
				price *= relic_shop_price_multiplier()  # Coupon Book
				offer.price = ceili(price * (1.0 - discount))
		MapNode.Type.TREASURE:
			reward_steps = [{"kind": "treasure"}]
		MapNode.Type.EVENT:
			event = _pick_event()
			if event != null:
				Analytics.event_started(Analytics.resource_id(event))
	return true


## The node has been dealt with (fought, shopped, looted): you are now standing on it.
func finish_node() -> void:
	if node != null:
		node.visited = true
		current_node = node.id
		node = null


## Call when the player wins a combat. Builds the reward steps. Returns true if that was the
## last act's boss (the run is won); the caller then shows the end screen instead of rewards.
func combat_won() -> bool:
	clear_bruises()  # (Bruised only lasts for one combat)
	if not SandboxSetup.active:
		last_fight_signature = _lineup_signature()
	if node != null and node.type == MapNode.Type.ELITE and current_encounter != null and not SandboxSetup.active:
		fought_elites.erase(current_encounter)  # (most recent goes to the back)
		fought_elites.append(current_encounter)
	if node != null and node.type == MapNode.Type.BOSS and shrine_pending > 0 and not SandboxSetup.active:
		TianShrine.lock(shrine_pending)  # the act is won: the shrine's pending progress becomes permanent
		shrine_pending = 0
	if node.type == MapNode.Type.BOSS and is_last_act():
		if asc(config.ascension.level_double) and not in_second_boss and _start_second_boss():
			return false  # Double Boss: main reloads the fight instead of showing rewards (see second_boss_next)
		return true
	build_rewards()
	return false


## What a won combat offers, by node type (RewardConfig has every chance and amount). Chance drops are
## rolled here and marked "lucky" so the reward screen can celebrate them. See reward.gd for the steps.
func build_rewards() -> void:
	var rewards := config.rewards
	reward_steps.clear()
	_add_harder_fight_bonus()
	for i in upgrade_grants:  # Upgradler: permanent upgrades earned so far (each waits if nobody can take one)
		reward_steps.append({"kind": "grant"})
	for slot in coup_slots:  # Coup de Grace: that figure's next tier (it picks the path itself when it has none)
		if slot < deck.size() and can_upgrade(slot):
			reward_steps.append({"kind": "upgrade", "slot": slot, "coup": true})
	coup_slots.clear()
	match node.type:
		MapNode.Type.ELITE:
			var choices: int = config.elite_config.reward_choices(act) if config.elite_config != null else 1
			if choices > 1:  # act 3 elites: pick 1 of N relics
				reward_steps.append({"kind": "relics", "count": choices, "elite": true})
			else:
				for i in rewards.elite_guaranteed_relics:
					reward_steps.append({"kind": "relic"})
			reward_steps.append({"kind": "figures"})
			for i in rewards.elite_upgrades:
				reward_steps.append({"kind": "upgrade"})
			_add_bonus_items()
			_roll_counter_drop("power", rewards.elite_drop_bonus)
			_roll_counter_drop("equipment", rewards.elite_drop_bonus)
			_roll_drop("finish", rewards.elite_finish_chance)
		MapNode.Type.BOSS:
			reward_steps.append({"kind": "relics"})
			for i in rewards.boss_finishes:
				reward_steps.append({"kind": "finish"})
			for i in rewards.boss_upgrades:
				reward_steps.append({"kind": "upgrade"})
			reward_steps.append({"kind": "figures", "boss": true})
			# One guaranteed extra: a power or an equipment item.
			reward_steps.append({"kind": "power" if randf() < rewards.boss_power_chance else "equipment"})
		_:
			reward_steps.append({"kind": "figures"})
			_add_bonus_items()
			_roll_counter_drop("power", 0.0)
			_roll_counter_drop("equipment", 0.0)


## A fight made harder by a lost minigame also pays extra money and one guaranteed extra item (RewardConfig).
## (The item step is added first, so it comes before the normal rewards.)
func _add_harder_fight_bonus() -> void:
	if not harder_fight:
		return
	harder_fight = false
	var rewards := config.rewards
	money += rewards.harder_fight_bonus_money
	var kinds := rewards.harder_fight_item_kinds
	if not kinds.is_empty():
		reward_steps.append({"kind": kinds.pick_random()})
	if rewards.harder_fight_extra_upgrade:
		reward_steps.append({"kind": "upgrade"})
	harder_note = "Harder fight bonus: +$%d, an extra item%s" % [rewards.harder_fight_bonus_money, " and an Upgrade" if rewards.harder_fight_extra_upgrade else ""]


## The act's bonus rewards after the figure draft: each a random power, equipment item or Upgrade (RewardConfig.bonus_item_kinds).
func _add_bonus_items() -> void:
	for i in config.rewards.bonus_items(act):
		reward_steps.append({"kind": config.rewards.bonus_item_kinds.pick_random()})


## Power / equipment drops with a hidden per-run chance (see RewardConfig.drop_*): `bonus` is added to the roll only.
func _roll_counter_drop(kind: String, bonus: float) -> void:
	var rewards := config.rewards
	var counter: float = power_drop_chance if kind == "power" else equipment_drop_chance
	var roll := counter + bonus
	if asc(config.ascension.level_offers):  # Fewer Offers: chance drops are halved
		roll *= config.ascension.chance_drop_multiplier
	var dropped := randf() < roll
	if dropped:
		reward_steps.append({"kind": kind, "lucky": true})
	var next := clampf(counter + (-rewards.drop_step if dropped else rewards.drop_step), rewards.drop_min, rewards.drop_max)
	if kind == "power":
		power_drop_chance = next
	else:
		equipment_drop_chance = next
	print("[drops] %s: roll %.0f%% -> %s, chance now %.0f%%" % [kind, roll * 100.0, "DROP" if dropped else "no drop", next * 100.0])


## Adds a "lucky" drop step with the given chance.
func _roll_drop(kind: String, chance: float) -> void:
	if asc(config.ascension.level_offers):  # Fewer Offers: chance drops are halved
		chance *= config.ascension.chance_drop_multiplier
	if randf() < chance:
		reward_steps.append({"kind": kind, "lucky": true})


## Called when the reward screens are done. After a boss the run moves on to the next act.
func finish_rewards() -> void:
	reward_steps.clear()
	pending_choice_bonus = 0
	clean_sheet_rare = false
	harder_note = ""
	if node != null and node.type == MapNode.Type.BOSS:
		act += 1
		if hat_man == HAT_HOSTILE:
			hat_man = HAT_ALLY  # act 2's boss is down: the stranger joins you
		_start_act()
	else:
		finish_node()


## Enemy stat multipliers for the enemy at `index` of the current lineup: {accuracy, power, mass}.
func enemy_scale(index := -1) -> Dictionary:
	var is_boss := node != null and node.type == MapNode.Type.BOSS
	var is_elite := index >= 0 and index < enemy_elite.size() and enemy_elite[index]
	# Base game: no act multiplier. Ascension 3 (Rising Threat) brings it back (bosses too).
	var scale := {"accuracy": 1.0, "power": 1.0, "mass": 1.0}
	if asc(config.ascension.level_threat):
		scale = config.difficulty.scale_for(act, is_boss, is_elite)
	# An encounter's own boosts for this enemy stack on top of the act's multipliers.
	if index >= 0 and index < enemy_boosts.size() and not enemy_boosts[index].is_empty():
		var boost := enemy_boosts[index]
		scale.accuracy *= boost.accuracy
		scale.power *= boost.power
		scale.mass *= boost.mass
		scale["bounce"] = boost.bounce
		scale["ability"] = boost.ability
		scale["size"] = boost.get("size", 1.0)
		scale["ability_values"] = boost.get("ability_values", {})
		scale["creep"] = boost.get("creep", 1.0)
	return scale


# --- Reward helpers ----------------------------------------------------------

## `count` different relics the run doesn't hold yet, for chests, elites and the shop: the rarity of
## each is rolled with RewardConfig.relic_weights (mostly Common/Uncommon, rarely Rare), never Boss.
func random_new_relics(count: int) -> Array[RelicData]:
	var picked: Array[RelicData] = []
	var weights := config.rewards.relic_weights
	for i in count:
		var by_rarity: Array = []
		var total := 0.0
		for rarity in 3:
			var options := _unheld_relics([rarity], picked)
			by_rarity.append(options)
			if not options.is_empty():
				total += weights[rarity]
		var roll := randf() * total
		for rarity in 3:
			if by_rarity[rarity].is_empty():
				continue
			roll -= weights[rarity]
			if roll <= 0.0 or rarity == 2:
				picked.append(by_rarity[rarity].pick_random())
				break
	return picked


## The act 1 chest: an unheld Rare relic (any other unheld relic if every Rare one is held).
func random_rare_relic() -> RelicData:
	var rare := _unheld_relics([RelicData.Rarity.RARE], [])
	if not rare.is_empty():
		return rare.pick_random()
	var other := random_new_relics(1)
	return other[0] if not other.is_empty() else null


## Boss reward: `count` relics, taken from the Boss and Rare ones first (then any other unheld relic
## if there are not enough).
func random_boss_relics(count: int) -> Array[RelicData]:
	var top := _unheld_relics([RelicData.Rarity.BOSS, RelicData.Rarity.RARE], [])
	top.shuffle()
	var picked: Array[RelicData] = top.slice(0, count)
	if picked.size() < count:
		var rest := _unheld_relics([RelicData.Rarity.COMMON, RelicData.Rarity.UNCOMMON], [])
		rest.shuffle()
		picked.append_array(rest.slice(0, count - picked.size()))
	return picked


## Pool relics of the given rarities that the run doesn't hold and `taken` doesn't contain.
func _unheld_relics(rarities: Array, taken: Array) -> Array[RelicData]:
	var found: Array[RelicData] = []
	for relic in config.relic_pool:
		if rarities.has(relic.rarity) and not relics.has(relic) and not taken.has(relic):
			found.append(relic)
	return found


func random_equipment() -> EquipmentData:
	return config.equipment_pool.pick_random() if not config.equipment_pool.is_empty() else null


## The finishes enemies may carry (never player-only ones such as Two-Tone, which only matters for upgrades).
func enemy_finish_pool() -> Array:
	var pool: Array = []
	for finish in config.finish_pool:
		if not finish.player_only:
			pool.append(finish)
	return pool


func random_finish() -> FinishData:
	return config.finish_pool.pick_random() if not config.finish_pool.is_empty() else null


func has_free_power_slot() -> bool:
	return powers.has(null)


## The figures a figure reward offers: different from each other, weighted by rarity for this act
## (act 1 is mostly common figures, later acts lean rarer).
func offer_rewards(boss := false) -> Array[FigureData]:
	var count := config.rewards.boss_figure_choices if boss else config.rewards.figure_choices(act)
	if asc(config.ascension.level_offers):  # Fewer Offers
		count = mini(count, config.ascension.max_figure_choices(act))
	for relic in relics:
		if relic.effect != null:
			count += relic.effect.get_reward_choice_bonus()
	if not boss:
		count += pending_choice_bonus
	var offered := _roll_offers(boss, count)
	# Clean Sheet: one extra choice, guaranteed Rare (not a figure you already offered or own)
	if clean_sheet_rare:
		clean_sheet_rare = false
		var extra := config.registry.random_draftable_weighted(1, Vector3(0, 0, 1), _taken(offered))
		if not extra.is_empty():
			offered.append(extra[0])
	# High Status: sometimes one choice is swapped for a guaranteed Rare
	var rare_chance := relic_guaranteed_rare_chance()
	if rare_chance > 0.0 and randf() < rare_chance:
		var has_rare := false
		for figure in offered:
			has_rare = has_rare or figure.rarity >= 2
		if not has_rare and not offered.is_empty():
			var rare := config.registry.random_draftable_weighted(1, Vector3(0, 0, 1), _taken(offered))
			if not rare.is_empty():
				offered[randi() % offered.size()] = rare[0]
	RunHistory.mark_seen_all(offered)
	var offered_ids := []
	for figure in offered:
		offered_ids.append(Analytics.resource_id(figure))
	Analytics.offered("figure", offered_ids)
	return offered


func _taken(offered: Array[FigureData]) -> Array[FigureData]:
	var list: Array[FigureData] = []
	list.append_array(offered)
	return list


func _roll_offers(boss: bool, count: int) -> Array[FigureData]:
	if boss:
		# Boss rewards: Rare figures you don't own (Uncommon, then Common, only if there are not enough).
		var owned: Array[FigureData] = []
		owned.append_array(deck)
		return config.registry.random_draftable_top(count, owned)
	if node != null and node.type == MapNode.Type.ELITE:
		return draft_figures(count, config.rewards.elite_rarity_weights)
	return draft_figures(count)


## Money for skipping a figure pick: `RewardConfig.skip_figure_money` plus `skip_grunt_money` per Grunt still in the roster.
func skip_figure_bonus() -> int:
	var grunts := 0
	for figure in deck:
		if figure != null and config.registry.grunts.has(figure):
			grunts += 1
	return config.rewards.skip_figure_money + config.rewards.skip_grunt_money * grunts


func draft_figures(count: int, weights := Vector3.ZERO) -> Array[FigureData]:
	if weights == Vector3.ZERO:
		weights = config.rewards.rarity_weights(act)
	var offered := config.registry.random_draftable_weighted(count, weights)
	RunHistory.mark_seen_all(offered)  # (offered = met: unlocks it in the Compendium)
	return offered


## Puts a new figure in a deck slot. Equipment the old figure held goes back to the inventory.
func replace_figure(slot: int, new_figure: FigureData) -> void:
	Analytics.picked("figure", Analytics.resource_id(new_figure))
	_sync_flags()
	if deck_equipment[slot] != null and not deck_locked[slot]:  # (a permanently attached item is lost with its figure)
		equipment_inventory.append(deck_equipment[slot])
	deck_equipment[slot] = null
	if deck_equipment2[slot] != null:
		equipment_inventory.append(deck_equipment2[slot])
		deck_equipment2[slot] = null
	deck_hardened[slot] = 0.0  # (a replacement starts at +0%)
	deck_scaler[slot] = new_growth()
	deck_locked[slot] = false
	deck_bruised[slot] = false
	deck_finish[slot] = null
	deck_upgrade[slot] = NO_UPGRADE
	deck[slot] = new_figure
	picked_figures.append(new_figure)
	RunHistory.mark_seen(new_figure)


## Puts a toy finish on the figure in `slot` (null removes it). It replaces any earlier finish.
func set_finish(slot: int, finish: FinishData) -> void:
	RunHistory.mark_item_seen(finish)
	if finish != null:
		Analytics.picked("finish", Analytics.resource_id(finish))
	deck_finish[slot] = finish


# --- Upgrade trees -------------------------------------------------------------------

## The upgrade tree of a figure, or null (Grunt and anything without one).
func tree_for(figure: FigureData) -> UpgradeTree:
	for tree in config.upgrade_trees:
		if tree.figure == figure:
			return tree
	return null


## UPGRADE STATE (path, tier): x = the first path taken (-1 none). y = tiers owned on that path (0-3), plus, with the
## Crossroads relic, 4 x the tiers owned on the OTHER path (so y stays 0-3 for everyone else). Use these helpers.
static func state_tiers(state: Vector2i, path: int) -> int:
	if state.x < 0 or path < 0:
		return 0
	return state.y & 3 if path == state.x else (state.y >> 2) & 3


## Total upgrades a state owns (0-6).
static func state_total(state: Vector2i) -> int:
	if state.x < 0:
		return 0
	return (state.y & 3) + ((state.y >> 2) & 3)


## WILD CARD (event): y bits 4+ of an upgrade state hold the Wild Card entry number (0 = none, see WildCard).
static func state_wild(state: Vector2i) -> int:
	return maxi(state.y, 0) >> 4


## `state` with the Wild Card entry `id` (0 removes it).
static func with_wild(state: Vector2i, id: int) -> Vector2i:
	return Vector2i(state.x, (maxi(state.y, 0) & 15) | (id << 4))


## The upgrades a figure with `state` owns, in order (the first path's tier 1 first, then the other path's).
func owned_upgrades(figure: FigureData, state: Vector2i) -> Array[UpgradeData]:
	var owned: Array[UpgradeData] = []
	var tree := tree_for(figure)
	if tree != null and state.x >= 0:
		for path in [state.x, 1 - state.x]:
			var tiers := tree.tiers(path)
			for i in mini(state_tiers(state, path), tiers.size()):
				owned.append(tiers[i])
	var wild := WildCard.upgrade(state_wild(state)) if state_wild(state) > 0 else null
	if wild != null:
		owned.append(wild)
	return owned


## What a slot could take next: [{path, tier, upgrade, state}] with state "owned", "available" or "locked", for every
## box of both paths (an empty list if the figure has no tree). Before the first pick both paths show their tier 1 as
## available; afterwards only the chosen path is open and the other is locked, unless Crossroads is held: then both
## paths stay open and each offers its next tier.
func upgrade_boxes(figure: FigureData, state: Vector2i, both_paths := false) -> Array[Dictionary]:
	var boxes: Array[Dictionary] = []
	var tree := tree_for(figure)
	if tree == null:
		return boxes
	if figure.greed_factor > 0.0 and not tree.path_a.is_empty():  # Greedy Gus: Greed is always on offer, never "owned"
		boxes.append({"path": 0, "tier": 1, "upgrade": tree.path_a[0], "state": "available"})
		return boxes
	var both := both_paths or relic_both_paths()  # (Crossroads, or the figure's Two-Tone finish: see slot_both_paths)
	for path in 2:
		var tiers := tree.tiers(path)
		var owned_count := state_tiers(state, path)
		for i in tiers.size():
			var box_state := "locked"
			if i < owned_count:
				box_state = "owned"
			elif i == owned_count and (both or state.x == -1 or state.x == path):
				box_state = "available"
			boxes.append({"path": path, "tier": i + 1, "upgrade": tiers[i], "state": box_state})
	return boxes


## True if the figure in `slot` may take upgrades from both paths: it wears the Two-Tone finish (the Crossroads relic works for
## everyone, see relic_both_paths). Taking the finish off keeps every upgrade already taken.
func slot_both_paths(slot: int) -> bool:
	return slot >= 0 and slot < deck_finish.size() and deck_finish[slot] != null and deck_finish[slot].both_paths


## True if the figure in `slot` can still take an upgrade.
func can_upgrade(slot: int) -> bool:
	for box in upgrade_boxes(deck[slot], deck_upgrade[slot], slot_both_paths(slot)):
		if box.state == "available":
			return true
	return false


## The deck slots that can still take an upgrade.
func upgradable_slots() -> Array[int]:
	var slots: Array[int] = []
	for slot in deck.size():
		if can_upgrade(slot):
			slots.append(slot)
	return slots


## Takes the next tier of `path` on the figure in `slot` (the first pick chooses the path). False if it is not allowed.
func take_upgrade(slot: int, path: int) -> bool:
	Analytics.picked("upgrade", "%s:%d" % [Analytics.resource_id(deck[slot]) if slot >= 0 and slot < deck.size() else "", path])
	for box in upgrade_boxes(deck[slot], deck_upgrade[slot], slot_both_paths(slot)):
		if box.path == path and box.state == "available":
			if deck[slot].greed_factor > 0.0:
				apply_greed(slot)
			else:
				deck_upgrade[slot] = state_after(deck_upgrade[slot], box)
			return true
	return false


## The (path, tier) state after taking `box` (a box of `upgrade_boxes`), without changing anything.
static func state_after(state: Vector2i, box: Dictionary) -> Vector2i:
	if state.x < 0 or state.x == box.path:
		return Vector2i(box.path, (maxi(state.y, 0) & ~3) | box.tier)  # (keeps Crossroads' other-path tiers)
	return Vector2i(state.x, (state.y & ~12) | (int(box.tier) << 2))


# --- Greedy Gus: the endless upgrade ---

## Greed level of the figure in `slot` (0 for everything but a Greedy Gus that has taken it).
func greed_level(slot: int) -> int:
	_sync_flags()
	if slot < 0 or slot >= deck.size() or deck[slot].greed_factor <= 0.0:
		return 0
	return int(deck_scaler[slot].kills)


## One more Greed level: his mass, flick power and knockback dealt are x`greed_factor` again (compounding). Kept in the slot's growth.
func apply_greed(slot: int) -> void:
	_sync_flags()
	var level := greed_level(slot) + 1
	var total := pow(deck[slot].greed_factor, level)
	deck_scaler[slot] = {"kills": level, "power": total, "mass": total - 1.0, "knock": total - 1.0}


# --- Upgradler ---

## Deck slots that hold an Upgradler (any figure whose ability has `deaths_needed`).
func upgradler_slots() -> Array[int]:
	var slots: Array[int] = []
	for slot in deck.size():
		if deck[slot].ability != null and "deaths_needed" in deck[slot].ability:
			slots.append(slot)
	return slots


## True if the Upgradler in `slot` owns an upgrade whose ability override `key` is on (xp_gamble / soul_harvest / coup_de_grace).
func slot_has_override(slot: int, key: String) -> bool:
	for upgrade in owned_upgrades(deck[slot], deck_upgrade[slot]):
		if upgrade.ability_overrides.get(key, false):
			return true
	return false


## One of your figures was knocked off for good (any figure on your side, any combat): every `deaths_needed` of them earn a
## permanent upgrade. Only counts while an Upgradler is in the deck.
func note_ally_death() -> void:
	var slots := upgradler_slots()
	if slots.is_empty():
		return
	upgradler_deaths += 1
	var needed: int = deck[slots[0]].ability.deaths_needed
	_counter_ticked("deaths", upgradler_deaths >= needed)
	if upgradler_deaths >= needed:
		upgradler_deaths -= needed
		_add_upgrade_grant("%d ally deaths: upgrade after the fight!" % needed)


## Soul Harvest: one more kill by the squad (`needed` per grant).
func add_squad_kill(needed: int) -> void:
	upgradler_squad_kills += 1
	_counter_ticked("squad", upgradler_squad_kills >= needed)
	if upgradler_squad_kills >= needed:
		upgradler_squad_kills -= needed
		_add_upgrade_grant("%d squad kills: upgrade after the fight!" % needed)


## Coup de Grace (Upgradler tier 3): he made the final kill of the combat.
func add_final_kill_grant() -> void:
	_add_upgrade_grant("Coup de Grace! Upgrade after the fight!")


## Coup de Grace (equipment): the wearer in `slot` levels up after the fight.
func add_coup_level_up(slot: int) -> void:
	if not coup_slots.has(slot):
		coup_slots.append(slot)


## The path of the ONE upgrade `slot` can take next (-1 if none or if it has a choice: no path yet, or two open paths).
func only_open_path(slot: int) -> int:
	var path := -1
	for box in upgrade_boxes(deck[slot], deck_upgrade[slot], slot_both_paths(slot)):
		if box.state == "available":
			if path >= 0 and path != box.path:
				return -1
			if deck_upgrade[slot].x < 0:
				return -1  # no path yet: the player chooses
			path = box.path
	return path


## Remembers when a counter ticked (pop) and whether it triggered an upgrade (flash).
func _counter_ticked(kind: String, triggered: bool) -> void:
	counter_pop[kind] = Time.get_ticks_msec()
	if triggered:
		counter_flash[kind] = Time.get_ticks_msec()


func _add_upgrade_grant(text: String) -> void:
	upgrade_grants += 1
	if combat != null and combat.has_method("announce_upgrade_grant"):
		combat.announce_upgrade_grant(text)


## A random squad figure that can still take an upgrade (-1 = nobody: the grant stays saved for later).
func pick_grant_slot() -> int:
	var slots := upgradable_slots()
	return slots.pick_random() if not slots.is_empty() else -1


## XP Gamble (Upgradler tier 1), rolled when a combat starts: {slot: temporary upgrade state, "name": the upgrade} for one random
## figure that can take an upgrade (Greedy Gus is skipped: Greed has no temporary form), or {}. Lasts for this combat only.
func roll_xp_gamble() -> Dictionary:
	var result := {}
	if SandboxSetup.active:
		return result
	var held := false
	for slot in upgradler_slots():
		held = held or slot_has_override(slot, "xp_gamble")
	if not held:
		return result
	var eligible: Array[int] = []
	for slot in deck.size():
		if deck[slot].greed_factor <= 0.0 and can_upgrade(slot):
			eligible.append(slot)
	if eligible.is_empty():
		return result
	var chosen: int = eligible.pick_random()
	var boxes: Array[Dictionary] = []
	for box in upgrade_boxes(deck[chosen], deck_upgrade[chosen], slot_both_paths(chosen)):
		if box.state == "available":
			boxes.append(box)
	var box: Dictionary = boxes.pick_random()
	result[chosen] = state_after(deck_upgrade[chosen], box)
	result["name"] = box.upgrade.display_name
	return result


## One line (or more) of live counters for the figure in `slot` ("" for most figures): Upgradler's progress, Greedy Gus' level.
func slot_progress_text(slot: int) -> String:
	if slot < 0 or slot >= deck.size():
		return ""
	if deck[slot].greed_factor > 0.0:
		var level := greed_level(slot)
		return "Greed x%d (stats x%.2f)" % [level, pow(deck[slot].greed_factor, level)] if level > 0 else "Greed x0"
	if deck[slot].ability == null or not "deaths_needed" in deck[slot].ability:
		return ""
	var ability = deck[slot].ability
	var parts: PackedStringArray = ["%d/%d ally deaths" % [upgradler_deaths, ability.deaths_needed]]
	if slot_has_override(slot, "soul_harvest"):
		parts.append("%d/%d team kills" % [upgradler_squad_kills, ability.squad_kills_needed])
	if upgrade_grants > 0:
		parts.append("%d upgrade%s waiting" % [upgrade_grants, "" if upgrade_grants == 1 else "s"])
	return ", ".join(parts)


## Sum of a run-wide modifier (UpgradeData.run_modifiers) over every upgrade the deck's figures own.
func run_modifier(key: String) -> float:
	var total := 0.0
	for slot in deck.size():
		for upgrade in owned_upgrades(deck[slot], deck_upgrade[slot]):
			total += float(upgrade.run_modifiers.get(key, 0.0))
	return total


## True if the deck already holds a copy of this figure.
func owns(figure: FigureData) -> bool:
	return deck.has(figure)


## Deck slots that hold `figure` and can still take an upgrade (`excluding` = slots about to be given away).
func upgradable_copies(figure: FigureData, excluding: Array[int] = []) -> Array[int]:
	var slots: Array[int] = []
	for slot in deck.size():
		if deck[slot] == figure and not excluding.has(slot) and can_upgrade(slot):
			slots.append(slot)
	return slots


## WILD CARD: gives the figure in `slot` a random Wild Card upgrade (see WildCard). Returns the entry number, 0 if the slot
## has one already or nothing can be rolled.
func give_wild_card(slot: int, id := 0) -> int:
	if slot < 0 or slot >= deck.size() or state_wild(deck_upgrade[slot]) > 0:
		return 0
	if id <= 0:
		id = WildCard.roll(deck[slot])
	if id <= 0:
		return 0
	deck_upgrade[slot] = with_wild(deck_upgrade[slot], id)
	return id


## "Fuse 2/3" style summary of a slot's upgrades ("" if none).
func upgrade_summary(slot: int) -> String:
	var state := deck_upgrade[slot]
	var tree := tree_for(deck[slot])
	if deck[slot].greed_factor > 0.0:
		return "Greed x%d" % greed_level(slot)
	var wild := state_wild(state)
	var wild_text := "" if wild == 0 else "Wild Card: %s" % WildCard.upgrade(wild).display_name
	if tree == null or state.x < 0:
		return wild_text
	var text := "%s %d/3" % [tree.path_name(state.x), state_tiers(state, state.x)]
	if state_tiers(state, 1 - state.x) > 0:  # (Crossroads, Two-Tone)
		text += " + %s %d/3" % [tree.path_name(1 - state.x), state_tiers(state, 1 - state.x)]
	return text if wild_text == "" else text + " + " + wild_text


## The tier the next upgrade on `path` would be (1-3), or 0 if that path is not open.
func next_tier(slot: int, path: int) -> int:
	for box in upgrade_boxes(deck[slot], deck_upgrade[slot], slot_both_paths(slot)):
		if box.path == path and box.state == "available":
			return box.tier
	return 0


## Attaches an inventory item to the figure in `slot`. If that figure already holds one, the old
## item goes back to the inventory. Returns false if the item is not in the inventory.
func equip(item: EquipmentData, slot: int) -> bool:
	var index := equipment_inventory.find(item)
	if index == -1 or slot < 0 or slot >= deck.size():
		return false
	var hand := equip_target_hand(slot)
	if hand == -1:
		return false
	equipment_inventory.remove_at(index)
	var old := hand_item(slot, hand)
	if old != null:
		equipment_inventory.append(old)
	_set_hand(slot, hand, item)
	return true


## Takes the figure's items off and puts them back in storage (a permanently attached item stays). False if nothing came off.
func unequip(slot: int) -> bool:
	if slot < 0 or slot >= deck.size():
		return false
	_sync_flags()
	var took := false
	if deck_equipment[slot] != null and not is_locked(slot):
		equipment_inventory.append(deck_equipment[slot])
		deck_equipment[slot] = null
		took = true
	if deck_equipment2[slot] != null:
		equipment_inventory.append(deck_equipment2[slot])
		deck_equipment2[slot] = null
		took = true
	return took


# --- Equipment hands (one, or two with Two Handed) ---

## How many items a figure can hold: 1, plus Two Handed's extra.
func equipment_slots() -> int:
	var count := 1
	for relic in relics:
		if relic.effect != null:
			count += relic.effect.get_extra_equipment_slots()
	return count


## The item in hand `hand` (0 or 1) of a deck slot, or null.
func hand_item(slot: int, hand: int) -> EquipmentData:
	if slot < 0 or slot >= deck.size():
		return null
	_sync_flags()
	return deck_equipment[slot] if hand == 0 else deck_equipment2[slot]


func _set_hand(slot: int, hand: int, item: EquipmentData) -> void:
	if hand == 0:
		deck_equipment[slot] = item
	else:
		deck_equipment2[slot] = item


## Every item a figure holds (1-2 entries; hands without an item are left out).
func held_items(slot: int) -> Array[EquipmentData]:
	var items: Array[EquipmentData] = []
	for hand in 2:
		var item := hand_item(slot, hand)
		if item != null:
			items.append(item)
	return items


## Which hand a new item would go in: an empty one, else the last hand that is not permanently attached. -1 = none.
func equip_target_hand(slot: int) -> int:
	if slot < 0 or slot >= deck.size():
		return -1
	_sync_flags()
	var hands := mini(equipment_slots(), 2)
	for hand in hands:
		if hand_item(slot, hand) == null and not (hand == 0 and deck_locked[slot]):
			return hand
	for hand in range(hands - 1, -1, -1):
		if not (hand == 0 and deck_locked[slot]):
			return hand
	return -1


## "" if an item can be equipped on this figure, else why not (every item is permanent).
func equip_block_reason(slot: int) -> String:
	if slot >= 0 and slot < deck.size() and equip_target_hand(slot) == -1:
		return "%s is permanently attached to %s and can't be replaced." % [deck_equipment[slot].display_name, deck[slot].display_name]
	return ""


## The one item a figure spawns with: its items merged into one (stats multiply or add, effects combined, labels joined).
func slot_equipment(slot: int) -> EquipmentData:
	var items := held_items(slot)
	if items.is_empty():
		return null
	if items.size() == 1 or equipment_slots() < 2:
		return items[0]
	return EquipmentData.merged(items[0], items[1])


## Without Two Handed the second items go back to storage (the relic was removed, or a save came from a run that had it).
func enforce_equipment_slots() -> void:
	_sync_flags()
	if equipment_slots() >= 2:
		return
	for slot in deck.size():
		if deck_equipment2[slot] != null:
			equipment_inventory.append(deck_equipment2[slot])
			deck_equipment2[slot] = null


## Takes a relic away (the sandbox; nothing in a normal run does): its side effects are undone.
func remove_relic(relic: RelicData) -> void:
	relics.erase(relic)
	enforce_equipment_slots()
	sync_power_slots()


# --- Power slots ---

func power_slot_count() -> int:
	var count := config.power_slots
	if asc(config.ascension.level_pockets):  # Light Pockets
		count -= 1
	for relic in relics:
		if relic.effect != null:
			count += relic.effect.get_extra_power_slots()
	return count


## Grows the power list to the slot count (Big Bag). It only shrinks over empty trailing slots.
func sync_power_slots() -> void:
	var wanted := power_slot_count()
	while powers.size() < wanted:
		powers.append(null)
	while powers.size() > wanted and powers.back() == null:
		powers.pop_back()


# --- Battle Hardened ---

func add_hardened(gain: float) -> void:
	_sync_flags()
	for slot in deck.size():
		deck_hardened[slot] += gain


func hardened_bonus(slot: int) -> float:
	_sync_flags()
	return deck_hardened[slot] if slot >= 0 and slot < deck.size() else 0.0


func average_hardened() -> float:
	_sync_flags()
	if deck_hardened.is_empty():
		return 0.0
	var total := 0.0
	for value in deck_hardened:
		total += value
	return total / deck_hardened.size()


# --- Scaler ---

static func new_growth() -> Dictionary:
	return {"kills": 0, "power": 1.0, "mass": 0.0, "knock": 0.0}


func scaler_growth(slot: int) -> Dictionary:
	_sync_flags()
	return deck_scaler[slot] if slot >= 0 and slot < deck.size() else new_growth()


## Writes a live Scaler's growth back to its deck slot (called on every gain, so saves and history are current).
func commit_growth(slot: int, growth: Dictionary) -> void:
	_sync_flags()
	if slot >= 0 and slot < deck.size():
		deck_scaler[slot] = growth.duplicate()


## "x1.34 flick power, 6 kills" (plus mass / knockback when upgraded), or "" for a figure that has not grown.
static func growth_text(growth: Dictionary) -> String:
	if int(growth.get("kills", 0)) == 0:
		return ""
	var parts: PackedStringArray = ["x%.2f flick power" % float(growth.power)]
	if float(growth.mass) > 0.0:
		parts.append("+%d%% mass" % roundi(float(growth.mass) * 100.0))
	if float(growth.knock) > 0.0:
		parts.append("+%d%% knockback" % roundi(float(growth.knock) * 100.0))
	parts.append("%d kills" % int(growth.kills))
	return ", ".join(parts)


## True while a run is in progress (a map exists), so run-only info is shown in the Compendium opened from the top bar.
func in_run_screen() -> bool:
	return map != null and not deck.is_empty()


## "SCALER BONUS +4% power, +3% knockback" (empty while there is no team bonus).
func team_bonus_text() -> String:
	if team_power_bonus <= 0.0 and team_knock_bonus <= 0.0:
		return ""
	return "SCALER BONUS +%d%% power, +%d%% knockback" % [roundi(team_power_bonus * 100.0), roundi(team_knock_bonus * 100.0)]


# --- Small relic queries ---

func relic_player_mass() -> float:
	return _relic_product(&"get_player_mass_multiplier")


## Scapegoat's decoy mass, 0 = no decoy this combat.
func relic_decoy_mass() -> float:
	var mass := 0.0
	for relic in relics:
		if relic.effect != null:
			mass = maxf(mass, relic.effect.get_decoy_mass())
	return mass


func relic_doused_enemy_multiplier() -> float:
	return _relic_product(&"get_doused_enemy_knockback_multiplier")


func relic_enemy_aim_error(main) -> float:
	var degrees := 0.0
	for relic in relics:
		if relic.effect != null:
			degrees += relic.effect.get_enemy_aim_error_degrees(main)
	return degrees


## High Status: chance (combined) that a figure reward has one choice guaranteed Rare.
func relic_guaranteed_rare_chance() -> float:
	var miss := 1.0
	for relic in relics:
		if relic.effect != null:
			miss *= 1.0 - relic.effect.get_guaranteed_rare_chance()
	return 1.0 - miss


## Keeps the per-slot flag lists the same length as the deck (the sandbox and sims build decks directly).
func _sync_flags() -> void:
	while deck_locked.size() < deck.size():
		deck_locked.append(false)
	while deck_bruised.size() < deck.size():
		deck_bruised.append(false)
	while deck_locked.size() > deck.size():
		deck_locked.pop_back()
	while deck_equipment2.size() < deck.size():
		deck_equipment2.append(null)
	while deck_equipment2.size() > deck.size():
		deck_equipment2.pop_back()
	while deck_hardened.size() < deck.size():
		deck_hardened.append(0.0)
	while deck_hardened.size() > deck.size():
		deck_hardened.pop_back()
	while deck_scaler.size() < deck.size():
		deck_scaler.append(new_growth())
	while deck_scaler.size() > deck.size():
		deck_scaler.pop_back()
	while deck_bruised.size() > deck.size():
		deck_bruised.pop_back()


func is_locked(slot: int) -> bool:
	_sync_flags()
	return slot >= 0 and slot < deck.size() and deck_locked[slot]


func is_bruised(slot: int) -> bool:
	_sync_flags()
	return slot >= 0 and slot < deck.size() and deck_bruised[slot]


## Gear Man: attaches `item` to the figure in `slot` for good (the old, unlocked item goes to storage). False if the slot's item is already permanent.
func attach_permanent(item: EquipmentData, slot: int) -> bool:
	if slot < 0 or slot >= deck.size() or is_locked(slot):
		return false
	if deck_equipment[slot] != null:
		equipment_inventory.append(deck_equipment[slot])
	deck_equipment[slot] = item
	deck_locked[slot] = true
	return true


## This figure is Bruised (less flick power) for the next combat. No event does this any more (The Duelist was removed);
## old saves can still carry the flag.
func bruise(slot: int) -> void:
	_sync_flags()
	if slot >= 0 and slot < deck.size():
		deck_bruised[slot] = true


func clear_bruises() -> void:
	deck_bruised.clear()
	_sync_flags()


## Adds an item to the inventory (rewards and shops can call this).
func add_equipment(item: EquipmentData) -> void:
	Analytics.picked("equipment", Analytics.resource_id(item))
	RunHistory.mark_item_seen(item)
	equipment_inventory.append(item)


## Pays for a won combat: income_per_figure for each figure still on the table, plus each figure's
## own income_bonus (Cha-ching), plus `equipment_bonus` (Coin Purse). Call it before combat_won().
func award_income(figures_on_table: Array[FigureData], equipment_bonus := 0) -> void:
	var per_figure := config.income_per_figure
	for relic in relics:
		if relic.effect != null:
			per_figure += relic.effect.get_income_per_figure_bonus()  # Rich Boys
	var base := figures_on_table.size() * per_figure
	var bonus := equipment_bonus
	for figure in figures_on_table:
		bonus += figure.income_bonus
	for relic in relics:
		if relic.effect != null:
			bonus += relic.effect.get_income_bonus()
	if node != null and node.type == MapNode.Type.ELITE:
		bonus += config.rewards.elite_bonus_money
	elif node != null and node.type == MapNode.Type.BOSS:
		bonus += config.rewards.boss_bonus_money
	relic_notes.clear()
	last_income = {"figures": figures_on_table.size(), "base": base, "bonus": bonus, "total": base + bonus}
	money += base + bonus


func income_text() -> String:
	var text := "$%d earned, you have $%d total" % [last_income.total, money]
	for note in relic_notes:
		text += "\n" + note
	return text


func spend(amount: int) -> bool:
	if amount > money:
		return false
	money -= amount
	money_spent += amount
	return true


func progress_text() -> String:
	var where := "Act %d of %d" % [act + 1, config.acts]
	if ascension > 0:
		where += " (Ascension %d)" % ascension
	if node == null:
		return where
	if node.type == MapNode.Type.BOSS:
		return "%s | Boss: %s" % [where, boss.display_name]
	return "%s | %s" % [where, MapNode.type_name(node.type)]


func run_over_text(won: bool) -> String:
	var result := ""
	if won:
		result = "Run complete!\nYou beat all %d acts" % config.acts
		if ascension > 0:
			result += " on Ascension %d" % ascension
		if newly_unlocked_level > 0:
			result += "\nAscension %d unlocked!" % newly_unlocked_level
	elif node != null and node.type == MapNode.Type.BOSS:
		result = "Run over\nAct %d: beaten by %s" % [act + 1, boss.display_name]
	else:
		result = "Run over\nAct %d: defeated at a %s" % [act + 1, MapNode.type_name(node.type).to_lower() if node != null else "combat"]
	return result + "\nTap to return to the main menu"


## Builds the enemies for the current node. Within an act the lineup ramps from all grunts at the
## first column to all non-grunts at the last; elites have stronger figures and an extra flick.
## The fight's identity: the sorted enemy figures with their boosts and forced gear (names do not matter, so a Grunt-only encounter equals plain Grunts).
func _lineup_signature() -> String:
	var parts: Array[String] = []
	for i in enemies.size():
		var part: String = str(enemies[i].resource_path)
		if i < enemy_boosts.size() and not enemy_boosts[i].is_empty():
			part += str(enemy_boosts[i])
		if i < enemy_forced_equipment.size() and enemy_forced_equipment[i] != null:
			part += "e" + str(enemy_forced_equipment[i].resource_path)
		if i < enemy_forced_finish.size() and enemy_forced_finish[i] != null:
			part += "f" + str(enemy_forced_finish[i].resource_path)
		if i < enemy_forced_upgrade.size() and enemy_forced_upgrade[i].x >= 0:
			part += "u" + str(enemy_forced_upgrade[i])
		parts.append(part)
	parts.sort()
	return "|".join(parts)


func _build_lineup() -> void:
	enemies.clear()
	enemy_elite.clear()
	enemy_boosts.clear()
	enemy_positions.clear()
	enemy_gear.clear()
	enemy_forced_equipment.clear()
	enemy_forced_finish.clear()
	enemy_forced_upgrade.clear()
	enemy_relics.clear()
	elite_encounter = false
	current_encounter = null
	encounter_name = ""
	encounter_arena = null
	random_spot_indices.clear()
	enemy_goes_first = false
	encounter_fixed_order = false
	encounter_arena_difficulties.clear()
	encounter_excluded_arenas.clear()
	encounter_back_wall = false
	easy_start = false
	enemy_flick_per_unit = false
	harder_fight = false
	harder_note = ""
	penalty_text = ""
	var registry := config.registry
	var difficulty := config.difficulty
	var encounter: EncounterData = null
	if node.type == MapNode.Type.ELITE:
		encounter = sandbox_encounter if sandbox_encounter != null else _pick_encounter()
		elite_encounter = encounter != null
	elif node.type == MapNode.Type.COMBAT:
		if sandbox_encounter != null:
			encounter = sandbox_encounter
		elif easy_start_active() and regular_combats_played == 1:
			encounter = _pick_easy_encounter()  # the second combat: a light encounter on an Easy arena
		elif first_combat_played:
			encounter = _pick_regular_encounter()  # (the very first combat is plain Grunts: no encounter)
		easy_start = easy_start_active()
		first_combat_played = true
		regular_combats_played += 1
	if encounter != null:
		_build_encounter(encounter)
		if easy_start and node.type == MapNode.Type.COMBAT and (encounter_arena == null or encounter_arena.difficulty != ArenaData.Difficulty.EASY):
			encounter_arena = _random_arena_of(ArenaData.Difficulty.EASY)  # an easy-start encounter is always on an Easy arena
		# Regular combats have a fixed enemy count (4 in the base game): hand-made lineups are topped up / cut to it.
		if node.type == MapNode.Type.COMBAT:
			while enemies.size() < _enemy_count():
				_add_grunt(encounter_arena)
			if enemies.size() > _enemy_count():
				_trim_lineup(_enemy_count())
	elif node.type == MapNode.Type.BOSS:
		enemies.append_array(boss.enemies)
		for i in enemies.size():
			enemy_elite.append(false)
		enemy_flicks_per_turn = boss.enemy_flicks_per_turn
		enemy_flick_per_unit = boss.flick_per_unit
		enemy_goes_first = boss.enemy_goes_first
		enemies_in_row = boss.straight_row
		_apply_boss_bodies()
		_apply_boss_ascension()
		phase_two_deaths_needed = boss.phase_two_flicks + (config.ascension.slugger_extra_flicks if asc(config.ascension.level_bosses) else 0)
		glass_hits_needed = boss.glass_hits + (config.ascension.glass_extra_hits if asc(config.ascension.level_bosses) else 0)
		fat_man_hits_needed = boss.fat_man_hits + (config.ascension.fat_man_extra_hits if asc(config.ascension.level_bosses) else 0)
	else:
		var count := _enemy_count()
		var progress := float(node.column) / maxf(map.columns - 1, 1)
		var non_grunts := clampi(roundi(count * progress), 0, count)
		if node.type == MapNode.Type.ELITE:
			non_grunts = maxi(non_grunts, difficulty.elite_figures_max)
		for i in count - non_grunts:
			enemies.append(registry.random_grunt())
		var specials := registry.random_non_grunts(non_grunts)
		enemies.append_array(specials)
		for i in enemies.size():
			enemy_elite.append(false)
		enemy_flicks_per_turn = difficulty.flicks_per_turn(act)
		enemies_in_row = false
		if node.type == MapNode.Type.ELITE:
			# 1-2 of the non-grunts (the last entries) become elite.
			var elite_count := mini(randi_range(difficulty.elite_figures_min, difficulty.elite_figures_max), specials.size())
			for i in elite_count:
				enemy_elite[enemies.size() - 1 - i] = true
			enemy_flicks_per_turn += difficulty.elite_extra_flicks
	if node.type == MapNode.Type.BOSS:
		boss_summons = _boss_summons()
	while enemy_boosts.size() < enemies.size():
		enemy_boosts.append({})
	while enemy_positions.size() < enemies.size():
		enemy_positions.append(Vector2.INF)
	# Later acts: enemies may carry finishes, equipment and upgrades (elites and bosses roll a step higher).
	var tougher := node.type == MapNode.Type.ELITE or node.type == MapNode.Type.BOSS
	while enemy_forced_equipment.size() < enemies.size():
		enemy_forced_equipment.append(null)
	while enemy_forced_finish.size() < enemies.size():
		enemy_forced_finish.append(null)
	while enemy_forced_upgrade.size() < enemies.size():
		enemy_forced_upgrade.append(NO_UPGRADE)
	# NEVER THE SAME FIGHT TWICE IN A ROW: an identical line-up to the last fight won is re-rolled (a few tries).
	if (node.type == MapNode.Type.COMBAT or node.type == MapNode.Type.ELITE) and sandbox_encounter == null and not SandboxSetup.active \
			and last_fight_signature != "" and _lineup_signature() == last_fight_signature and _lineup_retries < 12:
		_lineup_retries += 1
		if current_encounter != null:
			_rejected_encounters.append(current_encounter)
			used_encounters.erase(current_encounter)
		if node.type == MapNode.Type.COMBAT:
			regular_combats_played -= 1  # (the retry counts the combat again)
		_build_lineup()
		return
	if node.type == MapNode.Type.BOSS:
		_apply_boss_upgrades()
	# Ascension 5 (Hardened Elites): every enemy of an elite carries a fitting item.
	var guaranteed: bool = asc(config.ascension.level_elites) and elite_encounter and config.elite_config != null and config.elite_config.gear_guaranteed(act)
	for i in enemies.size():
		var gear := {"finish": null, "equipment": null, "upgrade": NO_UPGRADE}
		if asc(config.ascension.level_geared):  # Geared Enemies (the base game has no random gear)
			gear = _roll_enemy_gear(enemies[i], tougher)
		if guaranteed:
			gear = _guaranteed_gear(enemies[i])
		if asc(config.ascension.level_upgraded):  # Upgraded Enemies: upgrade tiers on one path
			gear.upgrade = _roll_enemy_upgrade(enemies[i], tougher)
		if enemy_forced_equipment[i] != null:
			gear.equipment = enemy_forced_equipment[i]
		if enemy_forced_finish[i] != null:
			gear.finish = enemy_forced_finish[i]
		if enemy_forced_upgrade[i].x >= 0:
			gear.upgrade = enemy_forced_upgrade[i]
		enemy_gear.append(gear)
	if elite_encounter and asc(config.ascension.level_relics):  # Elite Relics
		_pick_enemy_relics()
	_apply_minigame_penalty()
	_pick_arena()
	_place_random_spots()


## Enemies in a regular combat: 4 in every act in the base game. Ascension 3 (Rising Threat) brings back the
## act scaling (4 / 5 / 6) and Ascension 9 (Bigger Squads) adds more in regular combats.
func _enemy_count() -> int:
	var count: int = config.ascension.base_enemies_per_combat
	if asc(config.ascension.level_threat):
		count = config.difficulty.enemy_count(act)
	if asc(config.ascension.level_squads) and node != null and node.type == MapNode.Type.COMBAT:
		count += config.ascension.bigger_squads_extra
	return count


## Drops enemies from the END of the lineup until it has `count` (hand-made encounters with more figures).
func _trim_lineup(count: int) -> void:
	while enemies.size() > count:
		enemies.pop_back()
		enemy_elite.pop_back()
		enemy_boosts.pop_back()
		enemy_positions.pop_back()
		enemy_forced_equipment.pop_back()
		enemy_forced_finish.pop_back()
		enemy_forced_upgrade.pop_back()



## Ascension 8 (Boss Upgrades): changes to this fight's boss. Done through per-enemy boost dictionaries
## (ability_values / creep) and extra copies, so the boss data files are never changed.
func _apply_boss_ascension() -> void:
	if not asc(config.ascension.level_bosses):
		return
	var cfg := config.ascension
	while enemy_boosts.size() < enemies.size():
		enemy_boosts.append({})
	var template := {"mass": 1.0, "power": 1.0, "accuracy": 1.0, "bounce": 0.0, "ability": 1.0, "ability_values": {}, "creep": 1.0}
	if enemies.is_empty():
		return  # Fat Man has no bodies: his stomach needs one more hit (fat_man_hits_needed)
	var first: FigureData = enemies[0]
	if boss.display_name == cfg.sniper_boss_name:
		while enemies.size() < cfg.sniper_count:
			enemies.append(first)
			enemy_elite.append(false)
	elif first.creep_distance > 0.0:  # The Wall
		for i in enemies.size():
			var boost := template.duplicate(true)
			boost.creep = cfg.wall_creep_multiplier
			enemy_boosts[i] = boost
	elif first.ability is TrangleAbility:
		var boost := template.duplicate(true)
		boost.ability_values = {"flick_spin": first.ability.flick_spin * cfg.trangle_spin_multiplier}
		enemy_boosts[0] = boost
		enemy_flicks_per_turn = cfg.trangle_flicks
	elif first.ability is SlimeAbility:
		var boost := template.duplicate(true)
		boost.ability_values = {"piece_count": cfg.slime_pieces}
		enemy_boosts[0] = boost
	elif first.ability is SkullotronAbility:
		var boost := template.duplicate(true)
		boost.ability_values = {"arm_count": cfg.skull_arms}
		enemy_boosts[0] = boost
	elif first.ability is SlipperyAbility:
		var boost: Dictionary = enemy_boosts[0].duplicate(true) if not enemy_boosts[0].is_empty() else template.duplicate(true)
		boost.ability_values = {"stacks": first.ability.stacks + cfg.jim_extra_stacks}
		enemy_boosts[0] = boost


## A boss with its own body sizes (BossData.body_radius / body_mass / body_power, parallel to `enemies`) gets them as
## enemy boosts, so the stock figure (and its upgrade tree) is used at another size (Bomb Duo).
func _apply_boss_bodies() -> void:
	while enemy_boosts.size() < enemies.size():
		enemy_boosts.append({})
	for i in enemies.size():
		var radius: float = boss.body_radius[i] if i < boss.body_radius.size() else 0.0
		var mass: float = boss.body_mass[i] if i < boss.body_mass.size() else 0.0
		var power: float = boss.body_power[i] if i < boss.body_power.size() else 0.0
		var values: Dictionary = boss.body_ability_values[i] if i < boss.body_ability_values.size() else {}
		if radius <= 0.0 and mass <= 0.0 and power <= 0.0 and values.is_empty():
			continue
		var boost := {"mass": 1.0, "power": 1.0, "accuracy": 1.0, "bounce": 0.0, "ability": 1.0, "ability_values": {}, "creep": 1.0}
		if radius > 0.0:
			boost["size"] = radius / enemies[i].radius
		if mass > 0.0:
			boost.mass = mass / enemies[i].mass
		if power > 0.0:
			boost.power = power
		boost.ability_values = values.duplicate()
		enemy_boosts[i] = boost


## Upgrade tiers a boss's bodies always carry (BossData.base_upgrades; ascended_upgrades from Boss Upgrades), forced like an
## encounter's.
func _apply_boss_upgrades() -> void:
	var list: Array[Vector2i] = boss.base_upgrades
	if asc(config.ascension.level_bosses) and not boss.ascended_upgrades.is_empty():
		list = boss.ascended_upgrades
	for i in mini(list.size(), enemies.size()):
		enemy_forced_upgrade[i] = list[i]


## The Mad Creator's floor-space summons (Ascension 8: the Grunt space summons a Bombo).
func _boss_summons() -> Array[FigureData]:
	var list: Array[FigureData] = []
	if boss == null:
		return list
	list.append_array(boss.summons)
	if asc(config.ascension.level_bosses) and boss.creator_box and config.ascension.creator_from != null and config.ascension.creator_to != null:
		for i in list.size():
			if list[i] == config.ascension.creator_from:
				list[i] = config.ascension.creator_to
	return list


## Double Boss: the other act 3 boss, fixed for the run from the seed and the first boss, so the map can show both bosses
## before the fight. Null when the level is off, the second boss is already being fought, or there is none.
func second_boss() -> BossData:
	if not asc(config.ascension.level_double) or in_second_boss or boss == null or act != config.acts - 1:
		return null
	var other: Array[BossData] = []
	for candidate in config.registry.bosses_act3:
		if candidate != boss:
			other.append(candidate)
	if other.is_empty():
		return null
	return other[absi(hash([run_seed, "second boss", boss.display_name])) % other.size()]


## Ascension 10 (Double Boss): after the last act's boss, the OTHER act 3 boss is fought straight away.
## Returns false if there is no other boss. The caller (main) then reloads the combat scene.
func _start_second_boss() -> bool:
	var next := second_boss()
	if next == null:
		return false
	in_second_boss = true
	boss = next
	_build_lineup()
	RunHistory.mark_seen_all(enemies)
	RunHistory.mark_boss_seen(boss)
	return true


## Elite encounters in acts 2-3: one compatible gear item that suits this figure's role (equipment or a finish,
## never economy / player-only equipment).
func _guaranteed_gear(figure: FigureData) -> Dictionary:
	var gear := {"finish": null, "equipment": null, "upgrade": NO_UPGRADE}
	var items: Array[EquipmentData] = []
	for item in config.equipment_pool:
		if not item.economy and not item.player_only:
			items.append(item)
	var want_equipment := randf() < config.elite_config.equipment_share
	if want_equipment:
		gear.equipment = GearRules.pick(items, figure)
		if gear.equipment == null:
			gear.finish = GearRules.pick(enemy_finish_pool(), figure)
	else:
		gear.finish = GearRules.pick(enemy_finish_pool(), figure)
		if gear.finish == null:
			gear.equipment = GearRules.pick(items, figure)
	return gear


## Act 3 elites: the enemy side carries `elite_config.relics_for(act)` relics from the enemy relic pool.
func _pick_enemy_relics() -> void:
	enemy_relics.clear()
	if config.elite_config == null:
		return
	var pool := config.elite_config.enemy_relic_pool.duplicate()
	pool.shuffle()
	var wanted := maxi(config.elite_config.relics_for(act), config.ascension.elite_relics)
	for i in mini(wanted, pool.size()):
		enemy_relics.append(pool[i])


## Rolls what one enemy carries. Never economy or player-only equipment, and only gear that does
## something for this figure (GearRules), preferring gear that fits its role.
func _roll_enemy_gear(figure: FigureData, tougher: bool) -> Dictionary:
	var gear := {"finish": null, "equipment": null, "upgrade": NO_UPGRADE}
	var gear_config: EnemyGearConfig = config.ascension.gear if config.ascension != null and config.ascension.gear != null else config.enemy_gear
	if gear_config == null:
		return gear
	var rates := gear_config.rates(act, tougher)
	if randf() < rates.finish:
		gear.finish = GearRules.pick(enemy_finish_pool(), figure)
	if randf() < rates.equipment:
		var items: Array[EquipmentData] = []
		for item in config.equipment_pool:
			if not item.economy and not item.player_only:
				items.append(item)
		gear.equipment = GearRules.pick(items, figure)
	return gear


## Upgraded Enemies: rolls an upgrade-tree tier for one enemy. Regular enemies roll tier 1 (chance by act); elites and bosses'
## figures use the next act's rates and can reach tier 2. Figures without a tree (most bosses, summons) get none. The path is
## random among the paths whose first tier is a combat upgrade (not a run-wide one such as shop discounts). No tier 3.
func _roll_enemy_upgrade(figure: FigureData, tougher: bool) -> Vector2i:
	var tree := tree_for(figure)
	var cfg := config.ascension
	if tree == null or config.registry.economy.has(figure):
		return NO_UPGRADE
	var shift: int = config.enemy_gear.elite_boss_act_shift if tougher and config.enemy_gear != null else 0
	if randf() >= cfg.act_chance(cfg.enemy_tier1_chance, act + shift):
		return NO_UPGRADE
	var paths: Array[int] = []
	for path in 2:
		var tiers := tree.tiers(path)
		if not tiers.is_empty() and tiers[0].run_modifiers.is_empty() and not tree.enemy_excluded_paths.has(path):
			paths.append(path)
	if paths.is_empty():
		return NO_UPGRADE
	var tier := 1
	if tougher and randf() < cfg.act_chance(cfg.elite_tier2_chance, act + shift):
		tier = 2
	return Vector2i(paths.pick_random(), tier)


## A named elite encounter that can appear in this act (random), or null if there is none.
## Never the elite fought most recently (unless it is the only one), and elites not fought yet this run come first.
func _pick_encounter() -> EncounterData:
	var choices: Array[EncounterData] = []
	for encounter in config.elite_encounters:
		if encounter.available_in(act):
			choices.append(encounter)
	if choices.is_empty():
		return null
	var last: EncounterData = fought_elites.back() if not fought_elites.is_empty() else null
	var open: Array[EncounterData] = choices.filter(func(e): return not _rejected_encounters.has(e))
	if not open.is_empty():
		choices = open
	var pool: Array[EncounterData] = choices.filter(func(e): return e != last)
	if pool.is_empty():
		pool = choices  # (the act has a single elite)
	var fresh: Array[EncounterData] = pool.filter(func(e): return not fought_elites.has(e))
	return (fresh if not fresh.is_empty() else pool).pick_random()


## A hand-made regular encounter for this act that the run has not played yet (if all of them have been
## played, the used ones become available again), or null if the act has none.
func _pick_regular_encounter() -> EncounterData:
	var fresh: Array[EncounterData] = []
	var all_here: Array[EncounterData] = []
	for encounter in config.regular_encounters:
		if encounter.available_in(act):
			all_here.append(encounter)
			if not used_encounters.has(encounter):
				fresh.append(encounter)
	if fresh.is_empty() and not all_here.is_empty():
		for encounter in all_here:
			used_encounters.erase(encounter)
		fresh = all_here
	var open: Array[EncounterData] = fresh.filter(func(e): return not _rejected_encounters.has(e))
	if not open.is_empty():
		fresh = open
	if fresh.is_empty():
		return null
	var chosen: EncounterData = fresh.pick_random()
	used_encounters.append(chosen)
	return chosen


## Enemies whose encounter entry says `random_spot` (indices into `enemies`): they get a random free spot on the enemy side.
var random_spot_indices: Array[int] = []


func _place_random_spots() -> void:
	for index in random_spot_indices:
		if index >= enemies.size():
			continue
		var radius: float = enemies[index].radius
		var spot := Vector2(450.0, 220.0)
		for attempt in 60:
			var candidate := Vector2(randf_range(radius + 70.0, 900.0 - radius - 70.0), randf_range(radius + 70.0, 420.0))
			if arena == null or not arena.blocks_circle(candidate, radius + 25.0):
				spot = candidate
				break
		enemy_positions[index] = spot
	random_spot_indices.clear()


func _build_encounter(encounter: EncounterData) -> void:
	encounter_name = encounter.display_name
	current_encounter = encounter
	encounter_arena = encounter.pick_arena()
	encounter_arena_difficulties.assign(encounter.arena_difficulties)
	encounter_excluded_arenas.assign(encounter.excluded_arenas)
	if encounter.hard_arena != null and asc(config.ascension.level_elites):
		encounter_arena = encounter.hard_arena
	enemy_goes_first = encounter.enemy_goes_first
	encounter_fixed_order = encounter.fixed_enemy_order
	encounter_back_wall = encounter.back_wall
	enemy_flick_per_unit = encounter.flick_per_unit
	for entry in encounter.enemies:
		for i in entry.count:
			enemies.append(entry.figure)
			enemy_elite.append(false)
			enemy_boosts.append(entry.boost())
			enemy_forced_equipment.append(entry.equipment)
			enemy_forced_finish.append(entry.finish)
			var forced_tier: int = entry.ascended_upgrade_tier if entry.ascended_upgrade_tier > 0 and asc(config.ascension.level_elites) else entry.upgrade_tier
			enemy_forced_upgrade.append(Vector2i(entry.upgrade_path, forced_tier))
			enemy_positions.append(entry.positions[i] if i < entry.positions.size() else Vector2.INF)
			if entry.random_position_choice and entry.positions.size() > 1:
				enemy_positions[-1] = entry.positions[randi() % entry.positions.size()]
			if entry.random_spot:
				random_spot_indices.append(enemies.size() - 1)
			if elite_encounter and asc(config.ascension.level_elites) and config.elite_config != null:  # the act's elite stat boost (small in act 1)
				var extra := config.elite_config.boost_for(act)
				enemy_boosts[-1].mass *= extra.mass
				enemy_boosts[-1].power *= extra.power
				enemy_boosts[-1].accuracy *= extra.accuracy
	if encounter.mirror_deck:
		_add_mirror_enemies(encounter)
	if encounter.fill_with_grunts:
		_fill_with_grunts(encounter)
	enemy_flicks_per_turn = maxi(encounter.enemy_flicks_per_turn, config.difficulty.flicks_per_turn(act))
	enemies_in_row = false


## Mirror Match: one enemy per slot of the act's enemy count, cycling through the figure types of the
## player's current deck (economy figures, which enemies never use, become Grunts), all boosted.
func _add_mirror_enemies(encounter: EncounterData) -> void:
	var slots: Array[int] = []
	for slot in deck.size():
		slots.append(slot)
	slots.shuffle()
	var boost := {"mass": encounter.mirror_mass_multiplier, "power": encounter.mirror_power_multiplier,
			"accuracy": encounter.mirror_accuracy_multiplier, "bounce": 0.0, "ability": 1.0}
	for i in _enemy_count():
		var slot := slots[i % slots.size()]
		var figure := deck[slot]
		var economy := config.registry.economy.has(figure)
		enemies.append(config.registry.random_grunt() if economy else figure)
		enemy_elite.append(false)
		enemy_boosts.append(boost.duplicate())
		enemy_positions.append(Vector2.INF)
		# Copies of the player's equipment (never economy / player-only items), finish and upgrade for that figure.
		var item := deck_equipment[slot]
		enemy_forced_equipment.append(item if item != null and not economy and not item.economy and not item.player_only else null)
		enemy_forced_finish.append(null if economy or (deck_finish[slot] != null and deck_finish[slot].player_only) else deck_finish[slot])
		var mirrored := deck_upgrade[slot]
		var mirror_tree := tree_for(figure)
		if economy or (mirror_tree != null and mirror_tree.enemy_excluded_paths.has(mirrored.x)):
			mirrored = NO_UPGRADE  # (a path that only means something against the AI, like Shieldon's Decoy, is not copied)
		enemy_forced_upgrade.append(mirrored)


## Tops the lineup up to the act's enemy count with Grunts in free spots: the spot farthest from
## everything already placed, clear of the arena's walls and pins.
func _fill_with_grunts(encounter: EncounterData) -> void:
	var want := _enemy_count()
	while enemies.size() < want:
		_add_grunt(encounter.arena)


## Adds one Grunt to the lineup in the free spot farthest from everything already placed (clear of the
## arena's walls and pins). If any enemy uses the default row, the Grunt does too.
func _add_grunt(arena_data: ArenaData) -> void:
	var grunt := config.registry.random_grunt()
	var best := Vector2.INF
	var best_gap := -1.0
	if not enemy_positions.has(Vector2.INF):
		for y in [150.0, 270.0, 390.0]:
			for x in [130.0, 290.0, 450.0, 610.0, 770.0]:
				var spot := Vector2(x, y)
				if arena_data != null and arena_data.blocks_circle(spot, grunt.radius + 10.0):
					continue
				var gap := INF
				for i in enemies.size():
					gap = minf(gap, spot.distance_to(enemy_positions[i]) - enemies[i].radius)
				if gap > best_gap:
					best_gap = gap
					best = spot
		if best_gap < grunt.radius + 20.0:
			best = Vector2.INF  # no room: it takes a default slot
	enemies.append(grunt)
	enemy_elite.append(false)
	enemy_boosts.append({})
	enemy_positions.append(best)
	if enemy_forced_equipment.size() == enemies.size() - 1:  # (the forced lists are padded together)
		enemy_forced_equipment.append(null)
		enemy_forced_finish.append(null)
		enemy_forced_upgrade.append(NO_UPGRADE)


## The minigame penalty, if set: the next combat gets +1 Grunt or one enemy gets a compatible finish,
## upgrade or equipment item. Then the flag clears.
func _apply_minigame_penalty() -> void:
	if not minigame_penalty:
		return
	minigame_penalty = false
	harder_fight = true  # (this fight pays better: see build_rewards)
	var can_add_grunt := node.type != MapNode.Type.BOSS and not enemies_in_row
	if asc(config.ascension.level_events) and can_add_grunt:  # Harsher Events: BOTH penalties (the extra Grunt, then gear on an enemy below)
		_add_penalty_grunt()
	elif can_add_grunt and (randf() < 0.5 or enemies.is_empty()):
		# (_add_grunt appends to the gear list too, which the caller filled for the original enemies only)
		_add_penalty_grunt()
		return
	if enemies.is_empty():
		return  # (Fat Man has no bodies to upgrade)
	var index := randi_range(0, enemies.size() - 1)
	var figure := enemies[index]
	var choices: Array[String] = []
	if enemy_gear[index].finish == null and GearRules.pick(enemy_finish_pool(), figure) != null:
		choices.append("finish")
	if enemy_gear[index].equipment == null:
		choices.append("equipment")
	if enemy_gear[index].upgrade.x < 0 and tree_for(figure) != null:
		choices.append("upgrade")
	if choices.is_empty():
		if can_add_grunt and not asc(config.ascension.level_events):
			_add_penalty_grunt()
		return
	match choices.pick_random():
		"finish":
			enemy_gear[index].finish = GearRules.pick(enemy_finish_pool(), figure)
		"equipment":
			var items: Array[EquipmentData] = []
			for item in config.equipment_pool:
				if not item.economy and not item.player_only:
					items.append(item)
			var picked := GearRules.pick(items, figure)
			if picked != null:
				enemy_gear[index].equipment = picked
		"upgrade":
			enemy_gear[index].upgrade = Vector2i(randi_range(0, 1), 1)
	penalty_text = ("Penalty: +1 Grunt and a %s is upgraded" if asc(config.ascension.level_events) and can_add_grunt else "Penalty: a %s is upgraded") % figure.display_name


func _add_penalty_grunt() -> void:
	_add_grunt(encounter_arena)
	enemy_gear.append({"finish": null, "equipment": null, "upgrade": NO_UPGRADE})  # (this runs after the gear rolls)
	penalty_text = "Penalty: +1 Grunt"


## A map event this run has not seen yet (all seen = they become available again), or null if there are none.
func _pick_event() -> EventData:
	var fresh: Array[EventData] = []
	var allowed: Array[EventData] = []
	for candidate in config.event_pool:
		if (candidate.acts.is_empty() or candidate.acts.has(act + 1)) and not (candidate.unless_hat_man_met and hat_man != HAT_NONE):
			allowed.append(candidate)
	for candidate in allowed:
		if not used_events.has(candidate):
			fresh.append(candidate)
	if fresh.is_empty() and not allowed.is_empty():
		for candidate in allowed:
			used_events.erase(candidate)
		fresh.append_array(allowed)
	if fresh.is_empty():
		return null
	var chosen: EventData = fresh.pick_random()
	used_events.append(chosen)
	return chosen


## Moves a deck slot (figure plus its finish, upgrade and equipment) to another position. The deck order is
## the order of the starting positions on the deck strip in combat, and it is saved with the run.
func move_deck_slot(from: int, to: int) -> void:
	if from == to or from < 0 or to < 0 or from >= deck.size() or to >= deck.size():
		return
	_sync_flags()
	for list in [deck, deck_equipment, deck_finish, deck_upgrade, deck_locked, deck_bruised, deck_equipment2, deck_hardened, deck_scaler]:
		var value = list.pop_at(from)
		list.insert(to, value)
	autosave()  # (does nothing while a node is being played)


## Removes a figure from the deck for good (its equipment goes back to the inventory). Never removes the
## last figure. Returns whether it was removed.
func remove_deck_slot(slot: int) -> bool:
	if deck.size() <= 1 or slot < 0 or slot >= deck.size():
		return false
	_sync_flags()
	if deck_equipment[slot] != null and not deck_locked[slot]:
		equipment_inventory.append(deck_equipment[slot])
	if deck_equipment2[slot] != null:
		equipment_inventory.append(deck_equipment2[slot])
	deck_equipment2.remove_at(slot)
	deck_hardened.remove_at(slot)
	deck_scaler.remove_at(slot)
	deck_locked.remove_at(slot)
	deck_bruised.remove_at(slot)
	deck.remove_at(slot)
	deck_equipment.remove_at(slot)
	deck_finish.remove_at(slot)
	deck_upgrade.remove_at(slot)
	return true


## Random layout from the pool, not the same as last time, and only ones a creeping boss can use
## when there is one.
func _pick_arena() -> void:
	# Boss fights are always on the fully open layout (no walls, pins or patches).
	if node != null and node.type == MapNode.Type.BOSS and config.boss_arena != null:
		arena = config.boss_arena
		return
	if encounter_arena != null:  # a hand-made encounter brings its own layout
		arena = encounter_arena
		return
	var has_creeper := false
	for enemy in enemies:
		if enemy.creep_distance > 0.0:
			has_creeper = true
	# Roll a difficulty from this act's odds, then an arena of it (never the same twice in a row).
	var odds := arena_odds()
	var order: Array[int] = []  # difficulties still possible, weighted
	var weights: Array[float] = []
	for d in 3:
		if not encounter_arena_difficulties.is_empty() and not encounter_arena_difficulties.has(d):
			continue  # (an encounter that only allows some difficulties)
		order.append(d)
		weights.append(maxf(odds[d], 0.0))
	var picked: ArenaData = null
	while not order.is_empty() and picked == null:
		var total := 0.0
		for w in weights:
			total += w
		var index := 0
		if total > 0.0:
			var roll := randf() * total
			for i in order.size():
				roll -= weights[i]
				if roll <= 0.0:
					index = i
					break
		else:
			index = randi() % order.size()
		var candidates := _arena_candidates(order[index], has_creeper)
		if not candidates.is_empty():
			picked = candidates.pick_random()
		else:  # no arena of that difficulty: roll again among the others
			order.remove_at(index)
			weights.remove_at(index)
	if picked == null:
		var any: Array[ArenaData] = []
		for candidate in config.arenas:
			if not encounter_excluded_arenas.has(candidate):
				any.append(candidate)
		picked = any.pick_random() if not any.is_empty() else null
	arena = picked


## Arenas of one difficulty that can be used now (not the last one; creeper-safe when a creeper is in the fight).
func _arena_candidates(difficulty: int, has_creeper: bool) -> Array[ArenaData]:
	var result: Array[ArenaData] = []
	for candidate in config.arenas:
		if candidate.difficulty == difficulty and candidate != arena and not encounter_excluded_arenas.has(candidate) and (candidate.creeper_safe or not has_creeper):
			result.append(candidate)
	return result


## A random arena of `difficulty` that is not the previous one (any of that difficulty if there is no other).
func _random_arena_of(difficulty: int) -> ArenaData:
	var result := _arena_candidates(difficulty, false)
	if result.is_empty():
		for candidate in config.arenas:
			if candidate.difficulty == difficulty:
				result.append(candidate)
	return result.pick_random() if not result.is_empty() else null


## The arena difficulty weights (Easy, Medium, Hard) for the combat being built. The easy start is all Easy
## (Easy or Medium at Ascension 12); Ascension 12 shifts every act one step harder.
func arena_odds() -> Vector3:
	var table := config.arena_odds_by_act
	if table.is_empty():
		return Vector3(1, 0, 0)
	var index := clampi(act, 0, table.size() - 1)
	if easy_start:
		return table[0] if asc(config.ascension.level_terrain) else Vector3(1, 0, 0)
	if asc(config.ascension.level_terrain):
		if act >= table.size() - 1:
			return config.ascension.terrain_act3_odds
		return table[index + 1]
	return table[index]


## True for the first regular combats of act 1 (the easy start). Only valid while `regular_combats_played` has not been bumped.
func easy_start_active() -> bool:
	return act == 0 and regular_combats_played < config.easy_start_combats and node != null and node.type == MapNode.Type.COMBAT \
			and sandbox_encounter == null


## A light encounter for the second combat of act 1 (null if the pool is empty).
func _pick_easy_encounter() -> EncounterData:
	var pool: Array[EncounterData] = []
	for encounter in config.easy_encounters:
		if not _rejected_encounters.has(encounter):
			pool.append(encounter)
	if pool.is_empty():
		pool.assign(config.easy_encounters)
	return pool.pick_random() if not pool.is_empty() else null


## Sandbox mode: an empty enemy side (the sandbox then adds figures itself).
func clear_lineup() -> void:
	current_encounter = null
	enemies.clear()
	enemy_elite.clear()
	enemy_boosts.clear()
	enemy_positions.clear()
	enemy_gear.clear()
	enemy_forced_equipment.clear()
	enemy_forced_finish.clear()
	enemy_forced_upgrade.clear()
	enemy_relics.clear()
	elite_encounter = false
	encounter_name = ""
	encounter_arena = null
	enemy_flick_per_unit = false
	enemies_in_row = false
	enemy_flicks_per_turn = 1
	boss_summons.clear()


## Which independent Hat Man (if any) joins the fight being played: "hostile" (act 2, regular combats only), "ally" (act 3,
## regular combats and elites, never bosses) or "".
func hat_man_role() -> String:
	if node == null:
		return ""
	if hat_man == HAT_HOSTILE and act == 1 and node.type == MapNode.Type.COMBAT:
		return "hostile"
	if hat_man == HAT_ALLY and act == 2 and (node.type == MapNode.Type.COMBAT or node.type == MapNode.Type.ELITE):
		return "ally"
	return ""
