class_name RunSave
extends RefCounted
## Saving and loading the current run (user://run_save.json). Everything is stored by resource path (figures,
## relics, powers, equipment, finishes, upgrades, bosses, encounters, events, arenas are all .tres files),
## plus the numbers and the act's map. `RunManager` is passed in as `run` (no direct reference, so there is
## no parse cycle with the autoload). The game autosaves whenever the player arrives at the map screen.
## `pending_node` is the map node the player entered after that save (-1 = none): quitting inside it and
## pressing Continue enters it again from the start (the lineup is the same: see RunManager.enter_node).

const PATH := "user://run_save.json"
const VERSION := 1


static func has_save() -> bool:
	return FileAccess.file_exists(PATH)


static func delete() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


## Writes the whole run. `pending_node` = -1 (we are on the map).
static func save(run, pending_node := -1) -> void:
	var map_nodes := []
	for node in run.map.nodes:
		map_nodes.append({"id": node.id, "column": node.column, "lane": node.lane, "type": node.type,
				"next": node.next, "visited": node.visited})
	var data := {
		"version": VERSION,
		"seed": run.run_seed,
		"ascension": run.ascension,
		"ascension_version": AscensionProgress.VERSION,
		"act": run.act,
		"current_node": run.current_node,
		"pending_node": pending_node,
		"money": run.money,
		"money_spent": run.money_spent,
		"first_combat_played": run.first_combat_played,
		"reset_used": run.reset_used,
		"hat_man": run.hat_man,
		"shrine_pending": run.shrine_pending,
		"power_drop_chance": run.power_drop_chance,
		"equipment_drop_chance": run.equipment_drop_chance,
		"regular_combats_played": run.regular_combats_played,
		"minigame_penalty": run.minigame_penalty,
		"harder_fight": run.harder_fight,
		"penalty_text": run.penalty_text,
		"deck": _paths(run.deck),
		"picked": _paths(run.picked_figures),
		"deck_equipment": _paths(run.deck_equipment),
		"deck_equipment2": _paths(run.deck_equipment2),
		"deck_hardened": run.deck_hardened.duplicate(),
		"deck_scaler": run.deck_scaler.duplicate(true),
		"team_power_bonus": run.team_power_bonus,
		"upgradler_deaths": run.upgradler_deaths,
		"upgradler_kills": run.upgradler_kills,
		"upgradler_squad_kills": run.upgradler_squad_kills,
		"upgrade_grants": run.upgrade_grants,
		"team_knock_bonus": run.team_knock_bonus,
		"deck_finish": _paths(run.deck_finish),
		"deck_locked": run.deck_locked.duplicate(),
		"deck_bruised": run.deck_bruised.duplicate(),
		"deck_upgrade_state": _states(run.deck_upgrade),
		"equipment_inventory": _paths(run.equipment_inventory),
		"relics": _paths(run.relics),
		"powers": _paths(run.powers),
		"act_bosses": _paths(run.act_bosses),
		"used_encounters": _paths(run.used_encounters),
		"fought_elites": _paths(run.fought_elites),
		"last_fight_signature": run.last_fight_signature,
		"used_events": _paths(run.used_events),
		"arena": _path(run.arena),
		"map": {"columns": run.map.columns, "lanes": run.map.lanes, "boss_id": run.map.boss_id, "nodes": map_nodes},
	}
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file == null:
		push_warning("[save] could not write %s" % PATH)
		return
	file.store_string(JSON.stringify(data, "\t"))


## Remembers that the player entered a map node after the last save (a small edit of the saved file).
static func set_pending(node_id: int) -> void:
	var data := _read()
	if data.is_empty():
		return
	data["pending_node"] = node_id
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data, "\t"))


## Edits one key of the saved file (the Reset button was used: quitting and continuing must not give it back).
static func patch(key: String, value) -> void:
	var data := _read()
	if data.is_empty():
		return
	data[key] = value
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data, "\t"))


## Takes a relic out of the saved file (Lizard's Foot was used up).
static func drop_relic(relic: Resource) -> void:
	var data := _read()
	if data.is_empty():
		return
	var list: Array = data.get("relics", [])
	list.erase(_path(relic))
	patch("relics", list)


