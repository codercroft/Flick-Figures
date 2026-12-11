class_name CouponBookEffect
extends RelicEffect
## Shop prices are lower. Stacks multiplicatively with the Ascension markup and Cha-ching's Savings discount
## (RunManager.enter_node applies all three, then rounds up).

## Price multiplier (0.8 = 20% off).
@export var price_multiplier := 0.8


func get_shop_price_multiplier() -> float:
	return price_multiplier
