class_name NameFit
extends RefCounted
## Helpers so names always lay out horizontally. An autowrap Label inside a container that gives it almost no width wraps
## per CHARACTER (one letter per line). A label made here has a sensible minimum width and expands sideways, and its font
## shrinks until the longest WORD fits, so names wrap at word boundaries (two lines at most for a two-word name).


## The largest font size (max_size down to min_size) at which the longest word of `text` fits in `width` px.
static func fit_size(text: String, width: float, max_size: int, min_size := 18) -> int:
	var font := UiStyle.ui_font()
	var longest := 0.0
	for word in text.split(" ", false):
		longest = maxf(longest, font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, max_size).x)
	if longest <= 0.0 or longest <= width:
		return max_size
	return clampi(int(floor(max_size * width / longest)), min_size, max_size)


## Makes `label` safe for names: word wrap, expands sideways, never narrower than `min_width`, font shrunk to fit `fit_width`.
static func apply(label: Label, text: String, size: int, fit_width: float, min_width := 120.0) -> void:
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.x = maxf(label.custom_minimum_size.x, min_width)
	label.add_theme_font_size_override("font_size", fit_size(text, fit_width, size))


## A word-wrapped label that keeps a minimum width (for names and text inside rows and headers).
static func label(text: String, size: int, color: Color, fit_width := 440.0, min_width := 120.0) -> Label:
	var result := Label.new()
	apply(result, text, size, fit_width, min_width)
	result.add_theme_color_override("font_color", color)
	return result
