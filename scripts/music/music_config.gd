class_name MusicConfig
extends Resource
## Everything about the music, as data (`resources/music_config.tres`). `MusicManager` reads it.
## A state is (act, context). The first matching rule wins by specificity; a state with NO matching
## rule keeps whatever is playing.

@export var tracks: Array[MusicTrack] = []
@export var stingers: Array[MusicStinger] = []
@export var rules: Array[MusicRule] = []
## Context -> stinger id, played when that context is entered ("elite": "elite_start").
@export var context_stingers := {"elite": "elite_start", "boss": "boss_intro", "victory": "victory", "defeat": "defeat"}
## Stinger played when a run moves on to a new act.
@export var act_change_stinger := "act_change"

@export_group("Fades")
## Crossfade between two tracks (seconds).
@export var default_fade := 2.0
## Fade in when the first music starts (seconds).
@export var start_fade := 1.5
## Fade of stem layers when a context changes their volumes (seconds).
@export var layer_fade := 1.5

@export_group("Ducking")
## Big sound effects (explosions, fanfare) dip the music by this many dB...
@export var sfx_duck_db := -4.0
## ...for at least this long (seconds)...
@export var sfx_duck_hold := 0.35
## ...then it comes back over this long (seconds).
@export var duck_release := 0.8


func find_track(id: String) -> MusicTrack:
	for track in tracks:
		if track != null and track.id == id:
			return track
	return null


func find_stinger(id: String) -> MusicStinger:
	for stinger in stingers:
		if stinger != null and stinger.id == id:
			return stinger
	return null


## The most specific rule for this state: a boss-specific context ("boss:the_wall") beats everything (worth 8), an exact
## act beats "any act" (worth 2), an exact context beats "any context" (worth 1); "boss:x" also falls back to plain "boss"
## rules (worth 1); on a tie the LATER rule wins. Null = no rule (keep the current music).
func find_rule(act: int, context: String) -> MusicRule:
	var best: MusicRule = null
	var best_score := -1
	var base := context.get_slice(":", 0)
	for rule in rules:
		if rule == null or (rule.act != 0 and rule.act != act):
			continue
		var ctx_score := 0
		if rule.context == "":
			ctx_score = 0
		elif rule.context == context:
			ctx_score = 8 if context.contains(":") else 1
		elif rule.context == base:
			ctx_score = 1
		else:
			continue
		var score := (2 if rule.act != 0 else 0) + ctx_score
		if score >= best_score:
			best = rule
			best_score = score
	return best
