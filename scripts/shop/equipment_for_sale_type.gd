class_name EquipmentForSaleType
extends ShopItemType
## Sells random equipment (after buying you equip it at once, send it to the inventory or skip it).

@export var count := 1
@export var price := 5


func create_offers(_registry: FigureRegistry) -> Array[ShopOffer]:
	var offers: Array[ShopOffer] = []
	var pool := RunManager.config.equipment_pool.duplicate()
	pool.shuffle()
	for i in mini(count, pool.size()):
		var item: EquipmentData = pool[i]
		RunHistory.mark_item_seen(item)
		var offer := ShopOffer.new()
		offer.title = "Equipment: %s (%s)" % [item.display_name, item.rarity_name()]
		offer.description = item.description
		offer.price = price
		offer.equipment = item  # the shop's equip screen takes it from here
		offers.append(offer)
	return offers
