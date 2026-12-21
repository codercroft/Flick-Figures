class_name UiStyle
extends RefCounted
## The ONE place for the UI look: colors, fonts, pill / tile / card styles and the shared Theme.
## Direction: black ink on paper-white with a single orange accent. Square icon tiles (see `IconTile`, `UiIcons`),
## rounded pill text buttons, round rarity seals. Doto (titles only) is set in `resources/ui_theme.tres`.
## `UiTheme` (autoload) puts `make_theme()` on the root window, so every Control picks it up. To restyle the
## game, change the constants and the builders in this file.

## PALETTES. Night is the default. The names are roles, not colors: INK = text, outlines and solid fills; PAPER = the
## screen background; CARD = card / tile surfaces; ON_INK = text or glyphs drawn on an INK fill; ON_ORANGE = on orange.
## Call `apply_mode()` (done at start-up by `UiTheme`) to switch; a screen reload picks the change up.
const MODE_FILE := "user://ui_mode.cfg"

static var night := true
static var reopen_settings := false  # set by the Settings toggle: the reloaded menu opens Settings again
static var INK := Color("eef0f3")
static var PAPER := Color("0f1114")
static var CARD := Color("191c21")
static var ON_INK := Color("0f1114")
static var ON_ORANGE := Color("0f1114")
static var ORANGE := Color("ff7a00")
static var GREY := Color("6b737c")  # disabled strokes and text
static var GREY_SOFT := Color("2c3138")  # disabled fill, faint rules
static var INK_SOFT := Color("9aa3ab")  # secondary text
static var SHADE := Color("23272d")  # a slightly different surface (empty slots, locked cells)

## Rarity accents (thin outlines only): Common, Uncommon, Rare.
const RARITY := [Color("2f9e5b"), Color("2f7fd0"), Color("c07a00")]

static func apply_mode(is_night: bool) -> void:
	night = is_night
	_theme = null
	if night:
		INK = Color("eef0f3")
		PAPER = Color("0f1114")
		CARD = Color("191c21")
		ON_INK = Color("0f1114")
		ON_ORANGE = Color("0f1114")
		GREY = Color("6b737c")
		GREY_SOFT = Color("2c3138")
		INK_SOFT = Color("9aa3ab")
		SHADE = Color("23272d")
	else:
		INK = Color("0d0d0f")
		PAPER = Color("e8edf1")
		CARD = Color("ffffff")
		ON_INK = Color("ffffff")
		ON_ORANGE = Color("ffffff")
		GREY = Color("9aa3ab")
		GREY_SOFT = Color("c9d1d8")
		INK_SOFT = Color("4a5159")
		SHADE = Color("d3dae0")
	RenderingServer.set_default_clear_color(PAPER)


static func load_mode() -> void:
	var cfg := ConfigFile.new()
	var is_night := true
	if cfg.load(MODE_FILE) == OK:
		is_night = bool(cfg.get_value("ui", "night", true))
		text_scale_index = clampi(int(cfg.get_value("ui", "text_size", 0)), 0, TEXT_SCALES.size() - 1)
		text_scale = TEXT_SCALES[text_scale_index]
	apply_mode(is_night)


static func save_mode() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("ui", "night", night)
	cfg.set_value("ui", "text_size", text_scale_index)
	cfg.save(MODE_FILE)


## TEXT SIZE (Settings, accessibility). ONE global factor for all UI text: the theme sizes are multiplied by it in
## `make_theme()`, every explicit `font_size` override is multiplied by `UiTheme` (its sweeper), and hand-drawn text
## uses `ts()` / `ts_capped()`. Index into TEXT_SCALES; saved with the day / night mode.
const TEXT_SCALES := [1.0, 1.15, 1.3, 1.5]
const TEXT_SCALE_NAMES := ["Normal", "Large", "Larger", "Largest"]
static var text_scale_index := 0
static var text_scale := 1.0


static func set_text_scale_index(index: int) -> void:
	text_scale_index = clampi(index, 0, TEXT_SCALES.size() - 1)
	text_scale = TEXT_SCALES[text_scale_index]
	_theme = null


## A base font size (game units) times the text size setting. Use for hand-drawn text (`draw_string`) and sizes computed in code.
static func ts(size: float) -> int:
	return maxi(1, roundi(size * text_scale))


