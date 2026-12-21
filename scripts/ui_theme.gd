extends Node
## Autoload: puts the shared theme (`UiStyle.make_theme()`) on the project theme and the root window, and applies the small global
## conventions: short button labels are shown in capitals (bold, spaced), and `back` buttons become arrow tiles
## through `IconTile.make_back` where screens ask for it.

## Longer button texts (card descriptions, multi-line headers) keep their own case.
const MAX_CAPS_LENGTH := 26


func _init() -> void:
	UiStyle.load_mode()  # night (default) or day, before any screen builds


## Settings toggle: switches the palette, saves it and rebuilds the theme (the caller reloads the screen).
func set_night(on: bool) -> void:
	UiStyle.apply_mode(on)
	UiStyle.save_mode()
	var built := UiStyle.make_theme()
	var project := ThemeDB.get_project_theme()
	if project != null:
		project.merge_with(built)
	get_tree().root.theme = built


## Emitted after the text size setting changed (custom-drawn controls redraw / re-measure on it).
signal text_scale_changed

## TEXT SIZE sweeper. Theme sizes scale through `UiStyle.make_theme()`. Controls that carry their OWN `font_size` override
## (most hand-built labels and buttons) are tracked in a group and re-scaled here: the first time we see an override we
## remember it as the BASE size (meta), set base x scale, and remember what we set. If code later sets a new override
## (value differs from what we set), that value becomes the new base. Nothing runs at Normal size.
const TRACKED := &"text_scaled"
const META_BASE := &"_ts_base"
const META_SET := &"_ts_set"
## How often tracked controls are re-checked for code that set a new size (seconds).
@export var sweep_interval := 0.12
var _sweep_time := 0.0


func _process(delta: float) -> void:
	if UiStyle.text_scale_index == 0:
		return
	_sweep_time += delta
	if _sweep_time < sweep_interval:
		return
	_sweep_time = 0.0
	for node in get_tree().get_nodes_in_group(TRACKED):
		_scale_node(node as Control)


static func _scalable(node: Node) -> bool:
	return (node is Label or node is Button or node is LineEdit or node is TextEdit) and not node.is_in_group("no_text_scale")


func _track(node: Node) -> void:
	if not is_instance_valid(node) or node.is_in_group(TRACKED) or not node.is_inside_tree():
		return
	node.add_to_group(TRACKED)
	_scale_node(node as Control)


## Scales one control's own font size override to base x the current factor.
func _scale_node(node: Control) -> void:
	if node == null or not node.has_theme_font_size_override("font_size"):
		return
	var current := node.get_theme_font_size("font_size")
	var base := current
	if node.has_meta(META_SET) and current == int(node.get_meta(META_SET)):
		base = int(node.get_meta(META_BASE))
	var scaled := maxi(1, roundi(base * UiStyle.text_scale))
	if node.has_meta("_ts_fit_width") and (node is Label or node is Button):  # a title that was fitted to a width
		var width := float(node.get_meta("_ts_fit_width"))
		var needed: float = node.get_theme_font("font").get_string_size(node.text, HORIZONTAL_ALIGNMENT_LEFT, -1, scaled).x
		if needed > width:
			scaled = maxi(int(floor(scaled * width / needed)), 16)
	node.set_meta(META_BASE, base)
	node.set_meta(META_SET, scaled)
	if scaled == current:
		return
	node.add_theme_font_size_override("font_size", scaled)
	node.update_minimum_size()
	if node.has_method("on_text_scale_changed"):
		node.call("on_text_scale_changed")


## Settings: picks one of UiStyle.TEXT_SCALES, saves it and applies it to everything alive right now.
func set_text_scale(index: int) -> void:
	UiStyle.set_text_scale_index(index)
	UiStyle.save_mode()
	var built := UiStyle.make_theme()
	var project := ThemeDB.get_project_theme()
	if project != null:
		project.merge_with(built)
		project.default_font_size = built.default_font_size
	get_tree().root.theme = built
	_rescan(get_tree().root)
	if UiStyle.text_scale_index == 0:
		for node in get_tree().get_nodes_in_group(TRACKED):  # back at Normal: stop tracking
			node.remove_from_group(TRACKED)
			node.remove_meta(META_BASE)
			node.remove_meta(META_SET)
	text_scale_changed.emit()


## Walks the whole tree once (also the CanvasLayers): tracks every scalable control, re-scaling the ones already tracked.
func _rescan(node: Node) -> void:
	if _scalable(node):
		if node.is_in_group(TRACKED):
			_scale_node(node as Control)
		else:
			node.add_to_group(TRACKED)
			_scale_node(node as Control)
	for child in node.get_children():
		_rescan(child)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Controls under a CanvasLayer (top bar, overlays, combat HUD) do not inherit a window theme, but every Control falls
	# back to the PROJECT theme, so the new look is merged into that one.
	var built := UiStyle.make_theme()
	var project := ThemeDB.get_project_theme()
	if project != null:
		project.merge_with(built)
		project.default_font = built.default_font
		project.default_font_size = built.default_font_size
	get_tree().root.theme = built
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if UiStyle.text_scale_index != 0 and _scalable(node):
		_track.call_deferred(node)
	if node is Button and not node is IconTile and not node.is_in_group("keep_case"):
		_capitalize.call_deferred(node)


func _capitalize(button: Button) -> void:
	if not is_instance_valid(button):
		return
	var text := button.text
	if text == "" or text.length() > MAX_CAPS_LENGTH or text.contains("\n"):
		return
	if button.theme_type_variation == &"TitleButton":
		return
	button.text = text.to_upper()
