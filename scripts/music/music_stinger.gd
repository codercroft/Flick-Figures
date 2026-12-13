class_name MusicStinger
extends Resource
## A short one-shot played over the music (elite start, boss intro, victory, defeat, act change).

enum Sync { NOW, NEXT_BEAT, NEXT_BAR }

## Name used by `MusicConfig.context_stingers` ("boss_intro").
@export var id := ""
@export var stream: AudioStream
@export var volume_db := 0.0
## When it starts: at once, or on the next beat / bar of the music that is playing.
@export var sync := Sync.NOW
## The music dips by this many dB while the stinger plays (0 = no dip).
@export var duck_db := -6.0
