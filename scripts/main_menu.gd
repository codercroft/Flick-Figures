extends Control
## The first screen: the menu art with six bar buttons (Continue, New Run, Sandbox, Compendium, Run History,
## Settings). Continue is dimmed and disabled without a saved run (the bars never move). New Run asks first if it
## would replace a saved run. The confirm, Ascension and Settings pages open as a dark panel over the art.
## Everything is built in code like the other screens.

var TITLE_COLOR: Color = UiStyle.INK
## `_button` colors: ink = solid pill, SECONDARY = outlined pill (kept as colors so the call sites stay readable).
var INK: Color = UiStyle.INK
const SECONDARY := Color(0.45, 0.48, 0.58)
const BAR_ART := "res://art/ui/menu_bar.png"
## Where the bars sit in the 1080x1920 menu art (from the mockup): left edge and vertical centres.
const BAR_LEFT := 487.0
const BAR_CENTERS := [270.0, 457.0, 651.0, 839.0, 1036.0, 1255.0]

## Bar size (game units; the art is 2117x288).
@export var bar_width := 510.0
@export var bar_height := 69.4
## Extra tappable height above and below each bar (the bars are thin for a thumb).
@export var bar_touch_padding := 28.0
## Left part of the bar (stripes and little square) that the text keeps clear of.
@export var bar_text_left := 110.0
@export var bar_font_size := 40
## Hover and pressed feedback: the bar art is darkened and scaled a little (no extra graphics).
@export var hover_darken := 0.88
@export var pressed_darken := 0.72
@export var hover_scale := 1.02
@export var pressed_scale := 0.98
@export var disabled_alpha := 0.4

## Button size of the sub pages (game units; the viewport is 1080 wide).
@export var button_width := 760.0
@export var button_height := 120.0

var _root := VBoxContainer.new()
var _overlay := ColorRect.new()
var _bars := Control.new()
var _bar_art: Array[TextureRect] = []
var _bar_buttons: Array[Button] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()  # shows behind the art on very wide screens
	background.color = UiStyle.PAPER
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	add_child(TiledBackdrop.menu())
	_build_bars()
	add_child(_bars)
	_overlay.color = UiStyle.PAPER
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)
	var insets := SafeArea.insets()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.offset_left = 40.0 + insets.left
	_root.offset_right = -(40.0 + insets.right)
	_root.offset_top = 40.0 + insets.top
	_root.offset_bottom = -(60.0 + insets.bottom)
	_root.add_theme_constant_override("separation", 22)
	_overlay.add_child(_root)
	_show_main()
	if UiStyle.reopen_settings:
		UiStyle.reopen_settings = false
		_show_settings()
	MusicManager.set_music_state(0, MusicManager.MENU)


# --- The six bars ------------------------------------------------------------------------

func _build_bars() -> void:
	var texture: Texture2D = load(BAR_ART)
	var entries := [
		["Continue", _on_continue],
		["New Run", _on_new_run],
		["Sandbox", _open_sandbox],
		["Compendium", _open_scene.bind("res://scenes/compendium.tscn")],
		["Run History", _open_scene.bind("res://scenes/run_history.tscn")],
		["Settings", _show_settings],
	]
	_bars.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in entries.size():
		var centre_y: float = BAR_CENTERS[i]
		var art := TextureRect.new()
		art.texture = texture
		art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_SCALE
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.position = Vector2(BAR_LEFT, centre_y - bar_height * 0.5)
		art.size = Vector2(bar_width, bar_height)
		art.pivot_offset = art.size * 0.5
		_bars.add_child(art)
		var button := Button.new()
		button.text = entries[i][0]
		button.flat = true
		button.focus_mode = Control.FOCUS_NONE
		button.position = Vector2(BAR_LEFT, centre_y - bar_height * 0.5 - bar_touch_padding)
		button.size = Vector2(bar_width, bar_height + bar_touch_padding * 2.0)
		TitleStyle.button(button, bar_font_size, bar_width - bar_text_left - 24.0)  # Doto Black, shrunk to the bar
		button.add_theme_constant_override("outline_size", 6)  # thinner than big titles: the bar is small
		for colour in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			button.add_theme_color_override(colour, Color.WHITE)
		button.add_theme_color_override("font_disabled_color", Color(1.0, 1.0, 1.0, disabled_alpha))
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			var box := StyleBoxEmpty.new()  # the bar art is the button's look
			box.content_margin_left = bar_text_left
			button.add_theme_stylebox_override(state, box)
		button.pressed.connect(entries[i][1])
		var index := i
		button.mouse_entered.connect(_refresh_bar.bind(index))
		button.mouse_exited.connect(_refresh_bar.bind(index))
		button.button_down.connect(_refresh_bar.bind(index))
		button.button_up.connect(_refresh_bar.bind(index))
		_bars.add_child(button)
		_bar_art.append(art)
		_bar_buttons.append(button)
	_bar_buttons[0].disabled = not RunManager.has_saved_run()
	for i in entries.size():
		_refresh_bar(i)


