class_name MusicTrack
extends Resource
## One piece of music: a looping stream plus its tempo. The BPM is used for beat- and bar-synced
## transitions and stingers (`MusicManager`). Tracks must loop on the bar grid.
## A STEM SET is a track whose `stream` is an AudioStreamSynchronized (several synced layers of one piece):
## list the layers' names in `layer_names` (same order as in the stream) and let each `MusicRule`
## set their volumes.

## Name used by the rules and the code ("amb_1").
@export var id := ""
## The looping stream (Ogg Vorbis with loop on, or an AudioStreamSynchronized).
@export var stream: AudioStream
## Tempo in beats per minute.
@export var bpm := 120.0
## Beats in a bar (4 = 4/4).
@export var beats_per_bar := 4
## Volume of this track in dB (balance tracks against each other).
@export var volume_db := 0.0
## Stem sets only: the layer names, in the order of the AudioStreamSynchronized streams.
@export var layer_names := PackedStringArray()


func beat_seconds() -> float:
	return 60.0 / maxf(bpm, 1.0)


func bar_seconds() -> float:
	return beat_seconds() * maxi(beats_per_bar, 1)
