extends Node

const PORT = 10500
const MAX_PLAYERS = 4
# [MỚI - LAN] Cổng UDP riêng để "phát sóng" phòng trong mạng LAN (khác cổng ENet)
const CONG_QUET_LAN = 10501
const MA_GAME = "hcmus_restaurant"  # để không nhận nhầm gói của chương trình khác
const THOI_GIAN_QUET = 3.0          # quét bao lâu thì báo "không tìm thấy phòng"
const CHU_KY_PHAT = 1.0             # chủ phòng phát tín hiệu mỗi 1 giây

var player_scene = preload("res://player.tscn")
var peer = ENetMultiplayerPeer.new()
var ip_hien_tai := "127.0.0.1"
var dang_trong_van := false  # server: đã bấm Bắt đầu chưa (để từ chối người vào giữa ván)

# [MỚI - LAN]
var udp_phat := PacketPeerUDP.new()  # chủ phòng: gửi broadcast
var udp_nghe := PacketPeerUDP.new()  # máy khách: nghe broadcast
var dang_phat := false
var dang_quet := false
var dem_phat := 0.0
var dem_quet := 0.0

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
	# [MỚI - LAN] Báo lỗi khi không vào được phòng (trước đây bị im lặng)
	multiplayer.connection_failed.connect(_on_connection_failed)

	$LobbyUI.mouse_filter = Control.MOUSE_FILTER_IGNORE

# [MỚI - LAN] Phát tín hiệu (host) và đọc gói quét (client) mỗi khung hình
func _process(delta):
	if dang_phat:
		dem_phat -= delta
		if dem_phat <= 0.0:
			dem_phat = CHU_KY_PHAT
			_phat_tin_hieu_phong()

	if dang_quet:
		_doc_goi_quet()
		if dang_quet:
			dem_quet -= delta
			if dem_quet <= 0.0:
				_dung_quet()
				_dat_trang_thai("Không tìm thấy phòng nào trong mạng LAN")

func host_game():
	var error = peer.create_server(PORT, MAX_PLAYERS)
	if error != OK:
		print("Lỗi tạo phòng: ", error)
		_dat_trang_thai("Lỗi tạo phòng (cổng %d đang bị dùng?)" % PORT)
		return

	multiplayer.multiplayer_peer = peer
	_add_player(1)

	# [SỬA - LAN] Hiện IP LAN thật thay vì 127.0.0.1
	ip_hien_tai = _lay_ip_lan()

	$MainMenu.hide()
	$LobbyUI.show()
	$LobbyUI.set_host(true) # Mở khóa nút Bắt đầu cho chủ phòng
	$LobbyUI.set_room_ip(ip_hien_tai)
	_cap_nhat_danh_sach_phong()

	_bat_dau_phat()  # [MỚI - LAN]

# [SỬA - LAN] address rỗng = quét LAN rồi tự vào phòng đầu tiên tìm thấy
func join_game(address := ""):
	if address.is_empty():
		_bat_dau_quet()
		return OK
	return _ket_noi_toi(address, PORT)

# [MỚI - LAN] Tách phần kết nối ENet ra hàm riêng, dùng biến peer của class (không tạo biến cục bộ trùng tên)
func _ket_noi_toi(address: String, port: int):
	ip_hien_tai = address
	peer = ENetMultiplayerPeer.new()
	var error = peer.create_client(address, port)
	if error != OK:
		_dat_trang_thai("Không kết nối được tới " + address)
		return error
	multiplayer.multiplayer_peer = peer
	_dat_trang_thai("Đang vào phòng " + address + "...")
	return OK

func _on_connected_to_server():
	# Chạy trên máy khách ngay khi kết nối thành công vào phòng
	$MainMenu.hide()
	$LobbyUI.show()
	$LobbyUI.set_host(false) # Khóa nút Bắt đầu bên máy khách
	$LobbyUI.set_room_ip(ip_hien_tai)

# [MỚI - LAN]
func _on_connection_failed():
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	peer = ENetMultiplayerPeer.new()
	_dat_trang_thai("Không vào được phòng " + ip_hien_tai + " (kiểm tra tường lửa)")

func _on_player_connected(id):
	if multiplayer.is_server():
		# Đang trong ván thì ngắt kết nối người mới (thay cho refuse_new_connections)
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

	# true = giữ tên hợp lệ để MultiplayerSpawner tạo đúng tên trên máy khách
	$SpawnArea.add_child(player_instance, true)

