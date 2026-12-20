class_name EncounterStore
extends RefCounted
## Saving fights built in the sandbox as EncounterData files and putting them into the game's pools.
## - On a device (or an export): `.tres` + a `.txt` text export go to `user_dir`; they are loaded into the pools at every start
##   (`merge_user`, called by RunManager._ready) and replace a repo encounter of the same name on that device only.
## - In the editor (desktop): the `.tres` goes straight into `repo_dir` and the pool arrays in `res://resources/run_config.tres` are
##   patched, so the change is ready to commit.
## The text export (`export_text`) is one block you can paste into a Claude Code prompt to add the encounter to the repo.

## Where device saves go (a test can point this somewhere else).
static var user_dir := "user://encounters"
## Where editor saves go.
static var repo_dir := "res://resources/encounters/saved"
const CONFIG_PATH := "res://resources/run_config.tres"
## Editor sessions write into res://; devices never do. Tests switch it off.
static var repo_writes := OS.has_feature("editor")
const POOLS := ["regular", "easy", "elite"]
const POOL_LABELS := ["Regular", "Easy pool", "Elite"]


static func pool_array(config: RunConfig, pool: String) -> Array:
	match pool:
		"elite":
			return config.elite_encounters
		"easy":
			return config.easy_encounters
		_:
			return config.regular_encounters


## "regular" / "easy" / "elite" for an encounter that is in a pool by name, else "" (an encounter can be in several: the first wins).
static func pool_of(config: RunConfig, encounter: EncounterData) -> String:
	for pool in ["elite", "regular", "easy"]:
		for other in pool_array(config, pool):
			if other == encounter or other.display_name == encounter.display_name:
				return pool
	return ""


static func find_by_name(config: RunConfig, display_name: String) -> EncounterData:
	for pool in POOLS:
		for other in pool_array(config, pool):
			if other.display_name == display_name:
				return other
	return null


## Every encounter in every pool: [{encounter, pool}].
static func all_encounters(config: RunConfig) -> Array:
	var list: Array = []
	for pool in POOLS:
		for encounter in pool_array(config, pool):
			list.append({"encounter": encounter, "pool": pool})
	return list


static func slug(display_name: String) -> String:
	var out := ""
	for ch in display_name.to_lower():
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	return out.trim_prefix("_").trim_suffix("_") if not out.strip_edges().is_empty() else "encounter"


## Only encounters saved from the sandbox can be deleted (files in the device folder, or in the repo folder from the editor).
static func can_delete(encounter: EncounterData) -> bool:
	var path := encounter.resource_path
	return path.begins_with(user_dir + "/") or (repo_writes and path.begins_with(repo_dir + "/"))


## Deletes a saved encounter: out of every pool, its file removed (and, in the editor, its line removed from run_config.tres).
static func delete(config: RunConfig, encounter: EncounterData) -> Dictionary:
	if not can_delete(encounter):
		return {"ok": false, "error": "%s is part of the game files and cannot be deleted here." % encounter.display_name}
	var path := encounter.resource_path
	for p in POOLS:
		var list := pool_array(config, p)
		for i in range(list.size() - 1, -1, -1):
			if list[i] == encounter or list[i].display_name == encounter.display_name:
				list.remove_at(i)
	if repo_writes and path.begins_with(repo_dir + "/"):
		var text := FileAccess.get_file_as_string(CONFIG_PATH)
		var cleaned := remove_from_config_text(text, path)
		if cleaned != "" and cleaned != text:
			var file := FileAccess.open(CONFIG_PATH, FileAccess.WRITE)
			if file != null:
				file.store_string(cleaned)
				file.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path) if path.begins_with("res://") or path.begins_with("user://") else path)
	var note := path.get_basename() + ".txt"
	if FileAccess.file_exists(note):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(note) if note.begins_with("user://") or note.begins_with("res://") else note)
	return {"ok": true, "error": ""}


## Removes the encounter file (`path`) from every pool array in run_config.tres' text, and its ext_resource line.
static func remove_from_config_text(text: String, path: String) -> String:
	var tag := RegEx.create_from_string('\\[ext_resource [^\\]]*path="%s"[^\\]]*\\]\n' % path.replace(".", "\\."))
	var found := tag.search(text)
	if found == null:
		return text
	var id := RegEx.create_from_string('id="([^"]+)"').search(found.get_string()).get_string(1)
	text = text.replace(found.get_string(), "")
	var out := PackedStringArray()
	var line_regex := RegEx.create_from_string('^(regular_encounters|easy_encounters|elite_encounters) = (Array\\[ExtResource\\("[^"]+"\\)\\]\\(\\[)(.*)(\\]\\))$')
	for line in text.split("\n"):
		var m := line_regex.search(line)
		if m == null:
			out.append(line)
			continue
		var items: Array = []
		for item in m.get_string(3).split(", ", false):
			if item != 'ExtResource("%s")' % id:
				items.append(item)
		out.append("%s = %s%s%s" % [m.get_string(1), m.get_string(2), ", ".join(items), m.get_string(4)])
	return "\n".join(out)


