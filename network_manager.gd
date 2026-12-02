extends Node

const PORT = 10500
const MAX_PLAYERS = 4
var player_scene = preload("res://player.tscn")
var peer = ENetMultiplayerPeer.new()
var ip_hien_tai := "127.0.0.1"
var dang_trong_van := false  # [MỚI] server: đã bấm Bắt đầu chưa (để từ chối người vào giữa ván)

func _ready():
	$LobbyUI.hide()

	# 1. Nối tín hiệu từ MainMenu
	$MainMenu.host_requested.connect(host_game)
	$MainMenu.join_requested.connect(join_game)

	# 2. Nối tín hiệu từ LobbyUI
	$LobbyUI.start_requested.connect(start_game)
	$LobbyUI.leave_requested.connect(leave_game)

	# 3. Lắng nghe các sự kiện mạng
	multiplayer.peer_connected.connect(_on_player_connected)
	multiplayer.peer_disconnected.connect(_on_player_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.server_disconnected.connect(leave_game)

	$LobbyUI.mouse_filter = Control.MOUSE_FILTER_IGNORE

func host_game():
	var error = peer.create_server(PORT, MAX_PLAYERS)
	if error != OK:
		print("Lỗi tạo phòng: ", error)
		return

	multiplayer.multiplayer_peer = peer
	_add_player(1)

	$MainMenu.hide()
	$LobbyUI.show()
	$LobbyUI.set_host(true) # Mở khóa nút Bắt đầu cho chủ phòng
	$LobbyUI.set_room_ip("127.0.0.1")
	_cap_nhat_danh_sach_phong()

func join_game(address := ""):
	if address.is_empty():
		address = "127.0.0.1"
	var peer = ENetMultiplayerPeer.new()
	var error = peer.create_client(address, PORT)
	if error:
		return error
	multiplayer.multiplayer_peer = peer

func _on_connected_to_server():
	# Chạy trên máy khách ngay khi kết nối thành công vào phòng
	$MainMenu.hide()
	$LobbyUI.show()
	$LobbyUI.set_host(false) # Khóa nút Bắt đầu bên máy khách
	$LobbyUI.set_room_ip(ip_hien_tai)

func _on_player_connected(id):
	if multiplayer.is_server():
		# [SỬA] Đang trong ván thì ngắt kết nối người mới (thay cho refuse_new_connections)
		if dang_trong_van:
			multiplayer.multiplayer_peer.disconnect_peer(id)
			return
		_add_player(id)
		_cap_nhat_danh_sach_phong()

func _on_player_disconnected(id):
	if multiplayer.is_server():
		if $SpawnArea.has_node(str(id)):
			$SpawnArea.get_node(str(id)).queue_free()
		_cap_nhat_danh_sach_phong()

func _add_player(id):
	var player_instance = player_scene.instantiate()
	player_instance.name = str(id)

	var diem_tha_lobby = _diem_tha_lobby()
	var xec_dich = Vector3(randf_range(-2.5, 2.5), 0, randf_range(-2.5, 2.5))
	player_instance.position = diem_tha_lobby + xec_dich

	# [MỚI] true = giữ tên hợp lệ để MultiplayerSpawner tạo đúng tên trên máy khách
	$SpawnArea.add_child(player_instance, true)

# [MỚI] Phòng chờ là $Lobby (waiting_room.tscn, đặt ở y = -20).
# Nếu trong waiting_room có Marker3D tên "SpawnPoint" thì thả người chơi ở đó,
# nếu không thì thả cao hơn gốc phòng chờ 1.5 m. (SpawnArea nằm ở gốc toạ độ nên local = global)

##
# Vague AF name. It drops the player off at
# spawn point.
#
func _diem_tha_lobby() -> Vector3:
	if has_node("Lobby/SpawnPoint"):
		return $Lobby/SpawnPoint.global_position
	return $Lobby.global_position + Vector3(0, 1.5, 0)

func _cap_nhat_danh_sach_phong():
	if not multiplayer.is_server():
		return
	var danh_sach: Array = []
	danh_sach.append({"name": "Đầu bếp 1 (Chủ phòng)", "is_host": true})

	var stt = 2
	for peer_id in multiplayer.get_peers():
		danh_sach.append({"name": "Đầu bếp " + str(stt), "is_host": false})
		stt += 1

	nhan_danh_sach_phong.rpc(danh_sach)

@rpc("authority", "call_local", "reliable")
func nhan_danh_sach_phong(danh_sach: Array):
	$LobbyUI.set_players(danh_sach)

func start_game():
	if multiplayer.is_server():
		# [MỚI] Đã vào ván thì không nhận thêm người
		# [SỬA] Không dùng peer.refuse_new_connections nữa: với ENet nó có thể làm
		# máy khách đang trong phòng bị mất kết nối. Chặn người mới trong _on_player_connected.
		dang_trong_van = true

		# [MỚI - mục 2] Reset điểm, bật đồng hồ, hiện HUD/OrderBoard trên mọi máy.
		# Gọi trước teleport để mọi máy đã ở trạng thái "đang chơi" khi vào bếp.
		$GameManager.bat_dau_van()

		var diem_roi = $Kitchen/SpawnPoint.global_position
		teleport_to_kitchen.rpc(diem_roi)

		# [MỚI] Chỉ server bật spawn khách, và chỉ sau khi bấm Bắt đầu
		$Kitchen/KhachSpawner.bat_dau()
		$RandomEvents.bat_dau()

@rpc("authority", "call_local", "reliable")
func teleport_to_kitchen(target_position: Vector3):
	$LobbyUI.hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	var my_id = str(multiplayer.get_unique_id())
	if $SpawnArea.has_node(my_id):
		var my_character = $SpawnArea.get_node(my_id)
		var random_offset = Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
		my_character.global_position = target_position + random_offset
		# [MỚI] Cho phép đi lại và khoá chuột (player.gd)
		if my_character.has_method("bat_dau_choi"):
			my_character.bat_dau_choi()

func leave_game():
	dang_trong_van = false
	$RandomEvents.dung()
	# [MỚI - mục 2] Tắt đồng hồ, ẩn HUD/OrderBoard/menu, reset điểm trên máy này
	$GameManager.dung_van()

	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	# [SỬA] Về chế độ offline (giống lúc mới mở game) thay vì null.
	# Nhân vật/khách bị queue_free vẫn chạy nốt khung hình này; nếu peer = null thì
	# is_multiplayer_authority() / is_server() sẽ báo lỗi "No multiplayer peer".
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	peer = ENetMultiplayerPeer.new()

	# [SỬA] Dừng spawn khách SAU khi đã về offline (lúc mất kết nối thì is_server() báo lỗi)
	# dung(true): dừng đếm giờ và xoá khách
	$Kitchen/KhachSpawner.dung(true)

	for player in $SpawnArea.get_children():
		player.queue_free()

	# [MỚI] Xóa khách còn sót lại
	for khach in $Kitchen/NPCContainer.get_children():
		khach.queue_free()

	$LobbyUI.hide()
	$MainMenu.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
