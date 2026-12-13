class_name IconTile
extends Button
## A square icon button / badge: a glyph (`UiIcons`) on a tile. Kinds: BLACK (black fill, white glyph: the default),
## ORANGE (the main action), OUTLINE (white fill, thick black outline: passive things such as relics).
## Use `IconTile.make(glyph, kind, size, callback)`; `make_back` / `make_next` build the navigation arrows.

enum Kind { BLACK, ORANGE, OUTLINE }

@export var glyph := UiIcons.Glyph.STAR:
	set(value):
		glyph = value
		queue_redraw()
@export var kind := Kind.BLACK:
	set(value):
		kind = value
		queue_redraw()
## A thin accent line under the tile (rarity color); transparent = none.
var accent := Color(0, 0, 0, 0):
	set(value):
		accent = value
		queue_redraw()
## Draw as a non-interactive badge (e.g. status icons, relic tiles that are only shown).
var badge_only := false


static func make(glyph_id: int, tile_kind := Kind.BLACK, size := 72.0, callback := Callable()) -> IconTile:
	var tile := IconTile.new()
	tile.glyph = glyph_id
	tile.kind = tile_kind
	tile.custom_minimum_size = Vector2(size, size)
	tile.focus_mode = Control.FOCUS_NONE
	if callback.is_valid():
		tile.pressed.connect(callback)
	return tile


## Black square with a white left arrow. Replaces every text "Back" button.
static func make_back(callback: Callable, size := 96.0) -> IconTile:
	var tile := make(UiIcons.Glyph.BACK, Kind.BLACK, size, callback)
	tile.tooltip_text = "Back"
	tile.add_to_group("back_button")
	return tile


## Orange square with a white right arrow: next / confirm.
static func make_next(callback: Callable, size := 96.0) -> IconTile:
	return make(UiIcons.Glyph.NEXT, Kind.ORANGE, size, callback)


func _init() -> void:
	flat = true
	focus_mode = Control.FOCUS_NONE
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_to_group("keep_case")


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	var fill := UiStyle.INK
	var glyph_color := UiStyle.ON_INK
	match kind:
		Kind.ORANGE:
			fill = UiStyle.ORANGE
			glyph_color = UiStyle.ON_ORANGE
		Kind.OUTLINE:
			fill = UiStyle.CARD
			glyph_color = UiStyle.INK
	if disabled:
		fill = UiStyle.GREY_SOFT
		glyph_color = UiStyle.GREY
	var mode := get_draw_mode()
	var pressed_now := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
	if pressed_now and kind != Kind.ORANGE and not disabled:
		fill = UiStyle.ORANGE if kind == Kind.BLACK else UiStyle.GREY_SOFT
	draw_rect(box, fill)
	if kind == Kind.OUTLINE:
		var w := maxf(size.x * 0.07, 3.0)
		draw_rect(box.grow(-w * 0.5), UiStyle.GREY if disabled else UiStyle.INK, false, w)
	UiIcons.draw(self, glyph, box, glyph_color, fill)
	if accent.a > 0.0:
		draw_rect(Rect2(0.0, size.y - size.y * 0.08, size.x, size.y * 0.08), accent)
