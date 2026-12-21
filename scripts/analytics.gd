extends Node
## Autoload `Analytics`: OPT-OUT run analytics (on by default). At the end of a run (win, loss, or abandoned by starting a new run) a compact JSON
## summary is built (`build_summary`), queued on disk (`user://analytics_queue`, newest 200 kept) and POSTed to the URL in
## `res://config/analytics.cfg` (key `endpoint_url`; EMPTY = never sent, still queued). Nothing is collected, queued or sent while the
## player has turned "Share anonymous run data" off (`consent`, default ON); turning it off clears the queue. Sending uses HTTPRequest, one summary at a time, as text/plain
## (a "simple" request: no CORS preflight on the web build), never blocks the game and fails silently (the file stays queued and is
## retried on the next launch or run end). The run log (fights, offers, picks...) lives in `user://analytics_run.json` so a run that
## is continued after quitting keeps it. The anonymous player id is a random number made once; no names, no device info.
## Format: STATE.md "Run analytics". Test: tools/analytics_test.gd.

signal test_finished(ok: bool, message: String)

const CONFIG_PATH := "res://config/analytics.cfg"
const SETTINGS_PATH := "user://analytics.cfg"
const QUEUE_DIR := "user://analytics_queue"
const RUN_LOG_PATH := "user://analytics_run.json"
const FORMAT_VERSION := 1

## Most summaries kept on disk (the oldest are dropped).
@export var max_queue := 200
## Seconds a request may take before it is given up (retried later).
@export var send_timeout := 10.0
## Seconds after launch before the queue is flushed (so start-up is never slowed).
@export var launch_delay := 4.0

var consent := true  # "Share anonymous run data" (opt-out: on by default)
var asked := false  # the one-time notice has been shown
var player_id := ""
## Tests set this (an empty string = disabled) instead of editing the config file; null = use the config file.
var endpoint_override = null
var last_status := ""

var _log := {}
var _http: HTTPRequest
var _test_http: HTTPRequest
var _sending := false
var _sending_file := ""
var _counter := 0


func _ready() -> void:
	_load_settings()
	_http = HTTPRequest.new()
	_http.timeout = send_timeout
	_http.max_redirects = 8  # Google Apps Script answers a POST with a redirect: follow it (any 2xx/3xx also counts as sent)
	_http.request_completed.connect(_on_sent)
	add_child(_http)
	_test_http = HTTPRequest.new()
	_test_http.timeout = send_timeout
	_test_http.max_redirects = 8
	_test_http.request_completed.connect(_on_test_sent)
	add_child(_test_http)
	if launch_delay > 0.0 and DisplayServer.get_name() != "headless":
		get_tree().create_timer(launch_delay).timeout.connect(flush)


# --- Settings / consent ------------------------------------------------------------------

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		consent = bool(cfg.get_value("analytics", "consent", true))
		asked = bool(cfg.get_value("analytics", "asked", false))
		player_id = str(cfg.get_value("analytics", "player_id", ""))
	if player_id == "":
		player_id = _random_id()
		_save_settings()


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("analytics", "consent", consent)
	cfg.set_value("analytics", "asked", asked)
	cfg.set_value("analytics", "player_id", player_id)
	cfg.save(SETTINGS_PATH)


## The player's answer (first-launch dialog or the Settings toggle). Off clears the queue and the run log.
func set_consent(on: bool) -> void:
	consent = on
	asked = true
	_save_settings()
	if not on:
		clear_queue()
		_log = {}
		_remove(RUN_LOG_PATH)
	else:
		flush()


## The one-time first-launch notice was shown (does not change the setting).
func mark_noticed() -> void:
	asked = true
	_save_settings()


## A random id made once and kept locally (no names, no device info).
static func _random_id() -> String:
	var crypto := Crypto.new()
	return crypto.generate_random_bytes(12).hex_encode()


func endpoint_url() -> String:
	if endpoint_override != null:
		return str(endpoint_override)
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return ""
	return str(cfg.get_value("analytics", "endpoint_url", "")).strip_edges()


func _active() -> bool:
	if not consent:
		return false
	var sandbox = load("res://scripts/sandbox_setup.gd")
	return not sandbox.active


