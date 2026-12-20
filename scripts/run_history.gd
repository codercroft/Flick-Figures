class_name RunHistory
extends RefCounted
## The player's long-term records, saved in user://run_history.json and kept between sessions:
##  - `runs`: one entry per finished run (see record_run for the fields)
##  - `seen`: the figures the player has ever met (offered in a draft or shop, owned, or faced as an enemy),
##    which is what unlocks them in the Compendium.
## Everything is static, so any script can call RunHistory.mark_seen(figure). Figures are stored by resource path.

const PATH := "user://run_history.json"
const VERSION := 1

static var _data := {}
static var _loaded := false


# --- Seen figures (Compendium unlocks) ----------------------------------------------------

static func mark_seen(figure: FigureData) -> void:
	if figure == null or figure.resource_path == "":
		return
	_load()
	var seen: Array = _data.seen
	if not seen.has(figure.resource_path):
		seen.append(figure.resource_path)
		_save()


static func mark_seen_all(figures: Array) -> void:
	for figure in figures:
		mark_seen(figure)


## A boss counts as met once it was fought (stored by the boss's resource path in the same list).
static func mark_boss_seen(boss: BossData) -> void:
	if boss == null or boss.resource_path == "":
		return
	_load()
	var seen: Array = _data.seen
	if not seen.has(boss.resource_path):
		seen.append(boss.resource_path)
		_save()


## An elite counts as met once it was fought (stored as "elite:<name>" in the same list).
static func mark_elite_seen(encounter: EncounterData) -> void:
	if encounter == null:
		return
	_load()
	var key := "elite:" + encounter.display_name
	var seen: Array = _data.seen
	if not seen.has(key):
		seen.append(key)
		_save()


static func is_elite_seen(encounter: EncounterData) -> bool:
	_load()
	return _data.seen.has("elite:" + encounter.display_name)


## Fought before: recorded directly, or (older saves) its first body was met and the boss has no display figure of its own.
static func is_boss_seen(boss: BossData) -> bool:
	_load()
	if _data.seen.has(boss.resource_path):
		return true
	return boss.display_figure == null and not boss.enemies.is_empty() and _data.seen.has(boss.enemies[0].resource_path)


## Relics, equipment, powers and finishes the player has met (owned, offered in a reward or a shop): the Compendium's other tabs.
static func mark_item_seen(item: Resource) -> void:
	if item == null or item.resource_path == "":
		return
	_load()
	var key := "item:" + item.resource_path
	if not _data.seen.has(key):
		_data.seen.append(key)
		_save()


static func mark_items_seen(items: Array) -> void:
	for item in items:
		mark_item_seen(item)


static func is_item_seen(item: Resource) -> bool:
	_load()
	return item != null and _data.seen.has("item:" + item.resource_path)


static func is_seen(figure: FigureData) -> bool:
	_load()
	return figure != null and _data.seen.has(figure.resource_path)


# --- Recording a run ---------------------------------------------------------------------

