# ShopUI — Functioning offline shop panel (Kirana Store, Dhaba, Sweets).
class_name ShopUI
extends Control

@export var shop_service_path: NodePath
@export var title_label_path: NodePath
@export var balance_label_path: NodePath
@export var feedback_label_path: NodePath
@export var stock_container_path: NodePath
@export var close_button_path: NodePath

var _shop_service: ShopService = null
var _title_label: Label = null
var _balance_label: Label = null
var _feedback_label: Label = null
var _stock_container: VBoxContainer = null
var _close_button: Button = null
var _active_shop_id: String = ""


func _ready() -> void:
	visible = false
	if not shop_service_path.is_empty():
		_shop_service = get_node_or_null(shop_service_path) as ShopService
	_title_label = get_node_or_null(title_label_path) as Label
	_balance_label = get_node_or_null(balance_label_path) as Label
	_feedback_label = get_node_or_null(feedback_label_path) as Label
	_stock_container = get_node_or_null(stock_container_path) as VBoxContainer
	_close_button = get_node_or_null(close_button_path) as Button

	if _close_button != null:
		_close_button.pressed.connect(_on_close_pressed)
	if _shop_service != null:
		_shop_service.balance_changed.connect(_on_balance_changed)
		_shop_service.purchase_completed.connect(_on_purchase_completed)
		_shop_service.purchase_failed.connect(_on_purchase_failed)

	EventBus.shop_opened.connect(_on_shop_opened)
	EventBus.game_state_changed.connect(_on_game_state_changed)


func _exit_tree() -> void:
	if EventBus.shop_opened.is_connected(_on_shop_opened):
		EventBus.shop_opened.disconnect(_on_shop_opened)
	if EventBus.game_state_changed.is_connected(_on_game_state_changed):
		EventBus.game_state_changed.disconnect(_on_game_state_changed)
	if _shop_service != null and is_instance_valid(_shop_service):
		if _shop_service.balance_changed.is_connected(_on_balance_changed):
			_shop_service.balance_changed.disconnect(_on_balance_changed)
		if _shop_service.purchase_completed.is_connected(_on_purchase_completed):
			_shop_service.purchase_completed.disconnect(_on_purchase_completed)
		if _shop_service.purchase_failed.is_connected(_on_purchase_failed):
			_shop_service.purchase_failed.disconnect(_on_purchase_failed)


func _on_shop_opened(shop_id: String, shop_name: String) -> void:
	_active_shop_id = shop_id
	if _title_label != null:
		_title_label.text = shop_name
	if _feedback_label != null:
		_feedback_label.text = "Tap an item to buy (offline pocket money)"
	_refresh_balance()
	_rebuild_stock()
	visible = true


func _on_game_state_changed(new_state: int, _prev_state: int) -> void:
	if visible and new_state != GameManager.GameState.SHOP:
		var closed_id: String = _active_shop_id
		_active_shop_id = ""
		visible = false
		if not closed_id.is_empty():
			EventBus.shop_closed.emit(closed_id)


func _on_close_pressed() -> void:
	var closed_id: String = _active_shop_id
	_active_shop_id = ""
	visible = false
	if GameManager.current_state == GameManager.GameState.SHOP:
		GameManager.set_state(GameManager.GameState.PLAYING)
	if not closed_id.is_empty():
		EventBus.shop_closed.emit(closed_id)


func _on_balance_changed(new_balance: int) -> void:
	_refresh_balance()
	EventBus.wallet_changed.emit(new_balance)


func _on_purchase_completed(item_id: String, price: int, new_qty: int) -> void:
	var item: Dictionary = DataRegistry.get_item(item_id)
	var item_name: String = str(item.get("name", item_id))
	if _feedback_label != null:
		_feedback_label.text = "Bought %s for Rs.%d (Owned: %d)" % [item_name, price, new_qty]
	EventBus.toast_message.emit("Bought %s" % item_name)
	_rebuild_stock()


func _on_purchase_failed(_item_id: String, reason: String) -> void:
	if _feedback_label != null:
		if reason == "insufficient_funds":
			_feedback_label.text = "Not enough money!"
		else:
			_feedback_label.text = "Could not buy item."


func _refresh_balance() -> void:
	if _balance_label != null and _shop_service != null:
		_balance_label.text = "Balance: Rs.%d" % _shop_service.money


func _rebuild_stock() -> void:
	if _stock_container == null:
		return
	for child: Node in _stock_container.get_children():
		child.queue_free()

	var shop: Dictionary = DataRegistry.get_shop(_active_shop_id)
	if shop.is_empty():
		if _feedback_label != null:
			_feedback_label.text = "Shop unavailable."
		return
	var raw_stock: Variant = shop.get("stock", [])
	if not (raw_stock is Array):
		return
	for raw_entry: Variant in (raw_stock as Array):
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		var item_id: String = str(entry.get("item_id", ""))
		if item_id.is_empty():
			continue
		var item_def: Dictionary = DataRegistry.get_item(item_id)
		if item_def.is_empty():
			push_warning("ShopUI: skipping unknown item '%s' in shop '%s'" % [item_id, _active_shop_id])
			continue
		var item_name: String = str(item_def.get("name", item_id))
		var price: int = int(entry.get("price", int(item_def.get("price", -1))))
		if price < 0:
			push_warning("ShopUI: skipping item '%s' with invalid price %d" % [item_id, price])
			continue
		var owned: int = _shop_service.get_item_quantity(item_id) if _shop_service != null else 0

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)

		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s  (Owned: %d)" % [item_name, owned]
		lbl.add_theme_font_size_override("font_size", 16)
		row.add_child(lbl)

		var buy_btn: Button = Button.new()
		buy_btn.custom_minimum_size = Vector2(120, 48)
		buy_btn.focus_mode = Control.FOCUS_NONE
		buy_btn.text = "Buy Rs.%d" % price
		buy_btn.pressed.connect(func() -> void:
			if _shop_service != null:
				_shop_service.buy_item(item_id, price)
		)
		row.add_child(buy_btn)
		_stock_container.add_child(row)
