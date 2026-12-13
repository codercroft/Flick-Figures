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
var _structured := false
var _seal: RaritySeal


## `text_override` replaces the default "name + description" layout (the shop adds prices).
## `figure_data` may be null for a card with no picture.
func setup(figure_data: FigureData, card_height: float, text_override := "", font_size := 0) -> void:
	data = figure_data
	custom_minimum_size = Vector2(0.0, card_height)
	_structured = text_override == "" and data != null
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_to_group("keep_case")
	if _structured:
		text = data.description
	else:
		text = text_override
	add_theme_font_size_override("font_size", font_size if font_size > 0 else (30 if _structured else 32))
	add_theme_font_override("font", UiStyle.body_font())
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		add_theme_color_override(color_name, UiStyle.INK)
	add_theme_color_override("font_disabled_color", UiStyle.INK_SOFT)
	add_theme_stylebox_override("normal", _box(UiStyle.WHITE, card_height))
	add_theme_stylebox_override("hover", _box(UiStyle.WHITE, card_height))
	add_theme_stylebox_override("pressed", _box(UiStyle.SHADE, card_height, UiStyle.ORANGE))
	add_theme_stylebox_override("focus", _box(UiStyle.WHITE, card_height))
	add_theme_stylebox_override("disabled", _box(UiStyle.SHADE, card_height))
	if _structured:
		_seal = RaritySeal.make(data.rarity, 104.0)
		_seal.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		_seal.offset_left = -124.0
		_seal.offset_top = -124.0
		_seal.offset_right = -16.0
		_seal.offset_bottom = -16.0
		add_child(_seal)


func _box(background: Color, card_height: float, border := UiStyle.INK) -> StyleBoxFlat:
	var box := UiStyle.outlined_box(background, 10, border, 5)
	box.content_margin_left = card_height + 20.0 if (data != null or glyph >= 0) else 28.0
	box.content_margin_right = 140.0 if _structured else 24.0
	box.content_margin_top = 84.0 if _structured else 12.0
	box.content_margin_bottom = 12.0
	return box


func _draw() -> void:
	if data == null:
		if glyph >= 0:
			var plain := Rect2(5.0, 5.0, size.y - 10.0, size.y - 10.0)
			draw_rect(plain, UiStyle.INK if not disabled else UiStyle.GREY)
			UiIcons.draw(self, glyph, plain, UiStyle.WHITE, UiStyle.INK)
		return
	var tile := Rect2(5.0, 5.0, size.y - 10.0, size.y - 10.0)
	draw_rect(tile, data.color.lerp(UiStyle.PAPER, 0.82))
	draw_rect(Rect2(tile.position.x + tile.size.x - 6.0, tile.position.y, 6.0, tile.size.y), UiStyle.INK)
	draw_rect(Rect2(tile.position.x, tile.end.y - 8.0, tile.size.x, 8.0), data.rarity_color())
	var radius := tile.size.x * 0.34
	var center := tile.get_center() + Vector2(-3.0, -2.0)
	draw_circle(center, radius, data.color)
	draw_arc(center, radius - 5.0, 0.0, TAU, 48, UiStyle.INK, 9.0, true)
	draw_circle(center + Vector2(-radius, -radius) * 0.3, radius * 0.22, data.color.lightened(0.4))
	var label := data.label if data.label != "" else data.display_name.left(1)
	var ink := data.color.darkened(0.5)
	var font_size := int(radius * (1.0 if label.length() <= 1 else 0.75))
	if data.icon == FigureIcons.Icon.NONE:
		draw_string(ThemeDB.fallback_font, center + Vector2(-radius, font_size * 0.35), label,
				HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, font_size, ink)
	else:
		font_size = int(font_size * 0.8)
		draw_string(ThemeDB.fallback_font, center + Vector2(-radius, -radius * 0.08), label,
				HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, font_size, ink)
		FigureIcons.draw(self, data.icon, center + Vector2(0.0, radius * 0.46), radius * 0.3, ink)
	if not _structured:
		if owned:
			_pill(Vector2(size.x - 150.0, 10.0), "OWNED", false)
		return
	# Header row: name (Doto), rarity pill, owned pill.
	var x := size.y + 20.0
	var title_font := get_theme_font("font", "TitleLabel")
	var title_size := 38
	var room := size.x - x - 140.0 - (190.0 if owned else 0.0)
	var name_width := title_font.get_string_size(data.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
	var pill_width := 200.0
	if name_width + pill_width > room:
		title_size = maxi(int(title_size * (room - pill_width) / name_width), 26)
		name_width = title_font.get_string_size(data.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
	draw_string(title_font, Vector2(x, 54.0), data.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, UiStyle.INK)
	var after := _pill(Vector2(x + name_width + 16.0, 20.0), data.rarity_name(), true)
	if owned:
		_pill(Vector2(after + 8.0, 20.0), "OWNED ✓", false)


## A small pill drawn by hand (filled ink or outlined); returns its right edge.
func _pill(at: Vector2, word: String, filled: bool) -> float:
	var font := UiStyle.body_font(2.0)
	var text := word.to_upper()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 34.0
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(100)
	box.set_border_width_all(3)
	box.border_color = UiStyle.INK
	box.bg_color = UiStyle.INK if filled else Color(1, 1, 1, 0)
	draw_style_box(box, Rect2(at, Vector2(width, 40.0)))
	draw_string(font, at + Vector2(0.0, 28.0), text, HORIZONTAL_ALIGNMENT_CENTER, width, 22, UiStyle.WHITE if filled else UiStyle.INK)
	return at.x + width