## Darken / scale the bar art for its state (normal, hover, pressed, disabled).
func _refresh_bar(index: int) -> void:
	var button := _bar_buttons[index]
	var art := _bar_art[index]
	var shade := 1.0
	var scale_to := 1.0
	var alpha := 1.0
	if button.disabled:
		alpha = disabled_alpha
	elif button.button_pressed and button.is_hovered():
		shade = pressed_darken
		scale_to = pressed_scale
	elif button.is_hovered():
		shade = hover_darken
		scale_to = hover_scale
	art.modulate = Color(shade, shade, shade, alpha)
	art.scale = Vector2(scale_to, scale_to)


## True while the six bars are the screen; the sub pages hide them and show the dark panel.
func _set_main(on: bool) -> void:
	_bars.visible = on
	_overlay.visible = not on


# --- Screens -----------------------------------------------------------------------------

func _clear() -> void:
	_set_main(false)
	for child in _root.get_children():
		_root.remove_child(child)
		child.queue_free()


func _title() -> void:  # (the title is the art now: a small top gap keeps the sub pages where they were)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.size_flags_stretch_ratio = 0.8
	_root.add_child(spacer)


func _show_main() -> void:
	_clear()
	_set_main(true)
	_bar_buttons[0].disabled = not RunManager.has_saved_run()
	for i in _bar_buttons.size():
		_refresh_bar(i)


## Sandbox: free play with any setup. It never touches saves, unlocks, run history or the Compendium.
func _open_sandbox() -> void:
	SandboxSetup.begin()
	SandboxSetup.prepare()
	get_tree().change_scene_to_file(NodeScenes.COMBAT_SCENE)


func _show_confirm_new_run() -> void:
	_clear()
	_title()
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_child(spacer)
	_label("Start a new run?", 56, UiStyle.INK, true)
	_label("Your saved run will be lost.", 38, UiStyle.INK_SOFT)
	_button("Yes, start a new run", INK, _show_ascension_select)
	_button("No, go back", SECONDARY, _show_main)


## Pick the Ascension level for the new run (any unlocked one), with its description and everything that stacks.
func _show_ascension_select(selected := -1) -> void:
	var config: AscensionConfig = RunManager.config.ascension
	var unlocked := AscensionProgress.highest_unlocked()
	if selected < 0:
		selected = unlocked
	_clear()
	_label("Ascension", 72, TITLE_COLOR, true)
	_label("Pick a difficulty. Each level includes all lower ones.", 32, UiStyle.INK_SOFT)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var grid_scroll := ScrollContainer.new()  # (any number of levels: the grid scrolls if it gets tall)
	grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	grid_scroll.custom_minimum_size = Vector2(0.0, minf(ceilf((config.max_level + 1) / 6.0), 3.0) * 120.0)
	grid_scroll.add_child(grid)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_root.add_child(grid_scroll)
	for level in config.max_level + 1:
		var button := Button.new()
		button.text = str(level) if level <= unlocked else "x"
		button.disabled = level > unlocked
		button.custom_minimum_size = Vector2(150.0, 110.0)
		button.add_theme_font_size_override("font_size", 52)
		if level == selected:  # the chosen level is the orange tile
			var box := UiStyle.outlined_box(UiStyle.ORANGE, 100)
			for state in ["normal", "hover", "pressed", "focus"]:
				button.add_theme_stylebox_override(state, box)
		elif level <= unlocked:
			button.theme_type_variation = &"SecondaryButton"
		button.pressed.connect(_show_ascension_select.bind(level))
		grid.add_child(button)
	_label("%s%s" % ["Ascension %d: " % selected if selected > 0 else "", config.level_name(selected)], 48, UiStyle.INK, true)
	_label(config.level_description(selected), 34, UiStyle.INK)
	if unlocked < config.max_level:
		_label("Win a run on Ascension %d to unlock Ascension %d." % [unlocked, unlocked + 1], 30, UiStyle.INK_SOFT)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_root.add_child(scroll)
	var summary := Label.new()
	summary.text = "Everything that applies:\n" + config.summary(selected)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.add_theme_font_size_override("font_size", 28)
	summary.add_theme_color_override("font_color", UiStyle.INK_SOFT)
	scroll.add_child(summary)
	_button("Start", INK, _start_new_run.bind(selected))
	_button("Back", SECONDARY, _show_main)


