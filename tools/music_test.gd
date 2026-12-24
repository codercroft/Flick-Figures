extends SceneTree
## Music system test: godot --headless -s tools/music_test.gd
## Checks the config rules, the loop lengths, a crossfade between the two tracks, a stem set with layer fades,
## beat/bar timing, a stinger and ducking, the Music bus volume and mute.
var fails := 0


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _initialize() -> void:
	await process_frame
	var m = root.get_node("MusicManager")
	var am = root.get_node("AudioManager")
	var config: MusicConfig = m.config
	_check(config.tracks.size() == 4, "config has 4 tracks")
	_check(config.find_track("amb_1").bpm == 125.0 and config.find_track("track_2").bpm == 142.0, "BPMs stored per track")
	_check(config.find_rule(0, "menu").track_id == "amb_1", "menu -> amb_1")
	for ctx in ["map", "combat", "elite", "boss", "reward", "shop", "event", "victory", "defeat"]:
		_check(config.find_rule(1, ctx).track_id == "amb_1", "act 1 %s -> amb_1" % ctx)
		_check(config.find_rule(2, ctx).track_id == "track_2" and config.find_rule(3, ctx).track_id == "track_2", "act 2/3 %s -> track_2" % ctx)
	# The Wall has its own boss music in every act; other bosses keep the act music.
	for act in [1, 2, 3]:
		_check(config.find_rule(act, "boss:the_wall").track_id == "wall_boss_fight", "act %d The Wall -> wall_boss_fight" % act)
		_check(config.find_rule(act, "boss:trangle").track_id == config.find_rule(act, "boss").track_id, "act %d a boss without its own track -> the act's boss music" % act)
	var wall_track: MusicTrack = config.find_track("wall_boss_fight")
	_check(wall_track.bpm == 125.0 and absf(wall_track.volume_db - 5.5) < 0.01, "wall track: 125 BPM, +5.5 dB to match the others' loudness")
	var wall_ogg: AudioStreamOggVorbis = wall_track.stream
	_check(wall_ogg.loop and absf(wall_ogg.get_length() - 184.32) < 0.05, "wall track loops, %.2f s = 96 bars at 125 BPM" % wall_ogg.get_length())
	var nun_rule = config.find_rule(1, "elite:nunchucks")
	_check(nun_rule != null and nun_rule.track_id == "nunchucks", "the Nunchucks elite fight has its own track")
	_check(config.find_rule(1, "elite").track_id != "nunchucks", "other elites keep the normal elite music")
	var nun_track: MusicTrack = config.find_track("nunchucks")
	_check(nun_track != null and nun_track.stream.loop and nun_track.stream.get_length() > 100.0, "nunchucks track loops (%.0f s)" % nun_track.stream.get_length())
	_check(load("res://resources/encounters/nunchucks.tres").music_id == "nunchucks", "EncounterData.music_id of Nunchucks")
	var boss_res: BossData = load("res://resources/figures/boss_the_wall.tres")
	_check(boss_res.music_id == "the_wall", "BossData.music_id of The Wall")
	var amb: AudioStreamOggVorbis = config.find_track("amb_1").stream
	var t2: AudioStreamOggVorbis = config.find_track("track_2").stream
	_check(amb.loop and t2.loop, "both streams loop")
	_check(absf(amb.get_length() - 216.96) < 0.05, "amb_1 length %.2f is 113 bars at 125 BPM" % amb.get_length())
	_check(absf(t2.get_length() - 175.78) < 0.05, "track_2 length %.2f is 104 bars at 142 BPM" % t2.get_length())

	# Plays: menu -> amb_1.
	m.set_music_state(0, "menu")
	await _wait(0.5)
	_check(m.current_track_id() == "amb_1", "menu plays amb_1")
	var voice = m._main_voice()
	_check(voice != null and voice.player.playing, "amb_1 is playing")
	_check(voice.player.volume_db > -80.0 and voice.t > 0.0, "it fades in (t=%.2f)" % voice.t)
	await _wait(1.5)
	_check(m._main_voice().t >= 0.99, "fade-in finished")
	# Same track again does not restart it.
	var pos_before: float = m._main_voice().player.get_playback_position()
	m.set_music_state(1, "map")
	m.set_music_state(1, "combat")
	await _wait(0.3)
	_check(m._main_voice().player.get_playback_position() > pos_before, "act 1 states keep amb_1 running (no restart)")
	# Bar timing.
	var to_bar: float = m.time_to_next(MusicRule.Sync.NEXT_BAR)
	var to_beat: float = m.time_to_next(MusicRule.Sync.NEXT_BEAT)
	_check(to_bar >= 0.0 and to_bar <= 1.92 + 0.01 and to_beat <= 0.48 + 0.01, "time to next bar %.2f (<=1.92) / beat %.2f (<=0.48)" % [to_bar, to_beat])
	_check(m.time_to_next(MusicRule.Sync.NOW) == 0.0, "NOW means no wait")
	# Act 2: crossfade ~2 s.
	m.set_music_state(2, "map")
	await _wait(1.0)
	var playing := 0
	for v in m._voices:
		if v.track != null:
			playing += 1
	_check(playing == 2 and m.current_track_id() == "track_2", "mid crossfade: both voices live")
	await _wait(1.5)
	playing = 0
	for v in m._voices:
		if v.track != null:
			playing += 1
	_check(playing == 1 and m._main_voice().track.id == "track_2" and m._main_voice().player.playing, "after 2 s only track_2 plays")
	# Defeat in act 2 keeps track_2; menu goes back to amb_1.
	m.set_music_state(2, "defeat")
	_check(m.current_track_id() == "track_2", "defeat keeps the act's track")
	m.set_music_state(0, "menu")
	await _wait(0.2)
	_check(m.current_track_id() == "amb_1", "menu after a run returns to amb_1")

	# No rule keeps the current music.
	var empty := MusicConfig.new()
	var real: MusicConfig = m.config
	m.config = empty
	m.set_music_state(3, "boss")
	_check(m.current_track_id() == "amb_1", "state with no rule keeps the music")

	# Stem set + stinger with a synthetic config.
	var track := MusicTrack.new()
	track.id = "stems"
	track.bpm = 125.0
	var sync := AudioStreamSynchronized.new()
	sync.stream_count = 2
	sync.set_sync_stream(0, amb)
	sync.set_sync_stream(1, t2)
	track.stream = sync
	track.layer_names = PackedStringArray(["calm", "drive"])
	var calm := MusicRule.new()
	calm.context = "map"
	calm.track_id = "stems"
	calm.layer_volumes = {"calm": 1.0}
	var drive := MusicRule.new()
	drive.context = "combat"
	drive.track_id = "stems"
	drive.layer_volumes = {"calm": 0.3, "drive": 1.0}
	drive.layer_fade_seconds = 1.0
	var stinger := MusicStinger.new()
	stinger.id = "boss_intro"
	stinger.stream = t2
	stinger.sync = MusicStinger.Sync.NEXT_BAR
	var cfg := MusicConfig.new()
	cfg.tracks = [track]
	cfg.rules = [calm, drive]
	cfg.stingers = [stinger]
	m.config = cfg
	m.current_act = -1
	m.set_music_state(1, "map")
	await _wait(2.0)
	var sv = m._main_voice()
	_check(sv != null and sv.track.id == "stems" and sv.layers.size() == 2, "stem set plays with 2 layers")
	_check(is_equal_approx(sv.layers[0], 1.0) and is_equal_approx(sv.layers[1], 0.0), "map: calm 1, drive 0")
	m.set_music_state(1, "combat")
	await _wait(0.5)
	_check(sv.layers[1] > 0.2 and sv.layers[1] < 0.8, "drive layer fades in smoothly (%.2f)" % sv.layers[1])
	await _wait(0.8)
	_check(is_equal_approx(sv.layers[1], 1.0) and is_equal_approx(sv.layers[0], 0.3), "combat: calm 0.3, drive 1")
	_check(m._main_voice() == sv, "layer change does not restart the piece")
	# Stinger waits for a bar and ducks the music.
	var wait_time: float = m.time_to_next(MusicStinger.Sync.NEXT_BAR)
	m.set_music_state(1, "boss")
	await _wait(0.1)
	_check(wait_time >= 0.0, "boss stinger scheduled (bar wait %.2f)" % wait_time)
	await _wait(wait_time + 0.4)
	var stinger_playing := false
	for p in m._stinger_players:
		stinger_playing = stinger_playing or p.playing
	_check(stinger_playing, "stinger plays on the next bar")
	_check(m._duck_db < -1.0, "music ducked under the stinger (%.1f dB)" % m._duck_db)

	# Volumes and mute (Music bus).
	var bus := AudioServer.get_bus_index("Music")
	_check(bus >= 0, "Music bus exists")
	am.set_music_volume(0.5)
	_check(absf(AudioServer.get_bus_volume_db(bus) - linear_to_db(0.5)) < 0.01, "music slider sets the bus volume")
	am.set_effects_volume(0.4)
	_check(am.sfx_volume == 0.4 and am.ui_volume == 0.4, "effects slider sets game and menu sounds")
	am.muted = true
	_check(AudioServer.is_bus_mute(bus) and AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "mute covers music and sfx")
	am.muted = false
	m.config = real
	print("FAILED: %d" % fails if fails > 0 else "ALL MUSIC TESTS PASSED")
	quit(1 if fails > 0 else 0)
