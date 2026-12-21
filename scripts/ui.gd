extends CanvasLayer
## Bottom-of-screen UI: the turn label and the win/lose panel. main.gd drives it.

## The turn pill: your turn is a black pill, the enemy's is orange.
@export var your_turn_color: Color = UiStyle.INK
@export var enemy_turn_color: Color = UiStyle.ORANGE

## A power slot button was pressed (slot index).
signal power_pressed(slot: int)
## The Skip button of a bonus flick was pressed.
signal bonus_skipped

var skip_button: Button
## The big hint for tap / hold abilities (a rounded backing over the table art), above the skip button and power bar.
var hint_panel: PanelContainer
var hint_label: Label
@export var hint_font_size := 46

@onready var power_bar: HBoxContainer = $PowerBar
@onready var turn_label: Label = $TurnLabel
@onready var progress_label: Label = $ProgressLabel
@onready var debug_label: Label = $DebugLabel
@onready var arena_label: Label = $ArenaLabel
@onready var result_panel: Control = $ResultPanel
@onready var result_label: Label = $ResultPanel/ResultLabel


func _ready() -> void:
	skip_button = Button.new()
	skip_button.text = "Skip bonus flick"
	skip_button.theme_type_variation = &"SecondaryButton"
	skip_button.add_theme_font_size_override("font_size", 30)
	skip_button.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	skip_button.offset_left = 200.0
	skip_button.offset_right = -200.0
	skip_button.offset_top = -300.0
	skip_button.offset_bottom = -230.0
	skip_button.hide()
	skip_button.pressed.connect(bonus_skipped.emit)
	add_child(skip_button)
	hint_panel = PanelContainer.new()
	hint_panel.anchor_left = 0.5
	hint_panel.anchor_right = 0.5
	hint_panel.anchor_top = 1.0
	hint_panel.anchor_bottom = 1.0
	hint_panel.offset_top = -330.0
	hint_panel.offset_bottom = -330.0
	hint_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The hint bar: a full-width black pill with an orange icon tile on the left and the instruction in bold white capitals.
	hint_panel.anchor_left = 0.0
	hint_panel.anchor_right = 1.0
	hint_panel.offset_left = 30.0
	hint_panel.offset_right = -30.0
	var backing := StyleBoxFlat.new()
	backing.bg_color = UiStyle.INK if not UiStyle.night else Color.BLACK  # night: black pill with a light outline
	if UiStyle.night:
		backing.border_color = UiStyle.INK
		backing.set_border_width_all(4)
	backing.set_corner_radius_all(100)
	backing.content_margin_left = 12.0
	backing.content_margin_right = 36.0
	backing.content_margin_top = 12.0
	backing.content_margin_bottom = 12.0
	hint_panel.add_theme_stylebox_override("panel", backing)
	var hint_row := HBoxContainer.new()
	hint_row.add_theme_constant_override("separation", 22)
	hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_panel.add_child(hint_row)
	var hint_icon := IconTile.make(UiIcons.Glyph.TARGET, IconTile.Kind.ORANGE, 84.0)
	hint_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_row.add_child(hint_icon)
	hint_label = Label.new()  # (the default font, not the title font)
	hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.add_theme_font_size_override("font_size", hint_font_size)
	hint_label.add_theme_color_override("font_color", UiStyle.ON_INK if not UiStyle.night else UiStyle.INK)
	hint_row.add_child(hint_label)
	# The turn label becomes a pill that hugs its text; the small labels sit on the table art with a paper halo.
	turn_label.anchor_left = 0.5
	turn_label.anchor_right = 0.5
	turn_label.offset_left = 0.0
	turn_label.offset_right = 0.0
	turn_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	turn_label.add_theme_font_override("font", UiStyle.body_font(3.0))
	turn_label.add_theme_font_size_override("font_size", 38)
	UiStyle.on_art(progress_label, 28)
	UiStyle.on_art(debug_label, 30)
	UiStyle.on_art(arena_label)
	result_panel.color = Color(UiStyle.PAPER, 0.88)
	hint_panel.hide()
	add_child(hint_panel)


## Shows the tap / hold hint ("" hides it). Only changes when the text does.
func set_hint(text: String) -> void:
	if hint_label.text == text and hint_panel.visible == (text != ""):
		return
	hint_label.text = text.to_upper()
	hint_panel.visible = text != ""


## Shows or hides the Skip button (visible while a bonus flick is on offer).
func set_bonus_visible(visible_now: bool) -> void:
	skip_button.visible = visible_now


func is_over_skip(screen_pos: Vector2) -> bool:
	return skip_button.visible and skip_button.get_global_rect().has_point(screen_pos)


func show_your_turn(text := "Your turn") -> void:
	_turn_pill(text, your_turn_color, UiStyle.ON_INK)


func show_enemy_turn(text := "Enemy turn") -> void:
	_turn_pill(text, enemy_turn_color, UiStyle.ON_ORANGE)


func _turn_pill(text: String, fill: Color, ink: Color) -> void:
	turn_label.text = text.to_upper()
	turn_label.add_theme_color_override("font_color", ink)
	turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var box := UiStyle.outlined_box(fill, 100)
	box.content_margin_left = 44.0
	box.content_margin_right = 44.0
	box.content_margin_top = 4.0
	box.content_margin_bottom = 4.0
	turn_label.add_theme_stylebox_override("normal", box)


## Shows the arena's name big in the middle of the lower half, then fades it out.
func show_arena_name(text: String) -> void:
	show_banner([text])