func _show_placeholder(heading: String, text: String) -> void:
	_clear()
	_title()
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_child(spacer)
	_label(heading, 64, UiStyle.INK, true)
	_label(text, 34, UiStyle.INK_SOFT)
	_label("(coming soon)", 34, UiStyle.INK_SOFT)
	_button("Back", SECONDARY, _show_main)


func _show_settings() -> void:
	_clear()
	_title()
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_child(spacer)
	_label("Settings", 64, UiStyle.INK, true)
	_slider("Music", AudioManager.music_volume, AudioManager.set_music_volume, func(): pass)
	_slider("Sound effects", AudioManager.sfx_volume, AudioManager.set_effects_volume, func(): AudioManager.play_clack(1200.0))
	var mute := CheckButton.new()
	mute.text = "Mute all sound"
	mute.button_pressed = AudioManager.muted
	mute.custom_minimum_size = Vector2(button_width, 90.0)
	mute.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mute.add_theme_font_size_override("font_size", 40)
	mute.toggled.connect(func(on: bool):
		if on != AudioManager.muted:
			AudioManager.toggle_mute())
	_root.add_child(mute)
	var night := CheckButton.new()  # Day / Night look (saved); the page is rebuilt so the new palette shows at once
	night.text = "Night mode"
	night.button_pressed = UiStyle.night
	night.custom_minimum_size = Vector2(button_width, 90.0)
	night.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	night.add_theme_font_size_override("font_size", 40)
	night.toggled.connect(func(on: bool): UiTheme.set_night(on); UiStyle.reopen_settings = true; get_tree().reload_current_scene())
	_root.add_child(night)
	_button("Credits", SECONDARY, _show_credits)
	_button("Back", SECONDARY, _show_main)


## Settings > Credits: the font license line (SIL OFL: the full text is in art/fonts/OFL.txt).
func _show_credits() -> void:
	_clear()
	_title()
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_child(spacer)
	_label("Credits", 64, UiStyle.INK, true)
	_label("Title font: Doto, Copyright 2024 The Doto Project Authors (github.com/oliverlalan/Doto), used under the SIL Open Font License 1.1 (openfontlicense.org).", 32, UiStyle.INK_SOFT)
	_label("Body font: Space Grotesk, Copyright 2020 The Space Grotesk Project Authors (github.com/floriankarsten/space-grotesk), used under the SIL Open Font License 1.1 (full text in art/fonts/SpaceGrotesk-OFL.txt).", 32, UiStyle.INK_SOFT)
	_label("Effect font: Noto Sans SC Black (a subset: the few Chinese characters in Tian Tian's effects), Copyright 2014-2021 Adobe, used under the SIL Open Font License 1.1 (full text in art/fonts/NotoSansSC-OFL.txt).", 32, UiStyle.INK_SOFT)
	_button("Back", SECONDARY, _show_settings)


# --- Actions -----------------------------------------------------------------------------

func _on_continue() -> void:
	var pending := RunManager.load_saved_run()
	if pending == -2:
		_show_placeholder("Save not found", "The saved run could not be loaded.")
		return
	if pending >= 0 and RunManager.enter_node(pending):
		NodeScenes.open_current_node(get_tree())  # quit inside a node: it starts again from the beginning
	else:
		get_tree().change_scene_to_file(NodeScenes.MAP_SCENE)


func _open_scene(path: String) -> void:
	get_tree().change_scene_to_file(path)


func _on_new_run() -> void:
	if RunManager.has_saved_run():
		_show_confirm_new_run()
	else:
		_show_ascension_select()


func _start_new_run(ascension_level := 0) -> void:
	RunSave.delete()
	RunManager.start_new_run(ascension_level)
	get_tree().change_scene_to_file(NodeScenes.MAP_SCENE)


# --- Little builders ---------------------------------------------------------------------

func _label(text: String, size: int, color: Color, title := false) -> Label:
	var label := Label.new()
	label.text = text
	if title:
		TitleStyle.label(label, size, 980.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not title:
		label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	_root.add_child(label)
	return label


func _button(text: String, color: Color, action: Callable) -> Button:
	var button: Button
	if text == "Back":
		button = IconTile.make_back(action)
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	else:
		button = UiStyle.pill(text, color == SECONDARY, action)
		button.custom_minimum_size = Vector2(button_width, button_height)
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		button.add_theme_font_size_override("font_size", 40)
	_root.add_child(button)
	return button


func _slider(text: String, value: float, on_change: Callable, preview: Callable) -> void:
	_label(text, 36, UiStyle.INK_SOFT)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = value
	slider.custom_minimum_size = Vector2(button_width, 60.0)
	slider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(on_change)
	slider.drag_ended.connect(func(_changed: bool): preview.call())
	_root.add_child(slider)