## Same, but the factor is capped (numbers drawn ON figures: they grow with the setting but never swallow the figure).
static func ts_capped(size: float, cap := 1.25) -> int:
	return maxi(1, roundi(size * minf(text_scale, cap)))

const BORDER := 4  # the thick outline used on cards, tiles and outlined pills
const PILL_HEIGHT := 84.0

static var _theme: Theme


## The shared theme (built once). Based on `resources/ui_theme.tres`, which keeps the Doto title variations.
static func make_theme() -> Theme:
	if _theme != null:
		return _theme
	var theme: Theme = (load("res://resources/ui_theme.tres") as Theme).duplicate()
	theme.default_font = body_font()
	theme.default_font_size = ts(30)
	# Labels: ink on paper.
	theme.set_color("font_color", "Label", INK)
	theme.set_color("font_outline_color", "Label", PAPER)
	theme.set_constant("outline_size", "Label", 0)
	theme.set_stylebox("normal", "Label", StyleBoxEmpty.new())
	# Titles keep their dots but turn to ink (callers on art override the color).
	for title in ["TitleLabel", "TitleLabelLight"]:
		theme.set_color("font_color", title, INK)
		theme.set_color("font_outline_color", title, PAPER)
		theme.set_constant("outline_size", title, 0)
	# Pills.
	var button_font := body_font(1.0)
	theme.set_font("font", "Button", button_font)
	theme.set_font_size("font_size", "Button", ts(32))
	for title_type in ["TitleLabel", "TitleLabelLight", "TitleButton"]:  # (sizes come from ui_theme.tres, scaled here)
		theme.set_font_size("font_size", title_type, ts(theme.get_font_size("font_size", title_type)))
	theme.set_font_size("font_size", "TooltipLabel", ts(26))
	_pill_theme(theme, "Button", false)
	theme.add_type("SecondaryButton")
	theme.set_type_variation("SecondaryButton", "Button")
	_pill_theme(theme, "SecondaryButton", true)
	for small in ["SmallButton", "SmallSecondaryButton"]:  # tighter pills for dense panels (sandbox)
		theme.add_type(small)
		theme.set_type_variation(small, "Button")
		_pill_theme(theme, small, small == "SmallSecondaryButton", 16.0, 6.0)
	theme.set_type_variation("TitleButton", "Button")
	theme.set_color("font_color", "TitleButton", Color.WHITE)
	theme.set_color("font_hover_color", "TitleButton", Color.WHITE)
	theme.set_color("font_pressed_color", "TitleButton", Color.WHITE)
	theme.set_color("font_outline_color", "TitleButton", Color.BLACK)
	# Panels and scrolling.
	theme.set_stylebox("panel", "PanelContainer", card_box())
	theme.set_stylebox("panel", "Panel", card_box())
	theme.set_stylebox("normal", "LineEdit", outlined_box(CARD, 16))
	theme.set_stylebox("focus", "LineEdit", outlined_box(CARD, 16, ORANGE))
	theme.set_color("font_color", "LineEdit", INK)
	theme.set_color("caret_color", "LineEdit", ORANGE)
	theme.set_stylebox("slider", "HSlider", _bar_box(GREY_SOFT))
	theme.set_stylebox("grabber_area", "HSlider", _bar_box(INK))
	theme.set_stylebox("grabber_area_highlight", "HSlider", _bar_box(ORANGE))
	theme.set_icon("grabber", "HSlider", _square_icon(INK, 40))
	theme.set_icon("grabber_highlight", "HSlider", _square_icon(ORANGE, 40))
	theme.set_icon("grabber_disabled", "HSlider", _square_icon(GREY, 40))
	theme.set_constant("center_grabber", "HSlider", 1)
	for check_type in ["CheckButton", "CheckBox"]:  # toggles: plain ink text with a square box (black + orange when on)
		for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			theme.set_stylebox(state, check_type, StyleBoxEmpty.new())
		for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			theme.set_color(color_name, check_type, INK)
		for icon_name in ["checked", "checked_disabled", "radio_checked"]:
			theme.set_icon(icon_name, check_type, _check_icon(true))
		for icon_name in ["unchecked", "unchecked_disabled", "radio_unchecked"]:
			theme.set_icon(icon_name, check_type, _check_icon(false))
		theme.set_constant("h_separation", check_type, 20)
	var scroll_grab := flat_box(INK)
	scroll_grab.set_corner_radius_all(6)
	theme.set_stylebox("grabber", "VScrollBar", scroll_grab)
	theme.set_stylebox("grabber_highlight", "VScrollBar", scroll_grab)
	theme.set_stylebox("grabber_pressed", "VScrollBar", scroll_grab)
	theme.set_stylebox("scroll", "VScrollBar", StyleBoxEmpty.new())
	_theme = theme
	return theme


