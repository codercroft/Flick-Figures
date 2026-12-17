class_name EquipmentIcon
extends Control
## An equipment item's picture: a SOLID DARK GREY square (#2E3238, in night and day mode) with the item's art on it. The art is a
## 3-frame strip (`res://art/equipment/<icon_name>_icon_sheet.png`, 256x256 frames) that loops at 0.4 s per frame like a hand-drawn
## "boiling line"; every icon shares one clock so they flip together. Drop a strip in with the matching name and it just works.
## An item with no art gets a plain letter tile. Use `EquipmentIcon.make(item, size)` for a node, or `EquipmentIcon.draw_icon(...)`
## from any `_draw` (figure badges).

const BACKGROUND := Color("2e3238")
## Seconds each frame shows.
const FRAME_SECONDS := 0.4
const FRAMES := 3
const FRAME_SIZE := 256.0
const SHEET := "res://art/equipment/%s_icon_sheet.png"

static var _textures := {}

var item: EquipmentData:
	set(value):
		item = value
		queue_redraw()
## False = always show frame 0 (a still picture).
var animate := true
var _shown := -1


static func make(equipment: EquipmentData, side: float, animated := true) -> EquipmentIcon:
	var icon := EquipmentIcon.new()
	icon.item = equipment
	icon.animate = animated
	icon.custom_minimum_size = Vector2(side, side)
	return icon


## The strip for an item (null = no art). Cached.
static func texture_for(equipment: EquipmentData) -> Texture2D:
	if equipment == null or equipment.icon_name == "":
		return null
	if not _textures.has(equipment.icon_name):
		var path := SHEET % equipment.icon_name
		_textures[equipment.icon_name] = load(path) if ResourceLoader.exists(path) else null
	return _textures[equipment.icon_name]


## Which frame shows right now (all icons agree).
static func frame_now() -> int:
	return int(Time.get_ticks_msec() / (FRAME_SECONDS * 1000.0)) % FRAMES


## Draws the dark square and the item's picture into `rect` of `canvas`. `animate` false = frame 0. The canvas item should use
## linear filtering with mipmaps (`EquipmentIcon.smooth(canvas)`), since 256 px art is drawn small.
static func draw_icon(canvas: CanvasItem, equipment: EquipmentData, rect: Rect2, animate_frames := true) -> void:
	canvas.draw_rect(rect, BACKGROUND)
	var texture := texture_for(equipment)
	if texture != null:
		var frame := frame_now() if animate_frames else 0
		var art := rect.grow(-rect.size.x * 0.04)
		canvas.draw_texture_rect_region(texture, art, Rect2(frame * FRAME_SIZE, 0.0, FRAME_SIZE, FRAME_SIZE))
	elif equipment != null:  # no art: a plain letter tile
		var font := UiStyle.ui_font()
		var text := equipment.label
		var font_size := int(rect.size.x * (0.5 if text.length() <= 1 else 0.38))
		canvas.draw_string(font, Vector2(rect.position.x, rect.get_center().y + font_size * 0.35), text,
				HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, Color.WHITE)


## Linear filtering with mipmaps for a canvas item that draws icons.
static func smooth(canvas: CanvasItem) -> void:
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _process(_delta: float) -> void:
	if animate and texture_for(item) != null:
		var frame := frame_now()
		if frame != _shown:  # (redraws only when the frame flips)
			_shown = frame
			queue_redraw()


func _draw() -> void:
	var side := minf(size.x, size.y)
	var box := Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side))
	draw_icon(self, item, box, animate)
