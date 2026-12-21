extends CanvasLayer
## The overlay host (autoload "RunInfo"). Two overlays, both opened from the top bar:
##  - the MAP: this act's map as a view-only overlay showing where you are (Close returns to where you were);
##  - the INVENTORY: a full screen (InventoryScreen) with the roster, equipment, powers and relics;
##  - the COMPENDIUM: the main menu's Compendium as an overlay (Back closes it).
## Opening either changes nothing by itself (the Inventory edits the deck only through its own controls, outside
## combat). Combat input is ignored while one is open (`is_open`, see main.gd).

## Emitted when a power is discarded in the Inventory (a running combat refreshes its power bar).
signal powers_changed

## True while an overlay is showing (main.gd ignores touches then).
var is_open := false

var _map_root := Control.new()
var _map_panel := PanelContainer.new()
var _map_mini := MapMini.new()
var _map_detail := Label.new()
var _inventory := InventoryScreen.new()
var _boss_root: Control  # the Boss Info panel (built fresh each time)
var _compendium: Control  # the open Compendium overlay (built fresh each time it is opened)


func _ready() -> void:
	layer = 100
	_build_map_overlay()
	_inventory.visible = false
	_inventory.closed.connect(close_overlay)
	_inventory.main_menu_requested.connect(_go_to_main_menu)
	_inventory.powers_changed.connect(powers_changed.emit)
	add_child(_inventory)


## Opens the view-only map overlay.
func open_map() -> void:
	_map_root.visible = true
	_inventory.visible = false
	is_open = true
	_map_detail.text = "Tap a stop to see what it is.\nGreen = done, glowing = you can go there next, white ring = where you are."


## Opens the full-screen Inventory on a tab (0 Equipment, 1 Powers, 2 Relics); `selected` may be a relic to show.
func open_inventory(tab := 0, selected = null) -> void:
	_map_root.visible = false
	_inventory.visible = true
	is_open = true
	_inventory.open(tab, selected)


## Opens the Compendium (the same screen as the main menu's) on top of whatever is showing; Back closes it.
func open_compendium() -> void:
	close_overlay()
	_compendium = load("res://scenes/compendium.tscn").instantiate()
	_compendium.overlay = true
	add_child(_compendium)
	is_open = true


## The BOSS INFO panel: this act's boss (both bosses in the Double Boss act), rules and tip. `on_fight` (optional) adds a
## "Fight" button, used when the boss is the next stop on the map.
func open_boss_info(on_fight := Callable()) -> void:
	_close_boss_info()
	_boss_root = Control.new()
	_boss_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(UiStyle.INK, 0.6)
	_boss_root.add_child(dim)
	var insets := SafeArea.insets()
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 28.0 + insets.left
	panel.offset_right = -(28.0 + insets.right)
	panel.offset_top = 70.0 + insets.top
	panel.offset_bottom = -(70.0 + insets.bottom)
	var box := UiStyle.outlined_box(UiStyle.PAPER, 12)
	box.set_content_margin_all(18.0)
	panel.add_theme_stylebox_override("panel", box)
	_boss_root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	var heading := Label.new()
	heading.text = "Boss info"
	TitleStyle.label(heading, 44)
	column.add_child(heading)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 30)
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(stack)
	var bosses: Array[BossData] = [RunManager.boss]
	var second := RunManager.second_boss()
	if second != null:
		bosses.append(second)
	var views: Array[Control] = []
	for boss in bosses:
		if boss != null:
			views.append(BossInfoView.make(boss))
	if views.size() > 1:
		# Double Boss: a tab per boss, so only one demo plays at a time.
		var tabs := HBoxContainer.new()
		tabs.add_theme_constant_override("separation", 12)
		stack.add_child(tabs)
		for i in views.size():
			var pill := UiStyle.pill(bosses[i].display_name, i != 0, func() -> void:
				for j in views.size():
					views[j].visible = j == i)
			pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tabs.add_child(pill)
		for i in views.size():
			views[i].visible = i == 0
	for view in views:
		stack.add_child(view)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 16)
	column.add_child(bottom)
	bottom.add_child(IconTile.make_back(_close_boss_info))
	if on_fight.is_valid():
		var fight := UiStyle.pill("Fight the boss", false, func() -> void:
			_close_boss_info()
			close_overlay()
			on_fight.call())
		fight.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bottom.add_child(fight)
	add_child(_boss_root)
	is_open = true