## The plain bold sans used for everything but titles (the engine default font, emboldened).
static func body_font(spacing := 0.0) -> Font:
	var font := FontVariation.new()
	font.base_font = load("res://art/fonts/SpaceGrotesk-Bold.ttf") as Font  # Space Grotesk (SIL OFL), all body text
	font.spacing_glyph = int(spacing)
	return font


## The shared body font for hand-drawn text (cached; `draw_string` callers use this instead of the engine fallback).
static var _ui_font: Font
static func ui_font() -> Font:
	if _ui_font == null:
		_ui_font = body_font()
	return _ui_font


# --- Boxes -------------------------------------------------------------------------------------------------------

static func flat_box(fill: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	return box


## A filled box with a thick ink outline and rounded corners (a card when `radius` is small).
static func outlined_box(fill: Color, radius := 18, border := INK, width := BORDER) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 20.0
	box.content_margin_right = 20.0
	box.content_margin_top = 12.0
	box.content_margin_bottom = 12.0
	return box


## White card with a thick black outline (reward cards, panels).
static func card_box(fill := CARD) -> StyleBoxFlat:
	var box := outlined_box(fill, 8)
	box.content_margin_left = 16.0
	box.content_margin_right = 16.0
	return box


static func _bar_box(fill: Color) -> StyleBoxFlat:
	var box := flat_box(fill)
	box.set_corner_radius_all(8)
	box.content_margin_top = 8.0
	box.content_margin_bottom = 8.0
	return box


## The toggle box: white with a thick black outline; filled black with an orange square when on.
static func _check_icon(on: bool) -> Texture2D:
	var size := 56
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(INK)
	image.fill_rect(Rect2i(6, 6, size - 12, size - 12), INK if on else CARD)
	if on:
		image.fill_rect(Rect2i(16, 16, size - 32, size - 32), ORANGE)
	return ImageTexture.create_from_image(image)


static func _square_icon(color: Color, size: int) -> Texture2D:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


## A solid pill (primary) or an outlined pill (secondary), plus the dashed disabled look.
static func pill_box(secondary: bool, state: String, pad_x := 34.0, pad_y := 14.0) -> StyleBox:
	if state == "disabled":
		var dashed := DashedBox.new()
		dashed.color = GREY
		dashed.fill = Color(0.0, 0.0, 0.0, 0.0)
		dashed.set_content_margin_all(0.0)
		dashed.content_margin_left = pad_x
		dashed.content_margin_right = pad_x
		dashed.content_margin_top = pad_y
		dashed.content_margin_bottom = pad_y
		return dashed
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(100)
	box.set_border_width_all(BORDER)
	box.border_color = INK
	box.content_margin_left = pad_x
	box.content_margin_right = pad_x
	box.content_margin_top = pad_y
	box.content_margin_bottom = pad_y
	match state:
		"hover":
			box.bg_color = INK_SOFT if not secondary else CARD
		"pressed":
			box.bg_color = ORANGE if not secondary else GREY_SOFT
			box.border_color = INK
		_:
			box.bg_color = INK if not secondary else Color(1, 1, 1, 0.0)
	return box


static func _pill_theme(theme: Theme, type: String, secondary: bool, pad_x := 34.0, pad_y := 14.0) -> void:
	for state in ["normal", "hover", "pressed", "disabled"]:
		theme.set_stylebox(state, type, pill_box(secondary, state, pad_x, pad_y))
	var focus := StyleBoxEmpty.new()
	theme.set_stylebox("focus", type, focus)
	var text := INK if secondary else ON_INK
	for color_name in ["font_color", "font_hover_color", "font_focus_color"]:
		theme.set_color(color_name, type, text)
	theme.set_color("font_pressed_color", type, ON_ORANGE if not secondary else INK)
	theme.set_color("font_disabled_color", type, GREY)
	theme.set_constant("outline_size", type, 0)
	theme.set_constant("h_separation", type, 14)


# --- Small builders ----------------------------------------------------------------------------------------------

## A text pill button. `secondary` = outlined. Label is upper-cased by `UiTheme` (short texts only).
static func pill(text: String, secondary := false, callback := Callable()) -> Button:
	var button := Button.new()
	button.text = text
	if secondary:
		button.theme_type_variation = &"SecondaryButton"
	button.custom_minimum_size = Vector2(0.0, PILL_HEIGHT)
	if callback.is_valid():
		button.pressed.connect(callback)
	return button


## A small label pill ("COMMON", "OWNED"): filled ink or outlined.
static func tag(text: String, filled := true, accent := INK) -> PanelContainer:
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(100)
	box.set_border_width_all(3)
	box.border_color = accent if filled else INK
	box.bg_color = INK if filled else Color(1, 1, 1, 0)
	box.content_margin_left = 20.0
	box.content_margin_right = 20.0
	box.content_margin_top = 4.0
	box.content_margin_bottom = 4.0
	panel.add_theme_stylebox_override("panel", box)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	label.text = text.to_upper()
	label.add_theme_font_override("font", body_font(2.0))
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", ON_INK if filled else INK)
	panel.add_child(label)
	return panel


## A bottom action: "Back" becomes the black arrow tile (left aligned), skip / leave / close style words an outlined
## pill, everything else a solid black pill.
static func action(text: String, callback: Callable) -> Button:
	var key := text.strip_edges().to_lower()
	if key == "back":
		var tile := IconTile.make_back(callback)
		tile.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		return tile
	var secondary := false
	for word in ["skip", "leave", "close", "cancel", "discard", "send to", "no"]:
		if key.begins_with(word):
			secondary = true
	var button := pill(text, secondary, callback)
	button.custom_minimum_size = Vector2(0.0, 96.0)
	button.add_theme_font_size_override("font_size", 36)
	return button


static func rarity_color(rarity: int) -> Color:
	return RARITY[clampi(rarity, 0, RARITY.size() - 1)]


## Ink text on art (a thin paper halo keeps it readable on the halftone table).
static func on_art(label: Label, size := 0) -> void:
	label.add_theme_color_override("font_color", INK)
	label.add_theme_color_override("font_outline_color", PAPER)
	label.add_theme_constant_override("outline_size", 10)
	if size > 0:
		label.add_theme_font_size_override("font_size", size)


## A rounded outline that is drawn dashed (used for disabled pills).
class DashedBox:
	extends StyleBox
	var color := Color.GRAY
	var fill := Color(0, 0, 0, 0)
	var dash := 14.0
	var gap := 10.0
	var width := 4.0

	func _draw(to_canvas_item: RID, rect: Rect2) -> void:
		var inset := width * 0.5
		var area := rect.grow(-inset)
		var radius := minf(area.size.y * 0.5, area.size.x * 0.5)
		var points := PackedVector2Array()
		var corner_steps := 8
		var centers := [Vector2(area.end.x - radius, area.position.y + radius), Vector2(area.end.x - radius, area.end.y - radius),
				Vector2(area.position.x + radius, area.end.y - radius), Vector2(area.position.x + radius, area.position.y + radius)]
		for c in 4:
			for s in corner_steps + 1:
				var angle := -PI * 0.5 + (c + float(s) / corner_steps) * PI * 0.5
				points.append(centers[c] + Vector2(cos(angle), sin(angle)) * radius)
		points.append(points[0])
		var drawing := true
		var left := dash
		for i in points.size() - 1:
			var a := points[i]
			var b := points[i + 1]
			var length := a.distance_to(b)
			var at := 0.0
			while at < length:
				var step := minf(left, length - at)
				if drawing:
					RenderingServer.canvas_item_add_line(to_canvas_item, a.lerp(b, at / length), a.lerp(b, (at + step) / length), color, width)
				at += step
				left -= step
				if left <= 0.001:
					drawing = not drawing
					left = dash if drawing else gap
