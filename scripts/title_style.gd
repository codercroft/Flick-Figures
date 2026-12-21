class_name TitleStyle
extends RefCounted
## The big-title look (Doto Black, a dot font). The fonts live in ONE place: `resources/ui_theme.tres` (the project's
## theme, `gui/theme/custom`), as theme type variations: `TitleLabel` and `TitleButton` (Doto Black), `TitleLabelLight`
## (Doto Bold). Change the font there and every title follows. Use it ONLY for big text (about 32 px and up):
## dot-matrix letters are hard to read small. Everything else keeps the default font.

const LABEL := &"TitleLabel"
const BUTTON := &"TitleButton"
const LABEL_LIGHT := &"TitleLabelLight"
## Below this size a title falls back to the normal font.
const MIN_TITLE_SIZE := 32


## Makes a label a title at `size` (shrunk to fit `width` when width > 0; below MIN_TITLE_SIZE it drops back to the
## normal font so it stays readable).
static func label(target: Label, size: int, width := 0.0) -> void:
	_apply(target, LABEL, size, width, target.text)


## Same for a button (its own text).
static func button(target: Button, size: int, width := 0.0) -> void:
	_apply(target, BUTTON, size, width, target.text)


## Applies the Doto look to `target` with `text` measured at `size`; shrinks down to fit `width`.
static func _apply(target: Control, variation: StringName, size: int, width: float, text: String) -> void:
	target.theme_type_variation = variation
	var final_size := size
	if width > 0.0:
		var font := target.get_theme_font("font", variation)
		var needed := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		if needed > width:
			final_size = int(floor(size * width / needed))
	if final_size < MIN_TITLE_SIZE:
		target.theme_type_variation = &""  # too small for dots: the normal font, shrunk to fit
		final_size = maxi(final_size, 28)
	target.add_theme_font_size_override("font_size", final_size)
	if width > 0.0:
		target.set_meta("_ts_fit_width", width)  # the Text size sweeper keeps the scaled title inside this width (UiTheme)