# --- The run log (what happened, filled while playing) ---------------------------------------

func _fresh_log() -> Dictionary:
	return {"id": _random_id(), "started": int(Time.get_unix_time_from_system()), "fights": [], "offered": [], "picked": [],
			"shop": [], "events": [], "shrine": [], "powers_used": [], "flags": {}, "last_summary": {}}


func _ensure_log() -> void:
	if not _log.is_empty():
		return
	if FileAccess.file_exists(RUN_LOG_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(RUN_LOG_PATH))
		if parsed is Dictionary and parsed.has("fights"):
			_log = parsed
			return
	_log = _fresh_log()


func _save_log() -> void:
	var file := FileAccess.open(RUN_LOG_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(_log))


## A new run is starting: a run that was left unfinished (its log is still on disk) is sent as "abandoned" first.
func begin_run() -> void:
	if not _active():
		return
	if FileAccess.file_exists(RUN_LOG_PATH):
		_ensure_log()
		var last: Dictionary = _log.get("last_summary", {})
		if not last.is_empty():
			last["result"] = "abandoned"
			last["ts"] = int(Time.get_unix_time_from_system())
			enqueue(last)
	_log = _fresh_log()
	_save_log()


func _source() -> String:
	var run = _run()
	if run == null or run.node == null:
		return "other"
	return MapNode.type_name(run.node.type).to_lower()


func _run():
	return get_node_or_null("/root/RunManager")


## Something was offered (figure rewards, relic choices, found items...): `names` are ids.
func offered(kind: String, names: Array) -> void:
	if not _active() or names.is_empty():
		return
	_ensure_log()
	_log.offered.append({"kind": kind, "source": _source(), "items": names})
	_save_log()


## Something was taken (figure, relic, equipment, power, upgrade...).
func picked(kind: String, id: String) -> void:
	if not _active():
		return
	_ensure_log()
	_log.picked.append({"kind": kind, "id": id, "source": _source()})
	_save_log()


func shop_offers(titles: Array) -> void:
	if not _active():
		return
	_ensure_log()
	_log.shop.append({"offered": titles, "bought": []})
	_save_log()


func shop_bought(title: String, price: int) -> void:
	if not _active():
		return
	_ensure_log()
	if _log.shop.is_empty():
		_log.shop.append({"offered": [], "bought": []})
	_log.shop[-1].bought.append({"title": title, "price": price})
	_save_log()


func event_started(event_name: String) -> void:
	if not _active():
		return
	_ensure_log()
	_log.events.append({"event": event_name, "options": [], "result": ""})
	_save_log()


func event_option(text: String) -> void:
	if not _active():
		return
	_ensure_log()
	if _log.events.is_empty():
		return
	_log.events[-1].options.append(text.get_slice("\n", 0).left(60))
	_save_log()


func event_result(text: String) -> void:
	if not _active():
		return
	_ensure_log()
	if _log.events.is_empty():
		return
	_log.events[-1].result = text.left(120)
	_save_log()


## Shrine to Tian Tian: what was sacrificed ("figure" / "power" / "equipment").
func shrine(kind: String, id: String) -> void:
	if not _active():
		return
	_ensure_log()
	_log.shrine.append({"kind": kind, "id": id})
	_save_log()


func power_used(id: String) -> void:
	if not _active():
		return
	_ensure_log()
	_log.powers_used.append(id)
	_save_log()


## A named yes/no fact about the run ("lizards_foot", ...).
func flag(name: String) -> void:
	if not _active():
		return
	_ensure_log()
	_log.flags[name] = true
	_save_log()


## A combat ended (not a Lizard's Foot restart): one entry in the run's fight list.
func fight_ended(main, won: bool) -> void:
	if not _active():
		return
	var run = _run()
	if run == null or run.node == null:
		return
	_ensure_log()
	_log.fights.append({
		"encounter": encounter_id(run), "arena": resource_id(run.arena), "node": MapNode.type_name(run.node.type).to_lower(),
		"act": run.act + 1, "row": run.node.column + 1, "won": won,
		"turns": int(main.player_turns_done), "figures_lost": int(main._figures_lost),
	})
	_save_log()