## Loads the saved run into `run`. Returns the pending node id (-1 = none), or -2 if there is no usable save.
static func load_into(run) -> int:
	var data := _read()
	if data.is_empty():
		return -2
	run.run_seed = int(data.get("seed", 0))
	run.ascension = int(data.get("ascension", 0))
	if int(data.get("ascension_version", 1)) < AscensionProgress.VERSION:  # (saved before the new level 5 was inserted)
		run.ascension = AscensionProgress.migrate_level(run.ascension, int(data.get("ascension_version", 1)))
	run.in_second_boss = false
	run.act = int(data.get("act", 0))
	run.current_node = int(data.get("current_node", -1))
	run.money = int(data.get("money", 0))
	run.money_spent = int(data.get("money_spent", 0))
	run.first_combat_played = bool(data.get("first_combat_played", true))
	run.reset_used = bool(data.get("reset_used", false))
	run.hat_man = int(data.get("hat_man", 0))
	run.shrine_pending = int(data.get("shrine_pending", 0))
	run.power_drop_chance = float(data.get("power_drop_chance", run.config.rewards.drop_start_chance))
	run.equipment_drop_chance = float(data.get("equipment_drop_chance", run.config.rewards.drop_start_chance))
	run.regular_combats_played = int(data.get("regular_combats_played", 99))  # old saves: no easy start
	run.minigame_penalty = bool(data.get("minigame_penalty", false))
	run.harder_fight = bool(data.get("harder_fight", false))
	run.penalty_text = str(data.get("penalty_text", ""))

	run.deck.clear()
	run.deck_equipment.clear()
	run.deck_equipment2.clear()
	run.deck_hardened.clear()
	run.deck_finish.clear()
	run.deck_upgrade.clear()
	var deck_paths: Array = data.get("deck", [])
	for i in deck_paths.size():
		var removed: bool = REMOVED_FIGURES.has(str(deck_paths[i]))
		var figure = _load(REMOVED_FIGURES[deck_paths[i]] if removed else deck_paths[i])
		run.deck.append(figure if figure is FigureData else run.config.starting_figure)
		run.deck_equipment.append(_item(data, "deck_equipment", i, EquipmentData))
		run.deck_equipment2.append(_item(data, "deck_equipment2", i, EquipmentData))
		var hardened: Array = data.get("deck_hardened", [])
		run.deck_hardened.append(float(hardened[i]) if i < hardened.size() else 0.0)
		run.deck_finish.append(_item(data, "deck_finish", i, FinishData))
		# (a removed figure's replacement starts with no upgrades: the old tiers belonged to its old tree)
		run.deck_upgrade.append(RunManager.NO_UPGRADE if removed else _upgrade_state(data, i, run.deck[i]))
	run.deck_scaler.clear()
	var growths: Array = data.get("deck_scaler", [])
	for i in run.deck.size():
		var growth: Dictionary = run.new_growth()
		if i < growths.size() and growths[i] is Dictionary:
			growth = {"kills": int(growths[i].get("kills", 0)), "power": float(growths[i].get("power", 1.0)),
					"mass": float(growths[i].get("mass", 0.0)), "knock": float(growths[i].get("knock", 0.0))}
		run.deck_scaler.append(growth)
	run.team_power_bonus = float(data.get("team_power_bonus", 0.0))
	run.upgradler_deaths = int(data.get("upgradler_deaths", 0))  # (the old "upgradler_flicks" key is ignored)
	run.upgradler_kills = int(data.get("upgradler_kills", 0))
	run.upgradler_squad_kills = int(data.get("upgradler_squad_kills", 0))
	run.upgrade_grants = int(data.get("upgrade_grants", 0))
	run.team_knock_bonus = float(data.get("team_knock_bonus", 0.0))
	run.deck_locked.clear()
	run.deck_bruised.clear()
	for i in run.deck.size():
		run.deck_locked.append(i < (data.get("deck_locked", []) as Array).size() and bool(data.deck_locked[i]) and run.deck_equipment[i] != null)
		run.deck_bruised.append(i < (data.get("deck_bruised", []) as Array).size() and bool(data.deck_bruised[i]))
	run.picked_figures.clear()
	for path in data.get("picked", []):
		var picked = _load(REMOVED_FIGURES.get(path, path))
		if picked is FigureData:
			run.picked_figures.append(picked)
	run.equipment_inventory.clear()
	for path in data.get("equipment_inventory", []):
		var item = _load(path)
		if item is EquipmentData:
			run.equipment_inventory.append(item)
	run.relics.clear()
	for path in data.get("relics", []):
		var relic = _load(path)
		if relic is RelicData:
			run.relics.append(relic)  # (not add_relic: on_acquired effects are already in the saved deck etc.)
	run.powers.clear()
	for path in data.get("powers", []):
		var power = _load(path)
		run.powers.append(power if power is PowerData else null)
	run.sync_power_slots()
	while run.powers.size() < run.power_slot_count():
		run.powers.append(null)
	run.act_bosses.clear()
	for path in data.get("act_bosses", []):
		var boss = _load(path)
		if boss is BossData:
			run.act_bosses.append(boss)
	run.used_encounters.clear()
	for path in data.get("used_encounters", []):
		var encounter = _load(path)
		if encounter is EncounterData:
			run.used_encounters.append(encounter)
	run.last_fight_signature = str(data.get("last_fight_signature", ""))
	run.fought_elites.clear()
	for path in data.get("fought_elites", []):
		var elite = _load(path)
		if elite is EncounterData:
			run.fought_elites.append(elite)
	run.used_events.clear()
	for path in data.get("used_events", []):
		var event = _load(path)
		if event is EventData:
			run.used_events.append(event)
	var arena = _load(data.get("arena", ""))
	run.arena = arena if arena is ArenaData else null

	var map_data: Dictionary = data.get("map", {})
	var map := ActMap.new()
	map.columns = int(map_data.get("columns", 6))
	map.lanes = int(map_data.get("lanes", 4))
	map.boss_id = int(map_data.get("boss_id", -1))
	for entry in map_data.get("nodes", []):
		var node := MapNode.new()
		node.id = int(entry.id)
		node.column = int(entry.column)
		node.lane = int(entry.lane)
		node.type = int(entry.type)
		node.visited = bool(entry.visited)
		for target in entry.next:
			node.next.append(int(target))
		map.nodes.append(node)
	if map.nodes.is_empty() or run.deck.is_empty() or run.act_bosses.size() <= run.act:
		return -2  # a damaged save
	run.map = map
	return int(data.get("pending_node", -1))