## Shows each line in turn, big in the middle of the lower half, fading in and out. The first line
## can have its own color (an encounter's name is gold).
func show_banner(lines: Array[String], _first_color := UiStyle.INK) -> void:
	if _banner_tween != null:
		_banner_tween.kill()
	arena_label.modulate = Color(1, 1, 1, 0)
	arena_label.show()
	_banner_tween = create_tween()
	for i in lines.size():
		var line := lines[i]
		_banner_tween.tween_callback(func():
			arena_label.text = line
			TitleStyle.label(arena_label, 76, 960.0)  # Doto, shrunk to fit; long hint lines fall back to the normal font
			arena_label.add_theme_color_override("font_color", UiStyle.INK if i > 0 else UiStyle.INK))
		_banner_tween.tween_property(arena_label, "modulate:a", 1.0, 0.3)
		_banner_tween.tween_interval(1.2)
		_banner_tween.tween_property(arena_label, "modulate:a", 0.0, 0.4)
	_banner_tween.tween_callback(arena_label.hide)


var _enemy_relic_label: Label

## A small red line under the top bar naming the relics the enemy side carries (empty hides it).
func show_enemy_relics(text: String, top_offset: float) -> void:
	if _enemy_relic_label == null:
		_enemy_relic_label = Label.new()
		UiStyle.on_art(_enemy_relic_label, 34)
		_enemy_relic_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_enemy_relic_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_enemy_relic_label)
		_enemy_relic_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_enemy_relic_label.offset_top = top_offset
	_enemy_relic_label.offset_bottom = top_offset + 50.0
	_enemy_relic_label.text = text
	_enemy_relic_label.visible = text != ""


## Small orange readout (empty text hides it). Used to show what the turn is waiting for.
func show_debug(text: String) -> void:
	debug_label.text = text
	debug_label.visible = text != ""


func show_progress(text: String) -> void:
	progress_label.text = text


func show_result(text: String) -> void:
	power_bar.hide()
	turn_label.hide()
	progress_label.hide()
	# The first line ("Run complete!", "Run over") is the big Doto title; the rest is body text in the normal font.
	_ensure_result_title()
	var lines := text.split("\n", true, 1)
	_result_title.text = lines[0]
	TitleStyle.label(_result_title, 76, 960.0)
	result_label.text = lines[1] if lines.size() > 1 else ""
	result_label.add_theme_font_size_override("font_size", 40)
	result_label.add_theme_color_override("font_color", UiStyle.INK)
	_result_title.add_theme_color_override("font_color", UiStyle.INK)
	result_panel.show()


var _result_title: Label


## Puts a title label and the (body) result label into one centred column, once.
func _ensure_result_title() -> void:
	if _result_title != null:
		return
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_panel.add_child(column)
	_result_title = Label.new()
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_result_title)
	result_label.reparent(column)
	result_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL


# --- Power bar (bottom of the screen) ---------------------------------------

var _power_buttons: Array[Button] = []
var _banner_tween: Tween


## Shows the player's power slots. `active_slot` is highlighted (the power waiting for a target).
func set_powers(powers: Array, active_slot := -1) -> void:
	for button in _power_buttons:
		button.queue_free()
	_power_buttons.clear()
	for i in powers.size():
		var power: PowerData = powers[i]
		var button := Button.new()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_font_size_override("font_size", 28)
		button.disabled = power == null
		button.text = "EMPTY" if power == null else power.display_name
		button.theme_type_variation = &"SecondaryButton"
		button.add_to_group("keep_case")
		var active := i == active_slot
		var box := UiStyle.outlined_box(UiStyle.ORANGE if active else UiStyle.CARD, 100)
		box.content_margin_left = 8.0
		box.content_margin_right = 8.0
		box.content_margin_top = 4.0
		box.content_margin_bottom = 4.0
		for style_name in ["normal", "hover", "pressed", "focus"]:
			button.add_theme_stylebox_override(style_name, box)
		for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(color_name, UiStyle.ON_ORANGE if active else UiStyle.INK)
		button.pressed.connect(power_pressed.emit.bind(i))
		power_bar.add_child(button)
		_power_buttons.append(button)


## Powers can only be used on the player's turn: grey the bar out otherwise.
func set_powers_enabled(enabled: bool) -> void:
	power_bar.modulate.a = 1.0 if enabled else 0.45
	for button in _power_buttons:
		button.mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE


## True if a screen position is over the power bar (so main.gd doesn't treat it as aiming).
func is_over_power_bar(screen_pos: Vector2) -> bool:
	return power_bar.visible and power_bar.get_global_rect().has_point(screen_pos)


## Lifts the bottom controls above the gesture bar / rounded corners (SafeArea).
func apply_bottom_inset(inset: float) -> void:
	_bottom_inset = inset
	layout_bottom()


var _bottom_inset := 0.0


## Stacks the bottom controls upward from the screen edge (power bar, progress line, turn pill, hint bar, skip button).
## Their heights follow the Text size setting, so nothing overlaps at Largest.
func layout_bottom() -> void:
	var grow := UiStyle.text_scale - 1.0
	var power_h := 110.0 + grow * 120.0
	var progress_h := UiStyle.ts(28) + 7.0
	var turn_h := UiStyle.ts(38) + 12.0
	var y := -15.0 - _bottom_inset
	power_bar.offset_bottom = y
	power_bar.offset_top = y - power_h
	y = power_bar.offset_top - 7.0
	progress_label.offset_bottom = y
	progress_label.offset_top = y - progress_h
	y = progress_label.offset_top
	turn_label.offset_bottom = y
	turn_label.offset_top = y - turn_h
	hint_panel.offset_top = turn_label.offset_top - 113.0
	hint_panel.offset_bottom = hint_panel.offset_top
	skip_button.offset_bottom = turn_label.offset_top - 13.0
	skip_button.offset_top = skip_button.offset_bottom - (40.0 + UiStyle.ts(30))


## Height of everything stacked at the bottom (the board is fitted above it).
func bottom_height() -> float:
	return -turn_label.offset_top