## Called whenever the map opens (the run is autosaved): keeps a ready summary in case the run is abandoned.
func snapshot(run) -> void:
	if not _active():
		return
	_ensure_log()
	_log.last_summary = build_summary(run, "abandoned")
	_save_log()


## The run is over (win or loss): summary -> queue -> send.
func end_run(run, won: bool) -> void:
	if not _active():
		return
	_ensure_log()
	enqueue(build_summary(run, "win" if won else "loss"))
	_log = {}
	_remove(RUN_LOG_PATH)


# --- The summary ---------------------------------------------------------------------------------

static func resource_id(res) -> String:
	if res == null or str(res.resource_path) == "":
		return ""
	return str(res.resource_path).get_file().get_basename()


static func encounter_id(run) -> String:
	if run.node != null and run.node.type == MapNode.Type.BOSS and run.boss != null:
		return resource_id(run.boss)
	if run.current_encounter != null:
		return resource_id(run.current_encounter)
	return "random"


static func platform_name() -> String:
	if OS.has_feature("web"):
		return "web"
	if OS.has_feature("android"):
		return "android"
	return OS.get_name().to_lower()


static func game_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "dev"))


## The compact JSON summary of the run as it stands (`run` = RunManager). Format: STATE.md "Run analytics".
func build_summary(run, result: String) -> Dictionary:
	_ensure_log()
	run._sync_flags()
	var team := []
	for i in run.deck.size():
		var state: Vector2i = run.deck_upgrade[i]
		var growth: Dictionary = run.deck_scaler[i].duplicate() if i < run.deck_scaler.size() else {}
		team.append({
			"figure": resource_id(run.deck[i]),
			"rarity": run.deck[i].rarity_name(),
			"upgrade": {"path": state.x, "tiers": run.state_tiers(state, state.x), "other_path_tiers": run.state_tiers(state, 1 - state.x) if state.x >= 0 else 0},
			"wild_card": run.state_wild(state),
			"equipment": resource_id(run.deck_equipment[i]),
			"equipment2": resource_id(run.deck_equipment2[i]),
			"finish": resource_id(run.deck_finish[i]),
			"growth": growth,
			"hardened": run.deck_hardened[i] if i < run.deck_hardened.size() else 0,
		})
	var relics := []
	for relic in run.relics:
		relics.append(resource_id(relic))
	var held := []
	for power in run.powers:
		if power != null:
			held.append(resource_id(power))
	var fights: Array = _log.fights
	var ended_by := {}
	if not fights.is_empty():
		ended_by = {"encounter": fights[-1].encounter, "arena": fights[-1].arena, "node": fights[-1].node}
	elif run.node != null:
		ended_by = {"encounter": encounter_id(run), "arena": resource_id(run.arena), "node": MapNode.type_name(run.node.type).to_lower()}
	var row := 0
	if run.current_node >= 0 and run.map != null:
		row = run.map.nodes[run.current_node].column + 1
	if run.node != null:
		row = maxi(row, run.node.column + 1)
	return {
		"v": FORMAT_VERSION,
		"run_id": _log.get("id", ""),
		"player": player_id,
		"game_version": game_version(),
		"platform": platform_name(),
		"ts": int(Time.get_unix_time_from_system()),
		"ascension": run.ascension,
		"result": result,
		"act": run.act + 1,
		"acts": run.config.acts,
		"row": row,
		"ended_by": ended_by,
		"team": team,
		"counters": {"upgradler_deaths": run.upgradler_deaths, "upgradler_kills": run.upgradler_kills,
				"upgradler_squad_kills": run.upgradler_squad_kills, "team_power_bonus": run.team_power_bonus,
				"team_knock_bonus": run.team_knock_bonus},
		"relics": relics,
		"powers_held": held,
		"powers_used": _log.get("powers_used", []).duplicate(),
		"money": run.money,
		"money_spent": run.money_spent,
		"deck_slots": run.deck.size(),
		"fights": fights.duplicate(true),
		"choices": {"offered": _log.get("offered", []).duplicate(true), "picked": _log.get("picked", []).duplicate(true),
				"shop": _log.get("shop", []).duplicate(true), "events": _log.get("events", []).duplicate(true),
				"shrine": _log.get("shrine", []).duplicate(true)},
		"settings": {"reset_used": run.reset_used, "lizards_foot_triggered": bool(_log.get("flags", {}).get("lizards_foot", false))},
	}