static func _read() -> Dictionary:
	if not has_save():
		return {}
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary and int(parsed.get("version", 0)) == VERSION:
		return parsed
	return {}


static func _path(resource: Resource) -> String:
	if resource == null:
		return ""
	if resource.resource_path == "":
		push_warning("[save] a resource without a file path was not saved: %s" % resource)
	return resource.resource_path


## Upgrades are saved as [path, tier] per deck slot.
static func _states(list: Array) -> Array:
	var out: Array = []
	for state in list:
		out.append([state.x, state.y])
	return out


## The old single figure-specific upgrades became tiers of the new trees (the file name says which): an owned old
## upgrade becomes that tier and the lower tiers of its path are filled in (a tier is its position in the path).
const OLD_UPGRADES := {
	"aggro_bom_upgrade": [0, 1], "big_belly_upgrade": [0, 1], "big_bunch_upgrade": [0, 1], "big_gulp_upgrade": [0, 1],
	"bombo_upgrade": [0, 2], "cha_ching_upgrade": [0, 1], "duwall_upgrade": [0, 2], "ghost_upgrade": [0, 3],
	"glue_guy_upgrade": [0, 1], "magnet_upgrade": [0, 1], "powerhouse_upgrade": [0, 1], "pusher_upgrade": [0, 1],
	"rallying_cry_upgrade": [0, 3], "sneaky_bomber_upgrade": [0, 2], "speedo_upgrade": [0, 1],
	"splitter_upgrade": [0, 1], "twin_rockets_upgrade": [0, 2],
}


static func _upgrade_state(data: Dictionary, index: int, figure: FigureData) -> Vector2i:
	var states: Array = data.get("deck_upgrade_state", [])
	if index < states.size():
		return Vector2i(int(states[index][0]), int(states[index][1]))
	var old: Array = data.get("deck_upgrade", [])  # a save from before the upgrade trees
	if index < old.size() and old[index] is String and old[index] != "":
		var key: String = String(old[index]).get_file().get_basename()
		if OLD_UPGRADES.has(key) and RunManager.tree_for(figure) != null:
			return Vector2i(OLD_UPGRADES[key][0], OLD_UPGRADES[key][1])
	return Vector2i(-1, 0)


static func _paths(list: Array) -> Array:
	var paths := []
	for resource in list:
		paths.append(_path(resource))
	return paths


## Figures taken out of the game -> what a saved run gets instead (Firecracker became a Land Miner).
const REMOVED_FIGURES := {"res://resources/figures/firecracker.tres": "res://resources/figures/land_miner.tres"}


static func _load(path) -> Resource:
	if path is String and path != "" and ResourceLoader.exists(path):
		return load(path)
	return null


static func _item(data: Dictionary, key: String, index: int, type) -> Resource:
	var paths: Array = data.get(key, [])
	if index >= paths.size():
		return null
	var item := _load(paths[index])
	return item if is_instance_of(item, type) else null
