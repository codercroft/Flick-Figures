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


func _ready() -> void:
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
