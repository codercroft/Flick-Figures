class_name SpriteAnimation
extends Resource
## One animation of a figure's sprite sheet: which frames, in which order, how fast.
## Frame numbers are 0-BASED positions in the sheet (0 = leftmost frame). See SPRITES.md.

enum Loop { LOOP, PING_PONG, ONCE }

## Sheet frames in play order, e.g. [0, 1, 2, 3] (repeat or skip numbers freely).
@export var frames := PackedInt32Array([0])
## Frames per second at the sprite's `reference_speed` (the roll speeds up and slows down around it).
@export var fps := 12.0
## What happens after the last frame while it keeps playing.
@export var loop := Loop.LOOP
## Which entry of `frames` is shown at rest (-1 = the last one).
@export var rest_index := -1


func frame_count() -> int:
	return frames.size()


func resolved_rest_index() -> int:
	if frames.is_empty():
		return 0
	return frames.size() - 1 if rest_index < 0 else clampi(rest_index, 0, frames.size() - 1)