## Adds a finished run. `run` is the RunManager (passed in, no direct reference).
## Fields: ts (unix time), date, won, act (1-based act reached), acts (total), node (text), boss (the boss that
## ended a lost run, "" otherwise), deck [{figure, name, finish, upgrade, equipment}], relics [names],
## picked [{figure, name}] (every figure the player took during the run, in order).
static func record_run(run, won: bool) -> void:
	_load()
	var deck := []
	run._sync_flags()
	for i in run.deck.size():
		deck.append({
			"figure": run.deck[i].resource_path,
			"name": run.deck[i].display_name,
			"finish": run.deck_finish[i].display_name if run.deck_finish[i] != null else "",
			"upgrade": run.upgrade_summary(i),
			"equipment": run.deck_equipment[i].display_name if run.deck_equipment[i] != null else "",
			"finish_path": run.deck_finish[i].resource_path if run.deck_finish[i] != null else "",
			"equipment_path": run.deck_equipment[i].resource_path if run.deck_equipment[i] != null else "",
			"upgrade_state": [run.deck_upgrade[i].x, run.deck_upgrade[i].y],
			"equipment2_path": run.deck_equipment2[i].resource_path if run.deck_equipment2[i] != null else "",
			"locked": run.deck_locked[i],
			"hardened": run.deck_hardened[i],
			"growth": run.deck_scaler[i].duplicate(),
		})
	var relics := []
	var relic_paths := []
	for relic in run.relics:
		relics.append(relic.display_name)
		relic_paths.append(relic.resource_path)
	var power_paths := []  # one entry per power slot ("" = empty), so the slots come back as they were
	for power in run.powers:
		power_paths.append(power.resource_path if power != null else "")
	var picked := []
	for figure in run.picked_figures:
		picked.append({"figure": figure.resource_path, "name": figure.display_name})
	var node_text := "Act cleared" if won else "Start of the act"
	var boss_name := ""
	if run.node != null:
		node_text = "Boss" if run.node.type == MapNode.Type.BOSS else "%s, stop %d" % [MapNode.type_name(run.node.type), run.node.column + 1]
		if not won and run.node.type == MapNode.Type.BOSS and run.boss != null:
			boss_name = run.boss.display_name
	_data.runs.append({
		"ts": int(Time.get_unix_time_from_system()),
		"date": Time.get_datetime_string_from_system(false, true).left(16),
		"won": won,
		"ascension": run.ascension,
		"asc_version": AscensionProgress.VERSION,
		"act": run.act + 1,
		"acts": run.config.acts,
		"node": node_text,
		"boss": boss_name,
		"deck": deck,
		"relics": relics,
		"relic_paths": relic_paths,
		"power_paths": power_paths,
		"team_power_bonus": run.team_power_bonus,
		"team_knock_bonus": run.team_knock_bonus,
		"number": _data.runs.size() + 1,
		"exact": true,  # saved with every field a sandbox copy needs (older entries only have names / part of it)
		"picked": picked,
	})
	_save()


# --- Reading -----------------------------------------------------------------------------

## Finished runs, newest first.
static func runs() -> Array:
	_load()
	for i in _data.runs.size():
		if not _data.runs[i].has("number"):
			_data.runs[i]["number"] = i + 1  # (older entries: their place in the list)
	var list: Array = _data.runs.duplicate()
	list.reverse()
	return list


## How completely a history entry can be copied into the sandbox: "exact" (every field was recorded), "no_powers" (upgrades,
## gear and relics were recorded, powers / second items / growth were not) or "names" (older: figure names, part of the gear).
static func copy_quality(entry: Dictionary) -> String:
	if bool(entry.get("exact", false)):
		return "exact"
	if entry.has("relic_paths"):
		var has_states := true
		for slot in entry.deck:
			has_states = has_states and slot.has("upgrade_state")
		if has_states:
			return "no_powers"
	return "names"


## {runs, wins, win_rate (0-1), furthest_act}.
static func overall_stats() -> Dictionary:
	_load()
	var wins := 0
	var furthest := 0
	for entry in _data.runs:
		if entry.won:
			wins += 1
		furthest = maxi(furthest, int(entry.act))
	var count: int = _data.runs.size()
	return {"runs": count, "wins": wins, "win_rate": float(wins) / count if count > 0 else 0.0, "furthest_act": furthest}


## Level names from before "Upgraded Enemies" was inserted as level 5 (history entries with no `asc_version` and a level
## of 5 or more keep their stored number and show these names; they are counted apart from today's levels).
const LEGACY_NAMES := ["Base game", "Geared Enemies", "Harsher Events", "Rising Threat", "Leaner Economy", "Hardened Elites",
		"Fewer Offers", "Elite Relics", "Boss Upgrades", "Bigger Squads", "Double Boss"]
## The same for entries saved under version 2 (before "Light Pockets" was inserted as level 8).
const LEGACY_NAMES_V2 := ["Base game", "Geared Enemies", "Harsher Events", "Rising Threat", "Leaner Economy", "Upgraded Enemies",
		"Hardened Elites", "Fewer Offers", "Elite Relics", "Boss Upgrades", "Bigger Squads", "Double Boss", "Rough Terrain"]


## The same for entries saved under version 3 (before "No Training Wheels" was inserted as level 4).
const LEGACY_NAMES_V3 := ["Base game", "Geared Enemies", "Harsher Events", "Rising Threat", "Leaner Economy", "Upgraded Enemies",
		"Hardened Elites", "Fewer Offers", "Light Pockets", "Elite Relics", "Boss Upgrades", "Bigger Squads", "Double Boss", "Rough Terrain"]


