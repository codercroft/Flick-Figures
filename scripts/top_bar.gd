class_name TopBar
extends CanvasLayer
## The status bar at the top of every screen: a Map button (view-only map overlay), an Inventory button
## (full-screen roster, equipment, powers and relics), which act and map row you are on, the Ascension level
## and your money. It sits below the camera cutout (SafeArea). Add one to a scene with `add_child(TopBar.new())`.

const BAR_HEIGHT := 104.0
const BACKGROUND := Color(0.08, 0.09, 0.12, 0.97)
## The relic row under the bar (only while the run holds relics): its height and the size of each round icon.
const RELIC_ROW_HEIGHT := 64.0
const RELIC_ICON := 48.0

var _panel := PanelContainer.new()
var _act_label := Label.new()
var _money_label := Label.new()
var _sound_button := Button.new()  # sound on / off, saved between sessions (AudioManager)
var _relic_panel := PanelContainer.new()  # the scrolling row of relic icons below the bar
var _relic_scroll := ScrollContainer.new()
var _relic_box := HBoxContainer.new()
var _relic_info := PanelContainer.new()  # the tapped relic's description
var _relic_info_label := Label.new()
var _relic_shown: Array = []  # the relics the row currently shows
var _info_relic: RelicData


func _ready() -> void:
	layer = 20
	var insets := SafeArea.insets()
	_panel.anchor_right = 1.0
	_panel.offset_bottom = insets.top + BAR_HEIGHT
	var box := StyleBoxFlat.new()
	box.bg_color = BACKGROUND
	box.border_width_bottom = 3
	box.border_color = Color(0.25, 0.27, 0.34)
	box.content_margin_left = 20.0 + insets.left
	box.content_margin_right = 20.0 + insets.right
	box.content_margin_top = insets.top + 8.0
	box.content_margin_bottom = 8.0
	_panel.add_theme_stylebox_override("panel", box)
	add_child(_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	_panel.add_child(row)

	if not SandboxSetup.active:  # (the sandbox has no run: no map, no inventory)
		var map_button := Button.new()
		map_button.text = "Map"
		map_button.custom_minimum_size = Vector2(130.0, 72.0)
		map_button.add_theme_font_size_override("font_size", 32)
		map_button.pressed.connect(RunInfo.open_map)
		row.add_child(map_button)

		var inventory := Button.new()
		inventory.text = "Inventory"
		inventory.custom_minimum_size = Vector2(190.0, 72.0)
		inventory.add_theme_font_size_override("font_size", 32)
		inventory.pressed.connect(RunInfo.open_inventory)
		row.add_child(inventory)

	_sound_button.custom_minimum_size = Vector2(72.0, 72.0)
	_sound_button.add_theme_font_size_override("font_size", 22)
	_sound_button.add_to_group("no_ui_sound")  # (it plays its own tap when it turns sound on)
	_sound_button.pressed.connect(AudioManager.toggle_mute)
	row.add_child(_sound_button)

	_act_label.add_theme_font_size_override("font_size", 28)
	_act_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_act_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_act_label.add_theme_color_override("font_color", Color(0.85, 0.88, 0.95))
	_act_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_act_label)

	_money_label.add_theme_font_size_override("font_size", 40)
	_money_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.25))
	_money_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_money_label)
	_build_relic_row(insets)
	refresh()


## The relic row: small round icons (same look as the Inventory's Relics tab) in a sideways-scrolling strip.
## Tap one for its description (tap it again, or anywhere else on the row, to hide it).
func _build_relic_row(insets: Dictionary) -> void:
	_relic_panel.anchor_right = 1.0
	_relic_panel.offset_top = insets.top + BAR_HEIGHT
	_relic_panel.offset_bottom = insets.top + BAR_HEIGHT + RELIC_ROW_HEIGHT
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.07, 0.1, 0.92)
	box.content_margin_left = 16.0 + insets.left
	box.content_margin_right = 16.0 + insets.right
	box.content_margin_top = 6.0
	box.content_margin_bottom = 6.0
	_relic_panel.add_theme_stylebox_override("panel", box)
	_relic_panel.visible = false
	add_child(_relic_panel)
	_relic_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_relic_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_relic_panel.add_child(_relic_scroll)
	_relic_box.add_theme_constant_override("separation", 10)
	_relic_scroll.add_child(_relic_box)
	_relic_info.anchor_right = 1.0
	_relic_info.offset_top = insets.top + BAR_HEIGHT + RELIC_ROW_HEIGHT
	_relic_info.offset_bottom = _relic_info.offset_top + 96.0
	var info_box := StyleBoxFlat.new()
	info_box.bg_color = Color(0.1, 0.11, 0.16, 0.97)
	info_box.set_content_margin_all(12.0)
	_relic_info.add_theme_stylebox_override("panel", info_box)
	_relic_info_label.add_theme_font_size_override("font_size", 26)
	_relic_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_relic_info.add_child(_relic_info_label)
	_relic_info.visible = false
	add_child(_relic_info)