# Phòng chờ là $Lobby (waiting_room.tscn, đặt ở y = -20).
# Nếu trong waiting_room có Marker3D tên "SpawnPoint" thì thả người chơi ở đó,
# nếu không thì thả cao hơn gốc phòng chờ 1.5 m. (SpawnArea nằm ở gốc toạ độ nên local = global)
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
		# Đã vào ván thì không nhận thêm người (chặn trong _on_player_connected)
		dang_trong_van = true
		_dung_phat()  # [MỚI - LAN] Đã bắt đầu thì thôi quảng cáo phòng

		# Reset điểm, bật đồng hồ, hiện HUD/OrderBoard trên mọi máy.
		$GameManager.bat_dau_van()

		var diem_roi = $Kitchen/SpawnPoint.global_position
		teleport_to_kitchen.rpc(diem_roi)

		# Chỉ server bật spawn khách, và chỉ sau khi bấm Bắt đầu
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
		if my_character.has_method("bat_dau_choi"):
			my_character.bat_dau_choi()

func leave_game():
	dang_trong_van = false
	_dung_phat()  # [MỚI - LAN]
	_dung_quet()  # [MỚI - LAN]
	$RandomEvents.dung()
	# Tắt đồng hồ, ẩn HUD/OrderBoard/menu, reset điểm trên máy này
	$GameManager.dung_van()

	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	# Về chế độ offline thay vì null (tránh lỗi "No multiplayer peer")
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	peer = ENetMultiplayerPeer.new()

	# Dừng spawn khách SAU khi đã về offline; dung(true): dừng đếm giờ và xoá khách
	$Kitchen/KhachSpawner.dung(true)

	for player in $SpawnArea.get_children():
		player.queue_free()

	# Xóa khách còn sót lại
	for khach in $Kitchen/NPCContainer.get_children():
		khach.queue_free()

	$LobbyUI.hide()
	$MainMenu.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# ================== [MỚI - LAN] Quét phòng trong mạng LAN ==================

# --- Phía chủ phòng ---
func _bat_dau_phat():
	udp_phat.close()
	udp_phat = PacketPeerUDP.new()
	udp_phat.set_broadcast_enabled(true)
	udp_phat.set_dest_address("255.255.255.255", CONG_QUET_LAN)
	dang_phat = true
	dem_phat = 0.0  # phát ngay khung hình đầu

func _dung_phat():
	dang_phat = false
	udp_phat.close()

func _phat_tin_hieu_phong():
	if dang_trong_van:
		return
	var so_nguoi = multiplayer.get_peers().size() + 1
	if so_nguoi >= MAX_PLAYERS:
		return  # phòng đầy thì không quảng cáo
	var goi = {
		"game": MA_GAME,
		"port": PORT,
		"players": so_nguoi,
		"max": MAX_PLAYERS,
	}
	udp_phat.put_packet(JSON.stringify(goi).to_utf8_buffer())

# --- Phía máy khách ---
func _bat_dau_quet():
	_dung_quet()
	udp_nghe = PacketPeerUDP.new()
	var err = udp_nghe.bind(CONG_QUET_LAN)
	if err != OK:
		_dat_trang_thai("Không mở được cổng quét %d (đang có máy khác quét trên máy này?)" % CONG_QUET_LAN)
		return
	dang_quet = true
	dem_quet = THOI_GIAN_QUET
	_dat_trang_thai("Đang quét mạng LAN...")

func _dung_quet():
	dang_quet = false
	udp_nghe.close()

func _doc_goi_quet():
	while udp_nghe.get_available_packet_count() > 0:
		var du_lieu = udp_nghe.get_packet()
		var ip_chu_phong = udp_nghe.get_packet_ip()
		var goi = JSON.parse_string(du_lieu.get_string_from_utf8())
		if typeof(goi) != TYPE_DICTIONARY or goi.get("game", "") != MA_GAME:
			continue
		# Tìm thấy phòng: dừng quét và vào luôn phòng đầu tiên
		_dung_quet()
		_ket_noi_toi(ip_chu_phong, int(goi.get("port", PORT)))
		return

# --- Tiện ích ---
func _lay_ip_lan() -> String:
	# Ưu tiên 192.168.x.x, rồi 10.x.x.x, rồi 172.16-31.x.x
	var ds_ip = IP.get_local_addresses()
	for ip in ds_ip:
		if ip.begins_with("192.168."):
			return ip
	for ip in ds_ip:
		if ip.begins_with("10."):
			return ip
	for ip in ds_ip:
		if ip.begins_with("172."):
			var o2 = ip.split(".")[1].to_int()
			if o2 >= 16 and o2 <= 31:
				return ip
	return "127.0.0.1"

func _dat_trang_thai(text: String):
	print(text)
	var nhan = $MainMenu.get_node_or_null("%StatusLabel")
	if nhan:
		nhan.text = text