func _close_boss_info() -> void:
	if is_instance_valid(_boss_root):
		_boss_root.queue_free()
		is_open = _map_root.visible or _inventory.visible or is_instance_valid(_compendium)
	_boss_root = null


func close_overlay() -> void:
	if is_instance_valid(_boss_root):
		_boss_root.queue_free()
	_boss_root = null
	if is_instance_valid(_compendium):
		_compendium.queue_free()
	_compendium = null
	_map_root.visible = false
	_inventory.visible = false
	is_open = false


## Saves and goes to the main menu. On the map the run is saved as it is now; inside a combat, shop or event the
## last save stays (it remembers that node, so Continue restarts it from the start).
func _go_to_main_menu() -> void:
	RunManager.autosave()
	close_overlay()
	get_tree().change_scene_to_file(NodeScenes.MENU_SCENE)


# --- The map overlay -------------------------------------------------------------------

func _build_map_overlay() -> void:
	add_child(_map_root)
	_map_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_root.visible = false
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(UiStyle.INK, 0.6)
	dim.gui_input.connect(_on_dim_input)
	_map_root.add_child(dim)
	var insets := SafeArea.insets()
	_map_panel.anchor_right = 1.0
	_map_panel.anchor_bottom = 1.0
	_map_panel.offset_left = 28.0 + insets.left
	_map_panel.offset_right = -(28.0 + insets.right)
	_map_panel.offset_top = 70.0 + insets.top
	_map_panel.offset_bottom = -(70.0 + insets.bottom)
	var box := UiStyle.outlined_box(UiStyle.PAPER, 12)
	box.set_content_margin_all(18.0)
	_map_panel.add_theme_stylebox_override("panel", box)
	_map_root.add_child(_map_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_map_panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var heading := Label.new()
	heading.text = "Map"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TitleStyle.label(heading, 44)
	header.add_child(heading)
	var close := IconTile.make(UiIcons.Glyph.CLOSE, IconTile.Kind.BLACK, 84.0, close_overlay)
	header.add_child(close)
	_map_mini.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_mini.custom_minimum_size = Vector2(0.0, 500.0)
	_map_mini.node_picked.connect(_on_map_node_picked)
	column.add_child(_map_mini)
	var holder := PanelContainer.new()
	holder.custom_minimum_size = Vector2(0.0, 220.0)
	var detail_box := UiStyle.card_box()
	detail_box.set_content_margin_all(14.0)
	holder.add_theme_stylebox_override("panel", detail_box)
	_map_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_map_detail.add_theme_font_size_override("font_size", 30)
	holder.add_child(_map_detail)
	column.add_child(holder)


func _on_dim_input(event: InputEvent) -> void:
	# A tap outside the panel closes it.
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not _map_panel.get_global_rect().has_point(event.position):
			close_overlay()


func _on_map_node_picked(node: MapNode) -> void:
	var text: String = MapIcons.DESCRIPTIONS[node.type]
	if node.type == MapNode.Type.BOSS:
		open_boss_info()  # the boss preview opens the same Boss Info panel
		text = "Boss: %s. Tap it again for its rules." % RunManager.boss.display_name
	var state := "You are here." if node.id == RunManager.current_node else ("Done." if node.visited else ("You can go here next." if RunManager.reachable_nodes().has(node.id) else "Not reachable yet."))
	_map_detail.text = "%s\n%s" % [text, state]
