extends Node
## All music in the game. It is an autoload (`MusicManager`). Screens never play tracks: they only tell it
## the STATE, `MusicManager.set_music_state(act, context)`, and `resources/music_config.tres` (`MusicConfig`)
## decides what that means. A state with no matching rule keeps the current music.
##   act      1-3 (the run's act); 0 when there is no run (the main menu)
##   context  MENU, MAP, COMBAT, ELITE, BOSS, REWARD, SHOP, EVENT, VICTORY or DEFEAT
## The config supports (a) one looping track per state with crossfades, (b) stem sets (an
## AudioStreamSynchronized track whose layers get volumes per state, faded smoothly) and (c) stingers (one-shots
## for elite start, boss intro, victory, defeat and act change, optionally waiting for the next beat or bar).
## Music plays on the "Music" bus (volume slider and mute are in AudioManager). Big sound effects duck it.
## WEB: browsers keep audio silent until the first tap. On the web build a "Tap to start" screen covers the
## game until the player taps; that tap resumes the audio context and only then does the music start.

signal state_changed(act: int, context: String)
signal track_changed(track_id: String)

const CONFIG_PATH := "res://resources/music_config.tres"

const MENU := "menu"
const MAP := "map"
const COMBAT := "combat"
const ELITE := "elite"
const BOSS := "boss"
const REWARD := "reward"
const SHOP := "shop"
const EVENT := "event"
const VICTORY := "victory"
const DEFEAT := "defeat"

const SILENT_DB := -80.0
## How fast a duck dips (dB per second).
const DUCK_ATTACK_DB_PER_SEC := 80.0

class Voice:
	var player: AudioStreamPlayer
	var track: MusicTrack
	var t := 0.0  # fade position 0..1 (the gain is sin(t * PI / 2): equal power crossfades)
	var goal := 0.0  # 1 = fading in or steady, 0 = fading out
	var fade := 1.0  # seconds for a full fade
	var layers: Array[float] = []
	var layer_goal: Array[float] = []
	var layer_fade := 1.5

var config: MusicConfig
## False on the web until the first tap. State calls made while locked are remembered.
var unlocked := true
var current_act := -1
var current_context := ""
var current_track: MusicTrack  # the track playing now (or about to, after a synced wait)

var _voices: Array[Voice] = []
var _stinger_players: Array[AudioStreamPlayer] = []
var _next_stinger := 0
var _run_act := 0  # last act of the run, to spot an act change
var _serial := 0
var _rule: MusicRule
var _pending := []
var _duck_db := 0.0
var _duck_goal := 0.0
var _duck_hold := 0.0
var _gate: CanvasLayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists(CONFIG_PATH):
		config = load(CONFIG_PATH)
	if config == null:
		config = MusicConfig.new()
	for i in 2:
		var voice := Voice.new()
		voice.player = AudioStreamPlayer.new()
		voice.player.bus = AudioManager.MUSIC_BUS
		voice.player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM  # (web: never decode a whole track into memory)
		add_child(voice.player)
		_voices.append(voice)
		var stinger_player := AudioStreamPlayer.new()
		stinger_player.bus = AudioManager.MUSIC_BUS
		stinger_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		add_child(stinger_player)
		_stinger_players.append(stinger_player)
	if OS.has_feature("web") and not _web_audio_running():
		unlocked = false
		_build_gate()


# --- The API screens use ---------------------------------------------------------------

## Tell the music what is going on. Safe to call every time a screen opens.
func set_music_state(act: int, context: String) -> void:
	if not unlocked:
		_pending = [act, context]
		return
	if act == current_act and context == current_context:
		return
	var previous_run_act := _run_act
	current_act = act
	current_context = context
	if context == MENU:
		_run_act = 0
	elif act > 0:
		_run_act = act
	state_changed.emit(act, context)
	var rule := config.find_rule(act, context)
	if rule != null:
		_apply_rule(rule)
	var stinger_id := ""
	if act > 0 and previous_run_act > 0 and act > previous_run_act:
		stinger_id = config.act_change_stinger
	elif config.context_stingers.has(context.get_slice(":", 0)):  # ("boss:the_wall" keeps the boss stinger)
		stinger_id = String(config.context_stingers[context.get_slice(":", 0)])
	if stinger_id != "":
		play_stinger(stinger_id)


