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
## Label above each bar (Doto Black) and the gap between the pill and the bar.
@export var label_font_size := 44
@export var label_gap := 8.0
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
## Where the page builders (`_label`, `_button`, `_slider`...) add: `_root` itself, or the VBox inside a scroll (`_scroll_page`).
var _page: Control = _root
var _page_scroll: ScrollContainer
var _overlay := ColorRect.new()
var _bars := Control.new()
var _bar_art: Array[TextureRect] = []
var _bar_buttons: Array[Button] = []
var _label_pills: Array[PanelContainer] = []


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
	Tutorial.load_flags()
	if not Analytics.asked:
		_show_consent()  # first launch with run analytics: one-time notice
	elif not Tutorial.asked:
		_show_tutorial_offer()  # first launch: "Play the tutorial?"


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
		button.flat = true
		button.focus_mode = Control.FOCUS_NONE
		button.position = Vector2(BAR_LEFT, centre_y - bar_height * 0.5 - bar_touch_padding)
		button.size = Vector2(bar_width, bar_height + bar_touch_padding * 2.0)
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			button.add_theme_stylebox_override(state, StyleBoxEmpty.new())  # the bar art is the button's look
		# The label sits ABOVE its bar (readable against the art): a pill in the palette's own colors, centred over the bar.
		var holder := Control.new()  # its top edge is the pill's bottom edge
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.position = Vector2(BAR_LEFT, centre_y - bar_height * 0.5 - label_gap)
		holder.size = Vector2(bar_width, 0.0)
		var pill := PanelContainer.new()
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.anchor_left = 0.5
		pill.anchor_right = 0.5
		pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
		pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
		var box := UiStyle.outlined_box(UiStyle.CARD, 16, UiStyle.INK, 3)
		box.content_margin_left = 26.0
		box.content_margin_right = 26.0
		box.content_margin_top = 4.0
		box.content_margin_bottom = 8.0
		pill.add_theme_stylebox_override("panel", box)
		var word := Label.new()
		word.text = entries[i][0]
		word.mouse_filter = Control.MOUSE_FILTER_IGNORE
		TitleStyle.label(word, label_font_size)  # Doto Black
		word.add_theme_color_override("font_color", UiStyle.INK)
		pill.add_child(word)
		holder.add_child(pill)
		_bars.add_child(holder)
		_label_pills.append(pill)
		pill.minimum_size_changed.connect(_layout_bar.bind(i))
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
		_layout_bar.call_deferred(i)
	var how := UiStyle.pill("How to play", true, func() -> void: Tutorial.start(get_tree()))  # replays the tutorial any time
	how.size = Vector2(340.0, 84.0)
	how.position = Vector2(BAR_LEFT + bar_width * 0.5 - how.size.x * 0.5, BAR_CENTERS[5] + bar_height * 0.5 + 40.0)
	_bars.add_child(how)


## The tappable area covers the label pill, the bar and a little padding (the pill's height changes with the text size).
func _layout_bar(index: int) -> void:
	var pill := _label_pills[index]
	var button := _bar_buttons[index]
	var bar_top: float = BAR_CENTERS[index] - bar_height * 0.5
	var top := bar_top - label_gap - pill.get_combined_minimum_size().y - bar_touch_padding * 0.5
	button.position.y = top
	button.size.y = bar_top + bar_height + bar_touch_padding - top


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
	_label_pills[index].modulate = Color(shade, shade, shade, alpha)


## True while the six bars are the screen; the sub pages hide them and show the dark panel.
func _set_main(on: bool) -> void:
	_bars.visible = on
	_overlay.visible = not on


# --- Screens -----------------------------------------------------------------------------

func _clear() -> void:
	_set_main(false)
	_page = _root
	_page_scroll = null
	for child in _root.get_children():
		_root.remove_child(child)
		child.queue_free()


## Settings, Credits and the confirm page scroll when the text size makes them taller than the screen.
func _scroll_page() -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_root.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 22)
	scroll.add_child(column)
	_page = column
	_page_scroll = scroll


func _title() -> void:  # (the title is the art now: a small top gap keeps the sub pages where they were)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.size_flags_stretch_ratio = 0.8
	_page.add_child(spacer)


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
	_scroll_page()
	_title()
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(spacer)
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
	_page.add_child(spacer)
	_label(heading, 64, UiStyle.INK, true)
	_label(text, 34, UiStyle.INK_SOFT)
	_label("(coming soon)", 34, UiStyle.INK_SOFT)
	_button("Back", SECONDARY, _show_main)