## A harmless example summary for the Settings "Send test run" button.
func sample_summary() -> Dictionary:
	return {
		"v": FORMAT_VERSION, "test": true, "run_id": "test", "player": "test", "game_version": game_version(), "platform": platform_name(),
		"ts": int(Time.get_unix_time_from_system()), "ascension": 0, "result": "loss", "act": 1, "acts": 3, "row": 3,
		"ended_by": {"encounter": "bodyguards", "arena": "side_rails", "node": "combat"},
		"team": [{"figure": "grunt", "rarity": "Common", "upgrade": {"path": -1, "tiers": 0, "other_path_tiers": 0}, "wild_card": 0,
				"equipment": "", "equipment2": "", "finish": "", "growth": {}, "hardened": 0}],
		"counters": {}, "relics": [], "powers_held": [], "powers_used": [], "money": 5, "money_spent": 0, "deck_slots": 5,
		"fights": [{"encounter": "bodyguards", "arena": "side_rails", "node": "combat", "act": 1, "row": 3, "won": false, "turns": 4, "figures_lost": 5}],
		"choices": {"offered": [], "picked": [], "shop": [], "events": [], "shrine": []},
		"settings": {"reset_used": false, "lizards_foot_triggered": false},
	}


# --- The queue and sending --------------------------------------------------------------------

func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func queue_files() -> Array[String]:
	var result: Array[String] = []
	var dir := DirAccess.open(QUEUE_DIR)
	if dir == null:
		return result
	for name in dir.get_files():
		if name.ends_with(".json"):
			result.append(name)
	result.sort()  # (names start with the time: oldest first)
	return result


func queue_size() -> int:
	return queue_files().size()


func clear_queue() -> void:
	for name in queue_files():
		_remove("%s/%s" % [QUEUE_DIR, name])


## Writes a summary into the queue (oldest dropped past `max_queue`) and tries to send. Does nothing without consent.
func enqueue(summary: Dictionary) -> void:
	if not consent:
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(QUEUE_DIR))
	_counter += 1
	var name := "%014d_%04d.json" % [int(Time.get_unix_time_from_system() * 1000.0) % 100000000000000, _counter]
	var file := FileAccess.open("%s/%s" % [QUEUE_DIR, name], FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(summary))
	file.close()
	var files := queue_files()
	while files.size() > max_queue:
		_remove("%s/%s" % [QUEUE_DIR, files[0]])
		files.remove_at(0)
	flush()


## Sends the oldest queued summary (and then the next ones, one at a time). Silent on every failure.
func flush() -> void:
	if _sending or not consent or _http == null or endpoint_url() == "":
		return
	var files := queue_files()
	if files.is_empty():
		return
	_sending_file = "%s/%s" % [QUEUE_DIR, files[0]]
	var body := FileAccess.get_file_as_string(_sending_file)
	if body == "":
		_remove(_sending_file)
		return
	_sending = true
	var error := _http.request(endpoint_url(), PackedStringArray(["Content-Type: text/plain"]), HTTPClient.METHOD_POST, body)
	if error != OK:
		_sending = false
		last_status = "request error %d" % error


func _on_sent(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_sending = false
	if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 400:
		_remove(_sending_file)
		last_status = "sent"
		flush.call_deferred()
	else:
		last_status = "failed (%d / %d), will retry" % [result, code]


## Settings > Developer: posts a sample summary at once (ignores the consent toggle: it holds no player data).
func send_test_run() -> void:
	var url := endpoint_url()
	if url == "":
		test_finished.emit(false, "No endpoint_url in config/analytics.cfg")
		return
	var error := _test_http.request(url, PackedStringArray(["Content-Type: text/plain"]), HTTPClient.METHOD_POST, JSON.stringify(sample_summary()))
	if error != OK:
		test_finished.emit(false, "Could not start the request (%d)" % error)


func _on_test_sent(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 400:
		test_finished.emit(true, "Sent (HTTP %d)" % code)
	else:
		test_finished.emit(false, "Failed (result %d, HTTP %d)" % [result, code])
