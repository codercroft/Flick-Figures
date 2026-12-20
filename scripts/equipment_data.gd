class_name EquipmentData
extends Resource
## One equipment item: attached to a single figure for the run. Simple stat changes are plain
## numbers here; anything fancier is an `effect` (any FigureAbility subclass, see
## scripts/equipment/). Make a new item by duplicating a .tres in resources/equipment/ and
## adding it to RunConfig.equipment_pool.

@export var display_name := "Item"
## Name of the icon strip in res://art/equipment/ (`<icon_name>_icon_sheet.png`, 3 frames of 256x256). It is the item's file
## name; drop a new strip in with the matching name and `EquipmentIcon` finds it. No art = a plain letter tile.
@export var icon_name := ""
## One or two characters on the fallback tile (items without art). shown on an equipped figure.
@export var label := "?"
@export_multiline var description := ""
@export var color := Color(0.8, 0.8, 0.85)
## 0 Common, 1 Uncommon, 2 Rare (same colors and names as relics and figures).
@export_enum("Common", "Uncommon", "Rare") var rarity := 0
## Economy items pay money; they are never handed to enemies (enemies carry no equipment).
@export var economy := false
## True for items that only make sense on the player's figures (Coin Purse pays the player, Lucky
## Charm bends ENEMY aim, Jet Pack's half-power flick isn't modelled by the AI). Enemies never get them.
@export var player_only := false

@export_group("Stat changes")
## The figure's mass is multiplied by this.
@export var mass_multiplier := 1.0
## Added to the figure's bounce (Godot caps the total at 1).
@export var bounce_bonus := 0.0
## The figure's damping is multiplied by this (below 1 = slides farther).
@export var damping_multiplier := 1.0
## Extra money at the end of a won combat if the figure is still on the table.
@export var income_bonus := 0

@export_group("Effect")
## Optional special behavior using the ability hooks.
@export var effect: FigureAbility

@export_group("Who it suits (enemy gear rules)")
## Only useful on figures whose ability has numbers it can scale (explosion radius, pull, bounce...).
@export var needs_ability_numbers := false
## Figures with one of these abilities never get this (it would do nothing: Wings on a Ghost).
@export var incompatible_abilities: Array[Script] = []
## Enemies favor figures that match these roles ("heavy", "light", "power", "bouncy", "explosive", "slider"):
## the weight is added to 1 for each role the figure has. See GearRules.
@export var role_weights := {}


const RARITY_NAMES := ["Common", "Uncommon", "Rare"]
const RARITY_COLORS := [Color(0.75, 0.78, 0.82), Color(0.4, 0.85, 0.45), Color(0.95, 0.75, 0.2)]


func rarity_name() -> String:
	return RARITY_NAMES[clampi(rarity, 0, 2)]


func rarity_color() -> Color:
	return RARITY_COLORS[clampi(rarity, 0, 2)]


## Two items worn at once (Two Handed) as one: stats multiply or add, both effects run, the label joins the two.
static func merged(a: EquipmentData, b: EquipmentData) -> EquipmentData:
	var both := EquipmentData.new()
	both.display_name = "%s + %s" % [a.display_name, b.display_name]
	both.label = a.label.left(1) + b.label.left(1)
	both.icon_name = a.icon_name
	both.description = a.description + "\n" + b.description
	both.color = a.color
	both.rarity = maxi(a.rarity, b.rarity)
	both.economy = a.economy or b.economy
	both.player_only = a.player_only or b.player_only
	both.mass_multiplier = a.mass_multiplier * b.mass_multiplier
	both.bounce_bonus = a.bounce_bonus + b.bounce_bonus
	both.damping_multiplier = a.damping_multiplier * b.damping_multiplier
	both.income_bonus = a.income_bonus + b.income_bonus
	if a.effect != null and b.effect != null:
		both.effect = CombinedAbility.new(a.effect, b.effect)
	else:
		both.effect = a.effect if a.effect != null else b.effect
	return both


## A private copy for a spawned piece (Heirloom, Lil Warrior): its own effect state, no income. Works for merged items too
## (Two Handed): a CombinedAbility keeps its halves in plain variables, so `duplicate(true)` would drop them.
func copy_for_piece() -> EquipmentData:
	var item := duplicate(false) as EquipmentData
	item.effect = _copy_effect(effect)
	item.income_bonus = 0
	return item


static func _copy_effect(e: FigureAbility) -> FigureAbility:
	if e == null:
		return null
	if e is CombinedAbility:
		return CombinedAbility.new(_copy_effect(e.first), _copy_effect(e.second))
	return e.duplicate() as FigureAbility
