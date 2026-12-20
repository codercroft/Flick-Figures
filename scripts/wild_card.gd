class_name WildCard
extends RefCounted
## WILD CARD (event): one upgrade from ANOTHER figure's tree that a deck figure holds in a third, one-box path.
## The choice is stored in the figure's upgrade state (Vector2i: y bits 4+ = the entry number, see RunManager.state_wild),
## so Rewind, Splitter pieces, minigames, saves and Run History carry it without new fields.
##
## ENTRIES = the upgrades that can be rolled ("figure_file/box", box = a1..a3 / b1..b3). APPEND ONLY: an entry's number
## is its position + 1 and is saved with runs. Everything else stays out (see STATE.md "Wild Card" for the reasons).
## KIND "stat" = plain stat change, "effect" = self-contained effect or run modifier, "borrow" = the source figure's own
## ability comes along (a copy, with this upgrade's numbers applied), so the upgrade works on any figure.

const ENTRIES: Array[String] = [
	# stat changes
	"bumper/b1", "bumper/b2", "bumper/b3", "duwall/b2", "powerhouse/a1", "powerhouse/a2", "pusher/b1", "speedo/b1", "speedo/b2",
	"cha_ching/a1",
	# self-contained effects / run modifiers
	"duwall/a2", "powerhouse/b3", "cha_ching/a3",
	# the source ability comes along
	"slippery_ball/a1", "slippery_ball/a2", "slippery_ball/a3", "slippery_ball/b1", "slippery_ball/b2", "slippery_ball/b3",
	"bumper/a1", "bumper/a2", "bumper/a3",
	"aggro_bom/a1", "aggro_bom/a2", "aggro_bom/a3", "aggro_bom/b1", "aggro_bom/b2", "aggro_bom/b3",
	"bombo/a1", "bombo/a2", "bombo/a3", "bombo/b1", "bombo/b3",
	"ghost/a1", "ghost/a2", "ghost/a3",
	"speedo/a1", "speedo/a2", "speedo/a3", "speedo/b3",
	"cha_ching/a2", "cha_ching/b1", "cha_ching/b2", "cha_ching/b3",
]
## Entries (by figure folder) whose own ability is copied onto the host.
const BORROW := ["slippery_ball", "bumper", "aggro_bom", "bombo", "ghost", "speedo", "cha_ching"]
## Boxes of those figures that are pure stat changes (nothing to borrow).
const STAT_ONLY := ["bumper/b1", "bumper/b2", "bumper/b3", "speedo/b1", "speedo/b2", "cha_ching/a1", "cha_ching/a3"]

static var _cache := {}


static func count() -> int:
	return ENTRIES.size()


## The entry number (1-based) of "figure/box", 0 if it is not in the pool.
static func id_of(entry: String) -> int:
	var i := ENTRIES.find(entry)
	return i + 1


static func entry_of(id: int) -> String:
	return ENTRIES[id - 1] if id >= 1 and id <= ENTRIES.size() else ""


## The source figure of an entry (its tree's figure), or null.
static func source_figure(id: int) -> FigureData:
	var entry := entry_of(id)
	if entry == "":
		return null
	var tree := load("res://resources/upgrades/%s/tree.tres" % entry.get_slice("/", 0)) as UpgradeTree
	return tree.figure if tree != null else null


## The upgrade as it applies to another figure: borrowed abilities become `extra_effect`, and the numbers that would
## have changed the source's own ability are applied to that copy (so nothing is left for the host's ability).
static func upgrade(id: int) -> UpgradeData:
	if _cache.has(id):
		return _cache[id]
	var entry := entry_of(id)
	if entry == "":
		return null
	var source := load("res://resources/upgrades/%s.tres" % entry) as UpgradeData
	if source == null:
		return null
	var made := source
	var borrows := BORROW.has(entry.get_slice("/", 0)) and not STAT_ONLY.has(entry) and \
			(not source.ability_overrides.is_empty() or not source.ability_multipliers.is_empty())
	if borrows:
		var figure := source_figure(id)
		made = UpgradeData.new()
		made.display_name = source.display_name
		made.description = source.description
		made.data_overrides = source.data_overrides.duplicate()
		made.data_multipliers = source.data_multipliers.duplicate()
		made.run_modifiers = source.run_modifiers.duplicate()
		if figure != null and figure.ability != null:
			var ability := figure.ability.duplicate() as FigureAbility
			for key in source.ability_overrides:
				if key in ability:
					ability.set(key, source.ability_overrides[key])
			for key in source.ability_multipliers:
				if key in ability:
					ability.set(key, ability.get(key) * source.ability_multipliers[key])
			made.extra_effect = ability
	_cache[id] = made
	return made


## A random entry number that `figure` can use: none it already holds is excluded by the caller; an entry from the
## figure's own tree is skipped (it would only repeat its own upgrade).
static func roll(figure: FigureData, rng: RandomNumberGenerator = null) -> int:
	var options: Array[int] = []
	for i in ENTRIES.size():
		var source := source_figure(i + 1)
		if source != null and source == figure:
			continue
		options.append(i + 1)
	if options.is_empty():
		return 0
	return options[(rng.randi() if rng != null else randi()) % options.size()]