## Puts `encounter` into `pool` (in memory), replacing any encounter with the same name in every pool.
static func register(config: RunConfig, encounter: EncounterData, pool: String) -> void:
	for p in POOLS:
		var list := pool_array(config, p)
		for i in range(list.size() - 1, -1, -1):
			if list[i].display_name == encounter.display_name:
				list.remove_at(i)
	pool_array(config, pool).append(encounter)


## Loads every user:// encounter into the pools (called at startup). Returns how many were loaded.
static func merge_user(config: RunConfig) -> int:
	var dir := DirAccess.open(user_dir)
	if dir == null:
		return 0
	var count := 0
	for file in dir.get_files():
		if not file.ends_with(".tres"):
			continue
		var loaded := ResourceLoader.load("%s/%s" % [user_dir, file], "", ResourceLoader.CACHE_MODE_IGNORE) as EncounterData
		if loaded == null or loaded.enemies.is_empty():
			continue
		register(config, loaded, loaded.saved_pool if POOLS.has(loaded.saved_pool) else "regular")
		count += 1
	return count


## One EncounterEnemy per figure. `figures` = [{data, position (board space), upgrade (Vector2i), finish, equipment, boost (dict)}].
static func build_enemies(figures: Array) -> Array[EncounterEnemy]:
	var list: Array[EncounterEnemy] = []
	for f in figures:
		var enemy := EncounterEnemy.new()
		enemy.figure = f.data
		enemy.count = 1
		enemy.positions = [Vector2(snappedf(f.position.x, 0.1), snappedf(f.position.y, 0.1))] as Array[Vector2]
		var upgrade: Vector2i = f.get("upgrade", Vector2i(-1, 0))
		if upgrade.x >= 0 and (upgrade.y & 3) > 0:
			enemy.upgrade_path = upgrade.x
			enemy.upgrade_tier = upgrade.y & 3
		enemy.finish = f.get("finish")
		enemy.equipment = f.get("equipment")
		var boost: Dictionary = f.get("boost", {})
		if not boost.is_empty():
			enemy.mass_multiplier = boost.get("mass", 1.0)
			enemy.flick_power_multiplier = boost.get("power", 1.0)
			enemy.accuracy_multiplier = boost.get("accuracy", 1.0)
			enemy.bounce_bonus = boost.get("bounce", 0.0)
			enemy.ability_strength = boost.get("ability", 1.0)
			enemy.size_multiplier = boost.get("size", 1.0)
			enemy.ability_values = boost.get("ability_values", {}).duplicate()
		list.append(enemy)
	return list


## The new EncounterData. `base` (an encounter being edited, may be null) supplies every field the sandbox cannot show (flags,
## extra arenas...). `options`: name, act (1-3), pool, flicks, enemy_first, arena (ArenaData or null = random by difficulty).
static func build(figures: Array, options: Dictionary, base: EncounterData = null) -> EncounterData:
	var encounter: EncounterData = base.duplicate() if base != null else EncounterData.new()
	encounter.display_name = options.name
	encounter.enemies = build_enemies(figures)
	encounter.acts = [int(options.act)] as Array[int]
	encounter.enemy_flicks_per_turn = int(options.flicks)
	encounter.enemy_goes_first = bool(options.enemy_first)
	encounter.arena = options.get("arena")
	if encounter.arena == null:
		encounter.extra_arenas = [] as Array[ArenaData]
		encounter.hard_arena = null
	encounter.saved_pool = options.pool
	return encounter


## Saves `encounter` into `pool`. Returns {ok, path, where ("repo" or "device"), text (the paste block), error}.
static func save(config: RunConfig, encounter: EncounterData, pool: String) -> Dictionary:
	var existing := find_by_name(config, encounter.display_name)
	var path := ""
	var where := "device"
	if repo_writes:
		where = "repo"
		path = existing.resource_path if existing != null and existing.resource_path.begins_with("res://") and not existing.resource_path.contains("::") else "%s/%s.tres" % [repo_dir, slug(encounter.display_name)]
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	else:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(user_dir) if user_dir.begins_with("user://") else user_dir)
		path = "%s/%s.tres" % [user_dir, slug(encounter.display_name)]
	encounter.take_over_path(path)
	var error := ResourceSaver.save(encounter, path, ResourceSaver.FLAG_CHANGE_PATH)
	if error != OK:
		return {"ok": false, "error": "Could not write %s (error %d)" % [path, error]}
	var result := {"ok": true, "path": path, "where": where, "error": ""}
	if repo_writes:
		var text := FileAccess.get_file_as_string(CONFIG_PATH)
		var patched := patch_config_text(text, path, pool, slug(encounter.display_name))
		if patched != "" and patched != text:
			var file := FileAccess.open(CONFIG_PATH, FileAccess.WRITE)
			if file != null:
				file.store_string(patched)
				file.close()
			else:
				result.error = "Saved the encounter but could not patch run_config.tres."
	register(config, encounter, pool)
	var tres := FileAccess.get_file_as_string(path)
	result["text"] = export_text(encounter, pool, path, where, tres)
	if where == "device":
		var note := FileAccess.open("%s/%s.txt" % [user_dir, slug(encounter.display_name)], FileAccess.WRITE)
		if note != null:
			note.store_string(result.text)
			note.close()
	return result