## Plays a stinger by id (a missing one or one with no stream does nothing).
func play_stinger(id: String) -> void:
	if not unlocked:
		return
	var stinger := config.find_stinger(id)
	if stinger == null or stinger.stream == null:
		return
	var delay := time_to_next(stinger.sync)
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	var player := _stinger_players[_next_stinger]
	_next_stinger = (_next_stinger + 1) % _stinger_players.size()
	player.stream = stinger.stream
	player.volume_db = stinger.volume_db
	player.play()
	if stinger.duck_db < 0.0:
		duck(stinger.duck_db, stinger.stream.get_length())


## Dip the music for `hold` seconds (it returns over `MusicConfig.duck_release`). Big sound effects call this.
func duck(db: float, hold: float) -> void:
	_duck_goal = minf(_duck_goal, db)
	_duck_hold = maxf(_duck_hold, hold)


## Seconds until the next beat or bar of the music that is playing (0 = now / not synced).
## Tracks start at 0 and loop on the bar grid, so the playback position tells where the grid is.
func time_to_next(sync: int) -> float:
	var voice := _main_voice()
	if sync == MusicRule.Sync.NOW or voice == null or not voice.player.playing:
		return 0.0
	var length := voice.track.beat_seconds() if sync == MusicRule.Sync.NEXT_BEAT else voice.track.bar_seconds()
	var position := voice.player.get_playback_position() + AudioServer.get_time_since_last_mix() \
			- AudioServer.get_output_latency()
	var into := fposmod(position, length)
	return 0.0 if into < 0.005 else length - into


## Id of the track playing now ("" = none).
func current_track_id() -> String:
	return current_track.id if current_track != null else ""


## The player's first tap (web): resume audio, then start the music for the state asked for so far.
func unlock() -> void:
	if unlocked:
		return
	unlocked = true
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.flickUnlockAudio && window.flickUnlockAudio()", true)
	if _gate != null:
		_gate.queue_free()
		_gate = null
	if _pending.size() == 2:
		var state := _pending
		_pending = []
		set_music_state(int(state[0]), String(state[1]))


# --- Playing ---------------------------------------------------------------------------

func _apply_rule(rule: MusicRule) -> void:
	var track := config.find_track(rule.track_id)
	if track == null or track.stream == null:
		push_warning("MusicManager: no track '%s' for rule act %d / '%s'" % [rule.track_id, rule.act, rule.context])
		return
	_serial += 1
	_rule = rule
	if track == current_track:
		var voice := _main_voice()
		if voice != null:  # same piece: only the stem layers change
			_set_layer_goals(voice, rule)
		return
	current_track = track
	var fade := rule.fade_seconds if rule.fade_seconds >= 0.0 else config.default_fade
	if _main_voice() == null:
		fade = config.start_fade
	var delay := time_to_next(rule.sync)
	if delay > 0.0:
		var serial := _serial
		await get_tree().create_timer(delay).timeout
		if serial != _serial:
			return  # a newer state replaced this one while waiting for the beat
	_crossfade_to(track, fade)


func _crossfade_to(track: MusicTrack, fade: float) -> void:
	var voice: Voice = null
	for candidate in _voices:
		if candidate.track == null:
			voice = candidate
	if voice == null:  # both busy (rapid changes): reuse the one that is fading out
		for candidate in _voices:
			if candidate.goal == 0.0:
				voice = candidate
		if voice == null:
			voice = _voices[0]
	for other in _voices:
		if other != voice and other.track != null:
			other.goal = 0.0
			other.fade = maxf(fade, 0.05)
	voice.track = track
	voice.t = 0.0
	voice.goal = 1.0
	voice.fade = maxf(fade, 0.05)
	voice.player.stream = track.stream
	voice.player.volume_db = SILENT_DB
	voice.player.play()
	voice.layers.clear()
	voice.layer_goal.clear()
	_set_layer_goals(voice, _rule)  # (a new piece starts right at its layer volumes)
	track_changed.emit(track.id)


