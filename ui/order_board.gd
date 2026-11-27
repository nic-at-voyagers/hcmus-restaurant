extends Control

const ORDER_CARD_SCENE := preload("res://ui/order_card.tscn")

# Bật để xem dữ liệu mẫu (ui_test). NHỚ TẮT trong scene game thật.
@export var dung_du_lieu_mau: bool = false

# Mỗi order: {"id","dish","seconds","accepted","countdown"}
var orders: Dictionary = {}  # id -> order
var cards: Dictionary = {}   # id -> card node

@onready var order_list: HBoxContainer = $OrderList
@onready var preview_timer: Timer = $PreviewTimer


func _ready() -> void:
	preview_timer.timeout.connect(_on_preview_timer_timeout)

	if dung_du_lieu_mau:
		_them_the({"id": -1, "dish": "Phở bò", "seconds": 30, "accepted": false, "countdown": true})
		_them_the({"id": -2, "dish": "Trà đá", "seconds": 30, "accepted": false, "countdown": true})
		_them_the({"id": -3, "dish": "Cơm tấm", "seconds": 30, "accepted": false, "countdown": true})


# ---------------- API cho SERVER gọi (tự đồng bộ tới mọi máy) ----------------
func server_them_order(order: Dictionary) -> void:
	if multiplayer.is_server():
		dong_bo_them_order.rpc(order)


func server_xoa_order(id: int) -> void:
	if multiplayer.is_server():
		dong_bo_xoa_order.rpc(id)


# ---------------- RPC ----------------
@rpc("authority", "call_local", "reliable")
func dong_bo_them_order(order: Dictionary) -> void:
	_them_the(order)


@rpc("authority", "call_local", "reliable")
func dong_bo_xoa_order(id: int) -> void:
	_xoa_the(id)


@rpc("authority", "call_local", "reliable")
func dong_bo_nhan_order(id: int) -> void:
	if orders.has(id):
		orders[id]["accepted"] = true
		_update_card(id)


# Client bấm nhận -> gửi lên server, server phát lại cho mọi máy
@rpc("any_peer", "reliable")
func yeu_cau_nhan_order(id: int) -> void:
	if multiplayer.is_server():
		dong_bo_nhan_order.rpc(id)


# ---------------- Xử lý thẻ (local) ----------------
func _them_the(order: Dictionary) -> void:
	var id: int = order["id"]
	if cards.has(id):
		return

	orders[id] = order.duplicate()
	var card := ORDER_CARD_SCENE.instantiate()
	order_list.add_child(card)
	cards[id] = card

	var accept_button: Button = card.get_node("Content/AcceptButton")
	accept_button.pressed.connect(_on_accept_order.bind(id))
	_update_card(id)
	
	_cap_nhat_shortcut()

	if preview_timer.is_stopped():
		preview_timer.start()



func _xoa_the(id: int) -> void:
	if cards.has(id):
		cards[id].queue_free()
		cards.erase(id)
	orders.erase(id)

	# Cập nhật lại phím sau khi xóa đơn
	_cap_nhat_shortcut()



func _on_accept_order(id: int) -> void:
	if multiplayer.is_server():
		dong_bo_nhan_order.rpc(id)
	else:
		yeu_cau_nhan_order.rpc_id(1, id)


func _on_preview_timer_timeout() -> void:
	var has_running_order := false

	for id in orders:
		var order: Dictionary = orders[id]
		if order["countdown"] and order["seconds"] > 0:
			order["seconds"] -= 1
			_update_card(id)
			if order["seconds"] > 0:
				has_running_order = true

	if not has_running_order:
		preview_timer.stop()


func _update_card(id: int) -> void:
	if not orders.has(id) or not cards.has(id):
		return
	var order: Dictionary = orders[id]
	var card: Node = cards[id]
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

func _cap_nhat_shortcut() -> void:
	var keys = [
		KEY_1, KEY_2, KEY_3,
		KEY_4, KEY_5, KEY_6,
		KEY_7, KEY_8, KEY_9
	]

	var index: int = 0

	for id in cards:
		var card: Node = cards[id]
		var accept_button: Button = card.get_node("Content/AcceptButton")

		# Không cho tương tác bằng chuột
		accept_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		accept_button.focus_mode = Control.FOCUS_NONE

		# Xóa shortcut cũ
		accept_button.shortcut = null

		if index < keys.size():
			var key_event := InputEventKey.new()
			key_event.keycode = keys[index]

			var shortcut := Shortcut.new()
			shortcut.events = [key_event]

			accept_button.shortcut = shortcut
			accept_button.text = "Nhận đơn [%d]" % (index + 1)
		else:
			accept_button.text = "Nhận đơn"

		index += 1
