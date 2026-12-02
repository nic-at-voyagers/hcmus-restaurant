extends Control

const ORDER_CARD_SCENE := preload("res://ui/order_card.tscn")
const GameplaySfx = preload("res://ui/gameplay_sfx.gd")
const DIEM_TU_CHOI := -20  # điểm bị trừ khi từ chối đơn

# Chỉ phát trên SERVER khi một đơn bị từ chối (KhachSpawner nghe để cho khách bỏ đi)
signal order_bi_tu_choi(id: int)

@export var dung_du_lieu_mau: bool = false

# Mỗi order: {"id","dish","seconds","accepted","countdown"}
# Tuỳ chọn "co_the_tu_choi": false -> thẻ không có nút Từ chối (order của khách sự kiện)
# Tuỳ chọn "nhan": chữ hiện thay cho "#số" (ví dụ "Obama"), "uu_tien": true -> thẻ nằm đầu danh sách
var orders: Dictionary = {}
var cards: Dictionary = {}
var next_order_number: int = 1

@onready var order_list: HBoxContainer = $OrderList
@onready var preview_timer: Timer = $PreviewTimer


func _ready() -> void:
	preview_timer.timeout.connect(_on_preview_timer_timeout)

	if dung_du_lieu_mau:
		_them_the({"id": -1, "order_number": 1, "dish": "Phở bò", "seconds": 30, "accepted": true, "countdown": true})
		_them_the({"id": -2, "order_number": 2, "dish": "Trà đá", "seconds": 30, "accepted": true, "countdown": true})
		_them_the({"id": -3, "order_number": 3, "dish": "Cơm tấm", "seconds": 30, "accepted": true, "countdown": true})


# ---------------- API cho SERVER gọi ----------------

func server_them_order(order: Dictionary) -> void:
	if multiplayer.is_server():
		if orders.has(order["id"]):
			return

		order["accepted"] = true
		if not order.has("nhan"):  # thẻ có nhãn tên không lấy số thứ tự
			order["order_number"] = next_order_number
			next_order_number += 1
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


# Client từ chối đơn -> gửi yêu cầu lên server
@rpc("any_peer", "reliable")
func yeu_cau_tu_choi_order(id: int) -> void:
	if multiplayer.is_server() and orders.has(id):
		var order: Dictionary = orders[id]
		if not _co_the_tu_choi(order):
			return
		var elapsed: int = order["initial_seconds"] - order["seconds"]
		if elapsed < 10 and order["seconds"] > 0:
			order_bi_tu_choi.emit(id)      # KhachSpawner -> khách của đơn này đứng dậy bỏ đi
			_ghi_diem_tu_choi.rpc(id)      # trừ điểm trên MỌI máy để HUD khớp nhau
			server_xoa_order(id)


# Server -> mọi máy: trừ điểm từ chối đơn. Đánh dấu id là đã xong để nếu sau đó vẫn có
# người giao món cho khách này thì GameScore.complete_order bỏ qua (không cộng điểm nữa).
@rpc("authority", "call_local", "reliable")
func _ghi_diem_tu_choi(id: int) -> void:
	var score_id := str(id)
	if GameScore.completed_orders.has(score_id):
		return
	GameScore.completed_orders[score_id] = true
	GameScore.add_score(DIEM_TU_CHOI)
	GameplaySfx.play_score_change(self, DIEM_TU_CHOI)


# ---------------- Xử lý thẻ (local) ----------------

func _them_the(order: Dictionary) -> void:
	var id: int = order["id"]
	if cards.has(id):
		return

	orders[id] = order.duplicate()
	orders[id]["initial_seconds"] = order["seconds"]
	var card := ORDER_CARD_SCENE.instantiate()
	order_list.add_child(card)
	if order.get("uu_tien", false):
		order_list.move_child(card, 0)
	cards[id] = card

	var deny_button: Button = card.get_node("Content/AcceptButton")
	deny_button.text = "Từ chối"
	deny_button.shortcut = null
	deny_button.mouse_filter = Control.MOUSE_FILTER_STOP
	deny_button.focus_mode = Control.FOCUS_NONE
	deny_button.pressed.connect(_on_deny_order.bind(id))

	_update_card(id)
	_cap_nhat_shortcut()

	if preview_timer.is_stopped():
		preview_timer.start()


func _xoa_the(id: int) -> void:
	if cards.has(id):
		cards[id].queue_free()
		cards.erase(id)

	orders.erase(id)
	_cap_nhat_shortcut()


func _on_deny_order(id: int) -> void:
	if multiplayer.is_server():
		yeu_cau_tu_choi_order(id)
	else:
		yeu_cau_tu_choi_order.rpc_id(1, id)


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
	var deny_button: Button = card.get_node("Content/AcceptButton")

	var seconds_left: int = order["seconds"]

	@warning_ignore("integer_division")
	var minutes: int = seconds_left / 60

	if order.has("nhan"):
		dish_label.text = "%s - %s" % [order["nhan"], order["dish"]]
	else:
		dish_label.text = "#%d - %s" % [order["order_number"], order["dish"]]
	wait_label.text = "Còn %02d:%02d" % [minutes, seconds_left % 60]

	if seconds_left == 0:
		status_label.text = "Hết giờ"
	else:
		status_label.text = "Đang chuẩn bị"

	var elapsed: int = order["initial_seconds"] - seconds_left
	deny_button.visible = _co_the_tu_choi(order) and elapsed < 10 and seconds_left > 0
	deny_button.disabled = not deny_button.visible


# Order không ghi gì thì vẫn từ chối được như cũ
func _co_the_tu_choi(order: Dictionary) -> bool:
	return bool(order.get("co_the_tu_choi", true))
	
func _cap_nhat_shortcut() -> void:
	var keys = [
		KEY_1, KEY_2, KEY_3,
		KEY_4, KEY_5, KEY_6,
		KEY_7, KEY_8, KEY_9
	]

	var index: int = 0

	for id in cards:
		var card: Node = cards[id]
		var deny_button: Button = card.get_node("Content/AcceptButton")

		deny_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		deny_button.focus_mode = Control.FOCUS_NONE

		deny_button.shortcut = null

		# Thẻ không từ chối được thì không chiếm phím số, phím được đánh cho các thẻ còn lại
		if not _co_the_tu_choi(orders.get(id, {})):
			continue

		if index < keys.size():
			var key_event := InputEventKey.new()
			key_event.keycode = keys[index]

			var shortcut := Shortcut.new()
			shortcut.events = [key_event]

			deny_button.shortcut = shortcut
			deny_button.text = "Từ chối [%d]" % (index + 1)
		else:
			deny_button.text = "Từ chối"

		index += 1
