class_name MusicRule
extends Resource
## "In this act and context, play this track." `MusicConfig.find_rule` picks the most specific rule.

enum Sync { NOW, NEXT_BEAT, NEXT_BAR }

## Act 1-3 (0 = any act).
@export_range(0, 9) var act := 0
## menu, map, combat, elite, boss, reward, shop, event, victory or defeat ("" = any context).
@export var context := ""
## Which `MusicTrack` plays (its id).
@export var track_id := ""
## Stem sets: layer name -> volume 0..1. Layers that are not listed are silent.
@export var layer_volumes := {}
## Crossfade time when this rule switches TRACK (seconds, -1 = `MusicConfig.default_fade`).
@export var fade_seconds := -1.0
## Layer fade time when only the layer volumes change (-1 = `MusicConfig.layer_fade`).
@export var layer_fade_seconds := -1.0
## Wait for the next beat or bar of the current music before a track switch begins.
@export var sync := Sync.NOW
