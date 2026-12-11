class_name CrossroadsEffect
extends RelicEffect
## Figures can take upgrades from BOTH paths: taking a tier no longer locks the other path (up to 6 upgrades).
## RunManager.upgrade_boxes / take_upgrade read this through RunManager.relic_both_paths().


func upgrades_both_paths() -> bool:
	return true