func _rebuild_relics() -> void:
	_relic_shown = RunManager.relics.duplicate()
	for child in _relic_box.get_children():
		child.queue_free()
	for relic in _relic_shown:
		var button := Button.new()
		button.text = relic.label
		button.custom_minimum_size = Vector2(RELIC_ICON, RELIC_ICON)
		button.add_theme_font_size_override("font_size", 22)
		for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(color_name, Color(0.1, 0.1, 0.12))
		for state in ["normal", "hover", "pressed", "focus"]:
			var style := StyleBoxFlat.new()
			style.bg_color = relic.color
			style.set_corner_radius_all(int(RELIC_ICON / 2.0))
			style.set_border_width_all(4)
			style.border_color = relic.rarity_color()
			button.add_theme_stylebox_override(state, style)
		button.pressed.connect(_on_relic_pressed.bind(relic))
		_relic_box.add_child(button)
	if _info_relic != null and not _relic_shown.has(_info_relic):
		_relic_info.visible = false


func _on_relic_pressed(relic: RelicData) -> void:
	if _relic_info.visible and _info_relic == relic:
		_relic_info.visible = false
		return
	_info_relic = relic
	_relic_info_label.text = "%s (%s): %s" % [relic.display_name, relic.rarity_name(), relic.description]
	_relic_info.visible = true


func _has_relic_row() -> bool:
	return not SandboxSetup.active and not RunManager.relics.is_empty()


func _process(_delta: float) -> void:
	refresh()


## Updates the texts (cheap: called every frame).
func refresh() -> void:
	if not SandboxSetup.active and (RunManager.relics.size() != _relic_shown.size()):
		_rebuild_relics()
	_relic_panel.visible = _has_relic_row()
	if not _relic_panel.visible:
		_relic_info.visible = false
	_act_label.text = _where_text()
	_money_label.text = "" if SandboxSetup.active else "$%d" % RunManager.money
	_sound_button.text = "OFF" if AudioManager.muted else "SND"
	_sound_button.modulate = Color(1.0, 0.55, 0.55) if AudioManager.muted else Color.WHITE


## "Act 2/3  Row 4  A5": the act, the map row you are on (the node being played, else the last one you finished)
## and the Ascension level.
func _where_text() -> String:
	if SandboxSetup.active:
		return "SANDBOX  Act %d  A%d" % [SandboxSetup.act + 1, SandboxSetup.ascension]
	var text := "Act %d/%d" % [RunManager.act + 1, RunManager.config.acts]
	var shown: MapNode = RunManager.node
	if shown == null and RunManager.current_node >= 0 and RunManager.map != null:
		shown = RunManager.map.nodes[RunManager.current_node]
	if shown != null:
		text += "  Boss" if shown.type == MapNode.Type.BOSS else "  Row %d" % (shown.column + 1)
	if RunManager.ascension > 0:
		text += "  A%d" % RunManager.ascension
	return text


## How tall the bar is on this device (including the cutout), in game units.
static func height() -> float:
	var extra := RELIC_ROW_HEIGHT if (not SandboxSetup.active and not RunManager.relics.is_empty()) else 0.0
	return SafeArea.insets().top + BAR_HEIGHT + extra


## True if a screen position is over the bar (so combat doesn't treat it as aiming).
func is_over(screen_pos: Vector2) -> bool:
	return _panel.get_global_rect().has_point(screen_pos) \
			or (_relic_panel.visible and _relic_panel.get_global_rect().has_point(screen_pos)) \
			or (_relic_info.visible and _relic_info.get_global_rect().has_point(screen_pos))
