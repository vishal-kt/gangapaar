# ShopService — Lightweight offline wallet & purchase handler for the Phase 3 working shop.
# Designed cleanly so Phase 4 ProgressionManager can absorb its dictionary snapshot seamlessly.
# Zero autoload dependencies for headless unit-testability.
class_name ShopService
extends Node

signal balance_changed(new_balance: int)
signal purchase_completed(item_id: String, price: int, new_qty: int)
signal purchase_failed(item_id: String, reason: String)

@export var starting_money: int = 250

var money: int = 250
var _inventory: Dictionary = {} # item_id -> quantity


func _ready() -> void:
	money = starting_money


func get_item_quantity(item_id: String) -> int:
	return int(_inventory.get(item_id, 0))


func buy_item(item_id: String, unit_price: int) -> bool:
	if item_id.is_empty() or unit_price < 0:
		purchase_failed.emit(item_id, "invalid_item")
		return false
	if money < unit_price:
		purchase_failed.emit(item_id, "insufficient_funds")
		return false

	money -= unit_price
	var new_qty: int = get_item_quantity(item_id) + 1
	_inventory[item_id] = new_qty
	balance_changed.emit(money)
	purchase_completed.emit(item_id, unit_price, new_qty)
	return true


func to_dict() -> Dictionary:
	return {
		"money": money,
		"inventory": _inventory.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	money = maxi(0, int(data.get("money", starting_money)))
	_inventory.clear()
	var raw_inv: Variant = data.get("inventory", {})
	if raw_inv is Dictionary:
		for key_var: Variant in (raw_inv as Dictionary).keys():
			var item_id: String = str(key_var)
			var qty: int = int((raw_inv as Dictionary)[key_var])
			if not item_id.is_empty() and qty > 0:
				_inventory[item_id] = qty
	balance_changed.emit(money)
