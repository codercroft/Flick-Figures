class_name EncounterData
extends Resource
## A named fight: its enemy figures (each with optional stat boosts), how many flicks the enemy side
## takes per turn, and which acts it can appear in. Elite nodes pick from RunConfig.elite_encounters.
## The act's difficulty multipliers still apply on top. Make a new one by duplicating a .tres in
## resources/encounters/ and listing it in the pool.

@export var display_name := "Encounter"
@export var enemies: Array[EncounterEnemy] = []
## One or two sentences for the Compendium's Elites page (empty = the enemy list is shown instead).
@export_multiline var description := ""
## The figure drawn for this encounter in the Compendium (empty = the first enemy's figure).
@export var display_figure: FigureData
@export var enemy_flicks_per_turn := 1
## Optional own music: the fight's music context becomes "elite:<music_id>" and a `MusicRule` with that context picks the track (Nunchucks: "nunchucks").
@export var music_id := ""
## Which acts it can appear in (1 = act 1, 2 = act 2, 3 = act 3).
@export var acts: Array[int] = [1, 2, 3]
## The arena layout this fight is played on (null = a random one).
@export var arena: ArenaData
## More layouts this fight can use: one is picked at random from `arena` plus these each time (The Evil Wizard: Open Corners or Fortress Walls).
@export var extra_arenas: Array[ArenaData] = []
## From the Hardened Elites Ascension up this fight always uses this layout instead (Bumper Duo: Corner Posts). Below it, `arena` / random.
@export var hard_arena: ArenaData
## With no fixed `arena`: only arenas of these difficulties (ArenaData.Difficulty values: 0 Easy, 1 Medium, 2 Hard) are rolled. Empty = the act's usual odds.
@export var arena_difficulties: Array[int] = []
## Layouts this fight must never be rolled on (Brainrot Bros: Side Rails). Only matters when no fixed `arena` is set.
@export var excluded_arenas: Array[ArenaData] = []
## Regular encounters: if fewer figures are listed than the act's enemy count (4/5/6), the rest are
## Grunts placed in free spots. (Elite encounters leave this off.)
@export var fill_with_grunts := false
## The enemy side takes the FIRST turn (before the player's first flick). The Evil Wizard fight uses it.
@export var enemy_goes_first := false
## A full-width wall along the top edge behind the enemies (like the boss arenas). Brainrot Bros.
@export var back_wall := false
## The fight's own rules decide which enemy acts: the AI adds no rarity bonus when picking (Evil Wizard, Count Downula).
@export var fixed_enemy_order := false
## Set on encounters saved from the sandbox ("regular", "easy" or "elite"): which pool `EncounterStore` puts a user:// file into.
@export var saved_pool := ""
## The enemy side flicks once per living enemy unit instead of a fixed number (like Slime). Brainrot Bros.
@export var flick_per_unit := false

@export_group("Mirror match")
## Build the lineup from the figure types in the player's current deck (economy figures become Grunts).
@export var mirror_deck := false
## Stat boosts for the mirrored enemies (on top of the act's multipliers).
@export var mirror_mass_multiplier := 1.1
@export var mirror_power_multiplier := 1.1
@export var mirror_accuracy_multiplier := 1.1


## `act` is 0-based (RunManager.act).
func available_in(act: int) -> bool:
	return acts.has(act + 1)


func enemy_count() -> int:
	var total := 0
	for entry in enemies:
		total += entry.count
	return total


## The layout for this combat: `arena`, or a random one of `arena` and `extra_arenas`.
func pick_arena() -> ArenaData:
	if arena == null or extra_arenas.is_empty():
		return arena
	var all: Array[ArenaData] = [arena]
	all.append_array(extra_arenas)
	return all[randi() % all.size()]


## The picture for the Compendium.
func badge_figure() -> FigureData:
	if display_figure != null:
		return display_figure
	return enemies[0].figure if not enemies.is_empty() and enemies[0].figure != null else null
