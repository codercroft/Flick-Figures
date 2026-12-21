class_name FigureCard
extends Button
## A big tappable card: the figure's picture on a tinted square tile, its name (Doto), rarity pill, an "owned" pill,
## the description and a rarity seal. With `text_override` (the shop, pickers) the text is plain and the card is just
## the tile plus text. Outline: thick black; the rarity color is only a thin accent line on the picture tile.

var data: FigureData
## Draws an "Owned" pill (the offered figure is already in the player's deck).
var owned := false:
	set(value):
		owned = value
		queue_redraw()
## For cards without a figure (shop items): a UiIcons glyph on the picture tile; set it BEFORE `setup`.
var glyph := -1
## For cards that offer an equipment item: its animated picture on a dark square; set it BEFORE `setup`.
var equipment: EquipmentData
var _structured := false
var _seal: RaritySeal
var _tile := 140.0  # side of the picture tile (fixed at setup, never bigger than TILE_MAX)
var _base_height := 140.0
var _desc_font: Font
var _base_font_size := 32

const TILE_MAX := 200.0  # the picture never grows past this, however tall the card gets
const SEAL_SIZE := 88.0
const DESC_SIZE := 30  # (base sizes: everything below is multiplied by the Text size setting, see `UiStyle.ts`)


## `text_override` replaces the default "name + description" layout (the shop adds prices).
## `figure_data` may be null for a card with no picture. The card ALWAYS fits its text: the height grows to the wrapped
## description (the screen scrolls), the name shrinks to fit, the picture is scaled to at most TILE_MAX.
func setup(figure_data: FigureData, card_height: float, text_override := "", font_size := 0) -> void:
	data = figure_data
	_base_height = card_height
	_tile = minf(card_height, TILE_MAX) - 10.0
	custom_minimum_size = Vector2(0.0, card_height)
	_structured = text_override == "" and data != null
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	# The text of every card is DRAWN BY HAND (wrapped to the card's width, see _draw_plain_text). The Button's own autowrap
	# computes its minimum height from a width of about zero on the first layout pass, which stretched single cards huge.
	autowrap_mode = TextServer.AUTOWRAP_OFF
	clip_text = true
	add_to_group("keep_case")
	add_to_group("no_text_scale")  # draws its own text: sizes come from `_s()` / the font override, see below
	_desc_font = UiStyle.body_font()
	if _structured:
		text = ""  # drawn by hand (wrapped, never clipped)
		tooltip_text = data.description
	else:
		text = text_override
	_base_font_size = font_size if font_size > 0 else (DESC_SIZE if _structured else 32)
	add_theme_font_size_override("font_size", UiStyle.ts(_base_font_size))
	add_theme_font_override("font", _desc_font)
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		add_theme_color_override(color_name, Color(0, 0, 0, 0))  # (invisible: drawn by hand)
	add_theme_stylebox_override("normal", _box(UiStyle.CARD, card_height))
	add_theme_stylebox_override("hover", _box(UiStyle.CARD, card_height))
	add_theme_stylebox_override("pressed", _box(UiStyle.SHADE, card_height, UiStyle.ORANGE))
	add_theme_stylebox_override("focus", _box(UiStyle.CARD, card_height))
	add_theme_stylebox_override("disabled", _box(UiStyle.SHADE, card_height))
	if _structured:
		_seal = RaritySeal.make(data.rarity, SEAL_SIZE)
		_seal.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_seal.offset_left = -SEAL_SIZE - 14.0
		_seal.offset_top = 14.0
		_seal.offset_right = -14.0
		_seal.offset_bottom = 14.0 + SEAL_SIZE
		add_child(_seal)
	resized.connect(_fit_height)
	var theme_node = Engine.get_main_loop().root.get_node_or_null("UiTheme")  # live text size changes
	if theme_node != null:
		theme_node.text_scale_changed.connect(on_text_scale_changed)


