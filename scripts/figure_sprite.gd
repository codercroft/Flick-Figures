class_name FigureSprite
extends Resource
## Optional picture for a figure (`FigureData.sprite`): a sprite sheet plus how to animate it.
## Figures without one keep the placeholder drawing. The format is explained in SPRITES.md.
## All swappable numbers are here, so a new export only needs a new texture and (if the size changed) a new
## `frame_size` / `circle_diameter`.

## The sprite sheet: all frames in ONE row, left to right, every frame `frame_size` big.
@export var texture: Texture2D
## Size of ONE frame in the sheet (px).
@export var frame_size := Vector2i(272, 272)
## Width in px of the round body inside a frame (0 = the whole frame width). The sprite is scaled so this circle
## matches the figure's collision radius.
@export var circle_diameter := 0.0
## Where the circle's centre is, relative to the frame centre (px), in case the art is not perfectly centred.
@export var circle_offset := Vector2.ZERO
## Animations by name. "roll" is the only one used so far.
@export var animations := {}
## false = crisp pixel art (nearest-neighbor); true = smooth (linear) scaling.
@export var smooth := false
## Hide the placeholder letter / icon on the figure (the picture shows who it is).
@export var hide_label := true

@export_group("State art")
## Optional resting pictures by state (one single frame each, same size as `frame_size`). An ability picks the state
## with `FigureAbility.get_sprite_state()`; while the figure rests, that picture replaces the sheet's rest frame (the
## roll is unchanged). Add a state = add a texture here (and a number to `state_scales`) and return its index from the ability.
@export var state_textures: Array[Texture2D] = []
## Draw size of each state picture (1 = as drawn). Use it to normalise art that was drawn bigger or smaller than the
## sheet's body (Piggy Bank, Spitter and Eater are resized by the game itself, so their art must not grow twice).
@export var state_scales := PackedFloat32Array()

@export_group("Rolling")
## Speed (px/s) at which the roll plays at its own fps. Faster = quicker roll, slower = slower roll.
@export var reference_speed := 900.0
## The roll never plays slower or faster than these multiples of its fps while moving.
@export var min_rate := 0.35
@export var max_rate := 3.0
## While settling, the roll finishes forward at this multiple of its fps.
@export var settle_rate := 1.0
## A bounce (the figure turns around) plays the roll backwards for this many seconds.
@export var bounce_reverse_seconds := 0.16
## The direction the picture rolls toward, in degrees (Godot angles: 0 = right, 90 = down). Crazy Man's frames roll
## the face in from the top, i.e. down.
@export var travel_angle_degrees := 90.0
## Turn the picture so it rolls the way the figure travels.
@export var rotate_to_motion := true
## At rest the picture turns back upright (otherwise it keeps its last angle).
@export var upright_at_rest := true
## How fast the picture turns (per second; higher = snappier).
@export var turn_speed := 14.0
## The picture turns WITH the physics body (a spinning boss like Skull-o-tron) instead of turning toward the travel direction.
@export var follow_body_rotation := false
## Which animation shows at rest and rolls while moving.
@export var roll_animation := "roll"


func get_animation(animation_name: String) -> SpriteAnimation:
	return animations.get(animation_name) as SpriteAnimation


func is_valid() -> bool:
	return texture != null and frame_size.x > 0 and frame_size.y > 0


## Source rectangle of a frame in the sheet (0-based).
func frame_rect(index: int) -> Rect2:
	var columns := maxi(int(texture.get_width()) / frame_size.x, 1)
	var i := clampi(index, 0, columns - 1)
	return Rect2(Vector2(i * frame_size.x, 0.0), Vector2(frame_size))


## Pixels of the picture per pixel of figure radius x 2: scale that makes the drawn circle fit a collision radius.
func scale_for_radius(radius: float) -> float:
	var diameter := circle_diameter if circle_diameter > 0.0 else float(frame_size.x)
	return radius * 2.0 / diameter


## Where to draw a frame so the circle's centre sits on the origin, at the given figure radius.
func dest_rect(radius: float) -> Rect2:
	var s := scale_for_radius(radius)
	return Rect2(-(Vector2(frame_size) * 0.5 + circle_offset) * s, Vector2(frame_size) * s)


func has_state(state: int) -> bool:
	return state >= 0 and state < state_textures.size() and state_textures[state] != null


## Where to draw a state picture (like `dest_rect`, times the state's scale around the circle's centre).
func state_dest_rect(radius: float, state: int) -> Rect2:
	var s := scale_for_radius(radius) * (state_scales[state] if state < state_scales.size() else 1.0)
	return Rect2(-(Vector2(frame_size) * 0.5 + circle_offset) * s, Vector2(frame_size) * s)


## The frame shown at rest (index into the sheet).
func rest_frame() -> int:
	var anim := get_animation(roll_animation)
	if anim == null or anim.frames.is_empty():
		return 0
	return anim.frames[anim.resolved_rest_index()]


## Texture filter a canvas item needs to draw this sprite (crisp pixel art or smooth with mipmaps).
func canvas_filter() -> int:
	return CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if smooth else CanvasItem.TEXTURE_FILTER_NEAREST


## DISPLAY (not on the table): draws a figure's real picture (its rest frame, plus the ability's display overlay such as Count
## Downula's tile) centred on `center` at `radius` and returns true. Returns false when the figure has no art, and the caller
## draws the placeholder. Every screen that shows a figure (cards, badges, pickers) goes through this.
static func draw_display(canvas: CanvasItem, data: FigureData, center: Vector2, radius: float, tint := Color.WHITE) -> bool:
	if data == null or data.sprite == null or not data.sprite.is_valid():
		return false
	var picture: FigureSprite = data.sprite
	var rect := picture.dest_rect(radius)
	rect.position += center
	canvas.draw_texture_rect_region(picture.texture, rect, picture.frame_rect(picture.rest_frame()), tint)
	if data.ability != null:
		data.ability.draw_display_overlay(data, canvas, rect)
	return true
