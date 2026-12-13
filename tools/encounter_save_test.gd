extends SceneTree
## Sandbox encounter export: save, overwrite, load for editing, pools and the paste block:
## godot --headless -s tools/encounter_save_test.gd --fixed-fps 60 (exit 1 on failure). Writes only to user://test_encounters.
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


func _entry(data, team: int, pos: Vector2, equipment = null, finish = null, upgrade := Vector2i(-1, 0)) -> Dictionary:
	return {"data": data, "team": team, "pos": pos, "equipment": equipment, "finish": finish, "upgrade": upgrade, "node": null}


func _start(entries: Array, arena) -> void:
	if is_instance_valid(_main):
		_main.queue_free()
		await _frames(3)
	var Setup = load("res://scripts/sandbox_setup.gd")
	Setup.begin()
	Setup.lineup_kind = "none"
	Setup.arena = arena
	for e in entries:
		Setup.entries.append(e)
	Setup.prepare()
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	current_scene = _main
	await _frames(6)


func _board_pos(fig) -> Vector2:
	return fig.global_position - _main.board.board_rect.position


func _all() -> void:
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	var cfg = run.config
	var Store = load("res://scripts/encounter_store.gd")
	Store.repo_writes = false
	Store.user_dir = "user://test_encounters"
	# --- the config patcher (pure text) ---
	print("run_config.tres patcher")
	var text := FileAccess.get_file_as_string("res://resources/run_config.tres")
	var path := "res://resources/encounters/saved/zz_test.tres"
	var patched: String = Store.patch_config_text(text, path, "elite", "zz_test")
	_check(patched != "" and patched.contains('path="%s"' % path) and patched.contains('ExtResource("saved_zz_test")'), "adds the file and the id")
	var elite_line := ""
	var regular_line := ""
	for line in patched.split("\n"):
		if line.begins_with("elite_encounters"):
			elite_line = line
		if line.begins_with("regular_encounters"):
			regular_line = line
	_check(elite_line.contains('ExtResource("saved_zz_test")') and not regular_line.contains("saved_zz_test"), "only in the elite pool")
	var moved: String = Store.patch_config_text(patched, path, "regular", "zz_test")
	elite_line = ""
	regular_line = ""
	for line in moved.split("\n"):
		if line.begins_with("elite_encounters"):
			elite_line = line
		if line.begins_with("regular_encounters"):
			regular_line = line
	_check(regular_line.contains("saved_zz_test") and not elite_line.contains("saved_zz_test") and moved.count("saved_zz_test") == 2, "moved to the regular pool, one ext_resource line")
	_check(Store.patch_config_text(patched, path, "elite", "zz_test").count('ExtResource("saved_zz_test")') == 1, "saving again does not duplicate it")
	var cfg_copy = load("res://resources/run_config.tres")  # (the patched text must still be the same file otherwise)
	_check(patched.length() > text.length() and patched.contains("[gd_resource"), "still a resource file")

	# --- save a fight built in the sandbox ---
	print("Save, overwrite")
	var grunt = load("res://resources/figures/grunt.tres")
	var bumper = load("res://resources/figures/bumper.tres")
	var duwall = load("res://resources/figures/duwall.tres")
	var finish = cfg.finish_pool[0]
	var item = cfg.equipment_pool[0]
	var arena = cfg.arenas[3]
	await _start([_entry(grunt, 0, Vector2(540, 1000)), _entry(bumper, 1, Vector2(500, 450), item, finish, Vector2i(1, 2)), _entry(duwall, 1, Vector2(700, 520))], arena)
	var Setup = load("res://scripts/sandbox_setup.gd")
	var panel = _main.sandbox
	Setup.form = {"name": "Zz Test Fight", "act": 2, "pool": "elite", "flicks": 2, "enemy_first": true, "arena_fixed": true}
	panel._save_encounter()
	var saved = Store.find_by_name(cfg, "Zz Test Fight")
	_check(saved != null and cfg.elite_encounters.has(saved), "added to the elite pool")
	_check(saved.acts == [2] and saved.enemy_flicks_per_turn == 2 and saved.enemy_goes_first and saved.arena == arena, "act, flicks, first and the fixed arena are saved")
	_check(saved.enemies.size() == 2, "only the enemy figures are saved (%d)" % saved.enemies.size())
	var e0 = saved.enemies[0]
	var expected: Vector2 = _board_pos(_main._enemies[0])
	_check(e0.positions[0].distance_to(expected) < 0.2, "exact position (%s vs %s)" % [str(e0.positions[0]), str(expected)])
	_check(e0.upgrade_path == 1 and e0.upgrade_tier == 2 and e0.finish == finish and e0.equipment == item, "upgrade path and tier, finish and equipment")
	_check(FileAccess.file_exists("user://test_encounters/zz_test_fight.tres") and FileAccess.file_exists("user://test_encounters/zz_test_fight.txt"), "the .tres and the .txt export are in user://")
	var block := FileAccess.get_file_as_string("user://test_encounters/zz_test_fight.txt")
	_check(block.contains("=== FLICK FIGURES ENCOUNTER EXPORT ===") and block.contains("[gd_resource") and block.contains("Zz Test Fight") and block.contains("upgrade B2"), "the paste block has instructions, a summary and the .tres")
	var count_before: int = cfg.elite_encounters.size()
	# overwrite: move a figure, save again under the same name and another type
	_main._enemies[0].global_position += Vector2(60, 0)
	Setup.form.pool = "regular"
	Setup.form.arena_fixed = false
	panel._save_encounter()
	var again = Store.find_by_name(cfg, "Zz Test Fight")
	_check(cfg.elite_encounters.size() == count_before - 1 and cfg.regular_encounters.has(again) and again != saved, "overwritten, and moved from the elite to the regular pool")
	_check(again.arena == null, "random by difficulty = no fixed arena")
	var names := 0
	for item2 in Store.all_encounters(cfg):
		if item2.encounter.display_name == "Zz Test Fight":
			names += 1
	_check(names == 1, "one encounter of that name (%d)" % names)
	# the picker lists it
	panel._show_tab("Fights")
	var found := false
	for child in panel._content.get_children():
		if child is GridContainer:
			for b in child.get_children():
				if b is Button and b.text.to_lower().begins_with("zz test fight"):
					found = true
	_check(found, "it shows up in the sandbox encounter picker")
	# startup loading
	Store.pool_array(cfg, "regular").erase(again)
	_check(Store.find_by_name(cfg, "Zz Test Fight") == null, "(removed from the pools)")
	_check(Store.merge_user(cfg) >= 1 and Store.find_by_name(cfg, "Zz Test Fight") != null, "merge_user puts the saved file back in its pool at startup")

	# (regular and easy fights are topped up / trimmed to the act's enemy count, so the load test uses the elite pool)
	Setup.form.pool = "elite"
	panel._save_encounter()
	_check(cfg.elite_encounters.has(Store.find_by_name(cfg, "Zz Test Fight")) and not cfg.regular_encounters.any(func(e): return e.display_name == "Zz Test Fight"), "saved again as an elite (moves back)")
	# --- load for editing ---
	print("Load encounter")
	var target = Store.find_by_name(cfg, "Zz Test Fight")
	panel = _main.sandbox
	panel._load_for_edit(target)
	await _frames(10)
	_main = current_scene  # (the scene was reloaded: once to spawn the lineup, once to turn it into entries)
	await _frames(14)
	_main = current_scene
	panel = _main.sandbox
	var entries: Array = Setup.entries.filter(func(e): return e.team == 1)
	_check(entries.size() == 2 and Setup.lineup_kind == "none", "its enemies are editable entries (%d)" % entries.size())
	var live: Array = _main._enemies
	_check(live.size() == 2, "and on the board (%d)" % live.size())
	for i in live.size():
		var want: Vector2 = target.enemies[i].positions[0]
		_check(_board_pos(live[i]).distance_to(want) < 1.5, "enemy %d is where it was saved (%s vs %s)" % [i, str(_board_pos(live[i])), str(want)])
	_check(live[0].equipment == item and live[0].finish == finish and live[0].upgrade_state == Vector2i(1, 2), "gear kept")
	Setup.form.name = "Zz Test Copy"
	panel._save_encounter()
	var copy = Store.find_by_name(cfg, "Zz Test Copy")
	_check(copy != null and copy.enemies.size() == 2 and copy.enemies[0].positions[0].distance_to(target.enemies[0].positions[0]) < 1.5, "saved again as a new encounter with the same positions")
	# delete: only saved encounters, files and pools go
	print("Delete")
	_check(Store.can_delete(copy) and not Store.can_delete(cfg.regular_encounters[0]), "saved ones can be deleted, game files cannot")
	var refused: Dictionary = Store.delete(cfg, cfg.regular_encounters[0])
	_check(not refused.ok, "deleting a game encounter is refused")
	var gone: Dictionary = Store.delete(cfg, copy)
	_check(gone.ok and Store.find_by_name(cfg, "Zz Test Copy") == null and not FileAccess.file_exists("user://test_encounters/zz_test_copy.tres"), "deleted from the pools and the disk")
	var cfg_text := FileAccess.get_file_as_string("res://resources/run_config.tres")
	var with_it: String = Store.patch_config_text(cfg_text, "res://resources/encounters/saved/zz_del.tres", "elite", "zz_del")
	var without: String = Store.remove_from_config_text(with_it, "res://resources/encounters/saved/zz_del.tres")
	_check(not without.contains("zz_del") and without.length() == cfg_text.length(), "the run_config.tres patch can be undone exactly")
	# cleanup
	for file in DirAccess.open("user://test_encounters").get_files():
		DirAccess.remove_absolute("user://test_encounters/" + file)
	DirAccess.remove_absolute("user://test_encounters")
	print("encounter_save_test: ", "FAILED (%d)" % _fails.size() if not _fails.is_empty() else "all ok")
	quit(1 if not _fails.is_empty() else 0)
