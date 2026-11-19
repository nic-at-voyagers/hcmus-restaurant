extends Control

const ORDER_CARD_SCENE := preload("res://ui/order_card.tscn")

var orders: Array[Dictionary] = [
	{"dish": "Phở bò", "seconds": 10, "accepted": false, "countdown": true},
	{"dish": "Trà đá", "seconds": 70, "accepted": true, "countdown": false},
	{"dish": "Cơm tấm", "seconds": 60, "accepted": false, "countdown": true},
]

@onready var order_list: HBoxContainer = $OrderList
@onready var preview_timer: Timer = $PreviewTimer


func _ready() -> void:
	for index in range(orders.size()):
		var card := ORDER_CARD_SCENE.instantiate()
		order_list.add_child(card)

		var accept_button: Button = card.get_node("Content/AcceptButton")
		accept_button.pressed.connect(_on_accept_order.bind(index))
		_update_card(index)

	preview_timer.timeout.connect(_on_preview_timer_timeout)


func _on_accept_order(index: int) -> void:
	orders[index]["accepted"] = true
	_update_card(index)


func _on_preview_timer_timeout() -> void:
	var has_running_order := false

	for index in range(orders.size()):
		var order := orders[index]
		if order["countdown"] and order["seconds"] > 0:
			order["seconds"] -= 1
			_update_card(index)
			if order["seconds"] > 0:
				has_running_order = true

	if not has_running_order:
		preview_timer.stop()


func _update_card(index: int) -> void:
	var order := orders[index]
	var card := order_list.get_child(index)
	var dish_label: Label = card.get_node("Content/DishLabel")
	var wait_label: Label = card.get_node("Content/WaitLabel")
	var status_label: Label = card.get_node("Content/StatusLabel")
	var accept_button: Button = card.get_node("Content/AcceptButton")

	var seconds_left: int = order["seconds"]
	@warning_ignore("integer_division")
	var minutes: int = seconds_left / 60

	dish_label.text = order["dish"]
	wait_label.text = "Còn %02d:%02d" % [minutes, seconds_left % 60]

	if seconds_left == 0:
		status_label.text = "Hết giờ"
	elif order["accepted"]:
		status_label.text = "Đang chuẩn bị"
	else:
		status_label.text = "Chờ nhận"

	accept_button.disabled = order["accepted"] or seconds_left == 0