func _box(background: Color, _card_height: float, border := UiStyle.INK) -> StyleBoxFlat:
	var box := UiStyle.outlined_box(background, 10, border, 5)
	box.content_margin_left = _tile + 30.0 if (data != null or glyph >= 0 or equipment != null) else 28.0
	box.content_margin_right = 24.0
	box.content_margin_top = 12.0
	box.content_margin_bottom = 14.0
	return box


func _text_x() -> float:
	if data == null and glyph < 0 and equipment == null:
		return 28.0  # (no picture: the text starts at the normal margin)
	return _tile + 10.0 + 20.0


## Grows the card to the wrapped description (structured cards).
func _fit_height() -> void:
	if size.x <= 0.0 or (not _structured and text == ""):
		return
	var width := size.x - _text_x() - 24.0
	var wanted: float
	if _structured:
		var lines_height := _desc_font.get_multiline_string_size(data.description, HORIZONTAL_ALIGNMENT_LEFT, width, UiStyle.ts(DESC_SIZE)).y
		wanted = maxf(_base_height, _desc_top() + lines_height + 18.0)
	else:  # plain text cards (shop, pickers): the wrapped text always fits
		var plain_size := UiStyle.ts(_base_font_size)
		wanted = maxf(_base_height, _desc_font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, plain_size).y + 28.0)
	if absf(wanted - custom_minimum_size.y) > 1.0:
		custom_minimum_size.y = wanted


var _shown_frame := -1


## Equipment pictures boil (3 frames, 0.4 s each): redraw only when the frame flips.
func _process(_delta: float) -> void:
	if equipment != null and EquipmentIcon.texture_for(equipment) != null:
		var frame := EquipmentIcon.frame_now()
		if frame != _shown_frame:
			_shown_frame = frame
			queue_redraw()


## The wrapped text of a plain card (shop, pickers, events), vertically centred; the card height always fits it.
func _draw_plain_text() -> void:
	if _structured or text == "":
		return
	var x := _text_x()
	var width := size.x - x - 24.0
	var font_size := UiStyle.ts(_base_font_size)
	var block := _desc_font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size).y
	var top := maxf((size.y - block) * 0.5, 12.0)
	draw_multiline_string(_desc_font, Vector2(x, top + _desc_font.get_ascent(font_size)), text, HORIZONTAL_ALIGNMENT_LEFT,
			width, font_size, -1, UiStyle.INK_SOFT if disabled else UiStyle.INK)


