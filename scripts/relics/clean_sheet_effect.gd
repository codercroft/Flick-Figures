class_name CleanSheetEffect
extends RelicEffect
## Win a combat without losing a figure: that combat's figure reward offers one extra choice, guaranteed Rare
## (RunManager.clean_sheet_rare, used by offer_rewards).


func on_combat_won(run, info: Dictionary) -> String:
	if info.figures_lost > 0:
		return ""
	run.clean_sheet_rare = true
	return "Clean Sheet: an extra Rare figure choice!"