static func is_legacy_level(entry: Dictionary) -> bool:
	var version := int(entry.get("asc_version", 1))
	return version < AscensionProgress.VERSION and int(entry.get("ascension", 0)) >= int(AscensionProgress.SHIFT_FROM[version])


## "Ascension 6: Fewer Offers" for an entry (the name as it was at the time for older entries, marked "old").
static func ascension_label(entry: Dictionary, config: AscensionConfig) -> String:
	var level := int(entry.get("ascension", 0))
	if level <= 0:
		return ""
	if is_legacy_level(entry):
		var version := int(entry.get("asc_version", 1))
		var names: Array = LEGACY_NAMES if version < 2 else (LEGACY_NAMES_V2 if version < 3 else LEGACY_NAMES_V3)
		var old_name: String = names[level] if level < names.size() else "?"
		return "Ascension %d (old: %s)" % [level, old_name]
	return "Ascension %d" % level


## Per Ascension level: an array of {label, level, legacy, runs, wins}, sorted, for every level that has finished runs
## (old runs count as level 0). Works for any number of levels.
static func ascension_stats() -> Array:
	_load()
	var groups := {}
	for entry in _data.runs:
		var level := int(entry.get("ascension", 0))
		var legacy := is_legacy_level(entry)
		var key := "%s%d" % ["old%d " % int(entry.get("asc_version", 1)) if legacy else "", level]
		if not groups.has(key):
			groups[key] = {"level": level, "legacy": legacy, "runs": 0, "wins": 0,
					"label": "Ascension %d%s" % [level, " (old level)" if legacy else ""]}
		groups[key].runs += 1
		if entry.won:
			groups[key].wins += 1
	var list: Array = groups.values()
	list.sort_custom(func(a, b): return a.level < b.level or (a.level == b.level and a.legacy and not b.legacy))
	return list


## Per figure, keyed by resource path: {name, picked, in_deck, wins, win_rate (-1 if never in a final deck)}.
## "picked" counts every time it was taken, "in_deck" the runs it ended in the final deck (once per run), "wins"
## those runs that were won.
static func figure_stats() -> Dictionary:
	_load()
	var stats := {}
	for entry in _data.runs:
		for pick in entry.picked:
			_figure_entry(stats, pick.figure, pick.name).picked += 1
		var in_this_run := {}
		for slot in entry.deck:
			in_this_run[slot.figure] = slot.name
		for path in in_this_run:
			var record := _figure_entry(stats, path, in_this_run[path])
			record.in_deck += 1
			if entry.won:
				record.wins += 1
	for path in stats:
		var record: Dictionary = stats[path]
		record["win_rate"] = float(record.wins) / record.in_deck if record.in_deck > 0 else -1.0
	return stats


## The stats of one figure (zeros if it never showed up).
static func stats_for(figure: FigureData) -> Dictionary:
	var all := figure_stats()
	return all.get(figure.resource_path, {"name": figure.display_name, "picked": 0, "in_deck": 0, "wins": 0, "win_rate": -1.0})


## Figure stats as a list, best first. `by` = "picked" (most picked) or "win_rate" (highest win rate; figures
## that never made a final deck go last).
static func ranked_figures(by: String) -> Array:
	var list := figure_stats().values()
	list.sort_custom(func(a, b):
		if by == "win_rate":
			if a.win_rate != b.win_rate:
				return a.win_rate > b.win_rate
			if a.in_deck != b.in_deck:
				return a.in_deck > b.in_deck
		elif a.picked != b.picked:
			return a.picked > b.picked
		return a.name < b.name)
	return list


static func _figure_entry(stats: Dictionary, path: String, figure_name: String) -> Dictionary:
	if not stats.has(path):
		stats[path] = {"name": figure_name, "picked": 0, "in_deck": 0, "wins": 0, "win_rate": -1.0}
	return stats[path]


# --- Storage -----------------------------------------------------------------------------

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_data = {"version": VERSION, "runs": [], "seen": []}
	if not FileAccess.file_exists(PATH):
		return
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		_data.runs = parsed.get("runs", [])
		_data.seen = parsed.get("seen", [])


static func _save() -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file == null:
		push_warning("[history] could not write %s" % PATH)
		return
	file.store_string(JSON.stringify(_data, "\t"))