func _draw() -> void:
	_draw_plain_text()
	if data == null:
		if equipment != null:
			EquipmentIcon.smooth(self)
			EquipmentIcon.draw_icon(self, equipment, Rect2(5.0, 5.0, _tile, _tile))
			return
		if glyph >= 0:
			var plain := Rect2(5.0, 5.0, _tile, _tile)
			draw_rect(plain, UiStyle.INK if not disabled else UiStyle.GREY)
			UiIcons.draw(self, glyph, plain, UiStyle.ON_INK, UiStyle.INK)
		return
	var tile := Rect2(5.0, 5.0, _tile, _tile)
	draw_rect(tile, data.color.lerp(UiStyle.PAPER, 0.82 if not UiStyle.night else 0.68))
	draw_rect(Rect2(tile.position.x + tile.size.x - 6.0, tile.position.y, 6.0, tile.size.y), UiStyle.INK)
	draw_rect(Rect2(tile.position.x, tile.end.y - 8.0, tile.size.x, 8.0), data.rarity_color())
	var radius := tile.size.x * 0.34
	var center := tile.get_center() + Vector2(-3.0, -2.0)
	var art: FigureSprite = data.sprite if data.sprite != null and data.sprite.is_valid() else null
	texture_filter = art.canvas_filter() if art != null else CanvasItem.TEXTURE_FILTER_PARENT_NODE
	if FigureSprite.draw_display(self, data, center, radius):  # the figure's real picture (rest frame, state art)
		draw_arc(center, radius - 5.0, 0.0, TAU, 48, Color("0d0d0f"), 9.0, true)
	else:  # no art: the old placeholder disc with its letter and icon
		_draw_placeholder(center, radius)
	if not _structured:
		if owned:
			_pill(Vector2(size.x - UiStyle.ts(22) * 4.4 - 44.0, 10.0), "OWNED", false)
		return
	# Header: name (Doto, shrinks to fit), then the rarity / owned pills, then the wrapped description.
	var x := _text_x()
	var title_font := get_theme_font("font", "TitleLabel")
	var title_size := UiStyle.ts(38)
	var room := size.x - x - SEAL_SIZE - 34.0
	var name_width := title_font.get_string_size(data.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
	if name_width > room:
		title_size = maxi(int(title_size * room / name_width), 20)
		name_width = title_font.get_string_size(data.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
	var name_y := 12.0 + title_size * 0.95
	draw_string(title_font, Vector2(x, name_y), data.display_name, HORIZONTAL_ALIGNMENT_LEFT, room, title_size, UiStyle.INK)
	var pill_y := name_y + 12.0
	var after := _pill(Vector2(x, pill_y), data.rarity_name(), true)
	if owned:
		_pill(Vector2(after + 10.0, pill_y), "OWNED", false)
	var width := size.x - x - 24.0
	var desc_size := UiStyle.ts(DESC_SIZE)
	draw_multiline_string(_desc_font, Vector2(x, _desc_top() + _desc_font.get_ascent(desc_size)), data.description,
			HORIZONTAL_ALIGNMENT_LEFT, width, desc_size, -1, UiStyle.INK)


## Where the description starts: below the name row (name size) and the pill row (pill size).
func _desc_top() -> float:
	var name_y := 12.0 + UiStyle.ts(38) * 0.95  # (when the name shrinks to fit the room it only gets smaller)
	return name_y + 12.0 + _pill_height() + 10.0


func _pill_height() -> float:
	return UiStyle.ts(22) + 18.0


func on_text_scale_changed() -> void:
	add_theme_font_size_override("font_size", UiStyle.ts(_base_font_size))
	_fit_height()
	queue_redraw()


## A small pill drawn by hand (filled ink or outlined); returns its right edge.
func _pill(at: Vector2, word: String, filled: bool) -> float:
	var font := UiStyle.body_font(2.0)
	var text := word.to_upper()
	var pill_size := UiStyle.ts(22)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, pill_size).x + 34.0
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(100)
	box.set_border_width_all(3)
	box.border_color = UiStyle.INK
	box.bg_color = UiStyle.INK if filled else Color(1, 1, 1, 0)
	draw_style_box(box, Rect2(at, Vector2(width, _pill_height())))
	draw_string(font, at + Vector2(0.0, 6.0 + pill_size), text, HORIZONTAL_ALIGNMENT_CENTER, width, pill_size, UiStyle.ON_INK if filled else UiStyle.INK)
	return at.x + width


func _draw_placeholder(center: Vector2, radius: float) -> void:
	draw_circle(center, radius, data.color)
	draw_arc(center, radius - 5.0, 0.0, TAU, 48, Color("0d0d0f"), 9.0, true)
	draw_circle(center + Vector2(-radius, -radius) * 0.3, radius * 0.22, data.color.lightened(0.4))
	var label := data.label if data.label != "" else data.display_name.left(1)
	var ink := data.color.darkened(0.5)
	var font_size := int(radius * (1.0 if label.length() <= 1 else 0.75))
	if data.icon == FigureIcons.Icon.NONE:
		draw_string(UiStyle.ui_font(), center + Vector2(-radius, font_size * 0.35), label,
				HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, font_size, ink)
	else:
		font_size = int(font_size * 0.8)
		draw_string(UiStyle.ui_font(), center + Vector2(-radius, -radius * 0.08), label,
				HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, font_size, ink)
		FigureIcons.draw(self, data.icon, center + Vector2(0.0, radius * 0.46), radius * 0.3, ink)