## Adds the encounter file (`path`) to the pool array of `pool` in run_config.tres' text and removes it from the other pools.
## Pure function (tests run it on a string). Returns "" if the file does not look as expected.
static func patch_config_text(text: String, path: String, pool: String, id_hint: String) -> String:
	var tag := RegEx.create_from_string('\\[ext_resource [^\\]]*path="%s"[^\\]]*\\]' % path.replace(".", "\\."))
	var id_regex := RegEx.create_from_string('id="([^"]+)"')
	var found := tag.search(text)
	var id := ""
	if found != null:
		id = id_regex.search(found.get_string()).get_string(1)
	else:
		id = "saved_" + id_hint
		var first := text.find("[ext_resource")
		if first < 0:
			return ""
		text = text.substr(0, first) + '[ext_resource type="Resource" path="%s" id="%s"]\n' % [path, id] + text.substr(first)
	var lines := text.split("\n")
	var line_regex := RegEx.create_from_string('^(regular_encounters|easy_encounters|elite_encounters) = (Array\\[ExtResource\\("[^"]+"\\)\\]\\(\\[)(.*)(\\]\\))$')
	var target := pool + "_encounters"
	var patched_target := false
	for i in lines.size():
		var m := line_regex.search(lines[i])
		if m == null:
			continue
		var items: Array = []
		for item in m.get_string(3).split(", ", false):
			if item != 'ExtResource("%s")' % id:
				items.append(item)
		if m.get_string(1) == target:
			items.append('ExtResource("%s")' % id)
			patched_target = true
		lines[i] = "%s = %s%s%s" % [m.get_string(1), m.get_string(2), ", ".join(items), m.get_string(4)]
	return "\n".join(lines) if patched_target else ""


## The paste block: what the encounter is, how to add it to the repo, and the .tres text itself.
static func export_text(encounter: EncounterData, pool: String, path: String, where: String, tres_text: String) -> String:
	var out := PackedStringArray()
	out.append("=== FLICK FIGURES ENCOUNTER EXPORT ===")
	if where == "repo":
		out.append("Saved straight into the project: %s (and added to the %s pool in run_config.tres). Just commit and add a CHANGELOG entry." % [path, pool])
	else:
		out.append("Task for Claude Code: add this encounter to the repo. Write the .tres below to res://resources/encounters/saved/%s.tres," % slug(encounter.display_name))
		out.append("add it to RunConfig.%s_encounters in resources/run_config.tres (replace an encounter of the same name if one exists), list it in the CHANGELOG, then commit and push to main." % pool)
	out.append("name: %s" % encounter.display_name)
	out.append("pool: %s   act: %s   enemy flicks per turn: %d   enemy goes first: %s" % [pool, str(encounter.acts), encounter.enemy_flicks_per_turn, str(encounter.enemy_goes_first)])
	out.append("arena: %s" % (("fixed " + encounter.arena.display_name + " (" + encounter.arena.resource_path + ")") if encounter.arena != null else "random by difficulty"))
	out.append("enemies (board-space positions):")
	for enemy in encounter.enemies:
		var bits := PackedStringArray()
		bits.append(enemy.figure.display_name if enemy.figure != null else "?")
		if not enemy.positions.is_empty():
			bits.append("at (%s, %s)" % [str(enemy.positions[0].x), str(enemy.positions[0].y)])
		if enemy.upgrade_path >= 0:
			bits.append("upgrade %s%d" % ["AB"[enemy.upgrade_path], enemy.upgrade_tier])
		if enemy.finish != null:
			bits.append("finish " + enemy.finish.display_name)
		if enemy.equipment != null:
			bits.append("equipment " + enemy.equipment.display_name)
		if enemy.mass_multiplier != 1.0 or enemy.flick_power_multiplier != 1.0 or enemy.size_multiplier != 1.0:
			bits.append("boosts mass x%s power x%s size x%s" % [str(enemy.mass_multiplier), str(enemy.flick_power_multiplier), str(enemy.size_multiplier)])
		out.append("- " + ", ".join(bits))
	out.append("--- %s ---" % path)
	out.append(tres_text)
	out.append("=== END ===")
	return "\n".join(out)
