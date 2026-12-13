extends CanvasLayer
## Bottom-of-screen UI: the turn label and the win/lose panel. main.gd drives it.

@export var your_turn_color := Color(1, 1, 1)
@export var enemy_turn_color := Color(1, 0.45, 0.4)

## A power slot button was pressed (slot index).
signal power_pressed(slot: int)
## The Skip button of a bonus flick was pressed.
signal bonus_skipped

var skip_button: Button
## The big hint for tap / hold abilities (a rounded backing over the table art), above the skip button and power bar.
var hint_panel: PanelContainer
var hint_label: Label
@export var hint_font_size := 66  # 1.5x the turn label (44)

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
	var backing := StyleBoxFlat.new()
	backing.bg_color = Color(0.04, 0.06, 0.12, 0.8)
	backing.set_corner_radius_all(30)
	backing.set_border_width_all(3)
	backing.border_color = Color(1, 1, 1, 0.3)
	backing.content_margin_left = 40.0
	backing.content_margin_right = 40.0
	backing.content_margin_top = 14.0
	backing.content_margin_bottom = 14.0
	hint_panel.add_theme_stylebox_override("panel", backing)
	hint_label = Label.new()  # (the default font, not the title font)
	hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_label.add_theme_font_size_override("font_size", hint_font_size)
	hint_label.add_theme_color_override("font_color", Color(1, 1, 1))
	hint_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	hint_label.add_theme_constant_override("outline_size", 8)
	hint_panel.add_child(hint_label)
	hint_panel.hide()
	add_child(hint_panel)


## Shows the tap / hold hint ("" hides it). Only changes when the text does.
func set_hint(text: String) -> void:
	if hint_label.text == text and hint_panel.visible == (text != ""):
		return
	hint_label.text = text
	hint_panel.visible = text != ""


## Shows or hides the Skip button (visible while a bonus flick is on offer).
func set_bonus_visible(visible_now: bool) -> void:
	skip_button.visible = visible_now


func is_over_skip(screen_pos: Vector2) -> bool:
	return skip_button.visible and skip_button.get_global_rect().has_point(screen_pos)


func show_your_turn(text := "Your turn") -> void:
	turn_label.text = text
	turn_label.add_theme_color_override("font_color", your_turn_color)


func show_enemy_turn(text := "Enemy turn") -> void:
	turn_label.text = text
	turn_label.add_theme_color_override("font_color", enemy_turn_color)


## Shows the arena's name big in the middle of the lower half, then fades it out.
func show_arena_name(text: String) -> void:
	show_banner([text])


## Shows each line in turn, big in the middle of the lower half, fading in and out. The first line
## can have its own color (an encounter's name is gold).
func show_banner(lines: Array[String], first_color := Color.WHITE) -> void:
	if _banner_tween != null:
		_banner_tween.kill()
	arena_label.modulate = Color(1, 1, 1, 0)
	arena_label.show()
	_banner_tween = create_tween()
	for i in lines.size():
		var line := lines[i]
		var color := first_color if i == 0 else Color.WHITE
		_banner_tween.tween_callback(func():
			arena_label.text = line
			TitleStyle.label(arena_label, 76, 960.0)  # Doto, shrunk to fit; long hint lines fall back to the normal font
			arena_label.add_theme_color_override("font_color", color))
		_banner_tween.tween_property(arena_label, "modulate:a", 1.0, 0.3)
		_banner_tween.tween_interval(1.2)
		_banner_tween.tween_property(arena_label, "modulate:a", 0.0, 0.4)
	_banner_tween.tween_callback(arena_label.hide)


var _enemy_relic_label: Label

## A small red line under the top bar naming the relics the enemy side carries (empty hides it).
func show_enemy_relics(text: String, top_offset: float) -> void:
	if _enemy_relic_label == null:
		_enemy_relic_label = Label.new()
		_enemy_relic_label.add_theme_font_size_override("font_size", 34)
		_enemy_relic_label.add_theme_color_override("font_color", Color(1, 0.55, 0.5))
		_enemy_relic_label.add_theme_color_override("font_outline_color", Color.BLACK)
		_enemy_relic_label.add_theme_constant_override("outline_size", 8)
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
		button.text = "Empty" if power == null else power.display_name
		var color := Color(0.18, 0.19, 0.24) if power == null else power.color.darkened(0.45)
		var border := Color(1.0, 0.9, 0.3) if i == active_slot else color.lightened(0.25)
		for style_name in ["normal", "hover", "pressed", "focus", "disabled"]:
			button.add_theme_stylebox_override(style_name, _power_box(color, border, i == active_slot))
		button.add_theme_color_override("font_disabled_color", Color(0.45, 0.47, 0.53))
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
	for control in [turn_label, progress_label, power_bar, hint_panel]:
		control.offset_top -= inset
		control.offset_bottom -= inset


func _power_box(background: Color, border: Color, thick: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = background
	box.set_corner_radius_all(14)
	box.set_border_width_all(6 if thick else 3)
	box.border_color = border
	box.content_margin_left = 8.0
	box.content_margin_right = 8.0
	return box