func _show_settings(scroll_to := 0) -> void:
	_clear()
	_scroll_page()
	_title()
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(spacer)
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
	_page.add_child(mute)
	var night := CheckButton.new()  # Day / Night look (saved); the page is rebuilt so the new palette shows at once
	night.text = "Night mode"
	night.button_pressed = UiStyle.night
	night.custom_minimum_size = Vector2(button_width, 90.0)
	night.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	night.add_theme_font_size_override("font_size", 40)
	night.toggled.connect(func(on: bool): UiTheme.set_night(on); UiStyle.reopen_settings = true; get_tree().reload_current_scene())
	_page.add_child(night)
	var share := CheckButton.new()  # run analytics, on by default (see Analytics)
	share.text = "Share anonymous run data"
	share.button_pressed = Analytics.consent
	share.custom_minimum_size = Vector2(button_width, 90.0)
	share.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	share.add_theme_font_size_override("font_size", 40)
	share.toggled.connect(func(on: bool): Analytics.set_consent(on))
	_page.add_child(share)
	_label(CONSENT_TEXT, 28, UiStyle.INK_SOFT)
	var tips := CheckButton.new()  # the one-time tips in a real run
	tips.text = "Show tips"
	tips.button_pressed = Tutorial.tips_on
	tips.custom_minimum_size = Vector2(button_width, 90.0)
	tips.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tips.add_theme_font_size_override("font_size", 40)
	tips.toggled.connect(func(on: bool): Tutorial.set_tips(on))
	_page.add_child(tips)
	_button("Replay tutorial", SECONDARY, func() -> void: Tutorial.start(get_tree()))
	_label("Text size", 36, UiStyle.INK_SOFT)
	var sizes := GridContainer.new()  # 4 choices, two per row so the words never get squeezed
	sizes.columns = 2
	sizes.add_theme_constant_override("h_separation", 16)
	sizes.add_theme_constant_override("v_separation", 16)
	sizes.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for i in UiStyle.TEXT_SCALES.size():
		var choice := UiStyle.pill("%s (%d%%)" % [UiStyle.TEXT_SCALE_NAMES[i], roundi(UiStyle.TEXT_SCALES[i] * 100.0)], i != UiStyle.text_scale_index)
		choice.add_to_group("keep_case")
		choice.custom_minimum_size = Vector2(button_width * 0.5 - 8.0, 96.0)
		choice.pressed.connect(_set_text_size.bind(i))
		sizes.add_child(choice)
	_page.add_child(sizes)
	var preview := _label("The quick flick knocks Grunt off the table", 30, UiStyle.INK)  # live: scales with the setting
	preview.name = "TextSizePreview"
	_label("Developer", 36, UiStyle.INK_SOFT)
	var test_button := _button("Send test run", SECONDARY, func() -> void: pass)
	var test_result := _label("Posts a sample run summary to the analytics endpoint.", 28, UiStyle.INK_SOFT)
	test_button.pressed.connect(func() -> void:
		test_result.text = "Sending..."
		Analytics.test_finished.connect(_on_test_finished.bind(test_result), CONNECT_ONE_SHOT)
		Analytics.send_test_run())
	_button("Credits", SECONDARY, _show_credits)
	_button("Back", SECONDARY, _show_main)
	if scroll_to > 0:
		_scroll_settings.call_deferred(scroll_to)


const NOTICE_TEXT := "Anonymous run data is shared to help balance the game. You can turn this off in Settings."
const CONSENT_TEXT := "At the end of a run, sends your team, relics, choices and fight results. No name, no device info."


func _on_test_finished(ok: bool, message: String, label: Label) -> void:
	if is_instance_valid(label):
		label.text = ("OK: " if ok else "Not sent: ") + message


## First launch after the analytics update: a one-time notice (sharing is on by default; OK keeps it, Settings opens the toggle).
func _show_consent() -> void:
	_clear()
	_scroll_page()
	_title()
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(spacer)
	_label(NOTICE_TEXT, 40, UiStyle.INK, true)
	_button("OK", INK, func() -> void:
		Analytics.mark_noticed()
		if Tutorial.asked:
			_show_main()
		else:
			_show_tutorial_offer())
	_button("Settings", SECONDARY, func() -> void: Analytics.mark_noticed(); _show_settings())


## First launch: "Play the tutorial?" (Yes / Skip, and Skip without tips). Both answers are saved.
func _show_tutorial_offer() -> void:
	_clear()
	_scroll_page()
	_title()
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(spacer)
	_label("Play the tutorial?", 56, UiStyle.INK, true)
	_label("A short practice fight (2 minutes): flick, knock enemies off, bank shots. You can replay it any time from Settings.", 34, UiStyle.INK_SOFT)
	_button("Yes, play it", INK, func() -> void:
		Tutorial.answer_offer(false, true)
		Tutorial.start(get_tree()))
	_button("Skip", SECONDARY, func() -> void:
		Tutorial.answer_offer(true, true)
		_show_main())
	_button("Skip, no tips", SECONDARY, func() -> void:
		Tutorial.answer_offer(true, false)
		_show_main())


## Applies the chosen text size at once (theme, every tracked control) and rebuilds the page so its own layout re-measures.
func _set_text_size(index: int) -> void:
	if index == UiStyle.text_scale_index:
		return
	var at := _page_scroll.scroll_vertical if _page_scroll != null else 0
	UiTheme.set_text_scale(index)
	_show_settings.call_deferred(at)


func _scroll_settings(position: int) -> void:
	if _page_scroll != null:
		_page_scroll.scroll_vertical = position


## Settings > Credits: the font license line (SIL OFL: the full text is in art/fonts/OFL.txt).
func _show_credits() -> void:
	_clear()
	_scroll_page()
	_title()
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(spacer)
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
	_page.add_child(label)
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
	_page.add_child(button)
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
	_page.add_child(slider)
