class_name TianShrine
extends RefCounted
## The Shrine to Tian Tian's permanent meter (0-100), saved in the player PROFILE (user://profile.json), not in the run save.
## Progress added during a run is PENDING (RunManager.shrine_pending) until that act's boss is beaten, then `lock()` moves it here.
## When the locked meter is full, the next Shrine visit awakens Tian Tian (`take_full()` resets it to 0, the overflow is discarded).

const PATH := "user://profile.json"

static var _locked := 0
static var _loaded := false


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(PATH):
		return
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		_locked = clampi(int(parsed.get("shrine_locked", 0)), 0, 100)


static func _save() -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"shrine_locked": _locked}))


## The permanent part of the meter (0-100).
static func locked() -> int:
	_load()
	return _locked


## Adds `amount` of pending progress to the permanent meter (capped at 100).
static func lock(amount: int) -> void:
	_load()
	_locked = clampi(_locked + amount, 0, 100)
	_save()


static func is_full() -> bool:
	return locked() >= 100


## The meter was full and Tian Tian was awakened: back to 0 (extra is discarded).
static func take_full() -> void:
	_load()
	_locked = 0
	_save()


## Forgets the cache (tests that point the profile elsewhere).
static func reload() -> void:
	_loaded = false
	_locked = 0
