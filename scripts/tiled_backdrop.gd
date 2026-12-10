class_name TiledBackdrop
extends Control
## A full-screen picture that keeps its native pixel size (never stretched, so halftone dots stay round)
## and fills extra screen height by repeating one thin strip of the art's plain middle.
## The art is split at `split_row`: the part above stays at the top, the part below sits at the bottom of the
## screen, and strips of `tile_rows` source rows fill the gap in between.
## `TiledBackdrop.table()` and `TiledBackdrop.menu()` are the two ready-made versions.

const TABLE_ART := "res://art/ui/table_background.png"
const MENU_ART := "res://art/ui/main_menu_background.png"

@export var texture: Texture2D
## Source row where the repeating middle starts.
@export var split_row := 0.0
## Height (source rows) of the strip that repeats. For `snap_to_strips` use one full period of the art's dots.
@export var tile_rows := 17.0
## true: only whole strips are added, and the few rows that do not fit are cropped off the top and bottom edges
## (every dot stays exactly 1:1). false: the art stays anchored to the top and the strips are scaled a hair
## (well under 2% on a phone-sized gap) so the bottom piece lands exactly on the screen's bottom edge.
@export var snap_to_strips := true


## The table surface (combat, sandbox, minigames): yellow bands top and bottom, cyan halftone in the middle (period 17 px).
static func table() -> TiledBackdrop:
	var back := TiledBackdrop.new()
	back.texture = load(TABLE_ART)
	back.split_row = 952.0
	back.tile_rows = 17.0
	back.snap_to_strips = true
	return back


## The main menu art: anchored to the top (title and bars never move), extended below (dot period about 28.28 px).
static func menu() -> TiledBackdrop:
	var back := TiledBackdrop.new()
	back.texture = load(MENU_ART)
	back.split_row = 1581.0
	back.tile_rows = 28.284
	back.snap_to_strips = false
	return back


## Puts the table art inside `rect` (the playing surface, in `parent`'s coordinates), behind the parent's own drawing.
static func add_table_area(parent: Node2D, rect: Rect2) -> TiledBackdrop:
	var back := table()
	back.show_behind_parent = true
	parent.add_child(back)
	back.set_table_rect(rect)
	return back


func set_table_rect(rect: Rect2) -> void:
	position = rect.position
	size = rect.size


func _ready() -> void:
	if get_parent() is Control:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	resized.connect(queue_redraw)


func _draw() -> void:
	if texture == null:
		return
	var width := float(texture.get_width())
	var height := float(texture.get_height())
	var left := floorf((size.x - width) * 0.5)
	var extra := size.y - height
	if snap_to_strips:
		_draw_snapped(left, width, height, extra)
	else:
		_draw_squeezed(left, width, height, extra)


func _draw_snapped(left: float, width: float, height: float, extra: float) -> void:
	var count := int(ceilf(extra / tile_rows))  # strips added (negative: strips removed)
	var crop := count * tile_rows - extra  # rows too many, cropped from the top and bottom edges
	var top := -floorf(crop * 0.5)
	_piece(left, width, top, 0.0, split_row)
	var tail_from := split_row
	if count >= 0:
		for i in count:
			_piece(left, width, top + split_row + i * tile_rows, split_row, split_row + tile_rows)
	else:
		tail_from = minf(split_row - count * tile_rows, height - 1.0)
	_piece(left, width, top + split_row + maxi(count, 0) * tile_rows, tail_from, height)


func _draw_squeezed(left: float, width: float, height: float, extra: float) -> void:
	if extra <= 0.0:
		_piece(left, width, 0.0, 0.0, height)
		return
	_piece(left, width, 0.0, 0.0, split_row)
	var count := maxi(1, int(roundf(extra / tile_rows)))
	var step := extra / count
	for i in count:
		var dest := Rect2(left, split_row + i * step, width, step)
		draw_texture_rect_region(texture, dest, Rect2(0.0, split_row, width, tile_rows))
	_piece(left, width, split_row + extra, split_row, height)


## Draws source rows [from_row, to_row) 1:1 with their top at `y`.
func _piece(left: float, width: float, y: float, from_row: float, to_row: float) -> void:
	if to_row <= from_row:
		return
	draw_texture_rect_region(texture, Rect2(left, y, width, to_row - from_row), Rect2(0.0, from_row, width, to_row - from_row))