func _set_layer_goals(voice: Voice, rule: MusicRule) -> void:
	voice.layer_goal.clear()
	for layer_name in voice.track.layer_names:
		voice.layer_goal.append(clampf(float(rule.layer_volumes.get(layer_name, 0.0)), 0.0, 1.0))
	while voice.layers.size() < voice.layer_goal.size():
		voice.layers.append(voice.layer_goal[voice.layers.size()])
	voice.layer_fade = maxf(rule.layer_fade_seconds if rule.layer_fade_seconds >= 0.0 else config.layer_fade, 0.05)


## The voice that is (or is becoming) the music: fading in or steady.
func _main_voice() -> Voice:
	for voice in _voices:
		if voice.track != null and voice.goal > 0.0:
			return voice
	return null


func _process(delta: float) -> void:
	_step_duck(delta)
	for voice in _voices:
		if voice.track == null:
			continue
		voice.t = move_toward(voice.t, voice.goal, delta / voice.fade)
		if voice.goal == 0.0 and voice.t <= 0.0:
			voice.player.stop()
			voice.player.stream = null
			voice.track = null
			continue
		var gain := sin(voice.t * PI * 0.5)
		voice.player.volume_db = voice.track.volume_db + linear_to_db(maxf(gain, 0.0001)) + _duck_db
		_step_layers(voice, delta)


func _step_layers(voice: Voice, delta: float) -> void:
	if voice.layers.is_empty():
		return
	var stems := voice.track.stream as AudioStreamSynchronized  # (4.3 sets stem volumes on the stream resource)
	for i in voice.layers.size():
		voice.layers[i] = move_toward(voice.layers[i], voice.layer_goal[i], delta / voice.layer_fade)
		if stems != null and i < stems.stream_count:
			stems.set_sync_stream_volume(i, linear_to_db(maxf(voice.layers[i], 0.0001)))


func _step_duck(delta: float) -> void:
	if _duck_hold > 0.0:
		_duck_hold -= delta
		_duck_db = move_toward(_duck_db, _duck_goal, DUCK_ATTACK_DB_PER_SEC * delta)
	else:
		_duck_goal = 0.0
		var rate := absf(config.sfx_duck_db) / maxf(config.duck_release, 0.01)
		_duck_db = move_toward(_duck_db, 0.0, rate * delta)


# --- Web: the "Tap to start" screen ------------------------------------------------------

func _web_audio_running() -> bool:
	return bool(JavaScriptBridge.eval("!!(window.flickAudioRunning && window.flickAudioRunning())", true))


func _build_gate() -> void:
	_gate = CanvasLayer.new()
	_gate.layer = 128
	add_child(_gate)
	var catcher := TapGate.new()
	catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catcher.tapped.connect(unlock)
	_gate.add_child(catcher)


## A full-screen cover that reports the end of the first tap (browsers only allow audio after a finished tap).
class TapGate extends ColorRect:
	signal tapped

	var _label := Label.new()
	var _time := 0.0

	func _init() -> void:
		color = Color(0.04, 0.05, 0.09, 0.96)
		mouse_filter = Control.MOUSE_FILTER_STOP
		_label.text = "Tap to start"
		_label.add_theme_font_size_override("font_size", 84)
		_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.25))
		_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_label)

	func _process(delta: float) -> void:
		_time += delta
		_label.modulate.a = 0.65 + 0.35 * sin(_time * 3.0)

	func _gui_input(event: InputEvent) -> void:
		var released: bool = (event is InputEventMouseButton and not event.pressed) \
				or (event is InputEventScreenTouch and not event.pressed)
		if released:
			accept_event()
			tapped.emit()

	func _input(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed:
			tapped.emit()
